#import "prism_macos_host.h"
#import "prism_macos_a11y.h"
#import "prism_macos_menu.h"
#import "prism_macos_text.h"
#import "prism_macos_video.h"

#import <Carbon/Carbon.h>
#import <Cocoa/Cocoa.h>
#import <CoreGraphics/CoreGraphics.h>
#import <ImageIO/ImageIO.h>
#import <Metal/Metal.h>
#import <QuartzCore/QuartzCore.h>
#import <math.h>
#import <stdatomic.h>
#import <stdlib.h>
#import <string.h>
#import <time.h>

@class PrismHostView;
@class PrismHostWindow;
@class PrismWindowDelegate;
@class PrismRunLoopDriver;
@class PrismNativeSlotContainerView;
@class PrismSlotClipView;
@class PrismOverlayHostView;
@class PrismSlotRecord;
@class PrismFirstResponderObserver;
@class PrismChildPopupContentView;
@class PrismChildPopupPanel;
@class PrismChildPopupRecord;

static const double kPrismMacosNonPreciseWheelStep = 20.0;
static const int32_t kPrismMacosMaxConsecutiveSurfaceRecoveryFailures = 3;
static _Atomic int32_t g_prism_macos_image_entry_live = 0;
static _Atomic int32_t g_prism_macos_image_cg_live = 0;
static _Atomic int32_t g_prism_macos_slot_clip_view_live = 0;
static _Atomic int32_t g_prism_macos_child_popup_live = 0;
static void *kPrismFirstResponderKVOContext = &kPrismFirstResponderKVOContext;

typedef enum prism_macos_deferred_lifecycle_kind {
  PRISM_MACOS_DEFERRED_OPEN_WINDOW = 1,
  PRISM_MACOS_DEFERRED_OPEN_CHILD_POPUP = 2,
  PRISM_MACOS_DEFERRED_UPDATE_CHILD_POPUP_FRAME = 3,
  PRISM_MACOS_DEFERRED_SET_WINDOW_TITLE = 4,
  PRISM_MACOS_DEFERRED_CLOSE_WINDOW = 5,
  PRISM_MACOS_DEFERRED_SET_WINDOW_APPEARANCE = 6,
  PRISM_MACOS_DEFERRED_RAISE_WINDOW = 7,
  PRISM_MACOS_DEFERRED_FOCUS_NATIVE_SLOT = 8
} prism_macos_deferred_lifecycle_kind_t;

typedef struct prism_macos_deferred_lifecycle_item {
  prism_macos_deferred_lifecycle_kind_t kind;
  int32_t app_kind;
  int32_t popup_id;
  double x;
  double y;
  double width;
  double height;
  uint32_t flags;
  uint64_t spawn_token;
  uint64_t target_window_handle;
  int32_t slot_id;
  int32_t visible;
  int32_t force;
  int32_t appearance;
  char *title_utf8;
} prism_macos_deferred_lifecycle_item_t;

struct prism_macos_host {
  uint64_t window_handle;
  int32_t session_closed;
  int32_t session_destroyed;
  int32_t session_finalized;
  int32_t has_cached_final_diag;
  prism_session_diagnostics_t cached_final_diag;

  double logical_width;
  double logical_height;
  double scale_factor;
  int32_t phys_width;
  int32_t phys_height;
  uint8_t bg_r;
  uint8_t bg_g;
  uint8_t bg_b;
  uint8_t bg_a;
  prism_macos_backend_t requested_backend;
  prism_macos_backend_t active_backend;
  int32_t surface_valid;

  /* AppKit headless window, delegate, flipped view & real NSPasteboard (ARC-owned) */
  PrismHostWindow *window;
  PrismWindowDelegate *delegate;
  PrismHostView *view;
  NSCursor *current_ns_cursor;
  NSPasteboard *pasteboard;
  int32_t owns_isolated_pasteboard;

  /* Persistent RGBA8 backing surface + optional offscreen MTLTexture */
  CGColorSpaceRef color_space;
  CGContextRef backing_cg;
  uint8_t *backing_pixels;
  size_t backing_bytes;
  id<MTLDevice> mtl_device;
  id<MTLTexture> mtl_texture;

  /* Shared four-party text pool + CoreText shaper */
  prism_text_pool_t text_pool;
  prism_macos_text_engine_t text_engine;

  /* Shared RGBA8 image registry + cached CGImageRef objects (D-02, D-04) */
  prism_image_pool_t image_pool;
  uint64_t image_generation;

  /* Captured focused-editor caret query metadata for characterIndexForPoint: (D-05) */
  int32_t last_caret_query_shaped_text_id;
  int32_t last_caret_query_valid;
  prism_rect_t last_caret_query_local_rect;

  /* Q-06 macOS NSAccessibility incremental mirror tree & element table (D-05, D-06) */
  prism_macos_a11y_t *a11y;

  /* Q-07 macOS native NSMenu incremental mirror & AppKit sync (D-05, N-04) */
  prism_macos_menu_t *menu;

  /* Hardware-accelerated VideoSurface slot manager (REQ-03, D-04) */
  prism_macos_video_t *video;

  /* Two-phase candidate staging (strictly respects N-02 callback reentrancy guard) */
  int32_t defer_frame_commit;
  int32_t async_gpu_flight_mode;
  int32_t has_staged_commit;
  prism_staged_candidate_t staged_commit;
  uint8_t *staged_commit_bytes;
  size_t staged_commit_len;

  /* Asynchronous in-flight GPU tickets (can outlive early window close) */
  prism_gpu_flight_ticket_t *gpu_flights;
  size_t gpu_flight_count;
  size_t gpu_flight_cap;

  /* Dynamic last-commit ID snapshots (N-03: no 64-entry truncation for high-density frames) */
  int32_t *last_acq_ids;
  int32_t last_acq_count;
  int32_t last_acq_cap;
  int32_t *last_ret_ids;
  int32_t last_ret_count;
  int32_t last_ret_cap;
  int32_t *last_drawn_ids;
  int32_t last_drawn_count;
  int32_t last_drawn_cap;

  /* N-03 programmatic resize reentrancy guard & live resize state */
  int32_t in_programmatic_resize;
  int32_t in_live_resize;

  /* D-01 keyDown: -> NSTextInputContext reentrancy state & N-02 host callback guard */
  int32_t in_ime_keydown_dispatch;
  int32_t ime_keydown_consumed_text;
  int32_t ime_keydown_saw_command;
  int32_t in_host_callback;

  /* Dual-mode onscreen shell, constraints, appearance, swapchain & VSync state (D-03) */
  prism_macos_window_mode_t window_mode;
  prism_macos_appearance_t appearance;
  int32_t vsync_coalescing;
  int32_t needs_frame;
  double min_logical_width;
  double min_logical_height;
  double max_logical_width;
  double max_logical_height;
  int32_t caret_blink_interval_ms;
  int32_t caret_blink_timer_interval_ms;
  int32_t window_has_focus;
  int32_t has_focused_editor;

  /* Onscreen CAMetalLayer + BGRA8 presentation resources */
  CAMetalLayer *mtl_layer;
  id<MTLCommandQueue> mtl_command_queue;
  id<MTLTexture> mtl_present_texture;
  uint8_t *bgra_pixels;
  size_t bgra_bytes;
  int32_t present_needs_full_sync;

  /* VSync CADisplayLink + RunLoop fallback timer + Caret Blink NSTimer */
  PrismRunLoopDriver *run_loop_driver;
  id display_link;
  NSTimer *vsync_fallback_timer;
  NSTimer *caret_blink_timer;
  NSTimer *smoke_timeout_timer;
  int32_t in_run_loop;
  int32_t in_app_run_loop;
  int32_t enable_close_interception;
  int32_t in_window_close_delegate;
  int32_t window_close_requested;
  int32_t run_loop_timed_out;
  int32_t smoke_target_frames;
  int32_t run_loop_start_commit_calls;
  int32_t run_loop_start_backing_draws;
  int32_t run_loop_start_blink_ticks;
  int32_t in_surface_recovery;
  int32_t consecutive_surface_recovery_failures;
  int32_t fail_surface_recovery_for_test;
  int32_t disable_display_link_for_test;
  int32_t disable_keyboard_layout_for_test;
  int32_t fail_next_overlay_raster_for_test;

  /* Anti-double-dispatch token for unconsumed performKeyEquivalent: -> keyDown: (F-02, D-02) */
  int32_t key_equiv_dedup_valid;
  NSInteger key_equiv_dedup_window_number;
  NSTimeInterval key_equiv_dedup_timestamp;
  uint16_t key_equiv_dedup_keycode;
  int32_t key_equiv_dedup_mods;
  int32_t key_equiv_dedup_is_repeat;
  /* Deferred post-unwind sync flag set by prism_macos_host_try_handle_key_equivalent (M-03, D-04, N-03) */
  int32_t has_pending_deferred_key_equiv_sync;

  /* Monotonic millisecond clock & active timer/animation driver state (REQ-04, D-04) */
  int32_t use_clock_override;
  int64_t clock_override_ms;
  uint64_t clock_base_ns;
  int64_t last_synced_clock_ms;
  int32_t has_active_timers;

  /* Three-layer flipped NSView sandwich, dual-plane overlay & PRMS slots (D-02) */
  int32_t split_overlay_plane;
  int32_t native_slots_enabled;
  int32_t native_slots_callback_registered;
  int32_t overlay_callback_registered;
  int32_t in_headless_composite_capture;

  PrismNativeSlotContainerView *slot_container_view;
  PrismOverlayHostView *overlay_view;
  NSMutableDictionary<NSNumber *, PrismSlotRecord *> *slot_records;
  prism_native_slot_tree_t native_slot_tree;
  int32_t native_slots_dirty;
  prism_macos_slot_observer_fn slot_observer_fn;
  void *slot_observer_user_data;

  /* Layer 2 transparent persistent overlay backing + optional CAMetalLayer swapchain */
  CGContextRef overlay_backing_cg;
  uint8_t *overlay_backing_pixels;
  size_t overlay_backing_bytes;
  int32_t overlay_phys_width;
  int32_t overlay_phys_height;
  id<MTLTexture> overlay_mtl_texture;
  CAMetalLayer *overlay_mtl_layer;
  id<MTLTexture> overlay_mtl_present_texture;
  uint8_t *overlay_bgra_pixels;
  size_t overlay_bgra_bytes;
  int32_t overlay_present_needs_full_sync;

  /* Layer 2 candidate staging & drawn text IDs (sharing host->text_pool & image_pool) */
  int32_t has_staged_overlay_commit;
  prism_staged_candidate_t staged_overlay_commit;
  uint8_t *staged_overlay_commit_bytes;
  size_t staged_overlay_commit_len;
  int32_t *last_overlay_drawn_ids;
  int32_t last_overlay_drawn_count;
  int32_t last_overlay_drawn_cap;

  /* NSWindow firstResponder KVO focus coordination & anti-oscillation guard */
  PrismFirstResponderObserver *first_responder_observer;
  int32_t active_external_slot_id;
  int32_t pending_focus_native_slot_id;
  int32_t in_focus_sync;

  /* Single-authority deferred lifecycle queue, delegate & non-activating child NSPanel (D-03) */
  prism_macos_deferred_lifecycle_item_t *lifecycle_queue;
  size_t lifecycle_queue_count;
  size_t lifecycle_queue_cap;
  int32_t in_lifecycle_drain;
  prism_macos_host_lifecycle_delegate_t lifecycle_delegate;
  void *lifecycle_ext_user_data;
  prism_macos_host_open_window_with_token_fn lifecycle_on_open_window_with_token;
  prism_macos_host_raise_window_fn lifecycle_on_raise_window;
  prism_macos_host_app_callbacks_t app_callbacks;
  prism_macos_child_popup_dismiss_observer_fn child_popup_dismiss_observer_fn;
  void *child_popup_dismiss_observer_user_data;
  NSMutableDictionary<NSNumber *, PrismChildPopupRecord *> *child_popups;
  NSMutableDictionary<NSNumber *, NSValue *> *child_popup_anchors;
  id child_popup_local_monitor;
  int32_t in_popup_monitor_dispatch;

  /* System effective appearance dedup state (M-03.2 F-04) */
  int32_t has_sent_system_dark;
  int32_t last_sent_system_dark;

  /* Unified mouseMoved: deduplication across Layer 0 PrismHostView & Layer 2 PrismOverlayHostView (D-07) */
  int32_t mouse_moved_dedup_valid;
  const void *mouse_moved_dedup_event_ptr;
  NSInteger mouse_moved_dedup_window_number;
  NSInteger mouse_moved_dedup_event_number;
  NSTimeInterval mouse_moved_dedup_timestamp;
  double mouse_moved_dedup_win_x;
  double mouse_moved_dedup_win_y;
  int32_t mouse_moved_dedup_mods;
  int32_t mouse_moved_dedup_layer_mask;

  /* Last known logical pointer position inside window (for uncovered NativeSurfaceSlot cursor preservation) */
  int32_t has_last_pointer_logical;
  double last_pointer_logical_x;
  double last_pointer_logical_y;
  int32_t was_preserving_external;

  /* Focused editor identity & active OS IME marked tracking (REQ-05, D-05) */
  uint16_t last_focused_editor_key_utf16[PRISM_INTERACTION_KEY_MAX_UTF16];
  int32_t last_focused_editor_key_len;
  int32_t ime_marked_active;
  int32_t in_ime_discard_marked_text;
  int32_t in_os_ime_client_callback;

  /* Telemetry */
  prism_macos_host_stats_t stats;
  int32_t last_ns_event_rc;
};

/* Forward declarations */
static int32_t macos_handle_live_size_or_scale_change(
    prism_macos_host_t *host,
    double new_w,
    double new_h,
    double new_scale);
static int32_t macos_dispatch_input_event(
    prism_macos_host_t *host,
    const prism_host_event_t *event);
static void macos_stop_run_loop_and_wake(prism_macos_host_t *host);
static void macos_invalidate_run_loop_timers(prism_macos_host_t *host, int32_t include_blink);
static int64_t macos_current_clock_ms(const prism_macos_host_t *host);
static int32_t macos_sync_clock_now(prism_macos_host_t *host);
static void macos_refresh_active_timers(prism_macos_host_t *host);
static int32_t macos_smoke_expects_blink(const prism_macos_host_t *host);
static int32_t macos_needs_vsync_driver(const prism_macos_host_t *host);
static void macos_sync_vsync_driver(prism_macos_host_t *host);
static void macos_sync_caret_blink_timer(prism_macos_host_t *host);
static void macos_reset_focused_editor_tracking(prism_macos_host_t *host);
static int32_t macos_is_ime_event_tag(int32_t tag);
static void macos_sync_editor_focus_state(
    prism_macos_host_t *host,
    const prism_interaction_state_t *istate,
    int32_t is_direct_ime_event);
static void macos_sync_focused_editor_and_blink(prism_macos_host_t *host);
static void macos_apply_interaction_state_focus_pullback(
    prism_macos_host_t *host,
    const prism_interaction_state_t *istate);
static void macos_pull_focus_to_base_view_silent(prism_macos_host_t *host);
static int32_t macos_find_external_slot_for_responder(
    const prism_macos_host_t *host,
    NSResponder *responder);
static void macos_sync_sandwich_subview_frames(prism_macos_host_t *host);
static void macos_sync_native_slots_post_frame(prism_macos_host_t *host);
static void macos_discard_deferred_lifecycle_queue(prism_macos_host_t *host);
static void macos_drain_deferred_lifecycle(prism_macos_host_t *host);
static void macos_sync_child_popup_frames(prism_macos_host_t *host);
static void macos_sync_child_popup_local_monitor(prism_macos_host_t *host);
static void macos_teardown_child_popups(prism_macos_host_t *host);
static void macos_free_overlay_backing(prism_macos_host_t *host);
static int macos_overlay_backing_matches_host(const prism_macos_host_t *host);
static int32_t allocate_overlay_backing_surface(prism_macos_host_t *host);
static void macos_present_overlay_metal_layer(prism_macos_host_t *host);
static void macos_clear_staged_overlay_buffer(prism_macos_host_t *host);
static int32_t macos_tick_vsync_with_recovery(prism_macos_host_t *host, int32_t *out_rendered);
static void macos_apply_appearance(prism_macos_host_t *host, prism_macos_appearance_t appearance);
static void macos_sync_system_appearance(prism_macos_host_t *host);
static void macos_apply_size_constraints(prism_macos_host_t *host);
static void macos_present_metal_layer(prism_macos_host_t *host);
static void macos_check_smoke_exit(prism_macos_host_t *host);
static void macos_run_loop_vsync_step(prism_macos_host_t *host);
static int32_t apply_teardown_staged(prism_macos_host_t *host);
static void macos_finalize_closed_session(prism_macos_host_t *host);
static void teardown_appkit_and_backing(prism_macos_host_t *host);
static void macos_apply_cursor(prism_macos_host_t *host, int32_t cursor_kind);
static int32_t modifiers_from_ns_flags(NSEventModifierFlags flags);
static void macos_clear_mouse_moved_dedup(prism_macos_host_t *host);
static void macos_dispatch_mouse_moved_once(
    prism_macos_host_t *host,
    NSEvent *event,
    int32_t from_overlay);
static int macos_has_visible_external_slot(const prism_macos_host_t *host);
static int macos_point_hits_uncovered_native_slot(
    prism_macos_host_t *host,
    NSPoint view_pt);
static void macos_record_pointer_position_from_event(
    prism_macos_host_t *host,
    const prism_host_event_t *event);

static int32_t ensure_i32_array_cap(int32_t **buf, int32_t *cap, int32_t needed) {
  if (needed <= 0) {
    return PRISM_OK;
  }
  if (*cap >= needed && *buf != NULL) {
    return PRISM_OK;
  }
  int32_t next_cap = (*cap > 0) ? *cap : 64;
  while (next_cap < needed) {
    if (next_cap > INT32_MAX / 2) {
      next_cap = needed;
      break;
    }
    next_cap *= 2;
  }
  int32_t *next = (int32_t *)realloc(*buf, (size_t)next_cap * sizeof(int32_t));
  if (next == NULL) {
    return PRISM_ERR_OUT_OF_MEMORY;
  }
  *buf = next;
  *cap = next_cap;
  return PRISM_OK;
}

static int32_t clamp_nsuint_to_i32(NSUInteger v) {
  if (v > (NSUInteger)INT32_MAX) {
    return INT32_MAX;
  }
  return (int32_t)v;
}

static int32_t macos_pasteboard_write_utf16(
    prism_macos_host_t *host,
    const uint16_t *text_utf16,
    int32_t text_utf16_len) {
  if (host == NULL || host->pasteboard == nil || text_utf16_len < 0) {
    return PRISM_ERR_INVALID_ARG;
  }
  if (text_utf16_len > 0 && text_utf16 == NULL) {
    return PRISM_ERR_INVALID_ARG;
  }
  @autoreleasepool {
    NSString *str = (text_utf16_len > 0)
                        ? [[NSString alloc] initWithCharacters:(const unichar *)text_utf16
                                                        length:(NSUInteger)text_utf16_len]
                        : @"";
    if (str == nil) {
      return PRISM_ERR_OUT_OF_MEMORY;
    }
    [host->pasteboard clearContents];
    BOOL ok = [host->pasteboard setString:str forType:NSPasteboardTypeString];
    return ok ? PRISM_OK : PRISM_ERR_NOT_AVAILABLE;
  }
}

static int32_t macos_pasteboard_read_utf16(
    const prism_macos_host_t *host,
    uint16_t *out_utf16,
    int32_t out_cap,
    int32_t *out_len) {
  if (host == NULL || host->pasteboard == nil || out_len == NULL || out_cap < 0) {
    return PRISM_ERR_INVALID_ARG;
  }
  *out_len = 0;
  @autoreleasepool {
    NSString *str = [host->pasteboard stringForType:NSPasteboardTypeString];
    if (str == nil) {
      return PRISM_ERR_NOT_AVAILABLE;
    }
    NSUInteger ulen = [str length];
    if (ulen > (NSUInteger)PRISM_HOST_EVENT_MAX_UTF16_LEN) {
      return PRISM_ERR_INVALID_VALUE;
    }
    int32_t len32 = (int32_t)ulen;
    *out_len = len32;
    if (len32 == 0) {
      return PRISM_OK;
    }
    if (out_utf16 == NULL || out_cap < len32) {
      return PRISM_ERR_BUFFER_TOO_SMALL;
    }
    [str getCharacters:(unichar *)out_utf16 range:NSMakeRange(0, ulen)];
    return PRISM_OK;
  }
}

static int32_t macos_decode_first_unicode_scalar(NSString *str) {
  if (str == nil || [str length] == 0) {
    return 0;
  }
  unichar u0 = [str characterAtIndex:0];
  if (u0 >= 0xD800U && u0 <= 0xDBFFU) {
    if ([str length] >= 2) {
      unichar u1 = [str characterAtIndex:1];
      if (u1 >= 0xDC00U && u1 <= 0xDFFFU) {
        return 0x10000 + (((int32_t)(u0 - 0xD800U)) << 10) + (int32_t)(u1 - 0xDC00U);
      }
    }
    return 0;
  }
  if (u0 >= 0xDC00U && u0 <= 0xDFFFU) {
    return 0;
  }
  if (u0 >= 'A' && u0 <= 'Z') {
    return (int32_t)(u0 - 'A' + 'a');
  }
  return (int32_t)u0;
}

static int macos_map_special_unichar(unichar ch, int32_t *out_tag, int32_t *out_arg) {
  switch (ch) {
    case '\t':
    case 0x0019: /* BackTab (Shift+Tab on macOS) */
      *out_tag = PRISM_KEY_CODE_TAB;
      *out_arg = 0;
      return 1;
    case '\r':
    case '\n':
    case 0x0003: /* Keypad Enter */
      *out_tag = PRISM_KEY_CODE_ENTER;
      *out_arg = 0;
      return 1;
    case 0x001B:
      *out_tag = PRISM_KEY_CODE_ESCAPE;
      *out_arg = 0;
      return 1;
    case ' ':
      *out_tag = PRISM_KEY_CODE_SPACE;
      *out_arg = 0;
      return 1;
    case 0x007F:
    case '\b':
      *out_tag = PRISM_KEY_CODE_BACKSPACE;
      *out_arg = 0;
      return 1;
    case NSDeleteFunctionKey:
      *out_tag = PRISM_KEY_CODE_DELETE;
      *out_arg = 0;
      return 1;
    case NSUpArrowFunctionKey:
      *out_tag = PRISM_KEY_CODE_ARROW_UP;
      *out_arg = 0;
      return 1;
    case NSDownArrowFunctionKey:
      *out_tag = PRISM_KEY_CODE_ARROW_DOWN;
      *out_arg = 0;
      return 1;
    case NSLeftArrowFunctionKey:
      *out_tag = PRISM_KEY_CODE_ARROW_LEFT;
      *out_arg = 0;
      return 1;
    case NSRightArrowFunctionKey:
      *out_tag = PRISM_KEY_CODE_ARROW_RIGHT;
      *out_arg = 0;
      return 1;
    case NSHomeFunctionKey:
      *out_tag = PRISM_KEY_CODE_HOME;
      *out_arg = 0;
      return 1;
    case NSEndFunctionKey:
      *out_tag = PRISM_KEY_CODE_END;
      *out_arg = 0;
      return 1;
    case NSPageUpFunctionKey:
      *out_tag = PRISM_KEY_CODE_PAGE_UP;
      *out_arg = 0;
      return 1;
    case NSPageDownFunctionKey:
      *out_tag = PRISM_KEY_CODE_PAGE_DOWN;
      *out_arg = 0;
      return 1;
    default:
      if (ch >= NSF1FunctionKey && ch <= NSF24FunctionKey) {
        *out_tag = PRISM_KEY_CODE_F;
        *out_arg = (int32_t)(ch - NSF1FunctionKey + 1);
        return 1;
      }
      return 0;
  }
}

static int macos_map_special_keycode(uint16_t kc, int32_t *out_tag, int32_t *out_arg) {
  switch (kc) {
    case 0x30: *out_tag = PRISM_KEY_CODE_TAB; *out_arg = 0; return 1;
    case 0x24:
    case 0x4C: *out_tag = PRISM_KEY_CODE_ENTER; *out_arg = 0; return 1;
    case 0x35: *out_tag = PRISM_KEY_CODE_ESCAPE; *out_arg = 0; return 1;
    case 0x31: *out_tag = PRISM_KEY_CODE_SPACE; *out_arg = 0; return 1;
    case 0x33: *out_tag = PRISM_KEY_CODE_BACKSPACE; *out_arg = 0; return 1;
    case 0x75: *out_tag = PRISM_KEY_CODE_DELETE; *out_arg = 0; return 1;
    case 0x7E: *out_tag = PRISM_KEY_CODE_ARROW_UP; *out_arg = 0; return 1;
    case 0x7D: *out_tag = PRISM_KEY_CODE_ARROW_DOWN; *out_arg = 0; return 1;
    case 0x7B: *out_tag = PRISM_KEY_CODE_ARROW_LEFT; *out_arg = 0; return 1;
    case 0x7C: *out_tag = PRISM_KEY_CODE_ARROW_RIGHT; *out_arg = 0; return 1;
    case 0x73: *out_tag = PRISM_KEY_CODE_HOME; *out_arg = 0; return 1;
    case 0x77: *out_tag = PRISM_KEY_CODE_END; *out_arg = 0; return 1;
    case 0x74: *out_tag = PRISM_KEY_CODE_PAGE_UP; *out_arg = 0; return 1;
    case 0x79: *out_tag = PRISM_KEY_CODE_PAGE_DOWN; *out_arg = 0; return 1;
    case 0x7A: *out_tag = PRISM_KEY_CODE_F; *out_arg = 1; return 1;
    case 0x78: *out_tag = PRISM_KEY_CODE_F; *out_arg = 2; return 1;
    case 0x63: *out_tag = PRISM_KEY_CODE_F; *out_arg = 3; return 1;
    case 0x76: *out_tag = PRISM_KEY_CODE_F; *out_arg = 4; return 1;
    case 0x60: *out_tag = PRISM_KEY_CODE_F; *out_arg = 5; return 1;
    case 0x61: *out_tag = PRISM_KEY_CODE_F; *out_arg = 6; return 1;
    case 0x62: *out_tag = PRISM_KEY_CODE_F; *out_arg = 7; return 1;
    case 0x64: *out_tag = PRISM_KEY_CODE_F; *out_arg = 8; return 1;
    case 0x65: *out_tag = PRISM_KEY_CODE_F; *out_arg = 9; return 1;
    case 0x6D: *out_tag = PRISM_KEY_CODE_F; *out_arg = 10; return 1;
    case 0x67: *out_tag = PRISM_KEY_CODE_F; *out_arg = 11; return 1;
    case 0x6F: *out_tag = PRISM_KEY_CODE_F; *out_arg = 12; return 1;
    case 0x69: *out_tag = PRISM_KEY_CODE_F; *out_arg = 13; return 1;
    case 0x6B: *out_tag = PRISM_KEY_CODE_F; *out_arg = 14; return 1;
    case 0x71: *out_tag = PRISM_KEY_CODE_F; *out_arg = 15; return 1;
    case 0x6A: *out_tag = PRISM_KEY_CODE_F; *out_arg = 16; return 1;
    case 0x40: *out_tag = PRISM_KEY_CODE_F; *out_arg = 17; return 1;
    case 0x4F: *out_tag = PRISM_KEY_CODE_F; *out_arg = 18; return 1;
    case 0x50: *out_tag = PRISM_KEY_CODE_F; *out_arg = 19; return 1;
    case 0x5A: *out_tag = PRISM_KEY_CODE_F; *out_arg = 20; return 1;
    default: return 0;
  }
}

static int32_t macos_ansi_unshifted_scalar_for_keycode(uint16_t kc) {
  switch (kc) {
    case 0x00: return 'a';
    case 0x01: return 's';
    case 0x02: return 'd';
    case 0x03: return 'f';
    case 0x04: return 'h';
    case 0x05: return 'g';
    case 0x06: return 'z';
    case 0x07: return 'x';
    case 0x08: return 'c';
    case 0x09: return 'v';
    case 0x0B: return 'b';
    case 0x0C: return 'q';
    case 0x0D: return 'w';
    case 0x0E: return 'e';
    case 0x0F: return 'r';
    case 0x10: return 'y';
    case 0x11: return 't';
    case 0x12: return '1';
    case 0x13: return '2';
    case 0x14: return '3';
    case 0x15: return '4';
    case 0x16: return '6';
    case 0x17: return '5';
    case 0x18: return '=';
    case 0x19: return '9';
    case 0x1A: return '7';
    case 0x1B: return '-';
    case 0x1C: return '8';
    case 0x1D: return '0';
    case 0x1E: return ']';
    case 0x1F: return 'o';
    case 0x20: return 'u';
    case 0x21: return '[';
    case 0x22: return 'i';
    case 0x23: return 'p';
    case 0x25: return 'l';
    case 0x26: return 'j';
    case 0x27: return '\'';
    case 0x28: return 'k';
    case 0x29: return ';';
    case 0x2A: return '\\';
    case 0x2B: return ',';
    case 0x2C: return '/';
    case 0x2D: return 'n';
    case 0x2E: return 'm';
    case 0x2F: return '.';
    case 0x32: return '`';
    default: return 0;
  }
}

static int32_t macos_translate_keycode_from_input_source(
    TISInputSourceRef source,
    uint16_t kc) {
  if (source == NULL) {
    return 0;
  }
  CFDataRef layout_data =
      (CFDataRef)TISGetInputSourceProperty(source, kTISPropertyUnicodeKeyLayoutData);
  if (layout_data == NULL || CFDataGetLength(layout_data) <= 0) {
    return 0;
  }
  const UCKeyboardLayout *layout = (const UCKeyboardLayout *)CFDataGetBytePtr(layout_data);
  if (layout == NULL) {
    return 0;
  }
  UInt32 dead_key_state = 0;
  UniChar chars[4];
  UniCharCount actual_len = 0;
  OSStatus st = UCKeyTranslate(
      layout,
      kc,
      kUCKeyActionDown,
      0, /* modifierKeyState = 0: strip Shift / Cmd / Ctrl / Option */
      LMGetKbdType(),
      kUCKeyTranslateNoDeadKeysBit,
      &dead_key_state,
      4,
      &actual_len,
      chars);
  if (st != noErr || actual_len < 1) {
    return 0;
  }
  UniChar u0 = chars[0];
  if (u0 >= 0xD800U && u0 <= 0xDBFFU) {
    if (actual_len >= 2 && chars[1] >= 0xDC00U && chars[1] <= 0xDFFFU) {
      return 0x10000 +
             (((int32_t)(u0 - 0xD800U)) << 10) +
             (int32_t)(chars[1] - 0xDC00U);
    }
    return 0;
  }
  if (u0 < 0x0020U || u0 == 0x007FU || (u0 >= 0xDC00U && u0 <= 0xDFFFU)) {
    return 0;
  }
  if (u0 >= 'A' && u0 <= 'Z') {
    u0 = (UniChar)(u0 - 'A' + 'a');
  }
  return (int32_t)u0;
}

static int32_t macos_unshifted_base_scalar_for_keycode(
    const prism_macos_host_t *host,
    uint16_t kc) {
  int32_t scalar = 0;
  if (host == NULL || !host->disable_keyboard_layout_for_test) {
    TISInputSourceRef source = TISCopyCurrentKeyboardLayoutInputSource();
    if (source != NULL) {
      scalar = macos_translate_keycode_from_input_source(source, kc);
      CFRelease(source);
    }
    if (scalar == 0) {
      TISInputSourceRef ascii_source = TISCopyCurrentASCIICapableKeyboardLayoutInputSource();
      if (ascii_source != NULL) {
        scalar = macos_translate_keycode_from_input_source(ascii_source, kc);
        CFRelease(ascii_source);
      }
    }
  }
  if (scalar == 0) {
    scalar = macos_ansi_unshifted_scalar_for_keycode(kc);
  }
  return scalar;
}

static void macos_clear_key_equiv_dedup(prism_macos_host_t *host) {
  if (host == NULL) {
    return;
  }
  host->key_equiv_dedup_valid = 0;
  host->key_equiv_dedup_window_number = 0;
  host->key_equiv_dedup_timestamp = 0.0;
  host->key_equiv_dedup_keycode = 0;
  host->key_equiv_dedup_mods = 0;
  host->key_equiv_dedup_is_repeat = 0;
}

static void macos_record_key_equiv_dedup(
    prism_macos_host_t *host,
    NSEvent *event,
    int32_t mods) {
  if (host == NULL || event == nil) {
    return;
  }
  host->key_equiv_dedup_valid = 1;
  host->key_equiv_dedup_window_number = [event windowNumber];
  host->key_equiv_dedup_timestamp = [event timestamp];
  host->key_equiv_dedup_keycode = [event keyCode];
  host->key_equiv_dedup_mods = mods;
  host->key_equiv_dedup_is_repeat = [event isARepeat] ? 1 : 0;
}

static int macos_matches_key_equiv_dedup(
    const prism_macos_host_t *host,
    NSEvent *event,
    int32_t mods) {
  if (host == NULL || event == nil || !host->key_equiv_dedup_valid) {
    return 0;
  }
  return (host->key_equiv_dedup_window_number == [event windowNumber]) &&
         (host->key_equiv_dedup_timestamp == [event timestamp]) &&
         (host->key_equiv_dedup_keycode == [event keyCode]) &&
         (host->key_equiv_dedup_mods == mods) &&
         (host->key_equiv_dedup_is_repeat == ([event isARepeat] ? 1 : 0));
}

static int macos_consume_matching_key_equiv_dedup(
    prism_macos_host_t *host,
    NSEvent *event,
    int32_t mods) {
  if (host == NULL || event == nil || !host->key_equiv_dedup_valid) {
    return 0;
  }
  int matched = macos_matches_key_equiv_dedup(host, event, mods);
  macos_clear_key_equiv_dedup(host);
  return matched;
}

static int macos_is_printable_ns_text(NSString *str) {
  if (str == nil || [str length] == 0) {
    return 0;
  }
  unichar u0 = [str characterAtIndex:0];
  if (u0 < 0x0020U || u0 == 0x007FU || (u0 >= 0xF700U && u0 <= 0xF8FFU)) {
    return 0;
  }
  return 1;
}

static void macos_build_ns_key_event(
    const prism_macos_host_t *host,
    NSEvent *event,
    int32_t key_kind,
    uint16_t stack_buf[64],
    uint16_t **out_heap_buf,
    prism_host_event_t *out_ev,
    int32_t *out_tag,
    int32_t *out_arg,
    int32_t *out_mods,
    int32_t *out_text_len,
    uint16_t *out_first_utf16) {
  *out_heap_buf = NULL;
  int32_t mods = modifiers_from_ns_flags([event modifierFlags]);
  NSString *chars_ign = [event charactersIgnoringModifiers];
  NSString *chars = [event characters];
  uint16_t kc = [event keyCode];

  int32_t tag = PRISM_KEY_CODE_NAMED;
  int32_t arg = 0;
  int matched = 0;
  int has_chars_ign = (chars_ign != nil && [chars_ign length] > 0) ? 1 : 0;

  /*
   * 1. Check well-known special characters from `charactersIgnoringModifiers` first.
   * Only fall back to `characters` when `charactersIgnoringModifiers` is empty, so
   * AppKit `Ctrl+<key>` ASCII control codes in `characters` (0x03/0x08/0x09/0x0A/
   * 0x0D/0x19/0x1B/0x7F) never hijack base keys into Enter/Backspace/Tab/Escape (DEF-04).
   */
  if (has_chars_ign && [chars_ign length] == 1) {
    matched = macos_map_special_unichar([chars_ign characterAtIndex:0], &tag, &arg);
  }
  if (!matched && !has_chars_ign && chars != nil && [chars length] == 1) {
    matched = macos_map_special_unichar([chars characterAtIndex:0], &tag, &arg);
  }
  /* 2. Check hardware macOS virtual keyCode for non-character special keys. */
  if (!matched) {
    matched = macos_map_special_keycode(kc, &tag, &arg);
  }
  int has_shortcut_mod =
      (mods & (PRISM_MODIFIER_CTRL | PRISM_MODIFIER_META)) != 0;

  /* 3. Otherwise treat as character key if we have a valid scalar. */
  if (!matched) {
    int32_t scalar = 0;
    /*
     * F-02 (D-02): When a shortcut modifier (Cmd or Ctrl) is combined with Shift,
     * AppKit's `charactersIgnoringModifiers` still applies Shift to punctuation
     * (e.g. `Cmd+Shift+[` -> "{"). Query the unshifted base key via Carbon
     * `UCKeyTranslate` (falling back to ANSI virtual keycodes when layout data
     * is unavailable) while keeping `mods.shift() == true`.
     */
    if (has_shortcut_mod && (mods & PRISM_MODIFIER_SHIFT) != 0) {
      scalar = macos_unshifted_base_scalar_for_keycode(host, kc);
    }
    if (scalar == 0) {
      scalar = macos_decode_first_unicode_scalar(chars_ign);
    }
    if (scalar == 0) {
      scalar = macos_decode_first_unicode_scalar(chars);
    }
    if (scalar > 0) {
      tag = PRISM_KEY_CODE_CHAR;
      arg = scalar;
    } else {
      tag = PRISM_KEY_CODE_NAMED;
      arg = 0;
    }
  }

  /* Populate UTF-16 text payload for non-shortcut printable input (Space / Char, including Option+<key>). */
  uint16_t *heap_buf = NULL;
  const uint16_t *text_ptr = NULL;
  int32_t text_len = 0;

  if (!has_shortcut_mod && key_kind != PRISM_KEY_KIND_UP) {
    if (tag == PRISM_KEY_CODE_SPACE) {
      if (macos_is_printable_ns_text(chars)) {
        NSUInteger ulen = [chars length];
        if (ulen > 0 && ulen <= (NSUInteger)PRISM_HOST_EVENT_MAX_UTF16_LEN) {
          text_len = (int32_t)ulen;
          if (text_len <= 64) {
            [chars getCharacters:(unichar *)stack_buf range:NSMakeRange(0, ulen)];
            text_ptr = stack_buf;
          } else {
            heap_buf = (uint16_t *)malloc((size_t)text_len * sizeof(uint16_t));
            if (heap_buf != NULL) {
              [chars getCharacters:(unichar *)heap_buf range:NSMakeRange(0, ulen)];
              text_ptr = heap_buf;
            } else {
              text_len = 0;
            }
          }
        }
      }
      if (text_len == 0) {
        stack_buf[0] = (uint16_t)' ';
        text_ptr = stack_buf;
        text_len = 1;
      }
    } else if (tag == PRISM_KEY_CODE_CHAR && macos_is_printable_ns_text(chars)) {
      NSUInteger ulen = [chars length];
      if (ulen > 0 && ulen <= (NSUInteger)PRISM_HOST_EVENT_MAX_UTF16_LEN) {
        text_len = (int32_t)ulen;
        if (text_len <= 64) {
          [chars getCharacters:(unichar *)stack_buf range:NSMakeRange(0, ulen)];
          text_ptr = stack_buf;
        } else {
          heap_buf = (uint16_t *)malloc((size_t)text_len * sizeof(uint16_t));
          if (heap_buf != NULL) {
            [chars getCharacters:(unichar *)heap_buf range:NSMakeRange(0, ulen)];
            text_ptr = heap_buf;
          } else {
            text_len = 0;
          }
        }
      }
    }
  }

  *out_heap_buf = heap_buf;
  *out_ev = prism_event_key(key_kind, tag, arg, mods, text_ptr, text_len);
  if (out_tag != NULL) *out_tag = tag;
  if (out_arg != NULL) *out_arg = arg;
  if (out_mods != NULL) *out_mods = mods;
  if (out_text_len != NULL) *out_text_len = text_len;
  if (out_first_utf16 != NULL) {
    *out_first_utf16 = (text_len > 0 && text_ptr != NULL) ? text_ptr[0] : 0;
  }
}

static int32_t macos_dispatch_ns_key_event(
    prism_macos_host_t *host,
    NSEvent *event,
    int32_t key_kind) {
  if (host == NULL || event == NULL) {
    return PRISM_ERR_INVALID_ARG;
  }
  uint16_t stack_buf[64];
  uint16_t *heap_buf = NULL;
  prism_host_event_t ev;
  int32_t tag = PRISM_KEY_CODE_NAMED;
  int32_t arg = 0;
  int32_t mods = 0;
  int32_t text_len = 0;
  uint16_t first_utf16 = 0;
  macos_build_ns_key_event(
      host,
      event,
      key_kind,
      stack_buf,
      &heap_buf,
      &ev,
      &tag,
      &arg,
      &mods,
      &text_len,
      &first_utf16);
  host->stats.ns_key_events_handled += 1;
  host->stats.last_key_event_kind = key_kind;
  host->stats.last_key_event_tag = tag;
  host->stats.last_key_event_arg = arg;
  host->stats.last_key_event_mods = mods;
  host->stats.last_key_event_text_len = text_len;
  host->stats.last_key_event_first_utf16 = first_utf16;
  int32_t rc = macos_dispatch_input_event(host, &ev);
  free(heap_buf);
  host->last_ns_event_rc = rc;
  return rc;
}

/* ---- Helpers: AppKit cursor mapping & modifier translation ---- */

static NSCursor *ns_cursor_for_kind(int32_t cursor_kind) {
  switch (cursor_kind) {
    case PRISM_CURSOR_POINTING_HAND:
      return [NSCursor pointingHandCursor];
    case PRISM_CURSOR_IBEAM:
      return [NSCursor IBeamCursor];
    case PRISM_CURSOR_RESIZE_EW:
      return [NSCursor resizeLeftRightCursor];
    case PRISM_CURSOR_RESIZE_NS:
      return [NSCursor resizeUpDownCursor];
    case PRISM_CURSOR_ARROW:
    default:
      return [NSCursor arrowCursor];
  }
}

static int32_t modifiers_from_ns_flags(NSEventModifierFlags flags) {
  int32_t out = 0;
  if ((flags & NSEventModifierFlagShift) != 0) out |= PRISM_MODIFIER_SHIFT;
  if ((flags & NSEventModifierFlagControl) != 0) out |= PRISM_MODIFIER_CTRL;
  if ((flags & NSEventModifierFlagOption) != 0) out |= PRISM_MODIFIER_ALT;
  if ((flags & NSEventModifierFlagCommand) != 0) out |= PRISM_MODIFIER_META;
  return out;
}

static NSEventModifierFlags ns_flags_from_modifiers(int32_t modifiers) {
  NSEventModifierFlags flags = 0;
  if ((modifiers & PRISM_MODIFIER_SHIFT) != 0) flags |= NSEventModifierFlagShift;
  if ((modifiers & PRISM_MODIFIER_CTRL) != 0) flags |= NSEventModifierFlagControl;
  if ((modifiers & PRISM_MODIFIER_ALT) != 0) flags |= NSEventModifierFlagOption;
  if ((modifiers & PRISM_MODIFIER_META) != 0) flags |= NSEventModifierFlagCommand;
  return flags;
}

typedef enum prism_macos_standard_edit_shortcut_kind {
  PRISM_MACOS_EDIT_SHORTCUT_NONE = 0,
  PRISM_MACOS_EDIT_SHORTCUT_READONLY_ALLOWED = 1, /* Cmd+A, Cmd+C */
  PRISM_MACOS_EDIT_SHORTCUT_MUTATING = 2,         /* Cmd+X, Cmd+V, Cmd+Z, Cmd+Shift+Z */
  PRISM_MACOS_EDIT_SHORTCUT_REDO_Y = 3            /* Cmd+Y (can_redo gated) */
} prism_macos_standard_edit_shortcut_kind_t;

static prism_macos_standard_edit_shortcut_kind_t prism_macos_classify_standard_edit_shortcut(
    NSEvent *event) {
  if (event == nil || [event type] != NSEventTypeKeyDown) {
    return PRISM_MACOS_EDIT_SHORTCUT_NONE;
  }
  int32_t mods = modifiers_from_ns_flags([event modifierFlags]);
  if ((mods & PRISM_MODIFIER_META) == 0 ||
      (mods & (PRISM_MODIFIER_CTRL | PRISM_MODIFIER_ALT)) != 0) {
    return PRISM_MACOS_EDIT_SHORTCUT_NONE;
  }
  int has_shift = ((mods & PRISM_MODIFIER_SHIFT) != 0) ? 1 : 0;

  NSString *chars_ign = [event charactersIgnoringModifiers];
  NSString *chars = [event characters];
  unichar ch = 0;
  if (chars_ign != nil && [chars_ign length] == 1) {
    ch = [chars_ign characterAtIndex:0];
  } else if (chars != nil && [chars length] == 1) {
    ch = [chars characterAtIndex:0];
  } else {
    return PRISM_MACOS_EDIT_SHORTCUT_NONE;
  }
  if (ch >= 'A' && ch <= 'Z') {
    ch = (unichar)(ch - 'A' + 'a');
  }
  if (has_shift) {
    return (ch == 'z') ? PRISM_MACOS_EDIT_SHORTCUT_MUTATING : PRISM_MACOS_EDIT_SHORTCUT_NONE;
  }
  switch (ch) {
    case 'a':
    case 'c':
      return PRISM_MACOS_EDIT_SHORTCUT_READONLY_ALLOWED;
    case 'v':
    case 'x':
    case 'z':
      return PRISM_MACOS_EDIT_SHORTCUT_MUTATING;
    case 'y':
      return PRISM_MACOS_EDIT_SHORTCUT_REDO_Y;
    default:
      return PRISM_MACOS_EDIT_SHORTCUT_NONE;
  }
}

int prism_macos_host_should_route_standard_edit_shortcut(
    const prism_macos_host_t *host,
    NSEvent *event) {
  if (host == NULL || host->session_closed || host->session_destroyed ||
      host->window_handle == PRISM_INVALID_WINDOW_HANDLE) {
    return 0;
  }
  prism_macos_standard_edit_shortcut_kind_t kind =
      prism_macos_classify_standard_edit_shortcut(event);
  if (kind == PRISM_MACOS_EDIT_SHORTCUT_NONE) {
    return 0;
  }
  prism_interaction_state_t istate;
  memset(&istate, 0, sizeof(istate));
  if (prism_bridge_window_query_interaction_state(host->window_handle, &istate) != PRISM_OK) {
    return 0;
  }
  switch (kind) {
    case PRISM_MACOS_EDIT_SHORTCUT_READONLY_ALLOWED:
      return (istate.has_focused_editor != 0 || istate.has_focused_readonly_editor != 0) ? 1 : 0;
    case PRISM_MACOS_EDIT_SHORTCUT_MUTATING:
      return (istate.has_focused_editor != 0) ? 1 : 0;
    case PRISM_MACOS_EDIT_SHORTCUT_REDO_Y:
      return (istate.has_focused_editor != 0 && istate.focused_editor_can_redo != 0) ? 1 : 0;
    default:
      return 0;
  }
}

void prism_macos_host_dispatch_editor_priority_shortcut(
    prism_macos_host_t *host,
    NSEvent *event) {
  if (host == NULL || event == nil || host->session_closed || host->session_destroyed) {
    return;
  }
  host->stats.editor_priority_shortcuts_handled += 1;
  if (host->view != nil) {
    [(NSResponder *)host->view keyDown:event];
  } else {
    int32_t kind = [event isARepeat] ? PRISM_KEY_KIND_REPEAT : PRISM_KEY_KIND_DOWN;
    (void)macos_dispatch_ns_key_event(host, event, kind);
  }
}

static void ensure_ns_app_initialized(int is_onscreen) {
  static dispatch_once_t once_token;
  dispatch_once(&once_token, ^{
    @autoreleasepool {
      NSApplication *app = [NSApplication sharedApplication];
      if (!is_onscreen) {
        /*
         * Avoid Dock icon or GUI focus stealing in headless CI/offscreen test
         * runs. Never transition a bundled onscreen .app through Prohibited
         * first, as LaunchServices delivers an async hide event (`isHidden=YES`)
         * on the next `[NSApp run]` that orders out onscreen windows and stalls
         * CADisplayLink.
         */
        [app setActivationPolicy:NSApplicationActivationPolicyProhibited];
      }
    }
  });
}

/* ---- Lightweight NSWindow subclass supporting deterministic headless DPI (N-03) ---- */

@interface PrismHostWindow : NSWindow
@property(nonatomic, assign) BOOL hasOverrideBackingScale;
@property(nonatomic, assign) CGFloat overrideBackingScaleFactor;
@property(nonatomic, assign) NSInteger performKeyEquivalentDepth;
@end

@implementation PrismHostWindow

- (CGFloat)backingScaleFactor {
  if (self.hasOverrideBackingScale && self.overrideBackingScaleFactor > 0.0) {
    return self.overrideBackingScaleFactor;
  }
  return [super backingScaleFactor];
}

- (nullable id)accessibilityFocusedUIElement {
  NSView *cv = [self contentView];
  if (cv != nil) {
    id focused = [cv accessibilityFocusedUIElement];
    if (focused != nil && focused != cv && focused != self) {
      return focused;
    }
  }
  return [super accessibilityFocusedUIElement];
}

- (BOOL)performKeyEquivalent:(NSEvent *)event {
  NSView *cv = [self contentView];
  if (cv != nil && [cv performKeyEquivalent:event]) {
    return YES;
  }
  self.performKeyEquivalentDepth += 1;
  BOOL handled = [super performKeyEquivalent:event];
  if (self.performKeyEquivalentDepth > 0) {
    self.performKeyEquivalentDepth -= 1;
  }
  return handled;
}

@end

/* ---- ARC-safe RunLoop / CADisplayLink / NSTimer driver (D-03) ---- */

@interface PrismRunLoopDriver : NSObject
@property(nonatomic, assign) prism_macos_host_t *host;
- (void)onDisplayLink:(id)sender;
- (void)onVsyncFallbackTimer:(NSTimer *)timer;
- (void)onCaretBlinkTimer:(NSTimer *)timer;
- (void)onSmokeTimeoutTimer:(NSTimer *)timer;
@end

@implementation PrismRunLoopDriver

- (void)onDisplayLink:(id)sender {
  (void)sender;
  prism_macos_host_t *h = self.host;
  if (h == NULL) return;
  h->stats.display_link_ticks += 1;
  if (h->app_callbacks.on_window_did_vsync_tick != NULL) {
    h->app_callbacks.on_window_did_vsync_tick(h->app_callbacks.user_data, h, 1);
  }
  macos_run_loop_vsync_step(h);
}

- (void)onVsyncFallbackTimer:(NSTimer *)timer {
  (void)timer;
  prism_macos_host_t *h = self.host;
  if (h == NULL) return;
  h->stats.fallback_timer_ticks += 1;
  if (h->app_callbacks.on_window_did_vsync_tick != NULL) {
    h->app_callbacks.on_window_did_vsync_tick(h->app_callbacks.user_data, h, 0);
  }
  macos_run_loop_vsync_step(h);
}

- (void)onCaretBlinkTimer:(NSTimer *)timer {
  (void)timer;
  prism_macos_host_t *h = self.host;
  if (h == NULL || h->session_closed || h->session_destroyed ||
      h->window_handle == PRISM_INVALID_WINDOW_HANDLE) {
    return;
  }
  if (!h->window_has_focus || !h->has_focused_editor || h->caret_blink_interval_ms <= 0) {
    macos_sync_caret_blink_timer(h);
    return;
  }
  if (!h->in_host_callback) {
    prism_interaction_state_t istate;
    if (prism_bridge_window_query_interaction_state(h->window_handle, &istate) == PRISM_OK) {
      macos_sync_editor_focus_state(h, &istate, 0);
      if (!h->has_focused_editor) {
        macos_sync_caret_blink_timer(h);
        return;
      }
    }
  }
  h->stats.caret_blink_ticks += 1;
  prism_host_event_t ev = prism_event_caret_blink_tick();
  h->last_ns_event_rc = macos_dispatch_input_event(h, &ev);
  macos_check_smoke_exit(h);
}

- (void)onSmokeTimeoutTimer:(NSTimer *)timer {
  (void)timer;
  prism_macos_host_t *h = self.host;
  if (h == NULL) return;
  h->run_loop_timed_out = 1;
  h->stats.run_loop_timed_out = 1;
  macos_stop_run_loop_and_wake(h);
}

@end

/* ---- NSWindowDelegate for Live Resize & windowDidChangeBackingProperties: (D-05, N-03) ---- */

@interface PrismWindowDelegate : NSObject <NSWindowDelegate>
@property(nonatomic, assign) prism_macos_host_t *host;
@end

@implementation PrismWindowDelegate

- (void)windowWillStartLiveResize:(NSNotification *)notification {
  (void)notification;
  prism_macos_host_t *h = self.host;
  if (h == NULL) return;
  h->stats.live_resize_start_count += 1;
  h->in_live_resize = 1;
}

- (void)windowDidMove:(NSNotification *)notification {
  (void)notification;
  prism_macos_host_t *h = self.host;
  if (h == NULL || h->session_closed || h->session_destroyed || h->window == nil) {
    return;
  }
  macos_sync_child_popup_frames(h);
}

- (void)windowDidResize:(NSNotification *)notification {
  (void)notification;
  prism_macos_host_t *h = self.host;
  if (h == NULL) return;
  h->stats.delegate_did_resize_count += 1;
  if (h->session_closed || h->session_destroyed ||
      h->window == nil || h->window_handle == PRISM_INVALID_WINDOW_HANDLE) {
    return;
  }
  if (h->in_programmatic_resize) {
    macos_sync_child_popup_frames(h);
    return;
  }
  NSSize csize = [h->window contentRectForFrameRect:[h->window frame]].size;
  double scale = (double)[h->window backingScaleFactor];
  (void)macos_handle_live_size_or_scale_change(h, (double)csize.width, (double)csize.height, scale);
}

- (void)windowDidEndLiveResize:(NSNotification *)notification {
  (void)notification;
  prism_macos_host_t *h = self.host;
  if (h == NULL) return;
  h->stats.live_resize_end_count += 1;
  h->in_live_resize = 0;
}

- (void)windowDidChangeBackingProperties:(NSNotification *)notification {
  (void)notification;
  prism_macos_host_t *h = self.host;
  if (h == NULL) return;
  h->stats.backing_properties_change_count += 1;
  if (h->session_closed || h->session_destroyed ||
      h->window == nil || h->window_handle == PRISM_INVALID_WINDOW_HANDLE) {
    return;
  }
  if (h->in_programmatic_resize) {
    macos_sync_child_popup_frames(h);
    return;
  }
  NSSize csize = [h->window contentRectForFrameRect:[h->window frame]].size;
  double new_scale = (double)[h->window backingScaleFactor];
  (void)macos_handle_live_size_or_scale_change(
      h, (double)csize.width, (double)csize.height, new_scale);
}

- (void)windowDidBecomeKey:(NSNotification *)notification {
  (void)notification;
  prism_macos_host_t *h = self.host;
  if (h == NULL || h->session_closed || h->session_destroyed) {
    return;
  }
  h->window_has_focus = 1;
  if (macos_sync_clock_now(h) == 1) {
    h->needs_frame = 1;
  }
  macos_refresh_active_timers(h);
  if (h->menu != NULL) {
    prism_macos_menu_note_window_became_key(h->menu);
    prism_macos_menu_activate_main_menu(h->menu);
  }
  macos_sync_focused_editor_and_blink(h);
  macos_sync_vsync_driver(h);
  if (h->app_callbacks.on_window_became_key != NULL) {
    h->app_callbacks.on_window_became_key(h->app_callbacks.user_data, h);
  }
}

- (NSSize)windowWillResize:(NSWindow *)sender toSize:(NSSize)frameSize {
  prism_macos_host_t *h = self.host;
  if (h == NULL || sender == nil) {
    return frameSize;
  }
  NSRect proposed = NSMakeRect(0.0, 0.0, frameSize.width, frameSize.height);
  NSRect content = [sender contentRectForFrameRect:proposed];
  double cw = (double)content.size.width;
  double ch = (double)content.size.height;
  if (h->min_logical_width > 0.0 && cw < h->min_logical_width) cw = h->min_logical_width;
  if (h->max_logical_width > 0.0 && cw > h->max_logical_width) cw = h->max_logical_width;
  if (h->min_logical_height > 0.0 && ch < h->min_logical_height) ch = h->min_logical_height;
  if (h->max_logical_height > 0.0 && ch > h->max_logical_height) ch = h->max_logical_height;
  NSRect clamped_frame = [sender frameRectForContentRect:NSMakeRect(0.0, 0.0, (CGFloat)cw, (CGFloat)ch)];
  return clamped_frame.size;
}

- (BOOL)windowShouldClose:(NSWindow *)sender {
  (void)sender;
  prism_macos_host_t *h = self.host;
  if (h == NULL) {
    return YES;
  }
  h->in_window_close_delegate += 1;
  BOOL should_close = YES;
  if (h->enable_close_interception != 0) {
    if (h->session_closed || h->session_destroyed ||
        h->window_handle == PRISM_INVALID_WINDOW_HANDLE) {
      h->window_close_requested = 1;
      h->stats.window_close_requested = 1;
      macos_finalize_closed_session(h);
      if (h->in_run_loop) {
        macos_stop_run_loop_and_wake(h);
      }
      should_close = YES;
    } else if (h->in_host_callback > 0) {
      h->stats.reentrancy_errors += 1;
      should_close = NO;
    } else {
      prism_host_event_t ev = prism_event_close_requested();
      h->stats.close_requested_events_sent += 1;
      int32_t rc;
      if (h->defer_frame_commit || h->has_staged_commit) {
        rc = prism_macos_host_dispatch_event_only(h, &ev);
      } else {
        rc = prism_macos_host_dispatch_event(h, &ev);
      }
      (void)rc;
      if (!h->session_closed && !h->session_destroyed) {
        /* MoonBit close interceptor vetoed close: keep window alive and interactive. */
        h->stats.close_requested_vetoed_count += 1;
        if (h->app_callbacks.on_window_close_vetoed != NULL) {
          h->app_callbacks.on_window_close_vetoed(h->app_callbacks.user_data, h);
        }
        should_close = NO;
      } else {
        /* MoonBit approved close and macos_finalize_closed_session already ran cleanly. */
        h->stats.close_requested_approved_count += 1;
        if (h->app_callbacks.on_window_close_approved != NULL) {
          h->app_callbacks.on_window_close_approved(h->app_callbacks.user_data, h);
        }
        h->window_close_requested = 1;
        h->stats.window_close_requested = 1;
        if (h->in_run_loop) {
          macos_stop_run_loop_and_wake(h);
        }
        should_close = YES;
      }
    }
  } else {
    if (h->menu != NULL) {
      prism_macos_menu_note_window_resigned_key(h->menu);
    }
    h->window_close_requested = 1;
    h->stats.window_close_requested = 1;
    macos_invalidate_run_loop_timers(h, 1);
    if (h->in_run_loop) {
      macos_stop_run_loop_and_wake(h);
    }
    should_close = YES;
  }
  h->in_window_close_delegate -= 1;
  return should_close;
}

- (void)windowWillClose:(NSNotification *)notification {
  (void)notification;
  prism_macos_host_t *h = self.host;
  if (h != NULL) {
    h->in_window_close_delegate += 1;
    if (h->menu != NULL) {
      prism_macos_menu_note_window_resigned_key(h->menu);
    }
    h->window_close_requested = 1;
    h->stats.window_close_requested = 1;
    macos_invalidate_run_loop_timers(h, 1);
    if ((h->in_app_run_loop || h->app_callbacks.on_window_session_closed != NULL) &&
        !h->session_closed && !h->session_destroyed &&
        h->window_handle != PRISM_INVALID_WINDOW_HANDLE && h->in_host_callback == 0) {
      (void)prism_bridge_window_destroy(h->window_handle);
      macos_finalize_closed_session(h);
    }
    if (h->in_run_loop) {
      macos_stop_run_loop_and_wake(h);
    }
    h->in_window_close_delegate -= 1;
  }
}

- (void)windowDidResignKey:(NSNotification *)notification {
  (void)notification;
  prism_macos_host_t *h = self.host;
  if (h == NULL || h->session_closed || h->session_destroyed ||
      h->window_handle == PRISM_INVALID_WINDOW_HANDLE) {
    return;
  }
  h->window_has_focus = 0;
  if (macos_sync_clock_now(h) == 1) {
    h->needs_frame = 1;
  }
  if (h->menu != NULL) {
    prism_macos_menu_note_window_resigned_key(h->menu);
  }
  prism_interaction_state_t istate;
  if (prism_bridge_window_query_interaction_state(h->window_handle, &istate) == PRISM_OK) {
    macos_sync_editor_focus_state(h, &istate, 0);
    if (istate.has_pointer_capture) {
      int32_t pid = (istate.captured_pointer_id >= 0) ? istate.captured_pointer_id : 0;
      prism_host_event_t ev = prism_event_pointer_cancel(pid);
      h->last_ns_event_rc = macos_dispatch_input_event(h, &ev);
    }
  }
  macos_refresh_active_timers(h);
  macos_sync_caret_blink_timer(h);
  macos_sync_vsync_driver(h);
}

@end

/* ---- Custom flipped NSView adopting NSTextInputClient, NSDraggingDestination, keyboard, wheel, drag & cursors ---- */

@interface PrismHostView : NSView <NSTextInputClient, NSDraggingDestination>
@property(nonatomic, assign) prism_macos_host_t *host;
@property(nonatomic, strong) NSCursor *appliedCursor;
@property(nonatomic, strong, nullable) NSTrackingArea *trackingArea;
@property(nonatomic, assign) BOOL useMetalLayer;
@property(nonatomic, strong, nullable) CAMetalLayer *metalLayer;
- (void)removePrismTrackingArea;
@end

static int32_t macos_other_mouse_button_from_number(NSInteger button_number) {
  switch (button_number) {
    case 3:
      return PRISM_MOUSE_BUTTON_BACK;
    case 4:
      return PRISM_MOUSE_BUTTON_FORWARD;
    default:
      return PRISM_MOUSE_BUTTON_MIDDLE;
  }
}

static NSPoint view_point_from_ns_event(
    NSView *view,
    prism_macos_host_t *h,
    NSEvent *event) {
  if ([event window] != nil || [event windowNumber] != 0) {
    return [view convertPoint:[event locationInWindow] fromView:nil];
  }
  if (h != NULL && h->window != nil) {
    NSPoint screen_pt = [event locationInWindow];
    NSRect win_r =
        [h->window convertRectFromScreen:NSMakeRect(screen_pt.x, screen_pt.y, 0.0, 0.0)];
    return [view convertPoint:win_r.origin fromView:nil];
  }
  return [view convertPoint:[event locationInWindow] fromView:nil];
}

static void record_mouse_button_telemetry(
    prism_macos_host_t *h,
    int32_t btn,
    double logical_x,
    double logical_y,
    int32_t clicks,
    int32_t mods) {
  h->stats.last_mouse_button = btn;
  h->stats.last_mouse_click_count = clicks;
  h->stats.last_mouse_modifiers = mods;
  h->stats.last_mouse_logical_x = logical_x;
  h->stats.last_mouse_logical_y = logical_y;
  if (btn == PRISM_MOUSE_BUTTON_BACK) {
    h->stats.ns_back_button_events_handled += 1;
  } else if (btn == PRISM_MOUSE_BUTTON_FORWARD) {
    h->stats.ns_forward_button_events_handled += 1;
  } else if (btn == PRISM_MOUSE_BUTTON_MIDDLE) {
    h->stats.ns_middle_button_events_handled += 1;
  }
}

@implementation PrismHostView

- (instancetype)initWithFrame:(NSRect)frameRect {
  self = [super initWithFrame:frameRect];
  if (self != nil) {
    _host = NULL;
    _appliedCursor = [NSCursor arrowCursor];
    _trackingArea = nil;
    _useMetalLayer = NO;
    _metalLayer = nil;
    [self registerForDraggedTypes:@[ NSPasteboardTypeFileURL, NSPasteboardTypeString ]];
  }
  return self;
}

- (CALayer *)makeBackingLayer {
  if (self.useMetalLayer) {
    CAMetalLayer *layer = [CAMetalLayer layer];
    self.metalLayer = layer;
    return layer;
  }
  return [super makeBackingLayer];
}

- (void)drawRect:(NSRect)dirtyRect {
  (void)dirtyRect;
  prism_macos_host_t *h = self.host;
  if (h == NULL || h->session_closed || h->session_destroyed ||
      h->backing_cg == NULL || !h->surface_valid) {
    return;
  }
  if (!h->in_headless_composite_capture &&
      (h->window_mode != PRISM_MACOS_WINDOW_MODE_ONSCREEN ||
       (h->active_backend == PRISM_MACOS_BACKEND_METAL && h->mtl_layer != nil))) {
    return;
  }
  CGContextRef cg = [[NSGraphicsContext currentContext] CGContext];
  if (cg == NULL) {
    return;
  }
  CGImageRef img = CGBitmapContextCreateImage(h->backing_cg);
  if (img == NULL) {
    return;
  }
  NSRect bounds = [self bounds];
  /*
   * PrismHostView is flipped (`isFlipped == YES`, top-left origin, +Y down).
   * `CGContextDrawImage` draws unflipped (+Y up); flip CTM around bounds.size.height
   * so row 0 of `backing_cg` lands at the visual TOP edge (N-02).
   */
  CGContextSaveGState(cg);
  CGContextSetInterpolationQuality(cg, kCGInterpolationNone);
  CGContextTranslateCTM(cg, 0.0, bounds.size.height);
  CGContextScaleCTM(cg, 1.0, -1.0);
  CGContextDrawImage(cg, CGRectMake(0.0, 0.0, bounds.size.width, bounds.size.height), img);
  CGContextRestoreGState(cg);
  CGImageRelease(img);
  if (!h->in_headless_composite_capture) {
    h->stats.cg_draw_rect_frames += 1;
  }
}

- (BOOL)isFlipped {
  return YES;
}

- (BOOL)acceptsFirstResponder {
  return YES;
}

/* ---- NSAccessibility container protocol (D-06: retained scene-graph accessibility subtree) ---- */

- (BOOL)isAccessibilityElement {
  return NO;
}

- (nullable NSArray *)accessibilityChildren {
  prism_macos_host_t *h = self.host;
  if (h == NULL || h->session_closed || h->session_destroyed || h->a11y == NULL) {
    return @[];
  }
  return prism_macos_a11y_view_children(h->a11y);
}

- (nullable id)accessibilityFocusedUIElement {
  prism_macos_host_t *h = self.host;
  if (h == NULL || h->session_closed || h->session_destroyed || h->a11y == NULL) {
    return nil;
  }
  return prism_macos_a11y_focused_element(h->a11y);
}

- (nullable id)accessibilityHitTest:(NSPoint)point {
  prism_macos_host_t *h = self.host;
  if (h != NULL && !h->session_closed && !h->session_destroyed && h->a11y != NULL) {
    id hit = prism_macos_a11y_hit_test_screen_point(h->a11y, point);
    if (hit != nil) {
      return hit;
    }
  }
  return [super accessibilityHitTest:point];
}

- (void)viewDidChangeEffectiveAppearance {
  [super viewDidChangeEffectiveAppearance];
  prism_macos_host_t *h = self.host;
  if (h == NULL || h->session_closed || h->session_destroyed ||
      h->window_handle == PRISM_INVALID_WINDOW_HANDLE ||
      h->in_host_callback > 0) {
    return;
  }
  h->stats.effective_appearance_change_count += 1;
  macos_sync_system_appearance(h);
}

- (void)removePrismTrackingArea {
  if (self.trackingArea != nil) {
    [self removeTrackingArea:self.trackingArea];
    self.trackingArea = nil;
  }
}

- (void)dealloc {
  [self removePrismTrackingArea];
}

- (void)updateTrackingAreas {
  [super updateTrackingAreas];
  [self removePrismTrackingArea];
  if (self.host == NULL) {
    return;
  }
  NSTrackingAreaOptions opts =
      NSTrackingMouseMoved | NSTrackingMouseEnteredAndExited |
      NSTrackingCursorUpdate |
      NSTrackingActiveAlways | NSTrackingInVisibleRect;
  self.trackingArea = [[NSTrackingArea alloc] initWithRect:NSZeroRect
                                                   options:opts
                                                     owner:self
                                                  userInfo:nil];
  [self addTrackingArea:self.trackingArea];
}

- (void)setFrameSize:(NSSize)newSize {
  [super setFrameSize:newSize];
  prism_macos_host_t *h = self.host;
  if (h == NULL) return;
  h->stats.view_set_frame_size_count += 1;
  macos_sync_sandwich_subview_frames(h);
  if (h->in_programmatic_resize || h->session_closed || h->session_destroyed ||
      h->window == nil || h->window_handle == PRISM_INVALID_WINDOW_HANDLE) {
    return;
  }
  double scale = (double)[h->window backingScaleFactor];
  (void)macos_handle_live_size_or_scale_change(
      h, (double)newSize.width, (double)newSize.height, scale);
}

- (void)resetCursorRects {
  [super resetCursorRects];
  prism_macos_host_t *h = self.host;
  if (self.appliedCursor == nil) {
    return;
  }
  /*
   * When visible Layer-1 ExternalView native slots are active, do not add a
   * full-bounds Layer-0 cursor rect that would clobber external view cursors;
   * per-point cursorUpdate: handles Layer-0 cursor application while skipping
   * uncovered native slot regions (D-07).
   */
  if (h != NULL && macos_has_visible_external_slot(h)) {
    return;
  }
  [self addCursorRect:[self bounds] cursor:self.appliedCursor];
}

- (void)cursorUpdate:(NSEvent *)event {
  prism_macos_host_t *h = self.host;
  if (h == NULL || event == nil || h->session_closed || h->session_destroyed) {
    return;
  }
  NSPoint pt = [self convertPoint:[event locationInWindow] fromView:nil];
  h->has_last_pointer_logical = 1;
  h->last_pointer_logical_x = (double)pt.x;
  h->last_pointer_logical_y = (double)pt.y;
  if (macos_point_hits_uncovered_native_slot(h, pt)) {
    h->stats.native_slot_cursor_preserved_count += 1;
    return;
  }
  h->was_preserving_external = 0;
  if (self.appliedCursor != nil) {
    [self.appliedCursor set];
  }
}

- (void)mouseMoved:(NSEvent *)event {
  prism_macos_host_t *h = self.host;
  if (h == NULL) return;
  macos_dispatch_mouse_moved_once(h, event, 0);
}

- (void)mouseDragged:(NSEvent *)event {
  prism_macos_host_t *h = self.host;
  if (h == NULL) return;
  macos_clear_mouse_moved_dedup(h);
  /* Preserves out-of-bounds / negative logical coordinates during cross-edge dragging. */
  NSPoint pt = view_point_from_ns_event(self, h, event);
  int32_t mods = modifiers_from_ns_flags([event modifierFlags]);
  prism_host_event_t ev = prism_event_pointer_move(0, (double)pt.x, (double)pt.y, mods);
  h->stats.last_mouse_logical_x = (double)pt.x;
  h->stats.last_mouse_logical_y = (double)pt.y;
  h->stats.last_mouse_modifiers = mods;
  h->stats.ns_mouse_events_handled += 1;
  h->last_ns_event_rc = macos_dispatch_input_event(h, &ev);
}

- (void)mouseDown:(NSEvent *)event {
  prism_macos_host_t *h = self.host;
  if (h == NULL) return;
  macos_clear_key_equiv_dedup(h);
  macos_clear_mouse_moved_dedup(h);
  if (h->window != nil && [h->window firstResponder] != self && !h->in_focus_sync) {
    macos_pull_focus_to_base_view_silent(h);
  }
  NSPoint pt = [self convertPoint:[event locationInWindow] fromView:nil];
  int32_t mods = modifiers_from_ns_flags([event modifierFlags]);
  int32_t clicks = (int32_t)[event clickCount];
  if (clicks < 1) clicks = 1;
  prism_host_event_t ev = prism_event_pointer_down(
      0, (double)pt.x, (double)pt.y, PRISM_MOUSE_BUTTON_LEFT, clicks, mods);
  record_mouse_button_telemetry(h, PRISM_MOUSE_BUTTON_LEFT, (double)pt.x, (double)pt.y, clicks, mods);
  h->stats.ns_mouse_events_handled += 1;
  h->last_ns_event_rc = macos_dispatch_input_event(h, &ev);
}

- (void)mouseUp:(NSEvent *)event {
  prism_macos_host_t *h = self.host;
  if (h == NULL) return;
  macos_clear_mouse_moved_dedup(h);
  NSPoint pt = [self convertPoint:[event locationInWindow] fromView:nil];
  int32_t mods = modifiers_from_ns_flags([event modifierFlags]);
  int32_t clicks = (int32_t)[event clickCount];
  if (clicks < 1) clicks = 1;
  prism_host_event_t ev = prism_event_pointer_up(
      0, (double)pt.x, (double)pt.y, PRISM_MOUSE_BUTTON_LEFT, clicks, mods);
  record_mouse_button_telemetry(h, PRISM_MOUSE_BUTTON_LEFT, (double)pt.x, (double)pt.y, clicks, mods);
  h->stats.ns_mouse_events_handled += 1;
  h->last_ns_event_rc = macos_dispatch_input_event(h, &ev);
}

- (void)rightMouseDown:(NSEvent *)event {
  prism_macos_host_t *h = self.host;
  if (h == NULL) return;
  macos_clear_mouse_moved_dedup(h);
  if (h->window != nil && [h->window firstResponder] != self && !h->in_focus_sync) {
    macos_pull_focus_to_base_view_silent(h);
  }
  NSPoint pt = [self convertPoint:[event locationInWindow] fromView:nil];
  int32_t mods = modifiers_from_ns_flags([event modifierFlags]);
  int32_t clicks = (int32_t)[event clickCount];
  if (clicks < 1) clicks = 1;
  prism_host_event_t ev = prism_event_pointer_down(
      0, (double)pt.x, (double)pt.y, PRISM_MOUSE_BUTTON_RIGHT, clicks, mods);
  record_mouse_button_telemetry(h, PRISM_MOUSE_BUTTON_RIGHT, (double)pt.x, (double)pt.y, clicks, mods);
  h->stats.ns_mouse_events_handled += 1;
  h->last_ns_event_rc = macos_dispatch_input_event(h, &ev);
}

- (void)rightMouseDragged:(NSEvent *)event {
  [self mouseDragged:event];
}

- (void)rightMouseUp:(NSEvent *)event {
  prism_macos_host_t *h = self.host;
  if (h == NULL) return;
  macos_clear_mouse_moved_dedup(h);
  NSPoint pt = [self convertPoint:[event locationInWindow] fromView:nil];
  int32_t mods = modifiers_from_ns_flags([event modifierFlags]);
  int32_t clicks = (int32_t)[event clickCount];
  if (clicks < 1) clicks = 1;
  prism_host_event_t ev = prism_event_pointer_up(
      0, (double)pt.x, (double)pt.y, PRISM_MOUSE_BUTTON_RIGHT, clicks, mods);
  record_mouse_button_telemetry(h, PRISM_MOUSE_BUTTON_RIGHT, (double)pt.x, (double)pt.y, clicks, mods);
  h->stats.ns_mouse_events_handled += 1;
  h->last_ns_event_rc = macos_dispatch_input_event(h, &ev);
}

- (void)otherMouseDown:(NSEvent *)event {
  prism_macos_host_t *h = self.host;
  if (h == NULL) return;
  macos_clear_mouse_moved_dedup(h);
  NSPoint pt = view_point_from_ns_event(self, h, event);
  int32_t btn = macos_other_mouse_button_from_number([event buttonNumber]);
  int32_t mods = modifiers_from_ns_flags([event modifierFlags]);
  int32_t clicks = (int32_t)[event clickCount];
  if (clicks < 1) clicks = 1;
  prism_host_event_t ev = prism_event_pointer_down(
      0, (double)pt.x, (double)pt.y, btn, clicks, mods);
  record_mouse_button_telemetry(h, btn, (double)pt.x, (double)pt.y, clicks, mods);
  h->stats.ns_mouse_events_handled += 1;
  h->last_ns_event_rc = macos_dispatch_input_event(h, &ev);
}

- (void)otherMouseDragged:(NSEvent *)event {
  prism_macos_host_t *h = self.host;
  if (h != NULL) {
    h->stats.last_mouse_button = macos_other_mouse_button_from_number([event buttonNumber]);
    h->stats.ns_other_mouse_drag_events_handled += 1;
  }
  [self mouseDragged:event];
}

- (void)otherMouseUp:(NSEvent *)event {
  prism_macos_host_t *h = self.host;
  if (h == NULL) return;
  macos_clear_mouse_moved_dedup(h);
  NSPoint pt = view_point_from_ns_event(self, h, event);
  int32_t btn = macos_other_mouse_button_from_number([event buttonNumber]);
  int32_t mods = modifiers_from_ns_flags([event modifierFlags]);
  int32_t clicks = (int32_t)[event clickCount];
  if (clicks < 1) clicks = 1;
  prism_host_event_t ev = prism_event_pointer_up(
      0, (double)pt.x, (double)pt.y, btn, clicks, mods);
  record_mouse_button_telemetry(h, btn, (double)pt.x, (double)pt.y, clicks, mods);
  h->stats.ns_mouse_events_handled += 1;
  h->last_ns_event_rc = macos_dispatch_input_event(h, &ev);
}

- (void)mouseExited:(NSEvent *)event {
  (void)event;
  prism_macos_host_t *h = self.host;
  if (h == NULL) return;
  macos_clear_mouse_moved_dedup(h);
  h->has_last_pointer_logical = 0;
  h->was_preserving_external = 0;
  prism_host_event_t ev = prism_event_pointer_leave_viewport(0);
  h->stats.ns_mouse_events_handled += 1;
  h->last_ns_event_rc = macos_dispatch_input_event(h, &ev);
}

- (void)scrollWheel:(NSEvent *)event {
  prism_macos_host_t *h = self.host;
  if (h == NULL) return;
  macos_clear_mouse_moved_dedup(h);
  NSPoint pt = view_point_from_ns_event(self, h, event);

  double raw_dx = (double)[event scrollingDeltaX];
  double raw_dy = (double)[event scrollingDeltaY];
  if (!isfinite(raw_dx)) raw_dx = 0.0;
  if (!isfinite(raw_dy)) raw_dy = 0.0;
  double scale = [event hasPreciseScrollingDeltas] ? 1.0 : kPrismMacosNonPreciseWheelStep;
  /* AppKit scrollingDeltaY < 0 scrolls content downward (increasing top-down scroll_y). */
  double dx = -raw_dx * scale;
  double dy = -raw_dy * scale;
  if (dx == 0.0) dx = 0.0;
  if (dy == 0.0) dy = 0.0;

  int32_t mods = modifiers_from_ns_flags([event modifierFlags]);
  prism_host_event_t ev = prism_event_pointer_wheel(0, (double)pt.x, (double)pt.y, dx, dy, mods);
  h->stats.ns_scroll_events_handled += 1;
  h->last_ns_event_rc = macos_dispatch_input_event(h, &ev);
}

- (BOOL)performKeyEquivalent:(NSEvent *)event {
  NSWindow *win = [self window];
  if ([win isKindOfClass:[PrismHostWindow class]] &&
      ((PrismHostWindow *)win).performKeyEquivalentDepth > 0) {
    return NO;
  }
  prism_macos_host_t *h = self.host;
  if (h == NULL || event == nil || h->session_closed || h->session_destroyed ||
      h->window_handle == PRISM_INVALID_WINDOW_HANDLE) {
    return [super performKeyEquivalent:event];
  }
  /* Segment 1: Focus-priority 7 standard edit shortcuts when an editor is focused. */
  if (prism_macos_host_should_route_standard_edit_shortcut(h, event)) {
    macos_clear_key_equiv_dedup(h);
    prism_macos_host_dispatch_editor_priority_shortcut(h, event);
    return YES;
  }
  if ([event type] == NSEventTypeKeyDown && !h->in_host_callback) {
    int32_t mods = modifiers_from_ns_flags([event modifierFlags]);
    int has_shortcut_mod =
        (mods & (PRISM_MODIFIER_META | PRISM_MODIFIER_CTRL)) != 0;
    if (has_shortcut_mod) {
      /* Segment 2: App-declared NSMenu items take priority (excluding system App menu Hide/Quit). */
      if (h->menu != NULL && prism_macos_menu_perform_app_key_equivalent(h->menu, event)) {
        macos_clear_key_equiv_dedup(h);
        return YES;
      }
      /* Segment 3: Dispatch non-menu Cmd/Ctrl shortcuts to MoonBit and honor last_key_handled. */
      int skip_for_ime_ctrl = 0;
      if ((mods & PRISM_MODIFIER_META) == 0) {
        prism_interaction_state_t istate;
        memset(&istate, 0, sizeof(istate));
        if (prism_bridge_window_query_interaction_state(h->window_handle, &istate) == PRISM_OK &&
            istate.has_focused_editor != 0 && istate.has_marked_text != 0) {
          skip_for_ime_ctrl = 1;
        }
      }
      if (!skip_for_ime_ctrl) {
        if (macos_matches_key_equiv_dedup(h, event, mods)) {
          return [super performKeyEquivalent:event];
        }
        macos_clear_key_equiv_dedup(h);
        int32_t kind = [event isARepeat] ? PRISM_KEY_KIND_REPEAT : PRISM_KEY_KIND_DOWN;
        int32_t rc = macos_dispatch_ns_key_event(h, event, kind);
        int32_t handled_rc = PRISM_ERR_STALE_WINDOW;
        if (!h->session_closed && !h->session_destroyed &&
            h->window_handle != PRISM_INVALID_WINDOW_HANDLE) {
          handled_rc = prism_bridge_window_last_key_handled(h->window_handle);
        }
        if (handled_rc == 1 || (rc == PRISM_OK && h->session_closed)) {
          macos_clear_key_equiv_dedup(h);
          return YES;
        }
        if (rc == PRISM_OK) {
          macos_record_key_equiv_dedup(h, event, mods);
        }
      }
    }
  }
  return [super performKeyEquivalent:event];
}

- (void)keyDown:(NSEvent *)event {
  prism_macos_host_t *h = self.host;
  if (h == NULL || event == NULL) return;
  int32_t mods = modifiers_from_ns_flags([event modifierFlags]);
  if (macos_consume_matching_key_equiv_dedup(h, event, mods)) {
    h->stats.key_equiv_dedup_suppressed_count += 1;
    h->last_ns_event_rc = PRISM_OK;
    return;
  }
  int32_t kind = [event isARepeat] ? PRISM_KEY_KIND_REPEAT : PRISM_KEY_KIND_DOWN;

  int route_to_ime = 0;
  if (!h->session_closed && !h->session_destroyed &&
      h->window_handle != PRISM_INVALID_WINDOW_HANDLE &&
      !h->in_ime_keydown_dispatch) {
    prism_interaction_state_t istate;
    memset(&istate, 0, sizeof(istate));
    if (prism_bridge_window_query_interaction_state(h->window_handle, &istate) == PRISM_OK &&
        istate.has_focused_editor != 0) {
      int has_cmd_or_ctrl = (mods & (PRISM_MODIFIER_META | PRISM_MODIFIER_CTRL)) != 0;
      int is_synthetic_special_without_ign = 0;
      if (istate.has_marked_text == 0) {
        NSString *chars_ign = [event charactersIgnoringModifiers];
        NSString *chars = [event characters];
        if ((chars_ign == nil || [chars_ign length] == 0) &&
            chars != nil && [chars length] == 1) {
          unichar ch = [chars characterAtIndex:0];
          int32_t tmp_tag = 0;
          int32_t tmp_arg = 0;
          if (ch != ' ' && macos_map_special_unichar(ch, &tmp_tag, &tmp_arg)) {
            is_synthetic_special_without_ign = 1;
          }
        }
      }
      if (istate.has_marked_text != 0 ||
          (!has_cmd_or_ctrl && !is_synthetic_special_without_ign)) {
        route_to_ime = 1;
      }
    }
  }

  if (route_to_ime) {
    NSTextInputContext *ctx = [self inputContext];
    if (ctx != nil) {
      h->in_ime_keydown_dispatch = 1;
      h->ime_keydown_consumed_text = 0;
      h->ime_keydown_saw_command = 0;
      h->stats.ns_ime_keydown_routed_count += 1;
      BOOL handled = [ctx handleEvent:event];
      int32_t consumed_text = h->ime_keydown_consumed_text;
      int32_t saw_command = h->ime_keydown_saw_command;
      h->in_ime_keydown_dispatch = 0;
      h->ime_keydown_consumed_text = 0;
      h->ime_keydown_saw_command = 0;

      if (saw_command) {
        (void)macos_dispatch_ns_key_event(h, event, kind);
        return;
      }
      if (consumed_text) {
        return;
      }
      if (!handled) {
        (void)macos_dispatch_ns_key_event(h, event, kind);
        return;
      }
      h->last_ns_event_rc = PRISM_OK;
      return;
    }
  }

  (void)macos_dispatch_ns_key_event(h, event, kind);
}

- (void)keyUp:(NSEvent *)event {
  prism_macos_host_t *h = self.host;
  if (h == NULL) return;
  macos_clear_key_equiv_dedup(h);
  (void)macos_dispatch_ns_key_event(h, event, PRISM_KEY_KIND_UP);
}

/* ---- NSTextInputClient full native IME protocol (D-05, self-drawn scene-graph editor) ---- */

- (void)setMarkedText:(id)string
        selectedRange:(NSRange)selectedRange
     replacementRange:(NSRange)replacementRange {
  prism_macos_host_t *h = self.host;
  if (h == NULL) return;
  if (h->in_ime_keydown_dispatch) {
    h->ime_keydown_consumed_text = 1;
  }
  NSString *str = @"";
  if ([string isKindOfClass:[NSAttributedString class]]) {
    str = [(NSAttributedString *)string string];
  } else if ([string isKindOfClass:[NSString class]]) {
    str = (NSString *)string;
  }
  NSUInteger ulen = [str length];
  if (ulen > (NSUInteger)PRISM_HOST_EVENT_MAX_UTF16_LEN) {
    h->last_ns_event_rc = PRISM_ERR_INVALID_VALUE;
    return;
  }
  uint16_t stack_buf[256];
  uint16_t *buf = stack_buf;
  int32_t len32 = (int32_t)ulen;
  if (len32 > 256) {
    buf = (uint16_t *)malloc((size_t)len32 * sizeof(uint16_t));
    if (buf == NULL) {
      h->last_ns_event_rc = PRISM_ERR_OUT_OF_MEMORY;
      return;
    }
  }
  if (len32 > 0) {
    [str getCharacters:(unichar *)buf range:NSMakeRange(0, ulen)];
  }
  int32_t sub_start = (selectedRange.location == NSNotFound)
                          ? 0
                          : clamp_nsuint_to_i32(selectedRange.location);
  int32_t sub_len = (selectedRange.location == NSNotFound)
                        ? 0
                        : clamp_nsuint_to_i32(selectedRange.length);
  int32_t rep_start = (replacementRange.location == NSNotFound)
                          ? PRISM_IME_NO_REPLACEMENT
                          : clamp_nsuint_to_i32(replacementRange.location);
  int32_t rep_len = (replacementRange.location == NSNotFound)
                        ? 0
                        : clamp_nsuint_to_i32(replacementRange.length);
  prism_host_event_t ev = prism_event_ime_set_marked_text(
      (len32 > 0) ? buf : NULL, len32, sub_start, sub_len, rep_start, rep_len);
  h->stats.ns_ime_events_handled += 1;
  h->in_os_ime_client_callback += 1;
  h->last_ns_event_rc = macos_dispatch_input_event(h, &ev);
  h->in_os_ime_client_callback -= 1;
  if (buf != stack_buf) {
    free(buf);
  }
}

- (void)insertText:(id)string replacementRange:(NSRange)replacementRange {
  prism_macos_host_t *h = self.host;
  if (h == NULL) return;
  if (h->in_ime_keydown_dispatch) {
    h->ime_keydown_consumed_text = 1;
  }
  NSString *str = @"";
  if ([string isKindOfClass:[NSAttributedString class]]) {
    str = [(NSAttributedString *)string string];
  } else if ([string isKindOfClass:[NSString class]]) {
    str = (NSString *)string;
  }
  NSUInteger ulen = [str length];
  if (ulen > (NSUInteger)PRISM_HOST_EVENT_MAX_UTF16_LEN) {
    h->last_ns_event_rc = PRISM_ERR_INVALID_VALUE;
    return;
  }
  uint16_t stack_buf[256];
  uint16_t *buf = stack_buf;
  int32_t len32 = (int32_t)ulen;
  if (len32 > 256) {
    buf = (uint16_t *)malloc((size_t)len32 * sizeof(uint16_t));
    if (buf == NULL) {
      h->last_ns_event_rc = PRISM_ERR_OUT_OF_MEMORY;
      return;
    }
  }
  if (len32 > 0) {
    [str getCharacters:(unichar *)buf range:NSMakeRange(0, ulen)];
  }
  int32_t rep_start = (replacementRange.location == NSNotFound)
                          ? PRISM_IME_NO_REPLACEMENT
                          : clamp_nsuint_to_i32(replacementRange.location);
  int32_t rep_len = (replacementRange.location == NSNotFound)
                        ? 0
                        : clamp_nsuint_to_i32(replacementRange.length);
  prism_host_event_t ev =
      prism_event_ime_insert_text((len32 > 0) ? buf : NULL, len32, rep_start, rep_len);
  h->stats.ns_ime_events_handled += 1;
  h->in_os_ime_client_callback += 1;
  h->last_ns_event_rc = macos_dispatch_input_event(h, &ev);
  h->in_os_ime_client_callback -= 1;
  if (buf != stack_buf) {
    free(buf);
  }
}

- (void)unmarkText {
  prism_macos_host_t *h = self.host;
  if (h == NULL || h->in_ime_discard_marked_text) return;
  if (h->in_ime_keydown_dispatch) {
    h->ime_keydown_consumed_text = 1;
  }
  prism_host_event_t ev = prism_event_ime_unmark_text();
  h->stats.ns_ime_events_handled += 1;
  h->in_os_ime_client_callback += 1;
  h->last_ns_event_rc = macos_dispatch_input_event(h, &ev);
  h->in_os_ime_client_callback -= 1;
}

- (BOOL)hasMarkedText {
  prism_macos_host_t *h = self.host;
  if (h == NULL || h->session_closed || h->session_destroyed ||
      h->window_handle == PRISM_INVALID_WINDOW_HANDLE) {
    return NO;
  }
  prism_interaction_state_t istate;
  if (prism_bridge_window_query_interaction_state(h->window_handle, &istate) != PRISM_OK) {
    return NO;
  }
  return istate.has_marked_text != 0 ? YES : NO;
}

- (NSRange)markedRange {
  prism_macos_host_t *h = self.host;
  if (h == NULL || h->session_closed || h->session_destroyed ||
      h->window_handle == PRISM_INVALID_WINDOW_HANDLE) {
    return NSMakeRange(NSNotFound, 0);
  }
  prism_interaction_state_t istate;
  if (prism_bridge_window_query_interaction_state(h->window_handle, &istate) != PRISM_OK ||
      istate.has_marked_text == 0 || istate.marked_start < 0 || istate.marked_len < 0) {
    return NSMakeRange(NSNotFound, 0);
  }
  return NSMakeRange((NSUInteger)istate.marked_start, (NSUInteger)istate.marked_len);
}

- (NSRange)selectedRange {
  prism_macos_host_t *h = self.host;
  if (h == NULL || h->session_closed || h->session_destroyed ||
      h->window_handle == PRISM_INVALID_WINDOW_HANDLE) {
    return NSMakeRange(NSNotFound, 0);
  }
  prism_interaction_state_t istate;
  if (prism_bridge_window_query_interaction_state(h->window_handle, &istate) != PRISM_OK ||
      istate.has_focused_editor == 0 || istate.selected_start < 0 || istate.selected_len < 0) {
    return NSMakeRange(NSNotFound, 0);
  }
  return NSMakeRange((NSUInteger)istate.selected_start, (NSUInteger)istate.selected_len);
}

- (nullable NSAttributedString *)attributedSubstringForProposedRange:(NSRange)range
                                                        actualRange:(nullable NSRangePointer)actualRange {
  prism_macos_host_t *h = self.host;
  if (h == NULL || h->session_closed || h->session_destroyed ||
      h->window_handle == PRISM_INVALID_WINDOW_HANDLE ||
      range.location == NSNotFound) {
    if (actualRange != NULL) {
      *actualRange = NSMakeRange(NSNotFound, 0);
    }
    return nil;
  }
  int32_t start32 = clamp_nsuint_to_i32(range.location);
  int32_t len32 = clamp_nsuint_to_i32(range.length);
  prism_ime_substring_result_t res;
  memset(&res, 0, sizeof(res));

  uint16_t stack_buf[256];
  uint16_t *buf = stack_buf;
  int32_t cap = 256;
  int32_t rc = prism_bridge_window_query_ime_substring(
      h->window_handle, start32, len32, &res, buf, cap);
  if (rc == PRISM_ERR_BUFFER_TOO_SMALL && res.valid && res.utf16_len > 0) {
    buf = (uint16_t *)malloc((size_t)res.utf16_len * sizeof(uint16_t));
    if (buf == NULL) {
      if (actualRange != NULL) *actualRange = NSMakeRange(NSNotFound, 0);
      return nil;
    }
    cap = res.utf16_len;
    rc = prism_bridge_window_query_ime_substring(
        h->window_handle, start32, len32, &res, buf, cap);
  }
  if (rc != PRISM_OK || !res.valid) {
    if (buf != stack_buf) free(buf);
    if (actualRange != NULL) *actualRange = NSMakeRange(NSNotFound, 0);
    return nil;
  }
  if (actualRange != NULL) {
    *actualRange = NSMakeRange((NSUInteger)res.actual_start, (NSUInteger)res.actual_len);
  }
  NSString *str = (res.utf16_len > 0)
                      ? [[NSString alloc] initWithCharacters:(const unichar *)buf
                                                      length:(NSUInteger)res.utf16_len]
                      : @"";
  if (buf != stack_buf) {
    free(buf);
  }
  if (str == nil) {
    return nil;
  }
  return [[NSAttributedString alloc] initWithString:str];
}

- (NSRect)firstRectForCharacterRange:(NSRange)range
                         actualRange:(nullable NSRangePointer)actualRange {
  prism_macos_host_t *h = self.host;
  if (h == NULL || h->window == nil || h->session_closed || h->session_destroyed ||
      h->window_handle == PRISM_INVALID_WINDOW_HANDLE ||
      range.location == NSNotFound) {
    if (actualRange != NULL) {
      *actualRange = NSMakeRange(NSNotFound, 0);
    }
    return NSZeroRect;
  }
  if (h->vsync_coalescing && h->needs_frame && !h->in_host_callback &&
      !h->defer_frame_commit && !h->has_staged_commit) {
    h->stats.ime_first_rect_sync_flushes += 1;
    (void)prism_macos_host_render_frame(h);
  }
  int32_t start32 = clamp_nsuint_to_i32(range.location);
  int32_t len32 = clamp_nsuint_to_i32(range.length);
  prism_ime_rect_result_t rect_res;
  memset(&rect_res, 0, sizeof(rect_res));
  int32_t rc = prism_bridge_window_query_ime_rect_for_range(
      h->window_handle, start32, len32, &rect_res);
  if (rc != PRISM_OK || !rect_res.valid) {
    if (actualRange != NULL) {
      *actualRange = NSMakeRange(NSNotFound, 0);
    }
    return NSZeroRect;
  }
  if (actualRange != NULL) {
    *actualRange = NSMakeRange((NSUInteger)rect_res.actual_start, (NSUInteger)rect_res.actual_len);
  }
  /*
   * Scene graph world rect is in flipped view logical coordinates (top-left origin, +Y down).
   * Convert via `[self convertRect:worldRect toView:nil]` -> NSWindow bottom-left (+Y up),
   * then `[window convertRectToScreen:]` -> macOS global screen bottom-left (+Y up) (D-05).
   */
  NSRect world_rect = NSMakeRect(
      (CGFloat)rect_res.world_rect.x,
      (CGFloat)rect_res.world_rect.y,
      (CGFloat)rect_res.world_rect.width,
      (CGFloat)rect_res.world_rect.height);
  NSRect win_rect = [self convertRect:world_rect toView:nil];
  return [h->window convertRectToScreen:win_rect];
}

- (NSUInteger)characterIndexForPoint:(NSPoint)point {
  prism_macos_host_t *h = self.host;
  if (h == NULL || h->window == nil || h->session_closed || h->session_destroyed ||
      h->window_handle == PRISM_INVALID_WINDOW_HANDLE) {
    return NSNotFound;
  }
  if (h->vsync_coalescing && h->needs_frame && !h->in_host_callback &&
      !h->defer_frame_commit && !h->has_staged_commit) {
    (void)prism_macos_host_render_frame(h);
  }
  NSRect win_r = [h->window convertRectFromScreen:NSMakeRect(point.x, point.y, 0.0, 0.0)];
  NSPoint view_pt = [self convertPoint:win_r.origin fromView:nil];
  if (!NSPointInRect(view_pt, [self bounds])) {
    return NSNotFound;
  }
  prism_interaction_state_t istate;
  if (prism_bridge_window_query_interaction_state(h->window_handle, &istate) != PRISM_OK ||
      !istate.has_focused_editor) {
    return NSNotFound;
  }
  h->last_caret_query_shaped_text_id = 0;
  h->last_caret_query_valid = 0;
  memset(&h->last_caret_query_local_rect, 0, sizeof(h->last_caret_query_local_rect));
  prism_ime_rect_result_t r0;
  memset(&r0, 0, sizeof(r0));
  if (prism_bridge_window_query_ime_rect_for_range(h->window_handle, 0, 0, &r0) != PRISM_OK ||
      !r0.valid) {
    return NSNotFound;
  }
  if (h->last_caret_query_valid &&
      h->last_caret_query_shaped_text_id >= PRISM_SHAPED_TEXT_ID_MIN) {
    double sx = (h->last_caret_query_local_rect.width > 1e-6 && r0.world_rect.width > 1e-6)
                    ? (r0.world_rect.width / h->last_caret_query_local_rect.width)
                    : 1.0;
    double sy = (h->last_caret_query_local_rect.height > 1e-6 && r0.world_rect.height > 1e-6)
                    ? (r0.world_rect.height / h->last_caret_query_local_rect.height)
                    : 1.0;
    if (!isfinite(sx) || sx <= 1e-6) sx = 1.0;
    if (!isfinite(sy) || sy <= 1e-6) sy = 1.0;
    double local_x =
        h->last_caret_query_local_rect.x + ((double)view_pt.x - r0.world_rect.x) / sx;
    double local_y =
        h->last_caret_query_local_rect.y + ((double)view_pt.y - r0.world_rect.y) / sy;
    int32_t hit_valid = 0;
    prism_text_hit_result_t hit;
    memset(&hit, 0, sizeof(hit));
    if (prism_macos_text_hit_test_point(
            &h->text_engine,
            h->last_caret_query_shaped_text_id,
            local_x,
            local_y,
            &hit_valid,
            &hit) == PRISM_OK &&
        hit_valid && hit.utf16_offset >= 0) {
      return (NSUInteger)hit.utf16_offset;
    }
  }
  return NSNotFound;
}

- (NSArray<NSAttributedStringKey> *)validAttributesForMarkedText {
  return @[
    NSUnderlineStyleAttributeName,
    NSUnderlineColorAttributeName,
    NSMarkedClauseSegmentAttributeName,
  ];
}

- (void)doCommandBySelector:(SEL)selector {
  prism_macos_host_t *h = self.host;
  if (h == NULL || selector == NULL) return;
  if (h->in_ime_keydown_dispatch) {
    h->ime_keydown_saw_command = 1;
    return;
  }
  int32_t tag = -1;
  int32_t mods = 0;
  if (selector == @selector(deleteBackward:)) {
    tag = PRISM_KEY_CODE_BACKSPACE;
  } else if (selector == @selector(deleteForward:)) {
    tag = PRISM_KEY_CODE_DELETE;
  } else if (selector == @selector(insertNewline:)) {
    tag = PRISM_KEY_CODE_ENTER;
  } else if (selector == @selector(insertTab:)) {
    tag = PRISM_KEY_CODE_TAB;
  } else if (selector == @selector(insertBacktab:)) {
    tag = PRISM_KEY_CODE_TAB;
    mods = PRISM_MODIFIER_SHIFT;
  } else if (selector == @selector(cancelOperation:)) {
    tag = PRISM_KEY_CODE_ESCAPE;
  } else if (selector == @selector(moveLeft:)) {
    tag = PRISM_KEY_CODE_ARROW_LEFT;
  } else if (selector == @selector(moveRight:)) {
    tag = PRISM_KEY_CODE_ARROW_RIGHT;
  } else if (selector == @selector(moveLeftAndModifySelection:)) {
    tag = PRISM_KEY_CODE_ARROW_LEFT;
    mods = PRISM_MODIFIER_SHIFT;
  } else if (selector == @selector(moveRightAndModifySelection:)) {
    tag = PRISM_KEY_CODE_ARROW_RIGHT;
    mods = PRISM_MODIFIER_SHIFT;
  } else if (selector == @selector(moveUp:)) {
    tag = PRISM_KEY_CODE_ARROW_UP;
  } else if (selector == @selector(moveDown:)) {
    tag = PRISM_KEY_CODE_ARROW_DOWN;
  } else if (selector == @selector(moveToBeginningOfLine:)) {
    tag = PRISM_KEY_CODE_HOME;
  } else if (selector == @selector(moveToEndOfLine:)) {
    tag = PRISM_KEY_CODE_END;
  }
  if (tag >= 0) {
    prism_host_event_t ev = prism_event_key(PRISM_KEY_KIND_DOWN, tag, 0, mods, NULL, 0);
    h->stats.ns_key_events_handled += 1;
    h->last_ns_event_rc = macos_dispatch_input_event(h, &ev);
  }
}

/* ---- NSDraggingDestination native OS drag-and-drop protocol (D-05, R4) ---- */

static int32_t prism_effects_from_ns_drag_op(NSDragOperation mask) {
  int32_t out = PRISM_DROP_EFFECT_NONE;
  if ((mask & NSDragOperationCopy) != 0) out |= PRISM_DROP_EFFECT_COPY;
  if ((mask & NSDragOperationMove) != 0) out |= PRISM_DROP_EFFECT_MOVE;
  if ((mask & NSDragOperationLink) != 0) out |= PRISM_DROP_EFFECT_LINK;
  return out;
}

static NSDragOperation ns_drag_op_from_prism_effect(int32_t effect) {
  switch (effect) {
    case PRISM_DROP_EFFECT_COPY:
      return NSDragOperationCopy;
    case PRISM_DROP_EFFECT_MOVE:
      return NSDragOperationMove;
    case PRISM_DROP_EFFECT_LINK:
      return NSDragOperationLink;
    case PRISM_DROP_EFFECT_NONE:
    default:
      return NSDragOperationNone;
  }
}

typedef struct macos_drag_payload_buf {
  int32_t data_kind;
  uint16_t *text_buf;
  int32_t text_len;
  uint16_t **path_bufs;
  prism_utf16_slice_t *path_slices;
  int32_t path_count;
} macos_drag_payload_buf_t;

static void macos_drag_payload_free(macos_drag_payload_buf_t *p) {
  if (p == NULL) {
    return;
  }
  free(p->text_buf);
  if (p->path_bufs != NULL) {
    for (int32_t i = 0; i < p->path_count; i++) {
      free(p->path_bufs[i]);
    }
    free(p->path_bufs);
  }
  free(p->path_slices);
  memset(p, 0, sizeof(*p));
}

static int32_t macos_extract_drag_payload(
    NSPasteboard *pb,
    macos_drag_payload_buf_t *out_payload) {
  memset(out_payload, 0, sizeof(*out_payload));
  if (pb == nil) {
    return PRISM_OK;
  }

  /* 1. Extract local file URLs (NSPasteboardTypeFileURL -> POSIX path UTF-16). */
  NSDictionary *url_opts = @{NSPasteboardURLReadingFileURLsOnlyKey : @YES};
  NSArray *urls = [pb readObjectsForClasses:@[ [NSURL class] ] options:url_opts];
  if (urls != nil && [urls count] > 0) {
    NSUInteger ucount = [urls count];
    if (ucount > (NSUInteger)PRISM_HOST_EVENT_MAX_DRAG_PATHS) {
      ucount = (NSUInteger)PRISM_HOST_EVENT_MAX_DRAG_PATHS;
    }
    out_payload->path_bufs = (uint16_t **)calloc(ucount, sizeof(uint16_t *));
    out_payload->path_slices = (prism_utf16_slice_t *)calloc(ucount, sizeof(prism_utf16_slice_t));
    if (out_payload->path_bufs == NULL || out_payload->path_slices == NULL) {
      macos_drag_payload_free(out_payload);
      return PRISM_ERR_OUT_OF_MEMORY;
    }
    int32_t valid_n = 0;
    for (NSUInteger i = 0; i < ucount; i++) {
      id obj = urls[i];
      if (![obj isKindOfClass:[NSURL class]]) {
        continue;
      }
      NSURL *url = (NSURL *)obj;
      NSString *pstr = [url isFileURL] ? [url path] : [url absoluteString];
      if (pstr == nil || [pstr length] == 0) {
        continue;
      }
      NSUInteger plen = [pstr length];
      if (plen > (NSUInteger)PRISM_HOST_EVENT_MAX_UTF16_LEN) {
        continue;
      }
      uint16_t *buf = (uint16_t *)malloc(plen * sizeof(uint16_t));
      if (buf == NULL) {
        out_payload->path_count = valid_n;
        macos_drag_payload_free(out_payload);
        return PRISM_ERR_OUT_OF_MEMORY;
      }
      [pstr getCharacters:(unichar *)buf range:NSMakeRange(0, plen)];
      out_payload->path_bufs[valid_n] = buf;
      out_payload->path_slices[valid_n].units = buf;
      out_payload->path_slices[valid_n].len = (int32_t)plen;
      valid_n += 1;
    }
    out_payload->path_count = valid_n;
    if (valid_n > 0) {
      out_payload->data_kind |= PRISM_DRAG_DATA_FILES;
    }
  }

  /* 2. Extract plain Unicode text (NSPasteboardTypeString -> UTF-16). */
  NSString *text = [pb stringForType:NSPasteboardTypeString];
  if (text != nil && [text length] > 0) {
    NSUInteger tlen = [text length];
    if (tlen <= (NSUInteger)PRISM_HOST_EVENT_MAX_UTF16_LEN) {
      uint16_t *tbuf = (uint16_t *)malloc(tlen * sizeof(uint16_t));
      if (tbuf == NULL) {
        macos_drag_payload_free(out_payload);
        return PRISM_ERR_OUT_OF_MEMORY;
      }
      [text getCharacters:(unichar *)tbuf range:NSMakeRange(0, tlen)];
      out_payload->text_buf = tbuf;
      out_payload->text_len = (int32_t)tlen;
      out_payload->data_kind |= PRISM_DRAG_DATA_TEXT;
    }
  }
  return PRISM_OK;
}

- (BOOL)wantsPeriodicDraggingUpdates {
  return NO;
}

- (NSDragOperation)draggingEntered:(id<NSDraggingInfo>)sender {
  prism_macos_host_t *h = self.host;
  if (h == NULL || h->session_closed || h->session_destroyed ||
      h->window_handle == PRISM_INVALID_WINDOW_HANDLE || sender == nil) {
    return NSDragOperationNone;
  }
  NSPoint pt = [self convertPoint:[sender draggingLocation] fromView:nil];
  int32_t allowed = prism_effects_from_ns_drag_op([sender draggingSourceOperationMask]);
  int32_t mods = modifiers_from_ns_flags([NSEvent modifierFlags]);
  macos_drag_payload_buf_t payload;
  if (macos_extract_drag_payload([sender draggingPasteboard], &payload) != PRISM_OK) {
    h->last_ns_event_rc = PRISM_ERR_OUT_OF_MEMORY;
    return NSDragOperationNone;
  }
  prism_host_event_t ev = prism_event_drag_enter(
      (double)pt.x,
      (double)pt.y,
      allowed,
      payload.data_kind,
      mods,
      payload.text_buf,
      payload.text_len,
      payload.path_slices,
      payload.path_count);
  h->stats.ns_drag_events_handled += 1;
  int32_t rc = macos_dispatch_input_event(h, &ev);
  macos_drag_payload_free(&payload);
  h->last_ns_event_rc = rc;
  if (rc != PRISM_OK) {
    return NSDragOperationNone;
  }
  prism_drag_feedback_t fb;
  if (prism_bridge_window_query_drag_feedback(h->window_handle, &fb) != PRISM_OK) {
    return NSDragOperationNone;
  }
  return ns_drag_op_from_prism_effect(fb.drop_effect);
}

- (NSDragOperation)draggingUpdated:(id<NSDraggingInfo>)sender {
  prism_macos_host_t *h = self.host;
  if (h == NULL || h->session_closed || h->session_destroyed ||
      h->window_handle == PRISM_INVALID_WINDOW_HANDLE || sender == nil) {
    return NSDragOperationNone;
  }
  NSPoint pt = [self convertPoint:[sender draggingLocation] fromView:nil];
  int32_t allowed = prism_effects_from_ns_drag_op([sender draggingSourceOperationMask]);
  int32_t mods = modifiers_from_ns_flags([NSEvent modifierFlags]);
  macos_drag_payload_buf_t payload;
  if (macos_extract_drag_payload([sender draggingPasteboard], &payload) != PRISM_OK) {
    h->last_ns_event_rc = PRISM_ERR_OUT_OF_MEMORY;
    return NSDragOperationNone;
  }
  prism_host_event_t ev = prism_event_drag_over(
      (double)pt.x,
      (double)pt.y,
      allowed,
      payload.data_kind,
      mods,
      payload.text_buf,
      payload.text_len,
      payload.path_slices,
      payload.path_count);
  h->stats.ns_drag_events_handled += 1;
  int32_t rc = macos_dispatch_input_event(h, &ev);
  macos_drag_payload_free(&payload);
  h->last_ns_event_rc = rc;
  if (rc != PRISM_OK) {
    return NSDragOperationNone;
  }
  prism_drag_feedback_t fb;
  if (prism_bridge_window_query_drag_feedback(h->window_handle, &fb) != PRISM_OK) {
    return NSDragOperationNone;
  }
  return ns_drag_op_from_prism_effect(fb.drop_effect);
}

- (void)draggingExited:(nullable id<NSDraggingInfo>)sender {
  (void)sender;
  prism_macos_host_t *h = self.host;
  if (h == NULL || h->session_closed || h->session_destroyed ||
      h->window_handle == PRISM_INVALID_WINDOW_HANDLE) {
    return;
  }
  prism_host_event_t ev = prism_event_drag_leave();
  h->stats.ns_drag_events_handled += 1;
  h->last_ns_event_rc = macos_dispatch_input_event(h, &ev);
}

- (BOOL)prepareForDragOperation:(id<NSDraggingInfo>)sender {
  (void)sender;
  prism_macos_host_t *h = self.host;
  return (h != NULL && !h->session_closed && !h->session_destroyed &&
          h->window_handle != PRISM_INVALID_WINDOW_HANDLE)
             ? YES
             : NO;
}

- (BOOL)performDragOperation:(id<NSDraggingInfo>)sender {
  prism_macos_host_t *h = self.host;
  if (h == NULL || h->session_closed || h->session_destroyed ||
      h->window_handle == PRISM_INVALID_WINDOW_HANDLE || sender == nil) {
    return NO;
  }
  NSPoint pt = [self convertPoint:[sender draggingLocation] fromView:nil];
  int32_t allowed = prism_effects_from_ns_drag_op([sender draggingSourceOperationMask]);
  int32_t mods = modifiers_from_ns_flags([NSEvent modifierFlags]);
  macos_drag_payload_buf_t payload;
  if (macos_extract_drag_payload([sender draggingPasteboard], &payload) != PRISM_OK) {
    h->last_ns_event_rc = PRISM_ERR_OUT_OF_MEMORY;
    return NO;
  }
  prism_host_event_t ev = prism_event_drag_drop(
      (double)pt.x,
      (double)pt.y,
      allowed,
      payload.data_kind,
      mods,
      payload.text_buf,
      payload.text_len,
      payload.path_slices,
      payload.path_count);
  h->stats.ns_drag_events_handled += 1;
  int32_t rc = macos_dispatch_input_event(h, &ev);
  macos_drag_payload_free(&payload);
  h->last_ns_event_rc = rc;
  if (rc != PRISM_OK) {
    return NO;
  }
  prism_drag_feedback_t fb;
  if (prism_bridge_window_query_drag_feedback(h->window_handle, &fb) != PRISM_OK) {
    return NO;
  }
  return (fb.last_drop_accepted != 0) ? YES : NO;
}

@end

/* ---- Three-layer flipped NSView sandwich classes & firstResponder KVO observer (D-02) ---- */

@interface PrismSlotClipView : NSView
@property(nonatomic, assign) int32_t slotId;
@end

@implementation PrismSlotClipView

- (instancetype)initWithFrame:(NSRect)frameRect {
  self = [super initWithFrame:frameRect];
  if (self != nil) {
    _slotId = 0;
    [self setWantsLayer:YES];
    if ([self layer] != nil) {
      [self layer].masksToBounds = YES;
      [self layer].opaque = NO;
      [self layer].backgroundColor = CGColorGetConstantColor(kCGColorClear);
    }
    atomic_fetch_add(&g_prism_macos_slot_clip_view_live, 1);
  }
  return self;
}

- (void)dealloc {
  atomic_fetch_sub(&g_prism_macos_slot_clip_view_live, 1);
}

- (BOOL)isFlipped {
  return YES;
}

- (BOOL)isOpaque {
  return NO;
}

- (nullable NSView *)hitTest:(NSPoint)point {
  NSView *hit = [super hitTest:point];
  return (hit == self) ? nil : hit;
}

@end

@interface PrismSlotRecord : NSObject
@property(nonatomic, assign) int32_t slotId;
@property(nonatomic, assign) int32_t kind;
@property(nonatomic, assign) int32_t zOrder;
@property(nonatomic, assign) int32_t visible;
@property(nonatomic, assign) int32_t hasClip;
@property(nonatomic, assign) prism_rect_t bounds;
@property(nonatomic, assign) prism_rect_t clipRect;
@property(nonatomic, assign) double cornerRadius;
@property(nonatomic, assign) int32_t hasReported;
@property(nonatomic, assign) int32_t lastReportedVisible;
@property(nonatomic, assign) int32_t lastReportedHasClip;
@property(nonatomic, assign) int32_t lastReportedZOrder;
@property(nonatomic, assign) prism_rect_t lastReportedBounds;
@property(nonatomic, assign) prism_rect_t lastReportedClip;
@property(nonatomic, assign) double lastReportedCornerRadius;
@property(nonatomic, strong, nullable) PrismSlotClipView *clipView;
@property(nonatomic, strong, nullable) NSView *externalView;
@property(nonatomic, strong, nullable) NSView *videoView;
@end

@implementation PrismSlotRecord
@end

@interface PrismNativeSlotContainerView : NSView
@property(nonatomic, assign) prism_macos_host_t *host;
@end

@implementation PrismNativeSlotContainerView

- (instancetype)initWithFrame:(NSRect)frameRect {
  self = [super initWithFrame:frameRect];
  if (self != nil) {
    _host = NULL;
    [self setWantsLayer:YES];
    if ([self layer] != nil) {
      [self layer].opaque = NO;
      [self layer].backgroundColor = CGColorGetConstantColor(kCGColorClear);
    }
    [self setAutoresizingMask:(NSViewWidthSizable | NSViewHeightSizable)];
  }
  return self;
}

- (BOOL)isFlipped {
  return YES;
}

- (BOOL)isOpaque {
  return NO;
}

- (nullable NSView *)hitTest:(NSPoint)point {
  NSView *hit = [super hitTest:point];
  return (hit == self) ? nil : hit;
}

@end

@interface PrismOverlayHostView : NSView
@property(nonatomic, assign) prism_macos_host_t *host;
@property(nonatomic, assign) BOOL useMetalLayer;
@property(nonatomic, strong, nullable) CAMetalLayer *metalLayer;
@property(nonatomic, strong, nullable) NSTrackingArea *trackingArea;
- (void)removePrismTrackingArea;
@end

@implementation PrismOverlayHostView

- (instancetype)initWithFrame:(NSRect)frameRect {
  self = [super initWithFrame:frameRect];
  if (self != nil) {
    _host = NULL;
    _useMetalLayer = NO;
    _metalLayer = nil;
    _trackingArea = nil;
    [self setAutoresizingMask:(NSViewWidthSizable | NSViewHeightSizable)];
  }
  return self;
}

- (void)removePrismTrackingArea {
  if (self.trackingArea != nil) {
    [self removeTrackingArea:self.trackingArea];
    self.trackingArea = nil;
  }
}

- (void)dealloc {
  [self removePrismTrackingArea];
}

- (void)updateTrackingAreas {
  [super updateTrackingAreas];
  [self removePrismTrackingArea];
  if (self.host == NULL) {
    return;
  }
  NSTrackingAreaOptions opts =
      NSTrackingMouseMoved | NSTrackingCursorUpdate |
      NSTrackingActiveInKeyWindow | NSTrackingInVisibleRect;
  self.trackingArea = [[NSTrackingArea alloc] initWithRect:NSZeroRect
                                                   options:opts
                                                     owner:self
                                                  userInfo:nil];
  [self addTrackingArea:self.trackingArea];
}

- (int32_t)prismOverlayHitTestEvent:(NSEvent *)event {
  prism_macos_host_t *h = self.host;
  if (h == NULL || event == nil || h->session_closed || h->session_destroyed ||
      h->window_handle == PRISM_INVALID_WINDOW_HANDLE || !h->split_overlay_plane ||
      [self isHidden]) {
    return 0;
  }
  NSPoint local_pt = [self convertPoint:[event locationInWindow] fromView:nil];
  if (!NSPointInRect(local_pt, [self bounds])) {
    return 0;
  }
  int32_t hit = prism_bridge_window_hit_test_overlay(
      h->window_handle, (double)local_pt.x, (double)local_pt.y);
  if (hit == PRISM_ERR_REENTRANCY) {
    h->stats.reentrancy_errors += 1;
    return 0;
  }
  return (hit == 1) ? 1 : 0;
}

- (void)prismForceOverlayCursor:(prism_macos_host_t *)h {
  if (h == NULL) {
    return;
  }
  int32_t cursor_kind = h->stats.current_cursor_kind;
  if (h->vsync_coalescing && !h->session_closed && !h->session_destroyed &&
      !h->in_host_callback && h->window_handle != PRISM_INVALID_WINDOW_HANDLE) {
    prism_interaction_state_t istate;
    memset(&istate, 0, sizeof(istate));
    if (prism_bridge_window_query_interaction_state(h->window_handle, &istate) == PRISM_OK) {
      cursor_kind = istate.cursor_kind;
    }
  }
  NSCursor *target = ns_cursor_for_kind(cursor_kind);
  if (cursor_kind != h->stats.current_cursor_kind || h->current_ns_cursor != target) {
    h->stats.cursor_change_count += 1;
  }
  h->stats.current_cursor_kind = cursor_kind;
  h->current_ns_cursor = target;
  h->was_preserving_external = 0;
  if (h->view != nil) {
    h->view.appliedCursor = target;
  }
  if (target != nil) {
    [target set];
  }
  h->stats.nscursor_matches_kind =
      (h->current_ns_cursor == target &&
       (h->view == nil || h->view.appliedCursor == target))
          ? 1
          : 0;
}

- (CALayer *)makeBackingLayer {
  if (self.useMetalLayer) {
    CAMetalLayer *layer = [CAMetalLayer layer];
    layer.opaque = NO;
    layer.backgroundColor = CGColorGetConstantColor(kCGColorClear);
    self.metalLayer = layer;
    return layer;
  }
  CALayer *layer = [super makeBackingLayer];
  layer.opaque = NO;
  layer.backgroundColor = CGColorGetConstantColor(kCGColorClear);
  return layer;
}

- (BOOL)isFlipped {
  return YES;
}

- (BOOL)isOpaque {
  return NO;
}

- (void)drawRect:(NSRect)dirtyRect {
  (void)dirtyRect;
  prism_macos_host_t *h = self.host;
  if (h == NULL || h->session_closed || h->session_destroyed ||
      !h->surface_valid || !h->split_overlay_plane ||
      !macos_overlay_backing_matches_host(h)) {
    return;
  }
  if (!h->in_headless_composite_capture &&
      (h->window_mode != PRISM_MACOS_WINDOW_MODE_ONSCREEN ||
       (h->active_backend == PRISM_MACOS_BACKEND_METAL && h->overlay_mtl_layer != nil))) {
    return;
  }
  CGContextRef cg = [[NSGraphicsContext currentContext] CGContext];
  if (cg == NULL) {
    return;
  }
  CGImageRef img = CGBitmapContextCreateImage(h->overlay_backing_cg);
  if (img == NULL) {
    return;
  }
  NSRect bounds = [self bounds];
  CGContextSaveGState(cg);
  CGContextSetInterpolationQuality(cg, kCGInterpolationNone);
  CGContextTranslateCTM(cg, 0.0, bounds.size.height);
  CGContextScaleCTM(cg, 1.0, -1.0);
  CGContextDrawImage(cg, CGRectMake(0.0, 0.0, bounds.size.width, bounds.size.height), img);
  CGContextRestoreGState(cg);
  CGImageRelease(img);
  if (!h->in_headless_composite_capture) {
    h->stats.overlay_cg_draw_rect_frames += 1;
  }
}

- (nullable NSView *)hitTest:(NSPoint)point {
  prism_macos_host_t *h = self.host;
  if (h == NULL || h->session_closed || h->session_destroyed ||
      h->window_handle == PRISM_INVALID_WINDOW_HANDLE || !h->split_overlay_plane ||
      [self isHidden]) {
    return nil;
  }
  NSPoint local_pt = [self convertPoint:point fromView:[self superview]];
  if (!NSPointInRect(local_pt, [self bounds])) {
    return nil;
  }
  int32_t hit = prism_bridge_window_hit_test_overlay(
      h->window_handle, (double)local_pt.x, (double)local_pt.y);
  if (hit == PRISM_ERR_REENTRANCY) {
    h->stats.reentrancy_errors += 1;
    return nil;
  }
  return (hit == 1) ? self : nil;
}

- (void)mouseMoved:(NSEvent *)event {
  prism_macos_host_t *h = self.host;
  if (h == NULL || event == nil) {
    return;
  }
  if ([self prismOverlayHitTestEvent:event] == 1) {
    macos_dispatch_mouse_moved_once(h, event, 1);
    [self prismForceOverlayCursor:h];
    h->stats.overlay_mouse_moved_intercepted_count += 1;
    return;
  }
}

- (void)cursorUpdate:(NSEvent *)event {
  prism_macos_host_t *h = self.host;
  if (h == NULL || event == nil) {
    return;
  }
  if ([self prismOverlayHitTestEvent:event] == 1) {
    [self prismForceOverlayCursor:h];
    h->stats.overlay_cursor_update_intercepted_count += 1;
    return;
  }
  h->stats.overlay_cursor_update_passthrough_count += 1;
}

- (void)mouseDown:(NSEvent *)event {
  prism_macos_host_t *h = self.host;
  if (h != NULL && h->view != nil) {
    [h->view mouseDown:event];
  }
}

- (void)mouseDragged:(NSEvent *)event {
  prism_macos_host_t *h = self.host;
  if (h != NULL && h->view != nil) {
    [h->view mouseDragged:event];
  }
}

- (void)mouseUp:(NSEvent *)event {
  prism_macos_host_t *h = self.host;
  if (h != NULL && h->view != nil) {
    [h->view mouseUp:event];
  }
}

- (void)rightMouseDown:(NSEvent *)event {
  prism_macos_host_t *h = self.host;
  if (h != NULL && h->view != nil) {
    [h->view rightMouseDown:event];
  }
}

- (void)rightMouseDragged:(NSEvent *)event {
  prism_macos_host_t *h = self.host;
  if (h != NULL && h->view != nil) {
    [h->view rightMouseDragged:event];
  }
}

- (void)rightMouseUp:(NSEvent *)event {
  prism_macos_host_t *h = self.host;
  if (h != NULL && h->view != nil) {
    [h->view rightMouseUp:event];
  }
}

- (void)otherMouseDown:(NSEvent *)event {
  prism_macos_host_t *h = self.host;
  if (h != NULL && h->view != nil) {
    [h->view otherMouseDown:event];
  }
}

- (void)otherMouseDragged:(NSEvent *)event {
  prism_macos_host_t *h = self.host;
  if (h != NULL && h->view != nil) {
    [h->view otherMouseDragged:event];
  }
}

- (void)otherMouseUp:(NSEvent *)event {
  prism_macos_host_t *h = self.host;
  if (h != NULL && h->view != nil) {
    [h->view otherMouseUp:event];
  }
}

- (void)scrollWheel:(NSEvent *)event {
  prism_macos_host_t *h = self.host;
  if (h != NULL && h->view != nil) {
    [h->view scrollWheel:event];
  }
}

@end

@interface PrismFirstResponderObserver : NSObject
@property(nonatomic, assign) prism_macos_host_t *host;
@end

@implementation PrismFirstResponderObserver

- (void)observeValueForKeyPath:(nullable NSString *)keyPath
                      ofObject:(nullable id)object
                        change:(nullable NSDictionary<NSKeyValueChangeKey, id> *)change
                       context:(nullable void *)context {
  if (context != kPrismFirstResponderKVOContext) {
    [super observeValueForKeyPath:keyPath ofObject:object change:change context:context];
    return;
  }
  prism_macos_host_t *h = self.host;
  if (h == NULL || h->in_focus_sync || h->in_host_callback ||
      h->session_closed || h->session_destroyed ||
      h->window == nil || h->window_handle == PRISM_INVALID_WINDOW_HANDLE) {
    return;
  }
  NSResponder *resp = [h->window firstResponder];
  int32_t new_ext_slot_id = macos_find_external_slot_for_responder(h, resp);
  if (new_ext_slot_id > 0 && new_ext_slot_id != h->active_external_slot_id) {
    h->active_external_slot_id = new_ext_slot_id;
    h->stats.external_focus_enter_count += 1;
    h->in_focus_sync = 1;
    prism_host_event_t ev = prism_event_external_focus_changed(new_ext_slot_id, 1);
    int32_t rc = macos_dispatch_input_event(h, &ev);
    if (rc == PRISM_ERR_REENTRANCY) {
      h->stats.reentrancy_errors += 1;
    }
    h->in_focus_sync = 0;
  } else if (new_ext_slot_id == 0 && h->active_external_slot_id > 0) {
    int32_t prev_slot = h->active_external_slot_id;
    h->active_external_slot_id = 0;
    h->stats.external_focus_leave_count += 1;
    h->in_focus_sync = 1;
    prism_host_event_t ev = prism_event_external_focus_changed(prev_slot, 0);
    int32_t rc = macos_dispatch_input_event(h, &ev);
    if (rc == PRISM_ERR_REENTRANCY) {
      h->stats.reentrancy_errors += 1;
    }
    h->in_focus_sync = 0;
  }
}

@end

/* ---- Non-activating borderless transparent child NSPanel classes (D-03) ---- */

@interface PrismChildPopupContentView : NSView
@end

@implementation PrismChildPopupContentView

- (instancetype)initWithFrame:(NSRect)frameRect {
  self = [super initWithFrame:frameRect];
  if (self != nil) {
    [self setWantsLayer:YES];
    if ([self layer] != nil) {
      [self layer].opaque = NO;
      [self layer].backgroundColor = CGColorGetConstantColor(kCGColorClear);
    }
    [self setAutoresizingMask:(NSViewWidthSizable | NSViewHeightSizable)];
  }
  return self;
}

- (BOOL)isFlipped {
  return YES;
}

- (BOOL)isOpaque {
  return NO;
}

- (void)drawRect:(NSRect)dirtyRect {
  [[NSColor clearColor] setFill];
  NSRectFill(dirtyRect);
}

@end

@interface PrismChildPopupPanel : NSPanel
@property(nonatomic, assign) BOOL hasOverrideBackingScale;
@property(nonatomic, assign) CGFloat overrideBackingScaleFactor;
@end

@implementation PrismChildPopupPanel

- (instancetype)initWithContentRect:(NSRect)contentRect
                          styleMask:(NSWindowStyleMask)style
                            backing:(NSBackingStoreType)backingStoreType
                              defer:(BOOL)flag {
  self = [super initWithContentRect:contentRect
                          styleMask:style
                            backing:backingStoreType
                              defer:flag];
  if (self != nil) {
    _hasOverrideBackingScale = NO;
    _overrideBackingScaleFactor = 1.0;
    atomic_fetch_add(&g_prism_macos_child_popup_live, 1);
  }
  return self;
}

- (void)dealloc {
  atomic_fetch_sub(&g_prism_macos_child_popup_live, 1);
}

- (BOOL)canBecomeKeyWindow {
  return NO;
}

- (BOOL)canBecomeMainWindow {
  return NO;
}

- (CGFloat)backingScaleFactor {
  if (self.hasOverrideBackingScale && self.overrideBackingScaleFactor > 0.0) {
    return self.overrideBackingScaleFactor;
  }
  return [super backingScaleFactor];
}

- (NSRect)constrainFrameRect:(NSRect)frameRect toScreen:(nullable NSScreen *)screen {
  (void)screen;
  return frameRect;
}

@end

@interface PrismChildPopupRecord : NSObject
@property(nonatomic, assign) int32_t popupId;
@property(nonatomic, assign) uint32_t flags;
@property(nonatomic, assign) prism_rect_t logicalRect;
@property(nonatomic, assign) int32_t visible;
@property(nonatomic, strong, nullable) PrismChildPopupPanel *panel;
@property(nonatomic, strong, nullable) PrismChildPopupContentView *contentView;
@end

@implementation PrismChildPopupRecord
@end

/* ---- Persistent backing surface allocation & Metal upload helpers ---- */

static void macos_swizzle_rgba_to_bgra_rect(
    const uint8_t *rgba,
    uint8_t *bgra,
    int32_t width,
    int32_t x0,
    int32_t y0,
    int32_t x1,
    int32_t y1) {
  if (rgba == NULL || bgra == NULL || width <= 0 || x1 <= x0 || y1 <= y0) {
    return;
  }
  size_t stride = (size_t)width * 4U;
  for (int32_t y = y0; y < y1; y++) {
    const uint8_t *src = rgba + (size_t)y * stride + (size_t)x0 * 4U;
    uint8_t *dst = bgra + (size_t)y * stride + (size_t)x0 * 4U;
    int32_t count = x1 - x0;
    for (int32_t x = 0; x < count; x++) {
      dst[0] = src[2];
      dst[1] = src[1];
      dst[2] = src[0];
      dst[3] = src[3];
      src += 4;
      dst += 4;
    }
  }
}

static void macos_present_metal_layer(prism_macos_host_t *host) {
  if (host == NULL || host->window_mode != PRISM_MACOS_WINDOW_MODE_ONSCREEN ||
      host->active_backend != PRISM_MACOS_BACKEND_METAL ||
      host->mtl_layer == nil || host->mtl_command_queue == nil ||
      host->mtl_present_texture == nil || !host->surface_valid) {
    return;
  }
  host->mtl_layer.contentsScale = (CGFloat)host->scale_factor;
  CGSize target_size = CGSizeMake((CGFloat)host->phys_width, (CGFloat)host->phys_height);
  if (fabs((double)host->mtl_layer.drawableSize.width - (double)target_size.width) > 0.5 ||
      fabs((double)host->mtl_layer.drawableSize.height - (double)target_size.height) > 0.5) {
    host->mtl_layer.drawableSize = target_size;
  }
  BOOL sync_tx = (host->in_live_resize || (host->view != nil && [host->view inLiveResize]))
                     ? YES
                     : NO;
  host->mtl_layer.presentsWithTransaction = sync_tx;

  @autoreleasepool {
    id<CAMetalDrawable> drawable = [host->mtl_layer nextDrawable];
    if (drawable == nil) {
      return;
    }
    id<MTLTexture> dst = drawable.texture;
    if (dst == nil) {
      return;
    }
    NSUInteger src_w = host->mtl_present_texture.width;
    NSUInteger src_h = host->mtl_present_texture.height;
    NSUInteger dst_w = dst.width;
    NSUInteger dst_h = dst.height;
    NSUInteger cw = (src_w < dst_w) ? src_w : dst_w;
    NSUInteger ch = (src_h < dst_h) ? src_h : dst_h;
    if (cw == 0 || ch == 0) {
      return;
    }
    id<MTLCommandBuffer> cb = [host->mtl_command_queue commandBuffer];
    if (cb == nil) {
      return;
    }
    id<MTLBlitCommandEncoder> blit = [cb blitCommandEncoder];
    if (blit == nil) {
      return;
    }
    [blit copyFromTexture:host->mtl_present_texture
              sourceSlice:0
              sourceLevel:0
             sourceOrigin:MTLOriginMake(0, 0, 0)
               sourceSize:MTLSizeMake(cw, ch, 1)
                toTexture:dst
         destinationSlice:0
         destinationLevel:0
        destinationOrigin:MTLOriginMake(0, 0, 0)];
    [blit endEncoding];
    if (sync_tx) {
      [CATransaction begin];
      [CATransaction setDisableActions:YES];
      [cb commit];
      [cb waitUntilScheduled];
      [drawable present];
      [CATransaction commit];
      host->stats.metal_present_sync_tx_frames += 1;
    } else {
      [cb presentDrawable:drawable];
      [cb commit];
    }
    host->stats.metal_present_frames += 1;
  }
}

static void fill_backing_with_bg(prism_macos_host_t *host) {
  if (host->backing_pixels == NULL || host->phys_width <= 0 || host->phys_height <= 0) {
    return;
  }
  size_t count = (size_t)host->phys_width * (size_t)host->phys_height;
  uint8_t *p = host->backing_pixels;
  for (size_t i = 0; i < count; i++) {
    p[i * 4 + 0] = host->bg_r;
    p[i * 4 + 1] = host->bg_g;
    p[i * 4 + 2] = host->bg_b;
    p[i * 4 + 3] = host->bg_a;
  }
  if (host->active_backend == PRISM_MACOS_BACKEND_METAL && host->mtl_texture != nil) {
    MTLRegion full_region = MTLRegionMake2D(
        0, 0, (NSUInteger)host->phys_width, (NSUInteger)host->phys_height);
    [host->mtl_texture replaceRegion:full_region
                         mipmapLevel:0
                           withBytes:host->backing_pixels
                         bytesPerRow:(NSUInteger)(host->phys_width * 4)];
  }
  if (host->bgra_pixels != NULL && host->bgra_bytes == host->backing_bytes) {
    uint8_t *bp = host->bgra_pixels;
    for (size_t i = 0; i < count; i++) {
      bp[i * 4 + 0] = host->bg_b;
      bp[i * 4 + 1] = host->bg_g;
      bp[i * 4 + 2] = host->bg_r;
      bp[i * 4 + 3] = host->bg_a;
    }
    if (host->active_backend == PRISM_MACOS_BACKEND_METAL && host->mtl_present_texture != nil) {
      MTLRegion full_region = MTLRegionMake2D(
          0, 0, (NSUInteger)host->phys_width, (NSUInteger)host->phys_height);
      [host->mtl_present_texture replaceRegion:full_region
                                   mipmapLevel:0
                                     withBytes:host->bgra_pixels
                                   bytesPerRow:(NSUInteger)(host->phys_width * 4)];
    }
  }
}

static int32_t allocate_backing_surface(
    prism_macos_host_t *host,
    double logical_w,
    double logical_h,
    double scale) {
  if (logical_w <= 0.0 || logical_h <= 0.0 || scale <= 0.0 ||
      !isfinite(logical_w) || !isfinite(logical_h) || !isfinite(scale)) {
    return PRISM_ERR_INVALID_ARG;
  }
  int32_t pw = (int32_t)ceil(logical_w * scale);
  int32_t ph = (int32_t)ceil(logical_h * scale);
  if (pw < 1) pw = 1;
  if (ph < 1) ph = 1;

  size_t bytes = (size_t)pw * (size_t)ph * 4U;
  uint8_t *new_pixels = (uint8_t *)calloc(1, bytes);
  if (new_pixels == NULL) {
    return PRISM_ERR_OUT_OF_MEMORY;
  }

  CGColorSpaceRef cs = host->color_space;
  if (cs == NULL) {
    cs = CGColorSpaceCreateWithName(kCGColorSpaceSRGB);
    if (cs == NULL) {
      cs = CGColorSpaceCreateDeviceRGB();
    }
    if (cs == NULL) {
      free(new_pixels);
      return PRISM_ERR_OUT_OF_MEMORY;
    }
    host->color_space = cs;
  }

  CGContextRef new_cg = CGBitmapContextCreate(
      new_pixels,
      (size_t)pw,
      (size_t)ph,
      8,
      (size_t)pw * 4U,
      cs,
      (CGBitmapInfo)(kCGImageAlphaPremultipliedLast | kCGBitmapByteOrder32Big));
  if (new_cg == NULL) {
    free(new_pixels);
    return PRISM_ERR_OUT_OF_MEMORY;
  }

  id<MTLTexture> new_tex = nil;
  id<MTLTexture> new_present_tex = nil;
  uint8_t *new_bgra = NULL;
  prism_macos_backend_t resolved_backend = PRISM_MACOS_BACKEND_CG;
  if (host->requested_backend != PRISM_MACOS_BACKEND_CG) {
    if (host->mtl_device == nil) {
      host->mtl_device = MTLCreateSystemDefaultDevice();
    }
    if (host->mtl_device != nil) {
      MTLTextureDescriptor *desc =
          [MTLTextureDescriptor texture2DDescriptorWithPixelFormat:MTLPixelFormatRGBA8Unorm
                                                             width:(NSUInteger)pw
                                                            height:(NSUInteger)ph
                                                         mipmapped:NO];
      desc.storageMode = MTLStorageModeShared;
      desc.usage = MTLTextureUsageShaderRead | MTLTextureUsageRenderTarget;
      new_tex = [host->mtl_device newTextureWithDescriptor:desc];
      if (new_tex != nil) {
        resolved_backend = PRISM_MACOS_BACKEND_METAL;
        if (host->window_mode == PRISM_MACOS_WINDOW_MODE_ONSCREEN) {
          MTLTextureDescriptor *pdesc =
              [MTLTextureDescriptor texture2DDescriptorWithPixelFormat:MTLPixelFormatBGRA8Unorm
                                                                 width:(NSUInteger)pw
                                                                height:(NSUInteger)ph
                                                             mipmapped:NO];
          pdesc.storageMode = MTLStorageModeShared;
          pdesc.usage = MTLTextureUsageShaderRead;
          new_present_tex = [host->mtl_device newTextureWithDescriptor:pdesc];
          if (new_present_tex != nil) {
            new_bgra = (uint8_t *)calloc(1, bytes);
            if (new_bgra == NULL) {
              [new_present_tex setPurgeableState:MTLPurgeableStateEmpty];
              new_present_tex = nil;
            }
          }
        }
      }
    }
    /* Note: if MTLCreateSystemDefaultDevice() == nil (headless CI without GPU),
     * we seamlessly fall back to PRISM_MACOS_BACKEND_CG without blocking or failing. */
  }

  if (host->backing_cg != NULL) {
    CGContextRelease(host->backing_cg);
  }
  free(host->backing_pixels);
  free(host->bgra_pixels);

  host->logical_width = logical_w;
  host->logical_height = logical_h;
  host->scale_factor = scale;
  host->phys_width = pw;
  host->phys_height = ph;
  host->backing_pixels = new_pixels;
  host->backing_bytes = bytes;
  host->backing_cg = new_cg;
  if (host->mtl_texture != nil) {
    [host->mtl_texture setPurgeableState:MTLPurgeableStateEmpty];
  }
  host->mtl_texture = new_tex;
  if (host->mtl_present_texture != nil) {
    [host->mtl_present_texture setPurgeableState:MTLPurgeableStateEmpty];
  }
  host->mtl_present_texture = new_present_tex;
  host->bgra_pixels = new_bgra;
  host->bgra_bytes = (new_bgra != NULL) ? bytes : 0;
  host->present_needs_full_sync = 1;
  host->active_backend = resolved_backend;
  host->surface_valid = 1;
  host->stats.active_backend = resolved_backend;
  if (host->mtl_layer != nil) {
    host->mtl_layer.contentsScale = (CGFloat)scale;
    host->mtl_layer.drawableSize = CGSizeMake((CGFloat)pw, (CGFloat)ph);
  }

  fill_backing_with_bg(host);
  macos_sync_sandwich_subview_frames(host);
  prism_macos_video_on_scale_changed(host->video, host->scale_factor);
  if (host->split_overlay_plane != 0) {
    int32_t ov_rc = allocate_overlay_backing_surface(host);
    if (ov_rc != PRISM_OK) {
      return ov_rc;
    }
  } else {
    macos_free_overlay_backing(host);
  }
  return PRISM_OK;
}

static void macos_free_overlay_backing(prism_macos_host_t *host) {
  if (host == NULL) {
    return;
  }
  if (host->overlay_mtl_texture != nil) {
    [host->overlay_mtl_texture setPurgeableState:MTLPurgeableStateEmpty];
    host->overlay_mtl_texture = nil;
  }
  if (host->overlay_mtl_present_texture != nil) {
    [host->overlay_mtl_present_texture setPurgeableState:MTLPurgeableStateEmpty];
    host->overlay_mtl_present_texture = nil;
  }
  free(host->overlay_bgra_pixels);
  host->overlay_bgra_pixels = NULL;
  host->overlay_bgra_bytes = 0;
  if (host->overlay_backing_cg != NULL) {
    CGContextRelease(host->overlay_backing_cg);
    host->overlay_backing_cg = NULL;
  }
  free(host->overlay_backing_pixels);
  host->overlay_backing_pixels = NULL;
  host->overlay_backing_bytes = 0;
  host->overlay_phys_width = 0;
  host->overlay_phys_height = 0;
}

static int macos_overlay_backing_matches_host(const prism_macos_host_t *host) {
  if (host == NULL || host->phys_width <= 0 || host->phys_height <= 0) {
    return 0;
  }
  size_t expected_bytes = (size_t)host->phys_width * (size_t)host->phys_height * 4U;
  if (host->overlay_backing_cg == NULL || host->overlay_backing_pixels == NULL ||
      host->overlay_phys_width != host->phys_width ||
      host->overlay_phys_height != host->phys_height ||
      host->overlay_backing_bytes != expected_bytes) {
    return 0;
  }
  if (host->active_backend == PRISM_MACOS_BACKEND_METAL) {
    if (host->overlay_mtl_texture == nil ||
        host->overlay_mtl_texture.width != (NSUInteger)host->phys_width ||
        host->overlay_mtl_texture.height != (NSUInteger)host->phys_height) {
      return 0;
    }
    if (host->overlay_mtl_present_texture != nil &&
        (host->overlay_mtl_present_texture.width != (NSUInteger)host->phys_width ||
         host->overlay_mtl_present_texture.height != (NSUInteger)host->phys_height)) {
      return 0;
    }
    if (host->overlay_bgra_pixels != NULL && host->overlay_bgra_bytes != expected_bytes) {
      return 0;
    }
  }
  return 1;
}

static int32_t allocate_overlay_backing_surface(prism_macos_host_t *host) {
  if (host == NULL || host->phys_width <= 0 || host->phys_height <= 0 || host->color_space == NULL) {
    return PRISM_ERR_INVALID_ARG;
  }
  int32_t pw = host->phys_width;
  int32_t ph = host->phys_height;
  size_t bytes = (size_t)pw * (size_t)ph * 4U;
  /* Zero-initialized premultiplied RGBA8 (bg_a = 0 fully transparent). */
  uint8_t *new_pixels = (uint8_t *)calloc(1, bytes);
  if (new_pixels == NULL) {
    return PRISM_ERR_OUT_OF_MEMORY;
  }
  CGContextRef new_cg = CGBitmapContextCreate(
      new_pixels,
      (size_t)pw,
      (size_t)ph,
      8,
      (size_t)pw * 4U,
      host->color_space,
      (CGBitmapInfo)(kCGImageAlphaPremultipliedLast | kCGBitmapByteOrder32Big));
  if (new_cg == NULL) {
    free(new_pixels);
    return PRISM_ERR_OUT_OF_MEMORY;
  }

  id<MTLTexture> new_tex = nil;
  id<MTLTexture> new_present_tex = nil;
  uint8_t *new_bgra = NULL;
  if (host->active_backend == PRISM_MACOS_BACKEND_METAL && host->mtl_device != nil) {
    MTLTextureDescriptor *desc =
        [MTLTextureDescriptor texture2DDescriptorWithPixelFormat:MTLPixelFormatRGBA8Unorm
                                                           width:(NSUInteger)pw
                                                          height:(NSUInteger)ph
                                                       mipmapped:NO];
    desc.storageMode = MTLStorageModeShared;
    desc.usage = MTLTextureUsageShaderRead | MTLTextureUsageRenderTarget;
    new_tex = [host->mtl_device newTextureWithDescriptor:desc];
    if (new_tex == nil) {
      CGContextRelease(new_cg);
      free(new_pixels);
      return PRISM_ERR_OUT_OF_MEMORY;
    }
    MTLRegion full_reg = MTLRegionMake2D(0, 0, (NSUInteger)pw, (NSUInteger)ph);
    [new_tex replaceRegion:full_reg
               mipmapLevel:0
                 withBytes:new_pixels
               bytesPerRow:(NSUInteger)(pw * 4)];
    if (host->window_mode == PRISM_MACOS_WINDOW_MODE_ONSCREEN) {
      MTLTextureDescriptor *pdesc =
          [MTLTextureDescriptor texture2DDescriptorWithPixelFormat:MTLPixelFormatBGRA8Unorm
                                                             width:(NSUInteger)pw
                                                            height:(NSUInteger)ph
                                                         mipmapped:NO];
      pdesc.storageMode = MTLStorageModeShared;
      pdesc.usage = MTLTextureUsageShaderRead;
      new_present_tex = [host->mtl_device newTextureWithDescriptor:pdesc];
      if (new_present_tex != nil) {
        new_bgra = (uint8_t *)calloc(1, bytes);
        if (new_bgra == NULL) {
          [new_present_tex setPurgeableState:MTLPurgeableStateEmpty];
          new_present_tex = nil;
        } else {
          [new_present_tex replaceRegion:full_reg
                             mipmapLevel:0
                               withBytes:new_bgra
                             bytesPerRow:(NSUInteger)(pw * 4)];
        }
      }
    }
  }

  macos_free_overlay_backing(host);
  host->overlay_backing_pixels = new_pixels;
  host->overlay_backing_bytes = bytes;
  host->overlay_phys_width = pw;
  host->overlay_phys_height = ph;
  host->overlay_backing_cg = new_cg;
  host->overlay_mtl_texture = new_tex;
  host->overlay_mtl_present_texture = new_present_tex;
  host->overlay_bgra_pixels = new_bgra;
  host->overlay_bgra_bytes = (new_bgra != NULL) ? bytes : 0;
  host->overlay_present_needs_full_sync = 1;
  if (host->overlay_mtl_layer != nil) {
    host->overlay_mtl_layer.contentsScale = (CGFloat)host->scale_factor;
    host->overlay_mtl_layer.drawableSize = CGSizeMake((CGFloat)pw, (CGFloat)ph);
  }
  return PRISM_OK;
}

static void macos_present_overlay_metal_layer(prism_macos_host_t *host) {
  if (host == NULL || host->window_mode != PRISM_MACOS_WINDOW_MODE_ONSCREEN ||
      host->active_backend != PRISM_MACOS_BACKEND_METAL ||
      host->overlay_mtl_layer == nil || host->mtl_command_queue == nil ||
      host->overlay_mtl_present_texture == nil || !host->surface_valid ||
      !host->split_overlay_plane) {
    return;
  }
  host->overlay_mtl_layer.opaque = NO;
  host->overlay_mtl_layer.contentsScale = (CGFloat)host->scale_factor;
  CGSize target_size = CGSizeMake((CGFloat)host->phys_width, (CGFloat)host->phys_height);
  if (fabs((double)host->overlay_mtl_layer.drawableSize.width - (double)target_size.width) > 0.5 ||
      fabs((double)host->overlay_mtl_layer.drawableSize.height - (double)target_size.height) > 0.5) {
    host->overlay_mtl_layer.drawableSize = target_size;
  }
  BOOL sync_tx = (host->in_live_resize || (host->view != nil && [host->view inLiveResize]))
                     ? YES
                     : NO;
  host->overlay_mtl_layer.presentsWithTransaction = sync_tx;

  @autoreleasepool {
    id<CAMetalDrawable> drawable = [host->overlay_mtl_layer nextDrawable];
    if (drawable == nil) {
      return;
    }
    id<MTLTexture> dst = drawable.texture;
    if (dst == nil) {
      return;
    }
    NSUInteger cw = (host->overlay_mtl_present_texture.width < dst.width)
                        ? host->overlay_mtl_present_texture.width
                        : dst.width;
    NSUInteger ch = (host->overlay_mtl_present_texture.height < dst.height)
                        ? host->overlay_mtl_present_texture.height
                        : dst.height;
    if (cw == 0 || ch == 0) {
      return;
    }
    id<MTLCommandBuffer> cb = [host->mtl_command_queue commandBuffer];
    if (cb == nil) {
      return;
    }
    id<MTLBlitCommandEncoder> blit = [cb blitCommandEncoder];
    if (blit == nil) {
      return;
    }
    [blit copyFromTexture:host->overlay_mtl_present_texture
              sourceSlice:0
              sourceLevel:0
             sourceOrigin:MTLOriginMake(0, 0, 0)
               sourceSize:MTLSizeMake(cw, ch, 1)
                toTexture:dst
         destinationSlice:0
         destinationLevel:0
        destinationOrigin:MTLOriginMake(0, 0, 0)];
    [blit endEncoding];
    if (sync_tx) {
      [CATransaction begin];
      [CATransaction setDisableActions:YES];
      [cb commit];
      [cb waitUntilScheduled];
      [drawable present];
      [CATransaction commit];
    } else {
      [cb presentDrawable:drawable];
      [cb commit];
    }
    host->stats.overlay_metal_present_frames += 1;
  }
}

/* ---- Shared RGBA8 image pool native destruction callback ---- */

static void macos_image_native_destroy(
    void *ctx,
    int32_t image_id,
    void *native_obj) {
  (void)image_id;
  prism_macos_host_t *host = (prism_macos_host_t *)ctx;
  if (native_obj == NULL) {
    return;
  }
  CGImageRef img = (CGImageRef)native_obj;
  CGImageRelease(img);
  atomic_fetch_sub(&g_prism_macos_image_cg_live, 1);
  if (host != NULL) {
    host->stats.image_cg_release_count += 1;
  }
}

/* ---- CoreGraphics geometry & style helpers ---- */

static double corner_edge_scale_ratio(double edge_len, double r0, double r1) {
  double sum = r0 + r1;
  if (!(sum > 0.0) || sum <= edge_len) {
    return 1.0;
  }
  double ratio = edge_len / sum;
  return (isfinite(ratio) && ratio > 0.0) ? ratio : 0.0;
}

static prism_corner_radii_t compute_effective_corner_radii(const prism_rounded_rect_t *rr) {
  prism_corner_radii_t out;
  memset(&out, 0, sizeof(out));
  if (rr == NULL || rr->rect.width <= 0.0 || rr->rect.height <= 0.0) {
    return out;
  }
  double w = rr->rect.width;
  double h = rr->rect.height;
  double tlx = (rr->radii.top_left.x > 0.0) ? rr->radii.top_left.x : 0.0;
  double tly = (rr->radii.top_left.y > 0.0) ? rr->radii.top_left.y : 0.0;
  double trx = (rr->radii.top_right.x > 0.0) ? rr->radii.top_right.x : 0.0;
  double try_ = (rr->radii.top_right.y > 0.0) ? rr->radii.top_right.y : 0.0;
  double brx = (rr->radii.bottom_right.x > 0.0) ? rr->radii.bottom_right.x : 0.0;
  double bry = (rr->radii.bottom_right.y > 0.0) ? rr->radii.bottom_right.y : 0.0;
  double blx = (rr->radii.bottom_left.x > 0.0) ? rr->radii.bottom_left.x : 0.0;
  double bly = (rr->radii.bottom_left.y > 0.0) ? rr->radii.bottom_left.y : 0.0;
  if (tlx == 0.0 || tly == 0.0) { tlx = 0.0; tly = 0.0; }
  if (trx == 0.0 || try_ == 0.0) { trx = 0.0; try_ = 0.0; }
  if (brx == 0.0 || bry == 0.0) { brx = 0.0; bry = 0.0; }
  if (blx == 0.0 || bly == 0.0) { blx = 0.0; bly = 0.0; }

  double f = 1.0;
  double r_top = corner_edge_scale_ratio(w, tlx, trx);
  if (r_top < f) f = r_top;
  double r_bottom = corner_edge_scale_ratio(w, blx, brx);
  if (r_bottom < f) f = r_bottom;
  double r_left = corner_edge_scale_ratio(h, tly, bly);
  if (r_left < f) f = r_left;
  double r_right = corner_edge_scale_ratio(h, try_, bry);
  if (r_right < f) f = r_right;
  if (!(f > 0.0) || !isfinite(f)) {
    return out;
  }
  out.top_left.x = fmin(tlx * f, w);
  out.top_left.y = fmin(tly * f, h);
  out.top_right.x = fmin(trx * f, w);
  out.top_right.y = fmin(try_ * f, h);
  out.bottom_right.x = fmin(brx * f, w);
  out.bottom_right.y = fmin(bry * f, h);
  out.bottom_left.x = fmin(blx * f, w);
  out.bottom_left.y = fmin(bly * f, h);
  return out;
}

static int corner_radii_has_any_radius(const prism_corner_radii_t *r) {
  if (r == NULL) {
    return 0;
  }
  return (r->top_left.x > 0.0 && r->top_left.y > 0.0) ||
         (r->top_right.x > 0.0 && r->top_right.y > 0.0) ||
         (r->bottom_right.x > 0.0 && r->bottom_right.y > 0.0) ||
         (r->bottom_left.x > 0.0 && r->bottom_left.y > 0.0);
}

static prism_vec2_t adjust_corner_radius(prism_vec2_t c, double delta) {
  prism_vec2_t out = {0.0, 0.0};
  if (delta >= 0.0) {
    if (c.x > 0.0 && c.y > 0.0) {
      out.x = c.x + delta;
      out.y = c.y + delta;
    }
  } else {
    double nx = c.x + delta;
    double ny = c.y + delta;
    if (nx > 0.0 && ny > 0.0) {
      out.x = nx;
      out.y = ny;
    }
  }
  return out;
}

static int inflate_rounded_rect(
    const prism_rounded_rect_t *rr,
    double delta,
    prism_rounded_rect_t *out) {
  if (rr == NULL || out == NULL || rr->rect.width <= 0.0 || rr->rect.height <= 0.0) {
    return 0;
  }
  double nw = rr->rect.width + 2.0 * delta;
  double nh = rr->rect.height + 2.0 * delta;
  if (!(nw > 0.0) || !(nh > 0.0) || !isfinite(nw) || !isfinite(nh)) {
    return 0;
  }
  prism_corner_radii_t eff = compute_effective_corner_radii(rr);
  out->rect.x = rr->rect.x - delta;
  out->rect.y = rr->rect.y - delta;
  out->rect.width = nw;
  out->rect.height = nh;
  out->radii.top_left = adjust_corner_radius(eff.top_left, delta);
  out->radii.top_right = adjust_corner_radius(eff.top_right, delta);
  out->radii.bottom_right = adjust_corner_radius(eff.bottom_right, delta);
  out->radii.bottom_left = adjust_corner_radius(eff.bottom_left, delta);
  return 1;
}

static CGPathRef create_rounded_rect_path(const prism_rounded_rect_t *rr) {
  double x = rr->rect.x;
  double y = rr->rect.y;
  double w = rr->rect.width;
  double h = rr->rect.height;
  if (w <= 0.0 || h <= 0.0) {
    return NULL;
  }
  prism_corner_radii_t eff = compute_effective_corner_radii(rr);
  double tlx = eff.top_left.x;
  double tly = eff.top_left.y;
  double trx = eff.top_right.x;
  double try_ = eff.top_right.y;
  double brx = eff.bottom_right.x;
  double bry = eff.bottom_right.y;
  double blx = eff.bottom_left.x;
  double bly = eff.bottom_left.y;

  /* Cubic Bezier kappa for 90-degree elliptical arcs (works identically in flipped CTM). */
  const double k = 0.5522847498307936;
  CGMutablePathRef path = CGPathCreateMutable();
  if (path == NULL) {
    return NULL;
  }

  CGPathMoveToPoint(path, NULL, (CGFloat)(x + tlx), (CGFloat)y);
  /* Top edge -> Top-right corner */
  CGPathAddLineToPoint(path, NULL, (CGFloat)(x + w - trx), (CGFloat)y);
  if (trx > 0.0 && try_ > 0.0) {
    CGPathAddCurveToPoint(
        path, NULL,
        (CGFloat)(x + w - trx * (1.0 - k)), (CGFloat)y,
        (CGFloat)(x + w), (CGFloat)(y + try_ * (1.0 - k)),
        (CGFloat)(x + w), (CGFloat)(y + try_));
  }
  /* Right edge -> Bottom-right corner */
  CGPathAddLineToPoint(path, NULL, (CGFloat)(x + w), (CGFloat)(y + h - bry));
  if (brx > 0.0 && bry > 0.0) {
    CGPathAddCurveToPoint(
        path, NULL,
        (CGFloat)(x + w), (CGFloat)(y + h - bry * (1.0 - k)),
        (CGFloat)(x + w - brx * (1.0 - k)), (CGFloat)(y + h),
        (CGFloat)(x + w - brx), (CGFloat)(y + h));
  }
  /* Bottom edge -> Bottom-left corner */
  CGPathAddLineToPoint(path, NULL, (CGFloat)(x + blx), (CGFloat)(y + h));
  if (blx > 0.0 && bly > 0.0) {
    CGPathAddCurveToPoint(
        path, NULL,
        (CGFloat)(x + blx * (1.0 - k)), (CGFloat)(y + h),
        (CGFloat)x, (CGFloat)(y + h - bly * (1.0 - k)),
        (CGFloat)x, (CGFloat)(y + h - bly));
  }
  /* Left edge -> Top-left corner */
  CGPathAddLineToPoint(path, NULL, (CGFloat)x, (CGFloat)(y + tly));
  if (tlx > 0.0 && tly > 0.0) {
    CGPathAddCurveToPoint(
        path, NULL,
        (CGFloat)x, (CGFloat)(y + tly * (1.0 - k)),
        (CGFloat)(x + tlx * (1.0 - k)), (CGFloat)y,
        (CGFloat)(x + tlx), (CGFloat)y);
  }
  CGPathCloseSubpath(path);
  return path;
}

static CGPathRef create_cg_path_from_op(
    const prism_locus_op_t *op,
    int *out_has_closed_subpath) {
  if (out_has_closed_subpath != NULL) {
    *out_has_closed_subpath = 0;
  }
  if (op == NULL || op->path_command_count <= 0 || op->path_commands_le_bytes == NULL) {
    return NULL;
  }
  CGMutablePathRef path = CGPathCreateMutable();
  if (path == NULL) {
    return NULL;
  }

  prism_locus_path_cursor_t pcur;
  prism_locus_path_cursor_init(&pcur, op);
  prism_locus_path_cmd_t cmd;
  int has_subpath = 0;
  int has_cursor = 0;
  int has_closed = 0;
  prism_vec2_t current = {0.0, 0.0};
  prism_vec2_t subpath_start = {0.0, 0.0};
  int32_t step;

  while ((step = prism_locus_path_next_cmd(&pcur, &cmd)) == 1) {
    switch (cmd.tag) {
      case PRISM_PATH_CMD_MOVE_TO:
        CGPathMoveToPoint(path, NULL, (CGFloat)cmd.p0.x, (CGFloat)cmd.p0.y);
        current = cmd.p0;
        subpath_start = cmd.p0;
        has_subpath = 1;
        has_cursor = 1;
        break;
      case PRISM_PATH_CMD_LINE_TO:
        if (!has_subpath) {
          if (has_cursor) {
            CGPathMoveToPoint(path, NULL, (CGFloat)current.x, (CGFloat)current.y);
            CGPathAddLineToPoint(path, NULL, (CGFloat)cmd.p0.x, (CGFloat)cmd.p0.y);
            subpath_start = current;
            current = cmd.p0;
            has_subpath = 1;
          } else {
            CGPathMoveToPoint(path, NULL, (CGFloat)cmd.p0.x, (CGFloat)cmd.p0.y);
            subpath_start = cmd.p0;
            current = cmd.p0;
            has_subpath = 1;
            has_cursor = 1;
          }
        } else {
          CGPathAddLineToPoint(path, NULL, (CGFloat)cmd.p0.x, (CGFloat)cmd.p0.y);
          current = cmd.p0;
        }
        break;
      case PRISM_PATH_CMD_QUAD_TO:
        if (!has_subpath) {
          prism_vec2_t st = has_cursor ? current : (prism_vec2_t){0.0, 0.0};
          CGPathMoveToPoint(path, NULL, (CGFloat)st.x, (CGFloat)st.y);
          subpath_start = st;
          current = st;
          has_subpath = 1;
          has_cursor = 1;
        }
        CGPathAddQuadCurveToPoint(
            path,
            NULL,
            (CGFloat)cmd.p0.x,
            (CGFloat)cmd.p0.y,
            (CGFloat)cmd.p1.x,
            (CGFloat)cmd.p1.y);
        current = cmd.p1;
        break;
      case PRISM_PATH_CMD_CUBIC_TO:
        if (!has_subpath) {
          prism_vec2_t st = has_cursor ? current : (prism_vec2_t){0.0, 0.0};
          CGPathMoveToPoint(path, NULL, (CGFloat)st.x, (CGFloat)st.y);
          subpath_start = st;
          current = st;
          has_subpath = 1;
          has_cursor = 1;
        }
        CGPathAddCurveToPoint(
            path,
            NULL,
            (CGFloat)cmd.p0.x,
            (CGFloat)cmd.p0.y,
            (CGFloat)cmd.p1.x,
            (CGFloat)cmd.p1.y,
            (CGFloat)cmd.p2.x,
            (CGFloat)cmd.p2.y);
        current = cmd.p2;
        break;
      case PRISM_PATH_CMD_CLOSE:
        if (has_subpath) {
          CGPathCloseSubpath(path);
          current = subpath_start;
          has_subpath = 0;
          has_closed = 1;
        }
        break;
      default:
        break;
    }
  }
  if (step < 0) {
    CGPathRelease(path);
    return NULL;
  }
  if (out_has_closed_subpath != NULL) {
    *out_has_closed_subpath = has_closed;
  }
  return path;
}

static CGBlendMode cg_blend_mode_from_locus(int32_t bm) {
  switch (bm) {
    case PRISM_BLEND_MODE_MULTIPLY: return kCGBlendModeMultiply;
    case PRISM_BLEND_MODE_SCREEN: return kCGBlendModeScreen;
    case PRISM_BLEND_MODE_OVERLAY: return kCGBlendModeOverlay;
    case PRISM_BLEND_MODE_DARKEN: return kCGBlendModeDarken;
    case PRISM_BLEND_MODE_LIGHTEN: return kCGBlendModeLighten;
    case PRISM_BLEND_MODE_PLUS_LIGHTER: return kCGBlendModePlusLighter;
    case PRISM_BLEND_MODE_SRC_IN: return kCGBlendModeSourceIn;
    case PRISM_BLEND_MODE_DST_IN: return kCGBlendModeDestinationIn;
    case PRISM_BLEND_MODE_CLEAR: return kCGBlendModeClear;
    case PRISM_BLEND_MODE_NORMAL:
    default:
      return kCGBlendModeNormal;
  }
}

static void set_fill_rgba(
    CGContextRef cg,
    CGColorSpaceRef cs,
    double r,
    double g,
    double b,
    double a) {
  CGFloat comps[4] = {(CGFloat)r, (CGFloat)g, (CGFloat)b, (CGFloat)a};
  CGContextSetFillColorSpace(cg, cs);
  CGContextSetFillColor(cg, comps);
}

static void apply_stroke_geometry(
    CGContextRef cg,
    const prism_locus_op_t *op,
    double line_width) {
  CGContextSetLineWidth(cg, (CGFloat)line_width);
  CGContextSetMiterLimit(cg, (CGFloat)op->stroke_miter_limit);
  CGLineCap cap = kCGLineCapButt;
  if (op->stroke_cap == PRISM_STROKE_CAP_ROUND) cap = kCGLineCapRound;
  else if (op->stroke_cap == PRISM_STROKE_CAP_SQUARE) cap = kCGLineCapSquare;
  CGContextSetLineCap(cg, cap);
  CGLineJoin join = kCGLineJoinMiter;
  if (op->stroke_join == PRISM_STROKE_JOIN_ROUND) join = kCGLineJoinRound;
  else if (op->stroke_join == PRISM_STROKE_JOIN_BEVEL) join = kCGLineJoinBevel;
  CGContextSetLineJoin(cg, join);
}

static CGGradientRef create_cg_gradient(
    CGColorSpaceRef cs,
    const prism_locus_op_t *op) {
  if (cs == NULL || op == NULL || op->gradient_stop_count <= 0 ||
      op->gradient_stops_le_bytes == NULL) {
    return NULL;
  }
  if (op->paint_kind == PRISM_PAINT_RADIAL_GRADIENT && op->gradient_radius <= 0.0) {
    return NULL;
  }

  int32_t raw_n = op->gradient_stop_count;
  int32_t eff_n = (raw_n == 1) ? 2 : raw_n;

  CGFloat inline_locs[16];
  CGFloat inline_comps[64];
  CGFloat *locs = inline_locs;
  CGFloat *comps = inline_comps;
  if (eff_n > 16) {
    locs = (CGFloat *)malloc((size_t)eff_n * sizeof(CGFloat));
    comps = (CGFloat *)malloc((size_t)eff_n * 4U * sizeof(CGFloat));
    if (locs == NULL || comps == NULL) {
      free(locs);
      free(comps);
      return NULL;
    }
  }

  int has_visible = 0;
  if (raw_n == 1) {
    double off0 = 0.0;
    prism_color_t c0;
    if (prism_locus_op_gradient_stop(op, 0, &off0, &c0) != PRISM_OK) {
      if (locs != inline_locs) { free(locs); free(comps); }
      return NULL;
    }
    if (c0.a > 0.0) has_visible = 1;
    locs[0] = 0.0;
    locs[1] = 1.0;
    for (int j = 0; j < 2; j++) {
      comps[j * 4 + 0] = (CGFloat)c0.r;
      comps[j * 4 + 1] = (CGFloat)c0.g;
      comps[j * 4 + 2] = (CGFloat)c0.b;
      comps[j * 4 + 3] = (CGFloat)c0.a;
    }
  } else {
    for (int32_t i = 0; i < raw_n; i++) {
      double off = 0.0;
      prism_color_t c;
      if (prism_locus_op_gradient_stop(op, i, &off, &c) != PRISM_OK) {
        if (locs != inline_locs) { free(locs); free(comps); }
        return NULL;
      }
      if (off < 0.0) off = 0.0;
      else if (off > 1.0) off = 1.0;
      if (c.a > 0.0) has_visible = 1;
      locs[i] = (CGFloat)off;
      comps[i * 4 + 0] = (CGFloat)c.r;
      comps[i * 4 + 1] = (CGFloat)c.g;
      comps[i * 4 + 2] = (CGFloat)c.b;
      comps[i * 4 + 3] = (CGFloat)c.a;
    }
  }

  CGGradientRef grad = NULL;
  if (has_visible) {
    grad = CGGradientCreateWithColorComponents(cs, comps, locs, (size_t)eff_n);
  }
  if (locs != inline_locs) {
    free(locs);
    free(comps);
  }
  return grad;
}

static void draw_gradient_in_current_clip(
    CGContextRef cg,
    CGColorSpaceRef cs,
    const prism_locus_op_t *op) {
  CGGradientRef grad = create_cg_gradient(cs, op);
  if (grad == NULL) {
    return;
  }
  CGGradientDrawingOptions opts =
      kCGGradientDrawsBeforeStartLocation | kCGGradientDrawsAfterEndLocation;
  if (op->paint_kind == PRISM_PAINT_LINEAR_GRADIENT) {
    CGContextDrawLinearGradient(
        cg,
        grad,
        CGPointMake((CGFloat)op->gradient_start.x, (CGFloat)op->gradient_start.y),
        CGPointMake((CGFloat)op->gradient_end.x, (CGFloat)op->gradient_end.y),
        opts);
  } else if (op->paint_kind == PRISM_PAINT_RADIAL_GRADIENT) {
    CGPoint center = CGPointMake((CGFloat)op->gradient_center.x, (CGFloat)op->gradient_center.y);
    CGContextDrawRadialGradient(
        cg,
        grad,
        center,
        0.0,
        center,
        (CGFloat)op->gradient_radius,
        opts);
  }
  CGGradientRelease(grad);
}

static void fill_path_with_paint(
    CGContextRef cg,
    CGColorSpaceRef cs,
    CGPathRef path,
    int32_t fill_rule,
    const prism_locus_op_t *op) {
  if (path == NULL || op == NULL || op->paint_kind == PRISM_PAINT_NONE) {
    return;
  }
  if (op->paint_kind == PRISM_PAINT_SOLID) {
    if (op->color.a <= 0.0) {
      return;
    }
    set_fill_rgba(cg, cs, op->color.r, op->color.g, op->color.b, op->color.a);
    CGContextAddPath(cg, path);
    if (fill_rule == PRISM_FILL_RULE_EVEN_ODD) {
      CGContextEOFillPath(cg);
    } else {
      CGContextFillPath(cg);
    }
  } else if (op->paint_kind == PRISM_PAINT_LINEAR_GRADIENT ||
             op->paint_kind == PRISM_PAINT_RADIAL_GRADIENT) {
    CGContextSaveGState(cg);
    CGContextAddPath(cg, path);
    if (fill_rule == PRISM_FILL_RULE_EVEN_ODD) {
      CGContextEOClip(cg);
    } else {
      CGContextClip(cg);
    }
    draw_gradient_in_current_clip(cg, cs, op);
    CGContextRestoreGState(cg);
  }
}

static void stroke_path_with_paint(
    CGContextRef cg,
    CGColorSpaceRef cs,
    CGPathRef path,
    double line_width,
    const prism_locus_op_t *op) {
  if (path == NULL || op == NULL || op->paint_kind == PRISM_PAINT_NONE || line_width <= 0.0) {
    return;
  }
  if (op->paint_kind == PRISM_PAINT_SOLID) {
    if (op->color.a <= 0.0) {
      return;
    }
    CGFloat comps[4] = {
        (CGFloat)op->color.r,
        (CGFloat)op->color.g,
        (CGFloat)op->color.b,
        (CGFloat)op->color.a,
    };
    CGContextSetStrokeColorSpace(cg, cs);
    CGContextSetStrokeColor(cg, comps);
    apply_stroke_geometry(cg, op, line_width);
    CGContextAddPath(cg, path);
    CGContextStrokePath(cg);
  } else if (op->paint_kind == PRISM_PAINT_LINEAR_GRADIENT ||
             op->paint_kind == PRISM_PAINT_RADIAL_GRADIENT) {
    CGContextSaveGState(cg);
    apply_stroke_geometry(cg, op, line_width);
    CGContextAddPath(cg, path);
    CGContextReplacePathWithStrokedPath(cg);
    CGContextClip(cg);
    draw_gradient_in_current_clip(cg, cs, op);
    CGContextRestoreGState(cg);
  }
}

static void draw_rect_fill_with_paint(
    CGContextRef cg,
    CGColorSpaceRef cs,
    const prism_locus_op_t *op) {
  if (op->paint_kind == PRISM_PAINT_NONE || op->rect.width <= 0.0 || op->rect.height <= 0.0) {
    return;
  }
  CGRect cr = CGRectMake(
      (CGFloat)op->rect.x,
      (CGFloat)op->rect.y,
      (CGFloat)op->rect.width,
      (CGFloat)op->rect.height);
  if (op->paint_kind == PRISM_PAINT_SOLID) {
    if (op->color.a <= 0.0) {
      return;
    }
    /* Disable AA on axis-aligned snapped solid rects to guarantee zero fractional-DPI seams. */
    CGAffineTransform ctm = CGContextGetCTM(cg);
    int axis_aligned = (fabs((double)ctm.b) <= 1e-9 && fabs((double)ctm.c) <= 1e-9);
    if (axis_aligned) {
      CGContextSetShouldAntialias(cg, false);
    }
    set_fill_rgba(cg, cs, op->color.r, op->color.g, op->color.b, op->color.a);
    CGContextFillRect(cg, cr);
    if (axis_aligned) {
      CGContextSetShouldAntialias(cg, true);
    }
  } else if (op->paint_kind == PRISM_PAINT_LINEAR_GRADIENT ||
             op->paint_kind == PRISM_PAINT_RADIAL_GRADIENT) {
    CGContextSaveGState(cg);
    CGContextClipToRect(cg, cr);
    draw_gradient_in_current_clip(cg, cs, op);
    CGContextRestoreGState(cg);
  }
}

static void draw_rect_stroke_aligned(
    CGContextRef cg,
    CGColorSpaceRef cs,
    const prism_locus_op_t *op) {
  double w = op->rect.width;
  double h = op->rect.height;
  double sw = op->stroke_width;
  if (op->paint_kind == PRISM_PAINT_NONE || w <= 0.0 || h <= 0.0 || sw <= 0.0) {
    return;
  }
  if (op->stroke_alignment == PRISM_STROKE_ALIGN_INSIDE) {
    if (sw * 2.0 >= w || sw * 2.0 >= h) {
      draw_rect_fill_with_paint(cg, cs, op);
      return;
    }
    double half = sw * 0.5;
    CGRect inset_r = CGRectMake(
        (CGFloat)(op->rect.x + half),
        (CGFloat)(op->rect.y + half),
        (CGFloat)(w - sw),
        (CGFloat)(h - sw));
    CGPathRef p = CGPathCreateWithRect(inset_r, NULL);
    if (p != NULL) {
      stroke_path_with_paint(cg, cs, p, sw, op);
      CGPathRelease(p);
    }
    return;
  }
  if (op->stroke_alignment == PRISM_STROKE_ALIGN_OUTSIDE) {
    double half = sw * 0.5;
    CGRect outset_r = CGRectMake(
        (CGFloat)(op->rect.x - half),
        (CGFloat)(op->rect.y - half),
        (CGFloat)(w + sw),
        (CGFloat)(h + sw));
    CGPathRef p = CGPathCreateWithRect(outset_r, NULL);
    if (p != NULL) {
      stroke_path_with_paint(cg, cs, p, sw, op);
      CGPathRelease(p);
    }
    return;
  }
  CGRect cr = CGRectMake((CGFloat)op->rect.x, (CGFloat)op->rect.y, (CGFloat)w, (CGFloat)h);
  CGPathRef p = CGPathCreateWithRect(cr, NULL);
  if (p != NULL) {
    stroke_path_with_paint(cg, cs, p, sw, op);
    CGPathRelease(p);
  }
}

static void draw_rounded_rect_stroke_aligned(
    CGContextRef cg,
    CGColorSpaceRef cs,
    const prism_locus_op_t *op) {
  double w = op->rounded_rect.rect.width;
  double h = op->rounded_rect.rect.height;
  double sw = op->stroke_width;
  if (op->paint_kind == PRISM_PAINT_NONE || w <= 0.0 || h <= 0.0 || sw <= 0.0) {
    return;
  }
  if (op->stroke_alignment == PRISM_STROKE_ALIGN_INSIDE) {
    CGPathRef orig = create_rounded_rect_path(&op->rounded_rect);
    if (orig == NULL) {
      return;
    }
    if (sw * 2.0 >= w || sw * 2.0 >= h) {
      fill_path_with_paint(cg, cs, orig, PRISM_FILL_RULE_NON_ZERO, op);
    } else {
      CGContextSaveGState(cg);
      CGContextAddPath(cg, orig);
      CGContextClip(cg);
      stroke_path_with_paint(cg, cs, orig, sw * 2.0, op);
      CGContextRestoreGState(cg);
    }
    CGPathRelease(orig);
    return;
  }
  if (op->stroke_alignment == PRISM_STROKE_ALIGN_OUTSIDE) {
    prism_rounded_rect_t out_rr;
    if (inflate_rounded_rect(&op->rounded_rect, sw * 0.5, &out_rr)) {
      CGPathRef p = create_rounded_rect_path(&out_rr);
      if (p != NULL) {
        stroke_path_with_paint(cg, cs, p, sw, op);
        CGPathRelease(p);
      }
    }
    return;
  }
  CGPathRef p = create_rounded_rect_path(&op->rounded_rect);
  if (p != NULL) {
    stroke_path_with_paint(cg, cs, p, sw, op);
    CGPathRelease(p);
  }
}

static void draw_path_stroke_aligned(
    CGContextRef cg,
    CGColorSpaceRef cs,
    const prism_locus_op_t *op) {
  double sw = op->stroke_width;
  if (op->paint_kind == PRISM_PAINT_NONE || sw <= 0.0) {
    return;
  }
  int has_closed = 0;
  CGPathRef p = create_cg_path_from_op(op, &has_closed);
  if (p == NULL) {
    return;
  }
  if (CGPathIsEmpty(p)) {
    CGPathRelease(p);
    return;
  }
  /* Per @locus StrokeStyle::effective_path_outset, open paths fall back to Center alignment. */
  int32_t eff_align = has_closed ? op->stroke_alignment : PRISM_STROKE_ALIGN_CENTER;
  if (eff_align == PRISM_STROKE_ALIGN_INSIDE) {
    CGContextSaveGState(cg);
    CGContextAddPath(cg, p);
    if (op->path_fill_rule == PRISM_FILL_RULE_EVEN_ODD) {
      CGContextEOClip(cg);
    } else {
      CGContextClip(cg);
    }
    stroke_path_with_paint(cg, cs, p, sw * 2.0, op);
    CGContextRestoreGState(cg);
  } else if (eff_align == PRISM_STROKE_ALIGN_OUTSIDE) {
    CGContextSaveGState(cg);
    CGContextBeginTransparencyLayer(cg, NULL);
    CGContextSetBlendMode(cg, kCGBlendModeNormal);
    stroke_path_with_paint(cg, cs, p, sw * 2.0, op);
    CGContextSetBlendMode(cg, kCGBlendModeDestinationOut);
    set_fill_rgba(cg, cs, 0.0, 0.0, 0.0, 1.0);
    CGContextAddPath(cg, p);
    if (op->path_fill_rule == PRISM_FILL_RULE_EVEN_ODD) {
      CGContextEOFillPath(cg);
    } else {
      CGContextFillPath(cg);
    }
    CGContextEndTransparencyLayer(cg);
    CGContextRestoreGState(cg);
  } else {
    stroke_path_with_paint(cg, cs, p, sw, op);
  }
  CGPathRelease(p);
}

static void draw_box_shadow_macos(
    CGContextRef cg,
    CGColorSpaceRef cs,
    const prism_locus_op_t *op) {
  if (op == NULL || op->color.a <= 0.0 ||
      op->rounded_rect.rect.width <= 0.0 || op->rounded_rect.rect.height <= 0.0) {
    return;
  }
  CGRect clip_bb = CGContextGetClipBoundingBox(cg);
  if (CGRectIsEmpty(clip_bb) || CGRectIsNull(clip_bb)) {
    return;
  }

  CGPathRef box_path = create_rounded_rect_path(&op->rounded_rect);
  if (box_path == NULL) {
    return;
  }

  double blur = (op->shadow_blur_radius > 0.0) ? op->shadow_blur_radius : 0.0;
  CGAffineTransform ctm = CGContextGetCTM(cg);
  double det = fabs((double)ctm.a * (double)ctm.d - (double)ctm.b * (double)ctm.c);
  double ctm_scale = (det > 0.0 && isfinite(det)) ? sqrt(det) : 1.0;

  if (!op->shadow_inset) {
    /* Outer box shadow: apply spread_radius, cull if ink bounds do not intersect active clip,
     * and exclude box interior so semi-transparent boxes have ZERO black artifact. */
    prism_rounded_rect_t spread_rr;
    if (!inflate_rounded_rect(&op->rounded_rect, op->shadow_spread_radius, &spread_rr)) {
      CGPathRelease(box_path);
      return;
    }
    double blur_ext = 3.0 * blur + 4.0;
    CGRect shadow_ink = CGRectMake(
        (CGFloat)(spread_rr.rect.x + op->shadow_offset.x - blur_ext),
        (CGFloat)(spread_rr.rect.y + op->shadow_offset.y - blur_ext),
        (CGFloat)(spread_rr.rect.width + 2.0 * blur_ext),
        (CGFloat)(spread_rr.rect.height + 2.0 * blur_ext));
    if (!CGRectIntersectsRect(shadow_ink, clip_bb)) {
      CGPathRelease(box_path);
      return;
    }
    CGRect outer_clip = CGRectInset(clip_bb, -8.0, -8.0);
    CGMutablePathRef excl_path = CGPathCreateMutable();
    if (excl_path == NULL) {
      CGPathRelease(box_path);
      return;
    }
    CGPathAddRect(excl_path, NULL, outer_clip);
    CGPathAddPath(excl_path, NULL, box_path);

    CGContextSaveGState(cg);
    CGContextAddPath(cg, excl_path);
    CGContextEOClip(cg);

    if (blur <= 0.0) {
      spread_rr.rect.x += op->shadow_offset.x;
      spread_rr.rect.y += op->shadow_offset.y;
      CGPathRef sp = create_rounded_rect_path(&spread_rr);
      if (sp != NULL) {
        set_fill_rgba(cg, cs, op->color.r, op->color.g, op->color.b, op->color.a);
        CGContextAddPath(cg, sp);
        CGContextFillPath(cg);
        CGPathRelease(sp);
      }
    } else {
      /* Place caster strictly left of clip_bb.min_x in current user space so it can NEVER
       * land inside any active partial damage rect or transformed coordinate space (DEF-01). */
      double clip_min_x = (double)CGRectGetMinX(clip_bb);
      double caster_max_x = spread_rr.rect.x + spread_rr.rect.width;
      double far_x = fmax(0.0, caster_max_x - clip_min_x) + 6.0 * blur + 1024.0;
      spread_rr.rect.x -= far_x;
      CGPathRef caster = create_rounded_rect_path(&spread_rr);
      if (caster != NULL) {
        CGFloat comps[4] = {
            (CGFloat)op->color.r,
            (CGFloat)op->color.g,
            (CGFloat)op->color.b,
            (CGFloat)op->color.a,
        };
        CGColorRef shadow_col = CGColorCreate(cs, comps);
        if (shadow_col != NULL) {
          double ldx = far_x + op->shadow_offset.x;
          double ldy = op->shadow_offset.y;
          double dev_dx = (double)ctm.a * ldx + (double)ctm.c * ldy;
          double dev_dy = (double)ctm.b * ldx + (double)ctm.d * ldy;
          double dev_blur = blur * ctm_scale;
          CGContextSetShadowWithColor(
              cg,
              CGSizeMake((CGFloat)dev_dx, (CGFloat)dev_dy),
              (CGFloat)dev_blur,
              shadow_col);
          set_fill_rgba(cg, cs, 0.0, 0.0, 0.0, 1.0);
          CGContextAddPath(cg, caster);
          CGContextFillPath(cg);
          CGColorRelease(shadow_col);
        }
        CGPathRelease(caster);
      }
    }
    CGContextRestoreGState(cg);
    CGPathRelease(excl_path);
    CGPathRelease(box_path);
    return;
  }

  /* Inset box shadow: cull if box does not intersect active clip; strictly clipped inside box_path. */
  CGRect box_r = CGRectMake(
      (CGFloat)op->rounded_rect.rect.x,
      (CGFloat)op->rounded_rect.rect.y,
      (CGFloat)op->rounded_rect.rect.width,
      (CGFloat)op->rounded_rect.rect.height);
  if (!CGRectIntersectsRect(box_r, clip_bb)) {
    CGPathRelease(box_path);
    return;
  }

  CGContextSaveGState(cg);
  CGContextAddPath(cg, box_path);
  CGContextClip(cg);

  prism_rounded_rect_t hole_rr;
  int has_hole = inflate_rounded_rect(&op->rounded_rect, -op->shadow_spread_radius, &hole_rr);
  if (!has_hole) {
    /* Inner cutout collapsed completely -> entire interior receives shadow color. */
    set_fill_rgba(cg, cs, op->color.r, op->color.g, op->color.b, op->color.a);
    CGContextAddPath(cg, box_path);
    CGContextFillPath(cg);
  } else {
    double pad = 3.0 * blur + fabs(op->shadow_offset.x) + fabs(op->shadow_offset.y) +
                 fabs(op->shadow_spread_radius) + 64.0;
    CGRect frame_rect = CGRectMake(
        (CGFloat)(op->rounded_rect.rect.x - pad),
        (CGFloat)(op->rounded_rect.rect.y - pad),
        (CGFloat)(op->rounded_rect.rect.width + 2.0 * pad),
        (CGFloat)(op->rounded_rect.rect.height + 2.0 * pad));
    if (blur <= 0.0) {
      hole_rr.rect.x += op->shadow_offset.x;
      hole_rr.rect.y += op->shadow_offset.y;
      CGPathRef hole_path = create_rounded_rect_path(&hole_rr);
      if (hole_path != NULL) {
        CGMutablePathRef ring = CGPathCreateMutable();
        if (ring != NULL) {
          CGPathAddRect(ring, NULL, frame_rect);
          CGPathAddPath(ring, NULL, hole_path);
          set_fill_rgba(cg, cs, op->color.r, op->color.g, op->color.b, op->color.a);
          CGContextAddPath(cg, ring);
          CGContextEOFillPath(cg);
          CGPathRelease(ring);
        }
        CGPathRelease(hole_path);
      }
    } else {
      double safe_min_x = fmin((double)CGRectGetMinX(clip_bb), op->rounded_rect.rect.x);
      double frame_max_x = (double)CGRectGetMaxX(frame_rect);
      double far_x = fmax(0.0, frame_max_x - safe_min_x) + 6.0 * blur + 1024.0;
      CGRect shifted_frame = CGRectOffset(frame_rect, (CGFloat)(-far_x), 0.0);
      hole_rr.rect.x -= far_x;
      CGPathRef hole_path = create_rounded_rect_path(&hole_rr);
      if (hole_path != NULL) {
        CGMutablePathRef ring = CGPathCreateMutable();
        if (ring != NULL) {
          CGPathAddRect(ring, NULL, shifted_frame);
          CGPathAddPath(ring, NULL, hole_path);
          CGFloat comps[4] = {
              (CGFloat)op->color.r,
              (CGFloat)op->color.g,
              (CGFloat)op->color.b,
              (CGFloat)op->color.a,
          };
          CGColorRef shadow_col = CGColorCreate(cs, comps);
          if (shadow_col != NULL) {
            double ldx = far_x + op->shadow_offset.x;
            double ldy = op->shadow_offset.y;
            double dev_dx = (double)ctm.a * ldx + (double)ctm.c * ldy;
            double dev_dy = (double)ctm.b * ldx + (double)ctm.d * ldy;
            double dev_blur = blur * ctm_scale;
            CGContextSetShadowWithColor(
                cg,
                CGSizeMake((CGFloat)dev_dx, (CGFloat)dev_dy),
                (CGFloat)dev_blur,
                shadow_col);
            set_fill_rgba(cg, cs, 0.0, 0.0, 0.0, 1.0);
            CGContextAddPath(cg, ring);
            CGContextEOFillPath(cg);
            CGColorRelease(shadow_col);
          }
          CGPathRelease(ring);
        }
        CGPathRelease(hole_path);
      }
    }
  }

  CGContextRestoreGState(cg);
  CGPathRelease(box_path);
}

static int32_t draw_image_macos(
    prism_macos_host_t *host,
    CGContextRef cg,
    const prism_locus_op_t *op) {
  if (host == NULL || cg == NULL || op == NULL ||
      op->rect.width <= 0.0 || op->rect.height <= 0.0 ||
      op->image_id < PRISM_IMAGE_ID_MIN) {
    return PRISM_OK;
  }
  const prism_image_view_t *iv = prism_image_pool_get(&host->image_pool, op->image_id);
  if (iv == NULL || iv->width <= 0 || iv->height <= 0 || iv->rgba8_pixels == NULL) {
    /* Unregistered image IDs skip safely without crashing or polluting pixels. */
    return PRISM_OK;
  }

  int32_t img_w = iv->width;
  int32_t img_h = iv->height;
  CGImageRef cg_img = (CGImageRef)iv->native_handle;
  if (cg_img == NULL) {
    size_t byte_len = (size_t)img_w * (size_t)img_h * 4U;
    CFDataRef cf_data = CFDataCreate(kCFAllocatorDefault, iv->rgba8_pixels, (CFIndex)byte_len);
    if (cf_data == NULL) {
      return PRISM_ERR_OUT_OF_MEMORY;
    }
    CGDataProviderRef provider = CGDataProviderCreateWithCFData(cf_data);
    CFRelease(cf_data);
    if (provider == NULL) {
      return PRISM_ERR_OUT_OF_MEMORY;
    }
    cg_img = CGImageCreate(
        (size_t)img_w,
        (size_t)img_h,
        8,
        32,
        (size_t)img_w * 4U,
        host->color_space,
        (CGBitmapInfo)(kCGImageAlphaLast | kCGBitmapByteOrder32Big),
        provider,
        NULL,
        true,
        kCGRenderingIntentDefault);
    CGDataProviderRelease(provider);
    if (cg_img == NULL) {
      return PRISM_ERR_OUT_OF_MEMORY;
    }
    atomic_fetch_add(&g_prism_macos_image_cg_live, 1);
    host->stats.image_cg_alloc_count += 1;
    int32_t set_rc = prism_image_pool_set_native(
        &host->image_pool, op->image_id, (void *)cg_img, host->image_generation);
    if (set_rc != PRISM_OK) {
      CGImageRelease(cg_img);
      atomic_fetch_sub(&g_prism_macos_image_cg_live, 1);
      host->stats.image_cg_release_count += 1;
      return set_rc;
    }
  }

  double sx = 0.0;
  double sy = 0.0;
  double sw = (double)img_w;
  double sh = (double)img_h;
  CGImageRef cropped = NULL;
  CGImageRef draw_img = cg_img;

  if (op->has_source_rect) {
    double x0 = fmax(0.0, fmin((double)img_w, op->source_rect.x));
    double y0 = fmax(0.0, fmin((double)img_h, op->source_rect.y));
    double x1 = fmax(x0, fmin((double)img_w, op->source_rect.x + op->source_rect.width));
    double y1 = fmax(y0, fmin((double)img_h, op->source_rect.y + op->source_rect.height));
    sx = x0;
    sy = y0;
    sw = x1 - x0;
    sh = y1 - y0;
    if (sw <= 0.0 || sh <= 0.0) {
      return PRISM_OK;
    }
    if (sx > 0.0 || sy > 0.0 || sw < (double)img_w || sh < (double)img_h) {
      cropped = CGImageCreateWithImageInRect(
          cg_img, CGRectMake((CGFloat)sx, (CGFloat)sy, (CGFloat)sw, (CGFloat)sh));
      if (cropped == NULL) {
        return PRISM_OK;
      }
      draw_img = cropped;
      sw = (double)CGImageGetWidth(cropped);
      sh = (double)CGImageGetHeight(cropped);
      if (sw <= 0.0 || sh <= 0.0) {
        CGImageRelease(cropped);
        return PRISM_OK;
      }
    }
  }

  double rx = op->rect.x;
  double ry = op->rect.y;
  double rw = op->rect.width;
  double rh = op->rect.height;
  double dx = rx;
  double dy = ry;
  double dw = rw;
  double dh = rh;

  switch (op->image_fit) {
    case PRISM_IMAGE_FIT_CONTAIN: {
      double s = fmin(rw / sw, rh / sh);
      dw = sw * s;
      dh = sh * s;
      dx = rx + (rw - dw) * 0.5;
      dy = ry + (rh - dh) * 0.5;
      break;
    }
    case PRISM_IMAGE_FIT_COVER: {
      double s = fmax(rw / sw, rh / sh);
      dw = sw * s;
      dh = sh * s;
      dx = rx + (rw - dw) * 0.5;
      dy = ry + (rh - dh) * 0.5;
      break;
    }
    case PRISM_IMAGE_FIT_SCALE_DOWN: {
      double s = fmin(1.0, fmin(rw / sw, rh / sh));
      dw = sw * s;
      dh = sh * s;
      dx = rx + (rw - dw) * 0.5;
      dy = ry + (rh - dh) * 0.5;
      break;
    }
    case PRISM_IMAGE_FIT_NONE:
      dw = sw;
      dh = sh;
      dx = rx + (rw - dw) * 0.5;
      dy = ry + (rh - dh) * 0.5;
      break;
    case PRISM_IMAGE_FIT_FILL:
    default:
      break;
  }

  CGContextSaveGState(cg);
  if (corner_radii_has_any_radius(&op->image_radii)) {
    prism_rounded_rect_t rr;
    rr.rect = op->rect;
    rr.radii = op->image_radii;
    CGPathRef clip_p = create_rounded_rect_path(&rr);
    if (clip_p != NULL) {
      CGContextAddPath(cg, clip_p);
      CGContextClip(cg);
      CGPathRelease(clip_p);
    }
  } else {
    CGContextClipToRect(cg, CGRectMake((CGFloat)rx, (CGFloat)ry, (CGFloat)rw, (CGFloat)rh));
  }

  /* Locally unflip Y around the destination box so row 0 renders at the top edge. */
  CGContextTranslateCTM(cg, (CGFloat)dx, (CGFloat)(dy + dh));
  CGContextScaleCTM(cg, 1.0, -1.0);
  CGContextDrawImage(cg, CGRectMake(0.0, 0.0, (CGFloat)dw, (CGFloat)dh), draw_img);
  CGContextRestoreGState(cg);

  if (cropped != NULL) {
    CGImageRelease(cropped);
  }
  host->stats.image_draw_calls += 1;
  return PRISM_OK;
}

/* ---- Single-pass union-clipped persistent backing rasterizer (Layer 0 & Layer 2) ---- */

static int32_t rasterize_commit_to_plane(
    prism_macos_host_t *host,
    const prism_frame_commit_view_t *commit,
    int is_overlay) {
  CGContextRef target_cg = is_overlay ? host->overlay_backing_cg : host->backing_cg;
  uint8_t *target_pixels = is_overlay ? host->overlay_backing_pixels : host->backing_pixels;
  /* Detect lost or dimension-mismatched GPU/backing surface BEFORE noop fast-path. */
  if (is_overlay) {
    if (!host->surface_valid || !macos_overlay_backing_matches_host(host)) {
      return PRISM_ERR_MACOS_SURFACE_LOST;
    }
    if (host->fail_next_overlay_raster_for_test) {
      host->fail_next_overlay_raster_for_test = 0;
      return PRISM_ERR_MACOS_SURFACE_LOST;
    }
  } else if (!host->surface_valid || target_cg == NULL || target_pixels == NULL) {
    return PRISM_ERR_MACOS_SURFACE_LOST;
  }

  if (prism_frame_commit_is_noop(commit)) {
    if (is_overlay) {
      host->stats.overlay_skipped_noop_frames += 1;
    } else {
      host->stats.skipped_noop_frames += 1;
      host->stats.last_metal_upload_pixels = 0;
    }
    return PRISM_OK;
  }

  CGContextRef cg = target_cg;
  if (is_overlay) {
    host->stats.overlay_backing_draw_count += 1;
    if (prism_frame_commit_has_damage(commit) && !prism_frame_commit_has_ops(commit)) {
      host->stats.overlay_clear_only_frames += 1;
    }
  } else {
    host->stats.backing_draw_count += 1;
    if (prism_frame_commit_has_damage(commit) && !prism_frame_commit_has_ops(commit)) {
      host->stats.clear_only_frames += 1;
    }
  }

  int32_t dcount = commit->damage_count;
  if (dcount <= 0) {
    return PRISM_OK;
  }
  CGRect inline_rects[32];
  CGRect *cg_rects = inline_rects;
  if (dcount > 32) {
    cg_rects = (CGRect *)malloc((size_t)dcount * sizeof(CGRect));
    if (cg_rects == NULL) {
      if (is_overlay) {
        host->stats.overlay_raster_errors += 1;
      } else {
        host->stats.raster_errors += 1;
      }
      return PRISM_ERR_OUT_OF_MEMORY;
    }
  }
  for (int32_t i = 0; i < dcount; i++) {
    prism_rect_t r;
    int32_t rc = prism_locus_damage_rect(commit, i, &r);
    if (rc != PRISM_OK) {
      if (cg_rects != inline_rects) free(cg_rects);
      if (is_overlay) {
        host->stats.overlay_raster_errors += 1;
      } else {
        host->stats.raster_errors += 1;
      }
      return rc;
    }
    cg_rects[i] = CGRectMake((CGFloat)r.x, (CGFloat)r.y, (CGFloat)r.width, (CGFloat)r.height);
  }

  CGContextSaveGState(cg);
  /* Establish top-left origin (+X right, +Y down) scaled to physical backing pixels. */
  CGContextTranslateCTM(cg, 0.0, (CGFloat)host->phys_height);
  CGContextScaleCTM(cg, (CGFloat)host->scale_factor, -(CGFloat)host->scale_factor);
  CGContextSetShouldAntialias(cg, true);
  CGContextSetAllowsFontSmoothing(cg, true);
  CGContextSetShouldSmoothFonts(cg, true);

  /*
   * Clip ONCE to the exact non-overlapping union of all damage_rects.
   * Overlapping damage rectangles are merged into a single clip mask by CoreGraphics,
   * guaranteeing zero double-blending on semi-transparent fills.
   */
  if (dcount > 0) {
    CGContextClipToRects(cg, cg_rects, (size_t)dcount);
  }

  /* Clear ONLY the clipped union damage region: bg color for Layer 0, transparent (0,0,0,0) for Layer 2. */
  CGContextSaveGState(cg);
  CGContextSetBlendMode(cg, kCGBlendModeCopy);
  CGContextSetShouldAntialias(cg, false);
  if (is_overlay) {
    set_fill_rgba(cg, host->color_space, 0.0, 0.0, 0.0, 0.0);
  } else {
    set_fill_rgba(
        cg,
        host->color_space,
        (double)host->bg_r / 255.0,
        (double)host->bg_g / 255.0,
        (double)host->bg_b / 255.0,
        (double)host->bg_a / 255.0);
  }
  CGContextFillRect(
      cg, CGRectMake(0.0, 0.0, (CGFloat)host->logical_width, (CGFloat)host->logical_height));
  CGContextRestoreGState(cg);

  /* Replay RenderOp stream ONCE in original topological order (skipped when !has_ops). */
  int32_t raster_rc = PRISM_OK;
  if (prism_frame_commit_has_ops(commit)) {
    prism_locus_op_cursor_t cur;
    prism_locus_op_cursor_init(&cur, commit);
    prism_locus_op_t op;
    int32_t step;
    while ((step = prism_locus_next_op(&cur, &op)) == 1) {
      switch (op.opcode) {
        case PRISM_LOCUS_OP_PUSH_TRANSFORM: {
          CGContextSaveGState(cg);
          CGAffineTransform m = CGAffineTransformMake(
              (CGFloat)op.transform.a,
              (CGFloat)op.transform.b,
              (CGFloat)op.transform.c,
              (CGFloat)op.transform.d,
              (CGFloat)op.transform.e,
              (CGFloat)op.transform.f);
          CGContextConcatCTM(cg, m);
          break;
        }
        case PRISM_LOCUS_OP_POP_TRANSFORM:
          CGContextRestoreGState(cg);
          break;

        case PRISM_LOCUS_OP_PUSH_CLIP_RECT:
          CGContextSaveGState(cg);
          CGContextClipToRect(
              cg,
              CGRectMake(
                  (CGFloat)op.rect.x,
                  (CGFloat)op.rect.y,
                  (CGFloat)op.rect.width,
                  (CGFloat)op.rect.height));
          break;

        case PRISM_LOCUS_OP_PUSH_CLIP_ROUNDED_RECT: {
          CGContextSaveGState(cg);
          CGPathRef p = create_rounded_rect_path(&op.rounded_rect);
          if (p != NULL) {
            CGContextAddPath(cg, p);
            CGContextClip(cg);
            CGPathRelease(p);
          }
          break;
        }

        case PRISM_LOCUS_OP_PUSH_CLIP_PATH: {
          host->stats.clip_path_calls += 1;
          CGContextSaveGState(cg);
          CGPathRef p = create_cg_path_from_op(&op, NULL);
          if (p == NULL || CGPathIsEmpty(p)) {
            CGContextClipToRect(cg, CGRectZero);
          } else {
            CGContextAddPath(cg, p);
            if (op.path_fill_rule == PRISM_FILL_RULE_EVEN_ODD) {
              CGContextEOClip(cg);
            } else {
              CGContextClip(cg);
            }
          }
          if (p != NULL) {
            CGPathRelease(p);
          }
          break;
        }

        case PRISM_LOCUS_OP_POP_CLIP:
          CGContextRestoreGState(cg);
          break;

        case PRISM_LOCUS_OP_PUSH_OPACITY_LAYER:
          CGContextSaveGState(cg);
          CGContextSetAlpha(cg, (CGFloat)op.opacity);
          CGContextSetBlendMode(cg, cg_blend_mode_from_locus(op.blend_mode));
          if (op.rect.width > 0.0 && op.rect.height > 0.0) {
            CGContextBeginTransparencyLayerWithRect(
                cg,
                CGRectMake(
                    (CGFloat)op.rect.x,
                    (CGFloat)op.rect.y,
                    (CGFloat)op.rect.width,
                    (CGFloat)op.rect.height),
                NULL);
          } else {
            CGContextBeginTransparencyLayer(cg, NULL);
          }
          CGContextSetBlendMode(cg, kCGBlendModeNormal);
          break;

        case PRISM_LOCUS_OP_POP_OPACITY_LAYER:
          CGContextEndTransparencyLayer(cg);
          CGContextRestoreGState(cg);
          break;

        case PRISM_LOCUS_OP_DRAW_RECT_FILL:
          if (op.paint_kind == PRISM_PAINT_LINEAR_GRADIENT ||
              op.paint_kind == PRISM_PAINT_RADIAL_GRADIENT) {
            host->stats.gradient_draw_calls += 1;
          }
          draw_rect_fill_with_paint(cg, host->color_space, &op);
          break;

        case PRISM_LOCUS_OP_DRAW_RECT_STROKE:
          if (op.paint_kind == PRISM_PAINT_LINEAR_GRADIENT ||
              op.paint_kind == PRISM_PAINT_RADIAL_GRADIENT) {
            host->stats.gradient_draw_calls += 1;
          }
          draw_rect_stroke_aligned(cg, host->color_space, &op);
          break;

        case PRISM_LOCUS_OP_DRAW_ROUNDED_RECT_FILL:
          if (op.paint_kind != PRISM_PAINT_NONE) {
            if (op.paint_kind == PRISM_PAINT_LINEAR_GRADIENT ||
                op.paint_kind == PRISM_PAINT_RADIAL_GRADIENT) {
              host->stats.gradient_draw_calls += 1;
            }
            CGPathRef p = create_rounded_rect_path(&op.rounded_rect);
            if (p != NULL) {
              fill_path_with_paint(cg, host->color_space, p, PRISM_FILL_RULE_NON_ZERO, &op);
              CGPathRelease(p);
            }
          }
          break;

        case PRISM_LOCUS_OP_DRAW_ROUNDED_RECT_STROKE:
          if (op.paint_kind == PRISM_PAINT_LINEAR_GRADIENT ||
              op.paint_kind == PRISM_PAINT_RADIAL_GRADIENT) {
            host->stats.gradient_draw_calls += 1;
          }
          draw_rounded_rect_stroke_aligned(cg, host->color_space, &op);
          break;

        case PRISM_LOCUS_OP_DRAW_BOX_SHADOW:
          host->stats.box_shadow_draw_calls += 1;
          draw_box_shadow_macos(cg, host->color_space, &op);
          break;

        case PRISM_LOCUS_OP_DRAW_PATH_FILL: {
          host->stats.path_draw_calls += 1;
          if (op.paint_kind != PRISM_PAINT_NONE) {
            if (op.paint_kind == PRISM_PAINT_LINEAR_GRADIENT ||
                op.paint_kind == PRISM_PAINT_RADIAL_GRADIENT) {
              host->stats.gradient_draw_calls += 1;
            }
            CGPathRef p = create_cg_path_from_op(&op, NULL);
            if (p != NULL) {
              if (!CGPathIsEmpty(p)) {
                fill_path_with_paint(cg, host->color_space, p, op.path_fill_rule, &op);
              }
              CGPathRelease(p);
            }
          }
          break;
        }

        case PRISM_LOCUS_OP_DRAW_PATH_STROKE:
          host->stats.path_draw_calls += 1;
          if (op.paint_kind == PRISM_PAINT_LINEAR_GRADIENT ||
              op.paint_kind == PRISM_PAINT_RADIAL_GRADIENT) {
            host->stats.gradient_draw_calls += 1;
          }
          draw_path_stroke_aligned(cg, host->color_space, &op);
          break;

        case PRISM_LOCUS_OP_DRAW_TEXT_RUN: {
          int32_t trc = prism_macos_text_draw(&host->text_engine, cg, &op);
          if (trc != PRISM_OK && raster_rc == PRISM_OK) {
            raster_rc = trc;
          }
          break;
        }

        case PRISM_LOCUS_OP_DRAW_IMAGE: {
          int32_t irc = draw_image_macos(host, cg, &op);
          if (irc != PRISM_OK && raster_rc == PRISM_OK) {
            raster_rc = irc;
          }
          break;
        }

        default:
          break;
      }
    }
    if (step < 0 && raster_rc == PRISM_OK) {
      raster_rc = step;
    }
  }

  CGContextRestoreGState(cg);

  /* Upload ONLY the damaged physical sub-regions to offscreen MTLTexture when Metal is active. */
  id<MTLTexture> target_mtl_tex = is_overlay ? host->overlay_mtl_texture : host->mtl_texture;
  id<MTLTexture> target_present_tex =
      is_overlay ? host->overlay_mtl_present_texture : host->mtl_present_texture;
  uint8_t *target_bgra = is_overlay ? host->overlay_bgra_pixels : host->bgra_pixels;
  int32_t *target_full_sync =
      is_overlay ? &host->overlay_present_needs_full_sync : &host->present_needs_full_sync;

  if (!is_overlay) {
    host->stats.last_metal_upload_pixels = 0;
  }
  if (host->active_backend == PRISM_MACOS_BACKEND_METAL && target_mtl_tex != nil) {
    int64_t uploaded = 0;
    for (int32_t i = 0; i < dcount; i++) {
      int32_t px0 = (int32_t)floor((double)cg_rects[i].origin.x * host->scale_factor);
      int32_t py0 = (int32_t)floor((double)cg_rects[i].origin.y * host->scale_factor);
      int32_t px1 = (int32_t)ceil(
          ((double)cg_rects[i].origin.x + (double)cg_rects[i].size.width) * host->scale_factor);
      int32_t py1 = (int32_t)ceil(
          ((double)cg_rects[i].origin.y + (double)cg_rects[i].size.height) * host->scale_factor);
      if (px0 < 0) px0 = 0;
      if (py0 < 0) py0 = 0;
      if (px1 > host->phys_width) px1 = host->phys_width;
      if (py1 > host->phys_height) py1 = host->phys_height;
      if (px1 > px0 && py1 > py0) {
        size_t stride = (size_t)host->phys_width * 4U;
        const uint8_t *src = target_pixels + (size_t)py0 * stride + (size_t)px0 * 4U;
        MTLRegion reg = MTLRegionMake2D(
            (NSUInteger)px0,
            (NSUInteger)py0,
            (NSUInteger)(px1 - px0),
            (NSUInteger)(py1 - py0));
        [target_mtl_tex replaceRegion:reg
                          mipmapLevel:0
                            withBytes:src
                          bytesPerRow:(NSUInteger)stride];
        if (!is_overlay) {
          host->stats.metal_upload_rects += 1;
          uploaded += (int64_t)(px1 - px0) * (int64_t)(py1 - py0);
        }

        if (host->window_mode == PRISM_MACOS_WINDOW_MODE_ONSCREEN &&
            !(*target_full_sync) &&
            target_present_tex != nil && target_bgra != NULL) {
          macos_swizzle_rgba_to_bgra_rect(
              target_pixels, target_bgra, host->phys_width, px0, py0, px1, py1);
          const uint8_t *bsrc = target_bgra + (size_t)py0 * stride + (size_t)px0 * 4U;
          [target_present_tex replaceRegion:reg
                                mipmapLevel:0
                                  withBytes:bsrc
                                bytesPerRow:(NSUInteger)stride];
        }
      }
    }
    if (!is_overlay) {
      host->stats.metal_upload_frames += 1;
      host->stats.last_metal_upload_pixels = uploaded;
    }

    if (host->window_mode == PRISM_MACOS_WINDOW_MODE_ONSCREEN &&
        target_present_tex != nil && target_bgra != NULL) {
      if (*target_full_sync) {
        macos_swizzle_rgba_to_bgra_rect(
            target_pixels,
            target_bgra,
            host->phys_width,
            0,
            0,
            host->phys_width,
            host->phys_height);
        MTLRegion full_reg = MTLRegionMake2D(
            0, 0, (NSUInteger)host->phys_width, (NSUInteger)host->phys_height);
        [target_present_tex replaceRegion:full_reg
                              mipmapLevel:0
                                withBytes:target_bgra
                              bytesPerRow:(NSUInteger)(host->phys_width * 4)];
        *target_full_sync = 0;
      }
      if (is_overlay) {
        if (host->overlay_mtl_layer != nil) {
          macos_present_overlay_metal_layer(host);
        }
      } else if (host->mtl_layer != nil) {
        macos_present_metal_layer(host);
      }
    }
  } else if (host->window_mode == PRISM_MACOS_WINDOW_MODE_ONSCREEN) {
    if (is_overlay && host->overlay_view != nil) {
      [host->overlay_view setNeedsDisplay:YES];
      if (host->in_live_resize || (host->view != nil && [host->view inLiveResize])) {
        [host->overlay_view displayIfNeeded];
      }
    } else if (!is_overlay && host->view != nil) {
      /* Onscreen CG fallback: trigger CALayer / PrismHostView::drawRect: presentation. */
      [host->view setNeedsDisplay:YES];
      if (host->in_live_resize || [host->view inLiveResize]) {
        [host->view displayIfNeeded];
      }
    }
  }

  if (cg_rects != inline_rects) {
    free(cg_rects);
  }
  if (raster_rc != PRISM_OK) {
    if (is_overlay) {
      host->stats.overlay_raster_errors += 1;
    } else {
      host->stats.raster_errors += 1;
    }
  }
  return raster_rc;
}

static int32_t rasterize_commit_to_backing(
    prism_macos_host_t *host,
    const prism_frame_commit_view_t *commit) {
  return rasterize_commit_to_plane(host, commit, 0);
}

static int32_t rasterize_overlay_commit_to_backing(
    prism_macos_host_t *host,
    const prism_frame_commit_view_t *commit) {
  return rasterize_commit_to_plane(host, commit, 1);
}

/* ---- Per-window C11 router callbacks (D-04, N-02: NO reentrant bridge calls inside!) ---- */

static int32_t macos_window_measure_text(
    void *user_data,
    uint64_t window_handle,
    const uint16_t *text_utf16,
    int32_t text_utf16_len,
    const uint16_t *font_family_utf16,
    int32_t font_family_utf16_len,
    const prism_text_measure_params_t *params,
    prism_text_measure_result_t *out_result) {
  prism_macos_host_t *host = (prism_macos_host_t *)user_data;
  if (host == NULL) {
    return PRISM_ERR_INVALID_ARG;
  }
  if (host->window_handle != PRISM_INVALID_WINDOW_HANDLE &&
      window_handle != host->window_handle) {
    host->stats.wrong_handle_callbacks += 1;
    return PRISM_ERR_STALE_WINDOW;
  }
  @autoreleasepool {
    host->in_host_callback += 1;
    int32_t rc = prism_macos_text_measure(
        &host->text_engine,
        text_utf16,
        text_utf16_len,
        font_family_utf16,
        font_family_utf16_len,
        params,
        out_result);
    host->in_host_callback -= 1;
    return rc;
  }
}

static void macos_window_release_layout_text(
    void *user_data,
    uint64_t window_handle,
    int32_t shaped_text_id) {
  prism_macos_host_t *host = (prism_macos_host_t *)user_data;
  if (host == NULL) {
    return;
  }
  if (host->window_handle != PRISM_INVALID_WINDOW_HANDLE &&
      window_handle != host->window_handle) {
    host->stats.wrong_handle_callbacks += 1;
    return;
  }
  host->in_host_callback += 1;
  (void)prism_text_pool_release_layout(&host->text_pool, shaped_text_id);
  host->in_host_callback -= 1;
}

static int32_t macos_window_caret_rect(
    void *user_data,
    uint64_t window_handle,
    int32_t shaped_text_id,
    int32_t utf16_offset,
    int32_t *out_valid,
    prism_rect_t *out_rect) {
  prism_macos_host_t *host = (prism_macos_host_t *)user_data;
  if (host == NULL) {
    return PRISM_ERR_INVALID_ARG;
  }
  if (host->window_handle != PRISM_INVALID_WINDOW_HANDLE &&
      window_handle != host->window_handle) {
    host->stats.wrong_handle_callbacks += 1;
    return PRISM_ERR_STALE_WINDOW;
  }
  @autoreleasepool {
    host->in_host_callback += 1;
    int32_t rc = prism_macos_text_caret_rect(
        &host->text_engine, shaped_text_id, utf16_offset, out_valid, out_rect);
    if (rc == PRISM_OK && out_valid != NULL && *out_valid != 0 && out_rect != NULL) {
      host->last_caret_query_shaped_text_id = shaped_text_id;
      host->last_caret_query_local_rect = *out_rect;
      host->last_caret_query_valid = 1;
    }
    host->in_host_callback -= 1;
    return rc;
  }
}

static int32_t macos_window_selection_rects(
    void *user_data,
    uint64_t window_handle,
    int32_t shaped_text_id,
    int32_t start_utf16,
    int32_t end_utf16,
    prism_rect_t *out_rects,
    int32_t max_rects,
    int32_t *out_count) {
  prism_macos_host_t *host = (prism_macos_host_t *)user_data;
  if (host == NULL) {
    return PRISM_ERR_INVALID_ARG;
  }
  if (host->window_handle != PRISM_INVALID_WINDOW_HANDLE &&
      window_handle != host->window_handle) {
    host->stats.wrong_handle_callbacks += 1;
    return PRISM_ERR_STALE_WINDOW;
  }
  @autoreleasepool {
    host->in_host_callback += 1;
    int32_t rc = prism_macos_text_selection_rects(
        &host->text_engine,
        shaped_text_id,
        start_utf16,
        end_utf16,
        out_rects,
        max_rects,
        out_count);
    host->in_host_callback -= 1;
    return rc;
  }
}

static int32_t macos_window_hit_test_point(
    void *user_data,
    uint64_t window_handle,
    int32_t shaped_text_id,
    double local_x,
    double local_y,
    int32_t *out_valid,
    prism_text_hit_result_t *out_hit) {
  prism_macos_host_t *host = (prism_macos_host_t *)user_data;
  if (host == NULL) {
    return PRISM_ERR_INVALID_ARG;
  }
  if (host->window_handle != PRISM_INVALID_WINDOW_HANDLE &&
      window_handle != host->window_handle) {
    host->stats.wrong_handle_callbacks += 1;
    return PRISM_ERR_STALE_WINDOW;
  }
  @autoreleasepool {
    host->in_host_callback += 1;
    int32_t rc = prism_macos_text_hit_test_point(
        &host->text_engine, shaped_text_id, local_x, local_y, out_valid, out_hit);
    host->in_host_callback -= 1;
    return rc;
  }
}

static int32_t macos_window_clipboard_write_utf16(
    void *user_data,
    uint64_t window_handle,
    const uint16_t *text_utf16,
    int32_t text_utf16_len) {
  prism_macos_host_t *host = (prism_macos_host_t *)user_data;
  if (host == NULL) {
    return PRISM_ERR_INVALID_ARG;
  }
  if (host->window_handle != PRISM_INVALID_WINDOW_HANDLE &&
      window_handle != host->window_handle) {
    host->stats.wrong_handle_callbacks += 1;
    return PRISM_ERR_STALE_WINDOW;
  }
  host->stats.clipboard_write_calls += 1;
  host->in_host_callback += 1;
  int32_t rc = macos_pasteboard_write_utf16(host, text_utf16, text_utf16_len);
  host->in_host_callback -= 1;
  return rc;
}

static int32_t macos_window_clipboard_read_utf16(
    void *user_data,
    uint64_t window_handle,
    uint16_t *out_utf16,
    int32_t out_cap,
    int32_t *out_len) {
  prism_macos_host_t *host = (prism_macos_host_t *)user_data;
  if (host == NULL) {
    return PRISM_ERR_INVALID_ARG;
  }
  if (host->window_handle != PRISM_INVALID_WINDOW_HANDLE &&
      window_handle != host->window_handle) {
    host->stats.wrong_handle_callbacks += 1;
    return PRISM_ERR_STALE_WINDOW;
  }
  host->stats.clipboard_read_calls += 1;
  host->in_host_callback += 1;
  int32_t rc = macos_pasteboard_read_utf16(host, out_utf16, out_cap, out_len);
  host->in_host_callback -= 1;
  return rc;
}

static int32_t macos_pool_rasterize_adapter(
    void *rasterize_ctx,
    const prism_frame_commit_view_t *commit) {
  prism_macos_host_t *host = (prism_macos_host_t *)rasterize_ctx;
  return rasterize_commit_to_backing(host, commit);
}

static int32_t macos_pool_overlay_rasterize_adapter(
    void *rasterize_ctx,
    const prism_frame_commit_view_t *commit) {
  prism_macos_host_t *host = (prism_macos_host_t *)rasterize_ctx;
  return rasterize_overlay_commit_to_backing(host, commit);
}

static void macos_clear_mouse_moved_dedup(prism_macos_host_t *host) {
  if (host == NULL) {
    return;
  }
  host->mouse_moved_dedup_valid = 0;
  host->mouse_moved_dedup_event_ptr = NULL;
  host->mouse_moved_dedup_window_number = 0;
  host->mouse_moved_dedup_event_number = 0;
  host->mouse_moved_dedup_timestamp = 0.0;
  host->mouse_moved_dedup_win_x = 0.0;
  host->mouse_moved_dedup_win_y = 0.0;
  host->mouse_moved_dedup_mods = 0;
  host->mouse_moved_dedup_layer_mask = 0;
}

static void macos_record_pointer_position_from_event(
    prism_macos_host_t *host,
    const prism_host_event_t *event) {
  if (host == NULL || event == NULL) {
    return;
  }
  switch (event->tag) {
    case PRISM_EVENT_TAG_POINTER_MOVE:
    case PRISM_EVENT_TAG_POINTER_DOWN:
    case PRISM_EVENT_TAG_POINTER_UP:
    case PRISM_EVENT_TAG_POINTER_WHEEL:
      if (isfinite(event->f0) && isfinite(event->f1)) {
        host->has_last_pointer_logical = 1;
        host->last_pointer_logical_x = event->f0;
        host->last_pointer_logical_y = event->f1;
      }
      break;
    case PRISM_EVENT_TAG_POINTER_LEAVE_VIEWPORT:
    case PRISM_EVENT_TAG_POINTER_CANCEL:
      host->has_last_pointer_logical = 0;
      break;
    default:
      break;
  }
}

static prism_rect_t macos_slot_effective_visible_rect(PrismSlotRecord *rec) {
  prism_rect_t r = rec.bounds;
  if (rec.hasClip) {
    double x0 = fmax(r.x, rec.clipRect.x);
    double y0 = fmax(r.y, rec.clipRect.y);
    double x1 = fmin(r.x + r.width, rec.clipRect.x + rec.clipRect.width);
    double y1 = fmin(r.y + r.height, rec.clipRect.y + rec.clipRect.height);
    r.x = x0;
    r.y = y0;
    r.width = (x1 > x0) ? (x1 - x0) : 0.0;
    r.height = (y1 > y0) ? (y1 - y0) : 0.0;
  }
  return r;
}

static int macos_point_in_prism_rect(NSPoint pt, prism_rect_t r) {
  if (r.width <= 0.0 || r.height <= 0.0) {
    return 0;
  }
  double x = (double)pt.x;
  double y = (double)pt.y;
  return (x >= r.x && x < (r.x + r.width) && y >= r.y && y < (r.y + r.height)) ? 1 : 0;
}

static int macos_slot_has_active_external_view(PrismSlotRecord *rec) {
  if (rec == nil || !rec.visible || rec.kind != PRISM_NATIVE_SLOT_KIND_EXTERNAL_VIEW) {
    return 0;
  }
  if (rec.clipView != nil && [rec.clipView isHidden]) {
    return 0;
  }
  if (rec.externalView == nil || [rec.externalView isHidden]) {
    return 0;
  }
  return 1;
}

static int macos_has_visible_external_slot(const prism_macos_host_t *host) {
  if (host == NULL || !host->native_slots_enabled || host->slot_records == nil ||
      host->session_closed || host->session_destroyed) {
    return 0;
  }
  for (PrismSlotRecord *rec in [host->slot_records allValues]) {
    if (macos_slot_has_active_external_view(rec)) {
      prism_rect_t eff = macos_slot_effective_visible_rect(rec);
      if (eff.width > 0.0 && eff.height > 0.0) {
        return 1;
      }
    }
  }
  return 0;
}

static int macos_point_hits_active_overlay(prism_macos_host_t *host, NSPoint view_pt) {
  if (host == NULL || !host->split_overlay_plane || host->overlay_view == nil ||
      [host->overlay_view isHidden] || host->session_closed || host->session_destroyed ||
      host->window_handle == PRISM_INVALID_WINDOW_HANDLE) {
    return 0;
  }
  if (!NSPointInRect(view_pt, [host->overlay_view bounds])) {
    return 0;
  }
  if (host->in_host_callback > 0 || prism_bridge_is_in_dispatch()) {
    return 0;
  }
  int32_t hit = prism_bridge_window_hit_test_overlay(
      host->window_handle, (double)view_pt.x, (double)view_pt.y);
  if (hit == PRISM_ERR_REENTRANCY) {
    host->stats.reentrancy_errors += 1;
    return 0;
  }
  return (hit == 1) ? 1 : 0;
}

static PrismSlotRecord *macos_hit_uncovered_native_slot(
    prism_macos_host_t *host,
    NSPoint view_pt) {
  if (host == NULL || !host->native_slots_enabled || host->slot_records == nil ||
      host->session_closed || host->session_destroyed) {
    return nil;
  }
  PrismSlotRecord *best = nil;
  for (PrismSlotRecord *rec in [host->slot_records allValues]) {
    if (!macos_slot_has_active_external_view(rec)) {
      continue;
    }
    prism_rect_t eff = macos_slot_effective_visible_rect(rec);
    if (macos_point_in_prism_rect(view_pt, eff)) {
      if (best == nil || rec.zOrder > best.zOrder ||
          (rec.zOrder == best.zOrder && rec.slotId > best.slotId)) {
        best = rec;
      }
    }
  }
  if (best == nil) {
    return nil;
  }
  return macos_point_hits_active_overlay(host, view_pt) ? nil : best;
}

static int macos_point_hits_uncovered_native_slot(
    prism_macos_host_t *host,
    NSPoint view_pt) {
  return (macos_hit_uncovered_native_slot(host, view_pt) != nil) ? 1 : 0;
}

static void macos_dispatch_mouse_moved_once(
    prism_macos_host_t *host,
    NSEvent *event,
    int32_t from_overlay) {
  if (host == NULL || event == nil || host->view == nil) {
    return;
  }
  NSPoint win_pt = [event locationInWindow];
  NSPoint pt = [host->view convertPoint:win_pt fromView:nil];
  int32_t mods = modifiers_from_ns_flags([event modifierFlags]);
  NSInteger win_num = [event windowNumber];
  NSInteger ev_num = [event eventNumber];
  NSTimeInterval ts = [event timestamp];
  const void *ev_ptr = (__bridge const void *)event;
  int32_t layer_bit = (from_overlay != 0) ? 2 : 1;

  host->has_last_pointer_logical = 1;
  host->last_pointer_logical_x = (double)pt.x;
  host->last_pointer_logical_y = (double)pt.y;

  if (host->mouse_moved_dedup_valid &&
      (host->mouse_moved_dedup_layer_mask & layer_bit) == 0 &&
      host->mouse_moved_dedup_window_number == win_num &&
      host->mouse_moved_dedup_event_number == ev_num &&
      host->mouse_moved_dedup_timestamp == ts &&
      fabs(host->mouse_moved_dedup_win_x - (double)win_pt.x) <= 1e-6 &&
      fabs(host->mouse_moved_dedup_win_y - (double)win_pt.y) <= 1e-6 &&
      host->mouse_moved_dedup_mods == mods &&
      (host->mouse_moved_dedup_event_ptr == ev_ptr || ts > 0.0 || ev_num != 0)) {
    host->mouse_moved_dedup_layer_mask |= layer_bit;
    host->stats.mouse_moved_dedup_suppressed_count += 1;
    return;
  }

  host->mouse_moved_dedup_valid = 1;
  host->mouse_moved_dedup_event_ptr = ev_ptr;
  host->mouse_moved_dedup_window_number = win_num;
  host->mouse_moved_dedup_event_number = ev_num;
  host->mouse_moved_dedup_timestamp = ts;
  host->mouse_moved_dedup_win_x = (double)win_pt.x;
  host->mouse_moved_dedup_win_y = (double)win_pt.y;
  host->mouse_moved_dedup_mods = mods;
  host->mouse_moved_dedup_layer_mask = layer_bit;

  prism_host_event_t ev = prism_event_pointer_move(0, (double)pt.x, (double)pt.y, mods);
  host->stats.ns_mouse_events_handled += 1;
  host->last_ns_event_rc = macos_dispatch_input_event(host, &ev);
}

static void macos_apply_cursor(prism_macos_host_t *host, int32_t cursor_kind) {
  NSCursor *prev_ns_cursor = host->current_ns_cursor;
  int32_t prev_preserving = host->was_preserving_external;
  NSCursor *target = ns_cursor_for_kind(cursor_kind);
  if (cursor_kind != host->stats.current_cursor_kind || host->current_ns_cursor != target) {
    host->stats.cursor_change_count += 1;
  }
  host->stats.current_cursor_kind = cursor_kind;
  host->current_ns_cursor = target;
  if (host->view != nil) {
    host->view.appliedCursor = target;
  }
  PrismSlotRecord *hit_slot =
      host->has_last_pointer_logical
          ? macos_hit_uncovered_native_slot(
                host,
                NSMakePoint((CGFloat)host->last_pointer_logical_x,
                            (CGFloat)host->last_pointer_logical_y))
          : nil;
  int32_t preserve_external = (hit_slot != nil) ? 1 : 0;
  host->was_preserving_external = preserve_external;
  if (preserve_external) {
    host->stats.native_slot_cursor_preserved_count += 1;
    if (!prev_preserving) {
      /*
       * 0 -> 1 transition (e.g. Layer-2 overlay closed in place above ExternalView):
       * clear any stale Prism overlay/base cursor ONLY when system cursor still
       * matches Prism's previously applied cursor (not already claimed by
       * ExternalView via cursorUpdate:), then ask NSWindow to refresh the slot's
       * cursor rects (REQ-03, D-03).
       */
      if (target != nil &&
          (prev_ns_cursor == nil || [NSCursor currentCursor] == prev_ns_cursor)) {
        [target set];
      }
      if (host->window != nil && hit_slot.externalView != nil) {
        [host->window invalidateCursorRectsForView:hit_slot.externalView];
      }
      host->stats.native_slot_cursor_refresh_count += 1;
    }
  } else {
    if (host->view != nil && host->window != nil && !macos_has_visible_external_slot(host)) {
      [host->window invalidateCursorRectsForView:host->view];
    }
    if (target != nil) {
      [target set];
    }
  }
  host->stats.nscursor_matches_kind =
      (host->current_ns_cursor == target &&
       (host->view == nil || host->view.appliedCursor == target))
          ? 1
          : 0;
}

static void macos_clear_staged_buffer(prism_macos_host_t *host) {
  free(host->staged_commit_bytes);
  host->staged_commit_bytes = NULL;
  host->staged_commit_len = 0;
}

static void macos_clear_staged_overlay_buffer(prism_macos_host_t *host) {
  free(host->staged_overlay_commit_bytes);
  host->staged_overlay_commit_bytes = NULL;
  host->staged_overlay_commit_len = 0;
}

static void macos_window_on_a11y_update(
    void *user_data,
    uint64_t window_handle,
    const uint8_t *update_bytes,
    int32_t update_len) {
  prism_macos_host_t *host = (prism_macos_host_t *)user_data;
  if (host == NULL || host->a11y == NULL) {
    return;
  }
  host->in_host_callback += 1;
  prism_macos_a11y_on_update(host->a11y, window_handle, update_bytes, update_len);
  host->in_host_callback -= 1;
}

static void macos_window_on_menu_update(
    void *user_data,
    uint64_t window_handle,
    const uint8_t *update_bytes,
    int32_t update_len) {
  prism_macos_host_t *host = (prism_macos_host_t *)user_data;
  if (host == NULL || host->menu == NULL) {
    return;
  }
  host->in_host_callback += 1;
  prism_macos_menu_on_update(host->menu, window_handle, update_bytes, update_len);
  host->in_host_callback -= 1;
}

static int32_t macos_decode_cg_image_source_to_straight_rgba8(
    CGImageSourceRef src,
    CGColorSpaceRef color_space,
    int32_t *out_w,
    int32_t *out_h,
    uint8_t **out_rgba) {
  if (src == NULL || color_space == NULL || out_w == NULL || out_h == NULL || out_rgba == NULL) {
    return PRISM_ERR_INVALID_ARG;
  }
  *out_w = 0;
  *out_h = 0;
  *out_rgba = NULL;
  if (CGImageSourceGetCount(src) < 1) {
    return PRISM_ERR_INVALID_VALUE;
  }
  CGImageRef cg_img = CGImageSourceCreateImageAtIndex(src, 0, NULL);
  if (cg_img == NULL) {
    return PRISM_ERR_INVALID_VALUE;
  }
  size_t w = CGImageGetWidth(cg_img);
  size_t h = CGImageGetHeight(cg_img);
  if (w < 1U || h < 1U ||
      w > (size_t)PRISM_IMAGE_MAX_DIMENSION || h > (size_t)PRISM_IMAGE_MAX_DIMENSION) {
    CGImageRelease(cg_img);
    return PRISM_ERR_INVALID_VALUE;
  }
  int64_t total_bytes64 = (int64_t)w * (int64_t)h * 4LL;
  if (total_bytes64 <= 0LL || total_bytes64 > (int64_t)PRISM_IMAGE_MAX_PAYLOAD_BYTES) {
    CGImageRelease(cg_img);
    return PRISM_ERR_INVALID_VALUE;
  }
  uint8_t *rgba = (uint8_t *)calloc(w * h, 4U);
  if (rgba == NULL) {
    CGImageRelease(cg_img);
    return PRISM_ERR_OUT_OF_MEMORY;
  }
  CGContextRef ctx = CGBitmapContextCreate(
      rgba,
      w,
      h,
      8,
      w * 4U,
      color_space,
      (CGBitmapInfo)(kCGImageAlphaPremultipliedLast | kCGBitmapByteOrder32Big));
  if (ctx == NULL) {
    free(rgba);
    CGImageRelease(cg_img);
    return PRISM_ERR_OUT_OF_MEMORY;
  }
  CGContextSetBlendMode(ctx, kCGBlendModeCopy);
  CGContextDrawImage(ctx, CGRectMake(0.0, 0.0, (CGFloat)w, (CGFloat)h), cg_img);
  CGContextRelease(ctx);
  CGImageRelease(cg_img);

  /* Convert premultiplied RGBA8 back to straight non-premultiplied RGBA8 (D-02). */
  size_t npix = w * h;
  for (size_t i = 0; i < npix; i++) {
    uint8_t *px = rgba + i * 4U;
    uint32_t a = px[3];
    if (a == 0U) {
      px[0] = 0U;
      px[1] = 0U;
      px[2] = 0U;
    } else if (a < 255U) {
      uint32_t r = ((uint32_t)px[0] * 255U + (a / 2U)) / a;
      uint32_t g = ((uint32_t)px[1] * 255U + (a / 2U)) / a;
      uint32_t b = ((uint32_t)px[2] * 255U + (a / 2U)) / a;
      px[0] = (uint8_t)(r > 255U ? 255U : r);
      px[1] = (uint8_t)(g > 255U ? 255U : g);
      px[2] = (uint8_t)(b > 255U ? 255U : b);
    }
  }
  *out_w = (int32_t)w;
  *out_h = (int32_t)h;
  *out_rgba = rgba;
  return PRISM_OK;
}

static int32_t macos_apply_image_update_wire(
    prism_macos_host_t *host,
    const uint8_t *update_bytes,
    int32_t update_len) {
  if (host == NULL) {
    return PRISM_ERR_INVALID_ARG;
  }
  @autoreleasepool {
    host->stats.image_update_calls += 1;
    if (update_bytes == NULL || update_len <= 0) {
      host->stats.image_decode_errors += 1;
      return PRISM_ERR_INVALID_ARG;
    }
    prism_image_update_view_t view;
    int32_t err_off = -1;
    int32_t rc = prism_decode_image_update(update_bytes, (size_t)update_len, &view, &err_off);
    if (rc != PRISM_OK) {
      host->stats.image_decode_errors += 1;
      return rc;
    }
    if (prism_image_update_is_full_reset(&view)) {
      size_t before = prism_image_pool_live_count(&host->image_pool);
      prism_image_pool_clear(&host->image_pool);
      if (before > 0U) {
        atomic_fetch_sub(&g_prism_macos_image_entry_live, (int32_t)before);
      }
      host->stats.image_wire_full_resets += 1;
    }
    for (int32_t i = 0; i < view.remove_count; i++) {
      int32_t rid = prism_image_update_removed_id(&view, i);
      if (prism_image_pool_is_live(&host->image_pool, rid)) {
        if (prism_image_pool_release(&host->image_pool, rid) == PRISM_OK) {
          atomic_fetch_sub(&g_prism_macos_image_entry_live, 1);
          host->stats.image_wire_removals_applied += 1;
        }
      }
    }

    int32_t last_err = PRISM_OK;
    prism_image_upsert_cursor_t cur;
    prism_image_upsert_record_view_t rec;
    prism_image_upsert_cursor_init(&cur, &view);
    while (prism_image_upsert_next(&cur, &rec) == 1) {
      size_t before = prism_image_pool_live_count(&host->image_pool);
      int32_t upsert_rc = PRISM_ERR_INVALID_VALUE;
      if (rec.source_kind == PRISM_IMAGE_SOURCE_RGBA8) {
        upsert_rc = prism_image_pool_upsert_rgba8_with_id(
            &host->image_pool,
            rec.image_id,
            rec.width,
            rec.height,
            rec.payload_bytes,
            rec.stride);
      } else if (rec.source_kind == PRISM_IMAGE_SOURCE_ENCODED_BYTES) {
        CFDataRef cf_data = CFDataCreate(
            kCFAllocatorDefault, rec.payload_bytes, (CFIndex)rec.payload_len);
        if (cf_data != NULL) {
          CGImageSourceRef img_src = CGImageSourceCreateWithData(cf_data, NULL);
          CFRelease(cf_data);
          if (img_src != NULL) {
            int32_t dec_w = 0, dec_h = 0;
            uint8_t *dec_rgba = NULL;
            upsert_rc = macos_decode_cg_image_source_to_straight_rgba8(
                img_src, host->color_space, &dec_w, &dec_h, &dec_rgba);
            CFRelease(img_src);
            if (upsert_rc == PRISM_OK && dec_rgba != NULL) {
              upsert_rc = prism_image_pool_upsert_rgba8_with_id(
                  &host->image_pool, rec.image_id, dec_w, dec_h, dec_rgba, dec_w * 4);
              free(dec_rgba);
            }
          }
        } else {
          upsert_rc = PRISM_ERR_OUT_OF_MEMORY;
        }
      } else if (rec.source_kind == PRISM_IMAGE_SOURCE_FILE_PATH) {
        NSString *path_str = [[NSString alloc] initWithBytes:rec.payload_bytes
                                                      length:(NSUInteger)rec.payload_len
                                                    encoding:NSUTF16LittleEndianStringEncoding];
        BOOL is_dir = NO;
        if (path_str != nil && path_str.length > 0 &&
            [[NSFileManager defaultManager] fileExistsAtPath:path_str isDirectory:&is_dir] &&
            !is_dir) {
          NSURL *url = [NSURL fileURLWithPath:path_str];
          if (url != nil) {
            CGImageSourceRef img_src = CGImageSourceCreateWithURL((__bridge CFURLRef)url, NULL);
            if (img_src != NULL) {
              int32_t dec_w = 0, dec_h = 0;
              uint8_t *dec_rgba = NULL;
              upsert_rc = macos_decode_cg_image_source_to_straight_rgba8(
                  img_src, host->color_space, &dec_w, &dec_h, &dec_rgba);
              CFRelease(img_src);
              if (upsert_rc == PRISM_OK && dec_rgba != NULL) {
                upsert_rc = prism_image_pool_upsert_rgba8_with_id(
                    &host->image_pool, rec.image_id, dec_w, dec_h, dec_rgba, dec_w * 4);
                free(dec_rgba);
              }
            }
          }
        }
      }

      if (upsert_rc == PRISM_OK) {
        size_t after = prism_image_pool_live_count(&host->image_pool);
        int32_t delta = (int32_t)((intptr_t)after - (intptr_t)before);
        if (delta != 0) {
          atomic_fetch_add(&g_prism_macos_image_entry_live, delta);
        }
        host->stats.image_wire_upserts_applied += 1;
      } else {
        host->stats.image_decode_errors += 1;
        last_err = upsert_rc;
      }
    }
    return last_err;
  }
}

static void macos_window_on_image_update(
    void *user_data,
    uint64_t window_handle,
    const uint8_t *update_bytes,
    int32_t update_len) {
  (void)window_handle;
  prism_macos_host_t *host = (prism_macos_host_t *)user_data;
  if (host == NULL) {
    return;
  }
  host->in_host_callback += 1;
  (void)macos_apply_image_update_wire(host, update_bytes, update_len);
  host->in_host_callback -= 1;
}

static void macos_window_on_frame_commit_body(
    prism_macos_host_t *host,
    const uint8_t *commit_bytes,
    int32_t commit_len) {
  @autoreleasepool {
    host->stats.commit_calls += 1;

    /* Cancel any previously superseded unconfirmed candidate before staging the new one. */
    if (host->has_staged_commit) {
      (void)prism_text_pool_cancel_candidate(&host->text_pool, &host->staged_commit);
      host->has_staged_commit = 0;
      macos_clear_staged_buffer(host);
    }

    if (commit_bytes == NULL || commit_len <= 0) {
      host->stats.decode_errors += 1;
      return;
    }

    prism_frame_commit_view_t view;
    int32_t err_off = 0;
    int32_t rc = prism_decode_frame_commit(commit_bytes, (size_t)commit_len, &view, &err_off);
    if (rc != PRISM_OK) {
      host->stats.decode_errors += 1;
      return;
    }

    /* Copy borrowed commit wire bytes so we never retain a borrowed pointer across callbacks. */
    uint8_t *copy = (uint8_t *)malloc((size_t)commit_len);
    if (copy == NULL) {
      host->stats.raster_errors += 1;
      return;
    }
    memcpy(copy, commit_bytes, (size_t)commit_len);

    prism_frame_commit_view_t owned_view;
    if (prism_decode_frame_commit(copy, (size_t)commit_len, &owned_view, &err_off) != PRISM_OK) {
      free(copy);
      host->stats.decode_errors += 1;
      return;
    }

    host->stats.last_frame_seq = owned_view.frame_seq;
    host->stats.last_flags = owned_view.flags;
    host->stats.last_damage_count = owned_view.damage_count;
    host->stats.last_command_count = owned_view.command_count;
    host->stats.last_acquired_count = owned_view.scene_acquired_count;
    host->stats.last_retired_count = owned_view.scene_retired_count;

    double area = 0.0;
    for (int32_t i = 0; i < owned_view.damage_count; i++) {
      prism_rect_t r;
      if (prism_locus_damage_rect(&owned_view, i, &r) == PRISM_OK) {
        area += r.width * r.height;
      }
    }
    host->stats.last_damage_area = area;

    /* Dynamic snapshot of acquired & retired IDs (N-03: zero truncation above 64 runs). */
    int32_t acq_n = owned_view.scene_acquired_count;
    if (acq_n > 0 &&
        ensure_i32_array_cap(&host->last_acq_ids, &host->last_acq_cap, acq_n) == PRISM_OK) {
      host->last_acq_count = acq_n;
      for (int32_t i = 0; i < acq_n; i++) {
        host->last_acq_ids[i] = prism_frame_commit_acquired_id(&owned_view, i);
      }
    } else {
      host->last_acq_count = 0;
    }

    int32_t ret_n = owned_view.scene_retired_count;
    if (ret_n > 0 &&
        ensure_i32_array_cap(&host->last_ret_ids, &host->last_ret_cap, ret_n) == PRISM_OK) {
      host->last_ret_count = ret_n;
      for (int32_t i = 0; i < ret_n; i++) {
        host->last_ret_ids[i] = prism_frame_commit_retired_id(&owned_view, i);
      }
    } else {
      host->last_ret_count = 0;
    }

    /* Stage candidate in four-party pool (increments candidate_held; does NOT alter scene_held). */
    int32_t stage_rc = prism_text_pool_stage_candidate(
        &host->text_pool, &owned_view, &host->staged_commit);
    if (stage_rc != PRISM_OK) {
      (void)prism_text_pool_cancel_candidate(&host->text_pool, &host->staged_commit);
      free(copy);
      host->stats.raster_errors += 1;
      return;
    }

    int32_t drawn_n = (int32_t)host->staged_commit.drawn_count;
    if (drawn_n > 0 &&
        ensure_i32_array_cap(&host->last_drawn_ids, &host->last_drawn_cap, drawn_n) == PRISM_OK) {
      host->last_drawn_count = drawn_n;
      for (int32_t i = 0; i < drawn_n; i++) {
        host->last_drawn_ids[i] = host->staged_commit.drawn_ids[i];
      }
    } else {
      host->last_drawn_count = 0;
    }

    host->staged_commit_bytes = copy;
    host->staged_commit_len = (size_t)commit_len;
    host->has_staged_commit = 1;
  }
}

static void macos_window_on_frame_commit(
    void *user_data,
    uint64_t window_handle,
    const uint8_t *commit_bytes,
    int32_t commit_len) {
  prism_macos_host_t *host = (prism_macos_host_t *)user_data;
  if (host == NULL) {
    return;
  }
  if (host->window_handle != PRISM_INVALID_WINDOW_HANDLE &&
      window_handle != host->window_handle) {
    host->stats.wrong_handle_callbacks += 1;
    return;
  }
  host->in_host_callback += 1;
  macos_window_on_frame_commit_body(host, commit_bytes, commit_len);
  host->in_host_callback -= 1;
}

static void macos_window_on_overlay_frame_commit_body(
    prism_macos_host_t *host,
    const uint8_t *commit_bytes,
    int32_t commit_len) {
  @autoreleasepool {
    host->stats.overlay_commit_calls += 1;

    if (host->has_staged_overlay_commit) {
      (void)prism_text_pool_cancel_candidate(&host->text_pool, &host->staged_overlay_commit);
      host->has_staged_overlay_commit = 0;
      macos_clear_staged_overlay_buffer(host);
    }

    if (commit_bytes == NULL || commit_len <= 0) {
      host->stats.overlay_decode_errors += 1;
      return;
    }

    prism_frame_commit_view_t view;
    int32_t err_off = 0;
    int32_t rc = prism_decode_frame_commit(commit_bytes, (size_t)commit_len, &view, &err_off);
    if (rc != PRISM_OK) {
      host->stats.overlay_decode_errors += 1;
      return;
    }

    uint8_t *copy = (uint8_t *)malloc((size_t)commit_len);
    if (copy == NULL) {
      host->stats.overlay_raster_errors += 1;
      return;
    }
    memcpy(copy, commit_bytes, (size_t)commit_len);

    prism_frame_commit_view_t owned_view;
    if (prism_decode_frame_commit(copy, (size_t)commit_len, &owned_view, &err_off) != PRISM_OK) {
      free(copy);
      host->stats.overlay_decode_errors += 1;
      return;
    }

    /* Overlay packets have empty scene_acquired/scene_retired; stage_candidate holds DrawTextRun IDs. */
    int32_t stage_rc = prism_text_pool_stage_candidate(
        &host->text_pool, &owned_view, &host->staged_overlay_commit);
    if (stage_rc != PRISM_OK) {
      (void)prism_text_pool_cancel_candidate(&host->text_pool, &host->staged_overlay_commit);
      free(copy);
      host->stats.overlay_raster_errors += 1;
      return;
    }

    int32_t drawn_n = (int32_t)host->staged_overlay_commit.drawn_count;
    if (drawn_n > 0 &&
        ensure_i32_array_cap(&host->last_overlay_drawn_ids, &host->last_overlay_drawn_cap, drawn_n) ==
            PRISM_OK) {
      host->last_overlay_drawn_count = drawn_n;
      for (int32_t i = 0; i < drawn_n; i++) {
        host->last_overlay_drawn_ids[i] = host->staged_overlay_commit.drawn_ids[i];
      }
    } else {
      host->last_overlay_drawn_count = 0;
    }

    host->staged_overlay_commit_bytes = copy;
    host->staged_overlay_commit_len = (size_t)commit_len;
    host->has_staged_overlay_commit = 1;
  }
}

static void macos_window_on_overlay_frame_commit(
    void *user_data,
    uint64_t window_handle,
    const uint8_t *commit_bytes,
    int32_t commit_len) {
  prism_macos_host_t *host = (prism_macos_host_t *)user_data;
  if (host == NULL) {
    return;
  }
  if (host->window_handle != PRISM_INVALID_WINDOW_HANDLE &&
      window_handle != host->window_handle) {
    host->stats.wrong_handle_callbacks += 1;
    return;
  }
  host->in_host_callback += 1;
  macos_window_on_overlay_frame_commit_body(host, commit_bytes, commit_len);
  host->in_host_callback -= 1;
}

static void macos_window_on_native_slot_update(
    void *user_data,
    uint64_t window_handle,
    const uint8_t *update_bytes,
    int32_t update_len) {
  prism_macos_host_t *host = (prism_macos_host_t *)user_data;
  if (host == NULL) {
    return;
  }
  if (host->window_handle != PRISM_INVALID_WINDOW_HANDLE &&
      window_handle != host->window_handle) {
    host->stats.wrong_handle_callbacks += 1;
    return;
  }
  host->in_host_callback += 1;
  host->stats.native_slot_update_calls += 1;
  if (update_bytes == NULL || update_len <= 0) {
    host->stats.native_slot_decode_errors += 1;
  } else {
    int32_t err_off = 0;
    int32_t rc = prism_native_slot_tree_apply_bytes(
        &host->native_slot_tree, update_bytes, (size_t)update_len, &err_off);
    if (rc != PRISM_OK) {
      host->stats.native_slot_decode_errors += 1;
    } else {
      host->native_slots_dirty = 1;
    }
  }
  host->in_host_callback -= 1;
}

/* ---- Single-authority deferred lifecycle queue & child NSPanel engine (D-03) ---- */

static char *macos_utf16_dup_to_utf8(const uint16_t *units, int32_t len) {
  @autoreleasepool {
    if (units == NULL || len <= 0) {
      char *empty = (char *)malloc(1U);
      if (empty != NULL) {
        empty[0] = '\0';
      }
      return empty;
    }
    NSString *str = [[NSString alloc] initWithCharacters:units length:(NSUInteger)len];
    const char *u8 = (str != nil) ? [str UTF8String] : "";
    if (u8 == NULL) {
      u8 = "";
    }
    size_t u8_len = strlen(u8);
    char *copy = (char *)malloc(u8_len + 1U);
    if (copy != NULL) {
      memcpy(copy, u8, u8_len + 1U);
    }
    return copy;
  }
}

static int32_t macos_enqueue_deferred_lifecycle(
    prism_macos_host_t *host,
    const prism_macos_deferred_lifecycle_item_t *item) {
  if (host == NULL || item == NULL) {
    return PRISM_ERR_INVALID_ARG;
  }
  if (host->lifecycle_queue_count == host->lifecycle_queue_cap) {
    size_t next_cap = (host->lifecycle_queue_cap == 0) ? 8U : host->lifecycle_queue_cap * 2U;
    if (next_cap < host->lifecycle_queue_cap) {
      return PRISM_ERR_OUT_OF_MEMORY;
    }
    prism_macos_deferred_lifecycle_item_t *next =
        (prism_macos_deferred_lifecycle_item_t *)realloc(
            host->lifecycle_queue, next_cap * sizeof(prism_macos_deferred_lifecycle_item_t));
    if (next == NULL) {
      return PRISM_ERR_OUT_OF_MEMORY;
    }
    host->lifecycle_queue = next;
    host->lifecycle_queue_cap = next_cap;
  }
  host->lifecycle_queue[host->lifecycle_queue_count] = *item;
  host->lifecycle_queue_count += 1U;
  host->stats.lifecycle_enqueued_count += 1;
  return PRISM_OK;
}

static void macos_discard_deferred_lifecycle_queue(prism_macos_host_t *host) {
  if (host == NULL) {
    return;
  }
  if (host->lifecycle_queue != NULL) {
    for (size_t i = 0; i < host->lifecycle_queue_count; i++) {
      free(host->lifecycle_queue[i].title_utf8);
      host->lifecycle_queue[i].title_utf8 = NULL;
    }
    host->stats.lifecycle_discarded_on_teardown += (int32_t)host->lifecycle_queue_count;
    free(host->lifecycle_queue);
    host->lifecycle_queue = NULL;
  }
  host->lifecycle_queue_count = 0U;
  host->lifecycle_queue_cap = 0U;
}

static int32_t macos_window_request_open_window_with_token(
    void *user_data,
    uint64_t window_handle,
    int32_t app_kind,
    double width,
    double height,
    const uint16_t *title_utf16,
    int32_t title_utf16_len,
    uint32_t flags,
    uint64_t spawn_token) {
  prism_macos_host_t *host = (prism_macos_host_t *)user_data;
  if (host == NULL) {
    return PRISM_ERR_INVALID_ARG;
  }
  if (host->window_handle != PRISM_INVALID_WINDOW_HANDLE &&
      window_handle != host->window_handle) {
    host->stats.wrong_handle_callbacks += 1;
    return PRISM_ERR_STALE_WINDOW;
  }
  if (host->session_closed || host->session_destroyed) {
    return PRISM_ERR_STALE_WINDOW;
  }
  host->in_host_callback += 1;
  prism_macos_deferred_lifecycle_item_t item;
  memset(&item, 0, sizeof(item));
  item.kind = PRISM_MACOS_DEFERRED_OPEN_WINDOW;
  item.app_kind = app_kind;
  item.width = width;
  item.height = height;
  item.flags = flags;
  item.spawn_token = spawn_token;
  item.title_utf8 = macos_utf16_dup_to_utf8(title_utf16, title_utf16_len);
  int32_t rc = (item.title_utf8 != NULL)
                   ? macos_enqueue_deferred_lifecycle(host, &item)
                   : PRISM_ERR_OUT_OF_MEMORY;
  if (rc != PRISM_OK) {
    free(item.title_utf8);
  }
  host->in_host_callback -= 1;
  return rc;
}

static int32_t macos_window_request_open_window(
    void *user_data,
    uint64_t window_handle,
    int32_t app_kind,
    double width,
    double height,
    const uint16_t *title_utf16,
    int32_t title_utf16_len,
    uint32_t flags) {
  return macos_window_request_open_window_with_token(
      user_data, window_handle, app_kind, width, height, title_utf16, title_utf16_len, flags, 0ULL);
}

static int32_t macos_window_request_open_child_popup(
    void *user_data,
    uint64_t parent_window_handle,
    int32_t popup_id,
    double x,
    double y,
    double width,
    double height,
    uint32_t flags) {
  prism_macos_host_t *host = (prism_macos_host_t *)user_data;
  if (host == NULL) {
    return PRISM_ERR_INVALID_ARG;
  }
  if (host->window_handle != PRISM_INVALID_WINDOW_HANDLE &&
      parent_window_handle != host->window_handle) {
    host->stats.wrong_handle_callbacks += 1;
    return PRISM_ERR_STALE_WINDOW;
  }
  if (host->session_closed || host->session_destroyed) {
    return PRISM_ERR_STALE_WINDOW;
  }
  host->in_host_callback += 1;
  prism_macos_deferred_lifecycle_item_t item;
  memset(&item, 0, sizeof(item));
  item.kind = PRISM_MACOS_DEFERRED_OPEN_CHILD_POPUP;
  item.popup_id = popup_id;
  item.x = x;
  item.y = y;
  item.width = width;
  item.height = height;
  item.flags = flags;
  int32_t rc = macos_enqueue_deferred_lifecycle(host, &item);
  host->in_host_callback -= 1;
  return rc;
}

static int32_t macos_window_request_update_child_popup_frame(
    void *user_data,
    uint64_t parent_window_handle,
    int32_t popup_id,
    double x,
    double y,
    double width,
    double height,
    int32_t visible) {
  prism_macos_host_t *host = (prism_macos_host_t *)user_data;
  if (host == NULL) {
    return PRISM_ERR_INVALID_ARG;
  }
  if (host->window_handle != PRISM_INVALID_WINDOW_HANDLE &&
      parent_window_handle != host->window_handle) {
    host->stats.wrong_handle_callbacks += 1;
    return PRISM_ERR_STALE_WINDOW;
  }
  if (host->session_closed || host->session_destroyed) {
    return PRISM_ERR_STALE_WINDOW;
  }
  host->in_host_callback += 1;
  prism_macos_deferred_lifecycle_item_t item;
  memset(&item, 0, sizeof(item));
  item.kind = PRISM_MACOS_DEFERRED_UPDATE_CHILD_POPUP_FRAME;
  item.popup_id = popup_id;
  item.x = x;
  item.y = y;
  item.width = width;
  item.height = height;
  item.visible = (visible != 0) ? 1 : 0;
  int32_t rc = macos_enqueue_deferred_lifecycle(host, &item);
  host->in_host_callback -= 1;
  return rc;
}

static int32_t macos_window_request_set_window_title(
    void *user_data,
    uint64_t window_handle,
    const uint16_t *title_utf16,
    int32_t title_utf16_len) {
  prism_macos_host_t *host = (prism_macos_host_t *)user_data;
  if (host == NULL) {
    return PRISM_ERR_INVALID_ARG;
  }
  if (host->window_handle != PRISM_INVALID_WINDOW_HANDLE &&
      window_handle != host->window_handle) {
    host->stats.wrong_handle_callbacks += 1;
    return PRISM_ERR_STALE_WINDOW;
  }
  if (host->session_closed || host->session_destroyed) {
    return PRISM_ERR_STALE_WINDOW;
  }
  host->in_host_callback += 1;
  prism_macos_deferred_lifecycle_item_t item;
  memset(&item, 0, sizeof(item));
  item.kind = PRISM_MACOS_DEFERRED_SET_WINDOW_TITLE;
  item.title_utf8 = macos_utf16_dup_to_utf8(title_utf16, title_utf16_len);
  int32_t rc = (item.title_utf8 != NULL)
                   ? macos_enqueue_deferred_lifecycle(host, &item)
                   : PRISM_ERR_OUT_OF_MEMORY;
  if (rc != PRISM_OK) {
    free(item.title_utf8);
  }
  host->in_host_callback -= 1;
  return rc;
}

static int32_t macos_window_request_close_window(
    void *user_data,
    uint64_t window_handle,
    int32_t force) {
  prism_macos_host_t *host = (prism_macos_host_t *)user_data;
  if (host == NULL) {
    return PRISM_ERR_INVALID_ARG;
  }
  if (host->window_handle != PRISM_INVALID_WINDOW_HANDLE &&
      window_handle != host->window_handle) {
    host->stats.wrong_handle_callbacks += 1;
    return PRISM_ERR_STALE_WINDOW;
  }
  if (host->session_closed || host->session_destroyed) {
    return PRISM_ERR_STALE_WINDOW;
  }
  host->in_host_callback += 1;
  prism_macos_deferred_lifecycle_item_t item;
  memset(&item, 0, sizeof(item));
  item.kind = PRISM_MACOS_DEFERRED_CLOSE_WINDOW;
  item.force = (force != 0) ? 1 : 0;
  int32_t rc = macos_enqueue_deferred_lifecycle(host, &item);
  host->in_host_callback -= 1;
  return rc;
}

static int32_t macos_window_request_set_window_appearance(
    void *user_data,
    uint64_t window_handle,
    int32_t appearance_tag) {
  prism_macos_host_t *host = (prism_macos_host_t *)user_data;
  if (host == NULL) {
    return PRISM_ERR_INVALID_ARG;
  }
  if (host->window_handle != PRISM_INVALID_WINDOW_HANDLE &&
      window_handle != host->window_handle) {
    host->stats.wrong_handle_callbacks += 1;
    return PRISM_ERR_STALE_WINDOW;
  }
  if (host->session_closed || host->session_destroyed) {
    return PRISM_ERR_STALE_WINDOW;
  }
  if (appearance_tag != PRISM_WINDOW_APPEARANCE_SYSTEM &&
      appearance_tag != PRISM_WINDOW_APPEARANCE_LIGHT &&
      appearance_tag != PRISM_WINDOW_APPEARANCE_DARK) {
    return PRISM_ERR_INVALID_ARG;
  }
  host->in_host_callback += 1;
  prism_macos_deferred_lifecycle_item_t item;
  memset(&item, 0, sizeof(item));
  item.kind = PRISM_MACOS_DEFERRED_SET_WINDOW_APPEARANCE;
  item.appearance = appearance_tag;
  int32_t rc = macos_enqueue_deferred_lifecycle(host, &item);
  host->in_host_callback -= 1;
  return rc;
}

static int32_t macos_window_request_raise_window(
    void *user_data,
    uint64_t window_handle,
    uint64_t target_window_handle) {
  prism_macos_host_t *host = (prism_macos_host_t *)user_data;
  if (host == NULL) {
    return PRISM_ERR_INVALID_ARG;
  }
  if (host->window_handle != PRISM_INVALID_WINDOW_HANDLE &&
      window_handle != host->window_handle) {
    host->stats.wrong_handle_callbacks += 1;
    return PRISM_ERR_STALE_WINDOW;
  }
  if (host->session_closed || host->session_destroyed) {
    return PRISM_ERR_STALE_WINDOW;
  }
  if (!prism_window_handle_is_valid(target_window_handle)) {
    return PRISM_ERR_INVALID_ARG;
  }
  host->in_host_callback += 1;
  prism_macos_deferred_lifecycle_item_t item;
  memset(&item, 0, sizeof(item));
  item.kind = PRISM_MACOS_DEFERRED_RAISE_WINDOW;
  item.target_window_handle = target_window_handle;
  int32_t rc = macos_enqueue_deferred_lifecycle(host, &item);
  host->in_host_callback -= 1;
  return rc;
}

static int32_t macos_window_request_focus_native_slot(
    void *user_data,
    uint64_t window_handle,
    int32_t slot_id) {
  prism_macos_host_t *host = (prism_macos_host_t *)user_data;
  if (host == NULL) {
    return PRISM_ERR_INVALID_ARG;
  }
  if (host->window_handle != PRISM_INVALID_WINDOW_HANDLE &&
      window_handle != host->window_handle) {
    host->stats.wrong_handle_callbacks += 1;
    return PRISM_ERR_STALE_WINDOW;
  }
  if (host->session_closed || host->session_destroyed) {
    return PRISM_ERR_STALE_WINDOW;
  }
  if (slot_id < 1) {
    return PRISM_ERR_INVALID_ARG;
  }
  host->in_host_callback += 1;
  prism_macos_deferred_lifecycle_item_t item;
  memset(&item, 0, sizeof(item));
  item.kind = PRISM_MACOS_DEFERRED_FOCUS_NATIVE_SLOT;
  item.slot_id = slot_id;
  int32_t rc = macos_enqueue_deferred_lifecycle(host, &item);
  host->in_host_callback -= 1;
  return rc;
}

static NSRect macos_logical_rect_to_screen(const prism_macos_host_t *host, prism_rect_t r) {
  if (host == NULL || host->window == nil) {
    return NSZeroRect;
  }
  NSRect content_screen = [host->window contentRectForFrameRect:[host->window frame]];
  double content_h = (host->logical_height > 0.0)
                         ? host->logical_height
                         : (double)content_screen.size.height;
  NSRect win_rect = NSMakeRect(
      (CGFloat)r.x,
      (CGFloat)(content_h - r.y - r.height),
      (CGFloat)r.width,
      (CGFloat)r.height);
  if (host->view != nil) {
    win_rect = [host->view
        convertRect:NSMakeRect((CGFloat)r.x, (CGFloat)r.y, (CGFloat)r.width, (CGFloat)r.height)
             toView:nil];
  }
  return [host->window convertRectToScreen:win_rect];
}

static void macos_handle_child_popup_outside_mouse_event(
    prism_macos_host_t *host,
    NSEvent *event) {
  if (host == NULL || event == NULL || host->session_closed || host->session_destroyed ||
      host->in_host_callback > 0 || host->window == nil || host->child_popups == nil) {
    return;
  }
  NSPoint screen_pt;
  NSWindow *ev_win = [event window];
  if (ev_win != nil) {
    NSPoint loc = [event locationInWindow];
    screen_pt = [ev_win convertRectToScreen:NSMakeRect(loc.x, loc.y, 0.0, 0.0)].origin;
  } else {
    screen_pt = [event locationInWindow];
  }

  /* Clicks inside ANY visible child NSPanel of THIS host are exempt (DEF-04 window ownership). */
  for (PrismChildPopupRecord *rec in [host->child_popups allValues]) {
    if (!rec.visible || rec.panel == nil) {
      continue;
    }
    if ((ev_win == nil || ev_win == rec.panel) &&
        NSPointInRect(screen_pt, [rec.panel frame])) {
      return;
    }
  }

  /* Collect visible popups whose registered anchor rect (if any) does NOT contain screen_pt. */
  NSMutableArray<NSNumber *> *dismiss_ids = [[NSMutableArray alloc] init];
  for (PrismChildPopupRecord *rec in [host->child_popups allValues]) {
    if (!rec.visible || rec.panel == nil) {
      continue;
    }
    NSValue *anchor_val = (host->child_popup_anchors != nil)
                              ? host->child_popup_anchors[@(rec.popupId)]
                              : nil;
    if (anchor_val != nil) {
      NSRect anchor_logical = [anchor_val rectValue];
      prism_rect_t ar = {
        (double)anchor_logical.origin.x,
        (double)anchor_logical.origin.y,
        (double)anchor_logical.size.width,
        (double)anchor_logical.size.height
      };
      NSRect anchor_screen = macos_logical_rect_to_screen(host, ar);
      if ((ev_win == nil || ev_win == host->window) &&
          NSPointInRect(screen_pt, anchor_screen)) {
        continue;
      }
    }
    [dismiss_ids addObject:@(rec.popupId)];
  }
  if ([dismiss_ids count] == 0) {
    return;
  }
  [dismiss_ids sortUsingSelector:@selector(compare:)];

  for (NSNumber *pid_num in dismiss_ids) {
    if (host->session_closed || host->session_destroyed ||
        host->window_handle == PRISM_INVALID_WINDOW_HANDLE) {
      break;
    }
    int32_t popup_id = [pid_num intValue];
    if (popup_id < 1) {
      continue;
    }
    if (host->child_popup_dismiss_observer_fn != NULL) {
      host->child_popup_dismiss_observer_fn(
          host->child_popup_dismiss_observer_user_data, host, popup_id);
    }
    prism_host_event_t ev = prism_event_child_popup_dismiss_requested(popup_id);
    host->stats.child_popup_dismiss_dispatched += 1;
    int32_t rc;
    if (host->defer_frame_commit || host->has_staged_commit) {
      rc = prism_macos_host_dispatch_event_only(host, &ev);
    } else {
      rc = macos_dispatch_input_event(host, &ev);
    }
    if (rc == PRISM_ERR_REENTRANCY) {
      host->stats.reentrancy_errors += 1;
    }
  }
}

static void macos_sync_child_popup_local_monitor(prism_macos_host_t *host) {
  if (host == NULL || host->in_popup_monitor_dispatch) {
    return;
  }
  int has_visible = 0;
  if (!host->session_closed && !host->session_destroyed && host->child_popups != nil) {
    for (PrismChildPopupRecord *rec in [host->child_popups allValues]) {
      if (rec.visible && rec.panel != nil) {
        has_visible = 1;
        break;
      }
    }
  }
  if (has_visible && host->child_popup_local_monitor == nil) {
    prism_macos_host_t *h = host;
    host->child_popup_local_monitor = [NSEvent
        addLocalMonitorForEventsMatchingMask:(NSEventMaskLeftMouseDown |
                                              NSEventMaskRightMouseDown |
                                              NSEventMaskOtherMouseDown)
                                     handler:^NSEvent *(NSEvent *event) {
      if (h == NULL || h->session_closed || h->session_destroyed ||
          h->in_host_callback > 0 || h->in_popup_monitor_dispatch) {
        return event;
      }
      h->in_popup_monitor_dispatch = 1;
      macos_handle_child_popup_outside_mouse_event(h, event);
      h->in_popup_monitor_dispatch = 0;
      macos_sync_child_popup_local_monitor(h);
      return event;
    }];
  } else if (!has_visible && host->child_popup_local_monitor != nil) {
    [NSEvent removeMonitor:host->child_popup_local_monitor];
    host->child_popup_local_monitor = nil;
  }
  host->stats.child_popup_outside_monitor_active =
      (host->child_popup_local_monitor != nil) ? 1 : 0;
}

static void macos_exec_open_child_popup(
    prism_macos_host_t *host,
    int32_t popup_id,
    double x,
    double y,
    double width,
    double height,
    uint32_t flags) {
  if (host == NULL || host->session_closed || host->session_destroyed ||
      host->window == nil || popup_id < 1 ||
      !isfinite(x) || !isfinite(y) ||
      !isfinite(width) || !isfinite(height) ||
      width <= 0.0 || height <= 0.0) {
    return;
  }
  @autoreleasepool {
    if (host->child_popups == nil) {
      host->child_popups = [[NSMutableDictionary alloc] init];
    }
    NSNumber *key = @(popup_id);
    PrismChildPopupRecord *rec = host->child_popups[key];
    prism_rect_t logical_rect = { x, y, width, height };
    NSRect screen_rect = macos_logical_rect_to_screen(host, logical_rect);

    if (rec == nil || rec.panel == nil) {
      NSWindowStyleMask style_mask =
          NSWindowStyleMaskBorderless | NSWindowStyleMaskNonactivatingPanel;
      PrismChildPopupPanel *panel = [[PrismChildPopupPanel alloc]
          initWithContentRect:screen_rect
                    styleMask:style_mask
                      backing:NSBackingStoreBuffered
                        defer:NO];
      [panel setReleasedWhenClosed:NO];
      [panel setBecomesKeyOnlyIfNeeded:YES];
      [panel setOpaque:NO];
      [panel setBackgroundColor:[NSColor clearColor]];
      [panel setHasShadow:YES];
      [panel setHidesOnDeactivate:NO];
      if (host->window.hasOverrideBackingScale) {
        panel.hasOverrideBackingScale = YES;
        panel.overrideBackingScaleFactor = host->window.overrideBackingScaleFactor;
      }

      PrismChildPopupContentView *content = [[PrismChildPopupContentView alloc]
          initWithFrame:NSMakeRect(0.0, 0.0, screen_rect.size.width, screen_rect.size.height)];
      if (content.layer != nil) {
        content.layer.contentsScale = (CGFloat)host->scale_factor;
      }
      [panel setContentView:content];

      rec = [[PrismChildPopupRecord alloc] init];
      rec.popupId = popup_id;
      rec.panel = panel;
      rec.contentView = content;
      host->child_popups[key] = rec;
    } else {
      [rec.panel setFrame:screen_rect display:NO];
      if (rec.contentView != nil) {
        [rec.contentView
            setFrame:NSMakeRect(0.0, 0.0, screen_rect.size.width, screen_rect.size.height)];
        if (rec.contentView.layer != nil) {
          rec.contentView.layer.contentsScale = (CGFloat)host->scale_factor;
        }
      }
      if (host->window.hasOverrideBackingScale) {
        rec.panel.hasOverrideBackingScale = YES;
        rec.panel.overrideBackingScaleFactor = host->window.overrideBackingScaleFactor;
      }
    }

    rec.flags = flags;
    rec.logicalRect = logical_rect;
    rec.visible = 1;

    if (![[host->window childWindows] containsObject:rec.panel]) {
      [host->window addChildWindow:rec.panel ordered:NSWindowAbove];
    }
    if (host->window_mode == PRISM_MACOS_WINDOW_MODE_ONSCREEN) {
      [rec.panel orderFront:nil];
    }
    host->stats.child_popup_open_count += 1;
    macos_sync_child_popup_local_monitor(host);
  }
}

static void macos_exec_update_child_popup_frame(
    prism_macos_host_t *host,
    int32_t popup_id,
    double x,
    double y,
    double width,
    double height,
    int32_t visible) {
  if (host == NULL || host->session_closed || host->session_destroyed ||
      host->window == nil || popup_id < 1 || host->child_popups == nil) {
    return;
  }
  @autoreleasepool {
    PrismChildPopupRecord *rec = host->child_popups[@(popup_id)];
    if (rec == nil || rec.panel == nil) {
      return;
    }
    if (isfinite(x) && isfinite(y) && isfinite(width) && isfinite(height) &&
        width > 0.0 && height > 0.0) {
      prism_rect_t logical_rect = { x, y, width, height };
      rec.logicalRect = logical_rect;
      NSRect screen_rect = macos_logical_rect_to_screen(host, logical_rect);
      [rec.panel setFrame:screen_rect display:NO];
      if (rec.contentView != nil) {
        [rec.contentView
            setFrame:NSMakeRect(0.0, 0.0, screen_rect.size.width, screen_rect.size.height)];
        if (rec.contentView.layer != nil) {
          rec.contentView.layer.contentsScale = (CGFloat)host->scale_factor;
        }
      }
      if (host->window.hasOverrideBackingScale) {
        rec.panel.hasOverrideBackingScale = YES;
        rec.panel.overrideBackingScaleFactor = host->window.overrideBackingScaleFactor;
      }
    }
    if (visible != 0) {
      rec.visible = 1;
      if (!(isfinite(x) && isfinite(y) && isfinite(width) && isfinite(height) &&
            width > 0.0 && height > 0.0)) {
        NSRect screen_rect = macos_logical_rect_to_screen(host, rec.logicalRect);
        [rec.panel setFrame:screen_rect display:NO];
        if (rec.contentView != nil) {
          [rec.contentView
              setFrame:NSMakeRect(0.0, 0.0, screen_rect.size.width, screen_rect.size.height)];
        }
      }
      if (![[host->window childWindows] containsObject:rec.panel]) {
        [host->window addChildWindow:rec.panel ordered:NSWindowAbove];
      }
      if (host->window_mode == PRISM_MACOS_WINDOW_MODE_ONSCREEN) {
        [rec.panel orderFront:nil];
      }
    } else {
      rec.visible = 0;
      if ([[host->window childWindows] containsObject:rec.panel]) {
        [host->window removeChildWindow:rec.panel];
      }
      [rec.panel orderOut:nil];
    }
    host->stats.child_popup_update_count += 1;
    macos_sync_child_popup_local_monitor(host);
  }
}

static void macos_sync_child_popup_frames(prism_macos_host_t *host) {
  if (host == NULL || host->session_closed || host->session_destroyed ||
      host->window == nil || host->child_popups == nil) {
    return;
  }
  @autoreleasepool {
    int synced = 0;
    for (PrismChildPopupRecord *rec in [host->child_popups allValues]) {
      if (!rec.visible || rec.panel == nil) {
        continue;
      }
      NSRect screen_rect = macos_logical_rect_to_screen(host, rec.logicalRect);
      [rec.panel setFrame:screen_rect display:NO];
      if (rec.contentView != nil) {
        [rec.contentView
            setFrame:NSMakeRect(0.0, 0.0, screen_rect.size.width, screen_rect.size.height)];
        if (rec.contentView.layer != nil) {
          rec.contentView.layer.contentsScale = (CGFloat)host->scale_factor;
        }
      }
      if (host->window.hasOverrideBackingScale) {
        rec.panel.hasOverrideBackingScale = YES;
        rec.panel.overrideBackingScaleFactor = host->window.overrideBackingScaleFactor;
      } else {
        rec.panel.hasOverrideBackingScale = NO;
      }
      synced += 1;
    }
    if (synced > 0) {
      host->stats.child_popup_parent_sync_count += 1;
    }
  }
}

static void macos_teardown_child_popups(prism_macos_host_t *host) {
  if (host == NULL) {
    return;
  }
  @autoreleasepool {
    if (host->child_popup_local_monitor != nil) {
      [NSEvent removeMonitor:host->child_popup_local_monitor];
      host->child_popup_local_monitor = nil;
    }
    host->stats.child_popup_outside_monitor_active = 0;
    if (host->child_popups != nil) {
      for (PrismChildPopupRecord *rec in [host->child_popups allValues]) {
        if (rec.panel != nil) {
          if (host->window != nil && [[host->window childWindows] containsObject:rec.panel]) {
            [host->window removeChildWindow:rec.panel];
          }
          [rec.panel orderOut:nil];
          [rec.panel setContentView:nil];
          [rec.panel close];
          rec.panel = nil;
        }
        if (rec.contentView != nil) {
          [rec.contentView removeFromSuperview];
          rec.contentView = nil;
        }
        rec.visible = 0;
      }
      [host->child_popups removeAllObjects];
      host->child_popups = nil;
    }
    if (host->child_popup_anchors != nil) {
      [host->child_popup_anchors removeAllObjects];
      host->child_popup_anchors = nil;
    }
  }
}

static int32_t macos_try_focus_native_slot(
    prism_macos_host_t *host,
    int32_t slot_id) {
  if (host == NULL || host->window == nil || host->slot_records == nil ||
      host->session_closed || host->session_destroyed || slot_id < 1) {
    return 0;
  }
  PrismSlotRecord *rec = [host->slot_records objectForKey:@(slot_id)];
  if (rec == nil || rec.visible == 0 || rec.externalView == nil ||
      [rec.externalView isHidden] ||
      rec.clipView == nil || [rec.clipView isHidden] ||
      [rec.externalView window] != host->window) {
    return 0;
  }
  int32_t prev_slot = host->active_external_slot_id;
  host->in_focus_sync = 1;
  BOOL ok = [host->window makeFirstResponder:rec.externalView];
  int32_t resolved = macos_find_external_slot_for_responder(
      host, [host->window firstResponder]);
  int32_t succeeded = (ok || resolved == slot_id) ? 1 : 0;
  if (succeeded) {
    host->active_external_slot_id = slot_id;
    host->stats.focus_native_slot_succeeded_count += 1;
    if (prev_slot != slot_id) {
      host->stats.external_focus_enter_count += 1;
    }
  }
  host->in_focus_sync = 0;
  return succeeded;
}

static void macos_drain_deferred_lifecycle(prism_macos_host_t *host) {
  if (host == NULL || host->in_host_callback > 0 || host->in_lifecycle_drain ||
      host->session_closed || host->session_destroyed ||
      host->lifecycle_queue_count == 0U) {
    return;
  }
  int safety_rounds = 0;
  while (!host->session_closed && !host->session_destroyed &&
         host->lifecycle_queue_count > 0U && safety_rounds < 8) {
    safety_rounds += 1;
    host->in_lifecycle_drain = 1;
    prism_macos_deferred_lifecycle_item_t *items = host->lifecycle_queue;
    size_t count = host->lifecycle_queue_count;
    host->lifecycle_queue = NULL;
    host->lifecycle_queue_count = 0U;
    host->lifecycle_queue_cap = 0U;

    for (size_t i = 0; i < count; i++) {
      prism_macos_deferred_lifecycle_item_t *it = &items[i];
      if (host->session_closed || host->session_destroyed || host->window == nil) {
        for (size_t j = i; j < count; j++) {
          free(items[j].title_utf8);
          items[j].title_utf8 = NULL;
        }
        host->stats.lifecycle_discarded_on_teardown += (int32_t)(count - i);
        break;
      }
      switch (it->kind) {
        case PRISM_MACOS_DEFERRED_OPEN_WINDOW:
          if (host->lifecycle_on_open_window_with_token != NULL) {
            (void)host->lifecycle_on_open_window_with_token(
                host->lifecycle_ext_user_data,
                host,
                it->app_kind,
                it->width,
                it->height,
                (it->title_utf8 != NULL) ? it->title_utf8 : "",
                it->flags,
                it->spawn_token);
          } else if (host->lifecycle_delegate.on_open_window != NULL) {
            (void)host->lifecycle_delegate.on_open_window(
                host->lifecycle_delegate.user_data,
                host,
                it->app_kind,
                it->width,
                it->height,
                (it->title_utf8 != NULL) ? it->title_utf8 : "",
                it->flags);
          }
          break;
        case PRISM_MACOS_DEFERRED_OPEN_CHILD_POPUP:
          macos_exec_open_child_popup(
              host, it->popup_id, it->x, it->y, it->width, it->height, it->flags);
          break;
        case PRISM_MACOS_DEFERRED_UPDATE_CHILD_POPUP_FRAME:
          macos_exec_update_child_popup_frame(
              host, it->popup_id, it->x, it->y, it->width, it->height, it->visible);
          break;
        case PRISM_MACOS_DEFERRED_SET_WINDOW_TITLE:
          (void)prism_macos_host_set_title(
              host, (it->title_utf8 != NULL) ? it->title_utf8 : "");
          break;
        case PRISM_MACOS_DEFERRED_CLOSE_WINDOW:
          if (host->lifecycle_delegate.on_close_window != NULL) {
            (void)host->lifecycle_delegate.on_close_window(
                host->lifecycle_delegate.user_data, host, it->force);
          } else {
            (void)prism_macos_host_request_close(host);
          }
          break;
        case PRISM_MACOS_DEFERRED_SET_WINDOW_APPEARANCE:
          (void)prism_macos_host_set_appearance(
              host, (prism_macos_appearance_t)it->appearance);
          break;
        case PRISM_MACOS_DEFERRED_RAISE_WINDOW:
          host->stats.lifecycle_raise_window_count += 1;
          host->stats.last_raised_window_handle = it->target_window_handle;
          if (host->lifecycle_on_raise_window != NULL) {
            (void)host->lifecycle_on_raise_window(
                host->lifecycle_ext_user_data, host, it->target_window_handle);
          } else if (it->target_window_handle == host->window_handle) {
            (void)prism_macos_host_raise_window(host);
          }
          break;
        case PRISM_MACOS_DEFERRED_FOCUS_NATIVE_SLOT:
          host->stats.lifecycle_focus_native_slot_count += 1;
          host->pending_focus_native_slot_id = 0;
          if (!macos_try_focus_native_slot(host, it->slot_id)) {
            if (it->slot_id >= 1 &&
                (host->needs_frame != 0 || host->native_slots_dirty != 0)) {
              host->pending_focus_native_slot_id = it->slot_id;
            }
          }
          break;
      }
      free(it->title_utf8);
      it->title_utf8 = NULL;
      host->stats.lifecycle_drained_count += 1;
    }
    free(items);
    host->in_lifecycle_drain = 0;
  }
}

static int32_t reserve_gpu_flight_slots(
    prism_macos_host_t *host,
    size_t additional) {
  if (host == NULL) {
    return PRISM_ERR_INVALID_ARG;
  }
  if (additional == 0) {
    return PRISM_OK;
  }
  if (host->gpu_flight_count > SIZE_MAX - additional) {
    return PRISM_ERR_OUT_OF_MEMORY;
  }
  size_t needed = host->gpu_flight_count + additional;
  if (needed <= host->gpu_flight_cap) {
    return PRISM_OK;
  }
  size_t next_cap = (host->gpu_flight_cap == 0) ? 4 : host->gpu_flight_cap;
  while (next_cap < needed) {
    if (next_cap > SIZE_MAX / 2) {
      next_cap = needed;
      break;
    }
    next_cap *= 2;
  }
  prism_gpu_flight_ticket_t *next = (prism_gpu_flight_ticket_t *)malloc(
      next_cap * sizeof(prism_gpu_flight_ticket_t));
  if (next == NULL) {
    return PRISM_ERR_OUT_OF_MEMORY;
  }
  if (host->gpu_flight_count > 0 && host->gpu_flights != NULL) {
    memcpy(
        next,
        host->gpu_flights,
        host->gpu_flight_count * sizeof(prism_gpu_flight_ticket_t));
  }
  free(host->gpu_flights);
  host->gpu_flights = next;
  host->gpu_flight_cap = next_cap;
  return PRISM_OK;
}

static int32_t push_gpu_flight_ticket(
    prism_macos_host_t *host,
    const prism_gpu_flight_ticket_t *ticket) {
  if (ticket->drawn_count == 0) {
    free(ticket->drawn_ids);
    return PRISM_OK;
  }
  int32_t rrc = reserve_gpu_flight_slots(host, 1U);
  if (rrc != PRISM_OK) {
    return rrc;
  }
  host->gpu_flights[host->gpu_flight_count++] = *ticket;
  return PRISM_OK;
}

static int32_t apply_teardown_staged(prism_macos_host_t *host) {
  if (host == NULL) {
    return PRISM_OK;
  }
  int32_t rc = PRISM_OK;
  /* Cancel any lingering overlay candidate first so base teardown sees zero stale candidate_held. */
  if (host->has_staged_overlay_commit) {
    int32_t ov_rc =
        prism_text_pool_cancel_candidate(&host->text_pool, &host->staged_overlay_commit);
    host->has_staged_overlay_commit = 0;
    macos_clear_staged_overlay_buffer(host);
    if (ov_rc != PRISM_OK) {
      rc = ov_rc;
    }
  }
  if (host->has_staged_commit) {
    int32_t base_rc = prism_text_pool_commit_candidate_sync(
        &host->text_pool, &host->staged_commit, NULL, NULL, NULL);
    host->has_staged_commit = 0;
    macos_clear_staged_buffer(host);
    if (rc == PRISM_OK) {
      rc = base_rc;
    }
  }
  return rc;
}

static void macos_finalize_closed_session(prism_macos_host_t *host) {
  if (host == NULL || host->session_finalized) {
    return;
  }
  host->session_finalized = 1;
  host->session_closed = 1;
  host->session_destroyed = 1;
  host->has_active_timers = 0;
  host->stats.has_active_timers = 0;
  host->has_last_pointer_logical = 0;
  host->was_preserving_external = 0;
  macos_reset_focused_editor_tracking(host);
  macos_invalidate_run_loop_timers(host, 1);
  macos_discard_deferred_lifecycle_queue(host);
  macos_teardown_child_popups(host);
  prism_macos_video_teardown(host->video);
  if (host->first_responder_observer != nil) {
    if (host->window != nil) {
      [host->window removeObserver:host->first_responder_observer
                        forKeyPath:@"firstResponder"
                           context:kPrismFirstResponderKVOContext];
    }
    host->first_responder_observer.host = NULL;
    host->first_responder_observer = nil;
  }
  host->active_external_slot_id = 0;
  host->in_focus_sync = 0;
  if (host->slot_records != nil) {
    for (PrismSlotRecord *rec in [host->slot_records allValues]) {
      if (rec.externalView != nil) {
        [rec.externalView removeFromSuperview];
        rec.externalView = nil;
      }
      if (rec.clipView != nil) {
        [rec.clipView removeFromSuperview];
        rec.clipView = nil;
      }
    }
    [host->slot_records removeAllObjects];
    host->slot_records = nil;
  }
  prism_native_slot_tree_clear(&host->native_slot_tree);
  host->native_slots_dirty = 0;
  prism_macos_a11y_teardown_tree(host->a11y);
  prism_macos_menu_teardown(host->menu);
  (void)apply_teardown_staged(host);
  if (host->window_handle != PRISM_INVALID_WINDOW_HANDLE &&
      prism_bridge_window_get_diagnostics(host->window_handle, &host->cached_final_diag) ==
          PRISM_OK) {
    host->has_cached_final_diag = 1;
  }
  if (host->app_callbacks.on_window_session_closed != NULL) {
    host->app_callbacks.on_window_session_closed(host->app_callbacks.user_data, host);
  }
}

static void macos_stop_run_loop_and_wake(prism_macos_host_t *host) {
  if (host == NULL || !host->in_run_loop) {
    return;
  }
  [NSApp stop:nil];
  NSEvent *wake = [NSEvent otherEventWithType:NSEventTypeApplicationDefined
                                     location:NSZeroPoint
                                modifierFlags:0
                                    timestamp:0.0
                                 windowNumber:0
                                      context:nil
                                      subtype:0
                                        data1:0
                                        data2:0];
  if (wake != nil) {
    [NSApp postEvent:wake atStart:YES];
  }
}

static void macos_invalidate_run_loop_timers(prism_macos_host_t *host, int32_t include_blink) {
  if (host == NULL) {
    return;
  }
  if (host->display_link != nil) {
#if defined(__MAC_14_0)
    if (@available(macOS 14.0, *)) {
      [(CADisplayLink *)host->display_link invalidate];
    }
#endif
    host->display_link = nil;
  }
  host->stats.display_link_active = 0;
  if (host->vsync_fallback_timer != nil) {
    [host->vsync_fallback_timer invalidate];
    host->vsync_fallback_timer = nil;
  }
  host->stats.vsync_fallback_timer_active = 0;
  if (host->smoke_timeout_timer != nil) {
    [host->smoke_timeout_timer invalidate];
    host->smoke_timeout_timer = nil;
  }
  if (include_blink) {
    if (host->caret_blink_timer != nil) {
      [host->caret_blink_timer invalidate];
      host->caret_blink_timer = nil;
    }
    host->caret_blink_timer_interval_ms = 0;
    host->stats.caret_blink_timer_active = 0;
  }
}

static int64_t macos_current_clock_ms(const prism_macos_host_t *host) {
  if (host == NULL) {
    return 0;
  }
  if (host->use_clock_override) {
    return (host->clock_override_ms >= 0) ? host->clock_override_ms : 0;
  }
  uint64_t now_ns = clock_gettime_nsec_np(CLOCK_UPTIME_RAW);
  if (now_ns <= host->clock_base_ns) {
    return 0;
  }
  return (int64_t)((now_ns - host->clock_base_ns) / 1000000ULL);
}

static int32_t macos_sync_clock_now(prism_macos_host_t *host) {
  if (host == NULL || host->session_closed || host->session_destroyed ||
      host->in_host_callback || host->window_handle == PRISM_INVALID_WINDOW_HANDLE) {
    return 0;
  }
  int64_t now_ms = macos_current_clock_ms(host);
  int32_t rc = prism_bridge_window_advance_clock(host->window_handle, now_ms);
  if (rc >= 0) {
    host->stats.clock_advance_calls += 1;
    host->last_synced_clock_ms = now_ms;
    host->stats.last_synced_clock_ms = now_ms;
    if (rc == 1) {
      host->stats.clock_advance_changes += 1;
    }
  }
  return rc;
}

static void macos_refresh_active_timers(prism_macos_host_t *host) {
  if (host == NULL) {
    return;
  }
  if (host->session_closed || host->session_destroyed ||
      host->window_handle == PRISM_INVALID_WINDOW_HANDLE) {
    host->has_active_timers = 0;
    host->stats.has_active_timers = 0;
    return;
  }
  if (host->in_host_callback) {
    return;
  }
  int32_t rc = prism_bridge_window_has_active_timers(host->window_handle);
  if (rc >= 0) {
    host->has_active_timers = (rc != 0) ? 1 : 0;
    host->stats.has_active_timers = host->has_active_timers;
  }
}

static int32_t macos_smoke_expects_blink(const prism_macos_host_t *host) {
  if (host == NULL) {
    return 0;
  }
  return (host->caret_blink_interval_ms > 0 &&
          host->has_focused_editor != 0 &&
          host->window_has_focus != 0)
             ? 1
             : 0;
}

static int32_t macos_needs_vsync_driver(const prism_macos_host_t *host) {
  if (host == NULL || (!host->in_run_loop && !host->in_app_run_loop) || host->session_closed ||
      host->session_destroyed || host->window_close_requested ||
      host->stats.surface_recovery_halted) {
    return 0;
  }
  if (host->needs_frame != 0 || host->has_active_timers != 0 ||
      host->has_pending_deferred_key_equiv_sync != 0) {
    return 1;
  }
  if (host->smoke_target_frames > 0 && !macos_smoke_expects_blink(host)) {
    int32_t frames_done = host->stats.commit_calls - host->run_loop_start_commit_calls;
    if (frames_done < host->smoke_target_frames) {
      return 1;
    }
  }
  return 0;
}

static void macos_sync_vsync_driver(prism_macos_host_t *host) {
  if (host == NULL) {
    return;
  }
  int32_t want = macos_needs_vsync_driver(host);
  if (host->display_link != nil) {
#if defined(__MAC_14_0)
    if (@available(macOS 14.0, *)) {
      CADisplayLink *dl = (CADisplayLink *)host->display_link;
      dl.paused = (want != 0) ? NO : YES;
    }
#endif
    if (host->vsync_fallback_timer != nil) {
      [host->vsync_fallback_timer invalidate];
      host->vsync_fallback_timer = nil;
    }
    host->stats.display_link_active = (want != 0) ? 1 : 0;
    host->stats.vsync_fallback_timer_active = 0;
    return;
  }
  host->stats.display_link_active = 0;
  if (!want) {
    if (host->vsync_fallback_timer != nil) {
      [host->vsync_fallback_timer invalidate];
      host->vsync_fallback_timer = nil;
    }
    host->stats.vsync_fallback_timer_active = 0;
    return;
  }
  if (host->vsync_fallback_timer == nil && host->run_loop_driver != nil) {
    NSTimer *fallback = [NSTimer timerWithTimeInterval:0.016
                                                target:host->run_loop_driver
                                              selector:@selector(onVsyncFallbackTimer:)
                                              userInfo:nil
                                               repeats:YES];
    if (fallback != nil) {
      [[NSRunLoop mainRunLoop] addTimer:fallback forMode:NSRunLoopCommonModes];
      host->vsync_fallback_timer = fallback;
    }
  }
  host->stats.vsync_fallback_timer_active = (host->vsync_fallback_timer != nil) ? 1 : 0;
}

static void macos_sync_caret_blink_timer(prism_macos_host_t *host) {
  if (host == NULL) {
    return;
  }
  host->stats.caret_blink_interval_ms = host->caret_blink_interval_ms;
  host->stats.window_has_focus = host->window_has_focus;
  host->stats.has_focused_editor = host->has_focused_editor;
  int32_t should_run =
      (host->caret_blink_interval_ms > 0 &&
       host->window_has_focus != 0 &&
       host->has_focused_editor != 0 &&
       !host->session_closed &&
       !host->session_destroyed &&
       !host->window_close_requested &&
       host->run_loop_driver != nil)
          ? 1
          : 0;
  if (!should_run) {
    if (host->caret_blink_timer != nil) {
      [host->caret_blink_timer invalidate];
      host->caret_blink_timer = nil;
    }
    host->caret_blink_timer_interval_ms = 0;
    host->stats.caret_blink_timer_active = 0;
    return;
  }
  if (host->caret_blink_timer != nil &&
      host->caret_blink_timer_interval_ms == host->caret_blink_interval_ms) {
    host->stats.caret_blink_timer_active = 1;
    return;
  }
  if (host->caret_blink_timer != nil) {
    [host->caret_blink_timer invalidate];
    host->caret_blink_timer = nil;
  }
  host->caret_blink_timer_interval_ms = 0;
  host->stats.caret_blink_timer_active = 0;
  NSTimeInterval interval = (NSTimeInterval)host->caret_blink_interval_ms / 1000.0;
  NSTimer *t = [NSTimer timerWithTimeInterval:interval
                                       target:host->run_loop_driver
                                     selector:@selector(onCaretBlinkTimer:)
                                     userInfo:nil
                                      repeats:YES];
  if (t != nil) {
    [[NSRunLoop mainRunLoop] addTimer:t forMode:NSRunLoopCommonModes];
    host->caret_blink_timer = t;
    host->caret_blink_timer_interval_ms = host->caret_blink_interval_ms;
    host->stats.caret_blink_timer_active = 1;
  }
}

static void macos_apply_interaction_state_focus_pullback(
    prism_macos_host_t *host,
    const prism_interaction_state_t *istate) {
  if (host == NULL || istate == NULL || host->in_focus_sync ||
      host->in_host_callback || host->session_closed || host->session_destroyed ||
      host->window == nil || host->view == nil) {
    return;
  }
  if (host->active_external_slot_id != 0 &&
      (istate->has_focused_editor != 0 || istate->focused_key_utf16_len > 0)) {
    host->pending_focus_native_slot_id = 0;
    host->in_focus_sync = 1;
    BOOL ok = [host->window makeFirstResponder:host->view];
    if (ok || [host->window firstResponder] == host->view) {
      host->active_external_slot_id = 0;
      host->stats.focus_pullback_count += 1;
      host->stats.external_focus_leave_count += 1;
    }
    host->in_focus_sync = 0;
  }
}

static void macos_pull_focus_to_base_view_silent(prism_macos_host_t *host) {
  if (host == NULL || host->window == nil || host->view == nil ||
      host->session_closed || host->session_destroyed || host->in_focus_sync) {
    return;
  }
  host->pending_focus_native_slot_id = 0;
  int32_t prev_slot = host->active_external_slot_id;
  host->in_focus_sync = 1;
  BOOL ok = [host->window makeFirstResponder:host->view];
  if (ok || [host->window firstResponder] == host->view) {
    host->active_external_slot_id = 0;
    host->stats.focus_pullback_count += 1;
    if (prev_slot > 0) {
      host->stats.external_focus_leave_count += 1;
    }
  }
  host->in_focus_sync = 0;
}

static int32_t macos_find_external_slot_for_responder(
    const prism_macos_host_t *host,
    NSResponder *responder) {
  if (host == NULL || host->slot_container_view == nil || responder == nil) {
    return 0;
  }
  if (![responder isKindOfClass:[NSView class]]) {
    return 0;
  }
  NSView *v = (NSView *)responder;
  while (v != nil) {
    if ([v isKindOfClass:[PrismSlotClipView class]] &&
        [v superview] == host->slot_container_view) {
      return ((PrismSlotClipView *)v).slotId;
    }
    if (v == host->view || v == host->slot_container_view) {
      break;
    }
    v = [v superview];
  }
  return 0;
}

static void macos_sync_sandwich_subview_frames(prism_macos_host_t *host) {
  if (host == NULL || host->view == nil) {
    return;
  }
  NSRect bounds = [host->view bounds];
  if (host->slot_container_view != nil) {
    [host->slot_container_view setFrame:bounds];
  }
  if (host->overlay_view != nil) {
    [host->overlay_view setFrame:bounds];
  }
  if (host->overlay_mtl_layer != nil && host->phys_width > 0 && host->phys_height > 0) {
    host->overlay_mtl_layer.contentsScale = (CGFloat)host->scale_factor;
    host->overlay_mtl_layer.drawableSize =
        CGSizeMake((CGFloat)host->phys_width, (CGFloat)host->phys_height);
  }
}

static int32_t macos_ensure_native_slot_layer(prism_macos_host_t *host) {
  if (host == NULL || host->view == nil || host->session_closed || host->session_destroyed) {
    return PRISM_ERR_INVALID_ARG;
  }
  if (host->slot_records == nil) {
    host->slot_records = [NSMutableDictionary dictionary];
  }
  if (host->slot_container_view == nil) {
    PrismNativeSlotContainerView *container =
        [[PrismNativeSlotContainerView alloc] initWithFrame:[host->view bounds]];
    container.host = host;
    if (host->overlay_view != nil && [host->overlay_view superview] == host->view) {
      [host->view addSubview:container positioned:NSWindowBelow relativeTo:host->overlay_view];
    } else {
      [host->view addSubview:container];
    }
    host->slot_container_view = container;
  }
  host->native_slots_enabled = 1;
  if (!host->native_slots_callback_registered &&
      host->window_handle != PRISM_INVALID_WINDOW_HANDLE) {
    prism_window_native_slot_callbacks_t nscbs;
    memset(&nscbs, 0, sizeof(nscbs));
    nscbs.user_data = host;
    nscbs.on_native_slot_update = macos_window_on_native_slot_update;
    int32_t rc = prism_bridge_window_set_native_slot_callbacks(host->window_handle, &nscbs);
    if (rc != PRISM_OK) {
      return rc;
    }
    host->native_slots_callback_registered = 1;
    if (!host->in_host_callback) {
      (void)prism_bridge_window_request_native_slot_full_reset(host->window_handle);
    }
  }
  return PRISM_OK;
}

static int32_t macos_ensure_overlay_view(prism_macos_host_t *host) {
  if (host == NULL || host->view == nil || host->session_closed || host->session_destroyed) {
    return PRISM_ERR_INVALID_ARG;
  }
  int32_t nsrc = macos_ensure_native_slot_layer(host);
  if (nsrc != PRISM_OK) {
    return nsrc;
  }
  if (host->overlay_view == nil) {
    PrismOverlayHostView *ov = [[PrismOverlayHostView alloc] initWithFrame:[host->view bounds]];
    ov.host = host;
    if (host->window_mode == PRISM_MACOS_WINDOW_MODE_ONSCREEN &&
        host->active_backend == PRISM_MACOS_BACKEND_METAL &&
        host->mtl_device != nil && host->mtl_command_queue != nil) {
      ov.useMetalLayer = YES;
      [ov setWantsLayer:YES];
      CAMetalLayer *ml = ov.metalLayer;
      if (ml == nil && [[ov layer] isKindOfClass:[CAMetalLayer class]]) {
        ml = (CAMetalLayer *)[ov layer];
        ov.metalLayer = ml;
      }
      if (ml != nil) {
        ml.device = host->mtl_device;
        ml.pixelFormat = MTLPixelFormatBGRA8Unorm;
        ml.framebufferOnly = NO;
        ml.opaque = NO;
        ml.backgroundColor = CGColorGetConstantColor(kCGColorClear);
        ml.contentsScale = (CGFloat)host->scale_factor;
        ml.drawableSize = CGSizeMake((CGFloat)host->phys_width, (CGFloat)host->phys_height);
        ml.presentsWithTransaction = NO;
        host->overlay_mtl_layer = ml;
        host->stats.overlay_metal_layer_attached = 1;
      }
    } else {
      [ov setWantsLayer:YES];
      if ([ov layer] != nil) {
        [ov layer].opaque = NO;
        [ov layer].backgroundColor = CGColorGetConstantColor(kCGColorClear);
      }
    }
    [host->view addSubview:ov positioned:NSWindowAbove relativeTo:host->slot_container_view];
    host->overlay_view = ov;
    [ov updateTrackingAreas];
  } else {
    [host->overlay_view setHidden:NO];
    [host->overlay_view updateTrackingAreas];
  }
  return PRISM_OK;
}

static int macos_rect_differs(prism_rect_t a, prism_rect_t b) {
  return fabs(a.x - b.x) > 1e-6 || fabs(a.y - b.y) > 1e-6 ||
         fabs(a.width - b.width) > 1e-6 || fabs(a.height - b.height) > 1e-6;
}

static void macos_apply_slot_geometry_to_record(
    PrismSlotRecord *rec,
    const prism_native_slot_node_t *node) {
  if (rec == nil || rec.clipView == nil) {
    return;
  }
  PrismSlotClipView *clip = rec.clipView;
  if (node == NULL) {
    rec.visible = 0;
    [clip setHidden:YES];
    return;
  }
  int32_t vis = prism_native_slot_node_is_visible(node) ? 1 : 0;
  int32_t has_clip = prism_native_slot_node_has_clip(node) ? 1 : 0;
  prism_rect_t bounds = node->bounds;
  prism_rect_t clip_rect = node->clip_rect;
  double radius = (node->corner_radius > 0.0 && isfinite(node->corner_radius))
                      ? node->corner_radius
                      : 0.0;
  int32_t effective_vis =
      (vis && bounds.width > 0.0 && bounds.height > 0.0 &&
       (!has_clip || (clip_rect.width > 0.0 && clip_rect.height > 0.0)))
          ? 1
          : 0;

  rec.kind = node->kind;
  rec.zOrder = node->z_order;
  rec.visible = effective_vis;
  rec.hasClip = has_clip;
  rec.bounds = bounds;
  rec.clipRect = clip_rect;
  rec.cornerRadius = radius;

  if (!effective_vis) {
    [clip setHidden:YES];
    return;
  }

  [clip setHidden:NO];
  if (has_clip) {
    [clip setFrame:NSMakeRect(
        (CGFloat)clip_rect.x, (CGFloat)clip_rect.y,
        (CGFloat)clip_rect.width, (CGFloat)clip_rect.height)];
    if (rec.externalView != nil) {
      [rec.externalView setFrame:NSMakeRect(
          (CGFloat)(bounds.x - clip_rect.x), (CGFloat)(bounds.y - clip_rect.y),
          (CGFloat)bounds.width, (CGFloat)bounds.height)];
    }
    if (rec.videoView != nil) {
      [rec.videoView setFrame:NSMakeRect(
          (CGFloat)(bounds.x - clip_rect.x), (CGFloat)(bounds.y - clip_rect.y),
          (CGFloat)bounds.width, (CGFloat)bounds.height)];
    }
  } else {
    [clip setFrame:NSMakeRect(
        (CGFloat)bounds.x, (CGFloat)bounds.y,
        (CGFloat)bounds.width, (CGFloat)bounds.height)];
    if (rec.externalView != nil) {
      [rec.externalView setFrame:NSMakeRect(
          0.0, 0.0, (CGFloat)bounds.width, (CGFloat)bounds.height)];
    }
    if (rec.videoView != nil) {
      [rec.videoView setFrame:NSMakeRect(
          0.0, 0.0, (CGFloat)bounds.width, (CGFloat)bounds.height)];
    }
  }
  /* Apply cornerRadius & clipping strictly to PrismSlotClipView.layer; NEVER mutate externalView.layer. */
  if ([clip layer] != nil) {
    [clip layer].masksToBounds = YES;
    [clip layer].cornerRadius = (CGFloat)radius;
  }
}

typedef struct macos_slot_visit_ctx {
  prism_macos_host_t *host;
  NSMutableSet<NSNumber *> *live_keys;
  NSMutableArray<PrismSlotRecord *> *notify_records;
} macos_slot_visit_ctx_t;

static void macos_slot_sync_visitor(const prism_native_slot_node_t *node, void *raw_ctx) {
  macos_slot_visit_ctx_t *vctx = (macos_slot_visit_ctx_t *)raw_ctx;
  if (vctx == NULL || vctx->host == NULL || node == NULL || node->slot_id < 1) {
    return;
  }
  prism_macos_host_t *host = vctx->host;
  NSNumber *key = @(node->slot_id);
  [vctx->live_keys addObject:key];
  PrismSlotRecord *rec = [host->slot_records objectForKey:key];
  if (rec == nil) {
    rec = [[PrismSlotRecord alloc] init];
    rec.slotId = node->slot_id;
    PrismSlotClipView *clip = [[PrismSlotClipView alloc] initWithFrame:NSZeroRect];
    clip.slotId = node->slot_id;
    [clip setHidden:YES];
    [host->slot_container_view addSubview:clip];
    rec.clipView = clip;
    [host->slot_records setObject:rec forKey:key];
  } else if (rec.clipView == nil) {
    PrismSlotClipView *clip = [[PrismSlotClipView alloc] initWithFrame:NSZeroRect];
    clip.slotId = node->slot_id;
    [clip setHidden:YES];
    [host->slot_container_view addSubview:clip];
    rec.clipView = clip;
  }

  macos_apply_slot_geometry_to_record(rec, node);
  prism_macos_video_on_slot_geometry_changed(
      host->video, node->slot_id, rec.bounds, host->scale_factor, rec.visible);

  int changed =
      (!rec.hasReported ||
       rec.lastReportedVisible != rec.visible ||
       rec.lastReportedHasClip != rec.hasClip ||
       rec.lastReportedZOrder != rec.zOrder ||
       fabs(rec.lastReportedCornerRadius - rec.cornerRadius) > 1e-6 ||
       macos_rect_differs(rec.lastReportedBounds, rec.bounds) ||
       (rec.hasClip && macos_rect_differs(rec.lastReportedClip, rec.clipRect)))
          ? 1
          : 0;
  if (changed) {
    rec.hasReported = 1;
    rec.lastReportedVisible = rec.visible;
    rec.lastReportedHasClip = rec.hasClip;
    rec.lastReportedZOrder = rec.zOrder;
    rec.lastReportedBounds = rec.bounds;
    rec.lastReportedClip = rec.clipRect;
    rec.lastReportedCornerRadius = rec.cornerRadius;
    [vctx->notify_records addObject:rec];
  }
}

static void macos_sync_native_slots_post_frame(prism_macos_host_t *host) {
  if (host == NULL || host->in_host_callback || host->session_closed ||
      host->session_destroyed || !host->native_slots_enabled || !host->native_slots_dirty) {
    return;
  }
  if (host->slot_container_view == nil || host->slot_records == nil) {
    return;
  }
  @autoreleasepool {
    host->native_slots_dirty = 0;
    host->stats.native_slot_sync_calls += 1;

    NSMutableSet<NSNumber *> *live_keys = [NSMutableSet set];
    NSMutableArray<PrismSlotRecord *> *notify_records = [NSMutableArray array];
    macos_slot_visit_ctx_t vctx;
    vctx.host = host;
    vctx.live_keys = live_keys;
    vctx.notify_records = notify_records;
    (void)prism_native_slot_tree_for_each(&host->native_slot_tree, macos_slot_sync_visitor, &vctx);

    /* Remove or hide slots no longer present in the PRMS tree. */
    NSArray<NSNumber *> *all_keys = [host->slot_records allKeys];
    NSMutableArray<NSNumber *> *removed_ids = [NSMutableArray array];
    for (NSNumber *key in all_keys) {
      if (![live_keys containsObject:key]) {
        PrismSlotRecord *rec = [host->slot_records objectForKey:key];
        if (rec != nil) {
          int was_reported = rec.hasReported;
          if (rec.clipView != nil) {
            [rec.clipView setHidden:YES];
          }
          rec.visible = 0;
          rec.hasReported = 0;
          if (was_reported) {
            [removed_ids addObject:key];
            prism_macos_video_on_slot_removed(host->video, [key intValue]);
          }
          if (rec.externalView == nil && rec.videoView == nil) {
            [rec.clipView removeFromSuperview];
            rec.clipView = nil;
            [host->slot_records removeObjectForKey:key];
          }
        }
      }
    }

    /* Maintain deterministic z_order (tie-broken by slot_id ascending) in Layer 1 container. */
    NSArray<PrismSlotRecord *> *records = [host->slot_records allValues];
    NSArray<PrismSlotRecord *> *sorted = [records sortedArrayUsingComparator:
        ^NSComparisonResult(PrismSlotRecord *a, PrismSlotRecord *b) {
          if (a.zOrder < b.zOrder) return NSOrderedAscending;
          if (a.zOrder > b.zOrder) return NSOrderedDescending;
          if (a.slotId < b.slotId) return NSOrderedAscending;
          if (a.slotId > b.slotId) return NSOrderedDescending;
          return NSOrderedSame;
        }];
    NSMutableArray<NSView *> *desired = [NSMutableArray arrayWithCapacity:[sorted count]];
    for (PrismSlotRecord *rec in sorted) {
      if (rec.clipView != nil) {
        [desired addObject:rec.clipView];
      }
    }
    NSArray<NSView *> *current_subs = [host->slot_container_view subviews];
    if (![current_subs isEqualToArray:desired]) {
      [host->slot_container_view setSubviews:desired];
    }

    /* Fire optional post-frame C slot observer strictly outside in_host_callback. */
    if (host->slot_observer_fn != NULL) {
      for (PrismSlotRecord *rec in notify_records) {
        prism_macos_slot_change_t ch;
        memset(&ch, 0, sizeof(ch));
        ch.slot_id = rec.slotId;
        ch.kind = rec.kind;
        ch.z_order = rec.zOrder;
        ch.visible = rec.visible;
        ch.has_clip = rec.hasClip;
        ch.removed = 0;
        ch.bounds = rec.bounds;
        ch.clip_rect = rec.clipRect;
        ch.corner_radius = rec.cornerRadius;
        host->slot_observer_fn(host->slot_observer_user_data, host, &ch);
      }
      for (NSNumber *rem_key in removed_ids) {
        prism_macos_slot_change_t ch;
        memset(&ch, 0, sizeof(ch));
        ch.slot_id = [rem_key intValue];
        ch.visible = 0;
        ch.removed = 1;
        host->slot_observer_fn(host->slot_observer_user_data, host, &ch);
      }
    }

    if (([notify_records count] > 0 || [removed_ids count] > 0) &&
        host->view != nil && host->window != nil) {
      [host->window invalidateCursorRectsForView:host->view];
    }

    if (host->pending_focus_native_slot_id >= 1 && !host->in_focus_sync) {
      int32_t pending_sid = host->pending_focus_native_slot_id;
      host->pending_focus_native_slot_id = 0;
      (void)macos_try_focus_native_slot(host, pending_sid);
    }
  }
}

static int32_t macos_clamp_focused_key_len(int32_t len) {
  if (len < 0) return 0;
  if (len > PRISM_INTERACTION_KEY_MAX_UTF16) return PRISM_INTERACTION_KEY_MAX_UTF16;
  return len;
}

static void macos_reset_focused_editor_tracking(prism_macos_host_t *host) {
  if (host == NULL) {
    return;
  }
  host->has_focused_editor = 0;
  host->last_focused_editor_key_len = 0;
  host->ime_marked_active = 0;
}

static int32_t macos_is_ime_event_tag(int32_t tag) {
  switch (tag) {
    case PRISM_EVENT_TAG_IME_SET_MARKED_TEXT:
    case PRISM_EVENT_TAG_IME_UPDATE_COMPOSITION:
    case PRISM_EVENT_TAG_IME_UNMARK_TEXT:
    case PRISM_EVENT_TAG_IME_CANCEL_COMPOSITION:
    case PRISM_EVENT_TAG_IME_INSERT_TEXT:
      return 1;
    default:
      return 0;
  }
}

static void macos_sync_editor_focus_state(
    prism_macos_host_t *host,
    const prism_interaction_state_t *istate,
    int32_t is_direct_ime_event) {
  if (host == NULL || istate == NULL) {
    return;
  }
  int32_t prev_has_ed = host->has_focused_editor;
  int32_t prev_ime_active = host->ime_marked_active;
  int32_t next_has_ed = (istate->has_focused_editor != 0) ? 1 : 0;
  int32_t next_key_len =
      next_has_ed ? macos_clamp_focused_key_len(istate->focused_key_utf16_len) : 0;
  int32_t editor_switched = 0;
  if (prev_has_ed && next_has_ed &&
      host->last_focused_editor_key_len > 0 && next_key_len > 0) {
    if (host->last_focused_editor_key_len != next_key_len ||
        memcmp(host->last_focused_editor_key_utf16,
               istate->focused_key_utf16,
               (size_t)next_key_len * sizeof(uint16_t)) != 0) {
      editor_switched = 1;
    }
  }

  host->has_focused_editor = next_has_ed;
  host->stats.has_focused_readonly_editor =
      (istate->has_focused_readonly_editor != 0) ? 1 : 0;
  host->stats.focused_editor_can_redo = (istate->focused_editor_can_redo != 0) ? 1 : 0;
  if (next_has_ed) {
    host->last_focused_editor_key_len = next_key_len;
    if (next_key_len > 0) {
      memcpy(host->last_focused_editor_key_utf16,
             istate->focused_key_utf16,
             (size_t)next_key_len * sizeof(uint16_t));
    }
    host->ime_marked_active = (istate->has_marked_text != 0) ? 1 : 0;
  } else {
    host->last_focused_editor_key_len = 0;
    host->ime_marked_active = 0;
  }

  int32_t blurred_editable_editor = (prev_has_ed && !next_has_ed) ? 1 : 0;
  int32_t same_editor_non_ime_end =
      (prev_has_ed && next_has_ed && !editor_switched &&
       istate->has_marked_text == 0 &&
       !host->in_os_ime_client_callback &&
       !host->in_ime_keydown_dispatch &&
       !is_direct_ime_event)
          ? 1
          : 0;
  if ((editor_switched || blurred_editable_editor || same_editor_non_ime_end) &&
      prev_ime_active) {
    host->ime_marked_active = next_has_ed ? ((istate->has_marked_text != 0) ? 1 : 0) : 0;
    if (!host->in_host_callback && host->view != nil && !host->in_ime_discard_marked_text) {
      NSTextInputContext *ctx = [host->view inputContext];
      if (ctx != nil) {
        host->in_ime_discard_marked_text = 1;
        [ctx discardMarkedText];
        host->in_ime_discard_marked_text = 0;
        host->stats.ime_editor_switch_discard_count += 1;
      }
    }
  }
}

static void macos_sync_focused_editor_and_blink(prism_macos_host_t *host) {
  if (host == NULL) {
    return;
  }
  if (host->session_closed || host->session_destroyed ||
      host->window_handle == PRISM_INVALID_WINDOW_HANDLE) {
    macos_reset_focused_editor_tracking(host);
    macos_sync_caret_blink_timer(host);
    return;
  }
  if (!host->in_host_callback) {
    prism_interaction_state_t istate;
    if (prism_bridge_window_query_interaction_state(host->window_handle, &istate) == PRISM_OK) {
      macos_sync_editor_focus_state(host, &istate, 0);
      macos_apply_interaction_state_focus_pullback(host, &istate);
    }
  }
  macos_sync_caret_blink_timer(host);
}

static void macos_check_smoke_exit(prism_macos_host_t *host) {
  if (host == NULL || !host->in_run_loop) {
    return;
  }
  if (host->window_close_requested || host->session_closed || host->session_destroyed) {
    macos_stop_run_loop_and_wake(host);
    return;
  }
  if (host->smoke_target_frames > 0) {
    int32_t frames_done = host->stats.commit_calls - host->run_loop_start_commit_calls;
    int32_t draws_done = host->stats.backing_draw_count - host->run_loop_start_backing_draws;
    int32_t blinks_done = host->stats.caret_blink_ticks - host->run_loop_start_blink_ticks;
    int32_t min_total_draws =
        (macos_smoke_expects_blink(host) && host->smoke_target_frames >= 3) ? 3 : 1;
    int blink_ok = (!macos_smoke_expects_blink(host) ||
                    (blinks_done >= 1 && draws_done >= 1 &&
                     host->stats.backing_draw_count >= min_total_draws));
    if (frames_done >= host->smoke_target_frames && blink_ok) {
      macos_stop_run_loop_and_wake(host);
    }
  }
}

static int32_t macos_tick_vsync_with_recovery(
    prism_macos_host_t *host,
    int32_t *out_rendered) {
  if (out_rendered != NULL) {
    *out_rendered = 0;
  }
  if (host == NULL || host->session_closed || host->session_destroyed ||
      host->window_handle == PRISM_INVALID_WINDOW_HANDLE) {
    return PRISM_ERR_INVALID_ARG;
  }
  if (host->stats.surface_recovery_halted) {
    host->needs_frame = 0;
    return (host->stats.last_surface_recovery_error != PRISM_OK)
               ? host->stats.last_surface_recovery_error
               : PRISM_ERR_MACOS_SURFACE_LOST;
  }
  int32_t rendered = 0;
  int32_t rc = prism_macos_host_tick_vsync(host, &rendered);
  if (rc == PRISM_OK) {
    if (rendered) {
      host->consecutive_surface_recovery_failures = 0;
      host->stats.last_surface_recovery_error = PRISM_OK;
    }
    if (out_rendered != NULL) {
      *out_rendered = rendered;
    }
    return PRISM_OK;
  }
  if (rc != PRISM_ERR_MACOS_SURFACE_LOST) {
    return rc;
  }

  /* Anti-recursion and consecutive failure cap guard (REQ-05, D-04). */
  if (host->in_surface_recovery ||
      host->consecutive_surface_recovery_failures >=
          kPrismMacosMaxConsecutiveSurfaceRecoveryFailures) {
    host->needs_frame = 0;
    host->stats.surface_recovery_halted = 1;
    host->stats.last_surface_recovery_error = rc;
    return rc;
  }

  host->in_surface_recovery = 1;
  host->stats.surface_auto_recovery_attempts += 1;
  int32_t rec_rc = prism_macos_host_recover_surface(host);
  host->in_surface_recovery = 0;

  if (rec_rc == PRISM_OK) {
    host->consecutive_surface_recovery_failures = 0;
    host->stats.surface_recovery_halted = 0;
    host->stats.last_surface_recovery_error = PRISM_OK;
    host->needs_frame = 0;
    host->stats.vsync_frames_rendered += 1;
    macos_refresh_active_timers(host);
    if (out_rendered != NULL) {
      *out_rendered = 1;
    }
    return PRISM_OK;
  }

  host->consecutive_surface_recovery_failures += 1;
  host->stats.surface_auto_recovery_failures += 1;
  host->stats.last_surface_recovery_error = rec_rc;
  host->needs_frame = 0;
  if (host->consecutive_surface_recovery_failures >=
      kPrismMacosMaxConsecutiveSurfaceRecoveryFailures) {
    host->stats.surface_recovery_halted = 1;
  }
  return rec_rc;
}

static void macos_run_loop_vsync_step(prism_macos_host_t *host) {
  if (host == NULL || host->session_closed || host->session_destroyed) {
    if (host != NULL && host->in_run_loop) {
      macos_stop_run_loop_and_wake(host);
    }
    return;
  }
  if (host->window_close_requested) {
    if (host->in_run_loop) {
      macos_stop_run_loop_and_wake(host);
    }
    return;
  }
  if (host->in_run_loop && host->smoke_target_frames > 0 && !macos_smoke_expects_blink(host) &&
      !host->stats.surface_recovery_halted) {
    int32_t frames_done = host->stats.commit_calls - host->run_loop_start_commit_calls;
    if (frames_done < host->smoke_target_frames && !host->needs_frame) {
      host->needs_frame = 1;
    }
  }
  int32_t rendered = 0;
  (void)macos_tick_vsync_with_recovery(host, &rendered);
  macos_sync_vsync_driver(host);
  if (host->in_run_loop) {
    macos_check_smoke_exit(host);
  }
}

static int32_t macos_appearance_is_dark(NSAppearance *appearance) {
  if (appearance == nil) {
    return 0;
  }
  NSAppearanceName best = [appearance bestMatchFromAppearancesWithNames:@[
    NSAppearanceNameAqua,
    NSAppearanceNameDarkAqua
  ]];
  return (best != nil && [best isEqualToString:NSAppearanceNameDarkAqua]) ? 1 : 0;
}

static int32_t macos_detect_system_is_dark(const prism_macos_host_t *host) {
  /*
   * Query system/application effective appearance so per-window overrides
   * (`Light` / `Dark`) NEVER pollute `system_is_dark()`. In `SYSTEM` mode,
   * `[NSApp effectiveAppearance]` and `[host->view effectiveAppearance]` agree.
   */
  NSAppearance *sys_app = (NSApp != nil) ? [NSApp effectiveAppearance] : nil;
  if (sys_app != nil) {
    return macos_appearance_is_dark(sys_app);
  }
  if (host != NULL && host->appearance == PRISM_MACOS_APPEARANCE_SYSTEM &&
      host->view != nil) {
    return macos_appearance_is_dark([host->view effectiveAppearance]);
  }
  return 0;
}

static void macos_sync_system_appearance(prism_macos_host_t *host) {
  if (host == NULL || host->session_closed || host->session_destroyed ||
      host->window_handle == PRISM_INVALID_WINDOW_HANDLE ||
      host->in_host_callback > 0) {
    return;
  }
  int32_t is_dark = macos_detect_system_is_dark(host);
  if (host->has_sent_system_dark && host->last_sent_system_dark == is_dark) {
    return;
  }
  host->has_sent_system_dark = 1;
  host->last_sent_system_dark = is_dark;
  host->stats.system_appearance_is_dark = is_dark;
  host->stats.system_appearance_events_sent += 1;
  prism_host_event_t ev = prism_event_system_appearance_changed(is_dark);
  if (host->stats.commit_calls == 0) {
    (void)prism_bridge_window_dispatch_event_only(host->window_handle, &ev);
  } else {
    (void)macos_dispatch_input_event(host, &ev);
  }
}

static void macos_apply_appearance(
    prism_macos_host_t *host,
    prism_macos_appearance_t appearance) {
  if (host == NULL) {
    return;
  }
  host->appearance = appearance;
  host->stats.active_appearance = appearance;
  if (host->window == nil) {
    return;
  }
  if (appearance == PRISM_MACOS_APPEARANCE_LIGHT) {
    [host->window setAppearance:[NSAppearance appearanceNamed:NSAppearanceNameAqua]];
  } else if (appearance == PRISM_MACOS_APPEARANCE_DARK) {
    [host->window setAppearance:[NSAppearance appearanceNamed:NSAppearanceNameDarkAqua]];
  } else {
    [host->window setAppearance:nil];
    macos_sync_system_appearance(host);
  }
}

static void macos_apply_size_constraints(prism_macos_host_t *host) {
  if (host == NULL || host->window == nil) {
    return;
  }
  [host->window setContentMinSize:NSMakeSize(
      (CGFloat)host->min_logical_width, (CGFloat)host->min_logical_height)];
  [host->window setContentMaxSize:NSMakeSize(
      (CGFloat)host->max_logical_width, (CGFloat)host->max_logical_height)];
}

static int32_t macos_dispatch_input_event(
    prism_macos_host_t *host,
    const prism_host_event_t *event) {
  if (host == NULL || event == NULL) {
    return PRISM_ERR_INVALID_ARG;
  }
  if (host->vsync_coalescing &&
      event->tag != PRISM_EVENT_TAG_RESIZE &&
      event->tag != PRISM_EVENT_TAG_SURFACE_LOST &&
      event->tag != PRISM_EVENT_TAG_CLOSE) {
    return prism_macos_host_dispatch_event_only(host, event);
  }
  return prism_macos_host_dispatch_event(host, event);
}

static int32_t macos_handle_live_size_or_scale_change(
    prism_macos_host_t *host,
    double new_w,
    double new_h,
    double new_scale) {
  if (host == NULL || host->session_closed || host->session_destroyed ||
      host->window_handle == PRISM_INVALID_WINDOW_HANDLE) {
    return PRISM_ERR_STALE_WINDOW;
  }
  if (new_w <= 0.0 || new_h <= 0.0 || new_scale <= 0.0 ||
      !isfinite(new_w) || !isfinite(new_h) || !isfinite(new_scale)) {
    return PRISM_ERR_INVALID_ARG;
  }
  if (fabs(new_w - host->logical_width) <= 1e-6 &&
      fabs(new_h - host->logical_height) <= 1e-6 &&
      fabs(new_scale - host->scale_factor) <= 1e-6) {
    return PRISM_OK;
  }

  host->in_programmatic_resize = 1;
  int32_t brc = allocate_backing_surface(host, new_w, new_h, new_scale);
  if (brc != PRISM_OK) {
    host->in_programmatic_resize = 0;
    host->last_ns_event_rc = brc;
    return brc;
  }

  /* Live Resize & DPI changes always redraw & present synchronously (clearing pending needs_frame). */
  host->needs_frame = 0;
  (void)macos_sync_clock_now(host);
  prism_host_event_t ev = prism_event_resize(new_w, new_h, new_scale);
  int32_t rc = prism_bridge_window_dispatch_event(host->window_handle, &ev);
  if (rc == PRISM_OK && !host->defer_frame_commit) {
    rc = prism_macos_host_commit_pending_frame(host);
  }
  if (rc == PRISM_OK) {
    host->stats.live_resize_sync_frames += 1;
    prism_macos_a11y_flush_notifications(host->a11y);
    prism_macos_menu_flush(host->menu);
    macos_sync_focused_editor_and_blink(host);
    macos_refresh_active_timers(host);
    macos_sync_vsync_driver(host);
  }
  macos_sync_child_popup_frames(host);
  if (rc == PRISM_OK && !host->defer_frame_commit) {
    macos_drain_deferred_lifecycle(host);
  }
  host->in_programmatic_resize = 0;
  host->last_ns_event_rc = rc;
  return rc;
}

static void teardown_appkit_and_backing(prism_macos_host_t *host) {
  if (host == NULL) {
    return;
  }
  macos_invalidate_run_loop_timers(host, 1);
  macos_discard_deferred_lifecycle_queue(host);
  macos_teardown_child_popups(host);
  prism_macos_video_teardown(host->video);
  if (host->first_responder_observer != nil) {
    if (host->window != nil) {
      [host->window removeObserver:host->first_responder_observer
                        forKeyPath:@"firstResponder"
                           context:kPrismFirstResponderKVOContext];
    }
    host->first_responder_observer.host = NULL;
    host->first_responder_observer = nil;
  }
  host->active_external_slot_id = 0;
  host->pending_focus_native_slot_id = 0;
  host->has_pending_deferred_key_equiv_sync = 0;
  host->in_focus_sync = 0;

  if (host->slot_records != nil) {
    for (PrismSlotRecord *rec in [host->slot_records allValues]) {
      if (rec.externalView != nil) {
        [rec.externalView removeFromSuperview];
        rec.externalView = nil;
      }
      if (rec.clipView != nil) {
        [rec.clipView removeFromSuperview];
        rec.clipView = nil;
      }
    }
    [host->slot_records removeAllObjects];
    host->slot_records = nil;
  }
  if (host->overlay_view != nil) {
    [host->overlay_view removePrismTrackingArea];
    host->overlay_view.host = NULL;
    host->overlay_view.metalLayer = nil;
    [host->overlay_view removeFromSuperview];
    host->overlay_view = nil;
  }
  if (host->overlay_mtl_layer != nil) {
    host->overlay_mtl_layer.device = nil;
    host->overlay_mtl_layer = nil;
  }
  host->stats.overlay_metal_layer_attached = 0;
  if (host->slot_container_view != nil) {
    host->slot_container_view.host = NULL;
    [host->slot_container_view removeFromSuperview];
    host->slot_container_view = nil;
  }
  prism_native_slot_tree_clear(&host->native_slot_tree);
  host->native_slots_dirty = 0;
  macos_free_overlay_backing(host);

  if (host->run_loop_driver != nil) {
    host->run_loop_driver.host = NULL;
    host->run_loop_driver = nil;
  }
  if (host->delegate != nil) {
    host->delegate.host = NULL;
  }
  if (host->view != nil) {
    [host->view removePrismTrackingArea];
    host->view.host = NULL;
    host->view.metalLayer = nil;
  }
  macos_clear_mouse_moved_dedup(host);
  host->has_last_pointer_logical = 0;
  if (host->mtl_layer != nil) {
    host->mtl_layer.device = nil;
    host->mtl_layer = nil;
  }
  host->mtl_command_queue = nil;
  if (host->mtl_present_texture != nil) {
    [host->mtl_present_texture setPurgeableState:MTLPurgeableStateEmpty];
    host->mtl_present_texture = nil;
  }
  free(host->bgra_pixels);
  host->bgra_pixels = NULL;
  host->bgra_bytes = 0;

  if (host->window != nil) {
    [host->window setDelegate:nil];
    [host->window setContentView:nil];
    [host->window close];
  }
  host->delegate = nil;
  host->view = nil;
  host->window = nil;
  host->current_ns_cursor = nil;
  host->was_preserving_external = 0;
  if (host->owns_isolated_pasteboard && host->pasteboard != nil) {
    [host->pasteboard releaseGlobally];
    host->owns_isolated_pasteboard = 0;
  }
  host->pasteboard = nil;
  if (host->mtl_texture != nil) {
    [host->mtl_texture setPurgeableState:MTLPurgeableStateEmpty];
    host->mtl_texture = nil;
  }
  host->mtl_device = nil;
  host->surface_valid = 0;

  if (host->backing_cg != NULL) {
    CGContextRelease(host->backing_cg);
    host->backing_cg = NULL;
  }
  if (host->color_space != NULL) {
    CGColorSpaceRelease(host->color_space);
    host->color_space = NULL;
  }
  free(host->backing_pixels);
  host->backing_pixels = NULL;
  host->backing_bytes = 0;
}

/* ---- Public C API ---- */

prism_macos_host_config_t prism_macos_host_default_config(int32_t app_kind) {
  prism_macos_host_config_t cfg;
  memset(&cfg, 0, sizeof(cfg));
  cfg.app_kind = app_kind;
  cfg.use_utf16_probe = 0;
  cfg.use_image_probe = 0;
  cfg.use_clock_probe = 0;
  cfg.use_sandwich_probe = 0;
  cfg.enable_split_overlay_plane = 0;
  cfg.enable_native_slots = 0;
  cfg.logical_width = 400.0;
  cfg.logical_height = 300.0;
  cfg.scale_factor = 1.0;
  cfg.requested_backend = PRISM_MACOS_BACKEND_AUTO;
  cfg.bg_r = 255;
  cfg.bg_g = 255;
  cfg.bg_b = 255;
  cfg.bg_a = 255;
  cfg.window_mode = PRISM_MACOS_WINDOW_MODE_HEADLESS;
  cfg.appearance = PRISM_MACOS_APPEARANCE_SYSTEM;
  cfg.vsync_coalescing = 0;
  cfg.title_utf8 = NULL;
  cfg.min_logical_width = 1.0;
  cfg.min_logical_height = 1.0;
  cfg.max_logical_width = 16384.0;
  cfg.max_logical_height = 16384.0;
  cfg.caret_blink_interval_ms = 0;
  cfg.enable_close_interception = 0;
  return cfg;
}

prism_macos_host_config_t prism_macos_host_onscreen_config(int32_t app_kind) {
  prism_macos_host_config_t cfg = prism_macos_host_default_config(app_kind);
  cfg.logical_width = 1024.0;
  cfg.logical_height = 680.0;
  cfg.scale_factor = 0.0; /* Auto-detect NSScreen backingScaleFactor in Onscreen mode */
  cfg.window_mode = PRISM_MACOS_WINDOW_MODE_ONSCREEN;
  cfg.appearance = PRISM_MACOS_APPEARANCE_SYSTEM;
  cfg.vsync_coalescing = 1;
  cfg.title_utf8 = "Prism";
  cfg.min_logical_width = 320.0;
  cfg.min_logical_height = 240.0;
  cfg.max_logical_width = 16384.0;
  cfg.max_logical_height = 16384.0;
  cfg.caret_blink_interval_ms = 530;
  return cfg;
}

void prism_macos_host_apply_initial_window_config(
    prism_macos_host_config_t *cfg,
    const prism_initial_window_config_t *init_cfg) {
  if (cfg == NULL || init_cfg == NULL || init_cfg->has_config == 0) {
    return;
  }
  if (isfinite(init_cfg->width) && init_cfg->width >= 64.0 && init_cfg->width <= 16384.0) {
    cfg->logical_width = init_cfg->width;
  }
  if (isfinite(init_cfg->height) && init_cfg->height >= 64.0 && init_cfg->height <= 16384.0) {
    cfg->logical_height = init_cfg->height;
  }
  if (isfinite(init_cfg->min_width) && init_cfg->min_width > 0.0 && init_cfg->min_width <= 16384.0) {
    cfg->min_logical_width = init_cfg->min_width;
  }
  if (isfinite(init_cfg->min_height) && init_cfg->min_height > 0.0 && init_cfg->min_height <= 16384.0) {
    cfg->min_logical_height = init_cfg->min_height;
  }
  if (isfinite(init_cfg->max_width) && init_cfg->max_width > 0.0 && init_cfg->max_width <= 16384.0) {
    cfg->max_logical_width = init_cfg->max_width;
  }
  if (isfinite(init_cfg->max_height) && init_cfg->max_height > 0.0 && init_cfg->max_height <= 16384.0) {
    cfg->max_logical_height = init_cfg->max_height;
  }
  if (init_cfg->appearance == PRISM_WINDOW_APPEARANCE_LIGHT) {
    cfg->appearance = PRISM_MACOS_APPEARANCE_LIGHT;
  } else if (init_cfg->appearance == PRISM_WINDOW_APPEARANCE_DARK) {
    cfg->appearance = PRISM_MACOS_APPEARANCE_DARK;
  } else if (init_cfg->appearance == PRISM_WINDOW_APPEARANCE_SYSTEM) {
    cfg->appearance = PRISM_MACOS_APPEARANCE_SYSTEM;
  }
  cfg->vsync_coalescing = (init_cfg->vsync_coalescing != 0) ? 1 : 0;
  if (init_cfg->caret_blink_ms >= 0 && init_cfg->caret_blink_ms <= 60000) {
    cfg->caret_blink_interval_ms = init_cfg->caret_blink_ms;
  }
  if (init_cfg->title_utf8_len > 0 && init_cfg->title_utf8[0] != '\0') {
    cfg->title_utf8 = init_cfg->title_utf8;
  }
}

int32_t prism_macos_host_set_clock_override_ms(
    prism_macos_host_t *host,
    int32_t enabled,
    int64_t now_ms) {
  if (host == NULL) {
    return PRISM_ERR_INVALID_ARG;
  }
  if (enabled != 0 && now_ms < 0) {
    return PRISM_ERR_INVALID_ARG;
  }
  host->use_clock_override = (enabled != 0) ? 1 : 0;
  host->clock_override_ms = (enabled != 0) ? now_ms : 0;
  return PRISM_OK;
}

static void sanitize_macos_constraints(
    double min_w,
    double min_h,
    double max_w,
    double max_h,
    double *out_min_w,
    double *out_min_h,
    double *out_max_w,
    double *out_max_h) {
  double cw_min = (isfinite(min_w) && min_w > 0.0) ? min_w : 1.0;
  double ch_min = (isfinite(min_h) && min_h > 0.0) ? min_h : 1.0;
  double cw_max = (isfinite(max_w) && max_w > 0.0) ? max_w : 16384.0;
  double ch_max = (isfinite(max_h) && max_h > 0.0) ? max_h : 16384.0;
  if (cw_max < cw_min) cw_max = cw_min;
  if (ch_max < ch_min) ch_max = ch_min;
  *out_min_w = cw_min;
  *out_min_h = ch_min;
  *out_max_w = cw_max;
  *out_max_h = ch_max;
}

static void ensure_ns_app_regular_primed(void) {
  static int32_t g_nsapp_regular_menubar_primed = 0;
  if ([NSApp activationPolicy] != NSApplicationActivationPolicyRegular) {
    [NSApp setActivationPolicy:NSApplicationActivationPolicyRegular];
  }
  if ([NSApp isHidden]) {
    [NSApp unhideWithoutActivation];
  }
  if (g_nsapp_regular_menubar_primed) {
    return;
  }
  g_nsapp_regular_menubar_primed = 1;
  /*
   * Prime AppKit's one-time NSApp `-run` menu-bar bootstrap with a plain system
   * NSMenu BEFORE any per-window PrismMacosMenu attaches to NSApp.mainMenu, so
   * AppKit's process-global menu-bar cache never retains a PrismMacosMenu past
   * window teardown.
   */
  @autoreleasepool {
    NSMenu *saved_menu = [NSApp mainMenu];
    NSMenu *boot_menu = [[NSMenu alloc] initWithTitle:@"MainMenu"];
    NSArray<NSString *> *boot_titles = @[ @"Prism", @"File", @"Edit", @"View", @"Window", @"Help" ];
    for (NSString *t in boot_titles) {
      NSMenuItem *item = [[NSMenuItem alloc] initWithTitle:t action:nil keyEquivalent:@""];
      [item setSubmenu:[[NSMenu alloc] initWithTitle:t]];
      [boot_menu addItem:item];
    }
    [NSApp setMainMenu:boot_menu];
    dispatch_async(dispatch_get_main_queue(), ^{
      [NSApp stop:nil];
      NSEvent *wake = [NSEvent otherEventWithType:NSEventTypeApplicationDefined
                                         location:NSZeroPoint
                                    modifierFlags:0
                                        timestamp:0.0
                                     windowNumber:0
                                          context:nil
                                          subtype:0
                                            data1:0
                                            data2:0];
      if (wake != nil) {
        [NSApp postEvent:wake atStart:YES];
      }
    });
    [NSApp run];
    [NSApp setMainMenu:saved_menu];
  }
}

prism_macos_host_t *prism_macos_host_create(const prism_macos_host_config_t *config) {
  if (config == NULL) {
    return NULL;
  }
  @autoreleasepool {
    int is_onscreen = (config->window_mode == PRISM_MACOS_WINDOW_MODE_ONSCREEN) ? 1 : 0;
    ensure_ns_app_initialized(is_onscreen);
    prism_bridge_runtime_init();

    if (is_onscreen) {
      ensure_ns_app_regular_primed();
    }

    double init_w = config->logical_width;
    double init_h = config->logical_height;
    double init_scale = config->scale_factor;
    int has_explicit_scale = (isfinite(init_scale) && init_scale > 0.0) ? 1 : 0;
    if (is_onscreen && !has_explicit_scale) {
      NSScreen *screen = [NSScreen mainScreen];
      double native_scale = (screen != nil) ? (double)[screen backingScaleFactor] : 1.0;
      init_scale = (isfinite(native_scale) && native_scale > 0.0) ? native_scale : 1.0;
    }

    double min_w = 1.0;
    double min_h = 1.0;
    double max_w = 16384.0;
    double max_h = 16384.0;
    sanitize_macos_constraints(
        config->min_logical_width,
        config->min_logical_height,
        config->max_logical_width,
        config->max_logical_height,
        &min_w,
        &min_h,
        &max_w,
        &max_h);
    if (is_onscreen && isfinite(init_w) && init_w > 0.0 && isfinite(init_h) && init_h > 0.0) {
      if (init_w < min_w) init_w = min_w;
      if (init_w > max_w) init_w = max_w;
      if (init_h < min_h) init_h = min_h;
      if (init_h > max_h) init_h = max_h;
    }

    prism_macos_host_t *host = (prism_macos_host_t *)calloc(1, sizeof(prism_macos_host_t));
    if (host == NULL) {
      return NULL;
    }

    host->window_handle = PRISM_INVALID_WINDOW_HANDLE;
    host->bg_r = config->bg_r;
    host->bg_g = config->bg_g;
    host->bg_b = config->bg_b;
    host->bg_a = config->bg_a;
    host->requested_backend = config->requested_backend;
    host->window_mode =
        is_onscreen ? PRISM_MACOS_WINDOW_MODE_ONSCREEN : PRISM_MACOS_WINDOW_MODE_HEADLESS;
    host->appearance = config->appearance;
    host->vsync_coalescing = (config->vsync_coalescing != 0) ? 1 : 0;
    host->min_logical_width = min_w;
    host->min_logical_height = min_h;
    host->max_logical_width = max_w;
    host->max_logical_height = max_h;
    host->caret_blink_interval_ms =
        (config->caret_blink_interval_ms > 0) ? config->caret_blink_interval_ms : 0;
    host->caret_blink_timer_interval_ms = 0;
    host->enable_close_interception = (config->enable_close_interception != 0) ? 1 : 0;
    host->stats.close_interception_enabled = host->enable_close_interception;
    host->window_has_focus = 1;
    macos_reset_focused_editor_tracking(host);
    host->clock_base_ns = clock_gettime_nsec_np(CLOCK_UPTIME_RAW);
    host->use_clock_override = 0;
    host->clock_override_ms = 0;
    host->last_synced_clock_ms = 0;
    host->has_active_timers = 0;
    prism_native_slot_tree_init(&host->native_slot_tree, NULL);

    if (prism_text_pool_init(
            &host->text_pool, 1, prism_macos_text_destroy_callback, &host->text_engine) != PRISM_OK) {
      free(host);
      return NULL;
    }
    prism_macos_text_engine_init(&host->text_engine, &host->text_pool);

    if (prism_image_pool_init(
            &host->image_pool, 1, macos_image_native_destroy, host) != PRISM_OK) {
      prism_text_pool_deinit(&host->text_pool);
      free(host);
      return NULL;
    }
    host->image_generation = 1;

    host->a11y = prism_macos_a11y_create(host);
    if (host->a11y == NULL) {
      prism_image_pool_deinit(&host->image_pool);
      prism_text_pool_deinit(&host->text_pool);
      free(host);
      return NULL;
    }

    host->menu = prism_macos_menu_create(host);
    if (host->menu == NULL) {
      prism_macos_a11y_destroy(host->a11y);
      host->a11y = NULL;
      prism_image_pool_deinit(&host->image_pool);
      prism_text_pool_deinit(&host->text_pool);
      free(host);
      return NULL;
    }

    host->video = prism_macos_video_create(host);
    if (host->video == NULL) {
      prism_macos_menu_destroy(host->menu);
      host->menu = NULL;
      prism_macos_a11y_destroy(host->a11y);
      host->a11y = NULL;
      prism_image_pool_deinit(&host->image_pool);
      prism_text_pool_deinit(&host->text_pool);
      free(host);
      return NULL;
    }

    if (allocate_backing_surface(host, init_w, init_h, init_scale) != PRISM_OK) {
      prism_macos_video_destroy(host->video);
      host->video = NULL;
      prism_macos_menu_destroy(host->menu);
      host->menu = NULL;
      prism_macos_a11y_destroy(host->a11y);
      host->a11y = NULL;
      prism_image_pool_deinit(&host->image_pool);
      prism_text_pool_deinit(&host->text_pool);
      free(host);
      return NULL;
    }

    /* Real NSWindow + delegate + flipped NSView (ARC-safe: releasedWhenClosed = NO). */
    NSRect content_rect = NSMakeRect(0.0, 0.0, (CGFloat)init_w, (CGFloat)init_h);
    NSWindowStyleMask style_mask =
        NSWindowStyleMaskTitled | NSWindowStyleMaskClosable | NSWindowStyleMaskResizable;
    if (is_onscreen) {
      style_mask |= NSWindowStyleMaskMiniaturizable;
    }
    PrismHostWindow *win = [[PrismHostWindow alloc]
        initWithContentRect:content_rect
                  styleMask:style_mask
                    backing:NSBackingStoreBuffered
                      defer:NO];
    /* Prevent ARC double-release SIGSEGV when [win close] executes. */
    [win setReleasedWhenClosed:NO];
    if (is_onscreen) {
      [win setCollectionBehavior:(win.collectionBehavior |
                                  NSWindowCollectionBehaviorFullScreenPrimary)];
    }
    NSString *title = (config->title_utf8 != NULL)
                          ? [NSString stringWithUTF8String:config->title_utf8]
                          : (is_onscreen ? @"Prism" : @"");
    if (title != nil) {
      [win setTitle:title];
    }
    if (!is_onscreen || has_explicit_scale) {
      win.hasOverrideBackingScale = YES;
      win.overrideBackingScaleFactor = (CGFloat)init_scale;
    } else {
      win.hasOverrideBackingScale = NO;
    }

    PrismWindowDelegate *del = [[PrismWindowDelegate alloc] init];
    del.host = host;

    PrismRunLoopDriver *driver = [[PrismRunLoopDriver alloc] init];
    driver.host = host;
    host->run_loop_driver = driver;

    PrismHostView *view = [[PrismHostView alloc] initWithFrame:content_rect];
    view.host = host;

    /* Attach CAMetalLayer in Onscreen + Metal mode; fall back to CALayer/drawRect: for CG. */
    if (is_onscreen && host->active_backend == PRISM_MACOS_BACKEND_METAL &&
        host->mtl_device != nil) {
      view.useMetalLayer = YES;
      [view setWantsLayer:YES];
      CAMetalLayer *ml = view.metalLayer;
      if (ml == nil && [[view layer] isKindOfClass:[CAMetalLayer class]]) {
        ml = (CAMetalLayer *)[view layer];
        view.metalLayer = ml;
      }
      if (ml != nil) {
        ml.device = host->mtl_device;
        ml.pixelFormat = MTLPixelFormatBGRA8Unorm;
        ml.framebufferOnly = NO;
        ml.contentsScale = (CGFloat)host->scale_factor;
        ml.drawableSize = CGSizeMake((CGFloat)host->phys_width, (CGFloat)host->phys_height);
        ml.presentsWithTransaction = NO;
        host->mtl_layer = ml;
        host->mtl_command_queue = [host->mtl_device newCommandQueue];
        host->stats.metal_layer_attached = (host->mtl_command_queue != nil) ? 1 : 0;
        if (host->mtl_command_queue == nil) {
          ml.device = nil;
          host->mtl_layer = nil;
          view.useMetalLayer = NO;
        }
      }
    }

    host->in_programmatic_resize = 1;
    [win setContentView:view];
    [win setDelegate:del];
    host->window = win;
    host->delegate = del;
    host->view = view;
    macos_apply_size_constraints(host);
    macos_apply_appearance(host, host->appearance);
    if (is_onscreen) {
      [win center];
      [win makeKeyAndOrderFront:nil];
      [win makeFirstResponder:view];
    } else {
      [win orderOut:nil];
    }
    host->in_programmatic_resize = 0;

    PrismFirstResponderObserver *fr_obs = [[PrismFirstResponderObserver alloc] init];
    fr_obs.host = host;
    [win addObserver:fr_obs
          forKeyPath:@"firstResponder"
             options:(NSKeyValueObservingOptionOld | NSKeyValueObservingOptionNew)
             context:kPrismFirstResponderKVOContext];
    host->first_responder_observer = fr_obs;

    if (config->use_isolated_pasteboard) {
      host->pasteboard = [NSPasteboard pasteboardWithUniqueName];
      host->owns_isolated_pasteboard = (host->pasteboard != nil) ? 1 : 0;
    } else {
      host->pasteboard = [NSPasteboard generalPasteboard];
      host->owns_isolated_pasteboard = 0;
    }
    host->stats.window_mode = host->window_mode;
    host->stats.vsync_coalescing_enabled = host->vsync_coalescing;
    host->stats.nswindow_created = (win != nil) ? 1 : 0;
    host->stats.nswindow_released_when_closed = (win != nil && [win isReleasedWhenClosed]) ? 1 : 0;
    host->stats.nswindow_style_has_miniaturizable =
        (win != nil && (([win styleMask] & NSWindowStyleMaskMiniaturizable) != 0)) ? 1 : 0;
    host->stats.nswindow_allows_fullscreen =
        (win != nil &&
         (([win collectionBehavior] & NSWindowCollectionBehaviorFullScreenPrimary) != 0))
            ? 1
            : 0;
    host->stats.nsview_is_flipped = (view != nil && [view isFlipped]) ? 1 : 0;
    host->stats.nsview_conforms_text_input_client =
        (view != nil && [view conformsToProtocol:@protocol(NSTextInputClient)]) ? 1 : 0;
    host->stats.nsview_conforms_dragging_destination =
        (view != nil && [view conformsToProtocol:@protocol(NSDraggingDestination)]) ? 1 : 0;
    host->stats.nsview_registered_drag_types_count =
        (view != nil) ? clamp_nsuint_to_i32([[view registeredDraggedTypes] count]) : 0;
    host->stats.captured_pointer_id = -1;
    host->stats.view_set_frame_size_count = 0;
    host->stats.delegate_did_resize_count = 0;
    host->stats.backing_properties_change_count = 0;
    macos_apply_cursor(host, PRISM_CURSOR_ARROW);
    host->stats.cursor_change_count = 0;

    /* Register per-window generational callbacks via shared multi-window router (D-04). */
    prism_window_callbacks_t cbs;
    memset(&cbs, 0, sizeof(cbs));
    cbs.user_data = host;
    cbs.measure_text = macos_window_measure_text;
    cbs.release_layout_text = macos_window_release_layout_text;
    cbs.on_frame_commit = macos_window_on_frame_commit;

    uint64_t handle = PRISM_INVALID_WINDOW_HANDLE;
    int32_t create_rc;
    if (config->use_utf16_probe) {
      create_rc = prism_bridge_window_create_utf16_probe(init_w, init_h, init_scale, &cbs, &handle);
    } else if (config->use_image_probe) {
      create_rc = prism_bridge_window_create_image_probe(init_w, init_h, init_scale, &cbs, &handle);
    } else if (config->use_clock_probe) {
      create_rc = prism_bridge_window_create_clock_probe_with_platform(
          init_w, init_h, init_scale, PRISM_PLATFORM_MACOS, &cbs, &handle);
    } else if (config->use_sandwich_probe) {
      create_rc = prism_bridge_window_create_sandwich_probe(init_w, init_h, init_scale, &cbs, &handle);
    } else if (config->app_kind == PRISM_APP_KIND_CUSTOM) {
      create_rc = prism_bridge_window_create_app_with_token(
          init_w, init_h, init_scale, PRISM_PLATFORM_MACOS, config->spawn_token, &cbs, &handle);
    } else {
      create_rc = prism_bridge_window_create_with_token(
          config->app_kind,
          init_w,
          init_h,
          init_scale,
          PRISM_PLATFORM_MACOS,
          config->spawn_token,
          &cbs,
          &handle);
    }
    if (create_rc != PRISM_OK || handle == PRISM_INVALID_WINDOW_HANDLE) {
      host->session_destroyed = 1;
      prism_macos_host_destroy(host, NULL, NULL);
      return NULL;
    }
    host->window_handle = handle;

    /* Configure macOS platform kind (Cmd primary shortcuts) and interaction callbacks (D-03, D-05). */
    (void)prism_bridge_window_set_platform(handle, PRISM_PLATFORM_MACOS);
    prism_window_interaction_callbacks_t icbs;
    memset(&icbs, 0, sizeof(icbs));
    icbs.user_data = host;
    icbs.caret_rect = macos_window_caret_rect;
    icbs.selection_rects = macos_window_selection_rects;
    icbs.hit_test_point = macos_window_hit_test_point;
    icbs.clipboard_write_utf16 = macos_window_clipboard_write_utf16;
    icbs.clipboard_read_utf16 = macos_window_clipboard_read_utf16;
    (void)prism_bridge_window_set_interaction_callbacks(handle, &icbs);

    prism_window_a11y_callbacks_t acbs;
    memset(&acbs, 0, sizeof(acbs));
    acbs.user_data = host;
    acbs.on_a11y_update = macos_window_on_a11y_update;
    (void)prism_bridge_window_set_a11y_callbacks(handle, &acbs);

    prism_window_shell_callbacks_t scbs;
    memset(&scbs, 0, sizeof(scbs));
    scbs.user_data = host;
    scbs.on_menu_update = macos_window_on_menu_update;
    (void)prism_bridge_window_set_shell_callbacks(handle, &scbs);

    prism_window_image_callbacks_t imgcbs;
    memset(&imgcbs, 0, sizeof(imgcbs));
    imgcbs.user_data = host;
    imgcbs.on_image_update = macos_window_on_image_update;
    (void)prism_bridge_window_set_image_callbacks(handle, &imgcbs);

    /* Single-authority deferred lifecycle registration for this window handle (D-03, B-02). */
    prism_window_lifecycle_callbacks_t lcbs;
    memset(&lcbs, 0, sizeof(lcbs));
    lcbs.user_data = host;
    lcbs.request_open_window = macos_window_request_open_window;
    lcbs.request_open_child_popup = macos_window_request_open_child_popup;
    lcbs.request_update_child_popup_frame = macos_window_request_update_child_popup_frame;
    lcbs.request_set_window_title = macos_window_request_set_window_title;
    lcbs.request_close_window = macos_window_request_close_window;
    lcbs.request_set_window_appearance = macos_window_request_set_window_appearance;
    lcbs.request_open_window_with_token = macos_window_request_open_window_with_token;
    lcbs.request_raise_window = macos_window_request_raise_window;
    lcbs.request_focus_native_slot = macos_window_request_focus_native_slot;
    (void)prism_bridge_window_set_lifecycle_callbacks(handle, &lcbs);

    if (config->enable_split_overlay_plane != 0) {
      if (prism_macos_host_set_split_overlay_plane(host, 1) != PRISM_OK) {
        prism_macos_host_destroy(host, NULL, NULL);
        return NULL;
      }
    } else if (config->enable_native_slots != 0) {
      if (macos_ensure_native_slot_layer(host) != PRISM_OK) {
        prism_macos_host_destroy(host, NULL, NULL);
        return NULL;
      }
    }

    macos_sync_focused_editor_and_blink(host);
    macos_refresh_active_timers(host);
    macos_sync_system_appearance(host);
    return host;
  }
}

void prism_macos_host_set_lifecycle_ext_callbacks(
    prism_macos_host_t *host,
    void *user_data,
    prism_macos_host_open_window_with_token_fn on_open_window_with_token,
    prism_macos_host_raise_window_fn on_raise_window) {
  if (host == NULL) {
    return;
  }
  host->lifecycle_ext_user_data = user_data;
  host->lifecycle_on_open_window_with_token = on_open_window_with_token;
  host->lifecycle_on_raise_window = on_raise_window;
}

int32_t prism_macos_host_raise_window(prism_macos_host_t *host) {
  if (host == NULL || host->session_closed || host->session_destroyed || host->window == nil) {
    return PRISM_ERR_INVALID_ARG;
  }
  @autoreleasepool {
    host->stats.raise_window_calls += 1;
    if (host->window_mode == PRISM_MACOS_WINDOW_MODE_ONSCREEN) {
      [host->window makeKeyAndOrderFront:nil];
      [host->window orderFrontRegardless];
    }
    return PRISM_OK;
  }
}

uint64_t prism_macos_host_get_window_handle(const prism_macos_host_t *host) {
  return (host != NULL) ? host->window_handle : PRISM_INVALID_WINDOW_HANDLE;
}

double prism_macos_host_get_scale_factor(const prism_macos_host_t *host) {
  return (host != NULL) ? host->scale_factor : 0.0;
}

void prism_macos_host_set_defer_commit(prism_macos_host_t *host, int32_t defer) {
  if (host != NULL) {
    host->defer_frame_commit = (defer != 0) ? 1 : 0;
  }
}

void prism_macos_host_set_async_gpu_flight(prism_macos_host_t *host, int32_t enabled) {
  if (host != NULL) {
    host->async_gpu_flight_mode = (enabled != 0) ? 1 : 0;
  }
}

int32_t prism_macos_host_commit_pending_frame(prism_macos_host_t *host) {
  if (host == NULL || host->window_handle == PRISM_INVALID_WINDOW_HANDLE) {
    return PRISM_ERR_INVALID_ARG;
  }
  if (!host->has_staged_commit || host->staged_commit_bytes == NULL) {
    return PRISM_ERR_NO_PENDING_COMMIT;
  }
  @autoreleasepool {
    int had_overlay =
        (host->has_staged_overlay_commit && host->staged_overlay_commit_bytes != NULL) ? 1 : 0;
    prism_frame_commit_view_t view;
    int32_t err_off = 0;
    int32_t dec_rc = prism_decode_frame_commit(
        host->staged_commit_bytes, host->staged_commit_len, &view, &err_off);
    int32_t frame_seq = host->staged_commit.frame_seq;
    prism_frame_commit_view_t ov_view;
    memset(&ov_view, 0, sizeof(ov_view));
    int32_t ov_frame_seq = had_overlay ? host->staged_overlay_commit.frame_seq : frame_seq;
    int32_t ov_dec_rc = PRISM_OK;
    if (had_overlay) {
      ov_dec_rc = prism_decode_frame_commit(
          host->staged_overlay_commit_bytes, host->staged_overlay_commit_len, &ov_view, &err_off);
      if (ov_dec_rc == PRISM_OK &&
          (ov_view.scene_acquired_count != 0 || ov_view.scene_retired_count != 0)) {
        ov_dec_rc = PRISM_ERR_INVALID_VALUE;
      }
    }
    if (dec_rc != PRISM_OK || ov_dec_rc != PRISM_OK) {
      if (dec_rc != PRISM_OK) host->stats.decode_errors += 1;
      if (ov_dec_rc != PRISM_OK) host->stats.overlay_decode_errors += 1;
      (void)prism_text_pool_cancel_candidate(&host->text_pool, &host->staged_commit);
      host->has_staged_commit = 0;
      macos_clear_staged_buffer(host);
      if (had_overlay) {
        (void)prism_text_pool_cancel_candidate(&host->text_pool, &host->staged_overlay_commit);
        host->has_staged_overlay_commit = 0;
        macos_clear_staged_overlay_buffer(host);
        host->stats.overlay_rejected_frames += 1;
      }
      (void)prism_bridge_window_reject_frame(host->window_handle, frame_seq);
      host->stats.rejected_frames += 1;
      return (dec_rc != PRISM_OK) ? dec_rc : ov_dec_rc;
    }

    /*
     * Pre-reserve async GPU flight queue slots BEFORE touching text_pool.scene_held
     * so pushing tickets after commit cannot fail and diverge from MoonBit baseline (DEF-02).
     */
    if (host->async_gpu_flight_mode) {
      int32_t res_rc = reserve_gpu_flight_slots(host, had_overlay ? 2U : 1U);
      if (res_rc != PRISM_OK) {
        (void)prism_text_pool_cancel_candidate(&host->text_pool, &host->staged_commit);
        host->has_staged_commit = 0;
        macos_clear_staged_buffer(host);
        if (had_overlay) {
          (void)prism_text_pool_cancel_candidate(&host->text_pool, &host->staged_overlay_commit);
          host->has_staged_overlay_commit = 0;
          macos_clear_staged_overlay_buffer(host);
          host->stats.overlay_rejected_frames += 1;
        }
        (void)prism_bridge_window_reject_frame(host->window_handle, frame_seq);
        host->stats.rejected_frames += 1;
        return res_rc;
      }
    }

    /*
     * Atomic dual-plane commit order (DEF-02):
     * Overlay commits carry empty scene_acquired/scene_retired, so rasterizing &
     * committing overlay FIRST leaves host->text_pool.scene_held and host->gpu_flights
     * strictly untouched at the prior confirmed baseline if overlay fails.
     */
    prism_gpu_flight_ticket_t ov_ticket;
    memset(&ov_ticket, 0, sizeof(ov_ticket));
    prism_gpu_flight_ticket_t *ov_ticket_ptr =
        (had_overlay && host->async_gpu_flight_mode) ? &ov_ticket : NULL;

    if (had_overlay) {
      int32_t ov_commit_rc = prism_text_pool_commit_candidate_async(
          &host->text_pool,
          &host->staged_overlay_commit,
          &ov_view,
          macos_pool_overlay_rasterize_adapter,
          host,
          ov_ticket_ptr);
      host->has_staged_overlay_commit = 0;
      macos_clear_staged_overlay_buffer(host);

      if (ov_commit_rc != PRISM_OK) {
        if (ov_commit_rc == PRISM_ERR_MACOS_SURFACE_LOST) {
          host->stats.surface_loss_rejects += 1;
        } else {
          host->stats.overlay_raster_errors += 1;
        }
        (void)prism_text_pool_cancel_candidate(&host->text_pool, &host->staged_commit);
        host->has_staged_commit = 0;
        macos_clear_staged_buffer(host);
        (void)prism_bridge_window_reject_overlay_frame(host->window_handle, ov_frame_seq);
        host->stats.overlay_rejected_frames += 1;
        host->stats.rejected_frames += 1;
        return ov_commit_rc;
      }
    }

    prism_gpu_flight_ticket_t ticket;
    memset(&ticket, 0, sizeof(ticket));
    prism_gpu_flight_ticket_t *ticket_ptr = host->async_gpu_flight_mode ? &ticket : NULL;

    int32_t commit_rc = prism_text_pool_commit_candidate_async(
        &host->text_pool,
        &host->staged_commit,
        &view,
        macos_pool_rasterize_adapter,
        host,
        ticket_ptr);
    host->has_staged_commit = 0;
    macos_clear_staged_buffer(host);

    if (commit_rc != PRISM_OK) {
      if (commit_rc == PRISM_ERR_MACOS_SURFACE_LOST) {
        host->stats.surface_loss_rejects += 1;
      } else {
        host->stats.raster_errors += 1;
      }
      if (ov_ticket_ptr != NULL) {
        (void)prism_text_pool_finish_gpu_flight(&host->text_pool, &ov_ticket);
      }
      if (had_overlay) {
        host->stats.overlay_rejected_frames += 1;
      }
      /* Rollback preserved scene_held & gpu_flights at baseline; reject so MoonBit resyncs. */
      (void)prism_bridge_window_reject_frame(host->window_handle, frame_seq);
      host->stats.rejected_frames += 1;
      return commit_rc;
    }

    if (ticket_ptr != NULL) {
      (void)push_gpu_flight_ticket(host, &ticket);
    }
    if (ov_ticket_ptr != NULL) {
      (void)push_gpu_flight_ticket(host, &ov_ticket);
    }

    macos_apply_cursor(host, view.cursor_kind);

    if (host->session_closed || host->session_destroyed) {
      return PRISM_OK;
    }
    int32_t ack_rc = prism_bridge_window_ack_frame(host->window_handle, frame_seq);
    if (ack_rc == PRISM_ERR_REENTRANCY) {
      host->stats.reentrancy_errors += 1;
    }
    if (ack_rc == PRISM_OK && had_overlay) {
      ack_rc = prism_bridge_window_ack_overlay_frame(host->window_handle, ov_frame_seq);
      if (ack_rc == PRISM_ERR_REENTRANCY) {
        host->stats.reentrancy_errors += 1;
      }
    }
    if (ack_rc == PRISM_OK) {
      macos_sync_native_slots_post_frame(host);
      macos_drain_deferred_lifecycle(host);
      if (host->defer_frame_commit && host->has_pending_deferred_key_equiv_sync) {
        macos_sync_focused_editor_and_blink(host);
        host->has_pending_deferred_key_equiv_sync = 0;
        host->stats.deferred_key_equiv_sync_drained_count += 1;
      }
    }
    return ack_rc;
  }
}

int32_t prism_macos_host_reject_pending_frame(prism_macos_host_t *host) {
  if (host == NULL || host->window_handle == PRISM_INVALID_WINDOW_HANDLE) {
    return PRISM_ERR_INVALID_ARG;
  }
  if (!host->has_staged_commit) {
    return PRISM_ERR_NO_PENDING_COMMIT;
  }
  int32_t frame_seq = host->staged_commit.frame_seq;
  int32_t cancel_rc = prism_text_pool_cancel_candidate(&host->text_pool, &host->staged_commit);
  host->has_staged_commit = 0;
  macos_clear_staged_buffer(host);
  int had_overlay = host->has_staged_overlay_commit;
  if (had_overlay) {
    int32_t ov_cancel_rc =
        prism_text_pool_cancel_candidate(&host->text_pool, &host->staged_overlay_commit);
    host->has_staged_overlay_commit = 0;
    macos_clear_staged_overlay_buffer(host);
    if (cancel_rc == PRISM_OK) {
      cancel_rc = ov_cancel_rc;
    }
  }
  int32_t rej_rc = prism_bridge_window_reject_frame(host->window_handle, frame_seq);
  if (rej_rc == PRISM_OK) {
    host->stats.rejected_frames += 1;
    if (had_overlay) {
      host->stats.overlay_rejected_frames += 1;
    }
  }
  return (rej_rc != PRISM_OK) ? rej_rc : cancel_rc;
}

int32_t prism_macos_host_finish_gpu_flights(prism_macos_host_t *host) {
  if (host == NULL) {
    return PRISM_ERR_INVALID_ARG;
  }
  int32_t first_err = PRISM_OK;
  for (size_t i = 0; i < host->gpu_flight_count; i++) {
    int32_t rc = prism_text_pool_finish_gpu_flight(&host->text_pool, &host->gpu_flights[i]);
    if (rc != PRISM_OK && first_err == PRISM_OK) {
      first_err = rc;
    }
  }
  host->gpu_flight_count = 0;
  return first_err;
}

int32_t prism_macos_host_inject_surface_loss(prism_macos_host_t *host) {
  if (host == NULL) {
    return PRISM_ERR_INVALID_ARG;
  }
  @autoreleasepool {
    if (host->mtl_texture != nil) {
      [host->mtl_texture setPurgeableState:MTLPurgeableStateEmpty];
      host->mtl_texture = nil;
    }
    if (host->mtl_present_texture != nil) {
      [host->mtl_present_texture setPurgeableState:MTLPurgeableStateEmpty];
      host->mtl_present_texture = nil;
    }
    free(host->bgra_pixels);
    host->bgra_pixels = NULL;
    host->bgra_bytes = 0;
    if (host->backing_cg != NULL) {
      CGContextRelease(host->backing_cg);
      host->backing_cg = NULL;
    }
    free(host->backing_pixels);
    host->backing_pixels = NULL;
    host->backing_bytes = 0;
    macos_free_overlay_backing(host);
    host->surface_valid = 0;
    host->stats.surface_loss_count += 1;
    return PRISM_OK;
  }
}

int32_t prism_macos_host_recover_surface(prism_macos_host_t *host) {
  if (host == NULL || host->window_handle == PRISM_INVALID_WINDOW_HANDLE) {
    return PRISM_ERR_INVALID_ARG;
  }
  @autoreleasepool {
    /* Cancel any lingering unconfirmed staged commits on host side before recovery. */
    if (host->has_staged_commit) {
      (void)prism_text_pool_cancel_candidate(&host->text_pool, &host->staged_commit);
      host->has_staged_commit = 0;
      macos_clear_staged_buffer(host);
    }
    if (host->has_staged_overlay_commit) {
      (void)prism_text_pool_cancel_candidate(&host->text_pool, &host->staged_overlay_commit);
      host->has_staged_overlay_commit = 0;
      macos_clear_staged_overlay_buffer(host);
    }

    if (host->fail_surface_recovery_for_test) {
      return PRISM_ERR_MACOS_SURFACE_LOST;
    }

    int32_t sl_rc = prism_bridge_window_surface_lost(host->window_handle);
    if (sl_rc != PRISM_OK) {
      return sl_rc;
    }

    int32_t alloc_rc = allocate_backing_surface(
        host, host->logical_width, host->logical_height, host->scale_factor);
    if (alloc_rc != PRISM_OK) {
      return alloc_rc;
    }

    int32_t render_rc = prism_bridge_window_render_frame(host->window_handle);
    if (render_rc != PRISM_OK) {
      return render_rc;
    }

    int32_t commit_rc = prism_macos_host_commit_pending_frame(host);
    if (commit_rc != PRISM_OK) {
      return commit_rc;
    }

    prism_macos_a11y_flush_notifications(host->a11y);
    prism_macos_menu_flush(host->menu);
    host->consecutive_surface_recovery_failures = 0;
    host->stats.surface_recovery_halted = 0;
    host->stats.last_surface_recovery_error = PRISM_OK;
    host->stats.surface_recovery_count += 1;
    macos_sync_focused_editor_and_blink(host);
    return PRISM_OK;
  }
}

int32_t prism_macos_host_set_fail_surface_recovery_for_test(
    prism_macos_host_t *host,
    int32_t fail_enabled) {
  if (host == NULL) {
    return PRISM_ERR_INVALID_ARG;
  }
  host->fail_surface_recovery_for_test = (fail_enabled != 0) ? 1 : 0;
  return PRISM_OK;
}

int32_t prism_macos_host_set_disable_display_link_for_test(
    prism_macos_host_t *host,
    int32_t disabled) {
  if (host == NULL) {
    return PRISM_ERR_INVALID_ARG;
  }
  host->disable_display_link_for_test = (disabled != 0) ? 1 : 0;
  return PRISM_OK;
}

int32_t prism_macos_host_set_disable_keyboard_layout_for_test(
    prism_macos_host_t *host,
    int32_t disabled) {
  if (host == NULL) {
    return PRISM_ERR_INVALID_ARG;
  }
  host->disable_keyboard_layout_for_test = (disabled != 0) ? 1 : 0;
  return PRISM_OK;
}

int32_t prism_macos_host_set_fail_next_overlay_raster_for_test(
    prism_macos_host_t *host,
    int32_t fail_enabled) {
  if (host == NULL) {
    return PRISM_ERR_INVALID_ARG;
  }
  host->fail_next_overlay_raster_for_test = (fail_enabled != 0) ? 1 : 0;
  return PRISM_OK;
}

int32_t prism_macos_host_begin_live_resize(prism_macos_host_t *host) {
  if (host == NULL || host->window == nil) {
    return PRISM_ERR_INVALID_ARG;
  }
  @autoreleasepool {
    [[NSNotificationCenter defaultCenter]
        postNotificationName:NSWindowWillStartLiveResizeNotification
                      object:host->window];
    return PRISM_OK;
  }
}

int32_t prism_macos_host_live_resize_to(
    prism_macos_host_t *host,
    double logical_width,
    double logical_height) {
  if (host == NULL || host->window == nil) {
    return PRISM_ERR_INVALID_ARG;
  }
  if (logical_width <= 0.0 || logical_height <= 0.0 ||
      !isfinite(logical_width) || !isfinite(logical_height)) {
    return PRISM_ERR_INVALID_ARG;
  }
  @autoreleasepool {
    double cw = logical_width;
    double ch = logical_height;
    if (host->min_logical_width > 0.0 && cw < host->min_logical_width) cw = host->min_logical_width;
    if (host->max_logical_width > 0.0 && cw > host->max_logical_width) cw = host->max_logical_width;
    if (host->min_logical_height > 0.0 && ch < host->min_logical_height) ch = host->min_logical_height;
    if (host->max_logical_height > 0.0 && ch > host->max_logical_height) ch = host->max_logical_height;
    host->last_ns_event_rc = PRISM_OK;
    /* Intentionally NOT setting in_programmatic_resize so AppKit setFrameSize:/windowDidResize: runs live. */
    [host->window setContentSize:NSMakeSize((CGFloat)cw, (CGFloat)ch)];
    return host->last_ns_event_rc;
  }
}

int32_t prism_macos_host_end_live_resize(prism_macos_host_t *host) {
  if (host == NULL || host->window == nil) {
    return PRISM_ERR_INVALID_ARG;
  }
  @autoreleasepool {
    [[NSNotificationCenter defaultCenter]
        postNotificationName:NSWindowDidEndLiveResizeNotification
                      object:host->window];
    return PRISM_OK;
  }
}

int32_t prism_macos_host_trigger_backing_scale_change(
    prism_macos_host_t *host,
    double new_scale_factor) {
  if (host == NULL || host->window == nil) {
    return PRISM_ERR_INVALID_ARG;
  }
  if (new_scale_factor <= 0.0 || !isfinite(new_scale_factor)) {
    return PRISM_ERR_INVALID_ARG;
  }
  @autoreleasepool {
    CGFloat old_scale = [host->window backingScaleFactor];
    host->window.hasOverrideBackingScale = YES;
    host->window.overrideBackingScaleFactor = (CGFloat)new_scale_factor;
    host->last_ns_event_rc = PRISM_OK;
    NSDictionary *info = @{NSBackingPropertyOldScaleFactorKey : @(old_scale)};
    [[NSNotificationCenter defaultCenter]
        postNotificationName:NSWindowDidChangeBackingPropertiesNotification
                      object:host->window
                    userInfo:info];
    return host->last_ns_event_rc;
  }
}

int32_t prism_macos_host_render_frame(prism_macos_host_t *host) {
  if (host == NULL || host->window_handle == PRISM_INVALID_WINDOW_HANDLE) {
    return PRISM_ERR_INVALID_ARG;
  }
  @autoreleasepool {
    if (host->has_pending_deferred_key_equiv_sync &&
        !host->session_closed && !host->session_destroyed &&
        prism_bridge_window_is_alive(host->window_handle) == 0) {
      host->has_pending_deferred_key_equiv_sync = 0;
      host->needs_frame = 0;
      host->stats.deferred_key_equiv_sync_drained_count += 1;
      macos_finalize_closed_session(host);
      return PRISM_OK;
    }
    host->needs_frame = 0;
    int32_t had_deferred_key_sync = host->has_pending_deferred_key_equiv_sync;
    int32_t rc = prism_bridge_window_render_frame(host->window_handle);
    if (rc == PRISM_OK && !host->defer_frame_commit) {
      rc = prism_macos_host_commit_pending_frame(host);
    }
    if (rc == PRISM_OK) {
      prism_macos_a11y_flush_notifications(host->a11y);
      prism_macos_menu_flush(host->menu);
      macos_sync_focused_editor_and_blink(host);
      if (!host->defer_frame_commit) {
        macos_sync_native_slots_post_frame(host);
        macos_drain_deferred_lifecycle(host);
        if (had_deferred_key_sync) {
          host->has_pending_deferred_key_equiv_sync = 0;
          host->stats.deferred_key_equiv_sync_drained_count += 1;
        }
      }
      macos_refresh_active_timers(host);
      macos_sync_vsync_driver(host);
    }
    return rc;
  }
}

int32_t prism_macos_host_dispatch_event(
    prism_macos_host_t *host,
    const prism_host_event_t *event) {
  if (host == NULL || event == NULL || host->window_handle == PRISM_INVALID_WINDOW_HANDLE) {
    return PRISM_ERR_INVALID_ARG;
  }
  @autoreleasepool {
    if (event->tag == PRISM_EVENT_TAG_RESIZE && !host->session_closed && !host->session_destroyed) {
      if (event->f0 > 0.0 && event->f1 > 0.0 && event->f2 > 0.0 &&
          isfinite(event->f0) && isfinite(event->f1) && isfinite(event->f2)) {
        host->in_programmatic_resize = 1;
        int32_t brc = allocate_backing_surface(host, event->f0, event->f1, event->f2);
        if (brc != PRISM_OK) {
          host->in_programmatic_resize = 0;
          return brc;
        }
        if (host->window != nil) {
          host->window.hasOverrideBackingScale = YES;
          host->window.overrideBackingScaleFactor = (CGFloat)event->f2;
          [host->window setContentSize:NSMakeSize((CGFloat)event->f0, (CGFloat)event->f1)];
        }
        if (host->view != nil) {
          [host->view setFrame:NSMakeRect(0.0, 0.0, (CGFloat)event->f0, (CGFloat)event->f1)];
        }
        macos_sync_child_popup_frames(host);
        host->in_programmatic_resize = 0;
      }
    } else if (event->tag == PRISM_EVENT_TAG_SURFACE_LOST &&
               !host->session_closed && !host->session_destroyed &&
               !host->surface_valid) {
      int32_t brc = allocate_backing_surface(
          host, host->logical_width, host->logical_height, host->scale_factor);
      if (brc != PRISM_OK) {
        return brc;
      }
      host->consecutive_surface_recovery_failures = 0;
      host->stats.surface_recovery_halted = 0;
      host->stats.last_surface_recovery_error = PRISM_OK;
      host->stats.surface_recovery_count += 1;
    }

    /* REQ-04 Rule 1: Sync monotonic clock BEFORE dispatching any non-close input event. */
    macos_record_pointer_position_from_event(host, event);
    if (!host->session_closed && !host->session_destroyed &&
        event->tag != PRISM_EVENT_TAG_CLOSE) {
      (void)macos_sync_clock_now(host);
    }

    int32_t rc = prism_bridge_window_dispatch_event(host->window_handle, event);
    if (rc == PRISM_OK &&
        (event->tag == PRISM_EVENT_TAG_CLOSE ||
         (event->tag == PRISM_EVENT_TAG_CLOSE_REQUESTED &&
          prism_bridge_window_is_alive(host->window_handle) == 0))) {
      macos_finalize_closed_session(host);
      return PRISM_OK;
    }
    if (rc == PRISM_OK && !host->defer_frame_commit) {
      rc = prism_macos_host_commit_pending_frame(host);
    }
    if (rc == PRISM_OK && !host->session_closed && !host->session_destroyed) {
      prism_macos_a11y_flush_notifications(host->a11y);
      prism_macos_menu_flush(host->menu);
    }
    if (rc == PRISM_OK && !host->session_closed && !host->session_destroyed) {
      prism_interaction_state_t istate;
      if (prism_bridge_window_query_interaction_state(host->window_handle, &istate) == PRISM_OK) {
        if (event->tag == PRISM_EVENT_TAG_POINTER_DOWN ||
            event->tag == PRISM_EVENT_TAG_POINTER_UP ||
            event->tag == PRISM_EVENT_TAG_POINTER_CANCEL ||
            event->tag == PRISM_EVENT_TAG_POINTER_LEAVE_VIEWPORT) {
          host->stats.has_pointer_capture = istate.has_pointer_capture;
          host->stats.captured_pointer_id = istate.captured_pointer_id;
        }
        macos_sync_editor_focus_state(host, &istate, macos_is_ime_event_tag(event->tag));
        macos_apply_interaction_state_focus_pullback(host, &istate);
        macos_sync_caret_blink_timer(host);
      }
      macos_refresh_active_timers(host);
      macos_sync_vsync_driver(host);
      if (!host->defer_frame_commit) {
        macos_drain_deferred_lifecycle(host);
      }
    }
    return rc;
  }
}

int32_t prism_macos_host_dispatch_event_only(
    prism_macos_host_t *host,
    const prism_host_event_t *event) {
  if (host == NULL || event == NULL || host->window_handle == PRISM_INVALID_WINDOW_HANDLE) {
    return PRISM_ERR_INVALID_ARG;
  }
  @autoreleasepool {
    if (event->tag == PRISM_EVENT_TAG_CLOSE) {
      return prism_macos_host_dispatch_event(host, event);
    }
    /* REQ-04 Rule 1: Sync monotonic clock BEFORE dispatching any coalesced input event. */
    macos_record_pointer_position_from_event(host, event);
    if (!host->session_closed && !host->session_destroyed) {
      (void)macos_sync_clock_now(host);
    }
    int32_t rc = prism_bridge_window_dispatch_event_only(host->window_handle, event);
    if (rc == PRISM_OK &&
        event->tag == PRISM_EVENT_TAG_CLOSE_REQUESTED &&
        prism_bridge_window_is_alive(host->window_handle) == 0) {
      macos_finalize_closed_session(host);
      return PRISM_OK;
    }
    if (rc == PRISM_OK && !host->session_closed && !host->session_destroyed) {
      host->needs_frame = 1;
      host->stats.coalesced_input_events += 1;
      prism_interaction_state_t istate;
      if (prism_bridge_window_query_interaction_state(host->window_handle, &istate) == PRISM_OK) {
        if (event->tag == PRISM_EVENT_TAG_POINTER_DOWN ||
            event->tag == PRISM_EVENT_TAG_POINTER_UP ||
            event->tag == PRISM_EVENT_TAG_POINTER_CANCEL ||
            event->tag == PRISM_EVENT_TAG_POINTER_LEAVE_VIEWPORT) {
          host->stats.has_pointer_capture = istate.has_pointer_capture;
          host->stats.captured_pointer_id = istate.captured_pointer_id;
        }
        macos_sync_editor_focus_state(host, &istate, macos_is_ime_event_tag(event->tag));
        macos_apply_interaction_state_focus_pullback(host, &istate);
        macos_sync_caret_blink_timer(host);
      }
      macos_refresh_active_timers(host);
      macos_sync_vsync_driver(host);
      if (!host->defer_frame_commit) {
        macos_drain_deferred_lifecycle(host);
      }
    }
    return rc;
  }
}

int32_t prism_macos_host_set_title(prism_macos_host_t *host, const char *title_utf8) {
  if (host == NULL || title_utf8 == NULL || host->window == nil) {
    return PRISM_ERR_INVALID_ARG;
  }
  @autoreleasepool {
    NSString *title = [NSString stringWithUTF8String:title_utf8];
    if (title == nil) {
      return PRISM_ERR_INVALID_ARG;
    }
    [host->window setTitle:title];
    return PRISM_OK;
  }
}

int32_t prism_macos_host_get_title(
    const prism_macos_host_t *host,
    char *out_utf8,
    size_t out_cap) {
  if (host == NULL || host->window == nil || out_utf8 == NULL || out_cap == 0) {
    return PRISM_ERR_INVALID_ARG;
  }
  @autoreleasepool {
    NSString *title = [host->window title];
    const char *utf8 = (title != nil) ? [title UTF8String] : "";
    if (utf8 == NULL) {
      utf8 = "";
    }
    size_t len = strlen(utf8);
    if (len + 1 > out_cap) {
      return PRISM_ERR_BUFFER_TOO_SMALL;
    }
    memcpy(out_utf8, utf8, len + 1);
    return PRISM_OK;
  }
}

int32_t prism_macos_host_set_size_constraints(
    prism_macos_host_t *host,
    double min_logical_width,
    double min_logical_height,
    double max_logical_width,
    double max_logical_height) {
  if (host == NULL || host->window == nil) {
    return PRISM_ERR_INVALID_ARG;
  }
  if (!isfinite(min_logical_width) || !isfinite(min_logical_height) ||
      !isfinite(max_logical_width) || !isfinite(max_logical_height) ||
      min_logical_width <= 0.0 || min_logical_height <= 0.0 ||
      max_logical_width <= 0.0 || max_logical_height <= 0.0) {
    return PRISM_ERR_INVALID_ARG;
  }
  @autoreleasepool {
    sanitize_macos_constraints(
        min_logical_width,
        min_logical_height,
        max_logical_width,
        max_logical_height,
        &host->min_logical_width,
        &host->min_logical_height,
        &host->max_logical_width,
        &host->max_logical_height);
    macos_apply_size_constraints(host);
    return PRISM_OK;
  }
}

int32_t prism_macos_host_get_size_constraints(
    const prism_macos_host_t *host,
    double *out_min_w,
    double *out_min_h,
    double *out_max_w,
    double *out_max_h) {
  if (host == NULL) {
    return PRISM_ERR_INVALID_ARG;
  }
  if (out_min_w != NULL) *out_min_w = host->min_logical_width;
  if (out_min_h != NULL) *out_min_h = host->min_logical_height;
  if (out_max_w != NULL) *out_max_w = host->max_logical_width;
  if (out_max_h != NULL) *out_max_h = host->max_logical_height;
  return PRISM_OK;
}

int32_t prism_macos_host_set_appearance(
    prism_macos_host_t *host,
    prism_macos_appearance_t appearance) {
  if (host == NULL || host->window == nil) {
    return PRISM_ERR_INVALID_ARG;
  }
  if (appearance != PRISM_MACOS_APPEARANCE_SYSTEM &&
      appearance != PRISM_MACOS_APPEARANCE_LIGHT &&
      appearance != PRISM_MACOS_APPEARANCE_DARK) {
    return PRISM_ERR_INVALID_ARG;
  }
  @autoreleasepool {
    macos_apply_appearance(host, appearance);
    return PRISM_OK;
  }
}

int32_t prism_macos_host_trigger_effective_appearance_change_for_test(
    prism_macos_host_t *host) {
  if (host == NULL || host->view == nil) {
    return PRISM_ERR_INVALID_ARG;
  }
  @autoreleasepool {
    [host->view viewDidChangeEffectiveAppearance];
    return PRISM_OK;
  }
}

int32_t prism_macos_host_set_vsync_coalescing(
    prism_macos_host_t *host,
    int32_t enabled) {
  if (host == NULL) {
    return PRISM_ERR_INVALID_ARG;
  }
  host->vsync_coalescing = (enabled != 0) ? 1 : 0;
  host->stats.vsync_coalescing_enabled = host->vsync_coalescing;
  return PRISM_OK;
}

int32_t prism_macos_host_set_caret_blink_interval_ms(
    prism_macos_host_t *host,
    int32_t interval_ms) {
  if (host == NULL || interval_ms < 0) {
    return PRISM_ERR_INVALID_ARG;
  }
  @autoreleasepool {
    host->caret_blink_interval_ms = interval_ms;
    macos_sync_focused_editor_and_blink(host);
    return PRISM_OK;
  }
}

int32_t prism_macos_host_tick_vsync(
    prism_macos_host_t *host,
    int32_t *out_rendered) {
  if (out_rendered != NULL) {
    *out_rendered = 0;
  }
  if (host == NULL || host->session_closed || host->session_destroyed ||
      host->window_handle == PRISM_INVALID_WINDOW_HANDLE) {
    return PRISM_ERR_INVALID_ARG;
  }
  host->stats.vsync_ticks_fired += 1;
  if (host->has_pending_deferred_key_equiv_sync &&
      prism_bridge_window_is_alive(host->window_handle) == 0) {
    host->has_pending_deferred_key_equiv_sync = 0;
    host->needs_frame = 0;
    host->stats.deferred_key_equiv_sync_drained_count += 1;
    macos_finalize_closed_session(host);
    return PRISM_OK;
  }
  /* REQ-04 Rule 1: Advance monotonic clock first; skip render_frame_wire when unchanged & clean. */
  int32_t clk_rc = macos_sync_clock_now(host);
  if (clk_rc < 0) {
    return clk_rc;
  }
  if (clk_rc == 1) {
    host->needs_frame = 1;
  }
  macos_refresh_active_timers(host);
  if (!host->needs_frame && !host->has_pending_deferred_key_equiv_sync) {
    macos_sync_vsync_driver(host);
    host->stats.vsync_skipped_idle_ticks += 1;
    return PRISM_OK;
  }
  host->needs_frame = 0;
  int32_t rc = prism_macos_host_render_frame(host);
  if (rc == PRISM_OK) {
    host->stats.vsync_frames_rendered += 1;
    if (out_rendered != NULL) {
      *out_rendered = 1;
    }
  }
  return rc;
}

int32_t prism_macos_host_request_close(prism_macos_host_t *host) {
  if (host == NULL) {
    return PRISM_ERR_INVALID_ARG;
  }
  @autoreleasepool {
    host->window_close_requested = 1;
    host->stats.window_close_requested = 1;
    macos_invalidate_run_loop_timers(host, 1);
    if (host->in_run_loop) {
      macos_stop_run_loop_and_wake(host);
    }
    return PRISM_OK;
  }
}

int32_t prism_macos_host_run_loop(
    prism_macos_host_t *host,
    int32_t smoke_exit_after_frames,
    int32_t timeout_ms) {
  if (host == NULL || host->session_closed || host->session_destroyed ||
      host->window == nil || host->view == nil || host->run_loop_driver == nil) {
    return PRISM_ERR_INVALID_ARG;
  }
  if (smoke_exit_after_frames < 0 || timeout_ms < 0) {
    return PRISM_ERR_INVALID_ARG;
  }
  @autoreleasepool {
    if (host->in_run_loop || host->in_app_run_loop) {
      return PRISM_ERR_REENTRANCY;
    }
    host->in_run_loop = 1;
    host->run_loop_timed_out = 0;
    host->stats.run_loop_timed_out = 0;
    host->smoke_target_frames = smoke_exit_after_frames;
    host->run_loop_start_commit_calls = host->stats.commit_calls;
    host->run_loop_start_backing_draws = host->stats.backing_draw_count;
    host->run_loop_start_blink_ticks = host->stats.caret_blink_ticks;

    /* Ensure initial Frame 0 is rendered & presented upon entering RunLoop if none rendered yet. */
    if (host->stats.commit_calls == 0 || host->needs_frame) {
      host->needs_frame = 1;
      int32_t rendered = 0;
      int32_t rc = macos_tick_vsync_with_recovery(host, &rendered);
      if (rc != PRISM_OK) {
        host->in_run_loop = 0;
        host->smoke_target_frames = 0;
        return rc;
      }
    }

    if (host->window_mode == PRISM_MACOS_WINDOW_MODE_ONSCREEN && smoke_exit_after_frames == 0) {
      [host->window makeKeyAndOrderFront:nil];
#pragma clang diagnostic push
#pragma clang diagnostic ignored "-Wdeprecated-declarations"
      [NSApp activateIgnoringOtherApps:YES];
#pragma clang diagnostic pop
    }

    /*
     * Attach CADisplayLink (@available macOS 14.0+) in paused state and gate both
     * CADisplayLink and the 16ms fallback timer strictly on needs_frame / active timers
     * (REQ-04 Rule 1 + REQ-07 0Hz idle).
     */
    host->stats.display_link_available = 0;
#if defined(__MAC_14_0)
    if (@available(macOS 14.0, *)) {
      if (!host->disable_display_link_for_test &&
          [host->view respondsToSelector:@selector(displayLinkWithTarget:selector:)]) {
        CADisplayLink *dl = [host->view displayLinkWithTarget:host->run_loop_driver
                                                     selector:@selector(onDisplayLink:)];
        if (dl != nil) {
          dl.paused = YES;
          [dl addToRunLoop:[NSRunLoop mainRunLoop] forMode:NSRunLoopCommonModes];
          host->display_link = dl;
          host->stats.display_link_available = 1;
        }
      }
    }
#endif

    macos_sync_focused_editor_and_blink(host);
    macos_refresh_active_timers(host);
    macos_sync_vsync_driver(host);

    if (timeout_ms > 0) {
      NSTimer *to = [NSTimer timerWithTimeInterval:(NSTimeInterval)timeout_ms / 1000.0
                                            target:host->run_loop_driver
                                          selector:@selector(onSmokeTimeoutTimer:)
                                          userInfo:nil
                                           repeats:NO];
      if (to != nil) {
        [[NSRunLoop mainRunLoop] addTimer:to forMode:NSRunLoopCommonModes];
        host->smoke_timeout_timer = to;
      }
    }

    /* If smoke condition already satisfied (e.g., smoke_exit_after_frames == 1 & blink disabled), exit cleanly. */
    int already_done = 0;
    if (host->window_close_requested) {
      already_done = 1;
    } else if (smoke_exit_after_frames > 0) {
      int32_t frames_done = host->stats.commit_calls - host->run_loop_start_commit_calls;
      int32_t draws_done = host->stats.backing_draw_count - host->run_loop_start_backing_draws;
      int32_t blinks_done = host->stats.caret_blink_ticks - host->run_loop_start_blink_ticks;
      int32_t min_total_draws =
          (macos_smoke_expects_blink(host) && smoke_exit_after_frames >= 3) ? 3 : 1;
      int blink_ok = (!macos_smoke_expects_blink(host) ||
                      (blinks_done >= 1 && draws_done >= 1 &&
                       host->stats.backing_draw_count >= min_total_draws));
      if (frames_done >= smoke_exit_after_frames && blink_ok) {
        already_done = 1;
      }
    }

    if (!already_done) {
      [NSApp run];
    }

    macos_invalidate_run_loop_timers(host, 0);
    host->in_run_loop = 0;
    host->smoke_target_frames = 0;
    return PRISM_OK;
  }
}

int32_t prism_macos_host_capture_cg_fallback_draw_rect(
    prism_macos_host_t *host,
    uint8_t *out_rgba,
    size_t out_bytes) {
  if (host == NULL || host->view == nil || !host->surface_valid ||
      host->backing_cg == NULL || out_rgba == NULL ||
      host->phys_width <= 0 || host->phys_height <= 0) {
    return PRISM_ERR_INVALID_ARG;
  }
  size_t need = (size_t)host->phys_width * (size_t)host->phys_height * 4U;
  if (out_bytes < need) {
    return PRISM_ERR_BUFFER_TOO_SMALL;
  }
  @autoreleasepool {
    memset(out_rgba, 0, need);
    CGContextRef dst_cg = CGBitmapContextCreate(
        out_rgba,
        (size_t)host->phys_width,
        (size_t)host->phys_height,
        8,
        (size_t)host->phys_width * 4U,
        host->color_space,
        (CGBitmapInfo)(kCGImageAlphaPremultipliedLast | kCGBitmapByteOrder32Big));
    if (dst_cg == NULL) {
      return PRISM_ERR_OUT_OF_MEMORY;
    }
    /* Match AppKit's flipped NSView graphics context CTM (top-left origin, +Y down, scaled). */
    CGContextTranslateCTM(dst_cg, 0.0, (CGFloat)host->phys_height);
    CGContextScaleCTM(dst_cg, (CGFloat)host->scale_factor, -(CGFloat)host->scale_factor);
    NSGraphicsContext *gc = [NSGraphicsContext graphicsContextWithCGContext:dst_cg flipped:YES];
    if (gc == nil) {
      CGContextRelease(dst_cg);
      return PRISM_ERR_OUT_OF_MEMORY;
    }
    [NSGraphicsContext saveGraphicsState];
    [NSGraphicsContext setCurrentContext:gc];
    [host->view drawRect:[host->view bounds]];
    [gc flushGraphics];
    [NSGraphicsContext restoreGraphicsState];
    CGContextRelease(dst_cg);
    return PRISM_OK;
  }
}

static NSPoint window_point_from_logical(const prism_macos_host_t *host, double lx, double ly) {
  /* NSWindow content coordinates are bottom-left origin (+Y up). */
  return NSMakePoint((CGFloat)lx, (CGFloat)(host->logical_height - ly));
}

int32_t prism_macos_host_send_ns_mouse_move(
    prism_macos_host_t *host,
    double logical_x,
    double logical_y,
    int32_t modifiers) {
  if (host == NULL || host->view == nil || host->window == nil) {
    return PRISM_ERR_INVALID_ARG;
  }
  @autoreleasepool {
    NSEvent *ev = [NSEvent mouseEventWithType:NSEventTypeMouseMoved
                                     location:window_point_from_logical(host, logical_x, logical_y)
                                modifierFlags:ns_flags_from_modifiers(modifiers)
                                    timestamp:0.0
                                 windowNumber:[host->window windowNumber]
                                      context:nil
                                  eventNumber:0
                                   clickCount:0
                                     pressure:0.0];
    host->last_ns_event_rc = PRISM_ERR_INVALID_ARG;
    [host->view mouseMoved:ev];
    return host->last_ns_event_rc;
  }
}

static CGFloat discover_cg_screen_height(void) {
  CGEventRef probe = CGEventCreateScrollWheelEvent(NULL, kCGScrollEventUnitPixel, 2, 0, 0);
  if (probe == NULL) {
    return 0.0;
  }
  CGEventSetLocation(probe, CGPointMake(0.0, 0.0));
  NSEvent *ev = [NSEvent eventWithCGEvent:probe];
  CFRelease(probe);
  return (ev != nil) ? [ev locationInWindow].y : 0.0;
}

static CGEventFlags cg_flags_from_modifiers(int32_t modifiers) {
  CGEventFlags cg_flags = 0;
  if ((modifiers & PRISM_MODIFIER_SHIFT) != 0) cg_flags |= kCGEventFlagMaskShift;
  if ((modifiers & PRISM_MODIFIER_CTRL) != 0) cg_flags |= kCGEventFlagMaskControl;
  if ((modifiers & PRISM_MODIFIER_ALT) != 0) cg_flags |= kCGEventFlagMaskAlternate;
  if ((modifiers & PRISM_MODIFIER_META) != 0) cg_flags |= kCGEventFlagMaskCommand;
  return cg_flags;
}

static int is_other_mouse_button(int32_t button) {
  return (button == PRISM_MOUSE_BUTTON_MIDDLE ||
          button == PRISM_MOUSE_BUTTON_BACK ||
          button == PRISM_MOUSE_BUTTON_FORWARD);
}

static NSEvent *create_other_mouse_ns_event(
    prism_macos_host_t *host,
    CGEventType cg_type,
    double logical_x,
    double logical_y,
    int32_t button,
    int32_t click_count,
    int32_t modifiers) {
  int64_t btn_num = 2;
  if (button == PRISM_MOUSE_BUTTON_BACK) {
    btn_num = 3;
  } else if (button == PRISM_MOUSE_BUTTON_FORWARD) {
    btn_num = 4;
  }
  NSPoint win_pt = [host->view convertPoint:NSMakePoint((CGFloat)logical_x, (CGFloat)logical_y)
                                     toView:nil];
  NSRect screen_r =
      [host->window convertRectToScreen:NSMakeRect(win_pt.x, win_pt.y, 0.0, 0.0)];
  CGFloat cg_screen_h = discover_cg_screen_height();
  CGPoint cg_pt = CGPointMake(screen_r.origin.x, cg_screen_h - screen_r.origin.y);

  CGEventRef cg = CGEventCreateMouseEvent(NULL, cg_type, cg_pt, (CGMouseButton)btn_num);
  if (cg == NULL) {
    return nil;
  }
  CGEventSetIntegerValueField(cg, kCGMouseEventButtonNumber, btn_num);
  CGEventSetIntegerValueField(cg, kCGMouseEventClickState, (int64_t)(click_count > 0 ? click_count : 1));
  CGEventSetFlags(cg, cg_flags_from_modifiers(modifiers));
  NSEvent *ev = [NSEvent eventWithCGEvent:cg];
  CFRelease(cg);
  return ev;
}

int32_t prism_macos_host_send_ns_mouse_down(
    prism_macos_host_t *host,
    double logical_x,
    double logical_y,
    int32_t button,
    int32_t click_count,
    int32_t modifiers) {
  if (host == NULL || host->view == nil || host->window == nil ||
      !isfinite(logical_x) || !isfinite(logical_y)) {
    return PRISM_ERR_INVALID_ARG;
  }
  @autoreleasepool {
    if (is_other_mouse_button(button)) {
      NSEvent *ev = create_other_mouse_ns_event(
          host, kCGEventOtherMouseDown, logical_x, logical_y, button, click_count, modifiers);
      if (ev == nil) {
        return PRISM_ERR_OUT_OF_MEMORY;
      }
      host->last_ns_event_rc = PRISM_ERR_INVALID_ARG;
      [host->view otherMouseDown:ev];
      return host->last_ns_event_rc;
    }
    NSEventType etype = (button == PRISM_MOUSE_BUTTON_RIGHT) ? NSEventTypeRightMouseDown
                                                             : NSEventTypeLeftMouseDown;
    NSEvent *ev = [NSEvent mouseEventWithType:etype
                                     location:window_point_from_logical(host, logical_x, logical_y)
                                modifierFlags:ns_flags_from_modifiers(modifiers)
                                    timestamp:0.0
                                 windowNumber:[host->window windowNumber]
                                      context:nil
                                  eventNumber:0
                                   clickCount:(NSInteger)(click_count > 0 ? click_count : 1)
                                     pressure:1.0];
    host->last_ns_event_rc = PRISM_ERR_INVALID_ARG;
    if (button == PRISM_MOUSE_BUTTON_RIGHT) {
      [host->view rightMouseDown:ev];
    } else {
      [host->view mouseDown:ev];
    }
    return host->last_ns_event_rc;
  }
}

int32_t prism_macos_host_send_ns_mouse_up(
    prism_macos_host_t *host,
    double logical_x,
    double logical_y,
    int32_t button,
    int32_t click_count,
    int32_t modifiers) {
  if (host == NULL || host->view == nil || host->window == nil ||
      !isfinite(logical_x) || !isfinite(logical_y)) {
    return PRISM_ERR_INVALID_ARG;
  }
  @autoreleasepool {
    if (is_other_mouse_button(button)) {
      NSEvent *ev = create_other_mouse_ns_event(
          host, kCGEventOtherMouseUp, logical_x, logical_y, button, click_count, modifiers);
      if (ev == nil) {
        return PRISM_ERR_OUT_OF_MEMORY;
      }
      host->last_ns_event_rc = PRISM_ERR_INVALID_ARG;
      [host->view otherMouseUp:ev];
      return host->last_ns_event_rc;
    }
    NSEventType etype = (button == PRISM_MOUSE_BUTTON_RIGHT) ? NSEventTypeRightMouseUp
                                                             : NSEventTypeLeftMouseUp;
    NSEvent *ev = [NSEvent mouseEventWithType:etype
                                     location:window_point_from_logical(host, logical_x, logical_y)
                                modifierFlags:ns_flags_from_modifiers(modifiers)
                                    timestamp:0.0
                                 windowNumber:[host->window windowNumber]
                                      context:nil
                                  eventNumber:0
                                   clickCount:(NSInteger)(click_count > 0 ? click_count : 1)
                                     pressure:0.0];
    host->last_ns_event_rc = PRISM_ERR_INVALID_ARG;
    if (button == PRISM_MOUSE_BUTTON_RIGHT) {
      [host->view rightMouseUp:ev];
    } else {
      [host->view mouseUp:ev];
    }
    return host->last_ns_event_rc;
  }
}

int32_t prism_macos_host_send_ns_mouse_exit(prism_macos_host_t *host) {
  if (host == NULL || host->view == nil || host->window == nil) {
    return PRISM_ERR_INVALID_ARG;
  }
  @autoreleasepool {
    NSEvent *ev = [NSEvent enterExitEventWithType:NSEventTypeMouseExited
                                         location:NSMakePoint(-10.0, -10.0)
                                    modifierFlags:0
                                        timestamp:0.0
                                     windowNumber:[host->window windowNumber]
                                          context:nil
                                      eventNumber:0
                                   trackingNumber:0
                                         userData:NULL];
    host->last_ns_event_rc = PRISM_ERR_INVALID_ARG;
    [host->view mouseExited:ev];
    return host->last_ns_event_rc;
  }
}

int32_t prism_macos_host_send_ns_mouse_drag(
    prism_macos_host_t *host,
    double logical_x,
    double logical_y,
    int32_t button,
    int32_t modifiers) {
  if (host == NULL || host->view == nil || host->window == nil ||
      !isfinite(logical_x) || !isfinite(logical_y)) {
    return PRISM_ERR_INVALID_ARG;
  }
  @autoreleasepool {
    if (is_other_mouse_button(button)) {
      NSEvent *ev = create_other_mouse_ns_event(
          host, kCGEventOtherMouseDragged, logical_x, logical_y, button, 1, modifiers);
      if (ev == nil) {
        return PRISM_ERR_OUT_OF_MEMORY;
      }
      host->last_ns_event_rc = PRISM_ERR_INVALID_ARG;
      [host->view otherMouseDragged:ev];
      return host->last_ns_event_rc;
    }
    NSEventType etype = (button == PRISM_MOUSE_BUTTON_RIGHT) ? NSEventTypeRightMouseDragged
                                                             : NSEventTypeLeftMouseDragged;
    NSEvent *ev = [NSEvent mouseEventWithType:etype
                                     location:window_point_from_logical(host, logical_x, logical_y)
                                modifierFlags:ns_flags_from_modifiers(modifiers)
                                    timestamp:0.0
                                 windowNumber:[host->window windowNumber]
                                      context:nil
                                  eventNumber:0
                                   clickCount:1
                                     pressure:1.0];
    host->last_ns_event_rc = PRISM_ERR_INVALID_ARG;
    if (button == PRISM_MOUSE_BUTTON_RIGHT) {
      [host->view rightMouseDragged:ev];
    } else {
      [host->view mouseDragged:ev];
    }
    return host->last_ns_event_rc;
  }
}

int32_t prism_macos_host_send_ns_scroll_wheel(
    prism_macos_host_t *host,
    double logical_x,
    double logical_y,
    double delta_x,
    double delta_y,
    int32_t precise,
    int32_t modifiers) {
  if (host == NULL || host->view == nil || host->window == nil ||
      !isfinite(logical_x) || !isfinite(logical_y) ||
      !isfinite(delta_x) || !isfinite(delta_y)) {
    return PRISM_ERR_INVALID_ARG;
  }
  @autoreleasepool {
    /*
     * Build a genuine AppKit NSEventTypeScrollWheel backed by CGEventCreateScrollWheelEvent.
     * Caller passes top-down logical delta_x / delta_y (or raw line units when precise == 0);
     * negate to AppKit's scrollingDelta convention so PrismHostView::scrollWheel: performs
     * the real sign & precision conversion.
     */
    CGScrollEventUnit unit = (precise != 0) ? kCGScrollEventUnitPixel : kCGScrollEventUnitLine;
    int32_t cg_dy = (int32_t)llround(-delta_y);
    int32_t cg_dx = (int32_t)llround(-delta_x);
    CGEventRef cg = CGEventCreateScrollWheelEvent(NULL, unit, 2, cg_dy, cg_dx);
    if (cg == NULL) {
      return PRISM_ERR_OUT_OF_MEMORY;
    }
    /* Map flipped view logical (x, y) -> window bottom-left -> macOS screen -> CG top-left. */
    NSPoint win_pt = [host->view convertPoint:NSMakePoint((CGFloat)logical_x, (CGFloat)logical_y)
                                       toView:nil];
    NSRect screen_r = [host->window convertRectToScreen:NSMakeRect(win_pt.x, win_pt.y, 0.0, 0.0)];
    CGFloat cg_screen_h = discover_cg_screen_height();
    CGEventSetLocation(cg, CGPointMake(screen_r.origin.x, cg_screen_h - screen_r.origin.y));

    CGEventSetFlags(cg, cg_flags_from_modifiers(modifiers));

    NSEvent *ev = [NSEvent eventWithCGEvent:cg];
    CFRelease(cg);
    if (ev == nil) {
      return PRISM_ERR_OUT_OF_MEMORY;
    }
    host->last_ns_event_rc = PRISM_ERR_INVALID_ARG;
    [host->view scrollWheel:ev];
    return host->last_ns_event_rc;
  }
}

int32_t prism_macos_host_send_ns_key_down(
    prism_macos_host_t *host,
    uint16_t key_code,
    const uint16_t *chars_utf16,
    int32_t chars_len,
    const uint16_t *chars_ignoring_mods_utf16,
    int32_t chars_ignoring_mods_len,
    int32_t modifiers,
    int32_t is_repeat) {
  if (host == NULL || host->view == nil || host->window == nil ||
      chars_len < 0 || chars_ignoring_mods_len < 0 ||
      (chars_len > 0 && chars_utf16 == NULL) ||
      (chars_ignoring_mods_len > 0 && chars_ignoring_mods_utf16 == NULL)) {
    return PRISM_ERR_INVALID_ARG;
  }
  @autoreleasepool {
    NSString *chars = (chars_len > 0)
                          ? [[NSString alloc] initWithCharacters:(const unichar *)chars_utf16
                                                          length:(NSUInteger)chars_len]
                          : @"";
    NSString *chars_ign =
        (chars_ignoring_mods_len > 0)
            ? [[NSString alloc] initWithCharacters:(const unichar *)chars_ignoring_mods_utf16
                                            length:(NSUInteger)chars_ignoring_mods_len]
            : ((chars_ignoring_mods_utf16 != NULL) ? @"" : chars);
    NSEvent *ev = [NSEvent keyEventWithType:NSEventTypeKeyDown
                                   location:NSMakePoint(0.0, 0.0)
                              modifierFlags:ns_flags_from_modifiers(modifiers)
                                  timestamp:0.0
                               windowNumber:[host->window windowNumber]
                                    context:nil
                                 characters:chars
                charactersIgnoringModifiers:chars_ign
                                  isARepeat:(is_repeat != 0)
                                    keyCode:key_code];
    host->last_ns_event_rc = PRISM_ERR_INVALID_ARG;
    [host->view keyDown:ev];
    return host->last_ns_event_rc;
  }
}

int32_t prism_macos_host_send_ns_key_up(
    prism_macos_host_t *host,
    uint16_t key_code,
    const uint16_t *chars_utf16,
    int32_t chars_len,
    const uint16_t *chars_ignoring_mods_utf16,
    int32_t chars_ignoring_mods_len,
    int32_t modifiers) {
  if (host == NULL || host->view == nil || host->window == nil ||
      chars_len < 0 || chars_ignoring_mods_len < 0 ||
      (chars_len > 0 && chars_utf16 == NULL) ||
      (chars_ignoring_mods_len > 0 && chars_ignoring_mods_utf16 == NULL)) {
    return PRISM_ERR_INVALID_ARG;
  }
  @autoreleasepool {
    NSString *chars = (chars_len > 0)
                          ? [[NSString alloc] initWithCharacters:(const unichar *)chars_utf16
                                                          length:(NSUInteger)chars_len]
                          : @"";
    NSString *chars_ign =
        (chars_ignoring_mods_len > 0)
            ? [[NSString alloc] initWithCharacters:(const unichar *)chars_ignoring_mods_utf16
                                            length:(NSUInteger)chars_ignoring_mods_len]
            : ((chars_ignoring_mods_utf16 != NULL) ? @"" : chars);
    NSEvent *ev = [NSEvent keyEventWithType:NSEventTypeKeyUp
                                   location:NSMakePoint(0.0, 0.0)
                              modifierFlags:ns_flags_from_modifiers(modifiers)
                                  timestamp:0.0
                               windowNumber:[host->window windowNumber]
                                    context:nil
                                 characters:chars
                charactersIgnoringModifiers:chars_ign
                                  isARepeat:NO
                                    keyCode:key_code];
    host->last_ns_event_rc = PRISM_ERR_INVALID_ARG;
    [host->view keyUp:ev];
    return host->last_ns_event_rc;
  }
}

int32_t prism_macos_host_send_caret_blink_tick(prism_macos_host_t *host) {
  if (host == NULL) {
    return PRISM_ERR_INVALID_ARG;
  }
  prism_host_event_t ev = prism_event_caret_blink_tick();
  return prism_macos_host_dispatch_event(host, &ev);
}

int32_t prism_macos_host_send_workspace_action(
    prism_macos_host_t *host,
    int32_t action,
    int32_t arg0,
    int32_t arg1) {
  if (host == NULL) {
    return PRISM_ERR_INVALID_ARG;
  }
  prism_host_event_t ev = prism_event_workspace_action(action, arg0, arg1);
  return prism_macos_host_dispatch_event(host, &ev);
}

int32_t prism_macos_host_trigger_resign_key(prism_macos_host_t *host) {
  if (host == NULL || host->window == nil) {
    return PRISM_ERR_INVALID_ARG;
  }
  @autoreleasepool {
    host->last_ns_event_rc = PRISM_OK;
    [[NSNotificationCenter defaultCenter]
        postNotificationName:NSWindowDidResignKeyNotification
                      object:host->window];
    return host->last_ns_event_rc;
  }
}

int32_t prism_macos_host_trigger_become_key(prism_macos_host_t *host) {
  if (host == NULL || host->window == nil) {
    return PRISM_ERR_INVALID_ARG;
  }
  @autoreleasepool {
    host->last_ns_event_rc = PRISM_OK;
    [[NSNotificationCenter defaultCenter]
        postNotificationName:NSWindowDidBecomeKeyNotification
                      object:host->window];
    return host->last_ns_event_rc;
  }
}

int32_t prism_macos_host_ime_set_marked_text(
    prism_macos_host_t *host,
    const uint16_t *text_utf16,
    int32_t text_len,
    int32_t sub_sel_start,
    int32_t sub_sel_len,
    int32_t rep_start,
    int32_t rep_len) {
  if (host == NULL || host->view == nil || text_len < 0 ||
      (text_len > 0 && text_utf16 == NULL)) {
    return PRISM_ERR_INVALID_ARG;
  }
  @autoreleasepool {
    NSString *str = (text_len > 0)
                        ? [[NSString alloc] initWithCharacters:(const unichar *)text_utf16
                                                        length:(NSUInteger)text_len]
                        : @"";
    NSRange sel = NSMakeRange(
        (sub_sel_start >= 0) ? (NSUInteger)sub_sel_start : 0,
        (sub_sel_len >= 0) ? (NSUInteger)sub_sel_len : 0);
    NSRange rep = (rep_start < 0)
                      ? NSMakeRange(NSNotFound, 0)
                      : NSMakeRange((NSUInteger)rep_start, (rep_len >= 0) ? (NSUInteger)rep_len : 0);
    host->last_ns_event_rc = PRISM_ERR_INVALID_ARG;
    [host->view setMarkedText:str selectedRange:sel replacementRange:rep];
    return host->last_ns_event_rc;
  }
}

int32_t prism_macos_host_ime_insert_text(
    prism_macos_host_t *host,
    const uint16_t *text_utf16,
    int32_t text_len,
    int32_t rep_start,
    int32_t rep_len) {
  if (host == NULL || host->view == nil || text_len < 0 ||
      (text_len > 0 && text_utf16 == NULL)) {
    return PRISM_ERR_INVALID_ARG;
  }
  @autoreleasepool {
    NSString *str = (text_len > 0)
                        ? [[NSString alloc] initWithCharacters:(const unichar *)text_utf16
                                                        length:(NSUInteger)text_len]
                        : @"";
    NSRange rep = (rep_start < 0)
                      ? NSMakeRange(NSNotFound, 0)
                      : NSMakeRange((NSUInteger)rep_start, (rep_len >= 0) ? (NSUInteger)rep_len : 0);
    host->last_ns_event_rc = PRISM_ERR_INVALID_ARG;
    [host->view insertText:str replacementRange:rep];
    return host->last_ns_event_rc;
  }
}

int32_t prism_macos_host_ime_unmark_text(prism_macos_host_t *host) {
  if (host == NULL || host->view == nil) {
    return PRISM_ERR_INVALID_ARG;
  }
  @autoreleasepool {
    host->last_ns_event_rc = PRISM_ERR_INVALID_ARG;
    [host->view unmarkText];
    return host->last_ns_event_rc;
  }
}

int32_t prism_macos_host_ime_has_marked_text(const prism_macos_host_t *host) {
  if (host == NULL || host->view == nil) {
    return 0;
  }
  @autoreleasepool {
    return [host->view hasMarkedText] ? 1 : 0;
  }
}

int32_t prism_macos_host_ime_marked_range(
    const prism_macos_host_t *host,
    int32_t *out_location,
    int32_t *out_length) {
  if (out_location != NULL) *out_location = -1;
  if (out_length != NULL) *out_length = 0;
  if (host == NULL || host->view == nil) {
    return 0;
  }
  @autoreleasepool {
    NSRange r = [host->view markedRange];
    if (r.location == NSNotFound) {
      return 0;
    }
    if (out_location != NULL) *out_location = clamp_nsuint_to_i32(r.location);
    if (out_length != NULL) *out_length = clamp_nsuint_to_i32(r.length);
    return 1;
  }
}

int32_t prism_macos_host_ime_selected_range(
    const prism_macos_host_t *host,
    int32_t *out_location,
    int32_t *out_length) {
  if (out_location != NULL) *out_location = -1;
  if (out_length != NULL) *out_length = 0;
  if (host == NULL || host->view == nil) {
    return 0;
  }
  @autoreleasepool {
    NSRange r = [host->view selectedRange];
    if (r.location == NSNotFound) {
      return 0;
    }
    if (out_location != NULL) *out_location = clamp_nsuint_to_i32(r.location);
    if (out_length != NULL) *out_length = clamp_nsuint_to_i32(r.length);
    return 1;
  }
}

int32_t prism_macos_host_ime_attributed_substring(
    const prism_macos_host_t *host,
    int32_t start,
    int32_t len,
    int32_t *out_actual_start,
    int32_t *out_actual_len,
    uint16_t *out_utf16,
    int32_t out_cap,
    int32_t *out_utf16_len) {
  if (out_actual_start != NULL) *out_actual_start = -1;
  if (out_actual_len != NULL) *out_actual_len = 0;
  if (out_utf16_len != NULL) *out_utf16_len = 0;
  if (host == NULL || host->view == nil || out_cap < 0) {
    return PRISM_ERR_INVALID_ARG;
  }
  @autoreleasepool {
    NSRange proposed = (start < 0)
                           ? NSMakeRange(NSNotFound, 0)
                           : NSMakeRange((NSUInteger)start, (len >= 0) ? (NSUInteger)len : 0);
    NSRange actual = NSMakeRange(NSNotFound, 0);
    NSAttributedString *attr =
        [host->view attributedSubstringForProposedRange:proposed actualRange:&actual];
    if (attr == nil) {
      return PRISM_ERR_NOT_AVAILABLE;
    }
    if (out_actual_start != NULL) {
      *out_actual_start = (actual.location == NSNotFound) ? -1 : clamp_nsuint_to_i32(actual.location);
    }
    if (out_actual_len != NULL) {
      *out_actual_len = (actual.location == NSNotFound) ? 0 : clamp_nsuint_to_i32(actual.length);
    }
    NSString *s = [attr string];
    int32_t ulen = clamp_nsuint_to_i32([s length]);
    if (out_utf16_len != NULL) {
      *out_utf16_len = ulen;
    }
    if (ulen == 0) {
      return PRISM_OK;
    }
    if (out_utf16 == NULL || out_cap < ulen) {
      return PRISM_ERR_BUFFER_TOO_SMALL;
    }
    [s getCharacters:(unichar *)out_utf16 range:NSMakeRange(0, (NSUInteger)ulen)];
    return PRISM_OK;
  }
}

int32_t prism_macos_host_ime_first_rect_for_range(
    const prism_macos_host_t *host,
    int32_t start,
    int32_t len,
    int32_t *out_actual_start,
    int32_t *out_actual_len,
    prism_rect_t *out_screen_rect) {
  if (out_actual_start != NULL) *out_actual_start = -1;
  if (out_actual_len != NULL) *out_actual_len = 0;
  if (out_screen_rect != NULL) memset(out_screen_rect, 0, sizeof(*out_screen_rect));
  if (host == NULL || host->view == nil || out_screen_rect == NULL) {
    return PRISM_ERR_INVALID_ARG;
  }
  @autoreleasepool {
    NSRange proposed = (start < 0)
                           ? NSMakeRange(NSNotFound, 0)
                           : NSMakeRange((NSUInteger)start, (len >= 0) ? (NSUInteger)len : 0);
    NSRange actual = NSMakeRange(NSNotFound, 0);
    NSRect sr = [host->view firstRectForCharacterRange:proposed actualRange:&actual];
    if (actual.location == NSNotFound) {
      return PRISM_ERR_NOT_AVAILABLE;
    }
    if (out_actual_start != NULL) *out_actual_start = clamp_nsuint_to_i32(actual.location);
    if (out_actual_len != NULL) *out_actual_len = clamp_nsuint_to_i32(actual.length);
    out_screen_rect->x = (double)sr.origin.x;
    out_screen_rect->y = (double)sr.origin.y;
    out_screen_rect->width = (double)sr.size.width;
    out_screen_rect->height = (double)sr.size.height;
    return PRISM_OK;
  }
}

int32_t prism_macos_host_ime_character_index_for_screen_point(
    const prism_macos_host_t *host,
    double screen_x,
    double screen_y,
    int32_t *out_index) {
  if (out_index != NULL) *out_index = -1;
  if (host == NULL || host->view == nil || out_index == NULL ||
      !isfinite(screen_x) || !isfinite(screen_y)) {
    return PRISM_ERR_INVALID_ARG;
  }
  @autoreleasepool {
    NSUInteger idx =
        [host->view characterIndexForPoint:NSMakePoint((CGFloat)screen_x, (CGFloat)screen_y)];
    if (idx == NSNotFound) {
      return PRISM_ERR_NOT_AVAILABLE;
    }
    *out_index = clamp_nsuint_to_i32(idx);
    return PRISM_OK;
  }
}

int32_t prism_macos_host_set_window_origin(
    prism_macos_host_t *host,
    double screen_x,
    double screen_y) {
  if (host == NULL || host->window == nil || !isfinite(screen_x) || !isfinite(screen_y)) {
    return PRISM_ERR_INVALID_ARG;
  }
  @autoreleasepool {
    host->in_programmatic_resize = 1;
    [host->window setFrameOrigin:NSMakePoint((CGFloat)screen_x, (CGFloat)screen_y)];
    macos_sync_child_popup_frames(host);
    host->in_programmatic_resize = 0;
    return PRISM_OK;
  }
}

int32_t prism_macos_host_get_window_content_screen_rect(
    const prism_macos_host_t *host,
    prism_rect_t *out_rect) {
  if (host == NULL || host->window == nil || out_rect == NULL) {
    return PRISM_ERR_INVALID_ARG;
  }
  @autoreleasepool {
    NSRect content = [host->window contentRectForFrameRect:[host->window frame]];
    out_rect->x = (double)content.origin.x;
    out_rect->y = (double)content.origin.y;
    out_rect->width = (double)content.size.width;
    out_rect->height = (double)content.size.height;
    return PRISM_OK;
  }
}

int32_t prism_macos_host_pasteboard_write_utf16(
    prism_macos_host_t *host,
    const uint16_t *text_utf16,
    int32_t text_len) {
  return macos_pasteboard_write_utf16(host, text_utf16, text_len);
}

int32_t prism_macos_host_pasteboard_read_utf16(
    const prism_macos_host_t *host,
    uint16_t *out_utf16,
    int32_t out_cap,
    int32_t *out_len) {
  return macos_pasteboard_read_utf16(host, out_utf16, out_cap, out_len);
}

int32_t prism_macos_host_query_interaction_state(
    const prism_macos_host_t *host,
    prism_interaction_state_t *out_state) {
  if (host == NULL || out_state == NULL || host->window_handle == PRISM_INVALID_WINDOW_HANDLE) {
    return PRISM_ERR_INVALID_ARG;
  }
  return prism_bridge_window_query_interaction_state(host->window_handle, out_state);
}

int32_t prism_macos_host_query_ime_rect_for_range(
    const prism_macos_host_t *host,
    int32_t start,
    int32_t len,
    prism_ime_rect_result_t *out_rect) {
  if (host == NULL || out_rect == NULL || host->window_handle == PRISM_INVALID_WINDOW_HANDLE) {
    return PRISM_ERR_INVALID_ARG;
  }
  return prism_bridge_window_query_ime_rect_for_range(host->window_handle, start, len, out_rect);
}

int32_t prism_macos_host_query_workspace_snapshot(
    const prism_macos_host_t *host,
    prism_workspace_snapshot_t *out_snap) {
  if (host == NULL || out_snap == NULL || host->window_handle == PRISM_INVALID_WINDOW_HANDLE) {
    return PRISM_ERR_INVALID_ARG;
  }
  return prism_bridge_window_query_workspace_snapshot(host->window_handle, out_snap);
}

/* ---- Headless NSDraggingInfo adapter driving genuine PrismHostView <NSDraggingDestination> ---- */

@interface PrismHeadlessDraggingInfo : NSObject <NSDraggingInfo>
@property(nonatomic, weak) NSWindow *destWindow;
@property(nonatomic, assign) NSDragOperation opMask;
@property(nonatomic, assign) NSPoint locationInWin;
@property(nonatomic, strong) NSPasteboard *pb;
@end

@implementation PrismHeadlessDraggingInfo

- (NSWindow *)draggingDestinationWindow {
  return self.destWindow;
}

- (NSDragOperation)draggingSourceOperationMask {
  return self.opMask;
}

- (NSPoint)draggingLocation {
  return self.locationInWin;
}

- (NSPoint)draggedImageLocation {
  return self.locationInWin;
}

- (NSImage *)draggedImage {
  return nil;
}

- (NSPasteboard *)draggingPasteboard {
  return self.pb;
}

- (id)draggingSource {
  return nil;
}

- (NSInteger)draggingSequenceNumber {
  return 1;
}

- (void)slideDraggedImageTo:(NSPoint)screenPoint {
  (void)screenPoint;
}

- (NSArray<NSString *> *)namesOfPromisedFilesDroppedAtDestination:(NSURL *)dropDestination {
  (void)dropDestination;
  return @[];
}

- (NSDraggingFormation)draggingFormation {
  return NSDraggingFormationDefault;
}

- (void)setDraggingFormation:(NSDraggingFormation)draggingFormation {
  (void)draggingFormation;
}

- (BOOL)animatesToDestination {
  return NO;
}

- (void)setAnimatesToDestination:(BOOL)animatesToDestination {
  (void)animatesToDestination;
}

- (NSInteger)numberOfValidItemsForDrop {
  return 1;
}

- (void)setNumberOfValidItemsForDrop:(NSInteger)numberOfValidItemsForDrop {
  (void)numberOfValidItemsForDrop;
}

- (void)enumerateDraggingItemsWithOptions:(NSDraggingItemEnumerationOptions)enumOpts
                                  forView:(nullable NSView *)view
                                  classes:(NSArray<Class> *)classArray
                            searchOptions:(NSDictionary<NSPasteboardReadingOptionKey, id> *)searchOptions
                               usingBlock:(void (^)(NSDraggingItem *draggingItem, NSInteger idx, BOOL *stop))block {
  (void)enumOpts;
  (void)view;
  (void)classArray;
  (void)searchOptions;
  (void)block;
}

- (NSSpringLoadingHighlight)springLoadingHighlight {
  return NSSpringLoadingHighlightNone;
}

- (void)resetSpringLoading {
}

@end

static NSDragOperation ns_drag_mask_from_prism_effects(int32_t allowed_effects) {
  NSDragOperation mask = NSDragOperationNone;
  if ((allowed_effects & PRISM_DROP_EFFECT_COPY) != 0) mask |= NSDragOperationCopy;
  if ((allowed_effects & PRISM_DROP_EFFECT_MOVE) != 0) mask |= NSDragOperationMove;
  if ((allowed_effects & PRISM_DROP_EFFECT_LINK) != 0) mask |= NSDragOperationLink;
  return mask;
}

static int32_t prism_effect_from_single_ns_drag_op(NSDragOperation op) {
  if (op == NSDragOperationCopy) return PRISM_DROP_EFFECT_COPY;
  if (op == NSDragOperationMove) return PRISM_DROP_EFFECT_MOVE;
  if (op == NSDragOperationLink) return PRISM_DROP_EFFECT_LINK;
  return PRISM_DROP_EFFECT_NONE;
}

static NSPasteboard *create_drag_pasteboard_for_test(
    const uint16_t *text_utf16,
    int32_t text_len,
    const prism_utf16_slice_t *paths,
    int32_t path_count) {
  NSPasteboard *pb = [NSPasteboard pasteboardWithUniqueName];
  if (pb == nil) {
    return nil;
  }
  [pb clearContents];
  BOOL wrote_urls = NO;
  if (path_count > 0 && paths != NULL) {
    NSMutableArray<NSURL *> *urls = [NSMutableArray arrayWithCapacity:(NSUInteger)path_count];
    for (int32_t i = 0; i < path_count; i++) {
      if (paths[i].len <= 0 || paths[i].units == NULL) {
        continue;
      }
      NSString *raw = [[NSString alloc] initWithCharacters:(const unichar *)paths[i].units
                                                    length:(NSUInteger)paths[i].len];
      if (raw == nil) {
        continue;
      }
      NSURL *url = nil;
      if ([raw hasPrefix:@"file://"]) {
        NSString *stripped = [raw substringFromIndex:7];
        url = [NSURL fileURLWithPath:stripped];
      } else {
        url = [NSURL fileURLWithPath:raw];
      }
      if (url != nil) {
        [urls addObject:url];
      }
    }
    if ([urls count] > 0) {
      [pb writeObjects:urls];
      wrote_urls = YES;
    }
  }
  if (text_len > 0 && text_utf16 != NULL) {
    NSString *str = [[NSString alloc] initWithCharacters:(const unichar *)text_utf16
                                                  length:(NSUInteger)text_len];
    if (str != nil) {
      if (wrote_urls) {
        [pb addTypes:@[ NSPasteboardTypeString ] owner:nil];
      }
      [pb setString:str forType:NSPasteboardTypeString];
    }
  }
  return pb;
}

int32_t prism_macos_host_drag_enter(
    prism_macos_host_t *host,
    double logical_x,
    double logical_y,
    int32_t allowed_effects,
    const uint16_t *text_utf16,
    int32_t text_len,
    const prism_utf16_slice_t *paths,
    int32_t path_count,
    uint64_t *out_ns_drag_op) {
  if (out_ns_drag_op != NULL) *out_ns_drag_op = (uint64_t)NSDragOperationNone;
  if (host == NULL || host->view == nil || host->window == nil ||
      !isfinite(logical_x) || !isfinite(logical_y) ||
      text_len < 0 || path_count < 0 ||
      (text_len > 0 && text_utf16 == NULL) ||
      (path_count > 0 && paths == NULL)) {
    return PRISM_ERR_INVALID_ARG;
  }
  @autoreleasepool {
    NSPasteboard *pb = create_drag_pasteboard_for_test(text_utf16, text_len, paths, path_count);
    if (pb == nil) {
      return PRISM_ERR_OUT_OF_MEMORY;
    }
    PrismHeadlessDraggingInfo *info = [[PrismHeadlessDraggingInfo alloc] init];
    info.destWindow = host->window;
    info.opMask = ns_drag_mask_from_prism_effects(allowed_effects);
    info.locationInWin = window_point_from_logical(host, logical_x, logical_y);
    info.pb = pb;

    host->last_ns_event_rc = PRISM_OK;
    NSDragOperation op = [host->view draggingEntered:info];
    info.pb = nil;
    [pb releaseGlobally];
    if (out_ns_drag_op != NULL) {
      *out_ns_drag_op = (uint64_t)op;
    }
    if (host->last_ns_event_rc != PRISM_OK) {
      return host->last_ns_event_rc;
    }
    return prism_effect_from_single_ns_drag_op(op);
  }
}

int32_t prism_macos_host_drag_over(
    prism_macos_host_t *host,
    double logical_x,
    double logical_y,
    int32_t allowed_effects,
    const uint16_t *text_utf16,
    int32_t text_len,
    const prism_utf16_slice_t *paths,
    int32_t path_count,
    uint64_t *out_ns_drag_op) {
  if (out_ns_drag_op != NULL) *out_ns_drag_op = (uint64_t)NSDragOperationNone;
  if (host == NULL || host->view == nil || host->window == nil ||
      !isfinite(logical_x) || !isfinite(logical_y) ||
      text_len < 0 || path_count < 0 ||
      (text_len > 0 && text_utf16 == NULL) ||
      (path_count > 0 && paths == NULL)) {
    return PRISM_ERR_INVALID_ARG;
  }
  @autoreleasepool {
    NSPasteboard *pb = create_drag_pasteboard_for_test(text_utf16, text_len, paths, path_count);
    if (pb == nil) {
      return PRISM_ERR_OUT_OF_MEMORY;
    }
    PrismHeadlessDraggingInfo *info = [[PrismHeadlessDraggingInfo alloc] init];
    info.destWindow = host->window;
    info.opMask = ns_drag_mask_from_prism_effects(allowed_effects);
    info.locationInWin = window_point_from_logical(host, logical_x, logical_y);
    info.pb = pb;

    host->last_ns_event_rc = PRISM_OK;
    NSDragOperation op = [host->view draggingUpdated:info];
    info.pb = nil;
    [pb releaseGlobally];
    if (out_ns_drag_op != NULL) {
      *out_ns_drag_op = (uint64_t)op;
    }
    if (host->last_ns_event_rc != PRISM_OK) {
      return host->last_ns_event_rc;
    }
    return prism_effect_from_single_ns_drag_op(op);
  }
}

int32_t prism_macos_host_drag_leave(prism_macos_host_t *host) {
  if (host == NULL || host->view == nil) {
    return PRISM_ERR_INVALID_ARG;
  }
  @autoreleasepool {
    host->last_ns_event_rc = PRISM_OK;
    [host->view draggingExited:nil];
    return host->last_ns_event_rc;
  }
}

int32_t prism_macos_host_drag_drop(
    prism_macos_host_t *host,
    double logical_x,
    double logical_y,
    int32_t allowed_effects,
    const uint16_t *text_utf16,
    int32_t text_len,
    const prism_utf16_slice_t *paths,
    int32_t path_count,
    int32_t *out_accepted) {
  if (out_accepted != NULL) *out_accepted = 0;
  if (host == NULL || host->view == nil || host->window == nil ||
      !isfinite(logical_x) || !isfinite(logical_y) ||
      text_len < 0 || path_count < 0 ||
      (text_len > 0 && text_utf16 == NULL) ||
      (path_count > 0 && paths == NULL)) {
    return PRISM_ERR_INVALID_ARG;
  }
  @autoreleasepool {
    NSPasteboard *pb = create_drag_pasteboard_for_test(text_utf16, text_len, paths, path_count);
    if (pb == nil) {
      return PRISM_ERR_OUT_OF_MEMORY;
    }
    PrismHeadlessDraggingInfo *info = [[PrismHeadlessDraggingInfo alloc] init];
    info.destWindow = host->window;
    info.opMask = ns_drag_mask_from_prism_effects(allowed_effects);
    info.locationInWin = window_point_from_logical(host, logical_x, logical_y);
    info.pb = pb;

    host->last_ns_event_rc = PRISM_OK;
    BOOL prepared = [host->view prepareForDragOperation:info];
    BOOL performed = prepared ? [host->view performDragOperation:info] : NO;
    info.pb = nil;
    [pb releaseGlobally];
    if (out_accepted != NULL) {
      *out_accepted = performed ? 1 : 0;
    }
    return host->last_ns_event_rc;
  }
}

int32_t prism_macos_host_query_drag_feedback(
    const prism_macos_host_t *host,
    prism_drag_feedback_t *out_feedback) {
  if (host == NULL || out_feedback == NULL || host->window_handle == PRISM_INVALID_WINDOW_HANDLE) {
    return PRISM_ERR_INVALID_ARG;
  }
  return prism_bridge_window_query_drag_feedback(host->window_handle, out_feedback);
}

int32_t prism_macos_host_read_dropped_path(
    int32_t index,
    uint16_t *out_utf16,
    int32_t out_cap,
    int32_t *out_len) {
  return prism_bridge_window_read_dropped_path(index, out_utf16, out_cap, out_len);
}

int32_t prism_macos_host_get_last_drawn_count(const prism_macos_host_t *host) {
  return (host != NULL) ? host->last_drawn_count : 0;
}

int32_t prism_macos_host_apply_cursor_for_test(
    prism_macos_host_t *host,
    int32_t cursor_kind) {
  if (host == NULL) {
    return PRISM_ERR_INVALID_ARG;
  }
  @autoreleasepool {
    macos_apply_cursor(host, cursor_kind);
    return PRISM_OK;
  }
}

int32_t prism_macos_host_get_diagnostics(
    const prism_macos_host_t *host,
    prism_session_diagnostics_t *out_diag) {
  if (host == NULL || out_diag == NULL || host->window_handle == PRISM_INVALID_WINDOW_HANDLE) {
    return PRISM_ERR_INVALID_ARG;
  }
  int32_t rc = prism_bridge_window_get_diagnostics(host->window_handle, out_diag);
  if (rc != PRISM_OK && host->has_cached_final_diag) {
    *out_diag = host->cached_final_diag;
    return PRISM_OK;
  }
  return rc;
}

int32_t prism_macos_host_get_frame_stats(
    const prism_macos_host_t *host,
    prism_frame_stats_t *out_stats) {
  if (host == NULL || out_stats == NULL || host->window_handle == PRISM_INVALID_WINDOW_HANDLE) {
    return PRISM_ERR_INVALID_ARG;
  }
  return prism_bridge_window_get_last_stats(host->window_handle, out_stats);
}

prism_macos_host_stats_t prism_macos_host_get_stats(const prism_macos_host_t *host) {
  prism_macos_host_stats_t st;
  memset(&st, 0, sizeof(st));
  if (host == NULL) {
    return st;
  }
  st = host->stats;
  st.ct_measure_calls = host->text_engine.stats.measure_calls;
  st.ct_alloc_count = host->text_engine.stats.ct_alloc_count;
  st.ct_release_count = host->text_engine.stats.ct_release_count;
  st.ct_live_count = host->text_engine.stats.ct_live_count;
  st.ct_retain_anomalies = host->text_engine.stats.ct_retain_anomalies;
  st.ct_draw_calls = host->text_engine.stats.draw_calls;
  st.ct_caret_rect_calls = host->text_engine.stats.caret_rect_calls;
  st.ct_selection_rects_calls = host->text_engine.stats.selection_rects_calls;
  st.ct_hit_test_calls = host->text_engine.stats.hit_test_calls;
  st.pool_active_count = (int32_t)host->text_pool.active_count;
  st.pool_violation_count = host->text_pool.violation_count;
  st.active_backend = host->active_backend;
  st.active_gpu_flights = (int32_t)host->gpu_flight_count;
  st.has_staged_commit = host->has_staged_commit;
  prism_macos_a11y_stats_t ast = prism_macos_a11y_get_stats(host->a11y);
  st.a11y_update_calls = ast.update_calls;
  st.a11y_decode_errors = ast.decode_errors;
  st.a11y_live_node_count = ast.live_node_count;
  st.a11y_exposed_node_count = ast.exposed_node_count;
  st.a11y_element_live_count = ast.element_live_count;
  st.a11y_global_element_live_count = prism_macos_a11y_live_element_count();
  st.a11y_focus_notifications_posted = ast.focus_notifications_posted;
  st.a11y_actions_dispatched = ast.actions_dispatched;
  st.a11y_actions_rejected = ast.actions_rejected;
  st.a11y_reentrancy_errors = ast.reentrancy_errors;
  prism_macos_menu_stats_t mst = prism_macos_menu_get_stats(host->menu);
  st.menu_update_calls = mst.update_calls;
  st.menu_decode_errors = mst.decode_errors;
  st.menu_live_node_count = mst.live_node_count;
  st.menu_tracked_item_count = mst.tracked_item_count;
  st.menu_tracked_submenu_count = mst.tracked_submenu_count;
  st.menu_full_rebuild_count = mst.full_rebuild_count;
  st.menu_incremental_sync_count = mst.incremental_sync_count;
  st.menu_item_create_count = mst.item_create_count;
  st.menu_commands_dispatched = mst.commands_dispatched;
  st.menu_commands_rejected = mst.commands_rejected;
  st.menu_reentrancy_errors = mst.reentrancy_errors;
  st.menu_is_attached_to_nsapp = mst.is_attached_to_nsapp;
  st.menu_global_live_count = prism_macos_menu_live_object_count();
  st.menu_last_command_source = mst.last_command_source;
  st.menu_commands_via_menu = mst.commands_via_menu_count;
  st.menu_commands_via_accelerator = mst.commands_via_accelerator_count;
  st.image_live_count = (int32_t)prism_image_pool_live_count(&host->image_pool);
  st.image_global_live_count = prism_macos_host_global_image_live_count();
  st.window_mode = host->window_mode;
  st.active_appearance = host->appearance;
  st.nsapp_activation_policy = (NSApp != nil) ? (int32_t)[NSApp activationPolicy] : -1;
  st.nswindow_is_visible = (host->window != nil && [host->window isVisible]) ? 1 : 0;
  st.vsync_coalescing_enabled = host->vsync_coalescing;
  st.caret_blink_interval_ms = host->caret_blink_interval_ms;
  st.caret_blink_timer_active = (host->caret_blink_timer != nil) ? 1 : 0;
  int32_t dl_active = 0;
  if (host->display_link != nil) {
#if defined(__MAC_14_0)
    if (@available(macOS 14.0, *)) {
      dl_active = [(CADisplayLink *)host->display_link isPaused] ? 0 : 1;
    }
#endif
  }
  st.display_link_active = dl_active;
  st.vsync_fallback_timer_active = (host->vsync_fallback_timer != nil) ? 1 : 0;
  st.window_has_focus = host->window_has_focus;
  st.has_focused_editor = host->has_focused_editor;
  st.has_active_timers = host->has_active_timers;
  st.last_synced_clock_ms = host->last_synced_clock_ms;
  st.window_close_requested = host->window_close_requested;
  st.split_overlay_plane_enabled = host->split_overlay_plane;
  st.has_staged_overlay_commit = host->has_staged_overlay_commit;
  st.native_slots_enabled = host->native_slots_enabled;
  st.native_slot_live_count = prism_native_slot_tree_live_count(&host->native_slot_tree);
  st.native_slot_visible_count = prism_native_slot_tree_visible_count(&host->native_slot_tree);
  int32_t clip_live = 0;
  if (host->slot_records != nil) {
    for (PrismSlotRecord *rec in [host->slot_records allValues]) {
      if (rec.clipView != nil) {
        clip_live += 1;
      }
    }
  }
  st.slot_clip_views_live = clip_live;
  st.slot_clip_views_global_live = atomic_load(&g_prism_macos_slot_clip_view_live);
  st.active_external_slot_id = host->active_external_slot_id;
  st.lifecycle_pending_count = (int32_t)host->lifecycle_queue_count;
  int32_t pop_live = 0;
  int32_t pop_vis = 0;
  if (host->child_popups != nil) {
    for (PrismChildPopupRecord *rec in [host->child_popups allValues]) {
      if (rec.panel != nil) {
        pop_live += 1;
        if (rec.visible) {
          pop_vis += 1;
        }
      }
    }
  }
  st.child_popups_live = pop_live;
  st.child_popups_global_live = atomic_load(&g_prism_macos_child_popup_live);
  st.child_popups_visible = pop_vis;
  st.child_popup_outside_monitor_active = (host->child_popup_local_monitor != nil) ? 1 : 0;
  prism_macos_video_stats_t vst = prism_macos_video_get_stats(host->video);
  st.video_slots_live = vst.slots_live;
  st.video_slots_global_live = prism_macos_video_global_slot_live_count();
  st.video_pools_live = vst.pools_live;
  st.video_pools_global_live = prism_macos_video_global_pool_live_count();
  st.video_buffers_live = vst.buffers_live;
  st.video_buffers_global_live = prism_macos_video_global_buffer_live_count();
  st.video_layers_live = vst.layers_live;
  st.video_layers_global_live = prism_macos_video_global_layer_live_count();
  st.video_frames_submitted = vst.frames_submitted;
  st.video_metal_frames_rendered = vst.metal_frames_rendered;
  st.video_iosurface_fallback_frames = vst.iosurface_fallback_frames;
  st.video_pool_recreates = vst.pool_recreates;
  st.close_interception_enabled = host->enable_close_interception;
  return st;
}

/* ---- Q-06 Host-level AppKit & accessibility inspection helpers ---- */

NSView *prism_macos_host_get_nsview(const prism_macos_host_t *host) {
  return (host != NULL) ? host->view : nil;
}

NSWindow *prism_macos_host_get_nswindow(const prism_macos_host_t *host) {
  return (host != NULL) ? host->window : nil;
}

int32_t prism_macos_host_is_closed_or_destroyed(const prism_macos_host_t *host) {
  if (host == NULL) {
    return 1;
  }
  return (host->session_closed || host->session_destroyed) ? 1 : 0;
}

void prism_macos_host_note_wrong_handle_callback(prism_macos_host_t *host) {
  if (host != NULL) {
    host->stats.wrong_handle_callbacks += 1;
  }
}

const prism_a11y_tree_t *prism_macos_host_get_a11y_tree(const prism_macos_host_t *host) {
  return (host != NULL) ? prism_macos_a11y_get_tree(host->a11y) : NULL;
}

void prism_macos_host_set_a11y_focus_observer(
    prism_macos_host_t *host,
    prism_macos_a11y_focus_observer_fn observer,
    void *ctx) {
  if (host != NULL) {
    prism_macos_a11y_set_focus_observer(host->a11y, observer, ctx);
  }
}

int32_t prism_macos_host_get_a11y_focus_notification_count(const prism_macos_host_t *host) {
  return (host != NULL) ? prism_macos_a11y_get_focus_notification_count(host->a11y) : 0;
}

int32_t prism_macos_host_get_a11y_focus_notification(
    const prism_macos_host_t *host,
    int32_t index,
    prism_macos_a11y_focus_notif_t *out_notif) {
  if (host == NULL) {
    return PRISM_ERR_INVALID_ARG;
  }
  return prism_macos_a11y_get_focus_notification(host->a11y, index, out_notif);
}

void prism_macos_host_clear_a11y_focus_notifications(prism_macos_host_t *host) {
  if (host != NULL) {
    prism_macos_a11y_clear_focus_notifications(host->a11y);
  }
}

int32_t prism_macos_host_a11y_request_full_reset(prism_macos_host_t *host) {
  if (host == NULL || host->window_handle == PRISM_INVALID_WINDOW_HANDLE) {
    return PRISM_ERR_INVALID_ARG;
  }
  return prism_bridge_window_request_a11y_full_reset(host->window_handle);
}

/* ---- Q-07 Host-level AppKit native menu helpers ---- */

NSMenu *prism_macos_host_get_main_menu(const prism_macos_host_t *host) {
  return (host != NULL) ? prism_macos_menu_get_main_menu(host->menu) : nil;
}

void prism_macos_host_activate_main_menu(prism_macos_host_t *host) {
  if (host != NULL) {
    prism_macos_menu_activate_main_menu(host->menu);
  }
}

NSMenu *prism_macos_host_create_native_popup_menu(
    prism_macos_host_t *host,
    int32_t root_item_id) {
  return (host != NULL) ? prism_macos_menu_create_popup_menu(host->menu, root_item_id) : nil;
}

NSMenuItem *prism_macos_host_menu_item_for_id(
    const prism_macos_host_t *host,
    int32_t item_id) {
  return (host != NULL) ? prism_macos_menu_item_for_id(host->menu, item_id) : nil;
}

NSMenuItem *prism_macos_host_menu_item_for_command(
    const prism_macos_host_t *host,
    int32_t command_id) {
  return (host != NULL) ? prism_macos_menu_item_for_command(host->menu, command_id) : nil;
}

const prism_menu_tree_t *prism_macos_host_get_menu_tree(const prism_macos_host_t *host) {
  return (host != NULL) ? prism_macos_menu_get_tree(host->menu) : NULL;
}

int32_t prism_macos_host_menu_request_full_reset(prism_macos_host_t *host) {
  if (host == NULL || host->window_handle == PRISM_INVALID_WINDOW_HANDLE) {
    return PRISM_ERR_INVALID_ARG;
  }
  return prism_bridge_window_request_menu_full_reset(host->window_handle);
}

int32_t prism_macos_host_apply_menu_update_for_test(
    prism_macos_host_t *host,
    const uint8_t *update_bytes,
    int32_t update_len) {
  if (host == NULL || host->menu == NULL || update_bytes == NULL || update_len <= 0) {
    return PRISM_ERR_INVALID_ARG;
  }
  prism_macos_menu_on_update(host->menu, host->window_handle, update_bytes, update_len);
  prism_macos_menu_flush(host->menu);
  return PRISM_OK;
}

int32_t prism_macos_host_perform_menu_key_equivalent(
    prism_macos_host_t *host,
    uint16_t key_code,
    const uint16_t *chars_utf16,
    int32_t chars_len,
    const uint16_t *chars_ignoring_mods_utf16,
    int32_t chars_ignoring_mods_len,
    int32_t modifiers) {
  if (host == NULL || host->menu == NULL || host->window == nil ||
      chars_len < 0 || chars_ignoring_mods_len < 0 ||
      (chars_len > 0 && chars_utf16 == NULL) ||
      (chars_ignoring_mods_len > 0 && chars_ignoring_mods_utf16 == NULL)) {
    return PRISM_ERR_INVALID_ARG;
  }
  @autoreleasepool {
    NSString *chars = (chars_len > 0)
                          ? [[NSString alloc] initWithCharacters:(const unichar *)chars_utf16
                                                          length:(NSUInteger)chars_len]
                          : @"";
    NSString *chars_ign =
        (chars_ignoring_mods_len > 0)
            ? [[NSString alloc] initWithCharacters:(const unichar *)chars_ignoring_mods_utf16
                                            length:(NSUInteger)chars_ignoring_mods_len]
            : ((chars_ignoring_mods_utf16 != NULL) ? @"" : chars);
    NSEvent *ev = [NSEvent keyEventWithType:NSEventTypeKeyDown
                                   location:NSMakePoint(0.0, 0.0)
                              modifierFlags:ns_flags_from_modifiers(modifiers)
                                  timestamp:0.0
                               windowNumber:[host->window windowNumber]
                                    context:nil
                                 characters:chars
                charactersIgnoringModifiers:chars_ign
                                  isARepeat:NO
                                    keyCode:key_code];
    BOOL handled = prism_macos_menu_perform_key_equivalent(host->menu, ev);
    return handled ? 1 : 0;
  }
}

void prism_macos_host_get_physical_size(
    const prism_macos_host_t *host,
    int32_t *out_width,
    int32_t *out_height) {
  if (out_width != NULL) *out_width = (host != NULL) ? host->phys_width : 0;
  if (out_height != NULL) *out_height = (host != NULL) ? host->phys_height : 0;
}

int32_t prism_macos_host_read_pixels(
    const prism_macos_host_t *host,
    uint8_t *out_rgba,
    size_t out_bytes) {
  if (host == NULL || out_rgba == NULL || !host->surface_valid || host->backing_pixels == NULL) {
    return PRISM_ERR_INVALID_ARG;
  }
  if (out_bytes < host->backing_bytes) {
    return PRISM_ERR_LENGTH_MISMATCH;
  }
  if (host->active_backend == PRISM_MACOS_BACKEND_METAL && host->mtl_texture != nil) {
    MTLRegion reg = MTLRegionMake2D(
        0, 0, (NSUInteger)host->phys_width, (NSUInteger)host->phys_height);
    [host->mtl_texture getBytes:out_rgba
                    bytesPerRow:(NSUInteger)(host->phys_width * 4)
                     fromRegion:reg
                    mipmapLevel:0];
    return PRISM_OK;
  }
  memcpy(out_rgba, host->backing_pixels, host->backing_bytes);
  return PRISM_OK;
}

/* ---- Three-layer flipped NSView sandwich, PRMS slots & focus coordination APIs (D-02) ---- */

static void macos_reject_staged_candidates_for_mode_change(prism_macos_host_t *host) {
  if (host == NULL || host->window_handle == PRISM_INVALID_WINDOW_HANDLE) {
    return;
  }
  if (host->has_staged_commit) {
    (void)prism_macos_host_reject_pending_frame(host);
  } else if (host->has_staged_overlay_commit) {
    int32_t ov_frame_seq = host->staged_overlay_commit.frame_seq;
    (void)prism_text_pool_cancel_candidate(&host->text_pool, &host->staged_overlay_commit);
    host->has_staged_overlay_commit = 0;
    macos_clear_staged_overlay_buffer(host);
    int32_t rej_rc = prism_bridge_window_reject_overlay_frame(
        host->window_handle, ov_frame_seq);
    if (rej_rc == PRISM_OK) {
      host->stats.overlay_rejected_frames += 1;
    }
  }
}

int32_t prism_macos_host_set_split_overlay_plane(
    prism_macos_host_t *host,
    int32_t enabled) {
  if (host == NULL || host->session_closed || host->session_destroyed ||
      host->window_handle == PRISM_INVALID_WINDOW_HANDLE) {
    return PRISM_ERR_INVALID_ARG;
  }
  @autoreleasepool {
    int want = (enabled != 0) ? 1 : 0;
    if (want) {
      int32_t ov_rc = macos_ensure_overlay_view(host);
      if (ov_rc != PRISM_OK) {
        return ov_rc;
      }
      macos_sync_sandwich_subview_frames(host);
      if (host->surface_valid) {
        if (!host->split_overlay_plane || !macos_overlay_backing_matches_host(host)) {
          int32_t alloc_rc = allocate_overlay_backing_surface(host);
          if (alloc_rc != PRISM_OK) {
            return alloc_rc;
          }
        }
      } else {
        macos_free_overlay_backing(host);
      }
      if (!host->overlay_callback_registered) {
        prism_window_overlay_callbacks_t ovcbs;
        memset(&ovcbs, 0, sizeof(ovcbs));
        ovcbs.user_data = host;
        ovcbs.on_overlay_frame_commit = macos_window_on_overlay_frame_commit;
        int32_t cb_rc = prism_bridge_window_set_overlay_callbacks(host->window_handle, &ovcbs);
        if (cb_rc != PRISM_OK) {
          if (!host->split_overlay_plane) {
            macos_free_overlay_backing(host);
          }
          return cb_rc;
        }
        host->overlay_callback_registered = 1;
      }
      int32_t br_rc = prism_bridge_window_set_split_overlay_plane(host->window_handle, 1);
      if (br_rc != PRISM_OK) {
        if (br_rc == PRISM_ERR_REENTRANCY) {
          host->stats.reentrancy_errors += 1;
        }
        if (!host->split_overlay_plane) {
          macos_free_overlay_backing(host);
        }
        return br_rc;
      }
      macos_reject_staged_candidates_for_mode_change(host);
      host->split_overlay_plane = 1;
      if (host->overlay_view != nil) {
        [host->overlay_view setHidden:NO];
      }
      return PRISM_OK;
    }

    int32_t br_rc = prism_bridge_window_set_split_overlay_plane(host->window_handle, 0);
    if (br_rc != PRISM_OK) {
      if (br_rc == PRISM_ERR_REENTRANCY) {
        host->stats.reentrancy_errors += 1;
      }
      return br_rc;
    }
    macos_reject_staged_candidates_for_mode_change(host);
    macos_free_overlay_backing(host);
    host->split_overlay_plane = 0;
    if (host->overlay_view != nil) {
      [host->overlay_view setHidden:YES];
    }
    return PRISM_OK;
  }
}

void prism_macos_host_set_slot_observer(
    prism_macos_host_t *host,
    prism_macos_slot_observer_fn observer,
    void *user_data) {
  if (host == NULL) {
    return;
  }
  host->slot_observer_fn = observer;
  host->slot_observer_user_data = user_data;
}

int32_t prism_macos_host_focus_base_view(prism_macos_host_t *host) {
  if (host == NULL || host->window == nil || host->view == nil ||
      host->session_closed || host->session_destroyed) {
    return PRISM_ERR_INVALID_ARG;
  }
  @autoreleasepool {
    int32_t prev_slot = host->active_external_slot_id;
    host->in_focus_sync = 1;
    BOOL ok = [host->window makeFirstResponder:host->view];
    if (ok || [host->window firstResponder] == host->view) {
      host->active_external_slot_id = 0;
      host->stats.focus_pullback_count += 1;
      if (prev_slot > 0) {
        host->stats.external_focus_leave_count += 1;
      }
    }
    host->in_focus_sync = 0;
    if (prev_slot > 0 && host->active_external_slot_id == 0 &&
        !host->in_host_callback &&
        host->window_handle != PRISM_INVALID_WINDOW_HANDLE) {
      prism_host_event_t ev = prism_event_external_focus_changed(prev_slot, 0);
      host->in_focus_sync = 1;
      (void)macos_dispatch_input_event(host, &ev);
      host->in_focus_sync = 0;
    }
    return (ok || [host->window firstResponder] == host->view)
               ? PRISM_OK
               : PRISM_ERR_NOT_AVAILABLE;
  }
}

int32_t prism_macos_host_read_overlay_pixels(
    const prism_macos_host_t *host,
    uint8_t *out_rgba,
    size_t out_bytes) {
  if (host == NULL || out_rgba == NULL || !host->surface_valid ||
      !host->split_overlay_plane || !macos_overlay_backing_matches_host(host)) {
    return PRISM_ERR_INVALID_ARG;
  }
  if (out_bytes < host->overlay_backing_bytes) {
    return PRISM_ERR_LENGTH_MISMATCH;
  }
  if (host->active_backend == PRISM_MACOS_BACKEND_METAL && host->overlay_mtl_texture != nil) {
    MTLRegion reg = MTLRegionMake2D(
        0, 0, (NSUInteger)host->phys_width, (NSUInteger)host->phys_height);
    [host->overlay_mtl_texture getBytes:out_rgba
                            bytesPerRow:(NSUInteger)(host->phys_width * 4)
                             fromRegion:reg
                            mipmapLevel:0];
    return PRISM_OK;
  }
  memcpy(out_rgba, host->overlay_backing_pixels, host->overlay_backing_bytes);
  return PRISM_OK;
}

int32_t prism_macos_host_capture_composited_sandwich_pixels(
    prism_macos_host_t *host,
    uint8_t *out_rgba,
    size_t out_bytes) {
  if (host == NULL || host->view == nil || !host->surface_valid ||
      host->backing_cg == NULL || out_rgba == NULL ||
      host->phys_width <= 0 || host->phys_height <= 0) {
    return PRISM_ERR_INVALID_ARG;
  }
  size_t need = (size_t)host->phys_width * (size_t)host->phys_height * 4U;
  if (out_bytes < need) {
    return PRISM_ERR_BUFFER_TOO_SMALL;
  }
  @autoreleasepool {
    NSRect bounds = [host->view bounds];
    NSBitmapImageRep *raw_rep = [[NSBitmapImageRep alloc]
        initWithBitmapDataPlanes:NULL
                      pixelsWide:(NSInteger)host->phys_width
                      pixelsHigh:(NSInteger)host->phys_height
                   bitsPerSample:8
                 samplesPerPixel:4
                        hasAlpha:YES
                        isPlanar:NO
                  colorSpaceName:NSCalibratedRGBColorSpace
                    bitmapFormat:0
                     bytesPerRow:(NSInteger)((size_t)host->phys_width * 4U)
                    bitsPerPixel:32];
    if (raw_rep == nil) {
      return PRISM_ERR_OUT_OF_MEMORY;
    }
    NSBitmapImageRep *rep =
        [raw_rep bitmapImageRepByRetaggingWithColorSpace:[NSColorSpace sRGBColorSpace]];
    if (rep == nil) {
      rep = raw_rep;
    }
    [rep setSize:bounds.size];

    host->in_headless_composite_capture = 1;
    [host->view cacheDisplayInRect:bounds toBitmapImageRep:rep];
    host->in_headless_composite_capture = 0;

    CGImageRef cg_img = [rep CGImage];
    if (cg_img == NULL) {
      return PRISM_ERR_NOT_AVAILABLE;
    }
    memset(out_rgba, 0, need);
    CGContextRef dst_cg = CGBitmapContextCreate(
        out_rgba,
        (size_t)host->phys_width,
        (size_t)host->phys_height,
        8,
        (size_t)host->phys_width * 4U,
        host->color_space,
        (CGBitmapInfo)(kCGImageAlphaPremultipliedLast | kCGBitmapByteOrder32Big));
    if (dst_cg == NULL) {
      return PRISM_ERR_OUT_OF_MEMORY;
    }
    CGContextSetInterpolationQuality(dst_cg, kCGInterpolationNone);
    CGContextDrawImage(
        dst_cg,
        CGRectMake(0.0, 0.0, (CGFloat)host->phys_width, (CGFloat)host->phys_height),
        cg_img);
    CGContextRelease(dst_cg);
    return PRISM_OK;
  }
}

const prism_native_slot_tree_t *prism_macos_host_get_native_slot_tree(
    const prism_macos_host_t *host) {
  return (host != NULL) ? &host->native_slot_tree : NULL;
}

int32_t prism_macos_host_global_slot_clip_view_live_count(void) {
  return atomic_load(&g_prism_macos_slot_clip_view_live);
}

NSView *prism_macos_host_ensure_slot_view(
    prism_macos_host_t *host,
    int32_t slot_id) {
  if (host == NULL || slot_id < 1 || host->session_closed || host->session_destroyed ||
      host->view == nil) {
    return nil;
  }
  @autoreleasepool {
    if (!host->split_overlay_plane) {
      if (prism_macos_host_set_split_overlay_plane(host, 1) != PRISM_OK) {
        return nil;
      }
    } else if (macos_ensure_native_slot_layer(host) != PRISM_OK) {
      return nil;
    }
    NSNumber *key = @(slot_id);
    PrismSlotRecord *rec = [host->slot_records objectForKey:key];
    if (rec == nil) {
      rec = [[PrismSlotRecord alloc] init];
      rec.slotId = slot_id;
      PrismSlotClipView *clip = [[PrismSlotClipView alloc] initWithFrame:NSZeroRect];
      clip.slotId = slot_id;
      [clip setHidden:YES];
      [host->slot_container_view addSubview:clip];
      rec.clipView = clip;
      [host->slot_records setObject:rec forKey:key];
    } else if (rec.clipView == nil) {
      PrismSlotClipView *clip = [[PrismSlotClipView alloc] initWithFrame:NSZeroRect];
      clip.slotId = slot_id;
      [clip setHidden:YES];
      [host->slot_container_view addSubview:clip];
      rec.clipView = clip;
    }
    const prism_native_slot_node_t *node =
        prism_native_slot_tree_find(&host->native_slot_tree, slot_id);
    if (node != NULL) {
      macos_apply_slot_geometry_to_record(rec, node);
    }
    return rec.clipView;
  }
}

int32_t prism_macos_host_attach_external_view(
    prism_macos_host_t *host,
    int32_t slot_id,
    NSView *view) {
  if (host == NULL || slot_id < 1 || view == nil ||
      host->session_closed || host->session_destroyed) {
    return PRISM_ERR_INVALID_ARG;
  }
  @autoreleasepool {
    NSView *clip_raw = prism_macos_host_ensure_slot_view(host, slot_id);
    if (clip_raw == nil) {
      return PRISM_ERR_NOT_AVAILABLE;
    }
    PrismSlotRecord *rec = [host->slot_records objectForKey:@(slot_id)];
    if (rec == nil || rec.clipView == nil) {
      return PRISM_ERR_NOT_AVAILABLE;
    }
    if (rec.externalView != nil && rec.externalView != view) {
      [rec.externalView removeFromSuperview];
      rec.externalView = nil;
    }
    if ([view superview] != rec.clipView) {
      [view removeFromSuperview];
      [rec.clipView addSubview:view];
    }
    rec.externalView = view;
    const prism_native_slot_node_t *node =
        prism_native_slot_tree_find(&host->native_slot_tree, slot_id);
    if (node != NULL) {
      macos_apply_slot_geometry_to_record(rec, node);
    } else {
      NSRect cb = [rec.clipView bounds];
      [view setFrame:NSMakeRect(0.0, 0.0, cb.size.width, cb.size.height)];
    }
    if (host->view != nil && host->window != nil) {
      [host->window invalidateCursorRectsForView:host->view];
    }
    return PRISM_OK;
  }
}

int32_t prism_macos_host_detach_external_view(
    prism_macos_host_t *host,
    int32_t slot_id) {
  if (host == NULL || slot_id < 1) {
    return PRISM_ERR_INVALID_ARG;
  }
  @autoreleasepool {
    if (host->slot_records == nil) {
      return PRISM_OK;
    }
    NSNumber *key = @(slot_id);
    PrismSlotRecord *rec = [host->slot_records objectForKey:key];
    if (rec == nil) {
      return PRISM_OK;
    }
    if (host->active_external_slot_id == slot_id) {
      macos_pull_focus_to_base_view_silent(host);
    }
    if (rec.externalView != nil) {
      [rec.externalView removeFromSuperview];
      rec.externalView = nil;
    }
    if (rec.videoView == nil &&
        prism_native_slot_tree_find(&host->native_slot_tree, slot_id) == NULL) {
      if (rec.clipView != nil) {
        [rec.clipView removeFromSuperview];
        rec.clipView = nil;
      }
      [host->slot_records removeObjectForKey:key];
    }
    if (host->view != nil && host->window != nil) {
      [host->window invalidateCursorRectsForView:host->view];
    }
    return PRISM_OK;
  }
}

/* ---- Host-level hooks consumed by `prism_macos_video.m` (REQ-03, D-04) ---- */

prism_macos_video_t *prism_macos_host_get_video(const prism_macos_host_t *host) {
  return (host != NULL) ? host->video : NULL;
}

int32_t prism_macos_host_is_in_callback(const prism_macos_host_t *host) {
  return (host != NULL && host->in_host_callback != 0) ? 1 : 0;
}

void prism_macos_host_set_in_host_callback_for_test(
    prism_macos_host_t *host,
    int32_t depth) {
  if (host == NULL) {
    return;
  }
  host->in_host_callback = (depth > 0) ? depth : 0;
}

int32_t prism_macos_host_is_in_headless_composite_capture(const prism_macos_host_t *host) {
  return (host != NULL && host->in_headless_composite_capture != 0) ? 1 : 0;
}

prism_macos_window_mode_t prism_macos_host_get_window_mode(const prism_macos_host_t *host) {
  return (host != NULL) ? host->window_mode : PRISM_MACOS_WINDOW_MODE_HEADLESS;
}

prism_macos_backend_t prism_macos_host_get_active_backend(const prism_macos_host_t *host) {
  return (host != NULL) ? host->active_backend : PRISM_MACOS_BACKEND_CG;
}

prism_macos_backend_t prism_macos_host_get_requested_backend(const prism_macos_host_t *host) {
  return (host != NULL) ? host->requested_backend : PRISM_MACOS_BACKEND_CG;
}

int32_t prism_macos_host_is_in_live_resize(const prism_macos_host_t *host) {
  if (host == NULL) {
    return 0;
  }
  return (host->in_live_resize || (host->view != nil && [host->view inLiveResize])) ? 1 : 0;
}

void prism_macos_host_note_reentrancy_error(prism_macos_host_t *host) {
  if (host != NULL) {
    host->stats.reentrancy_errors += 1;
  }
}

int32_t prism_macos_host_get_slot_logical_bounds(
    const prism_macos_host_t *host,
    int32_t slot_id,
    prism_rect_t *out_bounds,
    int32_t *out_visible) {
  if (host == NULL || slot_id < 1) {
    return PRISM_ERR_INVALID_ARG;
  }
  const prism_native_slot_node_t *node =
      prism_native_slot_tree_find(&host->native_slot_tree, slot_id);
  if (node == NULL) {
    return PRISM_ERR_NOT_AVAILABLE;
  }
  if (out_bounds != NULL) {
    *out_bounds = node->bounds;
  }
  if (out_visible != NULL) {
    int32_t vis = prism_native_slot_node_is_visible(node) ? 1 : 0;
    int32_t has_clip = prism_native_slot_node_has_clip(node) ? 1 : 0;
    *out_visible = (vis && node->bounds.width > 0.0 && node->bounds.height > 0.0 &&
                    (!has_clip || (node->clip_rect.width > 0.0 && node->clip_rect.height > 0.0)))
                       ? 1
                       : 0;
  }
  return PRISM_OK;
}

id prism_macos_host_get_mtl_device(const prism_macos_host_t *host) {
  if (host == NULL) {
    return nil;
  }
  return host->mtl_device;
}

id prism_macos_host_get_mtl_command_queue(prism_macos_host_t *host) {
  if (host == NULL || host->mtl_device == nil) {
    return nil;
  }
  if (host->mtl_command_queue == nil) {
    host->mtl_command_queue = [host->mtl_device newCommandQueue];
  }
  return host->mtl_command_queue;
}

int32_t prism_macos_host_attach_video_subview(
    prism_macos_host_t *host,
    int32_t slot_id,
    NSView *video_view) {
  if (host == NULL || slot_id < 1 || video_view == nil ||
      host->session_closed || host->session_destroyed) {
    return PRISM_ERR_INVALID_ARG;
  }
  @autoreleasepool {
    NSView *clip_raw = prism_macos_host_ensure_slot_view(host, slot_id);
    if (clip_raw == nil) {
      return PRISM_ERR_NOT_AVAILABLE;
    }
    PrismSlotRecord *rec = [host->slot_records objectForKey:@(slot_id)];
    if (rec == nil || rec.clipView == nil) {
      return PRISM_ERR_NOT_AVAILABLE;
    }
    if (rec.videoView != nil && rec.videoView != video_view) {
      [rec.videoView removeFromSuperview];
      rec.videoView = nil;
    }
    if ([video_view superview] != rec.clipView) {
      [video_view removeFromSuperview];
      if (rec.externalView != nil && [rec.externalView superview] == rec.clipView) {
        [rec.clipView addSubview:video_view
                      positioned:NSWindowBelow
                      relativeTo:rec.externalView];
      } else {
        [rec.clipView addSubview:video_view];
      }
    }
    rec.videoView = video_view;
    const prism_native_slot_node_t *node =
        prism_native_slot_tree_find(&host->native_slot_tree, slot_id);
    if (node != NULL) {
      macos_apply_slot_geometry_to_record(rec, node);
    } else {
      NSRect cb = [rec.clipView bounds];
      [video_view setFrame:NSMakeRect(0.0, 0.0, cb.size.width, cb.size.height)];
    }
    return PRISM_OK;
  }
}

void prism_macos_host_detach_video_subview(
    prism_macos_host_t *host,
    int32_t slot_id,
    NSView *video_view) {
  if (host == NULL || slot_id < 1) {
    return;
  }
  @autoreleasepool {
    if (video_view != nil) {
      [video_view removeFromSuperview];
    }
    if (host->slot_records == nil) {
      return;
    }
    NSNumber *key = @(slot_id);
    PrismSlotRecord *rec = [host->slot_records objectForKey:key];
    if (rec == nil) {
      return;
    }
    if (rec.videoView == video_view || video_view == nil) {
      if (rec.videoView != nil) {
        [rec.videoView removeFromSuperview];
        rec.videoView = nil;
      }
    }
    if (rec.externalView == nil && rec.videoView == nil &&
        prism_native_slot_tree_find(&host->native_slot_tree, slot_id) == NULL) {
      if (rec.clipView != nil) {
        [rec.clipView removeFromSuperview];
        rec.clipView = nil;
      }
      [host->slot_records removeObjectForKey:key];
    }
  }
}

NSView *prism_macos_host_get_slot_container_view(const prism_macos_host_t *host) {
  return (host != NULL) ? host->slot_container_view : nil;
}

NSView *prism_macos_host_get_overlay_view(const prism_macos_host_t *host) {
  return (host != NULL) ? host->overlay_view : nil;
}

NSView *prism_macos_host_get_slot_clip_view(
    const prism_macos_host_t *host,
    int32_t slot_id) {
  if (host == NULL || slot_id < 1 || host->slot_records == nil) {
    return nil;
  }
  PrismSlotRecord *rec = [host->slot_records objectForKey:@(slot_id)];
  return (rec != nil) ? rec.clipView : nil;
}

NSView *prism_macos_host_hit_test_logical(
    const prism_macos_host_t *host,
    double logical_x,
    double logical_y) {
  if (host == NULL || host->view == nil || host->window == nil ||
      !isfinite(logical_x) || !isfinite(logical_y)) {
    return nil;
  }
  NSPoint win_pt = window_point_from_logical(host, logical_x, logical_y);
  NSView *superv = [host->view superview];
  NSPoint pt_in_super = (superv != nil) ? [superv convertPoint:win_pt fromView:nil] : win_pt;
  return [host->view hitTest:pt_in_super];
}

int32_t prism_macos_host_send_window_mouse_down(
    prism_macos_host_t *host,
    double logical_x,
    double logical_y,
    int32_t button,
    int32_t click_count,
    int32_t modifiers) {
  if (host == NULL || host->view == nil || host->window == nil ||
      !isfinite(logical_x) || !isfinite(logical_y)) {
    return PRISM_ERR_INVALID_ARG;
  }
  @autoreleasepool {
    NSEventType etype = (button == PRISM_MOUSE_BUTTON_RIGHT) ? NSEventTypeRightMouseDown
                                                             : NSEventTypeLeftMouseDown;
    NSEvent *ev = [NSEvent mouseEventWithType:etype
                                     location:window_point_from_logical(host, logical_x, logical_y)
                                modifierFlags:ns_flags_from_modifiers(modifiers)
                                    timestamp:0.0
                                 windowNumber:[host->window windowNumber]
                                      context:nil
                                  eventNumber:0
                                   clickCount:(NSInteger)(click_count > 0 ? click_count : 1)
                                     pressure:1.0];
    host->last_ns_event_rc = PRISM_OK;
    if ([host->window isVisible]) {
      [NSApp sendEvent:ev];
      return host->last_ns_event_rc;
    }
    [NSApp sendEvent:ev];
    NSView *target = prism_macos_host_hit_test_logical(host, logical_x, logical_y);
    if (target == nil) {
      return host->last_ns_event_rc;
    }
    if (button == PRISM_MOUSE_BUTTON_RIGHT) {
      [target rightMouseDown:ev];
    } else {
      [target mouseDown:ev];
    }
    return host->last_ns_event_rc;
  }
}

/* ---- Public deferred lifecycle delegate & non-activating child NSPanel API (D-03) ---- */

void prism_macos_host_set_lifecycle_delegate(
    prism_macos_host_t *host,
    const prism_macos_host_lifecycle_delegate_t *delegate) {
  if (host == NULL) {
    return;
  }
  if (delegate == NULL) {
    memset(&host->lifecycle_delegate, 0, sizeof(host->lifecycle_delegate));
  } else {
    host->lifecycle_delegate = *delegate;
  }
}

int32_t prism_macos_host_set_close_interception(
    prism_macos_host_t *host,
    int32_t enabled) {
  if (host == NULL) {
    return PRISM_ERR_INVALID_ARG;
  }
  host->enable_close_interception = (enabled != 0) ? 1 : 0;
  host->stats.close_interception_enabled = host->enable_close_interception;
  return PRISM_OK;
}

int32_t prism_macos_host_trigger_window_should_close(prism_macos_host_t *host) {
  if (host == NULL || host->window == nil) {
    return PRISM_ERR_INVALID_ARG;
  }
  @autoreleasepool {
    id<NSWindowDelegate> del = [host->window delegate];
    if (del != nil && [del respondsToSelector:@selector(windowShouldClose:)]) {
      return [del windowShouldClose:host->window] ? 1 : 0;
    }
    return 1;
  }
}

void prism_macos_host_ensure_ns_app(int32_t is_onscreen) {
  ensure_ns_app_initialized(is_onscreen != 0 ? 1 : 0);
  if (is_onscreen != 0) {
    ensure_ns_app_regular_primed();
  }
}

void prism_macos_host_set_app_callbacks(
    prism_macos_host_t *host,
    const prism_macos_host_app_callbacks_t *callbacks) {
  if (host == NULL) {
    return;
  }
  if (callbacks == NULL) {
    memset(&host->app_callbacks, 0, sizeof(host->app_callbacks));
  } else {
    host->app_callbacks = *callbacks;
  }
}

void prism_macos_host_attach_app_run_loop(prism_macos_host_t *host) {
  if (host == NULL || host->session_closed || host->session_destroyed ||
      host->window == nil || host->view == nil || host->run_loop_driver == nil ||
      host->in_run_loop || host->in_app_run_loop) {
    return;
  }
  @autoreleasepool {
    host->in_app_run_loop = 1;
    host->stats.display_link_available = 0;
#if defined(__MAC_14_0)
    if (@available(macOS 14.0, *)) {
      if (!host->disable_display_link_for_test &&
          [host->view respondsToSelector:@selector(displayLinkWithTarget:selector:)]) {
        CADisplayLink *dl = [host->view displayLinkWithTarget:host->run_loop_driver
                                                     selector:@selector(onDisplayLink:)];
        if (dl != nil) {
          dl.paused = YES;
          [dl addToRunLoop:[NSRunLoop mainRunLoop] forMode:NSRunLoopCommonModes];
          host->display_link = dl;
          host->stats.display_link_available = 1;
        }
      }
    }
#endif
    macos_sync_focused_editor_and_blink(host);
    macos_refresh_active_timers(host);
    macos_sync_vsync_driver(host);
  }
}

void prism_macos_host_detach_app_run_loop(prism_macos_host_t *host) {
  if (host == NULL) {
    return;
  }
  @autoreleasepool {
    if (host->in_app_run_loop) {
      macos_invalidate_run_loop_timers(host, 0);
      host->in_app_run_loop = 0;
    }
  }
}

void prism_macos_host_mark_needs_frame(prism_macos_host_t *host) {
  if (host == NULL || host->session_closed || host->session_destroyed) {
    return;
  }
  host->needs_frame = 1;
  if (host->in_run_loop || host->in_app_run_loop) {
    macos_sync_vsync_driver(host);
  }
}

int32_t prism_macos_host_tick_vsync_with_recovery(
    prism_macos_host_t *host,
    int32_t *out_rendered) {
  if (out_rendered != NULL) {
    *out_rendered = 0;
  }
  if (host == NULL || host->session_closed || host->session_destroyed ||
      host->window_handle == PRISM_INVALID_WINDOW_HANDLE) {
    return PRISM_ERR_STALE_WINDOW;
  }
  @autoreleasepool {
    int32_t rc = macos_tick_vsync_with_recovery(host, out_rendered);
    macos_sync_vsync_driver(host);
    return rc;
  }
}

int32_t prism_macos_host_is_in_lifecycle_drain(const prism_macos_host_t *host) {
  return (host != NULL && host->in_lifecycle_drain != 0) ? 1 : 0;
}

int32_t prism_macos_host_is_in_window_close_delegate(const prism_macos_host_t *host) {
  return (host != NULL && host->in_window_close_delegate != 0) ? 1 : 0;
}

int32_t prism_macos_host_is_busy(const prism_macos_host_t *host) {
  if (host == NULL) {
    return 0;
  }
  if (prism_bridge_is_in_dispatch() != 0 ||
      host->in_host_callback > 0 ||
      host->in_lifecycle_drain > 0 ||
      host->in_window_close_delegate > 0) {
    return 1;
  }
  return 0;
}

int32_t prism_macos_host_needs_frame_or_timers(const prism_macos_host_t *host) {
  if (host == NULL || host->session_closed || host->session_destroyed ||
      host->window_handle == PRISM_INVALID_WINDOW_HANDLE) {
    return 0;
  }
  return (host->needs_frame != 0 || host->has_active_timers != 0 ||
          host->has_pending_deferred_key_equiv_sync != 0)
             ? 1
             : 0;
}

int32_t prism_macos_host_try_handle_key_equivalent(
    prism_macos_host_t *host,
    NSEvent *event) {
  if (host == NULL || event == nil ||
      host->session_closed || host->session_destroyed ||
      host->window_handle == PRISM_INVALID_WINDOW_HANDLE) {
    return 0;
  }
  if ([event type] != NSEventTypeKeyDown) {
    return 0;
  }
  host->stats.try_key_equiv_calls += 1;
  if (prism_macos_host_is_busy(host) != 0) {
    host->stats.try_key_equiv_busy_rejects += 1;
    return 0;
  }
  @autoreleasepool {
    int32_t mods = modifiers_from_ns_flags([event modifierFlags]);
    /*
     * N-03: Read-only match against key_equiv_dedup so that if PrismHostView
     * performKeyEquivalent: already evaluated & declined this exact event, we do
     * NOT double-dispatch it AND we preserve the dedup token for any subsequent
     * keyDown: bubbling up to PrismHostView.
     */
    if (macos_matches_key_equiv_dedup(host, event, mods)) {
      host->stats.try_key_equiv_dedup_hits += 1;
      return 0;
    }

    int32_t kind = [event isARepeat] ? PRISM_KEY_KIND_REPEAT : PRISM_KEY_KIND_DOWN;
    uint16_t stack_buf[64];
    uint16_t *heap_buf = NULL;
    prism_host_event_t ev;
    int32_t tag = PRISM_KEY_CODE_NAMED;
    int32_t arg = 0;
    int32_t ev_mods = 0;
    int32_t text_len = 0;
    uint16_t first_utf16 = 0;
    macos_build_ns_key_event(
        host,
        event,
        kind,
        stack_buf,
        &heap_buf,
        &ev,
        &tag,
        &arg,
        &ev_mods,
        &text_len,
        &first_utf16);
    host->stats.ns_key_events_handled += 1;
    host->stats.last_key_event_kind = kind;
    host->stats.last_key_event_tag = tag;
    host->stats.last_key_event_arg = arg;
    host->stats.last_key_event_mods = ev_mods;
    host->stats.last_key_event_text_len = text_len;
    host->stats.last_key_event_first_utf16 = first_utf16;

    (void)macos_sync_clock_now(host);
    /*
     * Strictly non-reentrant dispatch_event_only: NEVER render, NEVER call
     * makeFirstResponder: focus pullback, NEVER sync native slots, and NEVER
     * drain deferred lifecycle requests on this call stack!
     */
    int32_t rc = prism_bridge_window_dispatch_event_only(host->window_handle, &ev);
    free(heap_buf);
    host->last_ns_event_rc = rc;

    if (rc == PRISM_ERR_REENTRANCY) {
      host->stats.reentrancy_errors += 1;
      return 0;
    }

    int32_t handled_rc = 0;
    int32_t closed_now = 0;
    if (rc == PRISM_OK) {
      if (prism_bridge_window_is_alive(host->window_handle) == 0) {
        closed_now = 1;
      } else {
        handled_rc = prism_bridge_window_last_key_handled(host->window_handle);
      }
    }

    if (handled_rc == 1 || closed_now) {
      macos_clear_key_equiv_dedup(host);
      host->stats.try_key_equiv_handled_count += 1;
      host->needs_frame = 1;
      host->has_pending_deferred_key_equiv_sync = 1;
      (void)prism_bridge_request_frame(host->window_handle);
      if (host->in_run_loop || host->in_app_run_loop) {
        macos_sync_vsync_driver(host);
      }
      return 1;
    }

    if (rc == PRISM_OK) {
      macos_record_key_equiv_dedup(host, event, mods);
    }
    return 0;
  }
}

void prism_macos_host_set_child_popup_dismiss_observer(
    prism_macos_host_t *host,
    prism_macos_child_popup_dismiss_observer_fn observer,
    void *user_data) {
  if (host == NULL) {
    return;
  }
  host->child_popup_dismiss_observer_fn = observer;
  host->child_popup_dismiss_observer_user_data = user_data;
}

int32_t prism_macos_host_drain_deferred_lifecycle(prism_macos_host_t *host) {
  if (host == NULL) {
    return PRISM_ERR_INVALID_ARG;
  }
  if (host->in_host_callback > 0) {
    host->stats.reentrancy_errors += 1;
    return PRISM_ERR_REENTRANCY;
  }
  @autoreleasepool {
    macos_drain_deferred_lifecycle(host);
    return PRISM_OK;
  }
}

int32_t prism_macos_host_set_child_popup_anchor_rect(
    prism_macos_host_t *host,
    int32_t popup_id,
    double x,
    double y,
    double width,
    double height) {
  if (host == NULL || popup_id < 1 ||
      !isfinite(x) || !isfinite(y) || !isfinite(width) || !isfinite(height)) {
    return PRISM_ERR_INVALID_ARG;
  }
  @autoreleasepool {
    if (width <= 0.0 || height <= 0.0) {
      if (host->child_popup_anchors != nil) {
        [host->child_popup_anchors removeObjectForKey:@(popup_id)];
      }
      return PRISM_OK;
    }
    if (host->child_popup_anchors == nil) {
      host->child_popup_anchors = [[NSMutableDictionary alloc] init];
    }
    NSRect anchor = NSMakeRect((CGFloat)x, (CGFloat)y, (CGFloat)width, (CGFloat)height);
    host->child_popup_anchors[@(popup_id)] = [NSValue valueWithRect:anchor];
    return PRISM_OK;
  }
}

int32_t prism_macos_host_get_child_popup_screen_rect(
    const prism_macos_host_t *host,
    int32_t popup_id,
    prism_rect_t *out_rect) {
  if (host == NULL || out_rect == NULL || popup_id < 1) {
    return PRISM_ERR_INVALID_ARG;
  }
  if (host->child_popups == nil) {
    return PRISM_ERR_NOT_AVAILABLE;
  }
  PrismChildPopupRecord *rec = host->child_popups[@(popup_id)];
  if (rec == nil || rec.panel == nil) {
    return PRISM_ERR_NOT_AVAILABLE;
  }
  NSRect f = [rec.panel frame];
  out_rect->x = (double)f.origin.x;
  out_rect->y = (double)f.origin.y;
  out_rect->width = (double)f.size.width;
  out_rect->height = (double)f.size.height;
  return PRISM_OK;
}

int32_t prism_macos_host_child_popup_is_visible(
    const prism_macos_host_t *host,
    int32_t popup_id) {
  if (host == NULL || popup_id < 1 || host->child_popups == nil) {
    return 0;
  }
  PrismChildPopupRecord *rec = host->child_popups[@(popup_id)];
  return (rec != nil && rec.panel != nil && rec.visible != 0) ? 1 : 0;
}

int32_t prism_macos_host_destroy_child_popup(
    prism_macos_host_t *host,
    int32_t popup_id) {
  if (host == NULL || popup_id < 1) {
    return PRISM_ERR_INVALID_ARG;
  }
  if (host->child_popups == nil) {
    return PRISM_ERR_NOT_AVAILABLE;
  }
  PrismChildPopupRecord *rec = host->child_popups[@(popup_id)];
  if (rec == nil) {
    return PRISM_ERR_NOT_AVAILABLE;
  }
  @autoreleasepool {
    if (rec.panel != nil) {
      if (host->window != nil && [[host->window childWindows] containsObject:rec.panel]) {
        [host->window removeChildWindow:rec.panel];
      }
      [rec.panel orderOut:nil];
      [rec.panel setContentView:nil];
      [rec.panel close];
      rec.panel = nil;
    }
    if (rec.contentView != nil) {
      [rec.contentView removeFromSuperview];
      rec.contentView = nil;
    }
    rec.visible = 0;
    [host->child_popups removeObjectForKey:@(popup_id)];
    if (host->child_popup_anchors != nil) {
      [host->child_popup_anchors removeObjectForKey:@(popup_id)];
    }
    macos_sync_child_popup_local_monitor(host);
  }
  return PRISM_OK;
}

int32_t prism_macos_host_global_child_popup_live_count(void) {
  return atomic_load(&g_prism_macos_child_popup_live);
}

NSView *prism_macos_host_get_child_popup_content_view(
    const prism_macos_host_t *host,
    int32_t popup_id) {
  if (host == NULL || popup_id < 1 || host->child_popups == nil) {
    return nil;
  }
  PrismChildPopupRecord *rec = host->child_popups[@(popup_id)];
  return (rec != nil) ? rec.contentView : nil;
}

NSPanel *prism_macos_host_get_child_popup_panel(
    const prism_macos_host_t *host,
    int32_t popup_id) {
  if (host == NULL || popup_id < 1 || host->child_popups == nil) {
    return nil;
  }
  PrismChildPopupRecord *rec = host->child_popups[@(popup_id)];
  return (rec != nil) ? rec.panel : nil;
}

int32_t prism_macos_host_send_screen_mouse_down(
    prism_macos_host_t *host,
    double screen_x,
    double screen_y,
    int32_t button,
    int32_t click_count,
    int32_t modifiers) {
  if (host == NULL || !isfinite(screen_x) || !isfinite(screen_y)) {
    return PRISM_ERR_INVALID_ARG;
  }
  @autoreleasepool {
    NSEventType etype = NSEventTypeLeftMouseDown;
    if (button == PRISM_MOUSE_BUTTON_RIGHT) {
      etype = NSEventTypeRightMouseDown;
    } else if (button == PRISM_MOUSE_BUTTON_MIDDLE ||
               button == PRISM_MOUSE_BUTTON_BACK ||
               button == PRISM_MOUSE_BUTTON_FORWARD) {
      etype = NSEventTypeOtherMouseDown;
    }
    NSPoint screen_pt = NSMakePoint((CGFloat)screen_x, (CGFloat)screen_y);
    NSWindow *target_win = nil;
    if (host->child_popups != nil) {
      for (PrismChildPopupRecord *rec in [host->child_popups allValues]) {
        if (rec.visible && rec.panel != nil && NSPointInRect(screen_pt, [rec.panel frame])) {
          target_win = rec.panel;
          break;
        }
      }
    }
    if (target_win == nil && host->window != nil &&
        NSPointInRect(screen_pt, [host->window frame])) {
      target_win = host->window;
    }
    NSPoint loc = screen_pt;
    NSInteger win_num = 0;
    if (target_win != nil) {
      NSRect wr = [target_win convertRectFromScreen:NSMakeRect(screen_pt.x, screen_pt.y, 0.0, 0.0)];
      loc = wr.origin;
      win_num = [target_win windowNumber];
    }
    NSEvent *ev = [NSEvent mouseEventWithType:etype
                                     location:loc
                                modifierFlags:ns_flags_from_modifiers(modifiers)
                                    timestamp:0.0
                                 windowNumber:win_num
                                      context:nil
                                  eventNumber:0
                                   clickCount:(NSInteger)(click_count > 0 ? click_count : 1)
                                     pressure:1.0];
    host->last_ns_event_rc = PRISM_OK;
    [NSApp sendEvent:ev];
    return host->last_ns_event_rc;
  }
}

int32_t prism_macos_host_send_window_mouse_up(
    prism_macos_host_t *host,
    double logical_x,
    double logical_y,
    int32_t button,
    int32_t click_count,
    int32_t modifiers) {
  if (host == NULL || host->view == nil || host->window == nil ||
      !isfinite(logical_x) || !isfinite(logical_y)) {
    return PRISM_ERR_INVALID_ARG;
  }
  @autoreleasepool {
    NSEventType etype = (button == PRISM_MOUSE_BUTTON_RIGHT) ? NSEventTypeRightMouseUp
                                                             : NSEventTypeLeftMouseUp;
    NSEvent *ev = [NSEvent mouseEventWithType:etype
                                     location:window_point_from_logical(host, logical_x, logical_y)
                                modifierFlags:ns_flags_from_modifiers(modifiers)
                                    timestamp:0.0
                                 windowNumber:[host->window windowNumber]
                                      context:nil
                                  eventNumber:0
                                   clickCount:(NSInteger)(click_count > 0 ? click_count : 1)
                                     pressure:0.0];
    host->last_ns_event_rc = PRISM_OK;
    NSView *target = prism_macos_host_hit_test_logical(host, logical_x, logical_y);
    if (target == nil) {
      return PRISM_OK;
    }
    if (button == PRISM_MOUSE_BUTTON_RIGHT) {
      [target rightMouseUp:ev];
    } else {
      [target mouseUp:ev];
    }
    return host->last_ns_event_rc;
  }
}

int32_t prism_macos_host_rasterize_commit_for_test(
    prism_macos_host_t *host,
    const prism_frame_commit_view_t *commit) {
  if (host == NULL || commit == NULL) {
    return PRISM_ERR_INVALID_ARG;
  }
  @autoreleasepool {
    return rasterize_commit_to_backing(host, commit);
  }
}

int32_t prism_macos_host_register_image_rgba8(
    prism_macos_host_t *host,
    int32_t width,
    int32_t height,
    const uint8_t *rgba8_pixels,
    int32_t stride_bytes,
    int32_t *out_image_id) {
  if (host == NULL) {
    return PRISM_ERR_INVALID_ARG;
  }
  int32_t rc = prism_image_pool_register_rgba8(
      &host->image_pool, width, height, rgba8_pixels, stride_bytes, out_image_id);
  if (rc == PRISM_OK) {
    atomic_fetch_add(&g_prism_macos_image_entry_live, 1);
  }
  return rc;
}

int32_t prism_macos_host_register_image_rgba8_with_id(
    prism_macos_host_t *host,
    int32_t image_id,
    int32_t width,
    int32_t height,
    const uint8_t *rgba8_pixels,
    int32_t stride_bytes) {
  if (host == NULL) {
    return PRISM_ERR_INVALID_ARG;
  }
  int32_t rc = prism_image_pool_register_rgba8_with_id(
      &host->image_pool, image_id, width, height, rgba8_pixels, stride_bytes);
  if (rc == PRISM_OK) {
    atomic_fetch_add(&g_prism_macos_image_entry_live, 1);
  }
  return rc;
}

int32_t prism_macos_host_release_image(
    prism_macos_host_t *host,
    int32_t image_id) {
  if (host == NULL) {
    return PRISM_ERR_INVALID_ARG;
  }
  int32_t rc = prism_image_pool_release(&host->image_pool, image_id);
  if (rc == PRISM_OK) {
    atomic_fetch_sub(&g_prism_macos_image_entry_live, 1);
  }
  return rc;
}

size_t prism_macos_host_image_live_count(const prism_macos_host_t *host) {
  return (host != NULL) ? prism_image_pool_live_count(&host->image_pool) : 0;
}

int32_t prism_macos_host_global_image_live_count(void) {
  return atomic_load(&g_prism_macos_image_entry_live);
}

int32_t prism_macos_host_global_cg_image_live_count(void) {
  return atomic_load(&g_prism_macos_image_cg_live);
}

int32_t prism_macos_host_apply_image_update_for_test(
    prism_macos_host_t *host,
    const uint8_t *update_bytes,
    int32_t update_len) {
  if (host == NULL) {
    return PRISM_ERR_INVALID_ARG;
  }
  return macos_apply_image_update_wire(host, update_bytes, update_len);
}

int32_t prism_macos_host_get_image_pixel_for_test(
    const prism_macos_host_t *host,
    int32_t image_id,
    int32_t x,
    int32_t y,
    uint8_t out_rgba[4]) {
  if (host == NULL || out_rgba == NULL || image_id < PRISM_IMAGE_ID_MIN || x < 0 || y < 0) {
    return PRISM_ERR_INVALID_ARG;
  }
  const prism_image_view_t *iv = prism_image_pool_get(&host->image_pool, image_id);
  if (iv == NULL || iv->rgba8_pixels == NULL || x >= iv->width || y >= iv->height) {
    return PRISM_ERR_NOT_AVAILABLE;
  }
  const uint8_t *px =
      iv->rgba8_pixels + (size_t)y * (size_t)iv->stride_bytes + (size_t)x * 4U;
  out_rgba[0] = px[0];
  out_rgba[1] = px[1];
  out_rgba[2] = px[2];
  out_rgba[3] = px[3];
  return PRISM_OK;
}

int32_t prism_macos_host_find_drawn_text_id_ascii(
    const prism_macos_host_t *host,
    const char *ascii) {
  if (host == NULL || ascii == NULL) {
    return 0;
  }
  for (int32_t i = 0; i < host->last_drawn_count; i++) {
    int32_t id = host->last_drawn_ids[i];
    const prism_macos_shaped_text_t *shaped =
        (const prism_macos_shaped_text_t *)prism_text_pool_get(&host->text_pool, id);
    if (prism_macos_text_equals_ascii(shaped, ascii)) {
      return id;
    }
  }
  for (int32_t i = 0; i < host->last_overlay_drawn_count; i++) {
    int32_t id = host->last_overlay_drawn_ids[i];
    const prism_macos_shaped_text_t *shaped =
        (const prism_macos_shaped_text_t *)prism_text_pool_get(&host->text_pool, id);
    if (prism_macos_text_equals_ascii(shaped, ascii)) {
      return id;
    }
  }
  return 0;
}

int prism_macos_host_last_retired_contains(
    const prism_macos_host_t *host,
    int32_t shaped_text_id) {
  if (host == NULL || shaped_text_id < PRISM_SHAPED_TEXT_ID_MIN) {
    return 0;
  }
  for (int32_t i = 0; i < host->last_ret_count; i++) {
    if (host->last_ret_ids[i] == shaped_text_id) {
      return 1;
    }
  }
  return 0;
}

int prism_macos_host_last_acquired_contains(
    const prism_macos_host_t *host,
    int32_t shaped_text_id) {
  if (host == NULL || shaped_text_id < PRISM_SHAPED_TEXT_ID_MIN) {
    return 0;
  }
  for (int32_t i = 0; i < host->last_acq_count; i++) {
    if (host->last_acq_ids[i] == shaped_text_id) {
      return 1;
    }
  }
  return 0;
}

int prism_macos_host_get_text_holders(
    const prism_macos_host_t *host,
    int32_t shaped_text_id,
    prism_text_holder_counts_t *out_counts) {
  if (host == NULL) {
    return 0;
  }
  return prism_text_pool_get_holders(&host->text_pool, shaped_text_id, out_counts);
}

int32_t prism_macos_host_close_window(
    prism_macos_host_t *host,
    prism_session_diagnostics_t *out_diag) {
  if (host == NULL) {
    return PRISM_ERR_INVALID_ARG;
  }
  @autoreleasepool {
    int32_t rc = PRISM_OK;
    if (!host->session_destroyed && host->window_handle != PRISM_INVALID_WINDOW_HANDLE) {
      rc = prism_bridge_window_destroy(host->window_handle);
      macos_finalize_closed_session(host);
    }
    if (out_diag != NULL) {
      if (host->has_cached_final_diag) {
        *out_diag = host->cached_final_diag;
      } else if (host->window_handle != PRISM_INVALID_WINDOW_HANDLE) {
        (void)prism_bridge_window_get_diagnostics(host->window_handle, out_diag);
      }
    }
    prism_macos_a11y_teardown_tree(host->a11y);
    prism_macos_menu_teardown(host->menu);
    teardown_appkit_and_backing(host);
    return rc;
  }
}

size_t prism_macos_host_destroy(
    prism_macos_host_t *host,
    prism_session_diagnostics_t *out_final_diag,
    prism_macos_host_stats_t *out_final_stats) {
  if (host == NULL) {
    return 0;
  }
  @autoreleasepool {
    if (host->app_callbacks.on_window_will_destroy != NULL) {
      void (*will_destroy)(void *, prism_macos_host_t *) = host->app_callbacks.on_window_will_destroy;
      void *ud = host->app_callbacks.user_data;
      memset(&host->app_callbacks, 0, sizeof(host->app_callbacks));
      will_destroy(ud, host);
    }
    (void)prism_macos_host_close_window(host, out_final_diag);

    if (host->has_staged_commit) {
      (void)prism_text_pool_cancel_candidate(&host->text_pool, &host->staged_commit);
      host->has_staged_commit = 0;
      macos_clear_staged_buffer(host);
    }
    if (host->has_staged_overlay_commit) {
      (void)prism_text_pool_cancel_candidate(&host->text_pool, &host->staged_overlay_commit);
      host->has_staged_overlay_commit = 0;
      macos_clear_staged_overlay_buffer(host);
    }

    size_t remaining_images = prism_image_pool_live_count(&host->image_pool);
    prism_image_pool_clear(&host->image_pool);
    if (remaining_images > 0) {
      atomic_fetch_sub(&g_prism_macos_image_entry_live, (int32_t)remaining_images);
    }

    if (out_final_stats != NULL) {
      *out_final_stats = prism_macos_host_get_stats(host);
    }

    (void)prism_image_pool_deinit(&host->image_pool);
    prism_macos_a11y_destroy(host->a11y);
    host->a11y = NULL;
    prism_macos_menu_destroy(host->menu);
    host->menu = NULL;
    prism_macos_video_destroy(host->video);
    host->video = NULL;

    /* Free ticket arrays without silently calling end_gpu_flight so leaks are accurately reported. */
    for (size_t i = 0; i < host->gpu_flight_count; i++) {
      free(host->gpu_flights[i].drawn_ids);
      host->gpu_flights[i].drawn_ids = NULL;
      host->gpu_flights[i].drawn_count = 0;
    }
    free(host->gpu_flights);
    host->gpu_flights = NULL;
    host->gpu_flight_count = 0;
    host->gpu_flight_cap = 0;

    free(host->last_acq_ids);
    host->last_acq_ids = NULL;
    host->last_acq_count = 0;
    host->last_acq_cap = 0;

    free(host->last_ret_ids);
    host->last_ret_ids = NULL;
    host->last_ret_count = 0;
    host->last_ret_cap = 0;

    free(host->last_drawn_ids);
    host->last_drawn_ids = NULL;
    host->last_drawn_count = 0;
    host->last_drawn_cap = 0;

    free(host->last_overlay_drawn_ids);
    host->last_overlay_drawn_ids = NULL;
    host->last_overlay_drawn_count = 0;
    host->last_overlay_drawn_cap = 0;

    prism_native_slot_tree_destroy(&host->native_slot_tree);
    macos_discard_deferred_lifecycle_queue(host);

    size_t leaked = prism_text_pool_deinit(&host->text_pool);
    free(host);
    return leaked;
  }
}
