#include "prism_native_slot_tree.h"

#include <stdlib.h>
#include <string.h>

#define PRISM_NSLOT_KEY_EMPTY 0
#define PRISM_NSLOT_KEY_TOMBSTONE (-1)
#define PRISM_NSLOT_INITIAL_CAPACITY 16U

static uint32_t hash_slot_id(int32_t slot_id) {
  uint32_t x = (uint32_t)slot_id;
  x ^= x >> 16;
  x *= 0x7FEB352DU;
  x ^= x >> 15;
  x *= 0x846CA68BU;
  x ^= x >> 16;
  return x;
}

static int32_t ensure_table_capacity(
    prism_native_slot_tree_t *tree,
    size_t min_live) {
  size_t need = min_live * 2U + 8U;
  if (tree->capacity > 0 &&
      (tree->used_count + (min_live > tree->live_count ? (min_live - tree->live_count) : 0U)) * 10U <
          tree->capacity * 7U &&
      need <= tree->capacity) {
    return PRISM_OK;
  }
  size_t next_cap =
      (tree->capacity == 0) ? PRISM_NSLOT_INITIAL_CAPACITY : tree->capacity;
  while (next_cap < need || (min_live + 1U) * 10U >= next_cap * 6U) {
    if (next_cap > ((size_t)-1) / 2U / sizeof(prism_native_slot_entry_t)) {
      return PRISM_ERR_OUT_OF_MEMORY;
    }
    next_cap *= 2U;
  }
  prism_native_slot_entry_t *next =
      (prism_native_slot_entry_t *)calloc(next_cap, sizeof(prism_native_slot_entry_t));
  if (next == NULL) {
    return PRISM_ERR_OUT_OF_MEMORY;
  }
  size_t mask = next_cap - 1U;
  for (size_t i = 0; i < tree->capacity; i++) {
    if (tree->slots[i].key >= PRISM_NATIVE_SLOT_ID_MIN) {
      size_t idx = (size_t)hash_slot_id(tree->slots[i].key) & mask;
      while (next[idx].key != PRISM_NSLOT_KEY_EMPTY) {
        idx = (idx + 1U) & mask;
      }
      next[idx] = tree->slots[i];
    }
  }
  free(tree->slots);
  tree->slots = next;
  tree->capacity = next_cap;
  tree->used_count = tree->live_count;
  return PRISM_OK;
}

static prism_native_slot_entry_t *find_entry_const(
    const prism_native_slot_tree_t *tree,
    int32_t slot_id) {
  if (tree == NULL || tree->slots == NULL || tree->capacity == 0 ||
      slot_id < PRISM_NATIVE_SLOT_ID_MIN) {
    return NULL;
  }
  size_t mask = tree->capacity - 1U;
  size_t idx = (size_t)hash_slot_id(slot_id) & mask;
  for (size_t step = 0; step < tree->capacity; step++) {
    int32_t k = tree->slots[idx].key;
    if (k == PRISM_NSLOT_KEY_EMPTY) {
      return NULL;
    }
    if (k == slot_id) {
      return &tree->slots[idx];
    }
    idx = (idx + 1U) & mask;
  }
  return NULL;
}

static int32_t upsert_slot_record(
    prism_native_slot_tree_t *tree,
    const prism_native_slot_record_view_t *rec) {
  int32_t cap_rc = ensure_table_capacity(tree, tree->live_count + 1U);
  if (cap_rc != PRISM_OK) {
    return cap_rc;
  }
  size_t mask = tree->capacity - 1U;
  size_t idx = (size_t)hash_slot_id(rec->slot_id) & mask;
  size_t first_tombstone = tree->capacity;
  prism_native_slot_entry_t *target = NULL;
  int32_t is_new = 0;

  for (size_t step = 0; step < tree->capacity; step++) {
    int32_t k = tree->slots[idx].key;
    if (k == rec->slot_id) {
      target = &tree->slots[idx];
      is_new = 0;
      break;
    }
    if (k == PRISM_NSLOT_KEY_TOMBSTONE && first_tombstone == tree->capacity) {
      first_tombstone = idx;
    }
    if (k == PRISM_NSLOT_KEY_EMPTY) {
      size_t ins_idx = (first_tombstone != tree->capacity) ? first_tombstone : idx;
      target = &tree->slots[ins_idx];
      if (first_tombstone == tree->capacity) {
        tree->used_count += 1U;
      }
      memset(&target->node, 0, sizeof(target->node));
      target->key = rec->slot_id;
      tree->live_count += 1U;
      is_new = 1;
      break;
    }
    idx = (idx + 1U) & mask;
  }
  if (target == NULL) {
    return PRISM_ERR_OUT_OF_MEMORY;
  }

  prism_native_slot_node_t *node = &target->node;
  node->slot_id = rec->slot_id;
  node->kind = rec->kind;
  node->z_order = rec->z_order;
  node->flags = rec->flags;
  node->bounds = rec->bounds;
  node->clip_rect = rec->clip_rect;
  node->corner_radius = rec->corner_radius;

  if (tree->hooks.on_slot_upsert != NULL) {
    tree->hooks.on_slot_upsert(tree->hooks.user_data, node, is_new);
  }
  return PRISM_OK;
}

static int32_t remove_slot_by_id(
    prism_native_slot_tree_t *tree,
    int32_t slot_id) {
  prism_native_slot_entry_t *entry = find_entry_const(tree, slot_id);
  if (entry == NULL) {
    return 0;
  }
  if (tree->hooks.on_slot_remove != NULL) {
    tree->hooks.on_slot_remove(tree->hooks.user_data, slot_id);
  }
  memset(&entry->node, 0, sizeof(entry->node));
  entry->key = PRISM_NSLOT_KEY_TOMBSTONE;
  tree->live_count -= 1U;
  return 1;
}

void prism_native_slot_tree_init(
    prism_native_slot_tree_t *tree,
    const prism_native_slot_tree_hooks_t *hooks) {
  if (tree == NULL) {
    return;
  }
  memset(tree, 0, sizeof(*tree));
  if (hooks != NULL) {
    tree->hooks = *hooks;
  }
}

void prism_native_slot_tree_set_hooks(
    prism_native_slot_tree_t *tree,
    const prism_native_slot_tree_hooks_t *hooks) {
  if (tree == NULL) {
    return;
  }
  if (hooks != NULL) {
    tree->hooks = *hooks;
  } else {
    memset(&tree->hooks, 0, sizeof(tree->hooks));
  }
}

void prism_native_slot_tree_clear(prism_native_slot_tree_t *tree) {
  if (tree == NULL) {
    return;
  }
  if (tree->slots != NULL) {
    for (size_t i = 0; i < tree->capacity; i++) {
      if (tree->slots[i].key >= PRISM_NATIVE_SLOT_ID_MIN) {
        int32_t sid = tree->slots[i].key;
        if (tree->hooks.on_slot_remove != NULL) {
          tree->hooks.on_slot_remove(tree->hooks.user_data, sid);
        }
        memset(&tree->slots[i].node, 0, sizeof(tree->slots[i].node));
      }
      tree->slots[i].key = PRISM_NSLOT_KEY_EMPTY;
    }
  }
  tree->live_count = 0U;
  tree->used_count = 0U;
  if (tree->hooks.on_tree_reset != NULL) {
    tree->hooks.on_tree_reset(tree->hooks.user_data);
  }
}

void prism_native_slot_tree_destroy(prism_native_slot_tree_t *tree) {
  if (tree == NULL) {
    return;
  }
  prism_native_slot_tree_clear(tree);
  free(tree->slots);
  tree->slots = NULL;
  tree->capacity = 0U;
}

int32_t prism_native_slot_tree_apply_view(
    prism_native_slot_tree_t *tree,
    const prism_native_slot_update_view_t *view) {
  if (tree == NULL || view == NULL) {
    return PRISM_ERR_INVALID_ARG;
  }
  /* Pre-reserve hash table capacity before mutating state so OOM is transactional. */
  if (view->upsert_count > 0) {
    size_t target_live = prism_native_slot_update_is_full_reset(view)
                             ? (size_t)view->upsert_count
                             : (tree->live_count + (size_t)view->upsert_count);
    int32_t cap_rc = ensure_table_capacity(tree, target_live);
    if (cap_rc != PRISM_OK) {
      return cap_rc;
    }
  }

  if (prism_native_slot_update_is_full_reset(view)) {
    prism_native_slot_tree_clear(tree);
    tree->reset_count += 1;
  } else {
    for (int32_t i = 0; i < view->remove_count; i++) {
      int32_t rid = prism_native_slot_update_removed_id(view, i);
      if (rid >= PRISM_NATIVE_SLOT_ID_MIN) {
        (void)remove_slot_by_id(tree, rid);
      }
    }
  }

  prism_native_slot_upsert_cursor_t cur;
  prism_native_slot_upsert_cursor_init(&cur, view);
  prism_native_slot_record_view_t rec;
  for (;;) {
    int32_t next_rc = prism_native_slot_upsert_next(&cur, &rec);
    if (next_rc < 0) {
      return next_rc;
    }
    if (next_rc == 0) {
      break;
    }
    int32_t up_rc = upsert_slot_record(tree, &rec);
    if (up_rc != PRISM_OK) {
      return up_rc;
    }
  }

  tree->seq = view->seq;
  tree->update_count += 1;
  tree->total_upserts += (int64_t)view->upsert_count;
  tree->total_removes += (int64_t)view->remove_count;
  tree->last_upsert_count = view->upsert_count;
  tree->last_remove_count = view->remove_count;
  tree->last_flags = view->flags;
  return PRISM_OK;
}

int32_t prism_native_slot_tree_apply_bytes(
    prism_native_slot_tree_t *tree,
    const uint8_t *bytes,
    size_t len,
    int32_t *out_err_offset) {
  if (tree == NULL) {
    if (out_err_offset != NULL) {
      *out_err_offset = 0;
    }
    return PRISM_ERR_INVALID_ARG;
  }
  prism_native_slot_update_view_t view;
  int32_t rc = prism_decode_native_slot_update(bytes, len, &view, out_err_offset);
  if (rc != PRISM_OK) {
    return rc;
  }
  return prism_native_slot_tree_apply_view(tree, &view);
}

const prism_native_slot_node_t *prism_native_slot_tree_find(
    const prism_native_slot_tree_t *tree,
    int32_t slot_id) {
  prism_native_slot_entry_t *entry = find_entry_const(tree, slot_id);
  return (entry != NULL) ? &entry->node : NULL;
}

int32_t prism_native_slot_tree_live_count(const prism_native_slot_tree_t *tree) {
  if (tree == NULL) {
    return 0;
  }
  return (int32_t)tree->live_count;
}

int32_t prism_native_slot_tree_visible_count(const prism_native_slot_tree_t *tree) {
  if (tree == NULL || tree->slots == NULL) {
    return 0;
  }
  int32_t count = 0;
  for (size_t i = 0; i < tree->capacity; i++) {
    if (tree->slots[i].key >= PRISM_NATIVE_SLOT_ID_MIN &&
        prism_native_slot_node_is_visible(&tree->slots[i].node)) {
      count += 1;
    }
  }
  return count;
}

int32_t prism_native_slot_tree_for_each(
    const prism_native_slot_tree_t *tree,
    prism_native_slot_visitor_fn visitor,
    void *ctx) {
  if (tree == NULL || tree->slots == NULL) {
    return 0;
  }
  int32_t count = 0;
  for (size_t i = 0; i < tree->capacity; i++) {
    if (tree->slots[i].key >= PRISM_NATIVE_SLOT_ID_MIN) {
      if (visitor != NULL) {
        visitor(&tree->slots[i].node, ctx);
      }
      count += 1;
    }
  }
  return count;
}
