#ifndef PRISM_IMAGE_POOL_IMPL_H
#define PRISM_IMAGE_POOL_IMPL_H

/*
 * D-02 single-symbol-ownership core implementation for prism_image_pool.h.
 * Included strictly once by platforms/shared/prism_text_pool.c so both
 * 5-file (verify-clean-clone.sh) and 6-file (test-native-hosts.sh) link
 * topologies link cleanly with zero duplicate or undefined symbols.
 */

#include "prism_image_pool.h"

#include <stdlib.h>
#include <string.h>

#define IMGPOOL_SLOT_EMPTY 0
#define IMGPOOL_SLOT_OCCUPIED 1
#define IMGPOOL_SLOT_TOMBSTONE 2

static size_t imgpool_hash_i32(int32_t id) {
  uint32_t x = (uint32_t)id;
  x ^= x >> 16;
  x *= 0x7feb352dU;
  x ^= x >> 15;
  x *= 0x846ca68bU;
  x ^= x >> 16;
  return (size_t)x;
}

static prism_image_pool_entry_t *imgpool_find_slot(
    const prism_image_pool_t *pool,
    int32_t id) {
  if (pool == NULL || pool->slots == NULL || pool->capacity == 0 ||
      id < PRISM_IMAGE_ID_MIN) {
    return NULL;
  }
  size_t mask = pool->capacity - 1;
  size_t idx = imgpool_hash_i32(id) & mask;
  for (size_t step = 0; step < pool->capacity; step++) {
    prism_image_pool_entry_t *e = &pool->slots[idx];
    if (e->state == IMGPOOL_SLOT_EMPTY) {
      return NULL;
    }
    if (e->state == IMGPOOL_SLOT_OCCUPIED && e->id == id) {
      return e;
    }
    idx = (idx + 1) & mask;
  }
  return NULL;
}

static int32_t imgpool_rehash(prism_image_pool_t *pool, size_t new_cap) {
  prism_image_pool_entry_t *new_slots =
      (prism_image_pool_entry_t *)calloc(new_cap, sizeof(prism_image_pool_entry_t));
  if (new_slots == NULL) {
    return PRISM_ERR_OUT_OF_MEMORY;
  }
  size_t mask = new_cap - 1;
  if (pool->slots != NULL) {
    for (size_t i = 0; i < pool->capacity; i++) {
      if (pool->slots[i].state == IMGPOOL_SLOT_OCCUPIED) {
        size_t idx = imgpool_hash_i32(pool->slots[i].id) & mask;
        while (new_slots[idx].state == IMGPOOL_SLOT_OCCUPIED) {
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

static int32_t imgpool_ensure_capacity(prism_image_pool_t *pool) {
  if (pool->capacity == 0) {
    return imgpool_rehash(pool, 16);
  }
  if ((pool->active_count + pool->tombstone_count + 1) * 10 >= pool->capacity * 7) {
    size_t target =
        (pool->active_count * 2 >= pool->capacity) ? (pool->capacity * 2) : pool->capacity;
    if (target < 16) {
      target = 16;
    }
    return imgpool_rehash(pool, target);
  }
  return PRISM_OK;
}

static void imgpool_destroy_native_if_set(
    prism_image_pool_t *pool,
    prism_image_pool_entry_t *e) {
  if (e->native_handle != NULL) {
    void *old_native = e->native_handle;
    int32_t id = e->id;
    e->native_handle = NULL;
    e->native_generation = 0;
    e->view.native_handle = NULL;
    e->view.native_generation = 0;
    pool->native_destroy_count += 1;
    if (pool->destroy_fn != NULL) {
      pool->destroy_fn(pool->destroy_ctx, id, old_native);
    }
  }
}

static int32_t imgpool_copy_rgba8(
    int32_t width,
    int32_t height,
    const uint8_t *rgba8_pixels,
    int32_t stride_bytes,
    uint8_t **out_copy,
    int32_t *out_tight_stride) {
  if (width <= 0 || height <= 0 || rgba8_pixels == NULL ||
      out_copy == NULL || out_tight_stride == NULL) {
    return PRISM_ERR_INVALID_ARG;
  }
  int64_t row_bytes64 = (int64_t)width * 4LL;
  if (row_bytes64 <= 0 || row_bytes64 > (int64_t)INT32_MAX) {
    return PRISM_ERR_INVALID_ARG;
  }
  int32_t row_bytes = (int32_t)row_bytes64;
  int32_t src_stride = (stride_bytes == 0) ? row_bytes : stride_bytes;
  if (src_stride < row_bytes) {
    return PRISM_ERR_INVALID_ARG;
  }
  int64_t total_bytes64 = row_bytes64 * (int64_t)height;
  if (total_bytes64 <= 0 || total_bytes64 > (int64_t)INT32_MAX) {
    return PRISM_ERR_INVALID_ARG;
  }
  uint8_t *copy = (uint8_t *)malloc((size_t)total_bytes64);
  if (copy == NULL) {
    return PRISM_ERR_OUT_OF_MEMORY;
  }
  for (int32_t y = 0; y < height; y++) {
    memcpy(
        copy + (size_t)y * (size_t)row_bytes,
        rgba8_pixels + (size_t)y * (size_t)src_stride,
        (size_t)row_bytes);
  }
  *out_copy = copy;
  *out_tight_stride = row_bytes;
  return PRISM_OK;
}

static int32_t imgpool_insert_entry(
    prism_image_pool_t *pool,
    int32_t image_id,
    int32_t width,
    int32_t height,
    int32_t tight_stride,
    uint8_t *copied_pixels) {
  size_t mask = pool->capacity - 1;
  size_t idx = imgpool_hash_i32(image_id) & mask;
  prism_image_pool_entry_t *insert_at = NULL;
  for (size_t step = 0; step < pool->capacity; step++) {
    prism_image_pool_entry_t *e = &pool->slots[idx];
    if (e->state == IMGPOOL_SLOT_EMPTY) {
      if (insert_at == NULL) {
        insert_at = e;
      }
      break;
    }
    if (e->state == IMGPOOL_SLOT_TOMBSTONE && insert_at == NULL) {
      insert_at = e;
    }
    idx = (idx + 1) & mask;
  }
  if (insert_at == NULL) {
    return PRISM_ERR_OUT_OF_MEMORY;
  }
  if (insert_at->state == IMGPOOL_SLOT_TOMBSTONE) {
    pool->tombstone_count -= 1;
  }
  memset(insert_at, 0, sizeof(*insert_at));
  insert_at->id = image_id;
  insert_at->state = IMGPOOL_SLOT_OCCUPIED;
  insert_at->rgba8_pixels = copied_pixels;
  insert_at->native_handle = NULL;
  insert_at->native_generation = 0;
  insert_at->view.image_id = image_id;
  insert_at->view.width = width;
  insert_at->view.height = height;
  insert_at->view.stride_bytes = tight_stride;
  insert_at->view.rgba8_pixels = copied_pixels;
  insert_at->view.native_handle = NULL;
  insert_at->view.native_generation = 0;
  pool->active_count += 1;
  pool->register_count += 1;
  return PRISM_OK;
}

int32_t prism_image_pool_init(
    prism_image_pool_t *pool,
    int32_t start_id,
    prism_image_native_destroy_fn destroy_fn,
    void *destroy_ctx) {
  if (pool == NULL) {
    return PRISM_ERR_INVALID_ARG;
  }
  memset(pool, 0, sizeof(*pool));
  pool->next_id = (start_id < PRISM_IMAGE_ID_MIN) ? PRISM_IMAGE_ID_MIN : start_id;
  pool->destroy_fn = destroy_fn;
  pool->destroy_ctx = destroy_ctx;
  return imgpool_rehash(pool, 16);
}

void prism_image_pool_clear(prism_image_pool_t *pool) {
  if (pool == NULL || pool->slots == NULL) {
    return;
  }
  for (size_t i = 0; i < pool->capacity; i++) {
    prism_image_pool_entry_t *e = &pool->slots[i];
    if (e->state == IMGPOOL_SLOT_OCCUPIED) {
      imgpool_destroy_native_if_set(pool, e);
      free(e->rgba8_pixels);
      pool->release_count += 1;
    }
    memset(e, 0, sizeof(*e));
  }
  pool->active_count = 0;
  pool->tombstone_count = 0;
}

size_t prism_image_pool_deinit(prism_image_pool_t *pool) {
  if (pool == NULL) {
    return 0;
  }
  size_t leaked = pool->active_count;
  prism_image_pool_clear(pool);
  free(pool->slots);
  pool->slots = NULL;
  pool->capacity = 0;
  pool->active_count = 0;
  pool->tombstone_count = 0;
  return leaked;
}

int32_t prism_image_pool_register_rgba8(
    prism_image_pool_t *pool,
    int32_t width,
    int32_t height,
    const uint8_t *rgba8_pixels,
    int32_t stride_bytes,
    int32_t *out_image_id) {
  if (out_image_id != NULL) {
    *out_image_id = 0;
  }
  if (pool == NULL || out_image_id == NULL) {
    return PRISM_ERR_INVALID_ARG;
  }
  uint8_t *copy = NULL;
  int32_t tight_stride = 0;
  int32_t rc = imgpool_copy_rgba8(
      width, height, rgba8_pixels, stride_bytes, &copy, &tight_stride);
  if (rc != PRISM_OK) {
    return rc;
  }
  rc = imgpool_ensure_capacity(pool);
  if (rc != PRISM_OK) {
    free(copy);
    return rc;
  }
  int32_t candidate = pool->next_id;
  if (candidate < PRISM_IMAGE_ID_MIN) {
    candidate = PRISM_IMAGE_ID_MIN;
  }
  while (imgpool_find_slot(pool, candidate) != NULL) {
    candidate = (candidate == PRISM_IMAGE_ID_MAX) ? PRISM_IMAGE_ID_MIN : (candidate + 1);
  }
  pool->next_id = (candidate == PRISM_IMAGE_ID_MAX) ? PRISM_IMAGE_ID_MIN : (candidate + 1);

  rc = imgpool_insert_entry(pool, candidate, width, height, tight_stride, copy);
  if (rc != PRISM_OK) {
    free(copy);
    return rc;
  }
  *out_image_id = candidate;
  return PRISM_OK;
}

int32_t prism_image_pool_register_rgba8_with_id(
    prism_image_pool_t *pool,
    int32_t image_id,
    int32_t width,
    int32_t height,
    const uint8_t *rgba8_pixels,
    int32_t stride_bytes) {
  if (pool == NULL || image_id < PRISM_IMAGE_ID_MIN) {
    return PRISM_ERR_INVALID_ARG;
  }
  if (imgpool_find_slot(pool, image_id) != NULL) {
    return PRISM_ERR_POOL_VIOLATION;
  }
  uint8_t *copy = NULL;
  int32_t tight_stride = 0;
  int32_t rc = imgpool_copy_rgba8(
      width, height, rgba8_pixels, stride_bytes, &copy, &tight_stride);
  if (rc != PRISM_OK) {
    return rc;
  }
  rc = imgpool_ensure_capacity(pool);
  if (rc != PRISM_OK) {
    free(copy);
    return rc;
  }
  rc = imgpool_insert_entry(pool, image_id, width, height, tight_stride, copy);
  if (rc != PRISM_OK) {
    free(copy);
    return rc;
  }
  return PRISM_OK;
}

int32_t prism_image_pool_upsert_rgba8_with_id(
    prism_image_pool_t *pool,
    int32_t image_id,
    int32_t width,
    int32_t height,
    const uint8_t *rgba8_pixels,
    int32_t stride_bytes) {
  if (pool == NULL || image_id < PRISM_IMAGE_ID_MIN) {
    return PRISM_ERR_INVALID_ARG;
  }
  uint8_t *copy = NULL;
  int32_t tight_stride = 0;
  int32_t rc = imgpool_copy_rgba8(
      width, height, rgba8_pixels, stride_bytes, &copy, &tight_stride);
  if (rc != PRISM_OK) {
    return rc;
  }
  prism_image_pool_entry_t *existing = imgpool_find_slot(pool, image_id);
  if (existing != NULL) {
    imgpool_destroy_native_if_set(pool, existing);
    free(existing->rgba8_pixels);
    existing->rgba8_pixels = copy;
    existing->view.width = width;
    existing->view.height = height;
    existing->view.stride_bytes = tight_stride;
    existing->view.rgba8_pixels = copy;
    pool->release_count += 1;
    pool->register_count += 1;
    return PRISM_OK;
  }
  rc = imgpool_ensure_capacity(pool);
  if (rc != PRISM_OK) {
    free(copy);
    return rc;
  }
  rc = imgpool_insert_entry(pool, image_id, width, height, tight_stride, copy);
  if (rc != PRISM_OK) {
    free(copy);
    return rc;
  }
  return PRISM_OK;
}

const prism_image_view_t *prism_image_pool_get(
    const prism_image_pool_t *pool,
    int32_t image_id) {
  prism_image_pool_entry_t *e = imgpool_find_slot(pool, image_id);
  return (e != NULL) ? &e->view : NULL;
}

int prism_image_pool_is_live(const prism_image_pool_t *pool, int32_t image_id) {
  return imgpool_find_slot(pool, image_id) != NULL;
}

size_t prism_image_pool_live_count(const prism_image_pool_t *pool) {
  return (pool != NULL) ? pool->active_count : 0;
}

int32_t prism_image_pool_set_native(
    prism_image_pool_t *pool,
    int32_t image_id,
    void *native_obj,
    uint64_t generation) {
  if (pool == NULL || image_id < PRISM_IMAGE_ID_MIN) {
    return PRISM_ERR_INVALID_ARG;
  }
  prism_image_pool_entry_t *e = imgpool_find_slot(pool, image_id);
  if (e == NULL) {
    return PRISM_ERR_POOL_VIOLATION;
  }
  if (e->native_handle != NULL && e->native_handle != native_obj) {
    imgpool_destroy_native_if_set(pool, e);
  }
  e->native_handle = native_obj;
  e->native_generation = generation;
  e->view.native_handle = native_obj;
  e->view.native_generation = generation;
  return PRISM_OK;
}

void prism_image_pool_invalidate_all_native(prism_image_pool_t *pool) {
  if (pool == NULL || pool->slots == NULL) {
    return;
  }
  for (size_t i = 0; i < pool->capacity; i++) {
    prism_image_pool_entry_t *e = &pool->slots[i];
    if (e->state == IMGPOOL_SLOT_OCCUPIED && e->native_handle != NULL) {
      imgpool_destroy_native_if_set(pool, e);
    }
  }
}

int32_t prism_image_pool_release(prism_image_pool_t *pool, int32_t image_id) {
  if (pool == NULL || image_id < PRISM_IMAGE_ID_MIN) {
    return PRISM_ERR_INVALID_ARG;
  }
  prism_image_pool_entry_t *e = imgpool_find_slot(pool, image_id);
  if (e == NULL) {
    return PRISM_ERR_POOL_VIOLATION;
  }
  imgpool_destroy_native_if_set(pool, e);
  free(e->rgba8_pixels);
  memset(e, 0, sizeof(*e));
  e->state = IMGPOOL_SLOT_TOMBSTONE;
  pool->active_count -= 1;
  pool->tombstone_count += 1;
  pool->release_count += 1;
  return PRISM_OK;
}

#endif /* PRISM_IMAGE_POOL_IMPL_H */
