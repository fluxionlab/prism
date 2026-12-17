#ifndef PRISM_MENU_TREE_H
#define PRISM_MENU_TREE_H

#include <stddef.h>
#include <stdint.h>

#include "prism_wire.h"

#ifdef __cplusplus
extern "C" {
#endif

/*
 * Portable ISO C11 incremental application menu mirror tree (D-03).
 * Decodes and applies `MenuUpdate` ("PRMM" v1) packets into a per-window
 * dynamic node table with lifecycle hooks and a single authoritative
 * enabled/ancestor/modal command gate shared across macOS NSMenu and
 * Windows HMENU/HACCEL hosts.
 */
typedef struct prism_menu_node {
  int32_t item_id;
  int32_t parent_id;
  int32_t kind;
  int32_t command_id;
  int32_t state_flags;
  int32_t shortcut_key_code_tag;
  int32_t shortcut_key_arg;
  int32_t shortcut_modifiers;
  int32_t *children;
  int32_t child_count;
  int32_t child_capacity;
  uint16_t *title_utf16;
  int32_t title_utf16_len;
  int32_t title_capacity;
  uint16_t *shortcut_text_utf16;
  int32_t shortcut_text_utf16_len;
  int32_t shortcut_text_capacity;
} prism_menu_node_t;

typedef void (*prism_menu_on_tree_reset_fn)(void *user_data);
typedef void (*prism_menu_on_item_upsert_fn)(
    void *user_data,
    const prism_menu_node_t *node,
    int32_t is_new);
typedef void (*prism_menu_on_item_remove_fn)(void *user_data, int32_t item_id);
typedef void (*prism_menu_on_roots_changed_fn)(
    void *user_data,
    const int32_t *root_ids,
    int32_t root_count);
typedef void (*prism_menu_on_modal_changed_fn)(
    void *user_data,
    int32_t previous_modal_active,
    int32_t current_modal_active);

typedef struct prism_menu_tree_hooks {
  void *user_data;
  prism_menu_on_tree_reset_fn on_tree_reset;
  prism_menu_on_item_upsert_fn on_item_upsert;
  prism_menu_on_item_remove_fn on_item_remove;
  prism_menu_on_roots_changed_fn on_roots_changed;
  prism_menu_on_modal_changed_fn on_modal_changed;
} prism_menu_tree_hooks_t;

typedef struct prism_menu_slot {
  int32_t key; /* 0 = empty, -1 = tombstone, >= 1 = live item_id */
  prism_menu_node_t node;
} prism_menu_slot_t;

typedef struct prism_menu_tree {
  prism_menu_slot_t *slots;
  size_t capacity;
  size_t live_count;
  size_t used_count;
  int32_t *root_ids;
  int32_t root_count;
  int32_t root_capacity;
  int32_t seq;
  int32_t modal_active;
  int32_t last_flags;
  int32_t last_upsert_count;
  int32_t last_remove_count;
  int64_t update_count;
  int64_t reset_count;
  int64_t total_upserts;
  int64_t total_removes;
  int64_t modal_change_count;
  prism_menu_tree_hooks_t hooks;
} prism_menu_tree_t;

typedef void (*prism_menu_node_visitor_fn)(
    const prism_menu_node_t *node,
    void *ctx);

/* Initializes an empty menu mirror tree with optional lifecycle hooks (may be NULL). */
void prism_menu_tree_init(
    prism_menu_tree_t *tree,
    const prism_menu_tree_hooks_t *hooks);

/* Updates or clears lifecycle hooks on an initialized menu mirror tree. */
void prism_menu_tree_set_hooks(
    prism_menu_tree_t *tree,
    const prism_menu_tree_hooks_t *hooks);

/* Removes all live items (firing on_item_remove & on_tree_reset) while keeping table usable. */
void prism_menu_tree_clear(prism_menu_tree_t *tree);

/* Clears all live items and frees all internal heap allocations. */
void prism_menu_tree_destroy(prism_menu_tree_t *tree);

/*
 * Strictly validates and applies a raw `MenuUpdate` ("PRMM" v1) buffer.
 * Transactional against protocol errors: malformed packets leave `tree` untouched.
 */
int32_t prism_menu_tree_apply_bytes(
    prism_menu_tree_t *tree,
    const uint8_t *bytes,
    size_t len,
    int32_t *out_err_offset);

/* Applies a previously validated `prism_menu_update_view_t` to `tree`. */
int32_t prism_menu_tree_apply_view(
    prism_menu_tree_t *tree,
    const prism_menu_update_view_t *view);

/* Looks up a live menu node by positive `item_id` in O(1) expected time. */
const prism_menu_node_t *prism_menu_tree_find(
    const prism_menu_tree_t *tree,
    int32_t item_id);

/* Finds a live Action/Checkbox menu node matching positive `command_id` (or NULL). */
const prism_menu_node_t *prism_menu_tree_find_by_command(
    const prism_menu_tree_t *tree,
    int32_t command_id);

/* Finds the first live menu node whose UTF-16 title equals `ascii_title` (or NULL). */
const prism_menu_node_t *prism_menu_tree_find_by_title_ascii(
    const prism_menu_tree_t *tree,
    const char *ascii_title);

/*
 * Single-authority effective-enablement check: returns 1 iff `item_id` is live,
 * is not a separator, has ENABLED and EFFECTIVE_ENABLED set, is not disabled by
 * active modal state, and every ancestor submenu up to a root is likewise enabled.
 */
int32_t prism_menu_tree_is_effectively_enabled(
    const prism_menu_tree_t *tree,
    int32_t item_id);

/*
 * Single-authority command gate shared by macOS and Windows hosts (D-03):
 * returns 1 iff a live Action/Checkbox with `command_id` exists and is
 * effectively enabled under the current ancestor chain and modal state.
 */
int32_t prism_menu_tree_can_invoke_command(
    const prism_menu_tree_t *tree,
    int32_t command_id);

/* Returns the count of currently live menu nodes in `tree`. */
int32_t prism_menu_tree_live_count(const prism_menu_tree_t *tree);

/* Visits every live menu node in `tree`; returns number of nodes visited. */
int32_t prism_menu_tree_for_each(
    const prism_menu_tree_t *tree,
    prism_menu_node_visitor_fn visitor,
    void *ctx);

/* Compares a UTF-16 slice against a NUL-terminated ASCII string (returns 1 if equal). */
int32_t prism_menu_utf16_equals_ascii(
    const uint16_t *u16,
    int32_t len,
    const char *ascii);

/*
 * Test-only deterministic OOM injector: when `countdown >= 0`, causes the
 * `(countdown + 1)`-th internal heap allocation in `prism_menu_tree` to fail
 * once and then resets to disabled (`-1`). Pass `< 0` to disable.
 */
void prism_menu_tree_debug_fail_next_alloc(int32_t countdown);

#ifdef __cplusplus
}
#endif

#endif /* PRISM_MENU_TREE_H */
