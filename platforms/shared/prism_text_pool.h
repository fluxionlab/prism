#ifndef PRISM_TEXT_POOL_H
#define PRISM_TEXT_POOL_H

#include <stddef.h>
#include <stdint.h>

#include "prism_wire.h"

#ifdef __cplusplus
extern "C" {
#endif

/*
 * Physical destruction callback invoked ONLY when all three holders reach 0:
 * `layout_held == 0 && scene_held == 0 && in_flight_frames == 0`.
 * Platform hosts call CFRelease (macOS) or IUnknown::Release (Windows) here.
 */
typedef void (*prism_text_destroy_fn)(
    void *destroy_ctx,
    int32_t shaped_text_id,
    void *native_obj);

/*
 * Optional rasterization callback invoked inside `prism_text_pool_apply_commit`
 * strictly while all DrawTextRun IDs in the commit have `in_flight_frames > 0`
 * (per N-02 ordering).
 */
typedef int32_t (*prism_frame_rasterize_fn)(
    void *rasterize_ctx,
    const prism_frame_commit_view_t *commit);

typedef struct prism_text_pool_entry {
  int32_t id;
  uint8_t state;       /* 0 = empty, 1 = occupied, 2 = tombstone */
  uint8_t layout_held; /* 0 or 1 */
  uint8_t scene_held;  /* 0 or 1 */
  uint8_t reserved;
  int32_t in_flight_frames;
  void *native_obj;
} prism_text_pool_entry_t;

typedef struct prism_text_pool {
  prism_text_pool_entry_t *slots;
  size_t capacity;
  size_t active_count;
  size_t tombstone_count;
  int32_t next_id;
  int32_t alloc_count;
  int32_t layout_release_count;
  int32_t physical_release_count;
  int32_t violation_count;
  prism_text_destroy_fn destroy_fn;
  void *destroy_ctx;
} prism_text_pool_t;

/* Initializes a multi-holder ShapedTextId pool starting at `start_id` (clamped to 1..INT32_MAX). */
int32_t prism_text_pool_init(
    prism_text_pool_t *pool,
    int32_t start_id,
    prism_text_destroy_fn destroy_fn,
    void *destroy_ctx);

/*
 * Frees internal hash-table memory. Does NOT silently destroy leaked live
 * entries unless caller drained them first; returns the number of leaked
 * active entries (0 when cleanly drained).
 */
size_t prism_text_pool_deinit(prism_text_pool_t *pool);

/*
 * Allocates a fresh positive 31-bit ShapedTextId (`1..2147483647`), skipping
 * live IDs on wraparound, binds `native_obj`, and marks `layout_held = 1`.
 * Returns positive ID on success, or negative PRISM_ERR_* on failure.
 */
int32_t prism_text_pool_alloc(prism_text_pool_t *pool, void *native_obj);

/* Returns `native_obj` for a live `id`, or NULL if not live. */
void *prism_text_pool_get(const prism_text_pool_t *pool, int32_t id);

/* Returns 1 if `id` is live in the pool, 0 otherwise. */
int prism_text_pool_is_live(const prism_text_pool_t *pool, int32_t id);

/* Layout-side release: clears `layout_held` and reclaims if all three holders == 0. */
int32_t prism_text_pool_release_layout(prism_text_pool_t *pool, int32_t id);

/* Scene-side acquire (N-02 step 1): sets `scene_held = 1`. */
int32_t prism_text_pool_scene_acquire(prism_text_pool_t *pool, int32_t id);

/* Frame in-flight acquire (N-02 step 2): increments `in_flight_frames`. */
int32_t prism_text_pool_begin_in_flight(prism_text_pool_t *pool, int32_t id);

/* Frame in-flight release (N-02 step 4): decrements `in_flight_frames`, reclaims if all zero. */
int32_t prism_text_pool_end_in_flight(prism_text_pool_t *pool, int32_t id);

/* Scene-side retire (N-02 step 5): clears `scene_held`, reclaims if all zero. */
int32_t prism_text_pool_scene_retire(prism_text_pool_t *pool, int32_t id);

/*
 * Applies a validated `FrameCommit` in strict N-02 order:
 *   1. scene_acquire(scene_acquired_ids)
 *   2. begin_in_flight(all DrawTextRun shaped_text_ids when !is_noop && has_ops)
 *   3. optional rasterize_fn(rasterize_ctx, commit)
 *   4. end_in_flight(collected DrawTextRun ids)
 *   5. scene_retire(scene_retired_ids)
 */
int32_t prism_text_pool_apply_commit(
    prism_text_pool_t *pool,
    const prism_frame_commit_view_t *commit,
    prism_frame_rasterize_fn rasterize_fn,
    void *rasterize_ctx);

#ifdef __cplusplus
}
#endif

#endif /* PRISM_TEXT_POOL_H */
