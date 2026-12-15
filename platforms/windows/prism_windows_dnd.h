#ifndef PRISM_WINDOWS_DND_H
#define PRISM_WINDOWS_DND_H

#include <stddef.h>
#include <stdint.h>

#include "prism_windows_host.h"

#ifdef _WIN32
#ifndef WIN32_LEAN_AND_MEAN
#define WIN32_LEAN_AND_MEAN
#endif
#ifndef NOMINMAX
#define NOMINMAX
#endif
#include <windows.h>
#include <ole2.h>
#include <oleidl.h>
#endif

#ifdef __cplusplus
extern "C" {
#endif

typedef struct prism_windows_dnd prism_windows_dnd_t;

typedef struct prism_windows_dnd_stats {
  int32_t ole_init_hr;
  int32_t ole_register_hr;
  int32_t ole_revoke_hr;
  int32_t registered_with_ole;
  int32_t drag_enter_count;
  int32_t drag_over_count;
  int32_t drag_leave_count;
  int32_t drop_count;
  int32_t drop_target_live_count;
} prism_windows_dnd_stats_t;

/*
 * Global atomic live count of all COM `IDropTarget` instances across all
 * Windows hosts (D-06, R5). Must reach 0 after windows are destroyed and
 * all external COM references are released.
 */
int32_t prism_windows_dnd_live_drop_target_count(void);

#ifdef _WIN32

/* Internal lifecycle & integration entrypoints used by `prism_windows_host.cpp`. */
prism_windows_dnd_t *prism_windows_dnd_create(prism_windows_host_t *host);
void prism_windows_dnd_revoke(prism_windows_dnd_t *dnd);
void prism_windows_dnd_destroy(prism_windows_dnd_t *dnd);

/*
 * Obtains an AddRef'd COM `IDropTarget *` mounted on `dnd` (caller MUST Release).
 * Returns E_POINTER if `out_target == NULL`, or E_FAIL if already revoked/destroyed.
 */
HRESULT prism_windows_dnd_get_drop_target(
    prism_windows_dnd_t *dnd,
    IDropTarget **out_target);

prism_windows_dnd_stats_t prism_windows_dnd_get_stats(const prism_windows_dnd_t *dnd);

/* Host-level COM `IDropTarget` accessor (implemented in `prism_windows_host.cpp`). */
HRESULT prism_windows_host_get_drop_target(
    prism_windows_host_t *host,
    IDropTarget **out_target);

#endif /* _WIN32 */

/* Cross-platform host drag feedback & normalized dropped path readback helpers (N-02). */
int32_t prism_windows_host_query_drag_feedback(
    const prism_windows_host_t *host,
    prism_drag_feedback_t *out_feedback);
int32_t prism_windows_host_read_dropped_path(
    int32_t index,
    uint16_t *out_utf16,
    int32_t out_cap,
    int32_t *out_len);

#ifdef __cplusplus
}
#endif

#endif /* PRISM_WINDOWS_DND_H */
