#include "prism_text_pool.h"

#include <stdlib.h>
#include <string.h>

#define SLOT_EMPTY 0
#define SLOT_OCCUPIED 1
#define SLOT_TOMBSTONE 2

static size_t hash_i32(int32_t id) {
  uint32_t x = (uint32_t)id;
  x ^= x >> 16;
  x *= 0x7feb352dU;
  x ^= x >> 15;
  x *= 0x846ca68bU;
  x ^= x >> 16;
  return (size_t)x;
}

static prism_text_pool_entry_t *find_slot(const prism_text_pool_t *pool, int32_t id) {
  if (pool == NULL || pool->slots == NULL || pool->capacity == 0 || id < PRISM_SHAPED_TEXT_ID_MIN) {
    return NULL;
  }
  size_t mask = pool->capacity - 1;
  size_t idx = hash_i32(id) & mask;
  for (size_t step = 0; step < pool->capacity; step++) {
    prism_text_pool_entry_t *e = &pool->slots[idx];
    if (e->state == SLOT_EMPTY) {
      return NULL;
    }
    if (e->state == SLOT_OCCUPIED && e->id == id) {
      return e;
    }
    idx = (idx + 1) & mask;
  }
  return NULL;
}

static int32_t rehash_pool(prism_text_pool_t *pool, size_t new_cap) {
  prism_text_pool_entry_t *new_slots =
      (prism_text_pool_entry_t *)calloc(new_cap, sizeof(prism_text_pool_entry_t));
  if (new_slots == NULL) {
    return PRISM_ERR_OUT_OF_MEMORY;
  }
  size_t mask = new_cap - 1;
  if (pool->slots != NULL) {
    for (size_t i = 0; i < pool->capacity; i++) {
      if (pool->slots[i].state == SLOT_OCCUPIED) {
        size_t idx = hash_i32(pool->slots[i].id) & mask;
        while (new_slots[idx].state == SLOT_OCCUPIED) {
          idx = (idx + 1) & mask;
        }
        new_slots[idx] = pool->slots[i];
      }
    }
    free(pool->slots);
  }
  pool->slots = new_slots;
  pool->capacity = new_cap;
  pool->tombstone_count = 0;
  return PRISM_OK;
}

static int32_t ensure_capacity(prism_text_pool_t *pool) {
  if (pool->capacity == 0) {
    return rehash_pool(pool, 32);
  }
  if ((pool->active_count + pool->tombstone_count + 1) * 10 >= pool->capacity * 7) {
    size_t target = (pool->active_count * 2 >= pool->capacity) ? (pool->capacity * 2) : pool->capacity;
    if (target < 32) {
      target = 32;
    }
    return rehash_pool(pool, target);
  }
  return PRISM_OK;
}

static void try_reclaim(prism_text_pool_t *pool, prism_text_pool_entry_t *e) {
  if (e->layout_held == 0 && e->scene_held == 0 && e->in_flight_frames == 0) {
    int32_t id = e->id;
    void *obj = e->native_obj;
    e->state = SLOT_TOMBSTONE;
    e->id = 0;
    e->native_obj = NULL;
    pool->active_count -= 1;
    pool->tombstone_count += 1;
    pool->physical_release_count += 1;
    if (pool->destroy_fn != NULL) {
      pool->destroy_fn(pool->destroy_ctx, id, obj);
    }
  }
}

int32_t prism_text_pool_init(
    prism_text_pool_t *pool,
    int32_t start_id,
    prism_text_destroy_fn destroy_fn,
    void *destroy_ctx) {
  if (pool == NULL) {
    return PRISM_ERR_INVALID_ARG;
  }
  memset(pool, 0, sizeof(*pool));
  pool->next_id = (start_id < PRISM_SHAPED_TEXT_ID_MIN) ? PRISM_SHAPED_TEXT_ID_MIN : start_id;
  pool->destroy_fn = destroy_fn;
  pool->destroy_ctx = destroy_ctx;
  return rehash_pool(pool, 32);
}

size_t prism_text_pool_deinit(prism_text_pool_t *pool) {
  if (pool == NULL) {
    return 0;
  }
  size_t leaked = pool->active_count;
  free(pool->slots);
  pool->slots = NULL;
  pool->capacity = 0;
  pool->active_count = 0;
  pool->tombstone_count = 0;
  return leaked;
}

int32_t prism_text_pool_alloc(prism_text_pool_t *pool, void *native_obj) {
  if (pool == NULL) {
    return PRISM_ERR_INVALID_ARG;
  }
  int32_t rc = ensure_capacity(pool);
  if (rc != PRISM_OK) {
    return rc;
  }
  int32_t candidate = pool->next_id;
  if (candidate < PRISM_SHAPED_TEXT_ID_MIN) {
    candidate = PRISM_SHAPED_TEXT_ID_MIN;
  }
  while (find_slot(pool, candidate) != NULL) {
    candidate = (candidate == PRISM_SHAPED_TEXT_ID_MAX) ? PRISM_SHAPED_TEXT_ID_MIN : (candidate + 1);
  }
  pool->next_id = (candidate == PRISM_SHAPED_TEXT_ID_MAX) ? PRISM_SHAPED_TEXT_ID_MIN : (candidate + 1);

  size_t mask = pool->capacity - 1;
  size_t idx = hash_i32(candidate) & mask;
  prism_text_pool_entry_t *insert_at = NULL;
  for (size_t step = 0; step < pool->capacity; step++) {
    prism_text_pool_entry_t *e = &pool->slots[idx];
    if (e->state == SLOT_EMPTY) {
      if (insert_at == NULL) {
        insert_at = e;
      }
      break;
    }
    if (e->state == SLOT_TOMBSTONE && insert_at == NULL) {
      insert_at = e;
    }
    idx = (idx + 1) & mask;
  }
  if (insert_at == NULL) {
    return PRISM_ERR_OUT_OF_MEMORY;
  }
  if (insert_at->state == SLOT_TOMBSTONE) {
    pool->tombstone_count -= 1;
  }
  insert_at->id = candidate;
  insert_at->state = SLOT_OCCUPIED;
  insert_at->layout_held = 1;
  insert_at->scene_held = 0;
  insert_at->reserved = 0;
  insert_at->in_flight_frames = 0;
  insert_at->native_obj = native_obj;
  pool->active_count += 1;
  pool->alloc_count += 1;
  return candidate;
}

void *prism_text_pool_get(const prism_text_pool_t *pool, int32_t id) {
  prism_text_pool_entry_t *e = find_slot(pool, id);
  return (e != NULL) ? e->native_obj : NULL;
}

int prism_text_pool_is_live(const prism_text_pool_t *pool, int32_t id) {
  return find_slot(pool, id) != NULL;
}

int32_t prism_text_pool_release_layout(prism_text_pool_t *pool, int32_t id) {
  if (pool == NULL) {
    return PRISM_ERR_INVALID_ARG;
  }
  pool->layout_release_count += 1;
  if (id < PRISM_SHAPED_TEXT_ID_MIN) {
    pool->violation_count += 1;
    return PRISM_ERR_POOL_VIOLATION;
  }
  prism_text_pool_entry_t *e = find_slot(pool, id);
  if (e == NULL || e->layout_held == 0) {
    pool->violation_count += 1;
    return PRISM_ERR_POOL_VIOLATION;
  }
  e->layout_held = 0;
  try_reclaim(pool, e);
  return PRISM_OK;
}

int32_t prism_text_pool_scene_acquire(prism_text_pool_t *pool, int32_t id) {
  if (pool == NULL) {
    return PRISM_ERR_INVALID_ARG;
  }
  prism_text_pool_entry_t *e = find_slot(pool, id);
  if (e == NULL) {
    pool->violation_count += 1;
    return PRISM_ERR_POOL_VIOLATION;
  }
  e->scene_held = 1;
  return PRISM_OK;
}

int32_t prism_text_pool_begin_in_flight(prism_text_pool_t *pool, int32_t id) {
  if (pool == NULL) {
    return PRISM_ERR_INVALID_ARG;
  }
  prism_text_pool_entry_t *e = find_slot(pool, id);
  if (e == NULL) {
    pool->violation_count += 1;
    return PRISM_ERR_POOL_VIOLATION;
  }
  e->in_flight_frames += 1;
  return PRISM_OK;
}

int32_t prism_text_pool_end_in_flight(prism_text_pool_t *pool, int32_t id) {
  if (pool == NULL) {
    return PRISM_ERR_INVALID_ARG;
  }
  prism_text_pool_entry_t *e = find_slot(pool, id);
  if (e == NULL || e->in_flight_frames <= 0) {
    pool->violation_count += 1;
    return PRISM_ERR_POOL_VIOLATION;
  }
  e->in_flight_frames -= 1;
  try_reclaim(pool, e);
  return PRISM_OK;
}

int32_t prism_text_pool_scene_retire(prism_text_pool_t *pool, int32_t id) {
  if (pool == NULL) {
    return PRISM_ERR_INVALID_ARG;
  }
  prism_text_pool_entry_t *e = find_slot(pool, id);
  if (e == NULL || e->scene_held == 0) {
    pool->violation_count += 1;
    return PRISM_ERR_POOL_VIOLATION;
  }
  e->scene_held = 0;
  try_reclaim(pool, e);
  return PRISM_OK;
}

int32_t prism_text_pool_apply_commit(
    prism_text_pool_t *pool,
    const prism_frame_commit_view_t *commit,
    prism_frame_rasterize_fn rasterize_fn,
    void *rasterize_ctx) {
  if (pool == NULL || commit == NULL) {
    return PRISM_ERR_INVALID_ARG;
  }
  int32_t first_err = PRISM_OK;

  /* N-02 step 1: mark newly acquired scene ShapedTextIds */
  for (int32_t i = 0; i < commit->scene_acquired_count; i++) {
    int32_t id = prism_frame_commit_acquired_id(commit, i);
    int32_t rc = prism_text_pool_scene_acquire(pool, id);
    if (rc != PRISM_OK && first_err == PRISM_OK) {
      first_err = rc;
    }
  }

  /* N-02 step 2: collect DrawTextRun IDs and increment in_flight_frames */
  int32_t inline_ids[64];
  int32_t *drawn_ids = inline_ids;
  size_t drawn_len = 0;
  size_t drawn_cap = 64;

  if (!prism_frame_commit_is_noop(commit) && prism_frame_commit_has_ops(commit)) {
    prism_locus_op_cursor_t cur;
    prism_locus_op_cursor_init(&cur, commit);
    prism_locus_op_t op;
    int32_t step;
    while ((step = prism_locus_next_op(&cur, &op)) == 1) {
      if (op.opcode == PRISM_LOCUS_OP_DRAW_TEXT_RUN && op.shaped_text_id > 0) {
        if (drawn_len == drawn_cap) {
          size_t next_cap = drawn_cap * 2;
          int32_t *next_buf = (int32_t *)malloc(next_cap * sizeof(int32_t));
          if (next_buf == NULL) {
            if (drawn_ids != inline_ids) free(drawn_ids);
            return PRISM_ERR_OUT_OF_MEMORY;
          }
          memcpy(next_buf, drawn_ids, drawn_len * sizeof(int32_t));
          if (drawn_ids != inline_ids) free(drawn_ids);
          drawn_ids = next_buf;
          drawn_cap = next_cap;
        }
        int32_t rc = prism_text_pool_begin_in_flight(pool, op.shaped_text_id);
        if (rc == PRISM_OK) {
          drawn_ids[drawn_len++] = op.shaped_text_id;
        } else if (first_err == PRISM_OK) {
          first_err = rc;
        }
      }
    }
    if (step < 0 && first_err == PRISM_OK) {
      first_err = step;
    }
  }

  /* N-02 step 3: rasterize while in_flight_frames > 0 */
  if (rasterize_fn != NULL) {
    int32_t rrc = rasterize_fn(rasterize_ctx, commit);
    if (rrc != PRISM_OK && first_err == PRISM_OK) {
      first_err = rrc;
    }
  }

  /* N-02 step 4: decrement in_flight_frames */
  for (size_t i = 0; i < drawn_len; i++) {
    int32_t rc = prism_text_pool_end_in_flight(pool, drawn_ids[i]);
    if (rc != PRISM_OK && first_err == PRISM_OK) {
      first_err = rc;
    }
  }
  if (drawn_ids != inline_ids) {
    free(drawn_ids);
  }

  /* N-02 step 5: retire scene-dropped ShapedTextIds and reclaim all-zero entries */
  for (int32_t i = 0; i < commit->scene_retired_count; i++) {
    int32_t id = prism_frame_commit_retired_id(commit, i);
    int32_t rc = prism_text_pool_scene_retire(pool, id);
    if (rc != PRISM_OK && first_err == PRISM_OK) {
      first_err = rc;
    }
  }

  return first_err;
}
