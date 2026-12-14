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

/*
 * Initializes the MoonBit native runtime exactly once on the UI thread.
 * Safe to call multiple times (subsequent calls are no-ops).
 */
void prism_bridge_runtime_init(void);

/* Registers the host callback vtable (verifies ABI version and struct size). */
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

/* Returns count of currently live sessions in the MoonBit native registry. */
int32_t prism_bridge_active_session_count(void);

/* Returns exact MoonBit runtime init & moonbit_make_bytes_raw/decref balance stats. */
prism_bridge_rc_stats_t prism_bridge_get_rc_stats(void);

#ifdef __cplusplus
}
#endif

#endif /* PRISM_SPINE_BRIDGE_H */
