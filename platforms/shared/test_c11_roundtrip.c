#include <math.h>
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

#include "prism_spine_bridge.h"
#include "prism_text_pool.h"
#include "prism_wire.h"

static int g_failures = 0;

#define CHECK(cond, msg)                                                       \
  do {                                                                         \
    if (!(cond)) {                                                             \
      fprintf(stderr, "FAIL [%s:%d]: %s\n", __FILE__, __LINE__, (msg));        \
      g_failures += 1;                                                         \
      return;                                                                  \
    }                                                                          \
  } while (0)

#define CHECK_EQ_I32(actual, expected, msg)                                    \
  do {                                                                         \
    int32_t _a = (actual);                                                     \
    int32_t _e = (expected);                                                   \
    if (_a != _e) {                                                            \
      fprintf(stderr, "FAIL [%s:%d]: %s (actual=%d expected=%d)\n", __FILE__,  \
              __LINE__, (msg), _a, _e);                                        \
      g_failures += 1;                                                         \
      return;                                                                  \
    }                                                                          \
  } while (0)

/* ---- Deterministic test host shaped-text object & callback harness ---- */

typedef struct test_shaped_obj {
  uint16_t *utf16;
  int32_t utf16_len;
  double font_size;
} test_shaped_obj_t;

typedef struct test_host_ctx {
  prism_text_pool_t pool;
  int32_t native_objects_live;
  int32_t measure_calls;
  int32_t commit_calls;
  int32_t backing_draw_count;
  int32_t skipped_noop_frames;
  int32_t clear_only_frames;
  int32_t decode_errors;
  int32_t last_cursor;
  int32_t last_flags;
  int32_t last_frame_seq;
  int32_t last_acq_count;
  int32_t last_ret_count;
  int32_t last_display_offset;
  int32_t last_damage_count;
  int32_t last_command_count;
  double last_damage_area;
  /* Snapshot of last commit wire bytes for adversarial mutation tests */
  uint8_t *last_commit_copy;
  size_t last_commit_len;
  /* Last drawn text IDs */
  int32_t last_drawn_ids[32];
  int32_t last_drawn_count;
  /* UTF-16 probe verification */
  int32_t saw_utf16_probe_string;
  /* Reentrancy injection test */
  int32_t inject_reentrancy;
  int32_t reentrancy_dispatch_rc;
  int32_t reentrancy_render_rc;
  int32_t reentrancy_destroy_rc;
} test_host_ctx_t;

static void test_destroy_native_text(void *ctx_ptr, int32_t id, void *native_obj) {
  (void)id;
  test_host_ctx_t *ctx = (test_host_ctx_t *)ctx_ptr;
  test_shaped_obj_t *obj = (test_shaped_obj_t *)native_obj;
  if (obj != NULL) {
    free(obj->utf16);
    free(obj);
    ctx->native_objects_live -= 1;
  }
}

static int32_t test_host_measure_text(
    void *user_data,
    int32_t session_id,
    const uint16_t *text_utf16,
    int32_t text_utf16_len,
    const uint16_t *font_family_utf16,
    int32_t font_family_utf16_len,
    const prism_text_measure_params_t *params,
    prism_text_measure_result_t *out_result) {
  (void)font_family_utf16;
  (void)font_family_utf16_len;
  test_host_ctx_t *ctx = (test_host_ctx_t *)user_data;
  ctx->measure_calls += 1;

  if (ctx->inject_reentrancy) {
    ctx->inject_reentrancy = 0;
    prism_host_event_t ev = prism_event_idle_tick();
    ctx->reentrancy_dispatch_rc = prism_bridge_dispatch_event(session_id, &ev);
    ctx->reentrancy_render_rc = prism_bridge_render_frame(session_id);
    ctx->reentrancy_destroy_rc = prism_bridge_destroy_session(session_id);
  }

  /* Detect exact `"A\0😀"` = {0x0041, 0x0000, 0xD83D, 0xDE00} */
  if (text_utf16_len == 4 && text_utf16 != NULL &&
      text_utf16[0] == 0x0041U &&
      text_utf16[1] == 0x0000U &&
      text_utf16[2] == 0xD83DU &&
      text_utf16[3] == 0xDE00U) {
    ctx->saw_utf16_probe_string += 1;
  }

  test_shaped_obj_t *obj = (test_shaped_obj_t *)calloc(1, sizeof(test_shaped_obj_t));
  if (obj == NULL) {
    return PRISM_ERR_OUT_OF_MEMORY;
  }
  if (text_utf16_len > 0 && text_utf16 != NULL) {
    obj->utf16 = (uint16_t *)malloc((size_t)text_utf16_len * sizeof(uint16_t));
    if (obj->utf16 == NULL) {
      free(obj);
      return PRISM_ERR_OUT_OF_MEMORY;
    }
    memcpy(obj->utf16, text_utf16, (size_t)text_utf16_len * sizeof(uint16_t));
  }
  obj->utf16_len = text_utf16_len;
  obj->font_size = params->font_size;
  ctx->native_objects_live += 1;

  int32_t id = prism_text_pool_alloc(&ctx->pool, obj);
  if (id < PRISM_SHAPED_TEXT_ID_MIN) {
    test_destroy_native_text(ctx, 0, obj);
    return id;
  }

  double font_size = params->font_size;
  double line_height = font_size * 1.25;
  if (params->line_height_kind == PRISM_LINE_HEIGHT_MULTIPLE) {
    line_height = font_size * params->line_height_value;
  } else if (params->line_height_kind == PRISM_LINE_HEIGHT_PX) {
    line_height = params->line_height_value;
  }
  double char_w = font_size * 0.6;
  double raw_w = (double)text_utf16_len * char_w;
  int32_t line_count = 1;
  double final_w = raw_w;
  if (params->avail_width_kind == PRISM_AVAIL_DEFINITE &&
      params->avail_width_value > 0.0 &&
      raw_w > params->avail_width_value &&
      params->wrap_mode_tag != PRISM_TEXT_WRAP_NO_WRAP) {
    int32_t cpl = (int32_t)floor(params->avail_width_value / char_w);
    if (cpl < 1) cpl = 1;
    line_count = (text_utf16_len + cpl - 1) / cpl;
    if (line_count < 1) line_count = 1;
    if (params->max_lines > 0 && line_count > params->max_lines) {
      line_count = params->max_lines;
    }
    final_w = params->avail_width_value;
  }
  double final_h = (double)line_count * line_height;
  double first_baseline = font_size * 0.8;
  double last_baseline = (double)(line_count - 1) * line_height + first_baseline;

  out_result->line_count = line_count;
  out_result->shaped_text_id = id;
  out_result->width = final_w;
  out_result->height = final_h;
  out_result->first_baseline = first_baseline;
  out_result->last_baseline = last_baseline;
  return PRISM_OK;
}

static void test_host_release_layout_text(
    void *user_data,
    int32_t session_id,
    int32_t shaped_text_id) {
  (void)session_id;
  test_host_ctx_t *ctx = (test_host_ctx_t *)user_data;
  (void)prism_text_pool_release_layout(&ctx->pool, shaped_text_id);
}

static int32_t test_host_rasterize(
    void *rasterize_ctx,
    const prism_frame_commit_view_t *commit) {
  test_host_ctx_t *ctx = (test_host_ctx_t *)rasterize_ctx;
  ctx->last_drawn_count = 0;

  if (prism_frame_commit_is_noop(commit)) {
    ctx->skipped_noop_frames += 1;
    return PRISM_OK;
  }

  ctx->backing_draw_count += 1;
  if (prism_frame_commit_has_damage(commit) && !prism_frame_commit_has_ops(commit)) {
    ctx->clear_only_frames += 1;
  }

  if (prism_frame_commit_has_ops(commit)) {
    prism_locus_op_cursor_t cur;
    prism_locus_op_cursor_init(&cur, commit);
    prism_locus_op_t op;
    while (prism_locus_next_op(&cur, &op) == 1) {
      if (op.opcode == PRISM_LOCUS_OP_DRAW_TEXT_RUN && op.shaped_text_id > 0) {
        /* Every drawn text run must be live in the pool during rasterization */
        if (prism_text_pool_get(&ctx->pool, op.shaped_text_id) == NULL) {
          ctx->decode_errors += 1;
        }
        if (ctx->last_drawn_count < 32) {
          ctx->last_drawn_ids[ctx->last_drawn_count++] = op.shaped_text_id;
        }
      }
    }
  }
  return PRISM_OK;
}

static void test_host_on_frame_commit(
    void *user_data,
    int32_t session_id,
    const uint8_t *commit_bytes,
    int32_t commit_len) {
  (void)session_id;
  test_host_ctx_t *ctx = (test_host_ctx_t *)user_data;
  ctx->commit_calls += 1;

  if (commit_bytes == NULL || commit_len <= 0) {
    ctx->decode_errors += 1;
    return;
  }

  /* Copy borrowed bytes for post-callback inspection (never hold borrowed ptr) */
  free(ctx->last_commit_copy);
  ctx->last_commit_copy = (uint8_t *)malloc((size_t)commit_len);
  if (ctx->last_commit_copy != NULL) {
    memcpy(ctx->last_commit_copy, commit_bytes, (size_t)commit_len);
    ctx->last_commit_len = (size_t)commit_len;
  }

  prism_frame_commit_view_t view;
  int32_t err_off = 0;
  int32_t rc = prism_decode_frame_commit(commit_bytes, (size_t)commit_len, &view, &err_off);
  if (rc != PRISM_OK) {
    fprintf(stderr, "FrameCommit decode error rc=%d offset=%d\n", rc, err_off);
    ctx->decode_errors += 1;
    return;
  }

  ctx->last_cursor = view.cursor_kind;
  ctx->last_flags = view.flags;
  ctx->last_frame_seq = view.frame_seq;
  ctx->last_acq_count = view.scene_acquired_count;
  ctx->last_ret_count = view.scene_retired_count;
  ctx->last_display_offset = view.display_frame_offset;
  ctx->last_damage_count = view.damage_count;
  ctx->last_command_count = view.command_count;

  double area = 0.0;
  for (int32_t i = 0; i < view.damage_count; i++) {
    prism_rect_t r;
    if (prism_locus_damage_rect(&view, i, &r) == PRISM_OK) {
      area += r.width * r.height;
    }
  }
  ctx->last_damage_area = area;

  /* Strictly enforce N-02 ordering via shared pool helper */
  if (prism_text_pool_apply_commit(&ctx->pool, &view, test_host_rasterize, ctx) != PRISM_OK) {
    ctx->decode_errors += 1;
  }
}

static int host_last_drawn_contains_ascii(const test_host_ctx_t *ctx, const char *ascii) {
  size_t want_len = strlen(ascii);
  for (int32_t i = 0; i < ctx->last_drawn_count; i++) {
    const test_shaped_obj_t *obj =
        (const test_shaped_obj_t *)prism_text_pool_get(&ctx->pool, ctx->last_drawn_ids[i]);
    if (obj != NULL && (size_t)obj->utf16_len == want_len) {
      int match = 1;
      for (size_t j = 0; j < want_len; j++) {
        if (obj->utf16[j] != (uint16_t)(unsigned char)ascii[j]) {
          match = 0;
          break;
        }
      }
      if (match) return 1;
    }
  }
  return 0;
}

static void host_ctx_init(test_host_ctx_t *ctx, int32_t start_id) {
  memset(ctx, 0, sizeof(*ctx));
  prism_text_pool_init(&ctx->pool, start_id, test_destroy_native_text, ctx);
}

static void host_ctx_register(test_host_ctx_t *ctx) {
  prism_host_vtable_t vt;
  vt.abi_version = PRISM_SPINE_ABI_VERSION;
  vt.struct_size = (uint32_t)sizeof(prism_host_vtable_t);
  vt.user_data = ctx;
  vt.measure_text = test_host_measure_text;
  vt.release_layout_text = test_host_release_layout_text;
  vt.on_frame_commit = test_host_on_frame_commit;
  int32_t rc = prism_bridge_set_host_vtable(&vt);
  if (rc != PRISM_OK) {
    fprintf(stderr, "Failed to register host vtable: rc=%d\n", rc);
    g_failures += 1;
  }
}

static void host_ctx_deinit(test_host_ctx_t *ctx) {
  free(ctx->last_commit_copy);
  ctx->last_commit_copy = NULL;
  ctx->last_commit_len = 0;
  size_t leaked = prism_text_pool_deinit(&ctx->pool);
  if (leaked != 0) {
    fprintf(stderr, "FAIL: text pool leaked %zu live entries\n", leaked);
    g_failures += 1;
  }
}

static void write_u32_le_buf(uint8_t *p, uint32_t v) {
  p[0] = (uint8_t)(v & 0xFFU);
  p[1] = (uint8_t)((v >> 8) & 0xFFU);
  p[2] = (uint8_t)((v >> 16) & 0xFFU);
  p[3] = (uint8_t)((v >> 24) & 0xFFU);
}

static void write_i32_le_buf(uint8_t *p, int32_t v) {
  uint32_t u;
  memcpy(&u, &v, sizeof(u));
  write_u32_le_buf(p, u);
}

static void write_f64_le_buf(uint8_t *p, double v) {
  uint64_t bits;
  memcpy(&bits, &v, sizeof(bits));
  write_u32_le_buf(p, (uint32_t)(bits & 0xFFFFFFFFULL));
  write_u32_le_buf(p + 4, (uint32_t)(bits >> 32));
}

/* ---- Test 1: Runtime init, vtable validation, invalid args ---- */

static void test_runtime_and_vtable_boundaries(void) {
  prism_bridge_runtime_init();
  prism_bridge_runtime_init();
  prism_bridge_rc_stats_t rc_stats = prism_bridge_get_rc_stats();
  CHECK(rc_stats.moonbit_init_calls == 1, "moonbit_init must execute strictly once");

  CHECK_EQ_I32(prism_bridge_set_host_vtable(NULL), PRISM_ERR_INVALID_ARG, "NULL vtable rejected");

  prism_host_vtable_t bad_vt;
  memset(&bad_vt, 0, sizeof(bad_vt));
  bad_vt.abi_version = 999U;
  bad_vt.struct_size = (uint32_t)sizeof(bad_vt);
  CHECK_EQ_I32(prism_bridge_set_host_vtable(&bad_vt), PRISM_ERR_UNSUPPORTED_VERSION, "bad ABI version rejected");

  bad_vt.abi_version = PRISM_SPINE_ABI_VERSION;
  bad_vt.struct_size = 8U;
  CHECK_EQ_I32(prism_bridge_set_host_vtable(&bad_vt), PRISM_ERR_UNSUPPORTED_VERSION, "bad struct size rejected");

  bad_vt.struct_size = (uint32_t)sizeof(bad_vt);
  CHECK_EQ_I32(prism_bridge_set_host_vtable(&bad_vt), PRISM_ERR_INVALID_ARG, "NULL callbacks rejected");

  test_host_ctx_t ctx;
  host_ctx_init(&ctx, 1);
  host_ctx_register(&ctx);

  CHECK_EQ_I32(prism_bridge_create_session(-1, 400.0, 300.0, 1.0), PRISM_ERR_INVALID_ARG, "app_kind=-1 rejected");
  CHECK_EQ_I32(prism_bridge_create_session(2, 400.0, 300.0, 1.0), PRISM_ERR_INVALID_ARG, "app_kind=2 rejected");
  CHECK_EQ_I32(prism_bridge_create_session(99, 400.0, 300.0, 1.0), PRISM_ERR_INVALID_ARG, "app_kind=99 rejected");
  CHECK_EQ_I32(prism_bridge_create_session(0, 0.0, 300.0, 1.0), PRISM_ERR_INVALID_ARG, "width=0 rejected");
  CHECK_EQ_I32(prism_bridge_create_session(0, 400.0, -1.0, 1.0), PRISM_ERR_INVALID_ARG, "height<0 rejected");
  CHECK_EQ_I32(prism_bridge_create_session(0, 400.0, 300.0, NAN), PRISM_ERR_INVALID_ARG, "scale=NaN rejected");
  CHECK_EQ_I32(prism_bridge_active_session_count(), 0, "no sessions leaked after rejected creates");

  prism_bridge_clear_host_vtable();
  host_ctx_deinit(&ctx);
}

/* ---- Test 2: UTF-16 embedded NUL & Emoji surrogate pair ("A\0😀") ---- */

static void test_utf16_embedded_nul_and_emoji_roundtrip(void) {
  test_host_ctx_t ctx;
  host_ctx_init(&ctx, 1);
  host_ctx_register(&ctx);

  int32_t sid = prism_bridge_create_utf16_probe(400.0, 200.0, 1.0);
  CHECK(sid >= 1, "utf16 probe session created");
  CHECK_EQ_I32(prism_bridge_render_frame(sid), PRISM_OK, "utf16 probe initial render ok");

  CHECK(ctx.saw_utf16_probe_string >= 1, "measure_text received exact UTF-16 [0x0041, 0x0000, 0xD83D, 0xDE00]");
  CHECK_EQ_I32(ctx.decode_errors, 0, "no decode errors on utf16 probe");
  CHECK_EQ_I32(ctx.last_display_offset % PRISM_WIRE_ALIGNMENT, 0, "display frame 8-byte aligned (odd id count N-01)");
  CHECK_EQ_I32(ctx.last_acq_count, 1, "1 shaped text acquired");
  CHECK_EQ_I32(ctx.last_drawn_count, 1, "1 text run drawn");

  /* Verify N-01 odd-count 4-byte zero padding mutation is rejected */
  CHECK(ctx.last_commit_copy != NULL && ctx.last_commit_len >= PRISM_FRAME_COMMIT_HEADER_BYTES + 8, "commit copy captured");
  uint8_t *mut = (uint8_t *)malloc(ctx.last_commit_len);
  CHECK(mut != NULL, "malloc mut");
  memcpy(mut, ctx.last_commit_copy, ctx.last_commit_len);
  /* acq=1, ret=0 -> offset 44..47 is the 4-byte N-01 zero padding */
  mut[PRISM_FRAME_COMMIT_HEADER_BYTES + 4] = 0x5AU;
  prism_frame_commit_view_t bad_view;
  int32_t err_off = 0;
  CHECK_EQ_I32(
      prism_decode_frame_commit(mut, ctx.last_commit_len, &bad_view, &err_off),
      PRISM_ERR_NON_ZERO_PADDING,
      "N-01 non-zero odd-count padding rejected");
  CHECK_EQ_I32(err_off, PRISM_FRAME_COMMIT_HEADER_BYTES + 4, "N-01 error offset exact");
  free(mut);

  /* Direct destroy without next frame */
  CHECK_EQ_I32(prism_bridge_destroy_session(sid), PRISM_OK, "utf16 probe destroyed");
  prism_session_diagnostics_t diag;
  CHECK_EQ_I32(prism_bridge_get_diagnostics(sid, &diag), PRISM_OK, "post-destroy diagnostics readable");
  CHECK_EQ_I32(diag.is_strictly_clean, 1, "utf16 probe strictly clean");
  CHECK_EQ_I32(diag.delta_clean, 1, "delta clean");
  CHECK_EQ_I32(diag.layout_clean, 1, "layout clean");
  CHECK_EQ_I32(diag.scene_strictly_clean, 1, "scene strictly clean");
  CHECK_EQ_I32(diag.router_strictly_clean, 1, "router strictly clean");
  CHECK_EQ_I32(diag.disposed, 1, "disposed == 1");
  CHECK_EQ_I32((int32_t)ctx.pool.active_count, 0, "pool active count == 0 after destroy");
  CHECK_EQ_I32(ctx.pool.violation_count, 0, "pool violation count == 0");
  CHECK_EQ_I32(ctx.native_objects_live, 0, "native objects live == 0");
  CHECK_EQ_I32(prism_bridge_active_session_count(), 0, "active sessions == 0");

  prism_bridge_clear_host_vtable();
  host_ctx_deinit(&ctx);
}

/* ---- Test 3: counter_app_root full roundtrip + malformed event injection ---- */

static void test_counter_app_root_full_roundtrip(void) {
  test_host_ctx_t ctx;
  host_ctx_init(&ctx, 1);
  host_ctx_register(&ctx);

  int32_t sid = prism_bridge_create_session(PRISM_APP_KIND_COUNTER, 400.0, 300.0, 1.0);
  CHECK(sid >= 1, "counter session created");
  CHECK_EQ_I32(prism_bridge_active_session_count(), 1, "1 active session");
  CHECK_EQ_I32(prism_bridge_render_frame(sid), PRISM_OK, "counter initial render ok");

  CHECK_EQ_I32(ctx.decode_errors, 0, "initial frame decoded cleanly");
  CHECK((ctx.last_flags & PRISM_FRAME_FLAG_IS_NOOP) == 0, "initial frame not noop");
  CHECK((ctx.last_flags & PRISM_FRAME_FLAG_HAS_DAMAGE) != 0, "initial frame has damage");
  CHECK((ctx.last_flags & PRISM_FRAME_FLAG_HAS_OPS) != 0, "initial frame has ops");
  CHECK_EQ_I32(ctx.last_cursor, PRISM_CURSOR_ARROW, "initial cursor Arrow");
  CHECK_EQ_I32(ctx.backing_draw_count, 1, "backing draw count == 1");
  CHECK(host_last_drawn_contains_ascii(&ctx, "Count: 0"), "drew Count: 0");
  CHECK(host_last_drawn_contains_ascii(&ctx, "Increment"), "drew Increment");
  CHECK(host_last_drawn_contains_ascii(&ctx, "Theme"), "drew Theme");

  /* Hover onto Increment button (center 96, 76) -> PointingHand, 0 layout, 0 measure */
  int32_t measures_before = ctx.measure_calls;
  prism_host_event_t ev_hover = prism_event_pointer_move(0, 96.0, 76.0, 0);
  CHECK_EQ_I32(prism_bridge_dispatch_event(sid, &ev_hover), PRISM_OK, "hover dispatch ok");
  CHECK_EQ_I32(ctx.last_cursor, PRISM_CURSOR_POINTING_HAND, "hover cursor PointingHand");
  CHECK_EQ_I32(ctx.measure_calls, measures_before, "hover caused 0 host text remeasures");
  prism_frame_stats_t stats;
  CHECK_EQ_I32(prism_bridge_get_last_stats(sid, &stats), PRISM_OK, "hover stats readable");
  CHECK_EQ_I32(stats.layout_patches, 0, "hover 0 layout patches");
  CHECK_EQ_I32(stats.text_measure_calls, 0, "hover 0 layout text_measure_calls");
  CHECK(ctx.last_damage_area > 0.0 && ctx.last_damage_area < 20000.0, "hover damage strictly local");

  /* Leave viewport -> Arrow cursor, 0 layout, 0 measure */
  prism_host_event_t ev_leave = prism_event_pointer_leave_viewport(0);
  CHECK_EQ_I32(prism_bridge_dispatch_event(sid, &ev_leave), PRISM_OK, "leave viewport ok");
  CHECK_EQ_I32(ctx.last_cursor, PRISM_CURSOR_ARROW, "leave restored Arrow cursor");
  CHECK_EQ_I32(prism_bridge_get_last_stats(sid, &stats), PRISM_OK, "leave stats readable");
  CHECK_EQ_I32(stats.layout_patches, 0, "leave 0 layout patches");
  CHECK_EQ_I32(stats.text_measure_calls, 0, "leave 0 text measures");

  /* Click Increment button -> Count: 1 + local damage + old text retired */
  prism_host_event_t ev_down = prism_event_pointer_down(0, 96.0, 76.0, PRISM_MOUSE_BUTTON_LEFT, 1, 0);
  prism_host_event_t ev_up = prism_event_pointer_up(0, 96.0, 76.0, PRISM_MOUSE_BUTTON_LEFT, 1, 0);
  CHECK_EQ_I32(prism_bridge_dispatch_event(sid, &ev_hover), PRISM_OK, "pre-click move ok");
  CHECK_EQ_I32(prism_bridge_dispatch_event(sid, &ev_down), PRISM_OK, "click down ok");
  CHECK_EQ_I32(prism_bridge_dispatch_event(sid, &ev_up), PRISM_OK, "click up ok");
  CHECK_EQ_I32(ctx.last_cursor, PRISM_CURSOR_POINTING_HAND, "post-click cursor PointingHand");
  CHECK(ctx.last_ret_count >= 1, "click retired old counter text");
  CHECK(host_last_drawn_contains_ascii(&ctx, "Count: 1"), "click updated text to Count: 1");
  CHECK(ctx.last_damage_area > 0.0 && ctx.last_damage_area < 40000.0, "click damage local");

  /* Move away from buttons -> Arrow cursor */
  prism_host_event_t ev_away = prism_event_pointer_move(0, 340.0, 240.0, 0);
  CHECK_EQ_I32(prism_bridge_dispatch_event(sid, &ev_away), PRISM_OK, "move away ok");
  CHECK_EQ_I32(ctx.last_cursor, PRISM_CURSOR_ARROW, "away cursor Arrow");

  /* Pure visual-only update -> 0 layout, 0 measure */
  measures_before = ctx.measure_calls;
  prism_host_event_t ev_vis = prism_event_visual_only_update();
  CHECK_EQ_I32(prism_bridge_dispatch_event(sid, &ev_vis), PRISM_OK, "visual-only update ok");
  CHECK((ctx.last_flags & PRISM_FRAME_FLAG_IS_NOOP) == 0, "visual-only frame not noop");
  CHECK_EQ_I32(ctx.measure_calls, measures_before, "visual-only 0 host measure calls");
  CHECK_EQ_I32(prism_bridge_get_last_stats(sid, &stats), PRISM_OK, "visual-only stats ok");
  CHECK_EQ_I32(stats.layout_patches, 0, "visual-only 0 layout patches");
  CHECK_EQ_I32(stats.text_measure_calls, 0, "visual-only 0 text_measure_calls");

  /* Idle tick -> IS_NOOP skips backing draw */
  int32_t draws_before_idle = ctx.backing_draw_count;
  prism_host_event_t ev_idle = prism_event_idle_tick();
  CHECK_EQ_I32(prism_bridge_dispatch_event(sid, &ev_idle), PRISM_OK, "idle tick ok");
  CHECK_EQ_I32(ctx.last_flags, PRISM_FRAME_FLAG_IS_NOOP, "idle frame IS_NOOP");
  CHECK_EQ_I32(ctx.backing_draw_count, draws_before_idle, "idle frame skipped backing draw");
  CHECK_EQ_I32(ctx.skipped_noop_frames, 1, "skipped_noop_frames == 1");

  /* Malformed / adversarial uplink event packets on live session */
  prism_bridge_rc_stats_t rc_before = prism_bridge_get_rc_stats();
  int32_t commits_before_bad = ctx.commit_calls;

  uint8_t empty_buf[1] = {0};
  CHECK_EQ_I32(prism_bridge_dispatch_raw_event_bytes(sid, empty_buf, 0), PRISM_ERR_TRUNCATED_HEADER, "empty event rejected");
  uint8_t short_hdr[8] = {0};
  CHECK_EQ_I32(prism_bridge_dispatch_raw_event_bytes(sid, short_hdr, 8), PRISM_ERR_TRUNCATED_HEADER, "8-byte header rejected");

  uint8_t bad_pkt[PRISM_HOST_EVENT_BYTES];
  CHECK_EQ_I32(prism_encode_host_event(&ev_hover, bad_pkt), PRISM_OK, "encode base event");

  /* Bad magic */
  uint8_t pkt_magic[PRISM_HOST_EVENT_BYTES];
  memcpy(pkt_magic, bad_pkt, sizeof(bad_pkt));
  write_u32_le_buf(pkt_magic + 0, 0xDEADBEEFU);
  CHECK_EQ_I32(prism_bridge_dispatch_raw_event_bytes(sid, pkt_magic, sizeof(pkt_magic)), PRISM_ERR_INVALID_MAGIC, "bad magic rejected");

  /* Bad version */
  uint8_t pkt_ver[PRISM_HOST_EVENT_BYTES];
  memcpy(pkt_ver, bad_pkt, sizeof(bad_pkt));
  write_i32_le_buf(pkt_ver + 4, 99);
  CHECK_EQ_I32(prism_bridge_dispatch_raw_event_bytes(sid, pkt_ver, sizeof(pkt_ver)), PRISM_ERR_UNSUPPORTED_VERSION, "bad version rejected");

  /* Unaligned length */
  CHECK_EQ_I32(prism_bridge_dispatch_raw_event_bytes(sid, bad_pkt, 52), PRISM_ERR_UNALIGNED_LENGTH, "unaligned 52 bytes rejected");

  /* Truncated payload (aligned 48 < 56) */
  CHECK_EQ_I32(prism_bridge_dispatch_raw_event_bytes(sid, bad_pkt, 48), PRISM_ERR_TRUNCATED_PAYLOAD, "truncated 48 bytes rejected");

  /* Trailing bytes (64 > 56) */
  uint8_t pkt_trail[64];
  memset(pkt_trail, 0, sizeof(pkt_trail));
  memcpy(pkt_trail, bad_pkt, sizeof(bad_pkt));
  CHECK_EQ_I32(prism_bridge_dispatch_raw_event_bytes(sid, pkt_trail, sizeof(pkt_trail)), PRISM_ERR_TRAILING_BYTES, "trailing 64 bytes rejected");

  /* Invalid tag */
  uint8_t pkt_tag[PRISM_HOST_EVENT_BYTES];
  memcpy(pkt_tag, bad_pkt, sizeof(bad_pkt));
  write_i32_le_buf(pkt_tag + 8, 77);
  CHECK_EQ_I32(prism_bridge_dispatch_raw_event_bytes(sid, pkt_tag, sizeof(pkt_tag)), PRISM_ERR_INVALID_ENUM_TAG, "invalid tag rejected");

  /* Non-zero padding on PointerMove offset 20 */
  uint8_t pkt_pad[PRISM_HOST_EVENT_BYTES];
  memcpy(pkt_pad, bad_pkt, sizeof(bad_pkt));
  write_i32_le_buf(pkt_pad + 20, 1);
  CHECK_EQ_I32(prism_bridge_dispatch_raw_event_bytes(sid, pkt_pad, sizeof(pkt_pad)), PRISM_ERR_NON_ZERO_PADDING, "non-zero padding rejected");

  /* NaN float on PointerMove x */
  uint8_t pkt_nan[PRISM_HOST_EVENT_BYTES];
  memcpy(pkt_nan, bad_pkt, sizeof(bad_pkt));
  write_f64_le_buf(pkt_nan + 32, NAN);
  CHECK_EQ_I32(prism_bridge_dispatch_raw_event_bytes(sid, pkt_nan, sizeof(pkt_nan)), PRISM_ERR_NON_FINITE_FLOAT, "NaN x rejected");

  /* Negative pointer_id */
  uint8_t pkt_neg[PRISM_HOST_EVENT_BYTES];
  memcpy(pkt_neg, bad_pkt, sizeof(bad_pkt));
  write_i32_le_buf(pkt_neg + 16, -5);
  CHECK_EQ_I32(prism_bridge_dispatch_raw_event_bytes(sid, pkt_neg, sizeof(pkt_neg)), PRISM_ERR_INVALID_VALUE, "negative pointer_id rejected");

  CHECK_EQ_I32(ctx.commit_calls, commits_before_bad, "malformed events emitted 0 commits");
  prism_bridge_rc_stats_t rc_after = prism_bridge_get_rc_stats();
  CHECK(rc_after.live_bytes_count == 0, "zero leaked moonbit_bytes_t after rejected events");
  CHECK(rc_after.bytes_alloc_count - rc_before.bytes_alloc_count == 11, "11 raw allocations recorded");
  CHECK(rc_after.bytes_decref_count - rc_before.bytes_decref_count == 11, "11 paired decrefs on error paths");

  /* Verify live session remains completely healthy after malformed packets */
  CHECK_EQ_I32(prism_bridge_dispatch_event(sid, &ev_hover), PRISM_OK, "valid hover after errors ok");
  CHECK_EQ_I32(ctx.last_cursor, PRISM_CURSOR_POINTING_HAND, "hover cursor still PointingHand after errors");

  /* Clear last node -> has_damage && !has_ops clear-only frame */
  prism_host_event_t ev_clear = prism_event_clear_last_node();
  CHECK_EQ_I32(prism_bridge_dispatch_event(sid, &ev_clear), PRISM_OK, "clear last node ok");
  CHECK_EQ_I32(ctx.last_flags, PRISM_FRAME_FLAG_HAS_DAMAGE, "clear-last-node has_damage && !has_ops");
  CHECK_EQ_I32(ctx.clear_only_frames, 1, "clear_only_frames == 1");
  CHECK_EQ_I32(ctx.last_command_count, 0, "0 draw ops on clear-last-node frame");
  CHECK(ctx.last_damage_count >= 1, "non-empty damage rects on clear-last-node frame");

  /* Close event (no-next-frame teardown) + destroy slot */
  prism_host_event_t ev_close = prism_event_close();
  CHECK_EQ_I32(prism_bridge_dispatch_event(sid, &ev_close), PRISM_OK, "Close event ok");
  CHECK_EQ_I32(prism_bridge_dispatch_event(sid, &ev_idle), PRISM_ERR_SESSION_DISPOSED, "post-close dispatch rejected");
  CHECK_EQ_I32(prism_bridge_destroy_session(sid), PRISM_OK, "destroy after Close ok");
  CHECK_EQ_I32(prism_bridge_destroy_session(sid), PRISM_ERR_INVALID_SESSION, "double destroy rejected");

  prism_session_diagnostics_t diag;
  CHECK_EQ_I32(prism_bridge_get_diagnostics(sid, &diag), PRISM_OK, "post-destroy diag ok");
  CHECK_EQ_I32(diag.is_strictly_clean, 1, "counter session strictly clean");
  CHECK_EQ_I32(diag.delta_clean, 1, "delta clean");
  CHECK_EQ_I32(diag.layout_clean, 1, "layout clean");
  CHECK_EQ_I32(diag.scene_strictly_clean, 1, "scene strictly clean");
  CHECK_EQ_I32(diag.router_strictly_clean, 1, "router strictly clean");
  CHECK_EQ_I32(diag.tracked_scene_shaped_texts, 0, "0 tracked scene shaped texts");
  CHECK_EQ_I32(diag.registered_node_cursors, 0, "0 registered cursors");
  CHECK_EQ_I32(diag.registered_hooks, 0, "0 registered hooks");
  CHECK_EQ_I32(diag.disposed, 1, "disposed == 1");
  CHECK_EQ_I32(ctx.decode_errors, 0, "0 decode errors across full counter run");
  CHECK_EQ_I32((int32_t)ctx.pool.active_count, 0, "pool active count == 0");
  CHECK_EQ_I32(ctx.pool.violation_count, 0, "pool violations == 0");
  CHECK_EQ_I32(ctx.native_objects_live, 0, "native objects live == 0");
  CHECK_EQ_I32(prism_bridge_active_session_count(), 0, "active sessions == 0");

  prism_bridge_clear_host_vtable();
  host_ctx_deinit(&ctx);
}

/* ---- Test 4: Second business root (toggle_banner_root) + direct destroy ---- */

static void test_toggle_banner_root_and_reentrancy(void) {
  test_host_ctx_t ctx;
  host_ctx_init(&ctx, 100);
  ctx.inject_reentrancy = 1;
  host_ctx_register(&ctx);

  int32_t sid = prism_bridge_create_session(PRISM_APP_KIND_TOGGLE_BANNER, 420.0, 280.0, 2.0);
  CHECK(sid >= 1, "toggle_banner session created");
  CHECK_EQ_I32(prism_bridge_render_frame(sid), PRISM_OK, "toggle_banner initial render ok");

  /* Reentrancy during synchronous measure_text must be rejected cleanly */
  CHECK_EQ_I32(ctx.reentrancy_dispatch_rc, PRISM_ERR_REENTRANCY, "reentrant dispatch rejected");
  CHECK_EQ_I32(ctx.reentrancy_render_rc, PRISM_ERR_REENTRANCY, "reentrant render rejected");
  CHECK_EQ_I32(ctx.reentrancy_destroy_rc, PRISM_ERR_REENTRANCY, "reentrant destroy rejected");

  CHECK(host_last_drawn_contains_ascii(&ctx, "Status: Standby"), "drew Status: Standby");
  CHECK(host_last_drawn_contains_ascii(&ctx, "Toggle Mode"), "drew Toggle Mode");
  CHECK_EQ_I32(ctx.last_cursor, PRISM_CURSOR_ARROW, "initial cursor Arrow");

  /* Hover Toggle Mode button (center 106, 92) */
  int32_t measures_before = ctx.measure_calls;
  prism_host_event_t ev_hover = prism_event_pointer_move(0, 106.0, 92.0, 0);
  CHECK_EQ_I32(prism_bridge_dispatch_event(sid, &ev_hover), PRISM_OK, "toggle hover ok");
  CHECK_EQ_I32(ctx.last_cursor, PRISM_CURSOR_POINTING_HAND, "toggle hover cursor PointingHand");
  CHECK_EQ_I32(ctx.measure_calls, measures_before, "toggle hover 0 remeasures");

  /* Click Toggle Mode button -> Status: Active */
  prism_host_event_t ev_down = prism_event_pointer_down(0, 106.0, 92.0, PRISM_MOUSE_BUTTON_LEFT, 1, 0);
  prism_host_event_t ev_up = prism_event_pointer_up(0, 106.0, 92.0, PRISM_MOUSE_BUTTON_LEFT, 1, 0);
  CHECK_EQ_I32(prism_bridge_dispatch_event(sid, &ev_down), PRISM_OK, "toggle down ok");
  CHECK_EQ_I32(prism_bridge_dispatch_event(sid, &ev_up), PRISM_OK, "toggle up ok");
  CHECK(host_last_drawn_contains_ascii(&ctx, "Status: Active"), "drew Status: Active");
  CHECK(ctx.last_ret_count >= 1, "old Standby text retired");

  /* Direct destroy without Close or next frame (tests no-next-frame drain directly) */
  CHECK(ctx.pool.active_count >= 2, "pool has live texts before direct destroy");
  CHECK_EQ_I32(prism_bridge_destroy_session(sid), PRISM_OK, "direct destroy ok");

  prism_session_diagnostics_t diag;
  CHECK_EQ_I32(prism_bridge_get_diagnostics(sid, &diag), PRISM_OK, "direct destroy diag ok");
  CHECK_EQ_I32(diag.is_strictly_clean, 1, "toggle_banner strictly clean");
  CHECK_EQ_I32(ctx.decode_errors, 0, "0 decode errors");
  CHECK_EQ_I32((int32_t)ctx.pool.active_count, 0, "pool active count == 0 after direct destroy");
  CHECK_EQ_I32(ctx.pool.violation_count, 0, "pool violations == 0");
  CHECK_EQ_I32(ctx.native_objects_live, 0, "native objects live == 0");
  CHECK_EQ_I32(prism_bridge_active_session_count(), 0, "active sessions == 0");

  prism_bridge_clear_host_vtable();
  host_ctx_deinit(&ctx);
}

/* ---- Test 5: C11 FrameCommit & @locus wire decoder adversarial suite ---- */

static void test_c11_frame_commit_and_locus_decoder_adversarial(void) {
  prism_frame_commit_view_t view;
  int32_t err_off = 0;

  /* Empty / truncated FrameCommit header */
  uint8_t tiny[16] = {0};
  CHECK_EQ_I32(prism_decode_frame_commit(NULL, 64, &view, &err_off), PRISM_ERR_INVALID_ARG, "NULL bytes");
  CHECK_EQ_I32(prism_decode_frame_commit(tiny, 16, &view, &err_off), PRISM_ERR_TRUNCATED_HEADER, "16-byte header truncated");

  /* Build a valid minimal no-op FrameCommit (40 + 24 = 64 bytes) */
  uint8_t valid[64];
  memset(valid, 0, sizeof(valid));
  write_u32_le_buf(valid + 0, PRISM_FRAME_COMMIT_MAGIC);
  write_i32_le_buf(valid + 4, PRISM_PROTOCOL_VERSION);
  write_i32_le_buf(valid + 8, 0);                         /* frame_seq */
  write_i32_le_buf(valid + 12, PRISM_FRAME_FLAG_IS_NOOP); /* flags */
  write_i32_le_buf(valid + 16, PRISM_CURSOR_ARROW);       /* cursor */
  write_i32_le_buf(valid + 20, 0);                        /* acq */
  write_i32_le_buf(valid + 24, 0);                        /* ret */
  write_i32_le_buf(valid + 28, PRISM_LOCUS_HEADER_BYTES); /* display_len = 24 */
  write_i32_le_buf(valid + 32, 64);                       /* total_bytes */
  write_i32_le_buf(valid + 36, 0);                        /* reserved */
  /* Embedded empty LCDS display frame at offset 40 */
  write_u32_le_buf(valid + 40, PRISM_LOCUS_WIRE_MAGIC);
  write_i32_le_buf(valid + 44, PRISM_LOCUS_WIRE_VERSION);
  write_i32_le_buf(valid + 48, 0);  /* damage_count */
  write_i32_le_buf(valid + 52, 0);  /* command_count */
  write_i32_le_buf(valid + 56, 24); /* byte_length */
  write_i32_le_buf(valid + 60, 0);  /* flags */

  CHECK_EQ_I32(prism_decode_frame_commit(valid, sizeof(valid), &view, &err_off), PRISM_OK, "minimal valid FrameCommit");
  CHECK(prism_frame_commit_is_noop(&view), "minimal commit is_noop");

  /* Mutate magic, version, flags, cursor, reserved, overflow counts */
  uint8_t m[72];
  memcpy(m, valid, sizeof(valid));
  write_u32_le_buf(m + 0, 0x11223344U);
  CHECK_EQ_I32(prism_decode_frame_commit(m, 64, &view, &err_off), PRISM_ERR_INVALID_MAGIC, "bad FrameCommit magic");

  memcpy(m, valid, sizeof(valid));
  write_i32_le_buf(m + 4, 2);
  CHECK_EQ_I32(prism_decode_frame_commit(m, 64, &view, &err_off), PRISM_ERR_UNSUPPORTED_VERSION, "bad FrameCommit version");

  memcpy(m, valid, sizeof(valid));
  write_i32_le_buf(m + 12, PRISM_FRAME_FLAG_HAS_OPS); /* invalid standalone HAS_OPS */
  CHECK_EQ_I32(prism_decode_frame_commit(m, 64, &view, &err_off), PRISM_ERR_INVALID_FLAGS, "standalone HAS_OPS rejected");

  memcpy(m, valid, sizeof(valid));
  write_i32_le_buf(m + 12, PRISM_FRAME_FLAG_HAS_DAMAGE); /* contradicts 0 damage */
  CHECK_EQ_I32(prism_decode_frame_commit(m, 64, &view, &err_off), PRISM_ERR_INVALID_FLAGS, "contradictory HAS_DAMAGE rejected");

  memcpy(m, valid, sizeof(valid));
  write_i32_le_buf(m + 16, 9); /* invalid cursor tag */
  CHECK_EQ_I32(prism_decode_frame_commit(m, 64, &view, &err_off), PRISM_ERR_INVALID_ENUM_TAG, "invalid cursor tag rejected");

  memcpy(m, valid, sizeof(valid));
  write_i32_le_buf(m + 36, 1); /* non-zero reserved */
  CHECK_EQ_I32(prism_decode_frame_commit(m, 64, &view, &err_off), PRISM_ERR_NON_ZERO_PADDING, "non-zero header reserved rejected");

  memcpy(m, valid, sizeof(valid));
  write_i32_le_buf(m + 20, 0x40000000);
  write_i32_le_buf(m + 24, 0x40000000);
  CHECK_EQ_I32(prism_decode_frame_commit(m, 64, &view, &err_off), PRISM_ERR_LENGTH_MISMATCH, "overflow ID counts rejected");

  /* Trailing bytes */
  memset(m, 0, sizeof(m));
  memcpy(m, valid, sizeof(valid));
  CHECK_EQ_I32(prism_decode_frame_commit(m, 72, &view, &err_off), PRISM_ERR_TRAILING_BYTES, "trailing bytes rejected");

  /* Embedded LCDS stack balance: unclosed PushTransform */
  uint8_t unclosed[24 + 32 + 56];
  memset(unclosed, 0, sizeof(unclosed));
  write_u32_le_buf(unclosed + 0, PRISM_LOCUS_WIRE_MAGIC);
  write_i32_le_buf(unclosed + 4, PRISM_LOCUS_WIRE_VERSION);
  write_i32_le_buf(unclosed + 8, 1);
  write_i32_le_buf(unclosed + 12, 1);
  write_i32_le_buf(unclosed + 16, (int32_t)sizeof(unclosed));
  write_i32_le_buf(unclosed + 20, 0);
  write_f64_le_buf(unclosed + 24, 0.0);
  write_f64_le_buf(unclosed + 32, 0.0);
  write_f64_le_buf(unclosed + 40, 10.0);
  write_f64_le_buf(unclosed + 48, 10.0);
  write_i32_le_buf(unclosed + 56, PRISM_LOCUS_OP_PUSH_TRANSFORM);
  write_i32_le_buf(unclosed + 60, 56);
  write_f64_le_buf(unclosed + 64, 1.0);
  write_f64_le_buf(unclosed + 88, 1.0);
  CHECK_EQ_I32(
      prism_validate_locus_display_frame(unclosed, sizeof(unclosed), NULL, NULL, NULL, &err_off),
      PRISM_ERR_UNBALANCED_STACK,
      "unclosed PushTransform rejected");

  /* Embedded LCDS stack balance: underflow PopClip */
  uint8_t underflow[24 + 32 + 8];
  memset(underflow, 0, sizeof(underflow));
  write_u32_le_buf(underflow + 0, PRISM_LOCUS_WIRE_MAGIC);
  write_i32_le_buf(underflow + 4, PRISM_LOCUS_WIRE_VERSION);
  write_i32_le_buf(underflow + 8, 1);
  write_i32_le_buf(underflow + 12, 1);
  write_i32_le_buf(underflow + 16, (int32_t)sizeof(underflow));
  write_i32_le_buf(underflow + 20, 0);
  write_f64_le_buf(underflow + 24, 0.0);
  write_f64_le_buf(underflow + 32, 0.0);
  write_f64_le_buf(underflow + 40, 10.0);
  write_f64_le_buf(underflow + 48, 10.0);
  write_i32_le_buf(underflow + 56, PRISM_LOCUS_OP_POP_CLIP);
  write_i32_le_buf(underflow + 60, 8);
  CHECK_EQ_I32(
      prism_validate_locus_display_frame(underflow, sizeof(underflow), NULL, NULL, NULL, &err_off),
      PRISM_ERR_UNBALANCED_STACK,
      "stack underflow PopClip rejected");

  /* Embedded LCDS stack balance: cross-nested PushTransform -> PushClipRect -> PopTransform -> PopClip */
  uint8_t cross[24 + 32 + 56 + 40 + 8 + 8];
  memset(cross, 0, sizeof(cross));
  write_u32_le_buf(cross + 0, PRISM_LOCUS_WIRE_MAGIC);
  write_i32_le_buf(cross + 4, PRISM_LOCUS_WIRE_VERSION);
  write_i32_le_buf(cross + 8, 1);
  write_i32_le_buf(cross + 12, 4);
  write_i32_le_buf(cross + 16, (int32_t)sizeof(cross));
  write_i32_le_buf(cross + 20, 0);
  write_f64_le_buf(cross + 24, 0.0);
  write_f64_le_buf(cross + 32, 0.0);
  write_f64_le_buf(cross + 40, 10.0);
  write_f64_le_buf(cross + 48, 10.0);
  /* PushTransform at 56 (len 56) */
  write_i32_le_buf(cross + 56, PRISM_LOCUS_OP_PUSH_TRANSFORM);
  write_i32_le_buf(cross + 60, 56);
  write_f64_le_buf(cross + 64, 1.0);
  write_f64_le_buf(cross + 88, 1.0);
  /* PushClipRect at 112 (len 40) */
  write_i32_le_buf(cross + 112, PRISM_LOCUS_OP_PUSH_CLIP_RECT);
  write_i32_le_buf(cross + 116, 40);
  write_f64_le_buf(cross + 120, 0.0);
  write_f64_le_buf(cross + 128, 0.0);
  write_f64_le_buf(cross + 136, 10.0);
  write_f64_le_buf(cross + 144, 10.0);
  /* PopTransform at 152 (len 8) -- mismatched! */
  write_i32_le_buf(cross + 152, PRISM_LOCUS_OP_POP_TRANSFORM);
  write_i32_le_buf(cross + 156, 8);
  /* PopClip at 160 (len 8) */
  write_i32_le_buf(cross + 160, PRISM_LOCUS_OP_POP_CLIP);
  write_i32_le_buf(cross + 164, 8);
  CHECK_EQ_I32(
      prism_validate_locus_display_frame(cross, sizeof(cross), NULL, NULL, NULL, &err_off),
      PRISM_ERR_UNBALANCED_STACK,
      "cross-nested stack mismatch rejected");

  /* NaN inside damage rect */
  uint8_t nan_dmg[24 + 32];
  memset(nan_dmg, 0, sizeof(nan_dmg));
  write_u32_le_buf(nan_dmg + 0, PRISM_LOCUS_WIRE_MAGIC);
  write_i32_le_buf(nan_dmg + 4, PRISM_LOCUS_WIRE_VERSION);
  write_i32_le_buf(nan_dmg + 8, 1);
  write_i32_le_buf(nan_dmg + 12, 0);
  write_i32_le_buf(nan_dmg + 16, (int32_t)sizeof(nan_dmg));
  write_i32_le_buf(nan_dmg + 20, 0);
  write_f64_le_buf(nan_dmg + 24, NAN);
  write_f64_le_buf(nan_dmg + 32, 0.0);
  write_f64_le_buf(nan_dmg + 40, 10.0);
  write_f64_le_buf(nan_dmg + 48, 10.0);
  CHECK_EQ_I32(
      prism_validate_locus_display_frame(nan_dmg, sizeof(nan_dmg), NULL, NULL, NULL, &err_off),
      PRISM_ERR_NON_FINITE_FLOAT,
      "NaN damage rect rejected");
}

/* ---- Test 6: Multi-holder ShapedTextPool wraparound, deferred reclaim & violations ---- */

typedef struct pool_unit_ctx {
  int32_t destroyed_count;
  int32_t last_destroyed_id;
} pool_unit_ctx_t;

static void pool_unit_destroy(void *ctx_ptr, int32_t id, void *native_obj) {
  (void)native_obj;
  pool_unit_ctx_t *ctx = (pool_unit_ctx_t *)ctx_ptr;
  ctx->destroyed_count += 1;
  ctx->last_destroyed_id = id;
}

static void test_text_pool_multi_holder_and_wraparound(void) {
  pool_unit_ctx_t uctx = {0, 0};
  prism_text_pool_t pool;
  CHECK_EQ_I32(prism_text_pool_init(&pool, PRISM_SHAPED_TEXT_ID_MAX - 1, pool_unit_destroy, &uctx), PRISM_OK, "pool init");

  int sentinel1 = 1, sentinel2 = 2, sentinel3 = 3, sentinel4 = 4;
  int32_t id1 = prism_text_pool_alloc(&pool, &sentinel1);
  int32_t id2 = prism_text_pool_alloc(&pool, &sentinel2);
  int32_t id3 = prism_text_pool_alloc(&pool, &sentinel3);
  CHECK_EQ_I32(id1, PRISM_SHAPED_TEXT_ID_MAX - 1, "id1 == INT32_MAX - 1");
  CHECK_EQ_I32(id2, PRISM_SHAPED_TEXT_ID_MAX, "id2 == INT32_MAX");
  CHECK_EQ_I32(id3, 1, "id3 wrapped to 1");

  /* Keep id3 (1) alive, wrap again to verify live ID 1 is skipped */
  pool.next_id = 1;
  int32_t id4 = prism_text_pool_alloc(&pool, &sentinel4);
  CHECK_EQ_I32(id4, 2, "live id 1 skipped -> allocated 2");

  /* Three-party hold on id1: layout + scene + in_flight */
  CHECK_EQ_I32(prism_text_pool_scene_acquire(&pool, id1), PRISM_OK, "scene_acquire id1");
  CHECK_EQ_I32(prism_text_pool_begin_in_flight(&pool, id1), PRISM_OK, "begin_in_flight id1");
  CHECK_EQ_I32(prism_text_pool_release_layout(&pool, id1), PRISM_OK, "release_layout id1");
  CHECK(prism_text_pool_is_live(&pool, id1), "id1 still live while scene+in_flight held");
  CHECK_EQ_I32(uctx.destroyed_count, 0, "not destroyed yet");

  CHECK_EQ_I32(prism_text_pool_scene_retire(&pool, id1), PRISM_OK, "scene_retire id1");
  CHECK(prism_text_pool_is_live(&pool, id1), "id1 still live while in_flight held");
  CHECK_EQ_I32(uctx.destroyed_count, 0, "not destroyed while in_flight");

  CHECK_EQ_I32(prism_text_pool_end_in_flight(&pool, id1), PRISM_OK, "end_in_flight id1");
  CHECK(!prism_text_pool_is_live(&pool, id1), "id1 physically reclaimed once all 3 holders == 0");
  CHECK_EQ_I32(uctx.destroyed_count, 1, "1 physical destroy");
  CHECK_EQ_I32(uctx.last_destroyed_id, id1, "destroyed id1");

  /* Release remaining valid entries */
  CHECK_EQ_I32(prism_text_pool_release_layout(&pool, id2), PRISM_OK, "release id2");
  CHECK_EQ_I32(prism_text_pool_release_layout(&pool, id3), PRISM_OK, "release id3");
  CHECK_EQ_I32(prism_text_pool_release_layout(&pool, id4), PRISM_OK, "release id4");
  CHECK_EQ_I32((int32_t)pool.active_count, 0, "all entries reclaimed");
  CHECK_EQ_I32(pool.violation_count, 0, "0 violations before negative tests");

  /* Violation detection */
  CHECK_EQ_I32(prism_text_pool_release_layout(&pool, id1), PRISM_ERR_POOL_VIOLATION, "double/UAF layout release flagged");
  CHECK_EQ_I32(prism_text_pool_release_layout(&pool, 0), PRISM_ERR_POOL_VIOLATION, "id 0 layout release flagged");
  CHECK_EQ_I32(prism_text_pool_scene_acquire(&pool, 99999), PRISM_ERR_POOL_VIOLATION, "unknown scene_acquire flagged");
  CHECK_EQ_I32(prism_text_pool_scene_retire(&pool, 99999), PRISM_ERR_POOL_VIOLATION, "unknown scene_retire flagged");
  CHECK_EQ_I32(prism_text_pool_end_in_flight(&pool, 99999), PRISM_ERR_POOL_VIOLATION, "unknown end_in_flight flagged");
  CHECK_EQ_I32(pool.violation_count, 5, "all 5 violations counted");

  CHECK(prism_text_pool_deinit(&pool) == 0, "pool deinit clean");
}

/* ---- Test 7: N-02 same-frame acquire + DrawTextRun + layout release + retire ---- */

typedef struct n02_raster_ctx {
  prism_text_pool_t *pool;
  int32_t target_id;
  int32_t saw_live_during_raster;
  int32_t destroyed_during_raster;
  pool_unit_ctx_t *uctx;
} n02_raster_ctx_t;

static int32_t n02_raster_cb(void *ctx_ptr, const prism_frame_commit_view_t *commit) {
  (void)commit;
  n02_raster_ctx_t *rctx = (n02_raster_ctx_t *)ctx_ptr;
  rctx->saw_live_during_raster = prism_text_pool_is_live(rctx->pool, rctx->target_id);
  /* Simulate layout releasing while frame is in flight */
  if (prism_text_pool_release_layout(rctx->pool, rctx->target_id) != PRISM_OK) {
    return PRISM_ERR_POOL_VIOLATION;
  }
  /* Must remain live because scene_held == 1 && in_flight_frames == 1 */
  if (!prism_text_pool_is_live(rctx->pool, rctx->target_id)) {
    return PRISM_ERR_POOL_VIOLATION;
  }
  rctx->destroyed_during_raster = rctx->uctx->destroyed_count;
  return PRISM_OK;
}

static void test_n02_same_frame_acquire_draw_retire(void) {
  pool_unit_ctx_t uctx = {0, 0};
  prism_text_pool_t pool;
  CHECK_EQ_I32(prism_text_pool_init(&pool, 1, pool_unit_destroy, &uctx), PRISM_OK, "n02 pool init");

  int sentinel = 42;
  int32_t id = prism_text_pool_alloc(&pool, &sentinel);
  CHECK_EQ_I32(id, 1, "n02 alloc id 1");

  /* Build a valid FrameCommit with acq=[1], ret=[1], 1 damage rect, 1 DrawTextRun(id=1) */
  /* Header(40) + acq(4) + ret(4) + display_frame(24 + 32 + 136 = 192) = 240 bytes */
  uint8_t buf[240];
  memset(buf, 0, sizeof(buf));
  write_u32_le_buf(buf + 0, PRISM_FRAME_COMMIT_MAGIC);
  write_i32_le_buf(buf + 4, PRISM_PROTOCOL_VERSION);
  write_i32_le_buf(buf + 8, 1);
  write_i32_le_buf(buf + 12, PRISM_FRAME_FLAG_HAS_DAMAGE | PRISM_FRAME_FLAG_HAS_OPS);
  write_i32_le_buf(buf + 16, PRISM_CURSOR_ARROW);
  write_i32_le_buf(buf + 20, 1);   /* acq_count = 1 */
  write_i32_le_buf(buf + 24, 1);   /* ret_count = 1 (total = 2, even -> 0 pad) */
  write_i32_le_buf(buf + 28, 192); /* display_len */
  write_i32_le_buf(buf + 32, 240); /* total_bytes */
  write_i32_le_buf(buf + 36, 0);
  write_i32_le_buf(buf + 40, id);  /* acquired[0] */
  write_i32_le_buf(buf + 44, id);  /* retired[0] */

  /* Embedded LCDS at offset 48 */
  uint8_t *df = buf + 48;
  write_u32_le_buf(df + 0, PRISM_LOCUS_WIRE_MAGIC);
  write_i32_le_buf(df + 4, PRISM_LOCUS_WIRE_VERSION);
  write_i32_le_buf(df + 8, 1);   /* damage_count */
  write_i32_le_buf(df + 12, 1);  /* command_count */
  write_i32_le_buf(df + 16, 192);
  write_i32_le_buf(df + 20, 0);
  /* Damage rect at df + 24 */
  write_f64_le_buf(df + 24, 0.0);
  write_f64_le_buf(df + 32, 0.0);
  write_f64_le_buf(df + 40, 100.0);
  write_f64_le_buf(df + 48, 30.0);
  /* DrawTextRun at df + 56 (136 bytes) */
  uint8_t *op = df + 56;
  write_i32_le_buf(op + 0, PRISM_LOCUS_OP_DRAW_TEXT_RUN);
  write_i32_le_buf(op + 4, 136);
  write_i32_le_buf(op + 8, id);  /* shaped_text_id */
  write_i32_le_buf(op + 12, 1);  /* has_baseline = true */
  write_f64_le_buf(op + 16, 12.0);
  write_f64_le_buf(op + 24, 0.0);
  write_f64_le_buf(op + 32, 0.0);
  write_f64_le_buf(op + 40, 80.0);
  write_f64_le_buf(op + 48, 20.0);
  /* color RGBA = (0,0,0,1) at op + 56..87 */
  write_f64_le_buf(op + 80, 1.0);
  /* decoration = 0, has_deco_color = 0, deco_color = (0,0,0,0), thickness = 0.0 */

  prism_frame_commit_view_t view;
  int32_t err_off = 0;
  CHECK_EQ_I32(prism_decode_frame_commit(buf, sizeof(buf), &view, &err_off), PRISM_OK, "n02 frame decoded");

  n02_raster_ctx_t rctx = {&pool, id, 0, -1, &uctx};
  CHECK_EQ_I32(prism_text_pool_apply_commit(&pool, &view, n02_raster_cb, &rctx), PRISM_OK, "n02 apply_commit ok");
  CHECK_EQ_I32(rctx.saw_live_during_raster, 1, "id live during rasterization");
  CHECK_EQ_I32(rctx.destroyed_during_raster, 0, "not destroyed during rasterization");
  CHECK(!prism_text_pool_is_live(&pool, id), "reclaimed after end_in_flight + scene_retire");
  CHECK_EQ_I32(uctx.destroyed_count, 1, "physically destroyed once after commit");
  CHECK_EQ_I32(pool.violation_count, 0, "0 pool violations");
  CHECK(prism_text_pool_deinit(&pool) == 0, "n02 pool deinit clean");
}

/* ---- Test 8: Simultaneous dual business roots on single archive ---- */

static void test_concurrent_dual_business_roots(void) {
  test_host_ctx_t ctx;
  host_ctx_init(&ctx, 1);
  host_ctx_register(&ctx);

  int32_t s_counter = prism_bridge_create_session(PRISM_APP_KIND_COUNTER, 400.0, 300.0, 1.0);
  int32_t s_banner = prism_bridge_create_session(PRISM_APP_KIND_TOGGLE_BANNER, 420.0, 280.0, 1.0);
  CHECK(s_counter >= 1 && s_banner >= 1 && s_counter != s_banner, "two distinct session IDs");
  CHECK_EQ_I32(prism_bridge_active_session_count(), 2, "2 concurrent active sessions");

  CHECK_EQ_I32(prism_bridge_render_frame(s_counter), PRISM_OK, "counter initial render ok");
  CHECK(host_last_drawn_contains_ascii(&ctx, "Count: 0"), "counter drew Count: 0");

  CHECK_EQ_I32(prism_bridge_render_frame(s_banner), PRISM_OK, "banner initial render ok");
  CHECK(host_last_drawn_contains_ascii(&ctx, "Status: Standby"), "banner drew Status: Standby");

  /* Interact with banner while counter stays alive */
  prism_host_event_t ev_b_hover = prism_event_pointer_move(0, 106.0, 92.0, 0);
  CHECK_EQ_I32(prism_bridge_dispatch_event(s_banner, &ev_b_hover), PRISM_OK, "banner hover ok");
  CHECK_EQ_I32(ctx.last_cursor, PRISM_CURSOR_POINTING_HAND, "banner hover PointingHand");

  /* Idle tick on counter still reports Arrow (session state isolated) */
  prism_host_event_t ev_idle = prism_event_idle_tick();
  CHECK_EQ_I32(prism_bridge_dispatch_event(s_counter, &ev_idle), PRISM_OK, "counter idle ok");
  CHECK_EQ_I32(ctx.last_cursor, PRISM_CURSOR_ARROW, "counter cursor independent Arrow");

  CHECK_EQ_I32(prism_bridge_destroy_session(s_counter), PRISM_OK, "destroy counter ok");
  prism_session_diagnostics_t d1;
  CHECK_EQ_I32(prism_bridge_get_diagnostics(s_counter, &d1), PRISM_OK, "counter diag ok");
  CHECK_EQ_I32(d1.is_strictly_clean, 1, "counter strictly clean");
  CHECK_EQ_I32(prism_bridge_active_session_count(), 1, "1 active session left");

  CHECK_EQ_I32(prism_bridge_destroy_session(s_banner), PRISM_OK, "destroy banner ok");
  prism_session_diagnostics_t d2;
  CHECK_EQ_I32(prism_bridge_get_diagnostics(s_banner, &d2), PRISM_OK, "banner diag ok");
  CHECK_EQ_I32(d2.is_strictly_clean, 1, "banner strictly clean");

  CHECK_EQ_I32(prism_bridge_active_session_count(), 0, "0 active sessions");
  CHECK_EQ_I32((int32_t)ctx.pool.active_count, 0, "pool active count == 0");
  CHECK_EQ_I32(ctx.pool.violation_count, 0, "pool violation count == 0");
  CHECK_EQ_I32(ctx.native_objects_live, 0, "native objects live == 0");
  CHECK_EQ_I32(ctx.decode_errors, 0, "0 decode errors");

  prism_bridge_clear_host_vtable();
  host_ctx_deinit(&ctx);
}

int main(void) {
  test_runtime_and_vtable_boundaries();
  test_utf16_embedded_nul_and_emoji_roundtrip();
  test_counter_app_root_full_roundtrip();
  test_toggle_banner_root_and_reentrancy();
  test_c11_frame_commit_and_locus_decoder_adversarial();
  test_text_pool_multi_holder_and_wraparound();
  test_n02_same_frame_acquire_draw_retire();
  test_concurrent_dual_business_roots();

  prism_bridge_rc_stats_t rc = prism_bridge_get_rc_stats();
  if (rc.moonbit_init_calls != 1) {
    fprintf(stderr, "FAIL: moonbit_init_calls=%lld expected 1\n", (long long)rc.moonbit_init_calls);
    g_failures += 1;
  }
  if (rc.bytes_alloc_count != rc.bytes_decref_count || rc.live_bytes_count != 0) {
    fprintf(stderr, "FAIL: moonbit_bytes RC mismatch alloc=%lld decref=%lld live=%lld\n",
            (long long)rc.bytes_alloc_count,
            (long long)rc.bytes_decref_count,
            (long long)rc.live_bytes_count);
    g_failures += 1;
  }
  if (prism_bridge_active_session_count() != 0) {
    fprintf(stderr, "FAIL: active_session_count=%d expected 0\n", prism_bridge_active_session_count());
    g_failures += 1;
  }

  if (g_failures != 0) {
    fprintf(stderr, "C11_ROUNDTRIP_FAILED failures=%d\n", g_failures);
    return 1;
  }
  printf("C11_ROUNDTRIP_PASS tests=8 moonbit_init=%lld bytes_rc=%lld/%lld active_sessions=0\n",
         (long long)rc.moonbit_init_calls,
         (long long)rc.bytes_alloc_count,
         (long long)rc.bytes_decref_count);
  return 0;
}
