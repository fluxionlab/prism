#include "prism_spine_bridge.h"

#include <stdlib.h>
#include <string.h>

#include "moonbit.h"

/* Q-01 compatibility symbols exported by src/spine_native via #export_name */
extern int32_t prism_spine_create(
    int32_t app_kind,
    double width,
    double height,
    double scale_factor);
extern int32_t prism_spine_create_utf16_probe(
    double width,
    double height,
    double scale_factor);
extern int32_t prism_spine_render_frame(int32_t session_id);
extern int32_t prism_spine_dispatch_event_wire(
    int32_t session_id,
    moonbit_bytes_t event_bytes);
extern int32_t prism_spine_destroy(int32_t session_id);
extern int32_t prism_spine_query_diagnostics(int32_t session_id);
extern int32_t prism_spine_query_last_stats(int32_t session_id);
extern int32_t prism_spine_active_session_count(void);

/* Q-02 multi-window generational symbols exported by src/spine_native via #export_name */
extern uint64_t prism_window_create(
    int32_t app_kind,
    double width,
    double height,
    double scale_factor);
extern uint64_t prism_window_create_app(
    double width,
    double height,
    double scale_factor);
extern uint64_t prism_window_create_utf16_probe(
    double width,
    double height,
    double scale_factor);
extern uint64_t prism_window_create_with_platform(
    int32_t app_kind,
    double width,
    double height,
    double scale_factor,
    int32_t platform_tag);
extern uint64_t prism_window_create_app_with_platform(
    double width,
    double height,
    double scale_factor,
    int32_t platform_tag);
extern uint64_t prism_window_create_with_token(
    int32_t app_kind,
    double width,
    double height,
    double scale_factor,
    int32_t platform_tag,
    uint64_t spawn_token);
extern uint64_t prism_window_create_app_with_token(
    double width,
    double height,
    double scale_factor,
    int32_t platform_tag,
    uint64_t spawn_token);
extern uint64_t prism_window_create_platform_probe_with_platform(
    double width,
    double height,
    double scale_factor,
    int32_t platform_tag);
extern int32_t prism_window_render_frame(uint64_t window_handle);
extern int32_t prism_window_dispatch_event_wire(
    uint64_t window_handle,
    moonbit_bytes_t event_bytes);
extern int32_t prism_window_dispatch_event_only_wire(
    uint64_t window_handle,
    moonbit_bytes_t event_bytes);
extern int32_t prism_window_ack_frame(uint64_t window_handle, int32_t frame_seq);
extern int32_t prism_window_reject_frame(uint64_t window_handle, int32_t frame_seq);
extern int32_t prism_window_set_split_overlay_plane(uint64_t window_handle, int32_t enabled);
extern int32_t prism_window_ack_overlay_frame(uint64_t window_handle, int32_t frame_seq);
extern int32_t prism_window_reject_overlay_frame(uint64_t window_handle, int32_t frame_seq);
extern int32_t prism_window_hit_test_overlay(uint64_t window_handle, double logical_x, double logical_y);
extern int32_t prism_window_surface_lost(uint64_t window_handle);
extern int32_t prism_window_destroy(uint64_t window_handle);
extern int32_t prism_window_query_diagnostics(uint64_t window_handle);
extern int32_t prism_window_query_last_stats(uint64_t window_handle);
extern int32_t prism_window_active_count(void);
extern int32_t prism_runtime_is_clean(void);

/* Q-05 non-reentrant interaction & workspace query symbols exported by src/spine_native */
extern int32_t prism_window_set_platform(uint64_t window_handle, int32_t platform_tag);
extern int32_t prism_window_query_interaction_state(uint64_t window_handle);
extern int32_t prism_window_query_ime_rect_for_range(
    uint64_t window_handle,
    int32_t start,
    int32_t len);
extern int32_t prism_window_query_ime_substring(
    uint64_t window_handle,
    int32_t start,
    int32_t len);
extern int32_t prism_window_query_workspace_snapshot(uint64_t window_handle);
extern int32_t prism_window_request_a11y_full_reset(uint64_t window_handle);
extern int32_t prism_window_request_menu_full_reset(uint64_t window_handle);
extern int32_t prism_window_request_image_full_reset(uint64_t window_handle);
extern int32_t prism_window_request_native_slot_full_reset(uint64_t window_handle);
extern uint64_t prism_window_create_image_probe(
    double width,
    double height,
    double scale_factor);
extern int32_t prism_window_register_image_rgba8(
    uint64_t window_handle,
    int32_t image_id,
    int32_t width,
    int32_t height,
    int32_t stride,
    moonbit_bytes_t pixel_bytes);
extern int32_t prism_window_register_image_encoded(
    uint64_t window_handle,
    int32_t image_id,
    moonbit_bytes_t encoded_bytes);
extern int32_t prism_window_register_image_file(
    uint64_t window_handle,
    int32_t image_id,
    moonbit_bytes_t path_utf16_le);
extern int32_t prism_window_update_image_rgba8(
    uint64_t window_handle,
    int32_t image_id,
    int32_t width,
    int32_t height,
    int32_t stride,
    moonbit_bytes_t pixel_bytes);
extern int32_t prism_window_update_image_encoded(
    uint64_t window_handle,
    int32_t image_id,
    moonbit_bytes_t encoded_bytes);
extern int32_t prism_window_update_image_file(
    uint64_t window_handle,
    int32_t image_id,
    moonbit_bytes_t path_utf16_le);
extern int32_t prism_window_release_image(
    uint64_t window_handle,
    int32_t image_id);
extern int32_t prism_window_query_drag_feedback(uint64_t window_handle);
extern uint64_t prism_window_create_clock_probe_with_platform(
    double width,
    double height,
    double scale_factor,
    int32_t platform_tag);
extern uint64_t prism_window_create_wake_lifecycle_probe(
    double width,
    double height,
    double scale_factor);
extern uint64_t prism_window_create_native_slot_probe(
    double width,
    double height,
    double scale_factor);
extern uint64_t prism_window_create_sandwich_probe(
    double width,
    double height,
    double scale_factor);
extern int32_t prism_window_is_alive(uint64_t window_handle);
extern int32_t prism_query_initial_window_config(void);
extern int32_t prism_probe_configure_external_app(int32_t mode);
extern int32_t prism_window_advance_clock(uint64_t window_handle, int64_t now_ms);
extern int32_t prism_window_has_active_timers(uint64_t window_handle);
extern int32_t prism_window_last_key_handled(uint64_t window_handle);

static int32_t g_runtime_initialized = 0;
static int32_t g_in_spine_call_depth = 0;
static prism_bridge_rc_stats_t g_rc_stats = {0, 0, 0, 0};

#define PRISM_SPINE_CALL_I32(out_var, expr) \
  do {                                      \
    g_in_spine_call_depth += 1;             \
    int32_t _prism_spine_rc_ = (expr);      \
    g_in_spine_call_depth -= 1;             \
    (out_var) = _prism_spine_rc_;           \
  } while (0)

#define PRISM_SPINE_CALL_U64(out_var, expr) \
  do {                                      \
    g_in_spine_call_depth += 1;             \
    uint64_t _prism_spine_u64_ = (expr);    \
    g_in_spine_call_depth -= 1;             \
    (out_var) = _prism_spine_u64_;          \
  } while (0)

/* ---- Multi-window per-handle routing table ---- */

typedef struct window_route_entry {
  uint64_t window_handle;
  prism_window_callbacks_t callbacks;
  int32_t has_interaction;
  prism_window_interaction_callbacks_t interaction;
  int32_t has_a11y;
  prism_window_a11y_callbacks_t a11y;
  int32_t has_shell;
  prism_window_shell_callbacks_t shell;
  int32_t has_image;
  prism_window_image_callbacks_t image;
  int32_t has_overlay;
  int32_t split_overlay_plane;
  prism_window_overlay_callbacks_t overlay;
  int32_t has_lifecycle;
  prism_window_lifecycle_callbacks_t lifecycle;
  int32_t has_native_slot;
  prism_window_native_slot_callbacks_t native_slot;
} window_route_entry_t;

static window_route_entry_t *g_routes = NULL;
static size_t g_route_count = 0;
static size_t g_route_capacity = 0;
static int32_t g_window_router_initialized = 0;
static prism_window_router_stats_t g_router_stats = {0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0};

static window_route_entry_t *find_route(uint64_t window_handle) {
  if (window_handle == PRISM_INVALID_WINDOW_HANDLE) {
    return NULL;
  }
  for (size_t i = 0; i < g_route_count; i++) {
    if (g_routes[i].window_handle == window_handle) {
      return &g_routes[i];
    }
  }
  return NULL;
}

static int32_t router_measure_text(
    void *user_data,
    uint64_t window_handle,
    const uint16_t *text_utf16,
    int32_t text_utf16_len,
    const uint16_t *font_family_utf16,
    int32_t font_family_utf16_len,
    const prism_text_measure_params_t *params,
    prism_text_measure_result_t *out_result) {
  (void)user_data;
  window_route_entry_t *entry = find_route(window_handle);
  if (entry == NULL || entry->callbacks.measure_text == NULL) {
    g_router_stats.dropped_measure_callbacks += 1;
    return PRISM_ERR_STALE_WINDOW;
  }
  return entry->callbacks.measure_text(
      entry->callbacks.user_data,
      window_handle,
      text_utf16,
      text_utf16_len,
      font_family_utf16,
      font_family_utf16_len,
      params,
      out_result);
}

static void router_release_layout_text(
    void *user_data,
    uint64_t window_handle,
    int32_t shaped_text_id) {
  (void)user_data;
  window_route_entry_t *entry = find_route(window_handle);
  if (entry == NULL || entry->callbacks.release_layout_text == NULL) {
    g_router_stats.dropped_release_callbacks += 1;
    return;
  }
  entry->callbacks.release_layout_text(
      entry->callbacks.user_data,
      window_handle,
      shaped_text_id);
}

static void router_on_frame_commit(
    void *user_data,
    uint64_t window_handle,
    const uint8_t *commit_bytes,
    int32_t commit_len) {
  (void)user_data;
  window_route_entry_t *entry = find_route(window_handle);
  if (entry == NULL || entry->callbacks.on_frame_commit == NULL) {
    g_router_stats.dropped_commit_callbacks += 1;
    return;
  }
  entry->callbacks.on_frame_commit(
      entry->callbacks.user_data,
      window_handle,
      commit_bytes,
      commit_len);
}

static void router_on_a11y_update(
    void *user_data,
    uint64_t window_handle,
    const uint8_t *update_bytes,
    int32_t update_len) {
  (void)user_data;
  window_route_entry_t *entry = find_route(window_handle);
  if (entry == NULL) {
    g_router_stats.dropped_a11y_callbacks += 1;
    return;
  }
  if (!entry->has_a11y || entry->a11y.on_a11y_update == NULL) {
    return;
  }
  entry->a11y.on_a11y_update(
      entry->a11y.user_data,
      window_handle,
      update_bytes,
      update_len);
}

static void router_on_menu_update(
    void *user_data,
    uint64_t window_handle,
    const uint8_t *update_bytes,
    int32_t update_len) {
  (void)user_data;
  window_route_entry_t *entry = find_route(window_handle);
  if (entry == NULL) {
    g_router_stats.dropped_menu_callbacks += 1;
    return;
  }
  if (!entry->has_shell || entry->shell.on_menu_update == NULL) {
    return;
  }
  entry->shell.on_menu_update(
      entry->shell.user_data,
      window_handle,
      update_bytes,
      update_len);
}

static void router_on_image_update(
    void *user_data,
    uint64_t window_handle,
    const uint8_t *update_bytes,
    int32_t update_len) {
  (void)user_data;
  window_route_entry_t *entry = find_route(window_handle);
  if (entry == NULL) {
    g_router_stats.dropped_image_callbacks += 1;
    return;
  }
  if (!entry->has_image || entry->image.on_image_update == NULL) {
    return;
  }
  entry->image.on_image_update(
      entry->image.user_data,
      window_handle,
      update_bytes,
      update_len);
}

static void router_on_overlay_frame_commit(
    void *user_data,
    uint64_t window_handle,
    const uint8_t *commit_bytes,
    int32_t commit_len) {
  (void)user_data;
  window_route_entry_t *entry = find_route(window_handle);
  if (entry == NULL || !entry->has_overlay || entry->overlay.on_overlay_frame_commit == NULL) {
    g_router_stats.dropped_overlay_callbacks += 1;
    return;
  }
  entry->overlay.on_overlay_frame_commit(
      entry->overlay.user_data,
      window_handle,
      commit_bytes,
      commit_len);
}

static void router_on_native_slot_update(
    void *user_data,
    uint64_t window_handle,
    const uint8_t *update_bytes,
    int32_t update_len) {
  (void)user_data;
  window_route_entry_t *entry = find_route(window_handle);
  if (entry == NULL) {
    g_router_stats.dropped_native_slot_callbacks += 1;
    return;
  }
  if (!entry->has_native_slot || entry->native_slot.on_native_slot_update == NULL) {
    return;
  }
  entry->native_slot.on_native_slot_update(
      entry->native_slot.user_data,
      window_handle,
      update_bytes,
      update_len);
}

static int32_t router_request_open_window(
    void *user_data,
    uint64_t window_handle,
    int32_t app_kind,
    double width,
    double height,
    const uint16_t *title_utf16,
    int32_t title_utf16_len,
    uint32_t flags) {
  (void)user_data;
  window_route_entry_t *entry = find_route(window_handle);
  if (entry == NULL) {
    g_router_stats.dropped_lifecycle_callbacks += 1;
    return PRISM_ERR_STALE_WINDOW;
  }
  if (!entry->has_lifecycle || entry->lifecycle.request_open_window == NULL) {
    return PRISM_ERR_NO_VTABLE;
  }
  return entry->lifecycle.request_open_window(
      entry->lifecycle.user_data,
      window_handle,
      app_kind,
      width,
      height,
      title_utf16,
      title_utf16_len,
      flags);
}

static int32_t router_request_open_child_popup(
    void *user_data,
    uint64_t parent_window_handle,
    int32_t popup_id,
    double x,
    double y,
    double width,
    double height,
    uint32_t flags) {
  (void)user_data;
  window_route_entry_t *entry = find_route(parent_window_handle);
  if (entry == NULL) {
    g_router_stats.dropped_lifecycle_callbacks += 1;
    return PRISM_ERR_STALE_WINDOW;
  }
  if (!entry->has_lifecycle || entry->lifecycle.request_open_child_popup == NULL) {
    return PRISM_ERR_NO_VTABLE;
  }
  return entry->lifecycle.request_open_child_popup(
      entry->lifecycle.user_data,
      parent_window_handle,
      popup_id,
      x,
      y,
      width,
      height,
      flags);
}

static int32_t router_request_update_child_popup_frame(
    void *user_data,
    uint64_t parent_window_handle,
    int32_t popup_id,
    double x,
    double y,
    double width,
    double height,
    int32_t visible) {
  (void)user_data;
  window_route_entry_t *entry = find_route(parent_window_handle);
  if (entry == NULL) {
    g_router_stats.dropped_lifecycle_callbacks += 1;
    return PRISM_ERR_STALE_WINDOW;
  }
  if (!entry->has_lifecycle || entry->lifecycle.request_update_child_popup_frame == NULL) {
    return PRISM_ERR_NO_VTABLE;
  }
  return entry->lifecycle.request_update_child_popup_frame(
      entry->lifecycle.user_data,
      parent_window_handle,
      popup_id,
      x,
      y,
      width,
      height,
      visible);
}

static int32_t router_request_set_window_title(
    void *user_data,
    uint64_t window_handle,
    const uint16_t *title_utf16,
    int32_t title_utf16_len) {
  (void)user_data;
  window_route_entry_t *entry = find_route(window_handle);
  if (entry == NULL) {
    g_router_stats.dropped_lifecycle_callbacks += 1;
    return PRISM_ERR_STALE_WINDOW;
  }
  if (!entry->has_lifecycle || entry->lifecycle.request_set_window_title == NULL) {
    return PRISM_ERR_NO_VTABLE;
  }
  return entry->lifecycle.request_set_window_title(
      entry->lifecycle.user_data,
      window_handle,
      title_utf16,
      title_utf16_len);
}

static int32_t router_request_close_window(
    void *user_data,
    uint64_t window_handle,
    int32_t force) {
  (void)user_data;
  window_route_entry_t *entry = find_route(window_handle);
  if (entry == NULL) {
    g_router_stats.dropped_lifecycle_callbacks += 1;
    return PRISM_ERR_STALE_WINDOW;
  }
  if (!entry->has_lifecycle || entry->lifecycle.request_close_window == NULL) {
    return PRISM_ERR_NO_VTABLE;
  }
  return entry->lifecycle.request_close_window(
      entry->lifecycle.user_data,
      window_handle,
      force);
}

static int32_t router_request_set_window_appearance(
    void *user_data,
    uint64_t window_handle,
    int32_t appearance_tag) {
  (void)user_data;
  window_route_entry_t *entry = find_route(window_handle);
  if (entry == NULL) {
    g_router_stats.dropped_lifecycle_callbacks += 1;
    return PRISM_ERR_STALE_WINDOW;
  }
  if (!entry->has_lifecycle || entry->lifecycle.request_set_window_appearance == NULL) {
    return PRISM_ERR_NO_VTABLE;
  }
  return entry->lifecycle.request_set_window_appearance(
      entry->lifecycle.user_data,
      window_handle,
      appearance_tag);
}

static int32_t router_request_open_window_with_token(
    void *user_data,
    uint64_t window_handle,
    int32_t app_kind,
    double width,
    double height,
    const uint16_t *title_utf16,
    int32_t title_utf16_len,
    uint32_t flags,
    uint64_t spawn_token) {
  (void)user_data;
  window_route_entry_t *entry = find_route(window_handle);
  if (entry == NULL) {
    g_router_stats.dropped_lifecycle_callbacks += 1;
    return PRISM_ERR_STALE_WINDOW;
  }
  if (!entry->has_lifecycle) {
    return PRISM_ERR_NO_VTABLE;
  }
  if (entry->lifecycle.request_open_window_with_token != NULL) {
    return entry->lifecycle.request_open_window_with_token(
        entry->lifecycle.user_data,
        window_handle,
        app_kind,
        width,
        height,
        title_utf16,
        title_utf16_len,
        flags,
        spawn_token);
  }
  if (entry->lifecycle.request_open_window != NULL) {
    return entry->lifecycle.request_open_window(
        entry->lifecycle.user_data,
        window_handle,
        app_kind,
        width,
        height,
        title_utf16,
        title_utf16_len,
        flags);
  }
  return PRISM_ERR_NO_VTABLE;
}

static int32_t router_request_raise_window(
    void *user_data,
    uint64_t window_handle,
    uint64_t target_window_handle) {
  (void)user_data;
  window_route_entry_t *entry = find_route(window_handle);
  if (entry == NULL) {
    g_router_stats.dropped_lifecycle_callbacks += 1;
    return PRISM_ERR_STALE_WINDOW;
  }
  if (!entry->has_lifecycle || entry->lifecycle.request_raise_window == NULL) {
    return PRISM_ERR_NO_VTABLE;
  }
  return entry->lifecycle.request_raise_window(
      entry->lifecycle.user_data,
      window_handle,
      target_window_handle);
}

static int32_t router_request_focus_native_slot(
    void *user_data,
    uint64_t window_handle,
    int32_t slot_id) {
  (void)user_data;
  window_route_entry_t *entry = find_route(window_handle);
  if (entry == NULL) {
    g_router_stats.dropped_lifecycle_callbacks += 1;
    return PRISM_ERR_STALE_WINDOW;
  }
  if (!entry->has_lifecycle || entry->lifecycle.request_focus_native_slot == NULL) {
    return PRISM_ERR_NO_VTABLE;
  }
  return entry->lifecycle.request_focus_native_slot(
      entry->lifecycle.user_data,
      window_handle,
      slot_id);
}

static int32_t router_caret_rect(
    void *user_data,
    uint64_t window_handle,
    int32_t shaped_text_id,
    int32_t utf16_offset,
    int32_t *out_valid,
    prism_rect_t *out_rect) {
  (void)user_data;
  window_route_entry_t *entry = find_route(window_handle);
  if (entry == NULL) {
    return PRISM_ERR_STALE_WINDOW;
  }
  if (!entry->has_interaction || entry->interaction.caret_rect == NULL) {
    return PRISM_ERR_NO_VTABLE;
  }
  return entry->interaction.caret_rect(
      entry->interaction.user_data,
      window_handle,
      shaped_text_id,
      utf16_offset,
      out_valid,
      out_rect);
}

static int32_t router_selection_rects(
    void *user_data,
    uint64_t window_handle,
    int32_t shaped_text_id,
    int32_t start_utf16,
    int32_t end_utf16,
    prism_rect_t *out_rects,
    int32_t max_rects,
    int32_t *out_count) {
  (void)user_data;
  window_route_entry_t *entry = find_route(window_handle);
  if (entry == NULL) {
    return PRISM_ERR_STALE_WINDOW;
  }
  if (!entry->has_interaction || entry->interaction.selection_rects == NULL) {
    return PRISM_ERR_NO_VTABLE;
  }
  return entry->interaction.selection_rects(
      entry->interaction.user_data,
      window_handle,
      shaped_text_id,
      start_utf16,
      end_utf16,
      out_rects,
      max_rects,
      out_count);
}

static int32_t router_hit_test_point(
    void *user_data,
    uint64_t window_handle,
    int32_t shaped_text_id,
    double local_x,
    double local_y,
    int32_t *out_valid,
    prism_text_hit_result_t *out_hit) {
  (void)user_data;
  window_route_entry_t *entry = find_route(window_handle);
  if (entry == NULL) {
    return PRISM_ERR_STALE_WINDOW;
  }
  if (!entry->has_interaction || entry->interaction.hit_test_point == NULL) {
    return PRISM_ERR_NO_VTABLE;
  }
  return entry->interaction.hit_test_point(
      entry->interaction.user_data,
      window_handle,
      shaped_text_id,
      local_x,
      local_y,
      out_valid,
      out_hit);
}

static int32_t router_clipboard_write_utf16(
    void *user_data,
    uint64_t window_handle,
    const uint16_t *text_utf16,
    int32_t text_utf16_len) {
  (void)user_data;
  window_route_entry_t *entry = find_route(window_handle);
  if (entry == NULL) {
    return PRISM_ERR_STALE_WINDOW;
  }
  if (!entry->has_interaction || entry->interaction.clipboard_write_utf16 == NULL) {
    return PRISM_ERR_NO_VTABLE;
  }
  return entry->interaction.clipboard_write_utf16(
      entry->interaction.user_data,
      window_handle,
      text_utf16,
      text_utf16_len);
}

static int32_t router_clipboard_read_utf16(
    void *user_data,
    uint64_t window_handle,
    uint16_t *out_utf16,
    int32_t out_cap,
    int32_t *out_len) {
  (void)user_data;
  window_route_entry_t *entry = find_route(window_handle);
  if (entry == NULL) {
    return PRISM_ERR_STALE_WINDOW;
  }
  if (!entry->has_interaction || entry->interaction.clipboard_read_utf16 == NULL) {
    return PRISM_ERR_NO_VTABLE;
  }
  return entry->interaction.clipboard_read_utf16(
      entry->interaction.user_data,
      window_handle,
      out_utf16,
      out_cap,
      out_len);
}

static int32_t ensure_window_router_init(void) {
  prism_bridge_runtime_init();
  if (!g_window_router_initialized) {
    return prism_bridge_window_router_init();
  }
  return PRISM_OK;
}

static int32_t read_event_tag_le(const uint8_t *raw_bytes, size_t raw_len) {
  if (raw_bytes == NULL || raw_len < 12) {
    return 0;
  }
  uint32_t u = ((uint32_t)raw_bytes[8]) |
               ((uint32_t)raw_bytes[9] << 8) |
               ((uint32_t)raw_bytes[10] << 16) |
               ((uint32_t)raw_bytes[11] << 24);
  int32_t tag = 0;
  memcpy(&tag, &u, sizeof(tag));
  return tag;
}

void prism_bridge_runtime_init(void) {
  if (!g_runtime_initialized) {
    moonbit_init();
    g_runtime_initialized = 1;
    g_rc_stats.moonbit_init_calls += 1;
  }
}

int32_t prism_bridge_is_in_dispatch(void) {
  return (g_in_spine_call_depth > 0) ? 1 : 0;
}

/* ---- Q-01 Single-session compatibility API ---- */

int32_t prism_bridge_set_host_vtable(const prism_host_vtable_t *vtable) {
  prism_bridge_runtime_init();
  return prism_spine_set_host_vtable(vtable);
}

void prism_bridge_clear_host_vtable(void) {
  prism_spine_clear_host_vtable();
}

int32_t prism_bridge_create_session(
    int32_t app_kind,
    double width,
    double height,
    double scale_factor) {
  prism_bridge_runtime_init();
  int32_t rc = 0;
  PRISM_SPINE_CALL_I32(rc, prism_spine_create(app_kind, width, height, scale_factor));
  return rc;
}

int32_t prism_bridge_create_utf16_probe(
    double width,
    double height,
    double scale_factor) {
  prism_bridge_runtime_init();
  int32_t rc = 0;
  PRISM_SPINE_CALL_I32(rc, prism_spine_create_utf16_probe(width, height, scale_factor));
  return rc;
}

int32_t prism_bridge_render_frame(int32_t session_id) {
  prism_bridge_runtime_init();
  int32_t rc = 0;
  PRISM_SPINE_CALL_I32(rc, prism_spine_render_frame(session_id));
  return rc;
}

int32_t prism_bridge_dispatch_raw_event_bytes(
    int32_t session_id,
    const uint8_t *raw_bytes,
    size_t raw_len) {
  prism_bridge_runtime_init();
  if (raw_len > (size_t)INT32_MAX || (raw_len > 0 && raw_bytes == NULL)) {
    return PRISM_ERR_INVALID_ARG;
  }
  moonbit_bytes_t mb = moonbit_make_bytes_raw((int32_t)raw_len);
  if (mb == NULL) {
    return PRISM_ERR_OUT_OF_MEMORY;
  }
  g_rc_stats.bytes_alloc_count += 1;
  g_rc_stats.live_bytes_count += 1;
  if (raw_len > 0) {
    memcpy(mb, raw_bytes, raw_len);
  }
  /* `#borrow(event_bytes)`: caller always retains ownership and must decref. */
  int32_t rc = 0;
  PRISM_SPINE_CALL_I32(rc, prism_spine_dispatch_event_wire(session_id, mb));
  moonbit_decref(mb);
  g_rc_stats.bytes_decref_count += 1;
  g_rc_stats.live_bytes_count -= 1;
  return rc;
}

int32_t prism_bridge_dispatch_event(int32_t session_id, const prism_host_event_t *event) {
  size_t need = 0;
  int32_t sz_rc = prism_host_event_encoded_size(event, &need);
  if (sz_rc != PRISM_OK) {
    return sz_rc;
  }
  uint8_t stack_buf[512];
  uint8_t *buf = stack_buf;
  if (need > sizeof(stack_buf)) {
    buf = (uint8_t *)malloc(need);
    if (buf == NULL) {
      return PRISM_ERR_OUT_OF_MEMORY;
    }
  }
  size_t written = 0;
  int32_t enc_rc = prism_encode_host_event_ex(event, buf, need, &written);
  int32_t rc = (enc_rc == PRISM_OK)
      ? prism_bridge_dispatch_raw_event_bytes(session_id, buf, written)
      : enc_rc;
  if (buf != stack_buf) {
    free(buf);
  }
  return rc;
}

int32_t prism_bridge_destroy_session(int32_t session_id) {
  prism_bridge_runtime_init();
  int32_t rc = 0;
  PRISM_SPINE_CALL_I32(rc, prism_spine_destroy(session_id));
  return rc;
}

int32_t prism_bridge_get_diagnostics(
    int32_t session_id,
    prism_session_diagnostics_t *out_diag) {
  if (out_diag == NULL) {
    return PRISM_ERR_INVALID_ARG;
  }
  prism_bridge_runtime_init();
  int32_t rc = 0;
  PRISM_SPINE_CALL_I32(rc, prism_spine_query_diagnostics(session_id));
  if (rc != PRISM_OK) {
    return rc;
  }
  return prism_spine_read_last_diagnostics(out_diag);
}

int32_t prism_bridge_get_last_stats(
    int32_t session_id,
    prism_frame_stats_t *out_stats) {
  if (out_stats == NULL) {
    return PRISM_ERR_INVALID_ARG;
  }
  prism_bridge_runtime_init();
  int32_t rc = 0;
  PRISM_SPINE_CALL_I32(rc, prism_spine_query_last_stats(session_id));
  if (rc != PRISM_OK) {
    return rc;
  }
  return prism_spine_read_last_frame_stats(out_stats);
}

int32_t prism_bridge_active_session_count(void) {
  prism_bridge_runtime_init();
  int32_t rc = 0;
  PRISM_SPINE_CALL_I32(rc, prism_spine_active_session_count());
  return rc;
}

/* ---- Q-02 Multi-window generational router & bridge API ---- */

int32_t prism_bridge_window_router_init(void) {
  prism_bridge_runtime_init();
  prism_window_host_vtable_t vt;
  memset(&vt, 0, sizeof(vt));
  vt.abi_version = PRISM_WINDOW_ABI_VERSION;
  vt.struct_size = (uint32_t)sizeof(prism_window_host_vtable_t);
  vt.user_data = NULL;
  vt.measure_text = router_measure_text;
  vt.release_layout_text = router_release_layout_text;
  vt.on_frame_commit = router_on_frame_commit;
  int32_t rc = prism_spine_set_window_vtable(&vt);
  if (rc != PRISM_OK) {
    return rc;
  }
  prism_window_interaction_vtable_t ivt;
  memset(&ivt, 0, sizeof(ivt));
  ivt.abi_version = PRISM_WINDOW_INTERACTION_ABI_VERSION;
  ivt.struct_size = (uint32_t)sizeof(prism_window_interaction_vtable_t);
  ivt.user_data = NULL;
  ivt.caret_rect = router_caret_rect;
  ivt.selection_rects = router_selection_rects;
  ivt.hit_test_point = router_hit_test_point;
  ivt.clipboard_write_utf16 = router_clipboard_write_utf16;
  ivt.clipboard_read_utf16 = router_clipboard_read_utf16;
  rc = prism_spine_set_window_interaction_vtable(&ivt);
  if (rc != PRISM_OK) {
    return rc;
  }
  prism_window_a11y_vtable_t avt;
  memset(&avt, 0, sizeof(avt));
  avt.abi_version = PRISM_WINDOW_A11Y_ABI_VERSION;
  avt.struct_size = (uint32_t)sizeof(prism_window_a11y_vtable_t);
  avt.user_data = NULL;
  avt.on_a11y_update = router_on_a11y_update;
  rc = prism_spine_set_window_a11y_vtable(&avt);
  if (rc != PRISM_OK) {
    return rc;
  }
  prism_window_shell_vtable_t svt;
  memset(&svt, 0, sizeof(svt));
  svt.abi_version = PRISM_WINDOW_SHELL_ABI_VERSION;
  svt.struct_size = (uint32_t)sizeof(prism_window_shell_vtable_t);
  svt.user_data = NULL;
  svt.on_menu_update = router_on_menu_update;
  rc = prism_spine_set_window_shell_vtable(&svt);
  if (rc != PRISM_OK) {
    return rc;
  }
  prism_window_image_vtable_t imgvt;
  memset(&imgvt, 0, sizeof(imgvt));
  imgvt.abi_version = PRISM_WINDOW_IMAGE_ABI_VERSION;
  imgvt.struct_size = (uint32_t)sizeof(prism_window_image_vtable_t);
  imgvt.user_data = NULL;
  imgvt.on_image_update = router_on_image_update;
  rc = prism_spine_set_window_image_vtable(&imgvt);
  if (rc != PRISM_OK) {
    return rc;
  }
  prism_window_overlay_vtable_t ovvt;
  memset(&ovvt, 0, sizeof(ovvt));
  ovvt.abi_version = PRISM_WINDOW_OVERLAY_ABI_VERSION;
  ovvt.struct_size = (uint32_t)sizeof(prism_window_overlay_vtable_t);
  ovvt.user_data = NULL;
  ovvt.on_overlay_frame_commit = router_on_overlay_frame_commit;
  rc = prism_spine_set_window_overlay_vtable(&ovvt);
  if (rc != PRISM_OK) {
    return rc;
  }
  prism_window_lifecycle_vtable_t lvt;
  memset(&lvt, 0, sizeof(lvt));
  lvt.abi_version = PRISM_WINDOW_LIFECYCLE_ABI_VERSION;
  lvt.struct_size = (uint32_t)sizeof(prism_window_lifecycle_vtable_t);
  lvt.user_data = NULL;
  lvt.request_open_window = router_request_open_window;
  lvt.request_open_child_popup = router_request_open_child_popup;
  lvt.request_update_child_popup_frame = router_request_update_child_popup_frame;
  lvt.request_set_window_title = router_request_set_window_title;
  lvt.request_close_window = router_request_close_window;
  lvt.request_set_window_appearance = router_request_set_window_appearance;
  lvt.request_open_window_with_token = router_request_open_window_with_token;
  lvt.request_raise_window = router_request_raise_window;
  lvt.request_focus_native_slot = router_request_focus_native_slot;
  rc = prism_spine_set_window_lifecycle_vtable(&lvt);
  if (rc != PRISM_OK) {
    return rc;
  }
  prism_window_native_slot_vtable_t nsvt;
  memset(&nsvt, 0, sizeof(nsvt));
  nsvt.abi_version = PRISM_WINDOW_NATIVE_SLOT_ABI_VERSION;
  nsvt.struct_size = (uint32_t)sizeof(prism_window_native_slot_vtable_t);
  nsvt.user_data = NULL;
  nsvt.on_native_slot_update = router_on_native_slot_update;
  rc = prism_spine_set_window_native_slot_vtable(&nsvt);
  if (rc == PRISM_OK) {
    g_window_router_initialized = 1;
  }
  return rc;
}

void prism_bridge_window_router_reset_stats(void) {
  g_router_stats.dropped_measure_callbacks = 0;
  g_router_stats.dropped_release_callbacks = 0;
  g_router_stats.dropped_commit_callbacks = 0;
  g_router_stats.stale_handle_rejects = 0;
  g_router_stats.dropped_a11y_callbacks = 0;
  g_router_stats.dropped_menu_callbacks = 0;
  g_router_stats.dropped_image_callbacks = 0;
  g_router_stats.dropped_overlay_callbacks = 0;
  g_router_stats.dropped_lifecycle_callbacks = 0;
  g_router_stats.dropped_native_slot_callbacks = 0;
  g_router_stats.registered_windows = (int64_t)g_route_count;
}

prism_window_router_stats_t prism_bridge_window_get_router_stats(void) {
  prism_window_router_stats_t snap = g_router_stats;
  snap.registered_windows = (int64_t)g_route_count;
  return snap;
}

int32_t prism_bridge_window_register(
    uint64_t window_handle,
    const prism_window_callbacks_t *callbacks) {
  if (!prism_window_handle_is_valid(window_handle) || callbacks == NULL) {
    return PRISM_ERR_INVALID_ARG;
  }
  if (callbacks->measure_text == NULL ||
      callbacks->release_layout_text == NULL ||
      callbacks->on_frame_commit == NULL) {
    return PRISM_ERR_INVALID_ARG;
  }
  if (find_route(window_handle) != NULL) {
    return PRISM_ERR_WINDOW_ALREADY_REGISTERED;
  }
  if (g_route_count == g_route_capacity) {
    size_t next_cap = (g_route_capacity == 0) ? 8 : (g_route_capacity * 2);
    window_route_entry_t *next =
        (window_route_entry_t *)malloc(next_cap * sizeof(window_route_entry_t));
    if (next == NULL) {
      return PRISM_ERR_OUT_OF_MEMORY;
    }
    if (g_route_count > 0 && g_routes != NULL) {
      memcpy(next, g_routes, g_route_count * sizeof(window_route_entry_t));
    }
    free(g_routes);
    g_routes = next;
    g_route_capacity = next_cap;
  }
  memset(&g_routes[g_route_count], 0, sizeof(g_routes[g_route_count]));
  g_routes[g_route_count].window_handle = window_handle;
  g_routes[g_route_count].callbacks = *callbacks;
  g_route_count += 1;
  g_router_stats.registered_windows = (int64_t)g_route_count;
  return PRISM_OK;
}

int32_t prism_bridge_window_unregister(uint64_t window_handle) {
  for (size_t i = 0; i < g_route_count; i++) {
    if (g_routes[i].window_handle == window_handle) {
      if (i + 1 < g_route_count) {
        g_routes[i] = g_routes[g_route_count - 1];
      }
      g_route_count -= 1;
      g_router_stats.registered_windows = (int64_t)g_route_count;
      return PRISM_OK;
    }
  }
  return PRISM_ERR_WINDOW_NOT_REGISTERED;
}

int32_t prism_bridge_window_create(
    int32_t app_kind,
    double width,
    double height,
    double scale_factor,
    const prism_window_callbacks_t *callbacks,
    uint64_t *out_handle) {
  if (out_handle == NULL || callbacks == NULL ||
      callbacks->measure_text == NULL ||
      callbacks->release_layout_text == NULL ||
      callbacks->on_frame_commit == NULL) {
    return PRISM_ERR_INVALID_ARG;
  }
  *out_handle = PRISM_INVALID_WINDOW_HANDLE;
  int32_t init_rc = ensure_window_router_init();
  if (init_rc != PRISM_OK) {
    return init_rc;
  }
  uint64_t handle = PRISM_INVALID_WINDOW_HANDLE;
  PRISM_SPINE_CALL_U64(handle, prism_window_create(app_kind, width, height, scale_factor));
  if (handle == PRISM_INVALID_WINDOW_HANDLE) {
    int32_t err = prism_spine_last_window_error();
    return (err != PRISM_OK) ? err : PRISM_ERR_INVALID_ARG;
  }
  int32_t reg_rc = prism_bridge_window_register(handle, callbacks);
  if (reg_rc != PRISM_OK) {
    int32_t destroy_rc = 0;
    PRISM_SPINE_CALL_I32(destroy_rc, prism_window_destroy(handle));
    (void)destroy_rc;
    return reg_rc;
  }
  *out_handle = handle;
  return PRISM_OK;
}

int32_t prism_bridge_window_create_app(
    double width,
    double height,
    double scale_factor,
    const prism_window_callbacks_t *callbacks,
    uint64_t *out_handle) {
  if (out_handle == NULL || callbacks == NULL ||
      callbacks->measure_text == NULL ||
      callbacks->release_layout_text == NULL ||
      callbacks->on_frame_commit == NULL) {
    return PRISM_ERR_INVALID_ARG;
  }
  *out_handle = PRISM_INVALID_WINDOW_HANDLE;
  int32_t init_rc = ensure_window_router_init();
  if (init_rc != PRISM_OK) {
    return init_rc;
  }
  uint64_t handle = PRISM_INVALID_WINDOW_HANDLE;
  PRISM_SPINE_CALL_U64(handle, prism_window_create_app(width, height, scale_factor));
  if (handle == PRISM_INVALID_WINDOW_HANDLE) {
    int32_t err = prism_spine_last_window_error();
    return (err != PRISM_OK) ? err : PRISM_ERR_INVALID_ARG;
  }
  int32_t reg_rc = prism_bridge_window_register(handle, callbacks);
  if (reg_rc != PRISM_OK) {
    int32_t destroy_rc = 0;
    PRISM_SPINE_CALL_I32(destroy_rc, prism_window_destroy(handle));
    (void)destroy_rc;
    return reg_rc;
  }
  *out_handle = handle;
  return PRISM_OK;
}

int32_t prism_bridge_window_create_utf16_probe(
    double width,
    double height,
    double scale_factor,
    const prism_window_callbacks_t *callbacks,
    uint64_t *out_handle) {
  if (out_handle == NULL || callbacks == NULL ||
      callbacks->measure_text == NULL ||
      callbacks->release_layout_text == NULL ||
      callbacks->on_frame_commit == NULL) {
    return PRISM_ERR_INVALID_ARG;
  }
  *out_handle = PRISM_INVALID_WINDOW_HANDLE;
  int32_t init_rc = ensure_window_router_init();
  if (init_rc != PRISM_OK) {
    return init_rc;
  }
  uint64_t handle = PRISM_INVALID_WINDOW_HANDLE;
  PRISM_SPINE_CALL_U64(handle, prism_window_create_utf16_probe(width, height, scale_factor));
  if (handle == PRISM_INVALID_WINDOW_HANDLE) {
    int32_t err = prism_spine_last_window_error();
    return (err != PRISM_OK) ? err : PRISM_ERR_INVALID_ARG;
  }
  int32_t reg_rc = prism_bridge_window_register(handle, callbacks);
  if (reg_rc != PRISM_OK) {
    int32_t destroy_rc = 0;
    PRISM_SPINE_CALL_I32(destroy_rc, prism_window_destroy(handle));
    (void)destroy_rc;
    return reg_rc;
  }
  *out_handle = handle;
  return PRISM_OK;
}

static int is_valid_platform_tag(int32_t platform_tag) {
  return platform_tag == PRISM_PLATFORM_MACOS ||
         platform_tag == PRISM_PLATFORM_WINDOWS;
}

int32_t prism_bridge_window_create_with_platform(
    int32_t app_kind,
    double width,
    double height,
    double scale_factor,
    int32_t platform_tag,
    const prism_window_callbacks_t *callbacks,
    uint64_t *out_handle) {
  if (out_handle != NULL) {
    *out_handle = PRISM_INVALID_WINDOW_HANDLE;
  }
  if (out_handle == NULL || callbacks == NULL ||
      callbacks->measure_text == NULL ||
      callbacks->release_layout_text == NULL ||
      callbacks->on_frame_commit == NULL ||
      !is_valid_platform_tag(platform_tag)) {
    return PRISM_ERR_INVALID_ARG;
  }
  int32_t init_rc = ensure_window_router_init();
  if (init_rc != PRISM_OK) {
    return init_rc;
  }
  uint64_t handle = PRISM_INVALID_WINDOW_HANDLE;
  PRISM_SPINE_CALL_U64(
      handle,
      prism_window_create_with_platform(app_kind, width, height, scale_factor, platform_tag));
  if (handle == PRISM_INVALID_WINDOW_HANDLE) {
    int32_t err = prism_spine_last_window_error();
    return (err != PRISM_OK) ? err : PRISM_ERR_INVALID_ARG;
  }
  int32_t reg_rc = prism_bridge_window_register(handle, callbacks);
  if (reg_rc != PRISM_OK) {
    int32_t destroy_rc = 0;
    PRISM_SPINE_CALL_I32(destroy_rc, prism_window_destroy(handle));
    (void)destroy_rc;
    return reg_rc;
  }
  *out_handle = handle;
  return PRISM_OK;
}

int32_t prism_bridge_window_create_app_with_platform(
    double width,
    double height,
    double scale_factor,
    int32_t platform_tag,
    const prism_window_callbacks_t *callbacks,
    uint64_t *out_handle) {
  return prism_bridge_window_create_app_with_token(
      width, height, scale_factor, platform_tag, 0ULL, callbacks, out_handle);
}

int32_t prism_bridge_window_create_with_token(
    int32_t app_kind,
    double width,
    double height,
    double scale_factor,
    int32_t platform_tag,
    uint64_t spawn_token,
    const prism_window_callbacks_t *callbacks,
    uint64_t *out_handle) {
  if (out_handle != NULL) {
    *out_handle = PRISM_INVALID_WINDOW_HANDLE;
  }
  if (out_handle == NULL || callbacks == NULL ||
      callbacks->measure_text == NULL ||
      callbacks->release_layout_text == NULL ||
      callbacks->on_frame_commit == NULL ||
      !is_valid_platform_tag(platform_tag)) {
    return PRISM_ERR_INVALID_ARG;
  }
  int32_t init_rc = ensure_window_router_init();
  if (init_rc != PRISM_OK) {
    return init_rc;
  }
  uint64_t handle = PRISM_INVALID_WINDOW_HANDLE;
  PRISM_SPINE_CALL_U64(
      handle,
      prism_window_create_with_token(
          app_kind, width, height, scale_factor, platform_tag, spawn_token));
  if (handle == PRISM_INVALID_WINDOW_HANDLE) {
    int32_t err = prism_spine_last_window_error();
    return (err != PRISM_OK) ? err : PRISM_ERR_INVALID_ARG;
  }
  int32_t reg_rc = prism_bridge_window_register(handle, callbacks);
  if (reg_rc != PRISM_OK) {
    int32_t destroy_rc = 0;
    PRISM_SPINE_CALL_I32(destroy_rc, prism_window_destroy(handle));
    (void)destroy_rc;
    return reg_rc;
  }
  *out_handle = handle;
  return PRISM_OK;
}

int32_t prism_bridge_window_create_app_with_token(
    double width,
    double height,
    double scale_factor,
    int32_t platform_tag,
    uint64_t spawn_token,
    const prism_window_callbacks_t *callbacks,
    uint64_t *out_handle) {
  if (out_handle != NULL) {
    *out_handle = PRISM_INVALID_WINDOW_HANDLE;
  }
  if (out_handle == NULL || callbacks == NULL ||
      callbacks->measure_text == NULL ||
      callbacks->release_layout_text == NULL ||
      callbacks->on_frame_commit == NULL ||
      !is_valid_platform_tag(platform_tag)) {
    return PRISM_ERR_INVALID_ARG;
  }
  int32_t init_rc = ensure_window_router_init();
  if (init_rc != PRISM_OK) {
    return init_rc;
  }
  uint64_t handle = PRISM_INVALID_WINDOW_HANDLE;
  PRISM_SPINE_CALL_U64(
      handle,
      prism_window_create_app_with_token(
          width, height, scale_factor, platform_tag, spawn_token));
  if (handle == PRISM_INVALID_WINDOW_HANDLE) {
    int32_t err = prism_spine_last_window_error();
    return (err != PRISM_OK) ? err : PRISM_ERR_INVALID_ARG;
  }
  int32_t reg_rc = prism_bridge_window_register(handle, callbacks);
  if (reg_rc != PRISM_OK) {
    int32_t destroy_rc = 0;
    PRISM_SPINE_CALL_I32(destroy_rc, prism_window_destroy(handle));
    (void)destroy_rc;
    return reg_rc;
  }
  *out_handle = handle;
  return PRISM_OK;
}

int32_t prism_bridge_window_create_platform_probe_with_platform(
    double width,
    double height,
    double scale_factor,
    int32_t platform_tag,
    const prism_window_callbacks_t *callbacks,
    uint64_t *out_handle) {
  if (out_handle != NULL) {
    *out_handle = PRISM_INVALID_WINDOW_HANDLE;
  }
  if (out_handle == NULL || callbacks == NULL ||
      callbacks->measure_text == NULL ||
      callbacks->release_layout_text == NULL ||
      callbacks->on_frame_commit == NULL ||
      !is_valid_platform_tag(platform_tag)) {
    return PRISM_ERR_INVALID_ARG;
  }
  int32_t init_rc = ensure_window_router_init();
  if (init_rc != PRISM_OK) {
    return init_rc;
  }
  uint64_t handle = PRISM_INVALID_WINDOW_HANDLE;
  PRISM_SPINE_CALL_U64(
      handle,
      prism_window_create_platform_probe_with_platform(
          width, height, scale_factor, platform_tag));
  if (handle == PRISM_INVALID_WINDOW_HANDLE) {
    int32_t err = prism_spine_last_window_error();
    return (err != PRISM_OK) ? err : PRISM_ERR_INVALID_ARG;
  }
  int32_t reg_rc = prism_bridge_window_register(handle, callbacks);
  if (reg_rc != PRISM_OK) {
    int32_t destroy_rc = 0;
    PRISM_SPINE_CALL_I32(destroy_rc, prism_window_destroy(handle));
    (void)destroy_rc;
    return reg_rc;
  }
  *out_handle = handle;
  return PRISM_OK;
}

int32_t prism_bridge_window_create_image_probe(
    double width,
    double height,
    double scale_factor,
    const prism_window_callbacks_t *callbacks,
    uint64_t *out_handle) {
  if (out_handle != NULL) {
    *out_handle = PRISM_INVALID_WINDOW_HANDLE;
  }
  if (out_handle == NULL || callbacks == NULL ||
      callbacks->measure_text == NULL ||
      callbacks->release_layout_text == NULL ||
      callbacks->on_frame_commit == NULL) {
    return PRISM_ERR_INVALID_ARG;
  }
  int32_t init_rc = ensure_window_router_init();
  if (init_rc != PRISM_OK) {
    return init_rc;
  }
  uint64_t handle = PRISM_INVALID_WINDOW_HANDLE;
  PRISM_SPINE_CALL_U64(handle, prism_window_create_image_probe(width, height, scale_factor));
  if (handle == PRISM_INVALID_WINDOW_HANDLE) {
    int32_t err = prism_spine_last_window_error();
    return (err != PRISM_OK) ? err : PRISM_ERR_INVALID_ARG;
  }
  int32_t reg_rc = prism_bridge_window_register(handle, callbacks);
  if (reg_rc != PRISM_OK) {
    int32_t destroy_rc = 0;
    PRISM_SPINE_CALL_I32(destroy_rc, prism_window_destroy(handle));
    (void)destroy_rc;
    return reg_rc;
  }
  *out_handle = handle;
  return PRISM_OK;
}

int32_t prism_bridge_window_create_clock_probe_with_platform(
    double width,
    double height,
    double scale_factor,
    int32_t platform_tag,
    const prism_window_callbacks_t *callbacks,
    uint64_t *out_handle) {
  if (out_handle != NULL) {
    *out_handle = PRISM_INVALID_WINDOW_HANDLE;
  }
  if (out_handle == NULL || callbacks == NULL ||
      callbacks->measure_text == NULL ||
      callbacks->release_layout_text == NULL ||
      callbacks->on_frame_commit == NULL) {
    return PRISM_ERR_INVALID_ARG;
  }
  int32_t init_rc = ensure_window_router_init();
  if (init_rc != PRISM_OK) {
    return init_rc;
  }
  uint64_t handle = PRISM_INVALID_WINDOW_HANDLE;
  PRISM_SPINE_CALL_U64(
      handle,
      prism_window_create_clock_probe_with_platform(
          width, height, scale_factor, platform_tag));
  if (handle == PRISM_INVALID_WINDOW_HANDLE) {
    int32_t err = prism_spine_last_window_error();
    return (err != PRISM_OK) ? err : PRISM_ERR_INVALID_ARG;
  }
  int32_t reg_rc = prism_bridge_window_register(handle, callbacks);
  if (reg_rc != PRISM_OK) {
    int32_t destroy_rc = 0;
    PRISM_SPINE_CALL_I32(destroy_rc, prism_window_destroy(handle));
    (void)destroy_rc;
    return reg_rc;
  }
  *out_handle = handle;
  return PRISM_OK;
}

int32_t prism_bridge_window_create_wake_lifecycle_probe(
    double width,
    double height,
    double scale_factor,
    const prism_window_callbacks_t *callbacks,
    uint64_t *out_handle) {
  if (out_handle != NULL) {
    *out_handle = PRISM_INVALID_WINDOW_HANDLE;
  }
  if (out_handle == NULL || callbacks == NULL ||
      callbacks->measure_text == NULL ||
      callbacks->release_layout_text == NULL ||
      callbacks->on_frame_commit == NULL) {
    return PRISM_ERR_INVALID_ARG;
  }
  int32_t init_rc = ensure_window_router_init();
  if (init_rc != PRISM_OK) {
    return init_rc;
  }
  uint64_t handle = PRISM_INVALID_WINDOW_HANDLE;
  PRISM_SPINE_CALL_U64(
      handle, prism_window_create_wake_lifecycle_probe(width, height, scale_factor));
  if (handle == PRISM_INVALID_WINDOW_HANDLE) {
    int32_t err = prism_spine_last_window_error();
    return (err != PRISM_OK) ? err : PRISM_ERR_INVALID_ARG;
  }
  int32_t reg_rc = prism_bridge_window_register(handle, callbacks);
  if (reg_rc != PRISM_OK) {
    int32_t destroy_rc = 0;
    PRISM_SPINE_CALL_I32(destroy_rc, prism_window_destroy(handle));
    (void)destroy_rc;
    return reg_rc;
  }
  *out_handle = handle;
  return PRISM_OK;
}

int32_t prism_bridge_window_create_native_slot_probe(
    double width,
    double height,
    double scale_factor,
    const prism_window_callbacks_t *callbacks,
    uint64_t *out_handle) {
  if (out_handle != NULL) {
    *out_handle = PRISM_INVALID_WINDOW_HANDLE;
  }
  if (out_handle == NULL || callbacks == NULL ||
      callbacks->measure_text == NULL ||
      callbacks->release_layout_text == NULL ||
      callbacks->on_frame_commit == NULL) {
    return PRISM_ERR_INVALID_ARG;
  }
  int32_t init_rc = ensure_window_router_init();
  if (init_rc != PRISM_OK) {
    return init_rc;
  }
  uint64_t handle = PRISM_INVALID_WINDOW_HANDLE;
  PRISM_SPINE_CALL_U64(
      handle, prism_window_create_native_slot_probe(width, height, scale_factor));
  if (handle == PRISM_INVALID_WINDOW_HANDLE) {
    int32_t err = prism_spine_last_window_error();
    return (err != PRISM_OK) ? err : PRISM_ERR_INVALID_ARG;
  }
  int32_t reg_rc = prism_bridge_window_register(handle, callbacks);
  if (reg_rc != PRISM_OK) {
    int32_t destroy_rc = 0;
    PRISM_SPINE_CALL_I32(destroy_rc, prism_window_destroy(handle));
    (void)destroy_rc;
    return reg_rc;
  }
  *out_handle = handle;
  return PRISM_OK;
}

int32_t prism_bridge_window_create_sandwich_probe(
    double width,
    double height,
    double scale_factor,
    const prism_window_callbacks_t *callbacks,
    uint64_t *out_handle) {
  if (out_handle != NULL) {
    *out_handle = PRISM_INVALID_WINDOW_HANDLE;
  }
  if (out_handle == NULL || callbacks == NULL ||
      callbacks->measure_text == NULL ||
      callbacks->release_layout_text == NULL ||
      callbacks->on_frame_commit == NULL) {
    return PRISM_ERR_INVALID_ARG;
  }
  int32_t init_rc = ensure_window_router_init();
  if (init_rc != PRISM_OK) {
    return init_rc;
  }
  uint64_t handle = PRISM_INVALID_WINDOW_HANDLE;
  PRISM_SPINE_CALL_U64(handle, prism_window_create_sandwich_probe(width, height, scale_factor));
  if (handle == PRISM_INVALID_WINDOW_HANDLE) {
    int32_t err = prism_spine_last_window_error();
    return (err != PRISM_OK) ? err : PRISM_ERR_INVALID_ARG;
  }
  int32_t reg_rc = prism_bridge_window_register(handle, callbacks);
  if (reg_rc != PRISM_OK) {
    int32_t destroy_rc = 0;
    PRISM_SPINE_CALL_I32(destroy_rc, prism_window_destroy(handle));
    (void)destroy_rc;
    return reg_rc;
  }
  *out_handle = handle;
  return PRISM_OK;
}

/* Thread-safe wake wrappers: intentionally DO NOT call moonbit_init(). */
int32_t prism_bridge_register_wake(
    uint64_t window_handle,
    prism_wake_fn fn,
    void *user_data) {
  return prism_register_wake(window_handle, fn, user_data);
}

int32_t prism_bridge_unregister_wake(
    uint64_t window_handle,
    void *expected_user_data) {
  return prism_unregister_wake(window_handle, expected_user_data);
}

int32_t prism_bridge_request_frame(uint64_t window_handle) {
  return prism_request_frame(window_handle);
}

int32_t prism_bridge_window_set_lifecycle_callbacks(
    uint64_t window_handle,
    const prism_window_lifecycle_callbacks_t *callbacks) {
  if (!prism_window_handle_is_valid(window_handle)) {
    return PRISM_ERR_INVALID_ARG;
  }
  int32_t init_rc = ensure_window_router_init();
  if (init_rc != PRISM_OK) {
    return init_rc;
  }
  window_route_entry_t *entry = find_route(window_handle);
  if (entry == NULL) {
    return PRISM_ERR_WINDOW_NOT_REGISTERED;
  }
  if (callbacks == NULL) {
    entry->has_lifecycle = 0;
    memset(&entry->lifecycle, 0, sizeof(entry->lifecycle));
  } else {
    entry->lifecycle = *callbacks;
    entry->has_lifecycle = 1;
  }
  return PRISM_OK;
}

int32_t prism_bridge_window_is_alive(uint64_t window_handle) {
  prism_bridge_runtime_init();
  int32_t rc = 0;
  PRISM_SPINE_CALL_I32(rc, prism_window_is_alive(window_handle));
  return rc;
}

int32_t prism_bridge_window_render_frame(uint64_t window_handle) {
  int32_t init_rc = ensure_window_router_init();
  if (init_rc != PRISM_OK) {
    return init_rc;
  }
  window_route_entry_t *entry = find_route(window_handle);
  if (entry != NULL && entry->split_overlay_plane &&
      (!entry->has_overlay || entry->overlay.on_overlay_frame_commit == NULL)) {
    return PRISM_ERR_NO_VTABLE;
  }
  int32_t rc = 0;
  PRISM_SPINE_CALL_I32(rc, prism_window_render_frame(window_handle));
  if (rc == PRISM_ERR_STALE_WINDOW) {
    g_router_stats.stale_handle_rejects += 1;
  }
  return rc;
}

static int32_t dispatch_window_raw_event_bytes_internal(
    uint64_t window_handle,
    const uint8_t *raw_bytes,
    size_t raw_len,
    int32_t render_frame) {
  int32_t init_rc = ensure_window_router_init();
  if (init_rc != PRISM_OK) {
    return init_rc;
  }
  if (raw_len > (size_t)INT32_MAX || (raw_len > 0 && raw_bytes == NULL)) {
    return PRISM_ERR_INVALID_ARG;
  }
  window_route_entry_t *entry = find_route(window_handle);
  if (entry != NULL && entry->split_overlay_plane &&
      (!entry->has_overlay || entry->overlay.on_overlay_frame_commit == NULL)) {
    return PRISM_ERR_NO_VTABLE;
  }
  moonbit_bytes_t mb = moonbit_make_bytes_raw((int32_t)raw_len);
  if (mb == NULL) {
    return PRISM_ERR_OUT_OF_MEMORY;
  }
  g_rc_stats.bytes_alloc_count += 1;
  g_rc_stats.live_bytes_count += 1;
  if (raw_len > 0) {
    memcpy(mb, raw_bytes, raw_len);
  }
  /* `#borrow(event_bytes)`: caller always retains ownership and must decref. */
  int32_t rc = 0;
  if (render_frame) {
    PRISM_SPINE_CALL_I32(rc, prism_window_dispatch_event_wire(window_handle, mb));
  } else {
    PRISM_SPINE_CALL_I32(rc, prism_window_dispatch_event_only_wire(window_handle, mb));
  }
  moonbit_decref(mb);
  g_rc_stats.bytes_decref_count += 1;
  g_rc_stats.live_bytes_count -= 1;

  if (rc == PRISM_ERR_STALE_WINDOW) {
    g_router_stats.stale_handle_rejects += 1;
  } else if (rc == PRISM_OK && raw_len == (size_t)PRISM_HOST_EVENT_BYTES) {
    int32_t tag = read_event_tag_le(raw_bytes, raw_len);
    if (tag == PRISM_EVENT_TAG_CLOSE) {
      (void)prism_bridge_window_unregister(window_handle);
    } else if (tag == PRISM_EVENT_TAG_CLOSE_REQUESTED) {
      int32_t alive_rc = 0;
      PRISM_SPINE_CALL_I32(alive_rc, prism_window_is_alive(window_handle));
      if (alive_rc == 0) {
        (void)prism_bridge_window_unregister(window_handle);
      }
    }
  }
  return rc;
}

static int32_t dispatch_window_event_internal(
    uint64_t window_handle,
    const prism_host_event_t *event,
    int32_t render_frame) {
  size_t need = 0;
  int32_t sz_rc = prism_host_event_encoded_size(event, &need);
  if (sz_rc != PRISM_OK) {
    return sz_rc;
  }
  uint8_t stack_buf[512];
  uint8_t *buf = stack_buf;
  if (need > sizeof(stack_buf)) {
    buf = (uint8_t *)malloc(need);
    if (buf == NULL) {
      return PRISM_ERR_OUT_OF_MEMORY;
    }
  }
  size_t written = 0;
  int32_t enc_rc = prism_encode_host_event_ex(event, buf, need, &written);
  int32_t rc = (enc_rc == PRISM_OK)
      ? dispatch_window_raw_event_bytes_internal(window_handle, buf, written, render_frame)
      : enc_rc;
  if (buf != stack_buf) {
    free(buf);
  }
  return rc;
}

int32_t prism_bridge_window_dispatch_raw_event_bytes(
    uint64_t window_handle,
    const uint8_t *raw_bytes,
    size_t raw_len) {
  return dispatch_window_raw_event_bytes_internal(window_handle, raw_bytes, raw_len, 1);
}

int32_t prism_bridge_window_dispatch_event(
    uint64_t window_handle,
    const prism_host_event_t *event) {
  return dispatch_window_event_internal(window_handle, event, 1);
}

int32_t prism_bridge_window_dispatch_raw_event_bytes_only(
    uint64_t window_handle,
    const uint8_t *raw_bytes,
    size_t raw_len) {
  return dispatch_window_raw_event_bytes_internal(window_handle, raw_bytes, raw_len, 0);
}

int32_t prism_bridge_window_dispatch_event_only(
    uint64_t window_handle,
    const prism_host_event_t *event) {
  return dispatch_window_event_internal(window_handle, event, 0);
}

int32_t prism_bridge_window_ack_frame(uint64_t window_handle, int32_t frame_seq) {
  int32_t init_rc = ensure_window_router_init();
  if (init_rc != PRISM_OK) {
    return init_rc;
  }
  int32_t rc = 0;
  PRISM_SPINE_CALL_I32(rc, prism_window_ack_frame(window_handle, frame_seq));
  if (rc == PRISM_ERR_STALE_WINDOW) {
    g_router_stats.stale_handle_rejects += 1;
  }
  return rc;
}

int32_t prism_bridge_window_reject_frame(uint64_t window_handle, int32_t frame_seq) {
  int32_t init_rc = ensure_window_router_init();
  if (init_rc != PRISM_OK) {
    return init_rc;
  }
  int32_t rc = 0;
  PRISM_SPINE_CALL_I32(rc, prism_window_reject_frame(window_handle, frame_seq));
  if (rc == PRISM_ERR_STALE_WINDOW) {
    g_router_stats.stale_handle_rejects += 1;
  }
  return rc;
}

int32_t prism_bridge_window_set_overlay_callbacks(
    uint64_t window_handle,
    const prism_window_overlay_callbacks_t *callbacks) {
  if (!prism_window_handle_is_valid(window_handle)) {
    return PRISM_ERR_INVALID_ARG;
  }
  int32_t init_rc = ensure_window_router_init();
  if (init_rc != PRISM_OK) {
    return init_rc;
  }
  window_route_entry_t *entry = find_route(window_handle);
  if (entry == NULL) {
    return PRISM_ERR_WINDOW_NOT_REGISTERED;
  }
  if (callbacks == NULL) {
    entry->has_overlay = 0;
    memset(&entry->overlay, 0, sizeof(entry->overlay));
  } else {
    if (callbacks->on_overlay_frame_commit == NULL) {
      return PRISM_ERR_INVALID_ARG;
    }
    entry->overlay = *callbacks;
    entry->has_overlay = 1;
  }
  return PRISM_OK;
}

int32_t prism_bridge_window_set_split_overlay_plane(
    uint64_t window_handle,
    int32_t enabled) {
  int32_t init_rc = ensure_window_router_init();
  if (init_rc != PRISM_OK) {
    return init_rc;
  }
  window_route_entry_t *entry = find_route(window_handle);
  if (enabled != 0 && entry != NULL &&
      (!entry->has_overlay || entry->overlay.on_overlay_frame_commit == NULL)) {
    return PRISM_ERR_NO_VTABLE;
  }
  int32_t rc = 0;
  PRISM_SPINE_CALL_I32(rc, prism_window_set_split_overlay_plane(window_handle, enabled));
  if (rc == PRISM_OK && entry != NULL) {
    entry->split_overlay_plane = (enabled != 0) ? 1 : 0;
  } else if (rc == PRISM_ERR_STALE_WINDOW) {
    g_router_stats.stale_handle_rejects += 1;
  }
  return rc;
}

int32_t prism_bridge_window_ack_overlay_frame(
    uint64_t window_handle,
    int32_t frame_seq) {
  int32_t init_rc = ensure_window_router_init();
  if (init_rc != PRISM_OK) {
    return init_rc;
  }
  int32_t rc = 0;
  PRISM_SPINE_CALL_I32(rc, prism_window_ack_overlay_frame(window_handle, frame_seq));
  if (rc == PRISM_ERR_STALE_WINDOW) {
    g_router_stats.stale_handle_rejects += 1;
  }
  return rc;
}

int32_t prism_bridge_window_reject_overlay_frame(
    uint64_t window_handle,
    int32_t frame_seq) {
  int32_t init_rc = ensure_window_router_init();
  if (init_rc != PRISM_OK) {
    return init_rc;
  }
  int32_t rc = 0;
  PRISM_SPINE_CALL_I32(rc, prism_window_reject_overlay_frame(window_handle, frame_seq));
  if (rc == PRISM_ERR_STALE_WINDOW) {
    g_router_stats.stale_handle_rejects += 1;
  }
  return rc;
}

int32_t prism_bridge_window_hit_test_overlay(
    uint64_t window_handle,
    double logical_x,
    double logical_y) {
  int32_t init_rc = ensure_window_router_init();
  if (init_rc != PRISM_OK) {
    return init_rc;
  }
  int32_t rc = 0;
  PRISM_SPINE_CALL_I32(rc, prism_window_hit_test_overlay(window_handle, logical_x, logical_y));
  if (rc == PRISM_ERR_STALE_WINDOW) {
    g_router_stats.stale_handle_rejects += 1;
  }
  return rc;
}

int32_t prism_bridge_window_surface_lost(uint64_t window_handle) {
  int32_t init_rc = ensure_window_router_init();
  if (init_rc != PRISM_OK) {
    return init_rc;
  }
  int32_t rc = 0;
  PRISM_SPINE_CALL_I32(rc, prism_window_surface_lost(window_handle));
  if (rc == PRISM_ERR_STALE_WINDOW) {
    g_router_stats.stale_handle_rejects += 1;
  }
  return rc;
}

int32_t prism_bridge_window_destroy(uint64_t window_handle) {
  int32_t init_rc = ensure_window_router_init();
  if (init_rc != PRISM_OK) {
    return init_rc;
  }
  int32_t rc = 0;
  PRISM_SPINE_CALL_I32(rc, prism_window_destroy(window_handle));
  if (rc == PRISM_OK) {
    (void)prism_bridge_window_unregister(window_handle);
  } else if (rc == PRISM_ERR_STALE_WINDOW) {
    g_router_stats.stale_handle_rejects += 1;
  }
  return rc;
}

int32_t prism_bridge_window_get_diagnostics(
    uint64_t window_handle,
    prism_session_diagnostics_t *out_diag) {
  if (out_diag == NULL) {
    return PRISM_ERR_INVALID_ARG;
  }
  prism_bridge_runtime_init();
  int32_t rc = 0;
  PRISM_SPINE_CALL_I32(rc, prism_window_query_diagnostics(window_handle));
  if (rc == PRISM_ERR_STALE_WINDOW) {
    g_router_stats.stale_handle_rejects += 1;
  }
  if (rc != PRISM_OK) {
    return rc;
  }
  return prism_spine_read_last_diagnostics(out_diag);
}

int32_t prism_bridge_window_get_last_stats(
    uint64_t window_handle,
    prism_frame_stats_t *out_stats) {
  if (out_stats == NULL) {
    return PRISM_ERR_INVALID_ARG;
  }
  prism_bridge_runtime_init();
  int32_t rc = 0;
  PRISM_SPINE_CALL_I32(rc, prism_window_query_last_stats(window_handle));
  if (rc == PRISM_ERR_STALE_WINDOW) {
    g_router_stats.stale_handle_rejects += 1;
  }
  if (rc != PRISM_OK) {
    return rc;
  }
  return prism_spine_read_last_frame_stats(out_stats);
}

int32_t prism_bridge_window_set_interaction_callbacks(
    uint64_t window_handle,
    const prism_window_interaction_callbacks_t *callbacks) {
  if (!prism_window_handle_is_valid(window_handle)) {
    return PRISM_ERR_INVALID_ARG;
  }
  int32_t init_rc = ensure_window_router_init();
  if (init_rc != PRISM_OK) {
    return init_rc;
  }
  window_route_entry_t *entry = find_route(window_handle);
  if (entry == NULL) {
    return PRISM_ERR_WINDOW_NOT_REGISTERED;
  }
  if (callbacks == NULL) {
    entry->has_interaction = 0;
    memset(&entry->interaction, 0, sizeof(entry->interaction));
  } else {
    entry->interaction = *callbacks;
    entry->has_interaction = 1;
  }
  return PRISM_OK;
}

int32_t prism_bridge_window_set_platform(
    uint64_t window_handle,
    int32_t platform_tag) {
  prism_bridge_runtime_init();
  int32_t rc = 0;
  PRISM_SPINE_CALL_I32(rc, prism_window_set_platform(window_handle, platform_tag));
  if (rc == PRISM_ERR_STALE_WINDOW) {
    g_router_stats.stale_handle_rejects += 1;
  }
  return rc;
}

int32_t prism_bridge_window_query_interaction_state(
    uint64_t window_handle,
    prism_interaction_state_t *out_state) {
  if (out_state == NULL) {
    return PRISM_ERR_INVALID_ARG;
  }
  prism_bridge_runtime_init();
  int32_t rc = 0;
  PRISM_SPINE_CALL_I32(rc, prism_window_query_interaction_state(window_handle));
  if (rc == PRISM_ERR_STALE_WINDOW) {
    g_router_stats.stale_handle_rejects += 1;
  }
  if (rc != PRISM_OK) {
    return rc;
  }
  return prism_spine_read_last_interaction_state(out_state);
}

int32_t prism_bridge_window_query_ime_rect_for_range(
    uint64_t window_handle,
    int32_t start,
    int32_t len,
    prism_ime_rect_result_t *out_rect) {
  if (out_rect == NULL) {
    return PRISM_ERR_INVALID_ARG;
  }
  prism_bridge_runtime_init();
  int32_t rc = 0;
  PRISM_SPINE_CALL_I32(rc, prism_window_query_ime_rect_for_range(window_handle, start, len));
  if (rc == PRISM_ERR_STALE_WINDOW) {
    g_router_stats.stale_handle_rejects += 1;
  }
  if (rc != PRISM_OK) {
    return rc;
  }
  return prism_spine_read_last_ime_rect(out_rect);
}

int32_t prism_bridge_window_query_ime_substring(
    uint64_t window_handle,
    int32_t start,
    int32_t len,
    prism_ime_substring_result_t *out_res,
    uint16_t *out_utf16,
    int32_t out_cap) {
  if (out_res == NULL || out_cap < 0) {
    return PRISM_ERR_INVALID_ARG;
  }
  prism_bridge_runtime_init();
  int32_t rc = 0;
  PRISM_SPINE_CALL_I32(rc, prism_window_query_ime_substring(window_handle, start, len));
  if (rc == PRISM_ERR_STALE_WINDOW) {
    g_router_stats.stale_handle_rejects += 1;
  }
  if (rc != PRISM_OK) {
    return rc;
  }
  return prism_spine_read_last_ime_substring(out_res, out_utf16, out_cap);
}

int32_t prism_bridge_window_query_workspace_snapshot(
    uint64_t window_handle,
    prism_workspace_snapshot_t *out_snap) {
  if (out_snap == NULL) {
    return PRISM_ERR_INVALID_ARG;
  }
  prism_bridge_runtime_init();
  int32_t rc = 0;
  PRISM_SPINE_CALL_I32(rc, prism_window_query_workspace_snapshot(window_handle));
  if (rc == PRISM_ERR_STALE_WINDOW) {
    g_router_stats.stale_handle_rejects += 1;
  }
  if (rc != PRISM_OK) {
    return rc;
  }
  return prism_spine_read_last_workspace_snapshot(out_snap);
}

int32_t prism_bridge_window_set_a11y_callbacks(
    uint64_t window_handle,
    const prism_window_a11y_callbacks_t *callbacks) {
  if (!prism_window_handle_is_valid(window_handle)) {
    return PRISM_ERR_INVALID_ARG;
  }
  int32_t init_rc = ensure_window_router_init();
  if (init_rc != PRISM_OK) {
    return init_rc;
  }
  window_route_entry_t *entry = find_route(window_handle);
  if (entry == NULL) {
    return PRISM_ERR_WINDOW_NOT_REGISTERED;
  }
  if (callbacks == NULL) {
    entry->has_a11y = 0;
    memset(&entry->a11y, 0, sizeof(entry->a11y));
  } else {
    entry->a11y = *callbacks;
    entry->has_a11y = 1;
  }
  return PRISM_OK;
}

int32_t prism_bridge_window_request_a11y_full_reset(uint64_t window_handle) {
  prism_bridge_runtime_init();
  int32_t rc = 0;
  PRISM_SPINE_CALL_I32(rc, prism_window_request_a11y_full_reset(window_handle));
  if (rc == PRISM_ERR_STALE_WINDOW) {
    g_router_stats.stale_handle_rejects += 1;
  }
  return rc;
}

int32_t prism_bridge_window_set_shell_callbacks(
    uint64_t window_handle,
    const prism_window_shell_callbacks_t *callbacks) {
  if (!prism_window_handle_is_valid(window_handle)) {
    return PRISM_ERR_INVALID_ARG;
  }
  int32_t init_rc = ensure_window_router_init();
  if (init_rc != PRISM_OK) {
    return init_rc;
  }
  window_route_entry_t *entry = find_route(window_handle);
  if (entry == NULL) {
    return PRISM_ERR_WINDOW_NOT_REGISTERED;
  }
  if (callbacks == NULL) {
    entry->has_shell = 0;
    memset(&entry->shell, 0, sizeof(entry->shell));
  } else {
    entry->shell = *callbacks;
    entry->has_shell = 1;
  }
  return PRISM_OK;
}

int32_t prism_bridge_window_request_menu_full_reset(uint64_t window_handle) {
  prism_bridge_runtime_init();
  int32_t rc = 0;
  PRISM_SPINE_CALL_I32(rc, prism_window_request_menu_full_reset(window_handle));
  if (rc == PRISM_ERR_STALE_WINDOW) {
    g_router_stats.stale_handle_rejects += 1;
  }
  return rc;
}

int32_t prism_bridge_window_set_image_callbacks(
    uint64_t window_handle,
    const prism_window_image_callbacks_t *callbacks) {
  if (!prism_window_handle_is_valid(window_handle)) {
    return PRISM_ERR_INVALID_ARG;
  }
  int32_t init_rc = ensure_window_router_init();
  if (init_rc != PRISM_OK) {
    return init_rc;
  }
  window_route_entry_t *entry = find_route(window_handle);
  if (entry == NULL) {
    return PRISM_ERR_WINDOW_NOT_REGISTERED;
  }
  if (callbacks == NULL) {
    entry->has_image = 0;
    memset(&entry->image, 0, sizeof(entry->image));
  } else {
    entry->image = *callbacks;
    entry->has_image = 1;
  }
  return PRISM_OK;
}

int32_t prism_bridge_window_request_image_full_reset(uint64_t window_handle) {
  prism_bridge_runtime_init();
  int32_t rc = 0;
  PRISM_SPINE_CALL_I32(rc, prism_window_request_image_full_reset(window_handle));
  if (rc == PRISM_ERR_STALE_WINDOW) {
    g_router_stats.stale_handle_rejects += 1;
  }
  return rc;
}

int32_t prism_bridge_window_set_native_slot_callbacks(
    uint64_t window_handle,
    const prism_window_native_slot_callbacks_t *callbacks) {
  if (!prism_window_handle_is_valid(window_handle)) {
    return PRISM_ERR_INVALID_ARG;
  }
  int32_t init_rc = ensure_window_router_init();
  if (init_rc != PRISM_OK) {
    return init_rc;
  }
  window_route_entry_t *entry = find_route(window_handle);
  if (entry == NULL) {
    return PRISM_ERR_WINDOW_NOT_REGISTERED;
  }
  if (callbacks == NULL) {
    entry->has_native_slot = 0;
    memset(&entry->native_slot, 0, sizeof(entry->native_slot));
  } else {
    entry->native_slot = *callbacks;
    entry->has_native_slot = 1;
  }
  return PRISM_OK;
}

int32_t prism_bridge_window_request_native_slot_full_reset(uint64_t window_handle) {
  prism_bridge_runtime_init();
  int32_t rc = 0;
  PRISM_SPINE_CALL_I32(rc, prism_window_request_native_slot_full_reset(window_handle));
  if (rc == PRISM_ERR_STALE_WINDOW) {
    g_router_stats.stale_handle_rejects += 1;
  }
  return rc;
}

static int32_t make_borrowed_mb_bytes(
    const uint8_t *src,
    size_t len,
    moonbit_bytes_t *out_mb) {
  if (out_mb == NULL || len > (size_t)INT32_MAX || (len > 0 && src == NULL)) {
    return PRISM_ERR_INVALID_ARG;
  }
  moonbit_bytes_t mb = moonbit_make_bytes_raw((int32_t)len);
  if (mb == NULL) {
    return PRISM_ERR_OUT_OF_MEMORY;
  }
  g_rc_stats.bytes_alloc_count += 1;
  g_rc_stats.live_bytes_count += 1;
  if (len > 0) {
    memcpy(mb, src, len);
  }
  *out_mb = mb;
  return PRISM_OK;
}

static void release_borrowed_mb_bytes(moonbit_bytes_t mb) {
  if (mb != NULL) {
    moonbit_decref(mb);
    g_rc_stats.bytes_decref_count += 1;
    g_rc_stats.live_bytes_count -= 1;
  }
}

static int32_t make_borrowed_utf16le_mb_bytes(
    const uint16_t *units,
    int32_t unit_len,
    moonbit_bytes_t *out_mb) {
  if (out_mb == NULL || unit_len < 0 || unit_len > PRISM_IMAGE_MAX_PATH_UTF16_LEN ||
      (unit_len > 0 && units == NULL)) {
    return PRISM_ERR_INVALID_ARG;
  }
  int32_t byte_len = unit_len * 2;
  moonbit_bytes_t mb = moonbit_make_bytes_raw(byte_len);
  if (mb == NULL) {
    return PRISM_ERR_OUT_OF_MEMORY;
  }
  g_rc_stats.bytes_alloc_count += 1;
  g_rc_stats.live_bytes_count += 1;
  uint8_t *dst = (uint8_t *)mb;
  for (int32_t i = 0; i < unit_len; i++) {
    uint16_t u = units[i];
    dst[(size_t)i * 2U + 0U] = (uint8_t)(u & 0xFFU);
    dst[(size_t)i * 2U + 1U] = (uint8_t)((u >> 8) & 0xFFU);
  }
  *out_mb = mb;
  return PRISM_OK;
}

int32_t prism_bridge_window_register_image_rgba8(
    uint64_t window_handle,
    int32_t image_id,
    int32_t width,
    int32_t height,
    int32_t stride,
    const uint8_t *pixel_bytes,
    size_t pixel_len) {
  int32_t init_rc = ensure_window_router_init();
  if (init_rc != PRISM_OK) {
    return init_rc;
  }
  moonbit_bytes_t mb = NULL;
  int32_t mb_rc = make_borrowed_mb_bytes(pixel_bytes, pixel_len, &mb);
  if (mb_rc != PRISM_OK) {
    return mb_rc;
  }
  int32_t rc = 0;
  PRISM_SPINE_CALL_I32(
      rc,
      prism_window_register_image_rgba8(
          window_handle, image_id, width, height, stride, mb));
  release_borrowed_mb_bytes(mb);
  if (rc == PRISM_ERR_STALE_WINDOW) {
    g_router_stats.stale_handle_rejects += 1;
  }
  return rc;
}

int32_t prism_bridge_window_register_image_encoded(
    uint64_t window_handle,
    int32_t image_id,
    const uint8_t *encoded_bytes,
    size_t encoded_len) {
  int32_t init_rc = ensure_window_router_init();
  if (init_rc != PRISM_OK) {
    return init_rc;
  }
  moonbit_bytes_t mb = NULL;
  int32_t mb_rc = make_borrowed_mb_bytes(encoded_bytes, encoded_len, &mb);
  if (mb_rc != PRISM_OK) {
    return mb_rc;
  }
  int32_t rc = 0;
  PRISM_SPINE_CALL_I32(rc, prism_window_register_image_encoded(window_handle, image_id, mb));
  release_borrowed_mb_bytes(mb);
  if (rc == PRISM_ERR_STALE_WINDOW) {
    g_router_stats.stale_handle_rejects += 1;
  }
  return rc;
}

int32_t prism_bridge_window_register_image_file_utf16(
    uint64_t window_handle,
    int32_t image_id,
    const uint16_t *path_utf16,
    int32_t path_utf16_len) {
  int32_t init_rc = ensure_window_router_init();
  if (init_rc != PRISM_OK) {
    return init_rc;
  }
  moonbit_bytes_t mb = NULL;
  int32_t mb_rc = make_borrowed_utf16le_mb_bytes(path_utf16, path_utf16_len, &mb);
  if (mb_rc != PRISM_OK) {
    return mb_rc;
  }
  int32_t rc = 0;
  PRISM_SPINE_CALL_I32(rc, prism_window_register_image_file(window_handle, image_id, mb));
  release_borrowed_mb_bytes(mb);
  if (rc == PRISM_ERR_STALE_WINDOW) {
    g_router_stats.stale_handle_rejects += 1;
  }
  return rc;
}

int32_t prism_bridge_window_update_image_rgba8(
    uint64_t window_handle,
    int32_t image_id,
    int32_t width,
    int32_t height,
    int32_t stride,
    const uint8_t *pixel_bytes,
    size_t pixel_len) {
  int32_t init_rc = ensure_window_router_init();
  if (init_rc != PRISM_OK) {
    return init_rc;
  }
  moonbit_bytes_t mb = NULL;
  int32_t mb_rc = make_borrowed_mb_bytes(pixel_bytes, pixel_len, &mb);
  if (mb_rc != PRISM_OK) {
    return mb_rc;
  }
  int32_t rc = 0;
  PRISM_SPINE_CALL_I32(
      rc,
      prism_window_update_image_rgba8(
          window_handle, image_id, width, height, stride, mb));
  release_borrowed_mb_bytes(mb);
  if (rc == PRISM_ERR_STALE_WINDOW) {
    g_router_stats.stale_handle_rejects += 1;
  }
  return rc;
}

int32_t prism_bridge_window_update_image_encoded(
    uint64_t window_handle,
    int32_t image_id,
    const uint8_t *encoded_bytes,
    size_t encoded_len) {
  int32_t init_rc = ensure_window_router_init();
  if (init_rc != PRISM_OK) {
    return init_rc;
  }
  moonbit_bytes_t mb = NULL;
  int32_t mb_rc = make_borrowed_mb_bytes(encoded_bytes, encoded_len, &mb);
  if (mb_rc != PRISM_OK) {
    return mb_rc;
  }
  int32_t rc = 0;
  PRISM_SPINE_CALL_I32(rc, prism_window_update_image_encoded(window_handle, image_id, mb));
  release_borrowed_mb_bytes(mb);
  if (rc == PRISM_ERR_STALE_WINDOW) {
    g_router_stats.stale_handle_rejects += 1;
  }
  return rc;
}

int32_t prism_bridge_window_update_image_file_utf16(
    uint64_t window_handle,
    int32_t image_id,
    const uint16_t *path_utf16,
    int32_t path_utf16_len) {
  int32_t init_rc = ensure_window_router_init();
  if (init_rc != PRISM_OK) {
    return init_rc;
  }
  moonbit_bytes_t mb = NULL;
  int32_t mb_rc = make_borrowed_utf16le_mb_bytes(path_utf16, path_utf16_len, &mb);
  if (mb_rc != PRISM_OK) {
    return mb_rc;
  }
  int32_t rc = 0;
  PRISM_SPINE_CALL_I32(rc, prism_window_update_image_file(window_handle, image_id, mb));
  release_borrowed_mb_bytes(mb);
  if (rc == PRISM_ERR_STALE_WINDOW) {
    g_router_stats.stale_handle_rejects += 1;
  }
  return rc;
}

int32_t prism_bridge_window_release_image(
    uint64_t window_handle,
    int32_t image_id) {
  int32_t init_rc = ensure_window_router_init();
  if (init_rc != PRISM_OK) {
    return init_rc;
  }
  int32_t rc = 0;
  PRISM_SPINE_CALL_I32(rc, prism_window_release_image(window_handle, image_id));
  if (rc == PRISM_ERR_STALE_WINDOW) {
    g_router_stats.stale_handle_rejects += 1;
  }
  return rc;
}

int32_t prism_bridge_window_query_drag_feedback(
    uint64_t window_handle,
    prism_drag_feedback_t *out_feedback) {
  if (out_feedback == NULL) {
    return PRISM_ERR_INVALID_ARG;
  }
  prism_bridge_runtime_init();
  int32_t rc = 0;
  PRISM_SPINE_CALL_I32(rc, prism_window_query_drag_feedback(window_handle));
  if (rc == PRISM_ERR_STALE_WINDOW) {
    g_router_stats.stale_handle_rejects += 1;
  }
  if (rc != PRISM_OK) {
    return rc;
  }
  return prism_spine_read_last_drag_feedback(out_feedback);
}

int32_t prism_bridge_window_read_dropped_path(
    int32_t index,
    uint16_t *out_utf16,
    int32_t out_cap,
    int32_t *out_len) {
  return prism_spine_read_last_dropped_path(index, out_utf16, out_cap, out_len);
}

int32_t prism_bridge_window_active_count(void) {
  prism_bridge_runtime_init();
  int32_t rc = 0;
  PRISM_SPINE_CALL_I32(rc, prism_window_active_count());
  return rc;
}

int32_t prism_bridge_runtime_is_clean(void) {
  prism_bridge_runtime_init();
  int32_t rc = 0;
  PRISM_SPINE_CALL_I32(rc, prism_runtime_is_clean());
  return rc;
}

int32_t prism_bridge_query_initial_window_config(
    prism_initial_window_config_t *out_config) {
  if (out_config == NULL) {
    return PRISM_ERR_INVALID_ARG;
  }
  prism_bridge_runtime_init();
  int32_t rc = 0;
  PRISM_SPINE_CALL_I32(rc, prism_query_initial_window_config());
  if (rc != PRISM_OK) {
    return rc;
  }
  return prism_spine_read_last_initial_window_config(out_config);
}

int32_t prism_bridge_probe_configure_external_app(int32_t mode) {
  prism_bridge_runtime_init();
  int32_t rc = 0;
  PRISM_SPINE_CALL_I32(rc, prism_probe_configure_external_app(mode));
  return rc;
}

int32_t prism_bridge_window_advance_clock(
    uint64_t window_handle,
    int64_t now_ms) {
  prism_bridge_runtime_init();
  int32_t rc = 0;
  PRISM_SPINE_CALL_I32(rc, prism_window_advance_clock(window_handle, now_ms));
  if (rc == PRISM_ERR_STALE_WINDOW) {
    g_router_stats.stale_handle_rejects += 1;
  }
  return rc;
}

int32_t prism_bridge_window_has_active_timers(uint64_t window_handle) {
  prism_bridge_runtime_init();
  int32_t rc = 0;
  PRISM_SPINE_CALL_I32(rc, prism_window_has_active_timers(window_handle));
  if (rc == PRISM_ERR_STALE_WINDOW) {
    g_router_stats.stale_handle_rejects += 1;
  }
  return rc;
}

int32_t prism_bridge_window_last_key_handled(uint64_t window_handle) {
  prism_bridge_runtime_init();
  int32_t rc = 0;
  PRISM_SPINE_CALL_I32(rc, prism_window_last_key_handled(window_handle));
  if (rc == PRISM_ERR_STALE_WINDOW) {
    g_router_stats.stale_handle_rejects += 1;
  }
  return rc;
}

prism_bridge_rc_stats_t prism_bridge_get_rc_stats(void) {
  return g_rc_stats;
}
