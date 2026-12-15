#ifndef PRISM_WINDOWS_A11Y_H
#define PRISM_WINDOWS_A11Y_H

#include <stddef.h>
#include <stdint.h>

#include "prism_a11y_tree.h"
#include "prism_windows_host.h"

#ifdef _WIN32
#ifndef WIN32_LEAN_AND_MEAN
#define WIN32_LEAN_AND_MEAN
#endif
#ifndef NOMINMAX
#define NOMINMAX
#endif
#include <windows.h>
#include <oleauto.h>
#include <uiautomation.h>
#endif

#ifdef __cplusplus
extern "C" {
#endif

typedef struct prism_windows_a11y prism_windows_a11y_t;

typedef struct prism_windows_a11y_focus_notif {
  int32_t previous_id;
  int32_t current_id;
  int32_t uia_hr; /* HRESULT returned by UiaRaiseAutomationEvent */
} prism_windows_a11y_focus_notif_t;

typedef struct prism_windows_a11y_stats {
  int32_t update_calls;
  int32_t decode_errors;
  int32_t live_node_count;
  int32_t exposed_node_count;
  int32_t provider_live_count;
  int32_t wm_getobject_count;
  int32_t focus_notifications_posted;
  int32_t actions_dispatched;
  int32_t actions_rejected;
  int32_t reentrancy_errors;
} prism_windows_a11y_stats_t;

#ifdef _WIN32
typedef void (*prism_windows_a11y_focus_observer_fn)(
    void *ctx,
    int32_t previous_id,
    int32_t current_id,
    HRESULT uia_hr,
    IRawElementProviderSimple *posted_provider);
#endif

/*
 * Global atomic live count of all custom Windows UIAutomation COM Provider
 * instances (node providers and text range providers) across all windows.
 * Must reach 0 after windows are destroyed and all external COM refs released.
 */
int32_t prism_windows_a11y_live_provider_count(void);

#ifdef _WIN32

/* Maps a Prism `PRISM_A11Y_ROLE_*` tag (`1..13`) to UIA ControlTypeId / localized type. */
int32_t prism_windows_a11y_control_type_for_role(int32_t role_tag);
const wchar_t *prism_windows_a11y_localized_type_for_role(int32_t role_tag);

/* Internal lifecycle & integration entrypoints used by `prism_windows_host.cpp`. */
prism_windows_a11y_t *prism_windows_a11y_create(prism_windows_host_t *host);
void prism_windows_a11y_on_update(
    prism_windows_a11y_t *a11y,
    uint64_t window_handle,
    const uint8_t *update_bytes,
    int32_t update_len);
void prism_windows_a11y_flush_notifications(prism_windows_a11y_t *a11y);
void prism_windows_a11y_teardown_tree(prism_windows_a11y_t *a11y);
void prism_windows_a11y_destroy(prism_windows_a11y_t *a11y);

/* Handles Win32 `WM_GETOBJECT` (`UiaRootObjectId`) via `UiaReturnRawElementProvider`. */
LRESULT prism_windows_a11y_handle_wm_getobject(
    prism_windows_a11y_t *a11y,
    HWND hwnd,
    WPARAM wparam,
    LPARAM lparam);

/*
 * Obtains an AddRef'd COM pointer to the root `IRawElementProviderFragmentRoot`
 * (or specific node's `IRawElementProviderSimple`) currently exposed by `a11y`.
 * Caller MUST call `Release()` when done.
 */
HRESULT prism_windows_a11y_get_root_provider(
    prism_windows_a11y_t *a11y,
    IRawElementProviderFragmentRoot **out_root);
HRESULT prism_windows_a11y_get_provider_for_node_id(
    prism_windows_a11y_t *a11y,
    int32_t node_id,
    IRawElementProviderSimple **out_provider);

/*
 * Explicit UTF-16 length value setter over an `IValueProvider` (preserving embedded
 * NUL code units alongside Emoji surrogate pairs, which C-string `LPCWSTR` truncates).
 */
HRESULT prism_windows_a11y_value_provider_set_bstr(
    IValueProvider *value_provider,
    BSTR value_bstr);

/* Returns the Prism node_id owned by a custom provider (or 0 if disconnected/foreign). */
int32_t prism_windows_a11y_provider_node_id(IRawElementProviderSimple *provider);

const prism_a11y_tree_t *prism_windows_a11y_get_tree(const prism_windows_a11y_t *a11y);
prism_windows_a11y_stats_t prism_windows_a11y_get_stats(const prism_windows_a11y_t *a11y);

void prism_windows_a11y_set_focus_observer(
    prism_windows_a11y_t *a11y,
    prism_windows_a11y_focus_observer_fn observer,
    void *ctx);
int32_t prism_windows_a11y_get_focus_notification_count(const prism_windows_a11y_t *a11y);
int32_t prism_windows_a11y_get_focus_notification(
    const prism_windows_a11y_t *a11y,
    int32_t index,
    prism_windows_a11y_focus_notif_t *out_notif);
void prism_windows_a11y_clear_focus_notifications(prism_windows_a11y_t *a11y);

/* Host-level Win32 & accessibility inspection helpers (implemented in `prism_windows_host.cpp`). */
HWND prism_windows_host_get_hwnd(const prism_windows_host_t *host);
int32_t prism_windows_host_is_closed_or_destroyed(const prism_windows_host_t *host);
void prism_windows_host_note_wrong_handle_callback(prism_windows_host_t *host);

HRESULT prism_windows_host_get_a11y_root_provider(
    prism_windows_host_t *host,
    IRawElementProviderFragmentRoot **out_root);
HRESULT prism_windows_host_get_a11y_provider_for_node_id(
    prism_windows_host_t *host,
    int32_t node_id,
    IRawElementProviderSimple **out_provider);
void prism_windows_host_set_a11y_focus_observer(
    prism_windows_host_t *host,
    prism_windows_a11y_focus_observer_fn observer,
    void *ctx);

#endif /* _WIN32 */

/* Cross-platform host accessibility inspection helpers. */
const prism_a11y_tree_t *prism_windows_host_get_a11y_tree(const prism_windows_host_t *host);
int32_t prism_windows_host_get_a11y_focus_notification_count(const prism_windows_host_t *host);
int32_t prism_windows_host_get_a11y_focus_notification(
    const prism_windows_host_t *host,
    int32_t index,
    prism_windows_a11y_focus_notif_t *out_notif);
void prism_windows_host_clear_a11y_focus_notifications(prism_windows_host_t *host);
int32_t prism_windows_host_a11y_request_full_reset(prism_windows_host_t *host);

#ifdef __cplusplus
}
#endif

#endif /* PRISM_WINDOWS_A11Y_H */
