#ifndef PRISM_NATIVE_SLOT_TREE_H
#define PRISM_NATIVE_SLOT_TREE_H

#include <stddef.h>
#include <stdint.h>

#include "prism_wire.h"

#ifdef __cplusplus
extern "C" {
#endif

/*
 * Portable ISO C11 incremental native surface slot mirror table (D-02, R-02).
 * Decodes and applies `NativeSlotUpdate` ("PRMS" v1) packets into a per-window
 * O(1) hash table with transactional error safety and lifecycle hooks so macOS
 * and Windows hosts share a single authoritative slot geometry/clipping mirror.
 */
typedef struct prism_native_slot_node {
  int32_t slot_id;
  int32_t kind;    /* PRISM_NATIVE_SLOT_KIND_EXTERNAL_VIEW / VIDEO_SURFACE */
  int32_t z_order;
  int32_t flags;   /* PRISM_NATIVE_SLOT_FLAG_VISIBLE | HAS_CLIP */
  prism_rect_t bounds;
  prism_rect_t clip_rect;
  double corner_radius;
} prism_native_slot_node_t;

static inline int prism_native_slot_node_is_visible(
    const prism_native_slot_node_t *node) {
  return (node != NULL) && ((node->flags & PRISM_NATIVE_SLOT_FLAG_VISIBLE) != 0);
}

static inline int prism_native_slot_node_has_clip(
    const prism_native_slot_node_t *node) {
  return (node != NULL) && ((node->flags & PRISM_NATIVE_SLOT_FLAG_HAS_CLIP) != 0);
}

typedef void (*prism_native_slot_on_tree_reset_fn)(void *user_data);
typedef void (*prism_native_slot_on_slot_upsert_fn)(
    void *user_data,
    const prism_native_slot_node_t *slot,
    int32_t is_new);
typedef void (*prism_native_slot_on_slot_remove_fn)(
    void *user_data,
    int32_t slot_id);

typedef struct prism_native_slot_tree_hooks {
  void *user_data;
  prism_native_slot_on_tree_reset_fn on_tree_reset;
  prism_native_slot_on_slot_upsert_fn on_slot_upsert;
  prism_native_slot_on_slot_remove_fn on_slot_remove;
} prism_native_slot_tree_hooks_t;

typedef struct prism_native_slot_entry {
  int32_t key; /* 0 = empty, -1 = tombstone, >= 1 = live slot_id */
  prism_native_slot_node_t node;
} prism_native_slot_entry_t;

typedef struct prism_native_slot_tree {
  prism_native_slot_entry_t *slots;
  size_t capacity;
  size_t live_count;
  size_t used_count; /* live + tombstones */
  int32_t seq;
  int64_t update_count;
  int64_t reset_count;
  int64_t total_upserts;
  int64_t total_removes;
  int32_t last_upsert_count;
  int32_t last_remove_count;
  int32_t last_flags;
  prism_native_slot_tree_hooks_t hooks;
} prism_native_slot_tree_t;

typedef void (*prism_native_slot_visitor_fn)(
    const prism_native_slot_node_t *slot,
    void *ctx);

/* Initializes an empty native slot mirror table with optional lifecycle hooks (may be NULL). */
void prism_native_slot_tree_init(
    prism_native_slot_tree_t *tree,
    const prism_native_slot_tree_hooks_t *hooks);

/* Updates or clears lifecycle hooks on an initialized mirror table. */
void prism_native_slot_tree_set_hooks(
    prism_native_slot_tree_t *tree,
    const prism_native_slot_tree_hooks_t *hooks);

/* Removes all live slots (firing on_slot_remove & on_tree_reset) while keeping table usable. */
void prism_native_slot_tree_clear(prism_native_slot_tree_t *tree);

/* Clears all live slots and releases all internal table heap storage. */
void prism_native_slot_tree_destroy(prism_native_slot_tree_t *tree);

/*
 * Strictly validates and applies a raw `NativeSlotUpdate` ("PRMS" v1) buffer.
 * Transactional against protocol errors and allocation failures: failed packets
 * leave `tree` completely untouched and fire zero hooks.
 */
int32_t prism_native_slot_tree_apply_bytes(
    prism_native_slot_tree_t *tree,
    const uint8_t *bytes,
    size_t len,
    int32_t *out_err_offset);

/* Applies a previously validated `prism_native_slot_update_view_t` to `tree`. */
int32_t prism_native_slot_tree_apply_view(
    prism_native_slot_tree_t *tree,
    const prism_native_slot_update_view_t *view);

/* Looks up a live slot by positive `slot_id` in O(1) expected time. */
const prism_native_slot_node_t *prism_native_slot_tree_find(
    const prism_native_slot_tree_t *tree,
    int32_t slot_id);

/* Returns the count of currently live slots in the mirror table. */
int32_t prism_native_slot_tree_live_count(const prism_native_slot_tree_t *tree);

/* Returns the count of currently live slots with `PRISM_NATIVE_SLOT_FLAG_VISIBLE` set. */
int32_t prism_native_slot_tree_visible_count(const prism_native_slot_tree_t *tree);

/* Visits every live slot in the mirror table; returns number of slots visited. */
int32_t prism_native_slot_tree_for_each(
    const prism_native_slot_tree_t *tree,
    prism_native_slot_visitor_fn visitor,
    void *ctx);

#ifdef __cplusplus
}
#endif

#endif /* PRISM_NATIVE_SLOT_TREE_H */
