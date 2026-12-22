#ifndef PRISM_A11Y_TREE_H
#define PRISM_A11Y_TREE_H

#include <stddef.h>
#include <stdint.h>

#include "prism_wire.h"

#ifdef __cplusplus
extern "C" {
#endif

/*
 * Portable ISO C11 incremental accessibility mirror tree (D-05).
 * Decodes and applies `A11yUpdate` ("PRMA" v1) packets into a per-window
 * dynamic node table with lifecycle hooks so macOS NSAccessibility and
 * Windows UIAutomation share a single authoritative merge/exposure engine.
 */
typedef struct prism_a11y_node {
  int32_t node_id;
  int32_t parent_id;
  int32_t role;
  int32_t state_flags;
  int32_t action_mask;
  int32_t selection_start;
  int32_t selection_end;
  int32_t row_count;
  int32_t row_index;
  int32_t col_count;
  int32_t col_index;
  int32_t tree_level;
  prism_rect_t bounds;
  int32_t *children;
  int32_t child_count;
  int32_t child_capacity;
  uint16_t *name_utf16;
  int32_t name_utf16_len;
  int32_t name_capacity;
  uint16_t *value_utf16;
  int32_t value_utf16_len;
  int32_t value_capacity;
  uint16_t *identifier_utf16;
  int32_t identifier_utf16_len;
  int32_t identifier_capacity;
} prism_a11y_node_t;

typedef void (*prism_a11y_on_tree_reset_fn)(void *user_data);
typedef void (*prism_a11y_on_node_upsert_fn)(
    void *user_data,
    const prism_a11y_node_t *node,
    int32_t is_new);
typedef void (*prism_a11y_on_node_remove_fn)(void *user_data, int32_t node_id);
typedef void (*prism_a11y_on_focus_changed_fn)(
    void *user_data,
    int32_t previous_id,
    int32_t current_id);
typedef void (*prism_a11y_on_modal_changed_fn)(
    void *user_data,
    int32_t previous_modal_id,
    int32_t current_modal_id);

typedef struct prism_a11y_tree_hooks {
  void *user_data;
  prism_a11y_on_tree_reset_fn on_tree_reset;
  prism_a11y_on_node_upsert_fn on_node_upsert;
  prism_a11y_on_node_remove_fn on_node_remove;
  prism_a11y_on_focus_changed_fn on_focus_changed;
  prism_a11y_on_modal_changed_fn on_modal_changed;
} prism_a11y_tree_hooks_t;

typedef struct prism_a11y_slot {
  int32_t key; /* 0 = empty, -1 = tombstone, >= 1 = live node_id */
  prism_a11y_node_t node;
} prism_a11y_slot_t;

typedef struct prism_a11y_tree {
  prism_a11y_slot_t *slots;
  size_t capacity;
  size_t live_count;
  size_t used_count; /* live + tombstones */
  int32_t seq;
  int32_t root_id;
  int32_t focused_id;
  int32_t active_modal_id;
  int64_t update_count;
  int64_t reset_count;
  int64_t total_upserts;
  int64_t total_removes;
  int32_t last_upsert_count;
  int32_t last_remove_count;
  int32_t last_flags;
  int64_t focus_change_count;
  int64_t modal_change_count;
  prism_a11y_tree_hooks_t hooks;
} prism_a11y_tree_t;

typedef void (*prism_a11y_node_visitor_fn)(
    const prism_a11y_node_t *node,
    void *ctx);

/* Initializes an empty mirror tree with optional lifecycle hooks (may be NULL). */
void prism_a11y_tree_init(
    prism_a11y_tree_t *tree,
    const prism_a11y_tree_hooks_t *hooks);

/* Updates or clears lifecycle hooks on an initialized tree. */
void prism_a11y_tree_set_hooks(
    prism_a11y_tree_t *tree,
    const prism_a11y_tree_hooks_t *hooks);

/* Removes all live nodes (firing on_node_remove & on_tree_reset) while keeping table usable. */
void prism_a11y_tree_clear(prism_a11y_tree_t *tree);

/* Clears all live nodes and releases all internal table heap storage. */
void prism_a11y_tree_destroy(prism_a11y_tree_t *tree);

/*
 * Strictly validates and applies a raw `A11yUpdate` ("PRMA" v1) buffer.
 * Transactional against protocol errors: malformed packets leave `tree` untouched.
 */
int32_t prism_a11y_tree_apply_bytes(
    prism_a11y_tree_t *tree,
    const uint8_t *bytes,
    size_t len,
    int32_t *out_err_offset);

/* Applies a previously validated `prism_a11y_update_view_t` to `tree`. */
int32_t prism_a11y_tree_apply_view(
    prism_a11y_tree_t *tree,
    const prism_a11y_update_view_t *view);

/* Looks up a live node by positive `node_id` in O(1) expected time. */
const prism_a11y_node_t *prism_a11y_tree_find(
    const prism_a11y_tree_t *tree,
    int32_t node_id);

/*
 * Single-authority exposure check (N-03): returns 1 iff `node_id` is live,
 * has no HIDDEN ancestor, and is reachable within the active modal subtree
 * (or the full tree when `active_modal_id == 0`).
 */
int32_t prism_a11y_tree_is_exposed(
    const prism_a11y_tree_t *tree,
    int32_t node_id);

/* Returns the count of currently live nodes in the mirror tree. */
int32_t prism_a11y_tree_live_count(const prism_a11y_tree_t *tree);

/* Returns the count of currently exposed (non-hidden, modal-filtered) nodes. */
int32_t prism_a11y_tree_exposed_count(const prism_a11y_tree_t *tree);

/* Visits every live node in the mirror tree; returns number of nodes visited. */
int32_t prism_a11y_tree_for_each(
    const prism_a11y_tree_t *tree,
    prism_a11y_node_visitor_fn visitor,
    void *ctx);

/* Compares a UTF-16 slice against a NUL-terminated ASCII string (returns 1 if equal). */
int32_t prism_a11y_utf16_equals_ascii(
    const uint16_t *u16,
    int32_t len,
    const char *ascii);

/* Finds the first exposed node matching `role` and ASCII `name` (or NULL). */
const prism_a11y_node_t *prism_a11y_tree_find_exposed_by_role_and_name(
    const prism_a11y_tree_t *tree,
    int32_t role,
    const char *ascii_name);

/* Counts exposed nodes matching `role`. */
int32_t prism_a11y_tree_count_exposed_by_role(
    const prism_a11y_tree_t *tree,
    int32_t role);

#ifdef __cplusplus
}
#endif

#endif /* PRISM_A11Y_TREE_H */
