#include "prism_text_pool.h"

#include <stdlib.h>
#include <string.h>

#define SLOT_EMPTY 0
#define SLOT_OCCUPIED 1
#define SLOT_TOMBSTONE 2

static int32_t g_text_pool_fail_alloc_countdown = -1;

void prism_text_pool_debug_fail_next_alloc(int32_t countdown) {
  g_text_pool_fail_alloc_countdown = countdown;
}

static int text_pool_should_fail_alloc(void) {
  if (g_text_pool_fail_alloc_countdown < 0) {
    return 0;
  }
  if (g_text_pool_fail_alloc_countdown == 0) {
    g_text_pool_fail_alloc_countdown = -1;
    return 1;
  }
  g_text_pool_fail_alloc_countdown -= 1;
  return 0;
}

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
  if (text_pool_should_fail_alloc()) {
    return PRISM_ERR_OUT_OF_MEMORY;
  }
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
  if (e->layout_held == 0 &&
      e->scene_held == 0 &&
      e->candidate_held == 0 &&
      e->gpu_in_flight == 0) {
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

static int32_t push_i32(int32_t **buf, size_t *len, size_t *cap, int32_t val) {
  if (*len == *cap) {
    size_t next_cap = (*cap == 0) ? 16 : (*cap * 2);
    if (text_pool_should_fail_alloc()) {
      return PRISM_ERR_OUT_OF_MEMORY;
    }
    int32_t *next = (int32_t *)malloc(next_cap * sizeof(int32_t));
    if (next == NULL) {
      return PRISM_ERR_OUT_OF_MEMORY;
    }
    if (*len > 0 && *buf != NULL) {
      memcpy(next, *buf, (*len) * sizeof(int32_t));
    }
    free(*buf);
    *buf = next;
    *cap = next_cap;
  }
  (*buf)[(*len)++] = val;
  return PRISM_OK;
}

static void free_staged_arrays(prism_staged_candidate_t *staged) {
  if (staged == NULL) {
    return;
  }
  free(staged->acquired_ids);
  free(staged->retired_ids);
  free(staged->drawn_ids);
  free(staged->held_ids);
  memset(staged, 0, sizeof(*staged));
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
  insert_at->candidate_held = 0;
  insert_at->gpu_in_flight = 0;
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

int prism_text_pool_get_holders(
    const prism_text_pool_t *pool,
    int32_t id,
    prism_text_holder_counts_t *out_counts) {
  prism_text_pool_entry_t *e = find_slot(pool, id);
  if (e == NULL) {
    if (out_counts != NULL) {
      memset(out_counts, 0, sizeof(*out_counts));
    }
    return 0;
  }
  if (out_counts != NULL) {
    out_counts->layout_held = (int32_t)e->layout_held;
    out_counts->scene_held = (int32_t)e->scene_held;
    out_counts->candidate_held = e->candidate_held;
    out_counts->gpu_in_flight = e->gpu_in_flight;
  }
  return 1;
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

int32_t prism_text_pool_begin_candidate(prism_text_pool_t *pool, int32_t id) {
  if (pool == NULL) {
    return PRISM_ERR_INVALID_ARG;
  }
  prism_text_pool_entry_t *e = find_slot(pool, id);
  if (e == NULL) {
    pool->violation_count += 1;
    return PRISM_ERR_POOL_VIOLATION;
  }
  e->candidate_held += 1;
  return PRISM_OK;
}

int32_t prism_text_pool_end_candidate(prism_text_pool_t *pool, int32_t id) {
  if (pool == NULL) {
    return PRISM_ERR_INVALID_ARG;
  }
  prism_text_pool_entry_t *e = find_slot(pool, id);
  if (e == NULL || e->candidate_held <= 0) {
    pool->violation_count += 1;
    return PRISM_ERR_POOL_VIOLATION;
  }
  e->candidate_held -= 1;
  try_reclaim(pool, e);
  return PRISM_OK;
}

int32_t prism_text_pool_begin_gpu_flight(prism_text_pool_t *pool, int32_t id) {
  if (pool == NULL) {
    return PRISM_ERR_INVALID_ARG;
  }
  prism_text_pool_entry_t *e = find_slot(pool, id);
  if (e == NULL) {
    pool->violation_count += 1;
    return PRISM_ERR_POOL_VIOLATION;
  }
  e->gpu_in_flight += 1;
  return PRISM_OK;
}

int32_t prism_text_pool_end_gpu_flight(prism_text_pool_t *pool, int32_t id) {
  if (pool == NULL) {
    return PRISM_ERR_INVALID_ARG;
  }
  prism_text_pool_entry_t *e = find_slot(pool, id);
  if (e == NULL || e->gpu_in_flight <= 0) {
    pool->violation_count += 1;
    return PRISM_ERR_POOL_VIOLATION;
  }
  e->gpu_in_flight -= 1;
  try_reclaim(pool, e);
  return PRISM_OK;
}

int32_t prism_text_pool_begin_in_flight(prism_text_pool_t *pool, int32_t id) {
  return prism_text_pool_begin_gpu_flight(pool, id);
}

int32_t prism_text_pool_end_in_flight(prism_text_pool_t *pool, int32_t id) {
  return prism_text_pool_end_gpu_flight(pool, id);
}

int32_t prism_text_pool_stage_candidate(
    prism_text_pool_t *pool,
    const prism_frame_commit_view_t *commit,
    prism_staged_candidate_t *out_staged) {
  if (pool == NULL || commit == NULL || out_staged == NULL) {
    return PRISM_ERR_INVALID_ARG;
  }
  memset(out_staged, 0, sizeof(*out_staged));
  out_staged->frame_seq = commit->frame_seq;
  out_staged->flags = commit->flags;
  out_staged->cursor_kind = commit->cursor_kind;

  size_t acq_cap = 0;
  size_t ret_cap = 0;
  size_t drawn_cap = 0;
  size_t held_cap = 0;
  int32_t first_err = PRISM_OK;

  for (int32_t i = 0; i < commit->scene_acquired_count; i++) {
    int32_t id = prism_frame_commit_acquired_id(commit, i);
    int32_t prc = push_i32(&out_staged->acquired_ids, &out_staged->acquired_count, &acq_cap, id);
    if (prc != PRISM_OK) {
      first_err = prc;
      goto fail;
    }
    int32_t brc = prism_text_pool_begin_candidate(pool, id);
    if (brc == PRISM_OK) {
      prc = push_i32(&out_staged->held_ids, &out_staged->held_count, &held_cap, id);
      if (prc != PRISM_OK) {
        (void)prism_text_pool_end_candidate(pool, id);
        first_err = prc;
        goto fail;
      }
    } else if (first_err == PRISM_OK) {
      first_err = brc;
    }
  }

  for (int32_t i = 0; i < commit->scene_retired_count; i++) {
    int32_t id = prism_frame_commit_retired_id(commit, i);
    int32_t prc = push_i32(&out_staged->retired_ids, &out_staged->retired_count, &ret_cap, id);
    if (prc != PRISM_OK) {
      first_err = prc;
      goto fail;
    }
    int32_t brc = prism_text_pool_begin_candidate(pool, id);
    if (brc == PRISM_OK) {
      prc = push_i32(&out_staged->held_ids, &out_staged->held_count, &held_cap, id);
      if (prc != PRISM_OK) {
        (void)prism_text_pool_end_candidate(pool, id);
        first_err = prc;
        goto fail;
      }
    } else if (first_err == PRISM_OK) {
      first_err = brc;
    }
  }

  if (!prism_frame_commit_is_noop(commit) && prism_frame_commit_has_ops(commit)) {
    prism_locus_op_cursor_t cur;
    prism_locus_op_cursor_init(&cur, commit);
    prism_locus_op_t op;
    int32_t step;
    while ((step = prism_locus_next_op(&cur, &op)) == 1) {
      if (op.opcode == PRISM_LOCUS_OP_DRAW_TEXT_RUN && op.shaped_text_id > 0) {
        int32_t prc = push_i32(
            &out_staged->drawn_ids, &out_staged->drawn_count, &drawn_cap, op.shaped_text_id);
        if (prc != PRISM_OK) {
          first_err = prc;
          goto fail;
        }
        int32_t brc = prism_text_pool_begin_candidate(pool, op.shaped_text_id);
        if (brc == PRISM_OK) {
          prc = push_i32(
              &out_staged->held_ids, &out_staged->held_count, &held_cap, op.shaped_text_id);
          if (prc != PRISM_OK) {
            (void)prism_text_pool_end_candidate(pool, op.shaped_text_id);
            first_err = prc;
            goto fail;
          }
        } else if (first_err == PRISM_OK) {
          first_err = brc;
        }
      }
    }
    if (step < 0 && first_err == PRISM_OK) {
      first_err = step;
    }
  }

  return first_err;

fail:
  (void)prism_text_pool_cancel_candidate(pool, out_staged);
  return first_err;
}

int32_t prism_text_pool_cancel_candidate(
    prism_text_pool_t *pool,
    prism_staged_candidate_t *staged) {
  if (pool == NULL || staged == NULL) {
    return PRISM_ERR_INVALID_ARG;
  }
  int32_t first_err = PRISM_OK;
  for (size_t i = 0; i < staged->held_count; i++) {
    int32_t rc = prism_text_pool_end_candidate(pool, staged->held_ids[i]);
    if (rc != PRISM_OK && first_err == PRISM_OK) {
      first_err = rc;
    }
  }
  free_staged_arrays(staged);
  return first_err;
}

int32_t prism_text_pool_commit_candidate_async(
    prism_text_pool_t *pool,
    prism_staged_candidate_t *staged,
    const prism_frame_commit_view_t *commit_opt,
    prism_frame_rasterize_fn rasterize_fn,
    void *rasterize_ctx,
    prism_gpu_flight_ticket_t *out_ticket) {
  if (pool == NULL || staged == NULL) {
    return PRISM_ERR_INVALID_ARG;
  }
  if (out_ticket != NULL) {
    memset(out_ticket, 0, sizeof(*out_ticket));
  }

  int32_t first_err = PRISM_OK;

  /* Step 1: acquire gpu_in_flight on all DrawTextRun IDs before rasterization */
  int32_t *flight_ids = NULL;
  size_t flight_count = 0;
  size_t flight_cap = 0;
  for (size_t i = 0; i < staged->drawn_count; i++) {
    int32_t id = staged->drawn_ids[i];
    int32_t rc = prism_text_pool_begin_gpu_flight(pool, id);
    if (rc == PRISM_OK) {
      int32_t prc = push_i32(&flight_ids, &flight_count, &flight_cap, id);
      if (prc != PRISM_OK) {
        (void)prism_text_pool_end_gpu_flight(pool, id);
        for (size_t j = 0; j < flight_count; j++) {
          (void)prism_text_pool_end_gpu_flight(pool, flight_ids[j]);
        }
        free(flight_ids);
        (void)prism_text_pool_cancel_candidate(pool, staged);
        return prc;
      }
    } else if (first_err == PRISM_OK) {
      first_err = rc;
    }
  }

  /* Step 2: optional rasterization while candidate_held > 0 && gpu_in_flight > 0.
   * If rasterization fails (e.g. surface lost), roll back gpu_in_flight and
   * candidate_held WITHOUT modifying scene_held so caller can reject the frame. */
  if (rasterize_fn != NULL && commit_opt != NULL) {
    int32_t rrc = rasterize_fn(rasterize_ctx, commit_opt);
    if (rrc != PRISM_OK) {
      for (size_t j = 0; j < flight_count; j++) {
        (void)prism_text_pool_end_gpu_flight(pool, flight_ids[j]);
      }
      free(flight_ids);
      (void)prism_text_pool_cancel_candidate(pool, staged);
      return rrc;
    }
  }

  /* Step 3: apply confirmed scene acquire/retire deltas */
  for (size_t i = 0; i < staged->acquired_count; i++) {
    int32_t rc = prism_text_pool_scene_acquire(pool, staged->acquired_ids[i]);
    if (rc != PRISM_OK && first_err == PRISM_OK) {
      first_err = rc;
    }
  }
  for (size_t i = 0; i < staged->retired_count; i++) {
    int32_t rc = prism_text_pool_scene_retire(pool, staged->retired_ids[i]);
    if (rc != PRISM_OK && first_err == PRISM_OK) {
      first_err = rc;
    }
  }

  /* Step 4: release candidate_held */
  int32_t frame_seq = staged->frame_seq;
  for (size_t i = 0; i < staged->held_count; i++) {
    int32_t rc = prism_text_pool_end_candidate(pool, staged->held_ids[i]);
    if (rc != PRISM_OK && first_err == PRISM_OK) {
      first_err = rc;
    }
  }
  free_staged_arrays(staged);

  /* Step 5: either transfer GPU flight ticket to caller or finish synchronously */
  if (out_ticket != NULL) {
    out_ticket->frame_seq = frame_seq;
    out_ticket->drawn_ids = flight_ids;
    out_ticket->drawn_count = flight_count;
  } else {
    for (size_t j = 0; j < flight_count; j++) {
      int32_t rc = prism_text_pool_end_gpu_flight(pool, flight_ids[j]);
      if (rc != PRISM_OK && first_err == PRISM_OK) {
        first_err = rc;
      }
    }
    free(flight_ids);
  }

  return first_err;
}

int32_t prism_text_pool_commit_candidate_sync(
    prism_text_pool_t *pool,
    prism_staged_candidate_t *staged,
    const prism_frame_commit_view_t *commit_opt,
    prism_frame_rasterize_fn rasterize_fn,
    void *rasterize_ctx) {
  return prism_text_pool_commit_candidate_async(
      pool, staged, commit_opt, rasterize_fn, rasterize_ctx, NULL);
}

int32_t prism_text_pool_finish_gpu_flight(
    prism_text_pool_t *pool,
    prism_gpu_flight_ticket_t *ticket) {
  if (pool == NULL || ticket == NULL) {
    return PRISM_ERR_INVALID_ARG;
  }
  int32_t first_err = PRISM_OK;
  for (size_t i = 0; i < ticket->drawn_count; i++) {
    int32_t rc = prism_text_pool_end_gpu_flight(pool, ticket->drawn_ids[i]);
    if (rc != PRISM_OK && first_err == PRISM_OK) {
      first_err = rc;
    }
  }
  free(ticket->drawn_ids);
  memset(ticket, 0, sizeof(*ticket));
  return first_err;
}

int32_t prism_text_pool_apply_commit(
    prism_text_pool_t *pool,
    const prism_frame_commit_view_t *commit,
    prism_frame_rasterize_fn rasterize_fn,
    void *rasterize_ctx) {
  if (pool == NULL || commit == NULL) {
    return PRISM_ERR_INVALID_ARG;
  }
  prism_staged_candidate_t staged;
  int32_t stage_rc = prism_text_pool_stage_candidate(pool, commit, &staged);
  if (stage_rc != PRISM_OK) {
    (void)prism_text_pool_cancel_candidate(pool, &staged);
    return stage_rc;
  }
  return prism_text_pool_commit_candidate_sync(
      pool, &staged, commit, rasterize_fn, rasterize_ctx);
}

/* D-02: compile core RGBA8 image pool symbols into prism_text_pool.o for dual-link compatibility. */
#include "prism_image_pool_impl.h"
