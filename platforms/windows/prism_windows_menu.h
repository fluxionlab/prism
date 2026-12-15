#ifndef PRISM_WINDOWS_MENU_H
#define PRISM_WINDOWS_MENU_H

#include <stddef.h>
#include <stdint.h>

#include "prism_menu_tree.h"
#include "prism_windows_host.h"

#ifdef _WIN32
#ifndef WIN32_LEAN_AND_MEAN
#define WIN32_LEAN_AND_MEAN
#endif
#ifndef NOMINMAX
#define NOMINMAX
#endif
#include <windows.h>
#endif

#ifdef __cplusplus
extern "C" {
#endif

typedef struct prism_windows_menu prism_windows_menu_t;

typedef struct prism_windows_menu_stats {
  int32_t update_calls;
  int32_t decode_errors;
  int32_t live_node_count;
  int32_t hmenu_live_count;
  int32_t haccel_live_count;
  int32_t hmenu_create_count;
  int32_t full_rebuild_count;
  int32_t incremental_sync_count;
  int32_t commands_dispatched;
  int32_t commands_rejected;
  int32_t reentrancy_errors;
  int32_t attached_to_hwnd;
} prism_windows_menu_stats_t;

/*
 * Global atomic live handle counts across all Windows hosts (D-06, R5).
 * Both must reach 0 after windows are closed/destroyed.
 */
int32_t prism_windows_menu_live_hmenu_count(void);
int32_t prism_windows_menu_live_haccel_count(void);

#ifdef _WIN32

/* Internal lifecycle & integration entrypoints used by `prism_windows_host.cpp`. */
prism_windows_menu_t *prism_windows_menu_create(prism_windows_host_t *host);
void prism_windows_menu_on_update(
    prism_windows_menu_t *menu,
    uint64_t window_handle,
    const uint8_t *update_bytes,
    int32_t update_len);
void prism_windows_menu_flush(prism_windows_menu_t *menu);
void prism_windows_menu_teardown(prism_windows_menu_t *menu);
void prism_windows_menu_destroy(prism_windows_menu_t *menu);

/* Handles Win32 `WM_COMMAND` with single-authority `prism_menu_tree_can_invoke_command` gate. */
int32_t prism_windows_menu_handle_wm_command(
    prism_windows_menu_t *menu,
    int32_t command_id,
    int32_t source,
    int32_t *out_handled);

/* Drives real Win32 `TranslateAcceleratorW` against the host's live `HACCEL`. */
int32_t prism_windows_menu_translate_accelerator(
    prism_windows_menu_t *menu,
    uint32_t vk,
    int32_t modifiers);

/* Native Win32 `HMENU` / `HACCEL` inspection helpers. */
HMENU prism_windows_menu_get_hmenu(const prism_windows_menu_t *menu);
HACCEL prism_windows_menu_get_haccel(const prism_windows_menu_t *menu);
HMENU prism_windows_menu_get_submenu_for_id(
    const prism_windows_menu_t *menu,
    int32_t item_id);
int32_t prism_windows_menu_find_hmenu_item_by_id(
    const prism_windows_menu_t *menu,
    int32_t item_id,
    HMENU *out_parent,
    UINT *out_pos);
int32_t prism_windows_menu_find_hmenu_item_by_command(
    const prism_windows_menu_t *menu,
    int32_t command_id,
    HMENU *out_parent,
    UINT *out_pos);
const prism_menu_tree_t *prism_windows_menu_get_tree(const prism_windows_menu_t *menu);
prism_windows_menu_stats_t prism_windows_menu_get_stats(const prism_windows_menu_t *menu);

/* Host-level Win32 `HMENU` / `HACCEL` wrappers (implemented in `prism_windows_host.cpp`). */
int32_t prism_windows_host_attach_hmenu(prism_windows_host_t *host, HMENU hmenu);
HMENU prism_windows_host_get_hmenu(const prism_windows_host_t *host);
HACCEL prism_windows_host_get_haccel(const prism_windows_host_t *host);
HMENU prism_windows_host_get_submenu_for_id(
    const prism_windows_host_t *host,
    int32_t item_id);
int32_t prism_windows_host_find_hmenu_item_by_id(
    const prism_windows_host_t *host,
    int32_t item_id,
    HMENU *out_parent,
    UINT *out_pos);
int32_t prism_windows_host_find_hmenu_item_by_command(
    const prism_windows_host_t *host,
    int32_t command_id,
    HMENU *out_parent,
    UINT *out_pos);
int32_t prism_windows_host_send_win32_menu_command(
    prism_windows_host_t *host,
    int32_t command_id,
    int32_t is_accelerator);
int32_t prism_windows_host_translate_accelerator(
    prism_windows_host_t *host,
    uint32_t vk,
    int32_t modifiers);

#endif /* _WIN32 */

/* Cross-platform host menu mirror & reset helpers. */
const prism_menu_tree_t *prism_windows_host_get_menu_tree(const prism_windows_host_t *host);
int32_t prism_windows_host_menu_request_full_reset(prism_windows_host_t *host);

#ifdef __cplusplus
}
#endif

#endif /* PRISM_WINDOWS_MENU_H */
