#include "prism_a11y_tree.h"

#include <stdlib.h>
#include <string.h>

#define PRISM_A11Y_KEY_EMPTY 0
#define PRISM_A11Y_KEY_TOMBSTONE (-1)
#define PRISM_A11Y_INITIAL_CAPACITY 32U

static uint32_t hash_node_id(int32_t node_id) {
  uint32_t x = (uint32_t)node_id;
  x ^= x >> 16;
  x *= 0x7FEB352DU;
  x ^= x >> 15;
  x *= 0x846CA68BU;
  x ^= x >> 16;
  return x;
}

static void free_node_buffers(prism_a11y_node_t *node) {
  if (node == NULL) {
    return;
  }
  free(node->children);
  free(node->name_utf16);
  free(node->value_utf16);
  free(node->identifier_utf16);
  memset(node, 0, sizeof(*node));
}

static int32_t ensure_table_capacity(prism_a11y_tree_t *tree, size_t min_live) {
  size_t need = min_live * 2U + 8U;
  if (tree->capacity > 0 &&
      tree->used_count * 10U < tree->capacity * 7U &&
      need <= tree->capacity) {
    return PRISM_OK;
  }
  size_t next_cap = (tree->capacity == 0) ? PRISM_A11Y_INITIAL_CAPACITY : tree->capacity;
  while (next_cap < need || (tree->live_count + 1U) * 10U >= next_cap * 6U) {
    if (next_cap > ((size_t)-1) / 2U / sizeof(prism_a11y_slot_t)) {
      return PRISM_ERR_OUT_OF_MEMORY;
    }
    next_cap *= 2U;
  }
  prism_a11y_slot_t *next = (prism_a11y_slot_t *)calloc(next_cap, sizeof(prism_a11y_slot_t));
  if (next == NULL) {
    return PRISM_ERR_OUT_OF_MEMORY;
  }
  size_t mask = next_cap - 1U;
  for (size_t i = 0; i < tree->capacity; i++) {
    if (tree->slots[i].key >= 1) {
      size_t idx = (size_t)hash_node_id(tree->slots[i].key) & mask;
      while (next[idx].key != PRISM_A11Y_KEY_EMPTY) {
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

static prism_a11y_slot_t *find_slot_const(
    const prism_a11y_tree_t *tree,
    int32_t node_id) {
  if (tree == NULL || tree->slots == NULL || tree->capacity == 0 || node_id < 1) {
    return NULL;
  }
  size_t mask = tree->capacity - 1U;
  size_t idx = (size_t)hash_node_id(node_id) & mask;
  for (size_t step = 0; step < tree->capacity; step++) {
    int32_t k = tree->slots[idx].key;
    if (k == PRISM_A11Y_KEY_EMPTY) {
      return NULL;
    }
    if (k == node_id) {
      return &tree->slots[idx];
    }
    idx = (idx + 1U) & mask;
  }
  return NULL;
}

static int32_t ensure_i32_buf(int32_t **ptr, int32_t *cap, int32_t needed) {
  if (needed <= *cap) {
    return PRISM_OK;
  }
  int32_t next_cap = (*cap > 0) ? *cap : 4;
  while (next_cap < needed) {
    if (next_cap > INT32_MAX / 2) {
      next_cap = needed;
      break;
    }
    next_cap *= 2;
  }
  int32_t *next = (int32_t *)malloc((size_t)next_cap * sizeof(int32_t));
  if (next == NULL) {
    return PRISM_ERR_OUT_OF_MEMORY;
  }
  free(*ptr);
  *ptr = next;
  *cap = next_cap;
  return PRISM_OK;
}

static int32_t ensure_u16_buf(uint16_t **ptr, int32_t *cap, int32_t needed) {
  if (needed <= *cap) {
    return PRISM_OK;
  }
  int32_t next_cap = (*cap > 0) ? *cap : 16;
  while (next_cap < needed) {
    if (next_cap > INT32_MAX / 2) {
      next_cap = needed;
      break;
    }
    next_cap *= 2;
  }
  uint16_t *next = (uint16_t *)malloc((size_t)next_cap * sizeof(uint16_t));
  if (next == NULL) {
    return PRISM_ERR_OUT_OF_MEMORY;
  }
  free(*ptr);
  *ptr = next;
  *cap = next_cap;
  return PRISM_OK;
}

static int32_t upsert_node_record(
    prism_a11y_tree_t *tree,
    const prism_a11y_node_record_view_t *rec) {
  int32_t cap_rc = ensure_table_capacity(tree, tree->live_count + 1U);
  if (cap_rc != PRISM_OK) {
    return cap_rc;
  }
  size_t mask = tree->capacity - 1U;
  size_t idx = (size_t)hash_node_id(rec->node_id) & mask;
  size_t first_tombstone = tree->capacity;
  prism_a11y_slot_t *target = NULL;
  int32_t is_new = 0;

  for (size_t step = 0; step < tree->capacity; step++) {
    int32_t k = tree->slots[idx].key;
    if (k == rec->node_id) {
      target = &tree->slots[idx];
      is_new = 0;
      break;
    }
    if (k == PRISM_A11Y_KEY_TOMBSTONE && first_tombstone == tree->capacity) {
      first_tombstone = idx;
    }
    if (k == PRISM_A11Y_KEY_EMPTY) {
      size_t ins_idx = (first_tombstone != tree->capacity) ? first_tombstone : idx;
      target = &tree->slots[ins_idx];
      if (first_tombstone == tree->capacity) {
        tree->used_count += 1U;
      }
      memset(&target->node, 0, sizeof(target->node));
      target->key = rec->node_id;
      tree->live_count += 1U;
      is_new = 1;
      break;
    }
    idx = (idx + 1U) & mask;
  }
  if (target == NULL) {
    return PRISM_ERR_OUT_OF_MEMORY;
  }

  prism_a11y_node_t *node = &target->node;
  if (rec->child_count > 0) {
    int32_t rc = ensure_i32_buf(&node->children, &node->child_capacity, rec->child_count);
    if (rc != PRISM_OK) {
      if (is_new) {
        free_node_buffers(node);
        target->key = PRISM_A11Y_KEY_TOMBSTONE;
        tree->live_count -= 1U;
      }
      return rc;
    }
    for (int32_t c = 0; c < rec->child_count; c++) {
      node->children[c] = prism_a11y_record_child_id(rec, c);
    }
  }
  if (rec->name_utf16_len > 0) {
    int32_t rc = ensure_u16_buf(&node->name_utf16, &node->name_capacity, rec->name_utf16_len);
    if (rc != PRISM_OK) {
      if (is_new) {
        free_node_buffers(node);
        target->key = PRISM_A11Y_KEY_TOMBSTONE;
        tree->live_count -= 1U;
      }
      return rc;
    }
    rc = prism_a11y_read_utf16le(
        rec->name_utf16_le_bytes, rec->name_utf16_len, node->name_utf16, node->name_capacity);
    if (rc != PRISM_OK) {
      if (is_new) {
        free_node_buffers(node);
        target->key = PRISM_A11Y_KEY_TOMBSTONE;
        tree->live_count -= 1U;
      }
      return rc;
    }
  }
  if (rec->value_utf16_len > 0) {
    int32_t rc = ensure_u16_buf(&node->value_utf16, &node->value_capacity, rec->value_utf16_len);
    if (rc != PRISM_OK) {
      if (is_new) {
        free_node_buffers(node);
        target->key = PRISM_A11Y_KEY_TOMBSTONE;
        tree->live_count -= 1U;
      }
      return rc;
    }
    rc = prism_a11y_read_utf16le(
        rec->value_utf16_le_bytes, rec->value_utf16_len, node->value_utf16, node->value_capacity);
    if (rc != PRISM_OK) {
      if (is_new) {
        free_node_buffers(node);
        target->key = PRISM_A11Y_KEY_TOMBSTONE;
        tree->live_count -= 1U;
      }
      return rc;
    }
  }
  if (rec->identifier_utf16_len > 0) {
    int32_t rc = ensure_u16_buf(
        &node->identifier_utf16, &node->identifier_capacity, rec->identifier_utf16_len);
    if (rc != PRISM_OK) {
      if (is_new) {
        free_node_buffers(node);
        target->key = PRISM_A11Y_KEY_TOMBSTONE;
        tree->live_count -= 1U;
      }
      return rc;
    }
    rc = prism_a11y_read_utf16le(
        rec->identifier_utf16_le_bytes,
        rec->identifier_utf16_len,
        node->identifier_utf16,
        node->identifier_capacity);
    if (rc != PRISM_OK) {
      if (is_new) {
        free_node_buffers(node);
        target->key = PRISM_A11Y_KEY_TOMBSTONE;
        tree->live_count -= 1U;
      }
      return rc;
    }
  }

  node->node_id = rec->node_id;
  node->parent_id = rec->parent_id;
  node->role = rec->role_tag;
  node->state_flags = rec->state_flags;
  node->action_mask = rec->action_mask;
  node->selection_start = rec->selection_start;
  node->selection_end = rec->selection_end;
  node->row_count = rec->row_count;
  node->row_index = rec->row_index;
  node->col_count = rec->col_count;
  node->col_index = rec->col_index;
  node->tree_level = rec->tree_level;
  node->bounds = rec->bounds;
  node->child_count = rec->child_count;
  node->name_utf16_len = rec->name_utf16_len;
  node->value_utf16_len = rec->value_utf16_len;
  node->identifier_utf16_len = rec->identifier_utf16_len;

  if (tree->hooks.on_node_upsert != NULL) {
    tree->hooks.on_node_upsert(tree->hooks.user_data, node, is_new);
  }
  return PRISM_OK;
}

static int32_t remove_node_by_id(prism_a11y_tree_t *tree, int32_t node_id) {
  prism_a11y_slot_t *slot = find_slot_const(tree, node_id);
  if (slot == NULL) {
    return 0;
  }
  if (tree->hooks.on_node_remove != NULL) {
    tree->hooks.on_node_remove(tree->hooks.user_data, node_id);
  }
  free_node_buffers(&slot->node);
  slot->key = PRISM_A11Y_KEY_TOMBSTONE;
  tree->live_count -= 1U;
  return 1;
}

void prism_a11y_tree_init(
    prism_a11y_tree_t *tree,
    const prism_a11y_tree_hooks_t *hooks) {
  if (tree == NULL) {
    return;
  }
  memset(tree, 0, sizeof(*tree));
  if (hooks != NULL) {
    tree->hooks = *hooks;
  }
}

void prism_a11y_tree_set_hooks(
    prism_a11y_tree_t *tree,
    const prism_a11y_tree_hooks_t *hooks) {
  if (tree == NULL) {
    return;
  }
  if (hooks != NULL) {
    tree->hooks = *hooks;
  } else {
    memset(&tree->hooks, 0, sizeof(tree->hooks));
  }
}

void prism_a11y_tree_clear(prism_a11y_tree_t *tree) {
  if (tree == NULL) {
    return;
  }
  if (tree->slots != NULL) {
    for (size_t i = 0; i < tree->capacity; i++) {
      if (tree->slots[i].key >= 1) {
        int32_t nid = tree->slots[i].key;
        if (tree->hooks.on_node_remove != NULL) {
          tree->hooks.on_node_remove(tree->hooks.user_data, nid);
        }
        free_node_buffers(&tree->slots[i].node);
      }
      tree->slots[i].key = PRISM_A11Y_KEY_EMPTY;
    }
  }
  tree->live_count = 0U;
  tree->used_count = 0U;
  tree->root_id = 0;
  tree->focused_id = 0;
  tree->active_modal_id = 0;
  if (tree->hooks.on_tree_reset != NULL) {
    tree->hooks.on_tree_reset(tree->hooks.user_data);
  }
}

void prism_a11y_tree_destroy(prism_a11y_tree_t *tree) {
  if (tree == NULL) {
    return;
  }
  prism_a11y_tree_clear(tree);
  free(tree->slots);
  tree->slots = NULL;
  tree->capacity = 0U;
}

int32_t prism_a11y_tree_apply_view(
    prism_a11y_tree_t *tree,
    const prism_a11y_update_view_t *view) {
  if (tree == NULL || view == NULL) {
    return PRISM_ERR_INVALID_ARG;
  }
  int32_t prev_focus = tree->focused_id;
  int32_t prev_modal = tree->active_modal_id;

  if (prism_a11y_update_is_full_reset(view)) {
    prism_a11y_tree_clear(tree);
    tree->reset_count += 1;
  } else {
    for (int32_t i = 0; i < view->remove_count; i++) {
      int32_t rid = prism_a11y_update_removed_id(view, i);
      if (rid >= 1) {
        (void)remove_node_by_id(tree, rid);
      }
    }
  }

  prism_a11y_upsert_cursor_t cur;
  prism_a11y_upsert_cursor_init(&cur, view);
  prism_a11y_node_record_view_t rec;
  for (;;) {
    int32_t next_rc = prism_a11y_upsert_next(&cur, &rec);
    if (next_rc < 0) {
      return next_rc;
    }
    if (next_rc == 0) {
      break;
    }
    int32_t up_rc = upsert_node_record(tree, &rec);
    if (up_rc != PRISM_OK) {
      return up_rc;
    }
  }

  tree->seq = view->seq;
  tree->root_id = view->root_id;
  tree->focused_id = view->focused_id;
  tree->active_modal_id = view->active_modal_id;
  tree->update_count += 1;
  tree->total_upserts += (int64_t)view->upsert_count;
  tree->total_removes += (int64_t)view->remove_count;
  tree->last_upsert_count = view->upsert_count;
  tree->last_remove_count = view->remove_count;
  tree->last_flags = view->flags;

  if (prism_a11y_update_is_modal_changed(view) || prev_modal != tree->active_modal_id) {
    tree->modal_change_count += 1;
    if (tree->hooks.on_modal_changed != NULL) {
      tree->hooks.on_modal_changed(tree->hooks.user_data, prev_modal, tree->active_modal_id);
    }
  }
  if (prism_a11y_update_is_focus_changed(view) || prev_focus != tree->focused_id) {
    tree->focus_change_count += 1;
    if (tree->hooks.on_focus_changed != NULL) {
      tree->hooks.on_focus_changed(tree->hooks.user_data, prev_focus, tree->focused_id);
    }
  }
  return PRISM_OK;
}

int32_t prism_a11y_tree_apply_bytes(
    prism_a11y_tree_t *tree,
    const uint8_t *bytes,
    size_t len,
    int32_t *out_err_offset) {
  if (tree == NULL) {
    if (out_err_offset != NULL) {
      *out_err_offset = 0;
    }
    return PRISM_ERR_INVALID_ARG;
  }
  prism_a11y_update_view_t view;
  int32_t rc = prism_decode_a11y_update(bytes, len, &view, out_err_offset);
  if (rc != PRISM_OK) {
    return rc;
  }
  return prism_a11y_tree_apply_view(tree, &view);
}

const prism_a11y_node_t *prism_a11y_tree_find(
    const prism_a11y_tree_t *tree,
    int32_t node_id) {
  prism_a11y_slot_t *slot = find_slot_const(tree, node_id);
  return (slot != NULL) ? &slot->node : NULL;
}

int32_t prism_a11y_tree_is_exposed(
    const prism_a11y_tree_t *tree,
    int32_t node_id) {
  if (tree == NULL || node_id < 1 || tree->root_id < 1) {
    return 0;
  }
  const prism_a11y_node_t *start = prism_a11y_tree_find(tree, node_id);
  if (start == NULL) {
    return 0;
  }
  if (node_id == tree->root_id) {
    return ((start->state_flags & PRISM_A11Y_STATE_HIDDEN) == 0) ? 1 : 0;
  }
  int32_t cur_id = node_id;
  int32_t saw_modal = 0;
  size_t max_steps = tree->live_count + 1U;
  for (size_t step = 0; step <= max_steps; step++) {
    const prism_a11y_node_t *node = prism_a11y_tree_find(tree, cur_id);
    if (node == NULL) {
      return 0;
    }
    if ((node->state_flags & PRISM_A11Y_STATE_HIDDEN) != 0) {
      return 0;
    }
    if (tree->active_modal_id >= 1 && cur_id == tree->active_modal_id) {
      saw_modal = 1;
    }
    if (cur_id == tree->root_id) {
      return (tree->active_modal_id < 1 || saw_modal) ? 1 : 0;
    }
    if (node->parent_id < 1) {
      return 0;
    }
    cur_id = node->parent_id;
  }
  return 0;
}

int32_t prism_a11y_tree_live_count(const prism_a11y_tree_t *tree) {
  if (tree == NULL) {
    return 0;
  }
  return (int32_t)tree->live_count;
}

int32_t prism_a11y_tree_exposed_count(const prism_a11y_tree_t *tree) {
  if (tree == NULL || tree->slots == NULL) {
    return 0;
  }
  int32_t count = 0;
  for (size_t i = 0; i < tree->capacity; i++) {
    if (tree->slots[i].key >= 1 &&
        prism_a11y_tree_is_exposed(tree, tree->slots[i].key)) {
      count += 1;
    }
  }
  return count;
}

int32_t prism_a11y_tree_for_each(
    const prism_a11y_tree_t *tree,
    prism_a11y_node_visitor_fn visitor,
    void *ctx) {
  if (tree == NULL || tree->slots == NULL) {
    return 0;
  }
  int32_t count = 0;
  for (size_t i = 0; i < tree->capacity; i++) {
    if (tree->slots[i].key >= 1) {
      if (visitor != NULL) {
        visitor(&tree->slots[i].node, ctx);
      }
      count += 1;
    }
  }
  return count;
}

int32_t prism_a11y_utf16_equals_ascii(
    const uint16_t *u16,
    int32_t len,
    const char *ascii) {
  if (ascii == NULL || len < 0) {
    return 0;
  }
  size_t alen = strlen(ascii);
  if ((size_t)len != alen) {
    return 0;
  }
  if (len == 0) {
    return 1;
  }
  if (u16 == NULL) {
    return 0;
  }
  for (int32_t i = 0; i < len; i++) {
    if (u16[i] != (uint16_t)(unsigned char)ascii[i]) {
      return 0;
    }
  }
  return 1;
}

const prism_a11y_node_t *prism_a11y_tree_find_exposed_by_role_and_name(
    const prism_a11y_tree_t *tree,
    int32_t role,
    const char *ascii_name) {
  if (tree == NULL || tree->slots == NULL || ascii_name == NULL) {
    return NULL;
  }
  const prism_a11y_node_t *best = NULL;
  for (size_t i = 0; i < tree->capacity; i++) {
    if (tree->slots[i].key >= 1) {
      const prism_a11y_node_t *n = &tree->slots[i].node;
      if (n->role == role &&
          prism_a11y_tree_is_exposed(tree, n->node_id) &&
          prism_a11y_utf16_equals_ascii(n->name_utf16, n->name_utf16_len, ascii_name)) {
        if (best == NULL || n->node_id < best->node_id) {
          best = n;
        }
      }
    }
  }
  return best;
}

int32_t prism_a11y_tree_count_exposed_by_role(
    const prism_a11y_tree_t *tree,
    int32_t role) {
  if (tree == NULL || tree->slots == NULL) {
    return 0;
  }
  int32_t count = 0;
  for (size_t i = 0; i < tree->capacity; i++) {
    if (tree->slots[i].key >= 1) {
      const prism_a11y_node_t *n = &tree->slots[i].node;
      if (n->role == role && prism_a11y_tree_is_exposed(tree, n->node_id)) {
        count += 1;
      }
    }
  }
  return count;
}
