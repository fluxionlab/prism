#ifndef PRISM_IMAGE_POOL_H
#define PRISM_IMAGE_POOL_H

#include <stddef.h>
#include <stdint.h>

#include "../../src/spine_native/spine_abi.h"

#ifdef __cplusplus
extern "C" {
#endif

#define PRISM_IMAGE_POOL_ABI_VERSION 1U
#define PRISM_IMAGE_ID_MIN 1
#define PRISM_IMAGE_ID_MAX 2147483647

/*
 * Callback invoked whenever a cached platform-native image object (e.g.
 * CGImageRef or ID2D1Bitmap*) is replaced, invalidated on device loss, or
 * released when its pool entry is removed/cleared.
 */
typedef void (*prism_image_native_destroy_fn)(
    void *ctx,
    int32_t image_id,
    void *native_obj);

/*
 * Read-only borrowed view of a registered RGBA8 image entry.
 * Valid until the next mutating call on the owning `prism_image_pool_t`.
 */
typedef struct prism_image_view {
  int32_t image_id;
  int32_t width;
  int32_t height;
  int32_t stride_bytes; /* tightly packed: width * 4 */
  const uint8_t *rgba8_pixels;
  void *native_handle;
  uint64_t native_generation;
} prism_image_view_t;

typedef struct prism_image_pool_entry {
  int32_t id;
  uint8_t state; /* 0 = empty, 1 = occupied, 2 = tombstone */
  uint8_t reserved[3];
  uint8_t *rgba8_pixels;
  void *native_handle;
  uint64_t native_generation;
  prism_image_view_t view;
} prism_image_pool_entry_t;

typedef struct prism_image_pool {
  prism_image_pool_entry_t *slots;
  size_t capacity;
  size_t active_count;
  size_t tombstone_count;
  int32_t next_id;
  prism_image_native_destroy_fn destroy_fn;
  void *destroy_ctx;
  uint64_t register_count;
  uint64_t release_count;
  uint64_t native_destroy_count;
} prism_image_pool_t;

/* Initializes an RGBA8 image registry keyed by positive 31-bit @locus.ImageId. */
int32_t prism_image_pool_init(
    prism_image_pool_t *pool,
    int32_t start_id,
    prism_image_native_destroy_fn destroy_fn,
    void *destroy_ctx);

/* Releases all registered entries (freeing RGBA8 buffers and native objects) while keeping the pool usable. */
void prism_image_pool_clear(prism_image_pool_t *pool);

/*
 * Destroys the image pool and frees all remaining entries & internal table.
 * Returns the number of entries that were still live (leaked) before teardown.
 */
size_t prism_image_pool_deinit(prism_image_pool_t *pool);

/*
 * Deep-copies RGBA8 pixels and allocates a fresh positive 31-bit ImageId (`1..2147483647`).
 * If `stride_bytes == 0`, assumes tightly packed `width * 4`.
 */
int32_t prism_image_pool_register_rgba8(
    prism_image_pool_t *pool,
    int32_t width,
    int32_t height,
    const uint8_t *rgba8_pixels,
    int32_t stride_bytes,
    int32_t *out_image_id);

/*
 * Deep-copies RGBA8 pixels under an explicit positive 31-bit `image_id` (`1..2147483647`).
 * Returns PRISM_ERR_POOL_VIOLATION if `image_id` is already live.
 */
int32_t prism_image_pool_register_rgba8_with_id(
    prism_image_pool_t *pool,
    int32_t image_id,
    int32_t width,
    int32_t height,
    const uint8_t *rgba8_pixels,
    int32_t stride_bytes);

/*
 * Deep-copies RGBA8 pixels under an explicit positive 31-bit `image_id` (`1..2147483647`),
 * atomically replacing any existing entry for `image_id` (destroying its cached native
 * handle and freeing old RGBA8 pixels). If validation or allocation fails, any existing
 * entry for `image_id` is left untouched.
 */
int32_t prism_image_pool_upsert_rgba8_with_id(
    prism_image_pool_t *pool,
    int32_t image_id,
    int32_t width,
    int32_t height,
    const uint8_t *rgba8_pixels,
    int32_t stride_bytes);

/* Looks up a read-only view for `image_id`, or NULL if not registered. */
const prism_image_view_t *prism_image_pool_get(
    const prism_image_pool_t *pool,
    int32_t image_id);

/* Returns 1 iff `image_id` is currently live in `pool`, else 0. */
int prism_image_pool_is_live(const prism_image_pool_t *pool, int32_t image_id);

/* Returns the count of currently live image entries in `pool`. */
size_t prism_image_pool_live_count(const prism_image_pool_t *pool);

/*
 * Associates or replaces the platform-native cached handle for `image_id`.
 * If an older non-NULL handle differs from `native_obj`, `destroy_fn` is invoked on it.
 */
int32_t prism_image_pool_set_native(
    prism_image_pool_t *pool,
    int32_t image_id,
    void *native_obj,
    uint64_t generation);

/*
 * Invalidates and destroys all cached platform-native handles (e.g. on GPU device loss)
 * while retaining the CPU RGBA8 source pixels for transparent re-upload.
 */
void prism_image_pool_invalidate_all_native(prism_image_pool_t *pool);

/* Releases `image_id`, freeing its RGBA8 buffer and destroying any cached native object. */
int32_t prism_image_pool_release(prism_image_pool_t *pool, int32_t image_id);

/* Independent compilation-unit ABI version probe (defined in prism_image_pool.c). */
uint32_t prism_image_pool_abi_version(void);

#ifdef __cplusplus
}
#endif

#endif /* PRISM_IMAGE_POOL_H */
