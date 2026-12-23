#ifndef PRISM_MACOS_MENU_H
#define PRISM_MACOS_MENU_H

#import <Cocoa/Cocoa.h>
#include <stddef.h>
#include <stdint.h>

#include "prism_macos_host.h"
#include "prism_menu_tree.h"

typedef struct prism_macos_menu prism_macos_menu_t;

typedef struct prism_macos_menu_stats {
  int32_t update_calls;
  int32_t decode_errors;
  int32_t live_node_count;
  int32_t tracked_item_count;
  int32_t tracked_submenu_count;
  int32_t full_rebuild_count;
  int32_t incremental_sync_count;
  int32_t item_create_count;
  int32_t commands_dispatched;
  int32_t commands_rejected;
  int32_t reentrancy_errors;
  int32_t is_attached_to_nsapp;
  int32_t last_command_source;
  int32_t commands_via_menu_count;
  int32_t commands_via_accelerator_count;
} prism_macos_menu_stats_t;

/*
 * Tracked NSMenu and NSMenuItem subclasses for deterministic ARC zero-leak
 * accounting (`menu_live == 0` after teardown and rebuild cycles, D-05).
 */
@interface PrismMacosMenu : NSMenu
@end

@interface PrismMacosMenuItem : NSMenuItem

@property(nonatomic, readonly) int32_t prismItemId;
@property(nonatomic, readonly) int32_t prismCommandId;

@end

#ifdef __cplusplus
extern "C" {
#endif

/* Global atomic live count of all Prism-allocated menu objects across all windows. */
int32_t prism_macos_menu_live_object_count(void);

/* Internal lifecycle & integration entrypoints used by `prism_macos_host.m`. */
prism_macos_menu_t *prism_macos_menu_create(prism_macos_host_t *host);
void prism_macos_menu_on_update(
    prism_macos_menu_t *menu,
    uint64_t window_handle,
    const uint8_t *update_bytes,
    int32_t update_len);
void prism_macos_menu_flush(prism_macos_menu_t *menu);
void prism_macos_menu_note_window_became_key(prism_macos_menu_t *menu);
void prism_macos_menu_note_window_resigned_key(prism_macos_menu_t *menu);
void prism_macos_menu_teardown(prism_macos_menu_t *menu);
void prism_macos_menu_destroy(prism_macos_menu_t *menu);

/* Native AppKit NSMenu accessors, popup builder & accelerator driver. */
NSMenu *prism_macos_menu_get_main_menu(const prism_macos_menu_t *menu);
void prism_macos_menu_activate_main_menu(prism_macos_menu_t *menu);
NSMenu *prism_macos_menu_create_popup_menu(
    prism_macos_menu_t *menu,
    int32_t root_item_id);
NSMenuItem *prism_macos_menu_item_for_id(
    const prism_macos_menu_t *menu,
    int32_t item_id);
NSMenuItem *prism_macos_menu_item_for_command(
    const prism_macos_menu_t *menu,
    int32_t command_id);
BOOL prism_macos_menu_perform_key_equivalent(
    prism_macos_menu_t *menu,
    NSEvent *event);
BOOL prism_macos_menu_perform_app_key_equivalent(
    prism_macos_menu_t *menu,
    NSEvent *event);
const prism_menu_tree_t *prism_macos_menu_get_tree(const prism_macos_menu_t *menu);
prism_macos_menu_stats_t prism_macos_menu_get_stats(const prism_macos_menu_t *menu);

/* Host-level AppKit menu helpers (implemented in `prism_macos_host.m`). */
NSMenu *prism_macos_host_get_main_menu(const prism_macos_host_t *host);
void prism_macos_host_activate_main_menu(prism_macos_host_t *host);
NSMenu *prism_macos_host_create_native_popup_menu(
    prism_macos_host_t *host,
    int32_t root_item_id);
NSMenuItem *prism_macos_host_menu_item_for_id(
    const prism_macos_host_t *host,
    int32_t item_id);
NSMenuItem *prism_macos_host_menu_item_for_command(
    const prism_macos_host_t *host,
    int32_t command_id);
const prism_menu_tree_t *prism_macos_host_get_menu_tree(const prism_macos_host_t *host);
int32_t prism_macos_host_menu_request_full_reset(prism_macos_host_t *host);
int32_t prism_macos_host_apply_menu_update_for_test(
    prism_macos_host_t *host,
    const uint8_t *update_bytes,
    int32_t update_len);
int32_t prism_macos_host_perform_menu_key_equivalent(
    prism_macos_host_t *host,
    uint16_t key_code,
    const uint16_t *chars_utf16,
    int32_t chars_len,
    const uint16_t *chars_ignoring_mods_utf16,
    int32_t chars_ignoring_mods_len,
    int32_t modifiers);

/* Focus-first standard edit shortcut helpers (implemented in `prism_macos_host.m`). */
int prism_macos_host_should_route_standard_edit_shortcut(
    const prism_macos_host_t *host,
    NSEvent *event);
void prism_macos_host_dispatch_editor_priority_shortcut(
    prism_macos_host_t *host,
    NSEvent *event);

#ifdef __cplusplus
}
#endif

#endif /* PRISM_MACOS_MENU_H */
