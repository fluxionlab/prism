#ifndef PRISM_TEXT_POOL_H
#define PRISM_TEXT_POOL_H

#include <stddef.h>
#include <stdint.h>

#include "prism_wire.h"

#ifdef __cplusplus
extern "C" {
#endif

/*
 * Physical destruction callback invoked ONLY when all four holders reach 0:
 * `layout_held == 0 && scene_held == 0 && candidate_held == 0 && gpu_in_flight == 0`.
 * Platform hosts call CFRelease (macOS) or IUnknown::Release (Windows) here.
 */
typedef void (*prism_text_destroy_fn)(
    void *destroy_ctx,
    int32_t shaped_text_id,
    void *native_obj);

/*
 * Optional rasterization callback invoked strictly while all DrawTextRun IDs
 * in the commit have `gpu_in_flight > 0` (and `candidate_held > 0` in staged mode).
 * Returning a non-PRISM_OK error in `prism_text_pool_commit_candidate_*` rolls
 * back `gpu_in_flight` and `candidate_held` WITHOUT modifying `scene_held`.
 */
typedef int32_t (*prism_frame_rasterize_fn)(
    void *rasterize_ctx,
    const prism_frame_commit_view_t *commit);

typedef struct prism_text_holder_counts {
  int32_t layout_held;
  int32_t scene_held;
  int32_t candidate_held;
  int32_t gpu_in_flight;
} prism_text_holder_counts_t;

typedef struct prism_text_pool_entry {
  int32_t id;
  uint8_t state;          /* 0 = empty, 1 = occupied, 2 = tombstone */
  uint8_t layout_held;    /* 0 or 1 */
  uint8_t scene_held;     /* 0 or 1 */
  uint8_t reserved;
  int32_t candidate_held; /* active unconfirmed candidate frame references */
  int32_t gpu_in_flight;  /* active in-flight GPU draw submission references */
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

/*
 * Staged (unconfirmed) candidate frame references held under `candidate_held`.
 * Must be resolved via either `prism_text_pool_commit_candidate_sync`,
 * `prism_text_pool_commit_candidate_async`, or `prism_text_pool_cancel_candidate`.
 */
typedef struct prism_staged_candidate {
  int32_t frame_seq;
  int32_t flags;
  int32_t cursor_kind;
  int32_t *acquired_ids;
  size_t acquired_count;
  int32_t *retired_ids;
  size_t retired_count;
  int32_t *drawn_ids;
  size_t drawn_count;
  int32_t *held_ids;
  size_t held_count;
} prism_staged_candidate_t;

/*
 * Asynchronous GPU submission ticket keeping `gpu_in_flight > 0` on drawn IDs
 * until `prism_text_pool_finish_gpu_flight` is invoked (even after early window close).
 */
typedef struct prism_gpu_flight_ticket {
  int32_t frame_seq;
  int32_t *drawn_ids;
  size_t drawn_count;
} prism_gpu_flight_ticket_t;

/* Initializes a four-party ShapedTextId pool starting at `start_id` (clamped to 1..INT32_MAX). */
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

/* Populates `out_counts` and returns 1 if `id` is live, 0 otherwise. */
int prism_text_pool_get_holders(
    const prism_text_pool_t *pool,
    int32_t id,
    prism_text_holder_counts_t *out_counts);

/* Party 1 (layout): clears `layout_held` and reclaims iff all four holders == 0. */
int32_t prism_text_pool_release_layout(prism_text_pool_t *pool, int32_t id);

/* Party 2 (confirmed scene): sets/clears `scene_held`; retire reclaims iff all four == 0. */
int32_t prism_text_pool_scene_acquire(prism_text_pool_t *pool, int32_t id);
int32_t prism_text_pool_scene_retire(prism_text_pool_t *pool, int32_t id);

/* Party 3 (unconfirmed candidate): increments/decrements `candidate_held`. */
int32_t prism_text_pool_begin_candidate(prism_text_pool_t *pool, int32_t id);
int32_t prism_text_pool_end_candidate(prism_text_pool_t *pool, int32_t id);

/* Party 4 (in-flight GPU): increments/decrements `gpu_in_flight`. */
int32_t prism_text_pool_begin_gpu_flight(prism_text_pool_t *pool, int32_t id);
int32_t prism_text_pool_end_gpu_flight(prism_text_pool_t *pool, int32_t id);

/* Q-01 compatibility aliases for `begin_gpu_flight` / `end_gpu_flight`. */
int32_t prism_text_pool_begin_in_flight(prism_text_pool_t *pool, int32_t id);
int32_t prism_text_pool_end_in_flight(prism_text_pool_t *pool, int32_t id);

/*
 * Two-phase candidate staging & cancellation:
 * `stage_candidate` increments `candidate_held` on all acquired, retired, and
 * DrawTextRun IDs without modifying `scene_held` or `gpu_in_flight`.
 */
int32_t prism_text_pool_stage_candidate(
    prism_text_pool_t *pool,
    const prism_frame_commit_view_t *commit,
    prism_staged_candidate_t *out_staged);

/* Releases `candidate_held` for a rejected/superseded candidate without altering `scene_held`. */
int32_t prism_text_pool_cancel_candidate(
    prism_text_pool_t *pool,
    prism_staged_candidate_t *staged);

/*
 * Commits a staged candidate with asynchronous GPU flight ownership transferred
 * to `out_ticket` (if non-NULL; if NULL, finishes GPU flight immediately).
 * If `rasterize_fn` returns non-PRISM_OK, rolls back `gpu_in_flight` and
 * `candidate_held` WITHOUT modifying `scene_held` so the host can reject the frame.
 */
int32_t prism_text_pool_commit_candidate_async(
    prism_text_pool_t *pool,
    prism_staged_candidate_t *staged,
    const prism_frame_commit_view_t *commit_opt,
    prism_frame_rasterize_fn rasterize_fn,
    void *rasterize_ctx,
    prism_gpu_flight_ticket_t *out_ticket);

/* Synchronous convenience wrapper over `prism_text_pool_commit_candidate_async(..., NULL)`. */
int32_t prism_text_pool_commit_candidate_sync(
    prism_text_pool_t *pool,
    prism_staged_candidate_t *staged,
    const prism_frame_commit_view_t *commit_opt,
    prism_frame_rasterize_fn rasterize_fn,
    void *rasterize_ctx);

/* Completes an asynchronous GPU flight ticket, reclaiming any ID whose four holders reached 0. */
int32_t prism_text_pool_finish_gpu_flight(
    prism_text_pool_t *pool,
    prism_gpu_flight_ticket_t *ticket);

/*
 * Q-01 synchronous single-step commit application (stages, rasterizes, commits,
 * and finishes GPU flight in strict N-02 order).
 */
int32_t prism_text_pool_apply_commit(
    prism_text_pool_t *pool,
    const prism_frame_commit_view_t *commit,
    prism_frame_rasterize_fn rasterize_fn,
    void *rasterize_ctx);

/*
 * Test-only deterministic OOM injector: when `countdown >= 0`, causes the
 * `(countdown + 1)`-th internal heap allocation in `prism_text_pool` to fail
 * once and then resets to disabled (`-1`). Pass `< 0` to disable.
 */
void prism_text_pool_debug_fail_next_alloc(int32_t countdown);

#ifdef __cplusplus
}
#endif

#endif /* PRISM_TEXT_POOL_H */
