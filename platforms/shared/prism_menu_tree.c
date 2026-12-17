#include "prism_menu_tree.h"

#include <stdlib.h>
#include <string.h>

static int32_t g_menu_tree_fail_alloc_countdown = -1;

void prism_menu_tree_debug_fail_next_alloc(int32_t countdown) {
  g_menu_tree_fail_alloc_countdown = countdown;
}

static int menu_tree_should_fail_alloc(void) {
  if (g_menu_tree_fail_alloc_countdown < 0) {
    return 0;
  }
  if (g_menu_tree_fail_alloc_countdown == 0) {
    g_menu_tree_fail_alloc_countdown = -1;
    return 1;
  }
  g_menu_tree_fail_alloc_countdown -= 1;
  return 0;
}

static uint32_t hash_item_id(int32_t id) {
  uint32_t x = (uint32_t)id;
  x ^= x >> 16;
  x *= 0x7feb352dU;
  x ^= x >> 15;
  x *= 0x846ca68bU;
  x ^= x >> 16;
  return x;
}

static void free_node_buffers(prism_menu_node_t *node) {
  if (node == NULL) {
    return;
  }
  free(node->children);
  free(node->title_utf16);
  free(node->shortcut_text_utf16);
  memset(node, 0, sizeof(*node));
}

static int32_t alloc_copy_i32_le_array(
    const uint8_t *le_bytes,
    int32_t count,
    int32_t **out_ptr,
    int32_t *out_cap) {
  *out_ptr = NULL;
  *out_cap = 0;
  if (count <= 0) {
    return PRISM_OK;
  }
  if (le_bytes == NULL) {
    return PRISM_ERR_INVALID_ARG;
  }
  if (menu_tree_should_fail_alloc()) {
    return PRISM_ERR_OUT_OF_MEMORY;
  }
  int32_t *buf = (int32_t *)malloc((size_t)count * sizeof(int32_t));
  if (buf == NULL) {
    return PRISM_ERR_OUT_OF_MEMORY;
  }
  for (int32_t i = 0; i < count; i++) {
    uint32_t b0 = (uint32_t)le_bytes[(size_t)i * 4U + 0U];
    uint32_t b1 = (uint32_t)le_bytes[(size_t)i * 4U + 1U];
    uint32_t b2 = (uint32_t)le_bytes[(size_t)i * 4U + 2U];
    uint32_t b3 = (uint32_t)le_bytes[(size_t)i * 4U + 3U];
    buf[i] = (int32_t)(b0 | (b1 << 8) | (b2 << 16) | (b3 << 24));
  }
  *out_ptr = buf;
  *out_cap = count;
  return PRISM_OK;
}

static int32_t alloc_copy_u16_le_array(
    const uint8_t *le_bytes,
    int32_t count,
    uint16_t **out_ptr,
    int32_t *out_cap) {
  *out_ptr = NULL;
  *out_cap = 0;
  if (count <= 0) {
    return PRISM_OK;
  }
  if (le_bytes == NULL) {
    return PRISM_ERR_INVALID_ARG;
  }
  if (menu_tree_should_fail_alloc()) {
    return PRISM_ERR_OUT_OF_MEMORY;
  }
  uint16_t *buf = (uint16_t *)malloc((size_t)count * sizeof(uint16_t));
  if (buf == NULL) {
    return PRISM_ERR_OUT_OF_MEMORY;
  }
  int32_t rc = prism_a11y_read_utf16le(le_bytes, count, buf, count);
  if (rc != PRISM_OK) {
    free(buf);
    return rc;
  }
  *out_ptr = buf;
  *out_cap = count;
  return PRISM_OK;
}

static int32_t menu_table_rehash(prism_menu_tree_t *tree, size_t new_cap) {
  if (menu_tree_should_fail_alloc()) {
    return PRISM_ERR_OUT_OF_MEMORY;
  }
  prism_menu_slot_t *next = (prism_menu_slot_t *)calloc(new_cap, sizeof(prism_menu_slot_t));
  if (next == NULL) {
    return PRISM_ERR_OUT_OF_MEMORY;
  }
  size_t mask = new_cap - 1;
  size_t moved = 0;
  for (size_t i = 0; i < tree->capacity; i++) {
    if (tree->slots[i].key >= 1) {
      size_t idx = (size_t)hash_item_id(tree->slots[i].key) & mask;
      while (next[idx].key != 0) {
        idx = (idx + 1) & mask;
      }
      next[idx] = tree->slots[i];
      moved += 1;
    }
  }
  free(tree->slots);
  tree->slots = next;
  tree->capacity = new_cap;
  tree->live_count = moved;
  tree->used_count = moved;
  return PRISM_OK;
}

static int32_t menu_table_ensure_capacity(prism_menu_tree_t *tree) {
  if (tree->capacity == 0) {
    return menu_table_rehash(tree, 32);
  }
  if ((tree->used_count + 1) * 10 >= tree->capacity * 7) {
    size_t next_cap = ((tree->live_count + 1) * 4 >= tree->capacity)
                          ? (tree->capacity * 2)
                          : tree->capacity;
    return menu_table_rehash(tree, next_cap);
  }
  return PRISM_OK;
}

static prism_menu_slot_t *menu_table_find_slot(
    const prism_menu_tree_t *tree,
    int32_t item_id) {
  if (tree == NULL || tree->slots == NULL || tree->capacity == 0 || item_id < 1) {
    return NULL;
  }
  size_t mask = tree->capacity - 1;
  size_t idx = (size_t)hash_item_id(item_id) & mask;
  for (size_t step = 0; step < tree->capacity; step++) {
    int32_t k = tree->slots[idx].key;
    if (k == 0) {
      return NULL;
    }
    if (k == item_id) {
      return &tree->slots[idx];
    }
    idx = (idx + 1) & mask;
  }
  return NULL;
}

static prism_menu_slot_t *menu_table_upsert_slot(
    prism_menu_tree_t *tree,
    int32_t item_id,
    int32_t *out_is_new) {
  if (menu_table_ensure_capacity(tree) != PRISM_OK) {
    return NULL;
  }
  size_t mask = tree->capacity - 1;
  size_t idx = (size_t)hash_item_id(item_id) & mask;
  prism_menu_slot_t *first_tombstone = NULL;
  for (size_t step = 0; step < tree->capacity; step++) {
    prism_menu_slot_t *slot = &tree->slots[idx];
    if (slot->key == item_id) {
      if (out_is_new != NULL) {
        *out_is_new = 0;
      }
      return slot;
    }
    if (slot->key == -1 && first_tombstone == NULL) {
      first_tombstone = slot;
    } else if (slot->key == 0) {
      prism_menu_slot_t *target = (first_tombstone != NULL) ? first_tombstone : slot;
      if (first_tombstone == NULL) {
        tree->used_count += 1;
      }
      memset(target, 0, sizeof(*target));
      target->key = item_id;
      tree->live_count += 1;
      if (out_is_new != NULL) {
        *out_is_new = 1;
      }
      return target;
    }
    idx = (idx + 1) & mask;
  }
  return NULL;
}

static int32_t menu_table_remove(prism_menu_tree_t *tree, int32_t item_id) {
  prism_menu_slot_t *slot = menu_table_find_slot(tree, item_id);
  if (slot == NULL) {
    return 0;
  }
  free_node_buffers(&slot->node);
  slot->key = -1;
  tree->live_count -= 1;
  if (tree->hooks.on_item_remove != NULL) {
    tree->hooks.on_item_remove(tree->hooks.user_data, item_id);
  }
  return 1;
}

void prism_menu_tree_init(
    prism_menu_tree_t *tree,
    const prism_menu_tree_hooks_t *hooks) {
  if (tree == NULL) {
    return;
  }
  memset(tree, 0, sizeof(*tree));
  if (hooks != NULL) {
    tree->hooks = *hooks;
  }
}

void prism_menu_tree_set_hooks(
    prism_menu_tree_t *tree,
    const prism_menu_tree_hooks_t *hooks) {
  if (tree == NULL) {
    return;
  }
  if (hooks != NULL) {
    tree->hooks = *hooks;
  } else {
    memset(&tree->hooks, 0, sizeof(tree->hooks));
  }
}

void prism_menu_tree_clear(prism_menu_tree_t *tree) {
  if (tree == NULL) {
    return;
  }
  if (tree->slots != NULL) {
    for (size_t i = 0; i < tree->capacity; i++) {
      if (tree->slots[i].key >= 1) {
        int32_t removed_id = tree->slots[i].key;
        free_node_buffers(&tree->slots[i].node);
        tree->slots[i].key = 0;
        tree->live_count -= 1;
        if (tree->hooks.on_item_remove != NULL) {
          tree->hooks.on_item_remove(tree->hooks.user_data, removed_id);
        }
      } else {
        tree->slots[i].key = 0;
      }
    }
  }
  tree->live_count = 0;
  tree->used_count = 0;
  tree->root_count = 0;
  tree->modal_active = 0;
  if (tree->hooks.on_tree_reset != NULL) {
    tree->hooks.on_tree_reset(tree->hooks.user_data);
  }
}

void prism_menu_tree_destroy(prism_menu_tree_t *tree) {
  if (tree == NULL) {
    return;
  }
  prism_menu_tree_clear(tree);
  free(tree->slots);
  free(tree->root_ids);
  tree->slots = NULL;
  tree->capacity = 0;
  tree->root_ids = NULL;
  tree->root_count = 0;
  tree->root_capacity = 0;
  tree->live_count = 0;
  tree->used_count = 0;
}

static int32_t update_root_ids(
    prism_menu_tree_t *tree,
    const prism_menu_update_view_t *view,
    int32_t *out_changed) {
  int32_t changed = (view->root_count != tree->root_count) ? 1 : 0;
  if (view->root_count > tree->root_capacity) {
    int32_t next_cap = (tree->root_capacity > 0) ? tree->root_capacity : 8;
    while (next_cap < view->root_count) {
      if (next_cap > 1073741823) {
        next_cap = view->root_count;
        break;
      }
      next_cap *= 2;
    }
    if (menu_tree_should_fail_alloc()) {
      return PRISM_ERR_OUT_OF_MEMORY;
    }
    int32_t *next = (int32_t *)realloc(tree->root_ids, (size_t)next_cap * sizeof(int32_t));
    if (next == NULL) {
      return PRISM_ERR_OUT_OF_MEMORY;
    }
    tree->root_ids = next;
    tree->root_capacity = next_cap;
  }
  for (int32_t i = 0; i < view->root_count; i++) {
    int32_t rid = prism_menu_update_root_id(view, i);
    if (!changed && tree->root_ids[i] != rid) {
      changed = 1;
    }
    tree->root_ids[i] = rid;
  }
  tree->root_count = view->root_count;
  if (out_changed != NULL) {
    *out_changed = changed;
  }
  return PRISM_OK;
}

int32_t prism_menu_tree_apply_view(
    prism_menu_tree_t *tree,
    const prism_menu_update_view_t *view) {
  if (tree == NULL || view == NULL || view->raw_bytes == NULL) {
    return PRISM_ERR_INVALID_ARG;
  }
  int32_t prev_modal = tree->modal_active;
  int32_t next_modal = prism_menu_update_is_modal_active(view) ? 1 : 0;

  if (prism_menu_update_is_full_reset(view)) {
    prism_menu_tree_clear(tree);
    tree->reset_count += 1;
  }

  for (int32_t i = 0; i < view->remove_count; i++) {
    int32_t rid = prism_menu_update_removed_id(view, i);
    if (menu_table_remove(tree, rid)) {
      tree->total_removes += 1;
    }
  }

  prism_menu_upsert_cursor_t cur;
  prism_menu_upsert_cursor_init(&cur, view);
  prism_menu_node_record_view_t rec;
  int32_t step = 0;
  while ((step = prism_menu_upsert_next(&cur, &rec)) == 1) {
    /* Strong exception safety: allocate & copy all buffers BEFORE mutating table/slot. */
    int32_t *new_children = NULL;
    int32_t new_child_cap = 0;
    uint16_t *new_title = NULL;
    int32_t new_title_cap = 0;
    uint16_t *new_shortcut = NULL;
    int32_t new_shortcut_cap = 0;

    int32_t rc = alloc_copy_i32_le_array(
        rec.children_le_bytes, rec.child_count, &new_children, &new_child_cap);
    if (rc == PRISM_OK) {
      rc = alloc_copy_u16_le_array(
          rec.title_utf16_le_bytes, rec.title_utf16_len, &new_title, &new_title_cap);
    }
    if (rc == PRISM_OK) {
      rc = alloc_copy_u16_le_array(
          rec.shortcut_text_utf16_le_bytes,
          rec.shortcut_text_utf16_len,
          &new_shortcut,
          &new_shortcut_cap);
    }
    if (rc != PRISM_OK) {
      free(new_children);
      free(new_title);
      free(new_shortcut);
      return rc;
    }

    int32_t is_new = 0;
    prism_menu_slot_t *slot = menu_table_upsert_slot(tree, rec.item_id, &is_new);
    if (slot == NULL) {
      free(new_children);
      free(new_title);
      free(new_shortcut);
      return PRISM_ERR_OUT_OF_MEMORY;
    }

    prism_menu_node_t *node = &slot->node;
    if (!is_new) {
      free(node->children);
      free(node->title_utf16);
      free(node->shortcut_text_utf16);
    }
    node->item_id = rec.item_id;
    node->parent_id = rec.parent_id;
    node->kind = rec.kind;
    node->command_id = rec.command_id;
    node->state_flags = rec.state_flags;
    node->shortcut_key_code_tag = rec.shortcut_key_code_tag;
    node->shortcut_key_arg = rec.shortcut_key_arg;
    node->shortcut_modifiers = rec.shortcut_modifiers;
    node->children = new_children;
    node->child_count = (rec.child_count > 0) ? rec.child_count : 0;
    node->child_capacity = new_child_cap;
    node->title_utf16 = new_title;
    node->title_utf16_len = (rec.title_utf16_len > 0) ? rec.title_utf16_len : 0;
    node->title_capacity = new_title_cap;
    node->shortcut_text_utf16 = new_shortcut;
    node->shortcut_text_utf16_len =
        (rec.shortcut_text_utf16_len > 0) ? rec.shortcut_text_utf16_len : 0;
    node->shortcut_text_capacity = new_shortcut_cap;

    tree->total_upserts += 1;
    if (tree->hooks.on_item_upsert != NULL) {
      tree->hooks.on_item_upsert(tree->hooks.user_data, node, is_new);
    }
  }
  if (step < 0) {
    return step;
  }

  int32_t roots_changed = 0;
  int32_t rrc = update_root_ids(tree, view, &roots_changed);
  if (rrc != PRISM_OK) {
    return rrc;
  }

  tree->seq = view->seq;
  tree->modal_active = next_modal;
  tree->last_flags = view->flags;
  tree->last_upsert_count = view->upsert_count;
  tree->last_remove_count = view->remove_count;
  tree->update_count += 1;

  if ((roots_changed || prism_menu_update_is_full_reset(view)) &&
      tree->hooks.on_roots_changed != NULL) {
    tree->hooks.on_roots_changed(tree->hooks.user_data, tree->root_ids, tree->root_count);
  }
  if (prev_modal != next_modal) {
    tree->modal_change_count += 1;
    if (tree->hooks.on_modal_changed != NULL) {
      tree->hooks.on_modal_changed(tree->hooks.user_data, prev_modal, next_modal);
    }
  }
  return PRISM_OK;
}

int32_t prism_menu_tree_apply_bytes(
    prism_menu_tree_t *tree,
    const uint8_t *bytes,
    size_t len,
    int32_t *out_err_offset) {
  if (tree == NULL || bytes == NULL) {
    if (out_err_offset != NULL) {
      *out_err_offset = 0;
    }
    return PRISM_ERR_INVALID_ARG;
  }
  prism_menu_update_view_t view;
  int32_t rc = prism_decode_menu_update(bytes, len, &view, out_err_offset);
  if (rc != PRISM_OK) {
    return rc;
  }
  return prism_menu_tree_apply_view(tree, &view);
}

const prism_menu_node_t *prism_menu_tree_find(
    const prism_menu_tree_t *tree,
    int32_t item_id) {
  prism_menu_slot_t *slot = menu_table_find_slot(tree, item_id);
  return (slot != NULL) ? &slot->node : NULL;
}

const prism_menu_node_t *prism_menu_tree_find_by_command(
    const prism_menu_tree_t *tree,
    int32_t command_id) {
  if (tree == NULL || tree->slots == NULL || command_id < 1) {
    return NULL;
  }
  for (size_t i = 0; i < tree->capacity; i++) {
    if (tree->slots[i].key >= 1) {
      const prism_menu_node_t *node = &tree->slots[i].node;
      if ((node->kind == PRISM_MENU_ITEM_KIND_ACTION ||
           node->kind == PRISM_MENU_ITEM_KIND_CHECKBOX) &&
          node->command_id == command_id) {
        return node;
      }
    }
  }
  return NULL;
}

int32_t prism_menu_utf16_equals_ascii(
    const uint16_t *u16,
    int32_t len,
    const char *ascii) {
  if (ascii == NULL) {
    return (len == 0) ? 1 : 0;
  }
  size_t alen = strlen(ascii);
  if ((size_t)len != alen) {
    return 0;
  }
  for (int32_t i = 0; i < len; i++) {
    if (u16 == NULL || u16[i] != (uint16_t)(unsigned char)ascii[i]) {
      return 0;
    }
  }
  return 1;
}

const prism_menu_node_t *prism_menu_tree_find_by_title_ascii(
    const prism_menu_tree_t *tree,
    const char *ascii_title) {
  if (tree == NULL || tree->slots == NULL || ascii_title == NULL) {
    return NULL;
  }
  for (size_t i = 0; i < tree->capacity; i++) {
    if (tree->slots[i].key >= 1) {
      const prism_menu_node_t *node = &tree->slots[i].node;
      if (prism_menu_utf16_equals_ascii(
              node->title_utf16, node->title_utf16_len, ascii_title)) {
        return node;
      }
    }
  }
  return NULL;
}

int32_t prism_menu_tree_is_effectively_enabled(
    const prism_menu_tree_t *tree,
    int32_t item_id) {
  if (tree == NULL || item_id < 1) {
    return 0;
  }
  const prism_menu_node_t *node = prism_menu_tree_find(tree, item_id);
  if (node == NULL) {
    return 0;
  }
  if (node->kind == PRISM_MENU_ITEM_KIND_SEPARATOR) {
    return 0;
  }
  if ((node->state_flags & PRISM_MENU_STATE_EFFECTIVE_ENABLED) == 0) {
    return 0;
  }
  int32_t cur_id = item_id;
  for (size_t hops = 0; hops <= tree->live_count; hops++) {
    const prism_menu_node_t *cur = prism_menu_tree_find(tree, cur_id);
    if (cur == NULL) {
      return 0;
    }
    if (cur->kind == PRISM_MENU_ITEM_KIND_SEPARATOR) {
      return 0;
    }
    if ((cur->state_flags & PRISM_MENU_STATE_ENABLED) == 0) {
      return 0;
    }
    if (tree->modal_active && (cur->state_flags & PRISM_MENU_STATE_DISABLE_IN_MODAL) != 0) {
      return 0;
    }
    if (cur->parent_id == 0) {
      return 1;
    }
    cur_id = cur->parent_id;
  }
  return 0;
}

int32_t prism_menu_tree_can_invoke_command(
    const prism_menu_tree_t *tree,
    int32_t command_id) {
  const prism_menu_node_t *node = prism_menu_tree_find_by_command(tree, command_id);
  if (node == NULL) {
    return 0;
  }
  return prism_menu_tree_is_effectively_enabled(tree, node->item_id);
}

int32_t prism_menu_tree_live_count(const prism_menu_tree_t *tree) {
  if (tree == NULL) {
    return 0;
  }
  return (int32_t)tree->live_count;
}

int32_t prism_menu_tree_for_each(
    const prism_menu_tree_t *tree,
    prism_menu_node_visitor_fn visitor,
    void *ctx) {
  if (tree == NULL || tree->slots == NULL || visitor == NULL) {
    return 0;
  }
  int32_t visited = 0;
  for (size_t i = 0; i < tree->capacity; i++) {
    if (tree->slots[i].key >= 1) {
      visitor(&tree->slots[i].node, ctx);
      visited += 1;
    }
  }
  return visited;
}
