#include "prism_spine_bridge.h"

#include <string.h>

#include "moonbit.h"

/* Symbols exported by src/spine_native via #export_name */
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

static int32_t g_runtime_initialized = 0;
static prism_bridge_rc_stats_t g_rc_stats = {0, 0, 0, 0};

void prism_bridge_runtime_init(void) {
  if (!g_runtime_initialized) {
    moonbit_init();
    g_runtime_initialized = 1;
    g_rc_stats.moonbit_init_calls += 1;
  }
}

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

prism_bridge_rc_stats_t prism_bridge_get_rc_stats(void) {
  return g_rc_stats;
}
