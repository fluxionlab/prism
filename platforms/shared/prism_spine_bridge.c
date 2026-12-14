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
extern uint64_t prism_window_create_utf16_probe(
    double width,
    double height,
    double scale_factor);
extern int32_t prism_window_render_frame(uint64_t window_handle);
extern int32_t prism_window_dispatch_event_wire(
    uint64_t window_handle,
    moonbit_bytes_t event_bytes);
extern int32_t prism_window_ack_frame(uint64_t window_handle, int32_t frame_seq);
extern int32_t prism_window_reject_frame(uint64_t window_handle, int32_t frame_seq);
extern int32_t prism_window_surface_lost(uint64_t window_handle);
extern int32_t prism_window_destroy(uint64_t window_handle);
extern int32_t prism_window_query_diagnostics(uint64_t window_handle);
extern int32_t prism_window_query_last_stats(uint64_t window_handle);
extern int32_t prism_window_active_count(void);
extern int32_t prism_runtime_is_clean(void);

static int32_t g_runtime_initialized = 0;
static prism_bridge_rc_stats_t g_rc_stats = {0, 0, 0, 0};

/* ---- Multi-window per-handle routing table ---- */

typedef struct window_route_entry {
  uint64_t window_handle;
  prism_window_callbacks_t callbacks;
} window_route_entry_t;

static window_route_entry_t *g_routes = NULL;
static size_t g_route_count = 0;
static size_t g_route_capacity = 0;
static int32_t g_window_router_initialized = 0;
static prism_window_router_stats_t g_router_stats = {0, 0, 0, 0, 0};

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
  return prism_spine_create(app_kind, width, height, scale_factor);
}

int32_t prism_bridge_create_utf16_probe(
    double width,
    double height,
    double scale_factor) {
  prism_bridge_runtime_init();
  return prism_spine_create_utf16_probe(width, height, scale_factor);
}

int32_t prism_bridge_render_frame(int32_t session_id) {
  prism_bridge_runtime_init();
  return prism_spine_render_frame(session_id);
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
  int32_t rc = prism_spine_dispatch_event_wire(session_id, mb);
  moonbit_decref(mb);
  g_rc_stats.bytes_decref_count += 1;
  g_rc_stats.live_bytes_count -= 1;
  return rc;
}

int32_t prism_bridge_dispatch_event(int32_t session_id, const prism_host_event_t *event) {
  uint8_t buf[PRISM_HOST_EVENT_BYTES];
  int32_t enc_rc = prism_encode_host_event(event, buf);
  if (enc_rc != PRISM_OK) {
    return enc_rc;
  }
  return prism_bridge_dispatch_raw_event_bytes(session_id, buf, sizeof(buf));
}

int32_t prism_bridge_destroy_session(int32_t session_id) {
  prism_bridge_runtime_init();
  return prism_spine_destroy(session_id);
}

int32_t prism_bridge_get_diagnostics(
    int32_t session_id,
    prism_session_diagnostics_t *out_diag) {
  if (out_diag == NULL) {
    return PRISM_ERR_INVALID_ARG;
  }
  prism_bridge_runtime_init();
  int32_t rc = prism_spine_query_diagnostics(session_id);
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
  int32_t rc = prism_spine_query_last_stats(session_id);
  if (rc != PRISM_OK) {
    return rc;
  }
  return prism_spine_read_last_frame_stats(out_stats);
}

int32_t prism_bridge_active_session_count(void) {
  prism_bridge_runtime_init();
  return prism_spine_active_session_count();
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
  uint64_t handle = prism_window_create(app_kind, width, height, scale_factor);
  if (handle == PRISM_INVALID_WINDOW_HANDLE) {
    int32_t err = prism_spine_last_window_error();
    return (err != PRISM_OK) ? err : PRISM_ERR_INVALID_ARG;
  }
  int32_t reg_rc = prism_bridge_window_register(handle, callbacks);
  if (reg_rc != PRISM_OK) {
    (void)prism_window_destroy(handle);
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
  uint64_t handle = prism_window_create_utf16_probe(width, height, scale_factor);
  if (handle == PRISM_INVALID_WINDOW_HANDLE) {
    int32_t err = prism_spine_last_window_error();
    return (err != PRISM_OK) ? err : PRISM_ERR_INVALID_ARG;
  }
  int32_t reg_rc = prism_bridge_window_register(handle, callbacks);
  if (reg_rc != PRISM_OK) {
    (void)prism_window_destroy(handle);
    return reg_rc;
  }
  *out_handle = handle;
  return PRISM_OK;
}

int32_t prism_bridge_window_render_frame(uint64_t window_handle) {
  int32_t init_rc = ensure_window_router_init();
  if (init_rc != PRISM_OK) {
    return init_rc;
  }
  int32_t rc = prism_window_render_frame(window_handle);
  if (rc == PRISM_ERR_STALE_WINDOW) {
    g_router_stats.stale_handle_rejects += 1;
  }
  return rc;
}

int32_t prism_bridge_window_dispatch_raw_event_bytes(
    uint64_t window_handle,
    const uint8_t *raw_bytes,
    size_t raw_len) {
  int32_t init_rc = ensure_window_router_init();
  if (init_rc != PRISM_OK) {
    return init_rc;
  }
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
  int32_t rc = prism_window_dispatch_event_wire(window_handle, mb);
  moonbit_decref(mb);
  g_rc_stats.bytes_decref_count += 1;
  g_rc_stats.live_bytes_count -= 1;

  if (rc == PRISM_ERR_STALE_WINDOW) {
    g_router_stats.stale_handle_rejects += 1;
  } else if (rc == PRISM_OK &&
             raw_len == (size_t)PRISM_HOST_EVENT_BYTES &&
             read_event_tag_le(raw_bytes, raw_len) == PRISM_EVENT_TAG_CLOSE) {
    (void)prism_bridge_window_unregister(window_handle);
  }
  return rc;
}

int32_t prism_bridge_window_dispatch_event(
    uint64_t window_handle,
    const prism_host_event_t *event) {
  uint8_t buf[PRISM_HOST_EVENT_BYTES];
  int32_t enc_rc = prism_encode_host_event(event, buf);
  if (enc_rc != PRISM_OK) {
    return enc_rc;
  }
  return prism_bridge_window_dispatch_raw_event_bytes(window_handle, buf, sizeof(buf));
}

int32_t prism_bridge_window_ack_frame(uint64_t window_handle, int32_t frame_seq) {
  int32_t init_rc = ensure_window_router_init();
  if (init_rc != PRISM_OK) {
    return init_rc;
  }
  int32_t rc = prism_window_ack_frame(window_handle, frame_seq);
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
  int32_t rc = prism_window_reject_frame(window_handle, frame_seq);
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
  int32_t rc = prism_window_surface_lost(window_handle);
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
  int32_t rc = prism_window_destroy(window_handle);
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
  int32_t rc = prism_window_query_diagnostics(window_handle);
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
  int32_t rc = prism_window_query_last_stats(window_handle);
  if (rc == PRISM_ERR_STALE_WINDOW) {
    g_router_stats.stale_handle_rejects += 1;
  }
  if (rc != PRISM_OK) {
    return rc;
  }
  return prism_spine_read_last_frame_stats(out_stats);
}

int32_t prism_bridge_window_active_count(void) {
  prism_bridge_runtime_init();
  return prism_window_active_count();
}

int32_t prism_bridge_runtime_is_clean(void) {
  prism_bridge_runtime_init();
  return prism_runtime_is_clean();
}

prism_bridge_rc_stats_t prism_bridge_get_rc_stats(void) {
  return g_rc_stats;
}
