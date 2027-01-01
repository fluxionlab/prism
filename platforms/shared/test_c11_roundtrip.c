#include <math.h>
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

#if !defined(_WIN32)
#include <pthread.h>
#endif

#if defined(__APPLE__)
#include <mach/mach.h>
#elif defined(_WIN32)
/* N-02: platforms/shared stays OS-header-free on Win32; declare ABI-exact K32 prototype. */
typedef struct prism_c11_win_pmc_ex {
  uint32_t cb;
  uint32_t page_fault_count;
  size_t peak_working_set_size;
  size_t working_set_size;
  size_t quota_peak_paged_pool_usage;
  size_t quota_paged_pool_usage;
  size_t quota_peak_non_paged_pool_usage;
  size_t quota_non_paged_pool_usage;
  size_t pagefile_usage;
  size_t peak_pagefile_usage;
  size_t private_usage;
} prism_c11_win_pmc_ex_t;
__declspec(dllimport) void *__stdcall GetCurrentProcess(void);
__declspec(dllimport) int __stdcall K32GetProcessMemoryInfo(
    void *process,
    void *ppsmem_counters,
    uint32_t cb);
#endif

#include "prism_a11y_tree.h"
#include "prism_image_pool.h"
#include "prism_menu_tree.h"
#include "prism_native_slot_tree.h"
#include "prism_spine_bridge.h"
#include "prism_text_pool.h"
#include "prism_wire.h"

extern uint64_t prism_window_create_with_platform(
    int32_t app_kind,
    double width,
    double height,
    double scale_factor,
    int32_t platform_tag);

static uint64_t c11_sample_process_rss_bytes(void) {
#if defined(__APPLE__)
  mach_task_basic_info_data_t info;
  mach_msg_type_number_t count = MACH_TASK_BASIC_INFO_COUNT;
  if (task_info(
          mach_task_self(),
          MACH_TASK_BASIC_INFO,
          (task_info_t)&info,
          &count) == KERN_SUCCESS) {
    return (uint64_t)info.resident_size;
  }
  return 0ULL;
#elif defined(__linux__)
  FILE *fp = fopen("/proc/self/status", "r");
  if (fp == NULL) {
    return 0ULL;
  }
  char line[256];
  uint64_t rss_bytes = 0ULL;
  while (fgets(line, (int)sizeof(line), fp) != NULL) {
    if (strncmp(line, "VmRSS:", 6) == 0) {
      const char *p = line + 6;
      while (*p == ' ' || *p == '\t') {
        p++;
      }
      char *endp = NULL;
      unsigned long long kb = strtoull(p, &endp, 10);
      if (endp != p && kb > 0ULL) {
        rss_bytes = (uint64_t)kb * 1024ULL;
      }
      break;
    }
  }
  fclose(fp);
  return rss_bytes;
#elif defined(_WIN32)
  prism_c11_win_pmc_ex_t pmc;
  memset(&pmc, 0, sizeof(pmc));
  pmc.cb = (uint32_t)sizeof(pmc);
  if (K32GetProcessMemoryInfo(GetCurrentProcess(), &pmc, pmc.cb) != 0) {
    return (pmc.working_set_size > 0U)
               ? (uint64_t)pmc.working_set_size
               : (uint64_t)pmc.private_usage;
  }
  return 0ULL;
#else
  return 0ULL;
#endif
}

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
  double line_height;
  double char_w;
  int32_t line_count;
  int32_t chars_per_line;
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
  int32_t chars_per_line = (text_utf16_len > 0) ? text_utf16_len : 1;
  double final_w = raw_w;
  if (params->avail_width_kind == PRISM_AVAIL_DEFINITE &&
      params->avail_width_value > 0.0 &&
      raw_w > params->avail_width_value &&
      params->wrap_mode_tag != PRISM_TEXT_WRAP_NO_WRAP) {
    int32_t cpl = (int32_t)floor(params->avail_width_value / char_w);
    if (cpl < 1) cpl = 1;
    chars_per_line = cpl;
    line_count = (text_utf16_len + cpl - 1) / cpl;
    if (line_count < 1) line_count = 1;
    if (params->max_lines > 0 && line_count > params->max_lines) {
      line_count = params->max_lines;
    }
    final_w = params->avail_width_value;
  }
  obj->line_height = line_height;
  obj->char_w = char_w;
  obj->line_count = line_count;
  obj->chars_per_line = chars_per_line;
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

/* ============================================================================
 * Q-02 Multi-window generational C-ABI, wire protocol, four-party text pool,
 * and Core Goal 3 (all 6 fault/lifecycle scenarios) C11 roundtrip tests
 * ============================================================================ */

typedef struct mw_win_ctx {
  uint64_t expected_handle;
  prism_text_pool_t pool;
  int32_t native_objects_live;
  int32_t measure_calls;
  int32_t release_calls;
  int32_t commit_calls;
  int32_t wrong_handle_callbacks;
  int32_t decode_errors;
  int32_t saw_utf16_probe_string;

  /* Staged candidate & last commit buffer copy (never hold borrowed pointers) */
  int32_t has_staged;
  prism_staged_candidate_t staged;
  uint8_t *last_commit_copy;
  size_t last_commit_len;
  int32_t last_frame_seq;
  int32_t last_flags;
  int32_t last_cursor;
  int32_t last_acq_count;
  int32_t last_ret_count;
  int32_t last_acq_ids[128];
  int32_t last_ret_ids[128];
  int32_t last_damage_count;
  double last_damage_area;
  prism_rect_t last_damage_rects[16];
  int32_t last_drawn_ids[256];
  int32_t last_drawn_count;

  /* Optional image pool & per-frame @locus op decode telemetry (Q-04 M-02.1) */
  prism_image_pool_t *image_pool;
  int32_t last_linear_grad_ops;
  int32_t last_radial_grad_ops;
  int32_t last_path_fill_ops;
  int32_t last_path_stroke_ops;
  int32_t last_clip_path_ops;
  int32_t last_box_shadow_ops;
  int32_t last_image_ops;
  int32_t last_showcase_image_ops;
  int32_t image_pool_verify_hits;
  int32_t image_pool_verify_errors;

  /* Interaction callback telemetry & host clipboard storage (Q-05) */
  int32_t caret_rect_calls;
  int32_t selection_rects_calls;
  int32_t hit_test_calls;
  int32_t clipboard_write_calls;
  int32_t clipboard_read_calls;
  uint16_t *clipboard_utf16;
  int32_t clipboard_utf16_len;
  int32_t has_clipboard_text;

  /* Reentrancy probe toggles */
  int32_t inject_reentrancy_on_measure;
  int32_t inject_reentrancy_on_commit;
  int32_t inject_interaction_reentrancy_on_measure;
  int32_t inject_interaction_reentrancy_on_caret;
  int32_t inject_interaction_reentrancy_on_clipboard;
  int32_t reentrancy_rcs[16];
  int32_t reentrancy_count;
  int32_t interaction_reentrancy_rcs[16];
  int32_t interaction_reentrancy_count;
} mw_win_ctx_t;

static void mw_destroy_native_text(void *ctx_ptr, int32_t id, void *native_obj) {
  (void)id;
  mw_win_ctx_t *ctx = (mw_win_ctx_t *)ctx_ptr;
  test_shaped_obj_t *obj = (test_shaped_obj_t *)native_obj;
  if (obj != NULL) {
    free(obj->utf16);
    free(obj);
    ctx->native_objects_live -= 1;
  }
}

static void mw_win_ctx_init(mw_win_ctx_t *ctx, int32_t start_id) {
  memset(ctx, 0, sizeof(*ctx));
  (void)prism_text_pool_init(&ctx->pool, start_id, mw_destroy_native_text, ctx);
}

static void mw_win_ctx_deinit(mw_win_ctx_t *ctx) {
  if (ctx->has_staged) {
    (void)prism_text_pool_cancel_candidate(&ctx->pool, &ctx->staged);
    ctx->has_staged = 0;
  }
  free(ctx->last_commit_copy);
  ctx->last_commit_copy = NULL;
  ctx->last_commit_len = 0;
  free(ctx->clipboard_utf16);
  ctx->clipboard_utf16 = NULL;
  ctx->clipboard_utf16_len = 0;
  ctx->has_clipboard_text = 0;
  (void)prism_text_pool_deinit(&ctx->pool);
}

static int mw_obj_equals_ascii(const test_shaped_obj_t *obj, const char *ascii) {
  if (obj == NULL || ascii == NULL) {
    return 0;
  }
  size_t len = strlen(ascii);
  if ((size_t)obj->utf16_len != len) {
    return 0;
  }
  for (size_t i = 0; i < len; i++) {
    if (obj->utf16[i] != (uint16_t)(unsigned char)ascii[i]) {
      return 0;
    }
  }
  return 1;
}

static int32_t mw_find_drawn_id_by_ascii(const mw_win_ctx_t *ctx, const char *ascii) {
  for (int32_t i = 0; i < ctx->last_drawn_count; i++) {
    const test_shaped_obj_t *obj =
        (const test_shaped_obj_t *)prism_text_pool_get(&ctx->pool, ctx->last_drawn_ids[i]);
    if (mw_obj_equals_ascii(obj, ascii)) {
      return ctx->last_drawn_ids[i];
    }
  }
  return 0;
}

static int mw_last_retired_contains(const mw_win_ctx_t *ctx, int32_t id) {
  for (int32_t i = 0; i < ctx->last_ret_count && i < 128; i++) {
    if (ctx->last_ret_ids[i] == id) {
      return 1;
    }
  }
  return 0;
}

static int mw_last_acquired_contains(const mw_win_ctx_t *ctx, int32_t id) {
  for (int32_t i = 0; i < ctx->last_acq_count && i < 128; i++) {
    if (ctx->last_acq_ids[i] == id) {
      return 1;
    }
  }
  return 0;
}

extern uint64_t prism_window_create(int32_t, double, double, double);

static void mw_run_reentrancy_probes(mw_win_ctx_t *ctx, uint64_t handle) {
  prism_host_event_t ev = prism_event_idle_tick();
  prism_session_diagnostics_t d;
  prism_frame_stats_t s;
  prism_window_callbacks_t dummy_cbs;
  memset(&dummy_cbs, 0, sizeof(dummy_cbs));
  dummy_cbs.measure_text = NULL;
  uint64_t dummy_h = 0;

  ctx->reentrancy_count = 0;
  ctx->reentrancy_rcs[ctx->reentrancy_count++] = prism_bridge_window_render_frame(handle);
  ctx->reentrancy_rcs[ctx->reentrancy_count++] = prism_bridge_window_dispatch_event(handle, &ev);
  ctx->reentrancy_rcs[ctx->reentrancy_count++] = prism_bridge_window_ack_frame(handle, 0);
  ctx->reentrancy_rcs[ctx->reentrancy_count++] = prism_bridge_window_reject_frame(handle, 0);
  ctx->reentrancy_rcs[ctx->reentrancy_count++] = prism_bridge_window_surface_lost(handle);
  ctx->reentrancy_rcs[ctx->reentrancy_count++] = prism_bridge_window_destroy(handle);
  ctx->reentrancy_rcs[ctx->reentrancy_count++] = prism_bridge_window_get_diagnostics(handle, &d);
  ctx->reentrancy_rcs[ctx->reentrancy_count++] = prism_bridge_window_get_last_stats(handle, &s);
  /* Also test prism_window_create reentrancy directly */
  (void)dummy_h;
  uint64_t created = prism_window_create(PRISM_APP_KIND_COUNTER, 300.0, 200.0, 1.0);
  ctx->reentrancy_rcs[ctx->reentrancy_count++] =
      (created == PRISM_INVALID_WINDOW_HANDLE) ? prism_spine_last_window_error() : PRISM_OK;
}

static void mw_run_interaction_reentrancy_probes(mw_win_ctx_t *ctx, uint64_t handle) {
  prism_interaction_state_t ist;
  prism_ime_rect_result_t rres;
  prism_ime_substring_result_t sres;
  uint16_t u16[8];
  prism_workspace_snapshot_t snap;

  ctx->interaction_reentrancy_count = 0;
  ctx->interaction_reentrancy_rcs[ctx->interaction_reentrancy_count++] =
      prism_bridge_window_set_platform(handle, PRISM_PLATFORM_WINDOWS);
  ctx->interaction_reentrancy_rcs[ctx->interaction_reentrancy_count++] =
      prism_bridge_window_query_interaction_state(handle, &ist);
  ctx->interaction_reentrancy_rcs[ctx->interaction_reentrancy_count++] =
      prism_bridge_window_query_ime_rect_for_range(handle, 0, 1, &rres);
  ctx->interaction_reentrancy_rcs[ctx->interaction_reentrancy_count++] =
      prism_bridge_window_query_ime_substring(handle, 0, 1, &sres, u16, 8);
  ctx->interaction_reentrancy_rcs[ctx->interaction_reentrancy_count++] =
      prism_bridge_window_query_workspace_snapshot(handle, &snap);
}

static int32_t mw_cb_measure_text(
    void *user_data,
    uint64_t window_handle,
    const uint16_t *text_utf16,
    int32_t text_utf16_len,
    const uint16_t *font_family_utf16,
    int32_t font_family_utf16_len,
    const prism_text_measure_params_t *params,
    prism_text_measure_result_t *out_result) {
  (void)font_family_utf16;
  (void)font_family_utf16_len;
  mw_win_ctx_t *ctx = (mw_win_ctx_t *)user_data;
  if (ctx->expected_handle != 0 && window_handle != ctx->expected_handle) {
    ctx->wrong_handle_callbacks += 1;
  }
  ctx->measure_calls += 1;

  if (ctx->inject_reentrancy_on_measure) {
    ctx->inject_reentrancy_on_measure = 0;
    mw_run_reentrancy_probes(ctx, window_handle);
  }
  if (ctx->inject_interaction_reentrancy_on_measure) {
    ctx->inject_interaction_reentrancy_on_measure = 0;
    mw_run_interaction_reentrancy_probes(ctx, window_handle);
  }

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
    mw_destroy_native_text(ctx, 0, obj);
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
  int32_t chars_per_line = (text_utf16_len > 0) ? text_utf16_len : 1;
  double final_w = raw_w;
  if (params->avail_width_kind == PRISM_AVAIL_DEFINITE &&
      params->avail_width_value > 0.0 &&
      raw_w > params->avail_width_value &&
      params->wrap_mode_tag != PRISM_TEXT_WRAP_NO_WRAP) {
    int32_t cpl = (int32_t)floor(params->avail_width_value / char_w);
    if (cpl < 1) cpl = 1;
    chars_per_line = cpl;
    line_count = (text_utf16_len + cpl - 1) / cpl;
    if (line_count < 1) line_count = 1;
    if (params->max_lines > 0 && line_count > params->max_lines) {
      line_count = params->max_lines;
    }
    final_w = params->avail_width_value;
  }
  obj->line_height = line_height;
  obj->char_w = char_w;
  obj->line_count = line_count;
  obj->chars_per_line = chars_per_line;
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

static void mw_cb_release_layout_text(
    void *user_data,
    uint64_t window_handle,
    int32_t shaped_text_id) {
  mw_win_ctx_t *ctx = (mw_win_ctx_t *)user_data;
  if (ctx->expected_handle != 0 && window_handle != ctx->expected_handle) {
    ctx->wrong_handle_callbacks += 1;
  }
  ctx->release_calls += 1;
  (void)prism_text_pool_release_layout(&ctx->pool, shaped_text_id);
}

static void mw_cb_on_frame_commit(
    void *user_data,
    uint64_t window_handle,
    const uint8_t *commit_bytes,
    int32_t commit_len) {
  mw_win_ctx_t *ctx = (mw_win_ctx_t *)user_data;
  if (ctx->expected_handle != 0 && window_handle != ctx->expected_handle) {
    ctx->wrong_handle_callbacks += 1;
  }
  ctx->commit_calls += 1;

  if (ctx->inject_reentrancy_on_commit) {
    ctx->inject_reentrancy_on_commit = 0;
    mw_run_reentrancy_probes(ctx, window_handle);
  }

  if (commit_bytes == NULL || commit_len <= 0) {
    ctx->decode_errors += 1;
    return;
  }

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
    fprintf(stderr, "mw FrameCommit decode error rc=%d offset=%d\n", rc, err_off);
    ctx->decode_errors += 1;
    return;
  }

  ctx->last_frame_seq = view.frame_seq;
  ctx->last_flags = view.flags;
  ctx->last_cursor = view.cursor_kind;
  ctx->last_acq_count = view.scene_acquired_count;
  ctx->last_ret_count = view.scene_retired_count;
  for (int32_t i = 0; i < view.scene_acquired_count && i < 128; i++) {
    ctx->last_acq_ids[i] = prism_frame_commit_acquired_id(&view, i);
  }
  for (int32_t i = 0; i < view.scene_retired_count && i < 128; i++) {
    ctx->last_ret_ids[i] = prism_frame_commit_retired_id(&view, i);
  }
  ctx->last_damage_count = view.damage_count;
  ctx->last_damage_area = 0.0;
  for (int32_t i = 0; i < view.damage_count; i++) {
    prism_rect_t r;
    if (prism_locus_damage_rect(&view, i, &r) == PRISM_OK) {
      ctx->last_damage_area += r.width * r.height;
      if (i < 16) {
        ctx->last_damage_rects[i] = r;
      }
    }
  }

  ctx->last_drawn_count = 0;
  if (!prism_frame_commit_is_noop(&view) && prism_frame_commit_has_ops(&view)) {
    prism_locus_op_cursor_t cur;
    prism_locus_op_cursor_init(&cur, &view);
    prism_locus_op_t op;
    while (prism_locus_next_op(&cur, &op) == 1) {
      if (op.opcode == PRISM_LOCUS_OP_DRAW_TEXT_RUN && op.shaped_text_id > 0) {
        if (ctx->last_drawn_count < 256) {
          ctx->last_drawn_ids[ctx->last_drawn_count++] = op.shaped_text_id;
        }
      }
    }
  }

  /* Stage candidate in four-party pool WITHOUT advancing scene_held yet (D-03) */
  if (ctx->has_staged) {
    (void)prism_text_pool_cancel_candidate(&ctx->pool, &ctx->staged);
    ctx->has_staged = 0;
  }
  int32_t src = prism_text_pool_stage_candidate(&ctx->pool, &view, &ctx->staged);
  if (src != PRISM_OK) {
    ctx->decode_errors += 1;
  } else {
    ctx->has_staged = 1;
  }
}

static prism_window_callbacks_t mw_make_callbacks(mw_win_ctx_t *ctx) {
  prism_window_callbacks_t cbs;
  memset(&cbs, 0, sizeof(cbs));
  cbs.user_data = ctx;
  cbs.measure_text = mw_cb_measure_text;
  cbs.release_layout_text = mw_cb_release_layout_text;
  cbs.on_frame_commit = mw_cb_on_frame_commit;
  return cbs;
}

static int mw_is_high_surrogate(uint16_t u) {
  return u >= 0xD800U && u <= 0xDBFFU;
}

static int mw_is_low_surrogate(uint16_t u) {
  return u >= 0xDC00U && u <= 0xDFFFU;
}

static int32_t mw_snap_utf16_down(const test_shaped_obj_t *obj, int32_t offset) {
  if (obj == NULL || offset <= 0) {
    return 0;
  }
  if (offset >= obj->utf16_len) {
    return obj->utf16_len;
  }
  if (obj->utf16 != NULL &&
      mw_is_low_surrogate(obj->utf16[offset]) &&
      mw_is_high_surrogate(obj->utf16[offset - 1])) {
    return offset - 1;
  }
  return offset;
}

static int32_t mw_snap_utf16_up(const test_shaped_obj_t *obj, int32_t offset) {
  if (obj == NULL || offset <= 0) {
    return 0;
  }
  if (offset >= obj->utf16_len) {
    return obj->utf16_len;
  }
  if (obj->utf16 != NULL &&
      mw_is_low_surrogate(obj->utf16[offset]) &&
      mw_is_high_surrogate(obj->utf16[offset - 1])) {
    return offset + 1;
  }
  return offset;
}

static int32_t mw_cb_caret_rect(
    void *user_data,
    uint64_t window_handle,
    int32_t shaped_text_id,
    int32_t utf16_offset,
    int32_t *out_valid,
    prism_rect_t *out_rect) {
  mw_win_ctx_t *ctx = (mw_win_ctx_t *)user_data;
  if (ctx->expected_handle != 0 && window_handle != ctx->expected_handle) {
    ctx->wrong_handle_callbacks += 1;
  }
  ctx->caret_rect_calls += 1;
  if (ctx->inject_interaction_reentrancy_on_caret) {
    ctx->inject_interaction_reentrancy_on_caret = 0;
    mw_run_interaction_reentrancy_probes(ctx, window_handle);
  }
  const test_shaped_obj_t *obj =
      (const test_shaped_obj_t *)prism_text_pool_get(&ctx->pool, shaped_text_id);
  if (obj == NULL) {
    *out_valid = 0;
    return PRISM_OK;
  }
  int32_t off = mw_snap_utf16_down(obj, utf16_offset);
  int32_t cpl = (obj->chars_per_line < 1) ? 1 : obj->chars_per_line;
  int32_t line_idx = 0;
  if (obj->line_count > 1) {
    line_idx = off / cpl;
    if (line_idx >= obj->line_count) {
      line_idx = obj->line_count - 1;
    }
  }
  int32_t col = off - line_idx * cpl;
  out_rect->x = (double)col * obj->char_w;
  out_rect->y = (double)line_idx * obj->line_height;
  out_rect->width = 2.0;
  out_rect->height = obj->line_height;
  *out_valid = 1;
  return PRISM_OK;
}

static int32_t mw_cb_selection_rects(
    void *user_data,
    uint64_t window_handle,
    int32_t shaped_text_id,
    int32_t start_utf16,
    int32_t end_utf16,
    prism_rect_t *out_rects,
    int32_t max_rects,
    int32_t *out_count) {
  mw_win_ctx_t *ctx = (mw_win_ctx_t *)user_data;
  if (ctx->expected_handle != 0 && window_handle != ctx->expected_handle) {
    ctx->wrong_handle_callbacks += 1;
  }
  ctx->selection_rects_calls += 1;
  const test_shaped_obj_t *obj =
      (const test_shaped_obj_t *)prism_text_pool_get(&ctx->pool, shaped_text_id);
  if (obj == NULL) {
    *out_count = 0;
    return PRISM_OK;
  }
  int32_t lo = (start_utf16 <= end_utf16) ? start_utf16 : end_utf16;
  int32_t hi = (start_utf16 <= end_utf16) ? end_utf16 : start_utf16;
  int32_t s = mw_snap_utf16_down(obj, lo);
  int32_t e = mw_snap_utf16_up(obj, hi);
  if (e <= s) {
    *out_count = 0;
    return PRISM_OK;
  }
  int32_t cpl = (obj->chars_per_line < 1) ? 1 : obj->chars_per_line;
  if (obj->line_count <= 1) {
    if (max_rects < 1) {
      *out_count = 1;
      return PRISM_ERR_BUFFER_TOO_SMALL;
    }
    out_rects[0].x = (double)s * obj->char_w;
    out_rects[0].y = 0.0;
    out_rects[0].width = (double)(e - s) * obj->char_w;
    out_rects[0].height = obj->line_height;
    *out_count = 1;
    return PRISM_OK;
  }
  int32_t count = 0;
  for (int32_t line = 0; line < obj->line_count; line++) {
    int32_t line_s = line * cpl;
    int32_t line_e = (line + 1 == obj->line_count) ? obj->utf16_len : ((line + 1) * cpl);
    int32_t seg_s = (s > line_s) ? s : line_s;
    int32_t seg_e = (e < line_e) ? e : line_e;
    if (seg_e > seg_s) {
      if (count < max_rects) {
        out_rects[count].x = (double)(seg_s - line_s) * obj->char_w;
        out_rects[count].y = (double)line * obj->line_height;
        out_rects[count].width = (double)(seg_e - seg_s) * obj->char_w;
        out_rects[count].height = obj->line_height;
      }
      count += 1;
    }
  }
  *out_count = count;
  return (count > max_rects) ? PRISM_ERR_BUFFER_TOO_SMALL : PRISM_OK;
}

static int32_t mw_cb_hit_test_point(
    void *user_data,
    uint64_t window_handle,
    int32_t shaped_text_id,
    double local_x,
    double local_y,
    int32_t *out_valid,
    prism_text_hit_result_t *out_hit) {
  mw_win_ctx_t *ctx = (mw_win_ctx_t *)user_data;
  if (ctx->expected_handle != 0 && window_handle != ctx->expected_handle) {
    ctx->wrong_handle_callbacks += 1;
  }
  ctx->hit_test_calls += 1;
  const test_shaped_obj_t *obj =
      (const test_shaped_obj_t *)prism_text_pool_get(&ctx->pool, shaped_text_id);
  if (obj == NULL) {
    *out_valid = 0;
    return PRISM_OK;
  }
  int32_t line_idx = 0;
  if (obj->line_count > 1 && obj->line_height > 0.0) {
    int32_t raw = (int32_t)floor(local_y / obj->line_height);
    if (raw < 0) {
      line_idx = 0;
    } else if (raw >= obj->line_count) {
      line_idx = obj->line_count - 1;
    } else {
      line_idx = raw;
    }
  }
  int32_t cpl = (obj->chars_per_line < 1) ? 1 : obj->chars_per_line;
  int32_t line_start = line_idx * cpl;
  int32_t line_end = (line_idx + 1 >= obj->line_count)
      ? obj->utf16_len
      : ((line_idx + 1) * cpl > obj->utf16_len ? obj->utf16_len : (line_idx + 1) * cpl);
  double col_f = (local_x <= 0.0 || obj->char_w <= 0.0) ? 0.0 : (local_x / obj->char_w);
  int32_t col_idx = (int32_t)floor(col_f + 0.5);
  int32_t raw_off = line_start + col_idx;
  if (raw_off < line_start) raw_off = line_start;
  if (raw_off > line_end) raw_off = line_end;
  int32_t snapped = mw_snap_utf16_down(obj, raw_off);
  out_hit->utf16_offset = snapped;
  out_hit->affinity = ((col_f - floor(col_f)) >= 0.5)
      ? PRISM_TEXT_AFFINITY_TRAILING
      : PRISM_TEXT_AFFINITY_LEADING;
  out_hit->line_index = line_idx;
  out_hit->reserved = 0;
  *out_valid = 1;
  return PRISM_OK;
}

static int32_t mw_cb_clipboard_write_utf16(
    void *user_data,
    uint64_t window_handle,
    const uint16_t *text_utf16,
    int32_t text_utf16_len) {
  mw_win_ctx_t *ctx = (mw_win_ctx_t *)user_data;
  if (ctx->expected_handle != 0 && window_handle != ctx->expected_handle) {
    ctx->wrong_handle_callbacks += 1;
  }
  ctx->clipboard_write_calls += 1;
  if (ctx->inject_interaction_reentrancy_on_clipboard) {
    ctx->inject_interaction_reentrancy_on_clipboard = 0;
    mw_run_interaction_reentrancy_probes(ctx, window_handle);
  }
  free(ctx->clipboard_utf16);
  ctx->clipboard_utf16 = NULL;
  ctx->clipboard_utf16_len = 0;
  ctx->has_clipboard_text = 1;
  if (text_utf16_len > 0 && text_utf16 != NULL) {
    ctx->clipboard_utf16 = (uint16_t *)malloc((size_t)text_utf16_len * sizeof(uint16_t));
    if (ctx->clipboard_utf16 == NULL) {
      return PRISM_ERR_OUT_OF_MEMORY;
    }
    memcpy(ctx->clipboard_utf16, text_utf16, (size_t)text_utf16_len * sizeof(uint16_t));
    ctx->clipboard_utf16_len = text_utf16_len;
  }
  return PRISM_OK;
}

static int32_t mw_cb_clipboard_read_utf16(
    void *user_data,
    uint64_t window_handle,
    uint16_t *out_utf16,
    int32_t out_cap,
    int32_t *out_len) {
  mw_win_ctx_t *ctx = (mw_win_ctx_t *)user_data;
  if (ctx->expected_handle != 0 && window_handle != ctx->expected_handle) {
    ctx->wrong_handle_callbacks += 1;
  }
  ctx->clipboard_read_calls += 1;
  if (!ctx->has_clipboard_text) {
    *out_len = 0;
    return PRISM_ERR_NOT_AVAILABLE;
  }
  *out_len = ctx->clipboard_utf16_len;
  if (ctx->clipboard_utf16_len == 0) {
    return PRISM_OK;
  }
  if (out_utf16 == NULL || out_cap < ctx->clipboard_utf16_len) {
    return PRISM_ERR_BUFFER_TOO_SMALL;
  }
  memcpy(
      out_utf16,
      ctx->clipboard_utf16,
      (size_t)ctx->clipboard_utf16_len * sizeof(uint16_t));
  return PRISM_OK;
}

static prism_window_interaction_callbacks_t mw_make_interaction_callbacks(mw_win_ctx_t *ctx) {
  prism_window_interaction_callbacks_t icbs;
  memset(&icbs, 0, sizeof(icbs));
  icbs.user_data = ctx;
  icbs.caret_rect = mw_cb_caret_rect;
  icbs.selection_rects = mw_cb_selection_rects;
  icbs.hit_test_point = mw_cb_hit_test_point;
  icbs.clipboard_write_utf16 = mw_cb_clipboard_write_utf16;
  icbs.clipboard_read_utf16 = mw_cb_clipboard_read_utf16;
  return icbs;
}

static int32_t mw_raster_verify_live(
    void *rasterize_ctx,
    const prism_frame_commit_view_t *commit) {
  mw_win_ctx_t *ctx = (mw_win_ctx_t *)rasterize_ctx;
  ctx->last_linear_grad_ops = 0;
  ctx->last_radial_grad_ops = 0;
  ctx->last_path_fill_ops = 0;
  ctx->last_path_stroke_ops = 0;
  ctx->last_clip_path_ops = 0;
  ctx->last_box_shadow_ops = 0;
  ctx->last_image_ops = 0;
  ctx->last_showcase_image_ops = 0;
  if (!prism_frame_commit_is_noop(commit) && prism_frame_commit_has_ops(commit)) {
    prism_locus_op_cursor_t cur;
    prism_locus_op_cursor_init(&cur, commit);
    prism_locus_op_t op;
    while (prism_locus_next_op(&cur, &op) == 1) {
      if (op.opcode == PRISM_LOCUS_OP_DRAW_TEXT_RUN && op.shaped_text_id > 0) {
        prism_text_holder_counts_t hc;
        if (!prism_text_pool_get_holders(&ctx->pool, op.shaped_text_id, &hc) ||
            hc.gpu_in_flight < 1) {
          return PRISM_ERR_POOL_VIOLATION;
        }
      } else if (op.opcode == PRISM_LOCUS_OP_DRAW_RECT_FILL ||
                 op.opcode == PRISM_LOCUS_OP_DRAW_ROUNDED_RECT_FILL ||
                 op.opcode == PRISM_LOCUS_OP_DRAW_RECT_STROKE ||
                 op.opcode == PRISM_LOCUS_OP_DRAW_ROUNDED_RECT_STROKE) {
        if (op.paint_kind == PRISM_PAINT_LINEAR_GRADIENT) {
          ctx->last_linear_grad_ops += 1;
        } else if (op.paint_kind == PRISM_PAINT_RADIAL_GRADIENT) {
          ctx->last_radial_grad_ops += 1;
        }
      } else if (op.opcode == PRISM_LOCUS_OP_DRAW_PATH_FILL) {
        ctx->last_path_fill_ops += 1;
        if (op.paint_kind == PRISM_PAINT_LINEAR_GRADIENT) {
          ctx->last_linear_grad_ops += 1;
        } else if (op.paint_kind == PRISM_PAINT_RADIAL_GRADIENT) {
          ctx->last_radial_grad_ops += 1;
        }
      } else if (op.opcode == PRISM_LOCUS_OP_DRAW_PATH_STROKE) {
        ctx->last_path_stroke_ops += 1;
        if (op.paint_kind == PRISM_PAINT_LINEAR_GRADIENT) {
          ctx->last_linear_grad_ops += 1;
        } else if (op.paint_kind == PRISM_PAINT_RADIAL_GRADIENT) {
          ctx->last_radial_grad_ops += 1;
        }
      } else if (op.opcode == PRISM_LOCUS_OP_PUSH_CLIP_PATH) {
        ctx->last_clip_path_ops += 1;
      } else if (op.opcode == PRISM_LOCUS_OP_DRAW_BOX_SHADOW) {
        ctx->last_box_shadow_ops += 1;
      } else if (op.opcode == PRISM_LOCUS_OP_DRAW_IMAGE) {
        ctx->last_image_ops += 1;
        if (op.image_id == 1001) {
          ctx->last_showcase_image_ops += 1;
          if (ctx->image_pool != NULL) {
            const prism_image_view_t *iv = prism_image_pool_get(ctx->image_pool, op.image_id);
            if (iv != NULL && iv->width == 16 && iv->height == 16 &&
                iv->rgba8_pixels != NULL && iv->native_handle != NULL) {
              ctx->image_pool_verify_hits += 1;
            } else {
              ctx->image_pool_verify_errors += 1;
            }
          }
        }
      }
    }
  }
  return PRISM_OK;
}

static int32_t mw_commit_and_ack(
    uint64_t handle,
    mw_win_ctx_t *ctx,
    prism_gpu_flight_ticket_t *async_ticket_opt) {
  if (!ctx->has_staged || ctx->last_commit_copy == NULL) {
    return PRISM_ERR_NO_PENDING_COMMIT;
  }
  prism_frame_commit_view_t view;
  int32_t err_off = 0;
  int32_t drc = prism_decode_frame_commit(
      ctx->last_commit_copy, ctx->last_commit_len, &view, &err_off);
  if (drc != PRISM_OK) {
    return drc;
  }
  int32_t frame_seq = ctx->staged.frame_seq;
  int32_t crc = prism_text_pool_commit_candidate_async(
      &ctx->pool, &ctx->staged, &view, mw_raster_verify_live, ctx, async_ticket_opt);
  ctx->has_staged = 0;
  if (crc != PRISM_OK) {
    return crc;
  }
  return prism_bridge_window_ack_frame(handle, frame_seq);
}

static int32_t mw_apply_teardown_staged(mw_win_ctx_t *ctx) {
  if (!ctx->has_staged) {
    return PRISM_OK;
  }
  int32_t crc = prism_text_pool_commit_candidate_sync(&ctx->pool, &ctx->staged, NULL, NULL, NULL);
  ctx->has_staged = 0;
  return crc;
}

static int32_t mw_reject_staged(uint64_t handle, mw_win_ctx_t *ctx) {
  if (!ctx->has_staged) {
    return PRISM_ERR_NO_PENDING_COMMIT;
  }
  int32_t frame_seq = ctx->staged.frame_seq;
  int32_t crc = prism_text_pool_cancel_candidate(&ctx->pool, &ctx->staged);
  ctx->has_staged = 0;
  if (crc != PRISM_OK) {
    return crc;
  }
  return prism_bridge_window_reject_frame(handle, frame_seq);
}

/* ---- Test 9: EVENT_TAG_SURFACE_LOST (10) & EVENT_TAG_PROBE_STEP (11) codec ---- */

static void test_wire_surface_lost_and_probe_step_codec(void) {
  uint8_t buf[PRISM_HOST_EVENT_BYTES];
  prism_host_event_t decoded;
  int32_t err_off = -1;

  /* 1. SURFACE_LOST positive encode/decode */
  prism_host_event_t ev_sl = prism_event_surface_lost();
  CHECK_EQ_I32(prism_encode_host_event(&ev_sl, buf), PRISM_OK, "encode SURFACE_LOST ok");
  CHECK_EQ_I32(prism_decode_host_event(buf, sizeof(buf), &decoded, &err_off), PRISM_OK, "decode SURFACE_LOST ok");
  CHECK_EQ_I32(decoded.tag, PRISM_EVENT_TAG_SURFACE_LOST, "decoded tag == 10");

  /* 2. SURFACE_LOST non-zero padding rejected at every payload/padding offset */
  const int32_t sl_pad_offsets[] = {16, 20, 24, 28, 32, 40, 48};
  for (size_t i = 0; i < sizeof(sl_pad_offsets) / sizeof(sl_pad_offsets[0]); i++) {
    uint8_t bad[PRISM_HOST_EVENT_BYTES];
    memcpy(bad, buf, sizeof(bad));
    bad[sl_pad_offsets[i]] = 1;
    err_off = -1;
    CHECK_EQ_I32(
        prism_decode_host_event(bad, sizeof(bad), &decoded, &err_off),
        PRISM_ERR_NON_ZERO_PADDING,
        "SURFACE_LOST non-zero padding rejected in C11");
    CHECK_EQ_I32(err_off, sl_pad_offsets[i], "SURFACE_LOST padding err_off matches");
  }

  /* 3. PROBE_STEP valid 1..5 encode/decode */
  for (int32_t step = PRISM_PROBE_STEP_MIN; step <= PRISM_PROBE_STEP_MAX; step++) {
    prism_host_event_t ev_ps = prism_event_probe_step(step);
    CHECK_EQ_I32(prism_encode_host_event(&ev_ps, buf), PRISM_OK, "encode PROBE_STEP valid");
    CHECK_EQ_I32(prism_decode_host_event(buf, sizeof(buf), &decoded, &err_off), PRISM_OK, "decode PROBE_STEP valid");
    CHECK_EQ_I32(decoded.tag, PRISM_EVENT_TAG_PROBE_STEP, "decoded tag == 11");
    CHECK_EQ_I32(decoded.pointer_id, step, "decoded probe step matches");
  }

  /* 4. PROBE_STEP out-of-range (0, -1, 6) rejected by encoder & decoder */
  const int32_t bad_steps[] = {0, -1, 6, 99};
  for (size_t i = 0; i < sizeof(bad_steps) / sizeof(bad_steps[0]); i++) {
    prism_host_event_t ev_bad = prism_event_probe_step(bad_steps[i]);
    CHECK_EQ_I32(prism_encode_host_event(&ev_bad, buf), PRISM_ERR_INVALID_VALUE, "encode out-of-range probe step rejected");

    prism_host_event_t ev_ok = prism_event_probe_step(1);
    CHECK_EQ_I32(prism_encode_host_event(&ev_ok, buf), PRISM_OK, "encode base probe step");
    write_i32_le_buf(buf + 16, bad_steps[i]);
    err_off = -1;
    CHECK_EQ_I32(prism_decode_host_event(buf, sizeof(buf), &decoded, &err_off), PRISM_ERR_INVALID_VALUE, "decode out-of-range probe step rejected");
    CHECK_EQ_I32(err_off, 16, "out-of-range probe step err_off == 16");
  }

  /* 5. PROBE_STEP non-zero padding rejected at offsets 20, 24, 28, 32, 40, 48 */
  const int32_t ps_pad_offsets[] = {20, 24, 28, 32, 40, 48};
  prism_host_event_t ev_ps1 = prism_event_probe_step(2);
  CHECK_EQ_I32(prism_encode_host_event(&ev_ps1, buf), PRISM_OK, "encode probe step 2");
  for (size_t i = 0; i < sizeof(ps_pad_offsets) / sizeof(ps_pad_offsets[0]); i++) {
    uint8_t bad[PRISM_HOST_EVENT_BYTES];
    memcpy(bad, buf, sizeof(bad));
    bad[ps_pad_offsets[i]] = 0x55;
    err_off = -1;
    CHECK_EQ_I32(
        prism_decode_host_event(bad, sizeof(bad), &decoded, &err_off),
        PRISM_ERR_NON_ZERO_PADDING,
        "PROBE_STEP non-zero padding rejected");
    CHECK_EQ_I32(err_off, ps_pad_offsets[i], "PROBE_STEP padding err_off matches");
  }

  /* 6. Cross-#borrow MoonBit decoder parity for malformed SURFACE_LOST / PROBE_STEP / truncated bytes */
  mw_win_ctx_t wctx;
  mw_win_ctx_init(&wctx, 1);
  prism_window_callbacks_t cbs = mw_make_callbacks(&wctx);
  uint64_t wh = 0;
  CHECK_EQ_I32(
      prism_bridge_window_create(PRISM_APP_KIND_LIFECYCLE_PROBE, 400.0, 300.0, 1.0, &cbs, &wh),
      PRISM_OK,
      "create lifecycle probe window for wire negative test");
  wctx.expected_handle = wh;

  prism_bridge_rc_stats_t rc_before = prism_bridge_get_rc_stats();

  /* Non-zero padding in SURFACE_LOST across #borrow */
  CHECK_EQ_I32(prism_encode_host_event(&ev_sl, buf), PRISM_OK, "encode SURFACE_LOST");
  buf[32] = 1;
  CHECK_EQ_I32(
      prism_bridge_window_dispatch_raw_event_bytes(wh, buf, sizeof(buf)),
      PRISM_ERR_NON_ZERO_PADDING,
      "MoonBit rejects non-zero padding SURFACE_LOST");

  /* Out-of-range PROBE_STEP(6) and (0) across #borrow */
  CHECK_EQ_I32(prism_encode_host_event(&ev_ps1, buf), PRISM_OK, "encode PROBE_STEP");
  write_i32_le_buf(buf + 16, 6);
  CHECK_EQ_I32(
      prism_bridge_window_dispatch_raw_event_bytes(wh, buf, sizeof(buf)),
      PRISM_ERR_INVALID_VALUE,
      "MoonBit rejects PROBE_STEP(6)");
  write_i32_le_buf(buf + 16, 0);
  CHECK_EQ_I32(
      prism_bridge_window_dispatch_raw_event_bytes(wh, buf, sizeof(buf)),
      PRISM_ERR_INVALID_VALUE,
      "MoonBit rejects PROBE_STEP(0)");

  /* Non-zero padding in PROBE_STEP across #borrow */
  write_i32_le_buf(buf + 16, 1);
  buf[24] = 7;
  CHECK_EQ_I32(
      prism_bridge_window_dispatch_raw_event_bytes(wh, buf, sizeof(buf)),
      PRISM_ERR_NON_ZERO_PADDING,
      "MoonBit rejects non-zero padding PROBE_STEP");

  /* Truncated (12 bytes) & unaligned (57 bytes) across #borrow */
  uint8_t unaligned[57];
  memset(unaligned, 0, sizeof(unaligned));
  memcpy(unaligned, buf, sizeof(buf));
  CHECK_EQ_I32(
      prism_bridge_window_dispatch_raw_event_bytes(wh, buf, 12),
      PRISM_ERR_TRUNCATED_HEADER,
      "MoonBit rejects truncated header");
  CHECK_EQ_I32(
      prism_bridge_window_dispatch_raw_event_bytes(wh, unaligned, sizeof(unaligned)),
      PRISM_ERR_UNALIGNED_LENGTH,
      "MoonBit rejects unaligned length");

  prism_bridge_rc_stats_t rc_after = prism_bridge_get_rc_stats();
  CHECK_EQ_I32((int32_t)(rc_after.bytes_alloc_count - rc_before.bytes_alloc_count), 6, "6 raw dispatches allocated");
  CHECK_EQ_I32((int32_t)(rc_after.bytes_decref_count - rc_before.bytes_decref_count), 6, "6 raw dispatches decref'd");
  CHECK_EQ_I32((int32_t)rc_after.live_bytes_count, 0, "0 live bytes after malformed dispatches");

  CHECK_EQ_I32(prism_bridge_window_destroy(wh), PRISM_OK, "destroy wire test window");
  CHECK_EQ_I32(mw_apply_teardown_staged(&wctx), PRISM_OK, "apply teardown");
  CHECK_EQ_I32(prism_bridge_window_active_count(), 0, "0 active windows");
  CHECK_EQ_I32(prism_bridge_runtime_is_clean(), 1, "runtime clean");
  mw_win_ctx_deinit(&wctx);
}

/* ---- Test 10: Concurrent multi-window isolation, DPI seam check, reentrancy & ABA stale handles ---- */

static prism_transform2d_t t2d_mul(prism_transform2d_t lhs, prism_transform2d_t rhs) {
  prism_transform2d_t out;
  out.a = lhs.a * rhs.a + lhs.c * rhs.b;
  out.b = lhs.b * rhs.a + lhs.d * rhs.b;
  out.c = lhs.a * rhs.c + lhs.c * rhs.d;
  out.d = lhs.b * rhs.c + lhs.d * rhs.d;
  out.e = lhs.a * rhs.e + lhs.c * rhs.f + lhs.e;
  out.f = lhs.b * rhs.e + lhs.d * rhs.f + lhs.f;
  return out;
}

static int verify_dpi_seam_zero_gap_in_commit(const mw_win_ctx_t *ctx, double scale) {
  if (ctx->last_commit_copy == NULL || ctx->last_commit_len == 0) {
    return 0;
  }
  prism_frame_commit_view_t view;
  int32_t err_off = 0;
  if (prism_decode_frame_commit(ctx->last_commit_copy, ctx->last_commit_len, &view, &err_off) != PRISM_OK) {
    return 0;
  }
  prism_transform2d_t stack[32];
  int32_t sp = 0;
  stack[0].a = 1.0; stack[0].b = 0.0;
  stack[0].c = 0.0; stack[0].d = 1.0;
  stack[0].e = 0.0; stack[0].f = 0.0;

  int found_red = 0;
  int found_blue = 0;
  prism_rect_t red_rect;
  prism_rect_t blue_rect;
  memset(&red_rect, 0, sizeof(red_rect));
  memset(&blue_rect, 0, sizeof(blue_rect));

  prism_locus_op_cursor_t cur;
  prism_locus_op_cursor_init(&cur, &view);
  prism_locus_op_t op;
  while (prism_locus_next_op(&cur, &op) == 1) {
    if (op.opcode == PRISM_LOCUS_OP_PUSH_TRANSFORM) {
      if (sp + 1 < 32) {
        stack[sp + 1] = t2d_mul(stack[sp], op.transform);
        sp += 1;
      }
    } else if (op.opcode == PRISM_LOCUS_OP_POP_TRANSFORM) {
      if (sp > 0) {
        sp -= 1;
      }
    } else if (op.opcode == PRISM_LOCUS_OP_DRAW_RECT_FILL && op.paint_kind == PRISM_PAINT_SOLID) {
      prism_transform2d_t t = stack[sp];
      prism_rect_t world;
      world.x = t.a * op.rect.x + t.c * op.rect.y + t.e;
      world.y = t.b * op.rect.x + t.d * op.rect.y + t.f;
      world.width = fabs(t.a * op.rect.width);
      world.height = fabs(t.d * op.rect.height);
      /* Red box (#DC2626 -> r~0.86, g~0.15, b~0.15) & Blue box (#2563EB -> r~0.145, g~0.388, b~0.922) */
      if (op.color.r > 0.7 && op.color.b < 0.3) {
        red_rect = world;
        found_red = 1;
      } else if (op.color.b > 0.7 && op.color.r < 0.3) {
        blue_rect = world;
        found_blue = 1;
      }
    }
  }
  if (!found_red || !found_blue) {
    return 0;
  }
  double red_right_phys = (red_rect.x + red_rect.width) * scale;
  double blue_left_phys = blue_rect.x * scale;
  double gap_phys = fabs(blue_left_phys - red_right_phys);
  double red_right_frac = fabs(red_right_phys - floor(red_right_phys + 0.5));
  double blue_left_frac = fabs(blue_left_phys - floor(blue_left_phys + 0.5));
  return (gap_phys < 1e-6) && (red_right_frac < 1e-6) && (blue_left_frac < 1e-6);
}

static void test_multiwindow_concurrent_isolation_and_aba_stale_handles(void) {
  prism_bridge_window_router_reset_stats();

  mw_win_ctx_t w1_ctx;
  mw_win_ctx_t w2_ctx;
  mw_win_ctx_t w3_ctx;
  mw_win_ctx_init(&w1_ctx, 1);
  mw_win_ctx_init(&w2_ctx, 100);
  mw_win_ctx_init(&w3_ctx, 200);

  prism_window_callbacks_t cbs1 = mw_make_callbacks(&w1_ctx);
  prism_window_callbacks_t cbs2 = mw_make_callbacks(&w2_ctx);
  prism_window_callbacks_t cbs3 = mw_make_callbacks(&w3_ctx);

  /* Invalid create args & v2 vtable validation must fail cleanly */
  prism_window_host_vtable_t bad_vt;
  memset(&bad_vt, 0, sizeof(bad_vt));
  CHECK_EQ_I32(prism_spine_set_window_vtable(NULL), PRISM_ERR_INVALID_ARG, "NULL v2 vtable rejected");
  bad_vt.abi_version = 999U;
  bad_vt.struct_size = (uint32_t)sizeof(bad_vt);
  CHECK_EQ_I32(prism_spine_set_window_vtable(&bad_vt), PRISM_ERR_UNSUPPORTED_VERSION, "bad v2 abi_version rejected");
  bad_vt.abi_version = PRISM_WINDOW_ABI_VERSION;
  bad_vt.struct_size = 4U;
  CHECK_EQ_I32(prism_spine_set_window_vtable(&bad_vt), PRISM_ERR_UNSUPPORTED_VERSION, "bad v2 struct_size rejected");
  bad_vt.struct_size = (uint32_t)sizeof(bad_vt);
  CHECK_EQ_I32(prism_spine_set_window_vtable(&bad_vt), PRISM_ERR_INVALID_ARG, "NULL v2 callbacks rejected");
  CHECK_EQ_I32(prism_bridge_window_router_init(), PRISM_OK, "re-init window router ok");

  uint64_t bad_h = 0;
  CHECK_EQ_I32(prism_bridge_window_create(99, 400.0, 300.0, 1.0, &cbs1, &bad_h), PRISM_ERR_INVALID_ARG, "invalid app_kind rejected");
  CHECK_EQ_I32(prism_bridge_window_create(PRISM_APP_KIND_COUNTER, -10.0, 300.0, 1.0, &cbs1, &bad_h), PRISM_ERR_INVALID_ARG, "negative width rejected");
  CHECK_EQ_I32(prism_bridge_window_create(PRISM_APP_KIND_COUNTER, 400.0, 300.0, 0.0, &cbs1, &bad_h), PRISM_ERR_INVALID_ARG, "zero scale rejected");
  CHECK_EQ_I32(prism_bridge_window_active_count(), 0, "0 active windows after invalid creates");

  /* Open W1 (Counter, 1.0x) and W2 (DPI Seam, 2.0x) concurrently on shared DesktopRuntime */
  uint64_t w1 = 0;
  uint64_t w2 = 0;
  CHECK_EQ_I32(prism_bridge_window_create(PRISM_APP_KIND_COUNTER, 400.0, 300.0, 1.0, &cbs1, &w1), PRISM_OK, "create w1");
  CHECK_EQ_I32(prism_bridge_window_create(PRISM_APP_KIND_DPI_SEAM_TEST, 520.0, 360.0, 2.0, &cbs2, &w2), PRISM_OK, "create w2");
  CHECK(prism_window_handle_is_valid(w1) && prism_window_handle_is_valid(w2) && w1 != w2, "distinct valid handles");
  int32_t w1_id = prism_window_handle_id(w1);
  int32_t w1_gen = prism_window_handle_generation(w1);
  int32_t w2_id = prism_window_handle_id(w2);
  int32_t w2_gen = prism_window_handle_generation(w2);
  CHECK(w1_id >= 1 && w1_gen >= 1 && w2_id >= 1 && w2_gen >= 1 && w1_id != w2_id, "distinct slot IDs and positive generations");
  w1_ctx.expected_handle = w1;
  w2_ctx.expected_handle = w2;

  CHECK_EQ_I32(prism_bridge_window_active_count(), 2, "2 active concurrent windows");
  CHECK_EQ_I32(prism_bridge_runtime_is_clean(), 0, "shared runtime not clean while 2 windows open");

  /* Reentrancy protection during measure_text & on_frame_commit on W1 */
  w1_ctx.inject_reentrancy_on_measure = 1;
  w1_ctx.inject_reentrancy_on_commit = 1;
  CHECK_EQ_I32(prism_bridge_window_render_frame(w1), PRISM_OK, "w1 initial render ok");
  CHECK_EQ_I32(w1_ctx.reentrancy_count, 9, "all 9 reentrancy probes ran inside on_frame_commit");
  for (int32_t i = 0; i < w1_ctx.reentrancy_count; i++) {
    CHECK_EQ_I32(w1_ctx.reentrancy_rcs[i], PRISM_ERR_REENTRANCY, "reentrant prism_window_* returns ERR_REENTRANCY");
  }
  CHECK_EQ_I32(mw_commit_and_ack(w1, &w1_ctx, NULL), PRISM_OK, "w1 initial ack ok");
  CHECK(mw_find_drawn_id_by_ascii(&w1_ctx, "Count: 0") > 0, "w1 drew Count: 0");
  CHECK_EQ_I32(w2_ctx.commit_calls, 0, "w2 untouched during w1 initial render");

  /* Render & ack W2 */
  CHECK_EQ_I32(prism_bridge_window_render_frame(w2), PRISM_OK, "w2 initial render ok");
  CHECK_EQ_I32(mw_commit_and_ack(w2, &w2_ctx, NULL), PRISM_OK, "w2 initial ack ok");
  CHECK(mw_find_drawn_id_by_ascii(&w2_ctx, "Scale: 2 Clicks: 0") > 0, "w2 drew Scale: 2 Clicks: 0");
  CHECK(verify_dpi_seam_zero_gap_in_commit(&w2_ctx, 2.0), "w2 50.5px seam gap == 0 at 2.0x");

  /* Click Increment on W1 -> W2 receives zero callbacks */
  int32_t w2_commits_before = w2_ctx.commit_calls;
  prism_host_event_t ev_w1_down = prism_event_pointer_down(0, 96.0, 76.0, PRISM_MOUSE_BUTTON_LEFT, 1, 0);
  prism_host_event_t ev_w1_up = prism_event_pointer_up(0, 96.0, 76.0, PRISM_MOUSE_BUTTON_LEFT, 1, 0);
  CHECK_EQ_I32(prism_bridge_window_dispatch_event(w1, &ev_w1_down), PRISM_OK, "w1 down");
  CHECK_EQ_I32(mw_commit_and_ack(w1, &w1_ctx, NULL), PRISM_OK, "w1 down ack");
  CHECK_EQ_I32(prism_bridge_window_dispatch_event(w1, &ev_w1_up), PRISM_OK, "w1 up");
  CHECK_EQ_I32(mw_commit_and_ack(w1, &w1_ctx, NULL), PRISM_OK, "w1 up ack");
  CHECK(mw_find_drawn_id_by_ascii(&w1_ctx, "Count: 1") > 0, "w1 incremented to Count: 1");
  CHECK_EQ_I32(w2_ctx.commit_calls, w2_commits_before, "w2 received 0 callbacks from w1 click");

  /* Click Bump on W2 (center 96, 128) & DPI hot-switch 2.0x -> 1.25x -> 1.0x */
  int32_t w1_commits_before = w1_ctx.commit_calls;
  prism_host_event_t ev_w2_down = prism_event_pointer_down(0, 96.0, 128.0, PRISM_MOUSE_BUTTON_LEFT, 1, 0);
  prism_host_event_t ev_w2_up = prism_event_pointer_up(0, 96.0, 128.0, PRISM_MOUSE_BUTTON_LEFT, 1, 0);
  CHECK_EQ_I32(prism_bridge_window_dispatch_event(w2, &ev_w2_down), PRISM_OK, "w2 down");
  CHECK_EQ_I32(mw_commit_and_ack(w2, &w2_ctx, NULL), PRISM_OK, "w2 down ack");
  CHECK_EQ_I32(prism_bridge_window_dispatch_event(w2, &ev_w2_up), PRISM_OK, "w2 up");
  CHECK_EQ_I32(mw_commit_and_ack(w2, &w2_ctx, NULL), PRISM_OK, "w2 up ack");
  CHECK(mw_find_drawn_id_by_ascii(&w2_ctx, "Scale: 2 Clicks: 1") > 0, "w2 incremented to Clicks: 1");
  CHECK_EQ_I32(w1_ctx.commit_calls, w1_commits_before, "w1 received 0 callbacks from w2 click");

  /* DPI switch on W2 to 1.25x -> invalidate_text_measurement fires & seam == 0 */
  prism_host_event_t ev_dpi_125 = prism_event_resize(520.0, 360.0, 1.25);
  CHECK_EQ_I32(prism_bridge_window_dispatch_event(w2, &ev_dpi_125), PRISM_OK, "w2 dpi 1.25x");
  CHECK_EQ_I32(mw_commit_and_ack(w2, &w2_ctx, NULL), PRISM_OK, "w2 dpi 1.25x ack");
  prism_frame_stats_t w2_stats;
  CHECK_EQ_I32(prism_bridge_window_get_last_stats(w2, &w2_stats), PRISM_OK, "w2 dpi stats");
  CHECK(w2_stats.text_measure_calls >= 2, "DPI hot-switch invalidated & remeasured all text nodes");
  CHECK(verify_dpi_seam_zero_gap_in_commit(&w2_ctx, 1.25), "w2 50.5px seam gap == 0 at 1.25x");
  CHECK_EQ_I32(w1_ctx.commit_calls, w1_commits_before, "w1 untouched during w2 DPI switch");

  /* Close W1 while W2 stays alive: verify N-01 distinction (window clean vs runtime clean) */
  CHECK_EQ_I32(prism_bridge_window_destroy(w1), PRISM_OK, "destroy w1");
  CHECK_EQ_I32(mw_apply_teardown_staged(&w1_ctx), PRISM_OK, "apply w1 teardown");
  CHECK_EQ_I32((int32_t)w1_ctx.pool.active_count, 0, "w1 pool drained immediately on close");
  CHECK_EQ_I32(w1_ctx.native_objects_live, 0, "w1 native objects == 0 immediately");
  CHECK_EQ_I32(w1_ctx.pool.violation_count, 0, "w1 pool violations == 0");

  prism_session_diagnostics_t d_w1;
  CHECK_EQ_I32(prism_bridge_window_get_diagnostics(w1, &d_w1), PRISM_OK, "w1 post-destroy diag ok");
  CHECK_EQ_I32(d_w1.disposed, 1, "w1 disposed == 1");
  CHECK_EQ_I32(d_w1.layout_clean, 1, "w1 layout clean");
  CHECK_EQ_I32(d_w1.scene_strictly_clean, 1, "w1 scene strictly clean");
  CHECK_EQ_I32(d_w1.router_strictly_clean, 1, "w1 router strictly clean");
  CHECK_EQ_I32(d_w1.tracked_text_nodes, 0, "w1 tracked_text_nodes == 0");
  CHECK_EQ_I32(d_w1.is_window_strictly_clean, 1, "w1 window-level strictly clean == 1 (N-01)");
  CHECK_EQ_I32(d_w1.delta_clean, 0, "shared delta runtime still has w2 alive");
  CHECK_EQ_I32(d_w1.is_strictly_clean, 0, "runtime-wide is_strictly_clean == 0 while w2 alive");
  CHECK_EQ_I32(prism_bridge_window_active_count(), 1, "1 active window remains");
  CHECK_EQ_I32(prism_bridge_runtime_is_clean(), 0, "runtime not clean while w2 alive");

  /* Open W3 -> reuses W1's slot with generation bumped by 1 (ABA slot reuse) */
  uint64_t w3 = 0;
  CHECK_EQ_I32(prism_bridge_window_create(PRISM_APP_KIND_TOGGLE_BANNER, 420.0, 280.0, 1.5, &cbs3, &w3), PRISM_OK, "create w3");
  CHECK_EQ_I32(prism_window_handle_id(w3), w1_id, "w3 reuses w1 slot id");
  CHECK_EQ_I32(prism_window_handle_generation(w3), w1_gen + 1, "w3 bumped generation == w1_gen + 1 (ABA safe)");
  CHECK(w3 != w1, "w3 != stale w1");
  w3_ctx.expected_handle = w3;

  CHECK_EQ_I32(prism_bridge_window_render_frame(w3), PRISM_OK, "w3 initial render ok");
  CHECK_EQ_I32(mw_commit_and_ack(w3, &w3_ctx, NULL), PRISM_OK, "w3 initial ack ok");
  CHECK(mw_find_drawn_id_by_ascii(&w3_ctx, "Status: Standby") > 0, "w3 drew Status: Standby");

  /* Inject late events/operations to STALE w1 (id=1, gen=1) -> ALL rejected with ERR_STALE_WINDOW */
  int32_t w3_commits_before = w3_ctx.commit_calls;
  int32_t w2_commits_before_stale = w2_ctx.commit_calls;
  prism_host_event_t ev_move = prism_event_pointer_move(0, 50.0, 50.0, 0);
  uint8_t ev_buf[PRISM_HOST_EVENT_BYTES];
  CHECK_EQ_I32(prism_encode_host_event(&ev_move, ev_buf), PRISM_OK, "encode stale move");

  CHECK_EQ_I32(prism_bridge_window_render_frame(w1), PRISM_ERR_STALE_WINDOW, "stale render rejected");
  CHECK_EQ_I32(prism_bridge_window_dispatch_event(w1, &ev_move), PRISM_ERR_STALE_WINDOW, "stale dispatch rejected");
  CHECK_EQ_I32(prism_bridge_window_dispatch_raw_event_bytes(w1, ev_buf, sizeof(ev_buf)), PRISM_ERR_STALE_WINDOW, "stale raw dispatch rejected");
  CHECK_EQ_I32(prism_bridge_window_ack_frame(w1, 0), PRISM_ERR_STALE_WINDOW, "stale ack rejected");
  CHECK_EQ_I32(prism_bridge_window_reject_frame(w1, 0), PRISM_ERR_STALE_WINDOW, "stale reject rejected");
  CHECK_EQ_I32(prism_bridge_window_surface_lost(w1), PRISM_ERR_STALE_WINDOW, "stale surface_lost rejected");
  CHECK_EQ_I32(prism_bridge_window_destroy(w1), PRISM_ERR_STALE_WINDOW, "stale destroy rejected");
  CHECK_EQ_I32(prism_bridge_window_render_frame(PRISM_INVALID_WINDOW_HANDLE), PRISM_ERR_STALE_WINDOW, "zero handle rejected");

  CHECK_EQ_I32(w3_ctx.commit_calls, w3_commits_before, "w3 completely isolated from stale w1 events");
  CHECK_EQ_I32(w2_ctx.commit_calls, w2_commits_before_stale, "w2 completely isolated from stale w1 events");
  prism_window_router_stats_t rstats = prism_bridge_window_get_router_stats();
  CHECK(rstats.stale_handle_rejects >= 8, "router recorded >= 8 stale handle rejections");
  CHECK_EQ_I32((int32_t)rstats.registered_windows, 2, "2 registered windows (w2, w3)");

  /* Close W2 via HostEvent::Close and W3 via destroy */
  prism_host_event_t ev_close = prism_event_close();
  CHECK_EQ_I32(prism_bridge_window_dispatch_event(w2, &ev_close), PRISM_OK, "close w2 via HostEvent::Close");
  CHECK_EQ_I32(mw_apply_teardown_staged(&w2_ctx), PRISM_OK, "apply w2 teardown");
  CHECK_EQ_I32(prism_bridge_window_active_count(), 1, "1 window left after w2 Close");

  CHECK_EQ_I32(prism_bridge_window_destroy(w3), PRISM_OK, "destroy w3");
  CHECK_EQ_I32(mw_apply_teardown_staged(&w3_ctx), PRISM_OK, "apply w3 teardown");

  /* All windows closed -> shared runtime strictly clean! */
  CHECK_EQ_I32(prism_bridge_window_active_count(), 0, "0 active windows");
  CHECK_EQ_I32(prism_bridge_runtime_is_clean(), 1, "shared DesktopRuntime is_clean == 1");

  prism_session_diagnostics_t d_w3;
  CHECK_EQ_I32(prism_bridge_window_get_diagnostics(w3, &d_w3), PRISM_OK, "w3 final diag ok");
  CHECK_EQ_I32(d_w3.is_window_strictly_clean, 1, "w3 window clean");
  CHECK_EQ_I32(d_w3.delta_clean, 1, "shared delta clean after last window closed");
  CHECK_EQ_I32(d_w3.is_strictly_clean, 1, "w3 full is_strictly_clean == 1");

  CHECK_EQ_I32(w1_ctx.wrong_handle_callbacks + w2_ctx.wrong_handle_callbacks + w3_ctx.wrong_handle_callbacks, 0, "0 wrong-handle callbacks");
  CHECK_EQ_I32(w1_ctx.decode_errors + w2_ctx.decode_errors + w3_ctx.decode_errors, 0, "0 decode errors");
  CHECK_EQ_I32((int32_t)(w1_ctx.pool.active_count + w2_ctx.pool.active_count + w3_ctx.pool.active_count), 0, "all 3 pools drained");
  CHECK_EQ_I32(w1_ctx.native_objects_live + w2_ctx.native_objects_live + w3_ctx.native_objects_live, 0, "0 live native text objects");
  CHECK_EQ_I32(w1_ctx.pool.violation_count + w2_ctx.pool.violation_count + w3_ctx.pool.violation_count, 0, "0 pool violations");

  rstats = prism_bridge_window_get_router_stats();
  CHECK_EQ_I32((int32_t)rstats.registered_windows, 0, "0 registered windows left in router");

  mw_win_ctx_deinit(&w1_ctx);
  mw_win_ctx_deinit(&w2_ctx);
  mw_win_ctx_deinit(&w3_ctx);
}

/* ---- Test 11: Four-party prism_text_pool_t ledger & failed-raster rollback unit test ---- */

static int32_t failing_raster_cb(void *ctx, const prism_frame_commit_view_t *commit) {
  (void)ctx;
  (void)commit;
  return PRISM_ERR_INVALID_VALUE;
}

static void test_four_party_text_pool_unit_and_async_gpu_lifecycle(void) {
  pool_unit_ctx_t uctx = {0, 0};
  prism_text_pool_t pool;
  CHECK_EQ_I32(prism_text_pool_init(&pool, 1, pool_unit_destroy, &uctx), PRISM_OK, "init 4-party pool");

  int32_t id = prism_text_pool_alloc(&pool, (void *)(uintptr_t)0xCAFE);
  CHECK_EQ_I32(id, 1, "alloc id == 1");

  prism_text_holder_counts_t hc;
  CHECK(prism_text_pool_get_holders(&pool, id, &hc) == 1, "live after alloc");
  CHECK(hc.layout_held == 1 && hc.scene_held == 0 && hc.candidate_held == 0 && hc.gpu_in_flight == 0, "(1,0,0,0)");

  CHECK_EQ_I32(prism_text_pool_begin_candidate(&pool, id), PRISM_OK, "begin_candidate");
  CHECK_EQ_I32(prism_text_pool_release_layout(&pool, id), PRISM_OK, "release_layout");
  CHECK(prism_text_pool_get_holders(&pool, id, &hc) == 1, "alive under candidate_held");
  CHECK(hc.layout_held == 0 && hc.scene_held == 0 && hc.candidate_held == 1 && hc.gpu_in_flight == 0, "(0,0,1,0)");
  CHECK_EQ_I32(uctx.destroyed_count, 0, "not destroyed while candidate_held > 0");

  CHECK_EQ_I32(prism_text_pool_scene_acquire(&pool, id), PRISM_OK, "scene_acquire");
  CHECK_EQ_I32(prism_text_pool_begin_gpu_flight(&pool, id), PRISM_OK, "begin_gpu_flight");
  CHECK_EQ_I32(prism_text_pool_end_candidate(&pool, id), PRISM_OK, "end_candidate");
  CHECK(prism_text_pool_get_holders(&pool, id, &hc) == 1, "alive under scene + gpu");
  CHECK(hc.layout_held == 0 && hc.scene_held == 1 && hc.candidate_held == 0 && hc.gpu_in_flight == 1, "(0,1,0,1)");

  CHECK_EQ_I32(prism_text_pool_scene_retire(&pool, id), PRISM_OK, "scene_retire");
  CHECK(prism_text_pool_get_holders(&pool, id, &hc) == 1, "still alive solely under gpu_in_flight");
  CHECK(hc.layout_held == 0 && hc.scene_held == 0 && hc.candidate_held == 0 && hc.gpu_in_flight == 1, "(0,0,0,1)");
  CHECK_EQ_I32(uctx.destroyed_count, 0, "not destroyed while gpu_in_flight > 0");

  CHECK_EQ_I32(prism_text_pool_end_gpu_flight(&pool, id), PRISM_OK, "end_gpu_flight");
  CHECK(!prism_text_pool_is_live(&pool, id), "reclaimed when all 4 holders reach 0");
  CHECK_EQ_I32(uctx.destroyed_count, 1, "destroy_fn called once");
  CHECK_EQ_I32(uctx.last_destroyed_id, id, "destroyed id == 1");

  /* Failed rasterize inside commit_candidate_async rolls back without altering scene_held */
  int32_t id2 = prism_text_pool_alloc(&pool, (void *)(uintptr_t)0xBEEF);
  CHECK_EQ_I32(prism_text_pool_scene_acquire(&pool, id2), PRISM_OK, "id2 scene_acquire");

  prism_staged_candidate_t staged;
  memset(&staged, 0, sizeof(staged));
  staged.frame_seq = 7;
  staged.retired_ids = (int32_t *)malloc(sizeof(int32_t));
  staged.retired_ids[0] = id2;
  staged.retired_count = 1;
  staged.drawn_ids = (int32_t *)malloc(sizeof(int32_t));
  staged.drawn_ids[0] = id2;
  staged.drawn_count = 1;
  staged.held_ids = (int32_t *)malloc(2 * sizeof(int32_t));
  staged.held_ids[0] = id2;
  staged.held_ids[1] = id2;
  staged.held_count = 2;
  CHECK_EQ_I32(prism_text_pool_begin_candidate(&pool, id2), PRISM_OK, "stage cand 1");
  CHECK_EQ_I32(prism_text_pool_begin_candidate(&pool, id2), PRISM_OK, "stage cand 2");

  prism_frame_commit_view_t dummy_view;
  memset(&dummy_view, 0, sizeof(dummy_view));
  prism_gpu_flight_ticket_t ticket;
  CHECK_EQ_I32(
      prism_text_pool_commit_candidate_async(&pool, &staged, &dummy_view, failing_raster_cb, NULL, &ticket),
      PRISM_ERR_INVALID_VALUE,
      "failed raster returns error");
  CHECK_EQ_I32((int32_t)ticket.drawn_count, 0, "failed commit leaves empty ticket");
  CHECK(prism_text_pool_get_holders(&pool, id2, &hc) == 1, "id2 still alive after failed commit");
  CHECK(hc.layout_held == 1 && hc.scene_held == 1 && hc.candidate_held == 0 && hc.gpu_in_flight == 0,
        "scene_held preserved & candidate/gpu rolled back cleanly");

  /* Cleanly drain id2 */
  CHECK_EQ_I32(prism_text_pool_release_layout(&pool, id2), PRISM_OK, "release id2 layout");
  CHECK_EQ_I32(prism_text_pool_scene_retire(&pool, id2), PRISM_OK, "retire id2 scene");
  CHECK_EQ_I32(uctx.destroyed_count, 2, "id2 reclaimed cleanly");
  CHECK_EQ_I32(pool.violation_count, 0, "0 violations before negative tests");

  /* Negative violation tests: double release / underflow / dangling */
  CHECK_EQ_I32(prism_text_pool_end_candidate(&pool, id2), PRISM_ERR_POOL_VIOLATION, "end_candidate on dead id");
  CHECK_EQ_I32(prism_text_pool_end_gpu_flight(&pool, id2), PRISM_ERR_POOL_VIOLATION, "end_gpu_flight on dead id");
  CHECK_EQ_I32(prism_text_pool_release_layout(&pool, id2), PRISM_ERR_POOL_VIOLATION, "double release_layout");
  CHECK_EQ_I32(pool.violation_count, 3, "3 violations recorded");
  CHECK(prism_text_pool_deinit(&pool) == 0, "4-party pool deinit clean");
}

/* ---- Test 12: Core Goal 3 Scenarios (1) shared split-frame delete, (2) A->B->A, (3) user_tag 0-remeasure ---- */

static void test_goal3_shared_text_aba_and_user_tag_zero_remeasure(void) {
  mw_win_ctx_t ctx;
  mw_win_ctx_init(&ctx, 1);
  prism_window_callbacks_t cbs = mw_make_callbacks(&ctx);

  uint64_t wh = 0;
  CHECK_EQ_I32(
      prism_bridge_window_create(PRISM_APP_KIND_LIFECYCLE_PROBE, 400.0, 300.0, 1.0, &cbs, &wh),
      PRISM_OK,
      "create lifecycle probe window");
  ctx.expected_handle = wh;

  CHECK_EQ_I32(prism_bridge_window_render_frame(wh), PRISM_OK, "initial render");
  CHECK_EQ_I32(mw_commit_and_ack(wh, &ctx, NULL), PRISM_OK, "initial ack");

  int32_t s1 = mw_find_drawn_id_by_ascii(&ctx, "Shared Paragraph");
  int32_t aba_a = mw_find_drawn_id_by_ascii(&ctx, "ABA-Alpha");
  int32_t rebind_id = mw_find_drawn_id_by_ascii(&ctx, "Rebind-Text");
  CHECK(s1 >= 1 && aba_a >= 1 && rebind_id >= 1, "found real positive 31-bit IDs for probe texts");

  /* Scenario 1: Dual-node sharing of S1 + split-frame deletion (ProbeStep 1 -> 2 -> 3) */
  prism_host_event_t ev_s1 = prism_event_probe_step(1);
  CHECK_EQ_I32(prism_bridge_window_dispatch_event(wh, &ev_s1), PRISM_OK, "ProbeStep(1) attach node_b");
  CHECK_EQ_I32(mw_commit_and_ack(wh, &ctx, NULL), PRISM_OK, "ack step 1");
  CHECK(prism_text_pool_is_live(&ctx.pool, s1), "S1 live after ProbeStep(1)");

  prism_host_event_t ev_s2 = prism_event_probe_step(2);
  CHECK_EQ_I32(prism_bridge_window_dispatch_event(wh, &ev_s2), PRISM_OK, "ProbeStep(2) remove node_a");
  CHECK(!mw_last_retired_contains(&ctx, s1), "S1 NOT retired when node_b still holds it");
  CHECK_EQ_I32(mw_commit_and_ack(wh, &ctx, NULL), PRISM_OK, "ack step 2");
  prism_text_holder_counts_t hc;
  CHECK(prism_text_pool_get_holders(&ctx.pool, s1, &hc) == 1, "S1 STILL live after first delete");
  CHECK_EQ_I32(hc.layout_held, 0, "S1 layout_held == 0 after node_a disposed");
  CHECK_EQ_I32(hc.scene_held, 1, "S1 scene_held == 1 while node_b alive");

  prism_host_event_t ev_s3 = prism_event_probe_step(3);
  CHECK_EQ_I32(prism_bridge_window_dispatch_event(wh, &ev_s3), PRISM_OK, "ProbeStep(3) remove node_b");
  CHECK(mw_last_retired_contains(&ctx, s1), "S1 retired when last holder node_b removed");
  /* Before ack, S1 is STILL alive under staged candidate + confirmed scene */
  CHECK(prism_text_pool_get_holders(&ctx.pool, s1, &hc) == 1, "S1 alive before ack of step 3");
  CHECK(hc.scene_held == 1 && hc.candidate_held >= 1, "S1 held by scene & staged candidate");
  CHECK_EQ_I32(mw_commit_and_ack(wh, &ctx, NULL), PRISM_OK, "ack step 3");
  CHECK(!prism_text_pool_is_live(&ctx.pool, s1), "S1 physically destroyed after step 3 ack");

  /* Scenario 2: Same-frame A -> B -> A roundtrip (ProbeStep 4) */
  int32_t phys_rel_before_aba = ctx.pool.physical_release_count;
  prism_host_event_t ev_s4 = prism_event_probe_step(4);
  CHECK_EQ_I32(prism_bridge_window_dispatch_event(wh, &ev_s4), PRISM_OK, "ProbeStep(4) A->B->A");
  CHECK(!mw_last_retired_contains(&ctx, aba_a), "ABA-Alpha NOT retired on same-frame A->B->A");
  CHECK_EQ_I32(mw_commit_and_ack(wh, &ctx, NULL), PRISM_OK, "ack step 4");
  CHECK(prism_text_pool_get_holders(&ctx.pool, aba_a, &hc) == 1, "ABA-Alpha remains live");
  CHECK_EQ_I32(hc.scene_held, 1, "ABA-Alpha scene_held == 1");
  CHECK_EQ_I32(ctx.pool.physical_release_count, phys_rel_before_aba, "0 premature physical releases on A->B->A");

  /* Scenario 3: set_user_tag zero-remeasure rebind (ProbeStep 5) */
  int32_t measures_before_rebind = ctx.measure_calls;
  prism_host_event_t ev_s5 = prism_event_probe_step(5);
  CHECK_EQ_I32(prism_bridge_window_dispatch_event(wh, &ev_s5), PRISM_OK, "ProbeStep(5) user_tag rebind");
  CHECK(!mw_last_retired_contains(&ctx, rebind_id), "Rebind-Text NOT retired");
  CHECK_EQ_I32(mw_commit_and_ack(wh, &ctx, NULL), PRISM_OK, "ack step 5");

  prism_frame_stats_t stats;
  CHECK_EQ_I32(prism_bridge_window_get_last_stats(wh, &stats), PRISM_OK, "rebind stats ok");
  CHECK_EQ_I32(stats.text_measure_calls, 0, "stats.text_measure_calls == 0 on user_tag rebind");
  if (stats.layout_upserts < 1) {
    fprintf(stderr,
            "  [diag] rebind stats: frame_seq=%d patches=%d upserts=%d removes=%d visited=%d hits=%d measures=%d ops=%d noop=%d\n",
            stats.frame_seq,
            stats.layout_patches,
            stats.layout_upserts,
            stats.layout_removes,
            stats.layout_visited_nodes,
            stats.layout_cache_hits,
            stats.text_measure_calls,
            stats.op_count,
            stats.is_noop);
  }
  CHECK(stats.layout_upserts >= 1, "stats.layout_upserts >= 1 on user_tag rebind");
  CHECK_EQ_I32(ctx.measure_calls, measures_before_rebind, "host measure_text calls delta == 0");
  CHECK(prism_text_pool_is_live(&ctx.pool, rebind_id), "Rebind-Text ID preserved & live");
  CHECK_EQ_I32(mw_find_drawn_id_by_ascii(&ctx, "Rebind-Text"), rebind_id, "same ShapedTextId drawn after rebind");

  CHECK_EQ_I32(prism_bridge_window_destroy(wh), PRISM_OK, "destroy lifecycle probe");
  CHECK_EQ_I32(mw_apply_teardown_staged(&ctx), PRISM_OK, "apply teardown");
  CHECK_EQ_I32((int32_t)ctx.pool.active_count, 0, "pool drained == 0");
  CHECK_EQ_I32(ctx.native_objects_live, 0, "native objects == 0");
  CHECK_EQ_I32(ctx.pool.violation_count, 0, "0 pool violations");
  CHECK_EQ_I32(prism_bridge_window_active_count(), 0, "0 active windows");
  CHECK_EQ_I32(prism_bridge_runtime_is_clean(), 1, "runtime clean");
  mw_win_ctx_deinit(&ctx);
}

/* ---- Test 13: Core Goal 3 Scenarios (4) reject+click resync & (5) surface_lost dual paths ---- */

static void test_goal3_frame_rejection_click_resync_and_surface_lost_both_paths(void) {
  mw_win_ctx_t ctx;
  mw_win_ctx_init(&ctx, 1);
  prism_window_callbacks_t cbs = mw_make_callbacks(&ctx);

  uint64_t wh = 0;
  CHECK_EQ_I32(
      prism_bridge_window_create(PRISM_APP_KIND_LIFECYCLE_PROBE, 400.0, 300.0, 1.0, &cbs, &wh),
      PRISM_OK,
      "create lifecycle probe window for reject/surface_lost");
  ctx.expected_handle = wh;

  /* No pending commit yet -> ack/reject must fail cleanly */
  CHECK_EQ_I32(prism_bridge_window_ack_frame(wh, 0), PRISM_ERR_NO_PENDING_COMMIT, "ack with no pending commit");
  CHECK_EQ_I32(prism_bridge_window_reject_frame(wh, 0), PRISM_ERR_NO_PENDING_COMMIT, "reject with no pending commit");

  CHECK_EQ_I32(prism_bridge_window_render_frame(wh), PRISM_OK, "initial render");
  /* Wrong frame_seq must fail with FRAME_SEQ_MISMATCH without clearing pending commit */
  CHECK_EQ_I32(prism_bridge_window_ack_frame(wh, ctx.last_frame_seq + 99), PRISM_ERR_FRAME_SEQ_MISMATCH, "ack wrong seq rejected");
  CHECK_EQ_I32(prism_bridge_window_reject_frame(wh, ctx.last_frame_seq + 99), PRISM_ERR_FRAME_SEQ_MISMATCH, "reject wrong seq rejected");
  CHECK_EQ_I32(mw_commit_and_ack(wh, &ctx, NULL), PRISM_OK, "initial ack");

  int32_t clicks0_id = mw_find_drawn_id_by_ascii(&ctx, "ProbeClicks: 0");
  CHECK(clicks0_id >= 1, "found ProbeClicks: 0 ID");

  /* Scenario 4: Click Probe Click button (center 96, 36) -> REJECT candidate frame on mouse-up! */
  prism_host_event_t ev_down = prism_event_pointer_down(0, 96.0, 36.0, PRISM_MOUSE_BUTTON_LEFT, 1, 0);
  prism_host_event_t ev_up = prism_event_pointer_up(0, 96.0, 36.0, PRISM_MOUSE_BUTTON_LEFT, 1, 0);
  CHECK_EQ_I32(prism_bridge_window_dispatch_event(wh, &ev_down), PRISM_OK, "click 1 down");
  CHECK_EQ_I32(mw_commit_and_ack(wh, &ctx, NULL), PRISM_OK, "ack click 1 down");

  CHECK_EQ_I32(prism_bridge_window_dispatch_event(wh, &ev_up), PRISM_OK, "click 1 up (will reject)");
  CHECK(mw_last_retired_contains(&ctx, clicks0_id), "candidate frame proposed retiring ProbeClicks: 0");
  int32_t clicks1_id = mw_find_drawn_id_by_ascii(&ctx, "ProbeClicks: 1");
  CHECK(clicks1_id >= 1 && clicks1_id != clicks0_id, "candidate allocated ProbeClicks: 1");

  /* Reject candidate -> baseline MUST stay at clicks0_id! */
  CHECK_EQ_I32(mw_reject_staged(wh, &ctx), PRISM_OK, "reject click 1 up candidate");
  prism_text_holder_counts_t hc;
  CHECK(prism_text_pool_get_holders(&ctx.pool, clicks0_id, &hc) == 1, "clicks0_id STILL live after reject");
  CHECK_EQ_I32(hc.scene_held, 1, "clicks0_id scene_held == 1 (baseline NOT advanced)");
  CHECK_EQ_I32(hc.candidate_held, 0, "candidate_held released on reject");

  /* Continue responding to clicks after rejection -> automatic full-viewport resync! */
  CHECK_EQ_I32(prism_bridge_window_dispatch_event(wh, &ev_down), PRISM_OK, "click 2 down after reject");
  CHECK(ctx.last_damage_area >= 400.0 * 300.0 - 1.0, "first frame after reject triggers full-viewport resync");
  CHECK(mw_last_retired_contains(&ctx, clicks0_id), "resync frame retires confirmed clicks0_id");
  CHECK(mw_last_acquired_contains(&ctx, clicks1_id), "resync frame acquires clicks1_id");
  CHECK_EQ_I32(mw_commit_and_ack(wh, &ctx, NULL), PRISM_OK, "ack click 2 down resync");
  CHECK(!prism_text_pool_is_live(&ctx.pool, clicks0_id), "clicks0_id reclaimed after resync ack");

  CHECK_EQ_I32(prism_bridge_window_dispatch_event(wh, &ev_up), PRISM_OK, "click 2 up");
  CHECK_EQ_I32(mw_commit_and_ack(wh, &ctx, NULL), PRISM_OK, "ack click 2 up");
  CHECK(mw_find_drawn_id_by_ascii(&ctx, "ProbeClicks: 2") > 0, "continued click incremented to ProbeClicks: 2");

  /* Scenario 5 Path A: prism_bridge_window_surface_lost + prism_bridge_window_render_frame */
  int32_t commits_before_sl = ctx.commit_calls;
  CHECK_EQ_I32(prism_bridge_window_surface_lost(wh), PRISM_OK, "surface_lost C-ABI call ok");
  CHECK_EQ_I32(ctx.commit_calls, commits_before_sl, "surface_lost does NOT immediately emit frame (D-04 §2)");

  CHECK_EQ_I32(prism_bridge_window_render_frame(wh), PRISM_OK, "recovery render_frame after surface_lost");
  CHECK_EQ_I32(ctx.commit_calls, commits_before_sl + 1, "recovery frame emitted");
  CHECK(ctx.last_damage_area >= 400.0 * 300.0 - 1.0, "surface_lost recovery covers full viewport");
  CHECK((ctx.last_flags & PRISM_FRAME_FLAG_HAS_OPS) != 0, "surface_lost recovery has draw ops");
  CHECK(mw_find_drawn_id_by_ascii(&ctx, "ProbeClicks: 2") > 0, "recovery frame draws ProbeClicks: 2");
  CHECK_EQ_I32(mw_commit_and_ack(wh, &ctx, NULL), PRISM_OK, "ack surface_lost recovery");

  /* Scenario 5 Path B: HostEvent::SurfaceLost over 56-byte wire protocol */
  prism_host_event_t ev_sl = prism_event_surface_lost();
  CHECK_EQ_I32(prism_bridge_window_dispatch_event(wh, &ev_sl), PRISM_OK, "dispatch HostEvent::SurfaceLost ok");
  CHECK(ctx.last_damage_area >= 400.0 * 300.0 - 1.0, "wire SurfaceLost triggers immediate full-viewport resync");
  CHECK((ctx.last_flags & PRISM_FRAME_FLAG_HAS_OPS) != 0, "wire SurfaceLost has draw ops");
  CHECK(mw_find_drawn_id_by_ascii(&ctx, "ProbeClicks: 2") > 0, "wire SurfaceLost draws ProbeClicks: 2");
  CHECK_EQ_I32(mw_commit_and_ack(wh, &ctx, NULL), PRISM_OK, "ack wire SurfaceLost");

  /* Move pointer off button so button displays normal color, then steady-state visual update returns to local micro-damage */
  prism_host_event_t ev_leave = prism_event_pointer_leave_viewport(0);
  CHECK_EQ_I32(prism_bridge_window_dispatch_event(wh, &ev_leave), PRISM_OK, "pointer leave viewport");
  CHECK_EQ_I32(mw_commit_and_ack(wh, &ctx, NULL), PRISM_OK, "ack pointer leave");

  prism_host_event_t ev_vis = prism_event_visual_only_update();
  CHECK_EQ_I32(prism_bridge_window_dispatch_event(wh, &ev_vis), PRISM_OK, "steady-state visual update");
  CHECK_EQ_I32(mw_commit_and_ack(wh, &ctx, NULL), PRISM_OK, "ack visual update");
  prism_frame_stats_t vis_stats;
  CHECK_EQ_I32(prism_bridge_window_get_last_stats(wh, &vis_stats), PRISM_OK, "visual update stats");
  CHECK_EQ_I32(vis_stats.text_measure_calls, 0, "0 text remeasures on steady-state visual update");
  CHECK(vis_stats.damage_area > 0.0 && vis_stats.damage_area < 400.0 * 300.0 * 0.5, "returned to local micro-damage");

  CHECK_EQ_I32(prism_bridge_window_destroy(wh), PRISM_OK, "destroy reject/surface_lost window");
  CHECK_EQ_I32(mw_apply_teardown_staged(&ctx), PRISM_OK, "apply teardown");
  CHECK_EQ_I32((int32_t)ctx.pool.active_count, 0, "pool drained == 0");
  CHECK_EQ_I32(ctx.native_objects_live, 0, "native objects == 0");
  CHECK_EQ_I32(ctx.pool.violation_count, 0, "0 pool violations");
  CHECK_EQ_I32(prism_bridge_window_active_count(), 0, "0 active windows");
  CHECK_EQ_I32(prism_bridge_runtime_is_clean(), 1, "runtime clean");
  mw_win_ctx_deinit(&ctx);
}

/* ---- Test 14: Core Goal 3 Scenario (6) Async GPU in-flight outliving early window close ---- */

static void test_goal3_async_gpu_in_flight_early_window_close_deferred_release(void) {
  mw_win_ctx_t ctx;
  mw_win_ctx_init(&ctx, 1);
  prism_window_callbacks_t cbs = mw_make_callbacks(&ctx);

  uint64_t wh = 0;
  CHECK_EQ_I32(
      prism_bridge_window_create(PRISM_APP_KIND_COUNTER, 400.0, 300.0, 1.0, &cbs, &wh),
      PRISM_OK,
      "create counter window for async GPU test");
  ctx.expected_handle = wh;

  CHECK_EQ_I32(prism_bridge_window_render_frame(wh), PRISM_OK, "initial render");

  /* Commit asynchronously: GPU draw remains in-flight after ack! */
  prism_gpu_flight_ticket_t gpu_ticket;
  memset(&gpu_ticket, 0, sizeof(gpu_ticket));
  CHECK_EQ_I32(mw_commit_and_ack(wh, &ctx, &gpu_ticket), PRISM_OK, "async commit + ack");
  CHECK(gpu_ticket.drawn_count >= 2, "GPU ticket holds >= 2 drawn text IDs");

  /* Also stage an unconfirmed candidate frame (click down+up -> Count: 1) WITHOUT acking before early close */
  prism_host_event_t ev_down = prism_event_pointer_down(0, 96.0, 76.0, PRISM_MOUSE_BUTTON_LEFT, 1, 0);
  prism_host_event_t ev_up = prism_event_pointer_up(0, 96.0, 76.0, PRISM_MOUSE_BUTTON_LEFT, 1, 0);
  CHECK_EQ_I32(prism_bridge_window_dispatch_event(wh, &ev_down), PRISM_OK, "stage unacked down");
  CHECK_EQ_I32(prism_bridge_window_dispatch_event(wh, &ev_up), PRISM_OK, "stage unacked up (supersedes down)");
  CHECK_EQ_I32(ctx.has_staged, 1, "unconfirmed candidate staged while GPU flight active");

  /* Early window close WHILE both GPU draw is in flight AND an unconfirmed candidate is staged */
  CHECK_EQ_I32(prism_bridge_window_destroy(wh), PRISM_OK, "early window close while GPU in flight");
  CHECK_EQ_I32(mw_apply_teardown_staged(&ctx), PRISM_OK, "apply teardown commit");

  /* MoonBit side is IMMEDIATELY clean, while native objects stay alive for in-flight GPU */
  prism_session_diagnostics_t diag;
  CHECK_EQ_I32(prism_bridge_window_get_diagnostics(wh, &diag), PRISM_OK, "early-close diag");
  CHECK_EQ_I32(diag.is_window_strictly_clean, 1, "MoonBit window immediately strictly clean");
  CHECK_EQ_I32(prism_bridge_window_active_count(), 0, "0 active windows");
  CHECK_EQ_I32(prism_bridge_runtime_is_clean(), 1, "MoonBit runtime immediately clean");

  CHECK(ctx.pool.active_count > 0, "pool retains in-flight GPU entries after early close");
  CHECK(ctx.native_objects_live > 0, "native shaped text objects stay alive during GPU flight");
  for (size_t i = 0; i < gpu_ticket.drawn_count; i++) {
    prism_text_holder_counts_t hc;
    CHECK(prism_text_pool_get_holders(&ctx.pool, gpu_ticket.drawn_ids[i], &hc) == 1, "in-flight ID still live");
    CHECK(hc.layout_held == 0 && hc.scene_held == 0 && hc.candidate_held == 0 && hc.gpu_in_flight >= 1,
          "only gpu_in_flight keeps entry alive");
  }

  /* GPU finishes later -> deferred physical destruction reclaims everything to 0! */
  CHECK_EQ_I32(prism_text_pool_finish_gpu_flight(&ctx.pool, &gpu_ticket), PRISM_OK, "finish async GPU flight");
  CHECK_EQ_I32((int32_t)ctx.pool.active_count, 0, "pool drained to 0 after GPU finish");
  CHECK_EQ_I32(ctx.native_objects_live, 0, "native objects drained to 0 after GPU finish");
  CHECK_EQ_I32(ctx.pool.violation_count, 0, "0 pool violations");
  CHECK(prism_text_pool_deinit(&ctx.pool) == 0, "0 leaked entries on deinit");

  free(ctx.last_commit_copy);
  ctx.last_commit_copy = NULL;
}

/* ---- Test 15: Multi-window UTF-16 probe & unregistered callback safe drop ---- */

static void test_window_utf16_probe_and_unregistered_callback_drop(void) {
  mw_win_ctx_t ctx;
  mw_win_ctx_init(&ctx, 1);
  prism_window_callbacks_t cbs = mw_make_callbacks(&ctx);

  uint64_t wh = 0;
  CHECK_EQ_I32(
      prism_bridge_window_create_utf16_probe(400.0, 300.0, 1.0, &cbs, &wh),
      PRISM_OK,
      "create multi-window utf16 probe");
  ctx.expected_handle = wh;

  CHECK_EQ_I32(prism_bridge_window_render_frame(wh), PRISM_OK, "render multi-window utf16 probe");
  CHECK_EQ_I32(mw_commit_and_ack(wh, &ctx, NULL), PRISM_OK, "ack utf16 probe");
  CHECK(ctx.saw_utf16_probe_string >= 1, "multi-window UTF-16 embedded NUL + surrogate pair preserved");

  CHECK_EQ_I32(prism_bridge_window_destroy(wh), PRISM_OK, "destroy utf16 probe");
  CHECK_EQ_I32(mw_apply_teardown_staged(&ctx), PRISM_OK, "apply utf16 teardown");
  CHECK_EQ_I32(ctx.native_objects_live, 0, "utf16 native objects == 0");
  CHECK_EQ_I32(ctx.wrong_handle_callbacks, 0, "0 wrong handles");
  mw_win_ctx_deinit(&ctx);

  /* Verify router safely drops callbacks for an unregistered window handle and increments telemetry */
  prism_bridge_window_router_reset_stats();
  mw_win_ctx_t drop_ctx;
  mw_win_ctx_init(&drop_ctx, 1);
  prism_window_callbacks_t drop_cbs = mw_make_callbacks(&drop_ctx);
  uint64_t wh_drop = 0;
  CHECK_EQ_I32(
      prism_bridge_window_create(PRISM_APP_KIND_COUNTER, 300.0, 200.0, 1.0, &drop_cbs, &wh_drop),
      PRISM_OK,
      "create window for unregistered drop test");
  drop_ctx.expected_handle = wh_drop;
  /* Unregister BEFORE rendering -> measure_text & on_frame_commit are safely dropped & counted */
  CHECK_EQ_I32(prism_bridge_window_unregister(wh_drop), PRISM_OK, "unregister handle");
  CHECK_EQ_I32(prism_bridge_window_unregister(wh_drop), PRISM_ERR_WINDOW_NOT_REGISTERED, "double unregister returns NOT_REGISTERED");
  CHECK_EQ_I32(prism_bridge_window_render_frame(wh_drop), PRISM_OK, "render on unregistered handle does not crash");
  CHECK_EQ_I32(prism_bridge_window_destroy(wh_drop), PRISM_OK, "destroy on unregistered handle does not crash");

  prism_window_router_stats_t rstats = prism_bridge_window_get_router_stats();
  CHECK(rstats.dropped_measure_callbacks >= 1, "dropped_measure_callbacks >= 1");
  CHECK(rstats.dropped_commit_callbacks >= 2, "dropped_commit_callbacks >= 2 (render + destroy)");
  CHECK_EQ_I32(drop_ctx.measure_calls, 0, "unregistered ctx received 0 measure callbacks");
  CHECK_EQ_I32(drop_ctx.commit_calls, 0, "unregistered ctx received 0 commit callbacks");
  CHECK_EQ_I32((int32_t)rstats.registered_windows, 0, "0 registered windows");
  CHECK_EQ_I32(prism_bridge_window_active_count(), 0, "0 active windows");
  CHECK_EQ_I32(prism_bridge_runtime_is_clean(), 1, "runtime clean after unregistered destroy");
  mw_win_ctx_deinit(&drop_ctx);

  /* Also test dropped_release_callbacks by unregistering AFTER initial render (with live layout texts) */
  prism_bridge_window_router_reset_stats();
  mw_win_ctx_t rel_drop_ctx;
  mw_win_ctx_init(&rel_drop_ctx, 1);
  prism_window_callbacks_t rel_drop_cbs = mw_make_callbacks(&rel_drop_ctx);
  uint64_t wh_rel = 0;
  CHECK_EQ_I32(
      prism_bridge_window_create(PRISM_APP_KIND_COUNTER, 300.0, 200.0, 1.0, &rel_drop_cbs, &wh_rel),
      PRISM_OK,
      "create window for release drop test");
  rel_drop_ctx.expected_handle = wh_rel;
  CHECK_EQ_I32(prism_bridge_window_render_frame(wh_rel), PRISM_OK, "render before unregister");
  CHECK_EQ_I32(mw_commit_and_ack(wh_rel, &rel_drop_ctx, NULL), PRISM_OK, "ack before unregister");
  int32_t allocated_before_drop = rel_drop_ctx.pool.alloc_count;
  CHECK(allocated_before_drop >= 2, "at least 2 shaped texts allocated");
  CHECK_EQ_I32(prism_bridge_window_unregister(wh_rel), PRISM_OK, "unregister live window");
  CHECK_EQ_I32(prism_bridge_window_destroy(wh_rel), PRISM_OK, "destroy unregistered live window");
  rstats = prism_bridge_window_get_router_stats();
  CHECK(rstats.dropped_release_callbacks >= 2, "dropped_release_callbacks >= 2");
  CHECK(rstats.dropped_commit_callbacks >= 1, "dropped_commit_callbacks >= 1");
  /* Manually release test-side pool entries whose callbacks were intentionally dropped */
  for (int32_t id = 1; id <= allocated_before_drop; id++) {
    if (prism_text_pool_is_live(&rel_drop_ctx.pool, id)) {
      (void)prism_text_pool_release_layout(&rel_drop_ctx.pool, id);
      if (prism_text_pool_is_live(&rel_drop_ctx.pool, id)) {
        (void)prism_text_pool_scene_retire(&rel_drop_ctx.pool, id);
      }
    }
  }
  CHECK_EQ_I32((int32_t)rel_drop_ctx.pool.active_count, 0, "manual cleanup drained dropped test pool");
  CHECK_EQ_I32(rel_drop_ctx.native_objects_live, 0, "manual cleanup freed test native objects");
  mw_win_ctx_deinit(&rel_drop_ctx);
}

static void test_extended_wire_host_events_tags_12_to_22(void) {
  uint8_t buf[128];
  size_t written = 0;
  prism_host_event_t dec;
  int32_t err_off = -1;

  /* 1. PointerWheel (64 bytes, finite & non-finite rejection) */
  prism_host_event_t ev_wheel = prism_event_pointer_wheel(
      0, 400.0, 82.5, -12.5, 36.0, PRISM_MODIFIER_SHIFT);
  CHECK_EQ_I32(
      prism_encode_host_event_ex(&ev_wheel, buf, sizeof(buf), &written),
      PRISM_OK, "encode PointerWheel ok");
  CHECK_EQ_I32((int32_t)written, PRISM_HOST_EVENT_WHEEL_BYTES, "PointerWheel == 64B");
  CHECK_EQ_I32(prism_encode_host_event(&ev_wheel, buf), PRISM_ERR_LENGTH_MISMATCH, "56B helper rejects 64B wheel");
  CHECK_EQ_I32(prism_decode_host_event(buf, written, &dec, &err_off), PRISM_OK, "decode PointerWheel ok");
  CHECK_EQ_I32(dec.tag, PRISM_EVENT_TAG_POINTER_WHEEL, "wheel tag == 12");
  CHECK(dec.f0 == 400.0 && dec.f1 == 82.5 && dec.f2 == -12.5 && dec.f3 == 36.0, "wheel doubles match");
  CHECK_EQ_I32(prism_decode_host_event(buf, 56, &dec, &err_off), PRISM_ERR_TRUNCATED_PAYLOAD, "truncated wheel rejected");
  uint8_t bad_wheel[PRISM_HOST_EVENT_WHEEL_BYTES];
  memcpy(bad_wheel, buf, sizeof(bad_wheel));
  /* Patch NaN into delta_y at offset 56 */
  uint64_t nan_bits = 0x7FF8000000000000ULL;
  memcpy(bad_wheel + 56, &nan_bits, 8);
  CHECK_EQ_I32(prism_decode_host_event(bad_wheel, sizeof(bad_wheel), &dec, &err_off), PRISM_ERR_NON_FINITE_FLOAT, "wheel NaN rejected");
  CHECK_EQ_I32(err_off, 56, "wheel NaN err_off == 56");

  /* 2. PointerCancel, CaretBlinkTick, ImeUnmarkText, ImeCancelComposition, WorkspaceAction */
  prism_host_event_t fixed_evs[5];
  fixed_evs[0] = prism_event_pointer_cancel(1);
  fixed_evs[1] = prism_event_caret_blink_tick();
  fixed_evs[2] = prism_event_ime_unmark_text();
  fixed_evs[3] = prism_event_ime_cancel_composition();
  fixed_evs[4] = prism_event_workspace_action(PRISM_WORKSPACE_ACTION_REORDER_ROWS, 0, 2);
  for (size_t i = 0; i < 5; i++) {
    uint8_t fbuf[PRISM_HOST_EVENT_BYTES];
    CHECK_EQ_I32(prism_encode_host_event(&fixed_evs[i], fbuf), PRISM_OK, "encode fixed extended event");
    CHECK_EQ_I32(prism_decode_host_event(fbuf, sizeof(fbuf), &dec, &err_off), PRISM_OK, "decode fixed extended event");
    CHECK_EQ_I32(dec.tag, fixed_evs[i].tag, "fixed extended tag matches");
  }

  /* 3. Variable-length UTF-16 LE events: CJK + Emoji surrogate pair + 0..5 code units padding */
  const uint16_t u16_cjk_emoji[5] = {0x4E2DU, 0x6587U, 0xD83DU, 0xDE80U, 0x0041U}; /* CJK + U+1F680 + A */
  prism_host_event_t ev_marked = prism_event_ime_set_marked_text(
      u16_cjk_emoji, 5, 0, 2, PRISM_IME_NO_REPLACEMENT, 0);
  CHECK_EQ_I32(prism_encode_host_event_ex(&ev_marked, buf, sizeof(buf), &written), PRISM_OK, "encode ImeSetMarkedText ok");
  CHECK_EQ_I32((int32_t)written, 72, "5 UTF-16 units align to 72B");
  CHECK_EQ_I32(prism_decode_host_event(buf, written, &dec, &err_off), PRISM_OK, "decode ImeSetMarkedText ok");
  CHECK_EQ_I32(dec.text_utf16_len, 5, "decoded utf16_len == 5");
  uint16_t read_back[8];
  memset(read_back, 0, sizeof(read_back));
  CHECK_EQ_I32(prism_host_event_read_utf16(&dec, read_back, 8), PRISM_OK, "read_utf16 ok");
  CHECK(memcmp(read_back, u16_cjk_emoji, sizeof(u16_cjk_emoji)) == 0, "UTF-16 CJK+Emoji exact roundtrip");

  /* Non-zero trailing padding bytes at [66..71] must be rejected */
  for (int32_t pad = 66; pad < 72; pad++) {
    uint8_t bad[72];
    memcpy(bad, buf, 72);
    bad[pad] = 0x01;
    err_off = -1;
    CHECK_EQ_I32(prism_decode_host_event(bad, 72, &dec, &err_off), PRISM_ERR_NON_ZERO_PADDING, "trailing UTF-16 pad rejected");
    CHECK_EQ_I32(err_off, pad, "trailing pad err_off matches");
  }

  /* KeyEvent, ImeUpdateComposition, ImeInsertText, ClipboardPaste roundtrips */
  const uint16_t u16_z[1] = {0x007AU};
  prism_host_event_t ev_key = prism_event_key(
      PRISM_KEY_KIND_DOWN, PRISM_KEY_CODE_CHAR, 122, PRISM_MODIFIER_META, u16_z, 1);
  CHECK_EQ_I32(prism_encode_host_event_ex(&ev_key, buf, sizeof(buf), &written), PRISM_OK, "encode KeyEvent ok");
  CHECK_EQ_I32((int32_t)written, 64, "1 UTF-16 unit aligns to 64B");
  CHECK_EQ_I32(prism_decode_host_event(buf, written, &dec, &err_off), PRISM_OK, "decode KeyEvent ok");
  CHECK_EQ_I32(dec.click_count, 122, "KeyEvent key_arg == 'z'");

  prism_host_event_t ev_comp = prism_event_ime_update_composition(u16_cjk_emoji, 2, 2);
  CHECK_EQ_I32(prism_encode_host_event_ex(&ev_comp, buf, sizeof(buf), &written), PRISM_OK, "encode ImeUpdateComposition ok");
  CHECK_EQ_I32(prism_decode_host_event(buf, written, &dec, &err_off), PRISM_OK, "decode ImeUpdateComposition ok");

  prism_host_event_t ev_ins = prism_event_ime_insert_text(u16_cjk_emoji, 4, PRISM_IME_NO_REPLACEMENT, 0);
  CHECK_EQ_I32(prism_encode_host_event_ex(&ev_ins, buf, sizeof(buf), &written), PRISM_OK, "encode ImeInsertText ok");
  CHECK_EQ_I32(prism_decode_host_event(buf, written, &dec, &err_off), PRISM_OK, "decode ImeInsertText ok");

  prism_host_event_t ev_paste = prism_event_clipboard_paste(u16_cjk_emoji, 5);
  CHECK_EQ_I32(prism_encode_host_event_ex(&ev_paste, buf, sizeof(buf), &written), PRISM_OK, "encode ClipboardPaste ok");
  CHECK_EQ_I32(prism_decode_host_event(buf, written, &dec, &err_off), PRISM_OK, "decode ClipboardPaste ok");

  /* Negative validation: surrogate key_arg, bad workspace action, invalid replacement range, tag 23 */
  prism_host_event_t bad_key = prism_event_key(PRISM_KEY_KIND_DOWN, PRISM_KEY_CODE_CHAR, 0xD800, 0, NULL, 0);
  CHECK_EQ_I32(prism_encode_host_event_ex(&bad_key, buf, sizeof(buf), &written), PRISM_ERR_INVALID_VALUE, "surrogate key_arg rejected");
  prism_host_event_t bad_act = prism_event_workspace_action(PRISM_WORKSPACE_ACTION_MAX + 1, 0, 0);
  CHECK_EQ_I32(prism_encode_host_event(&bad_act, buf), PRISM_ERR_INVALID_ENUM_TAG, "invalid workspace action rejected");
  prism_host_event_t bad_rep = prism_event_ime_insert_text(u16_z, 1, PRISM_IME_NO_REPLACEMENT, 2);
  CHECK_EQ_I32(prism_encode_host_event_ex(&bad_rep, buf, sizeof(buf), &written), PRISM_ERR_INVALID_VALUE, "invalid replacement range rejected");
}

static int u16_equals_ascii(const uint16_t *u16, int32_t len, const char *ascii) {
  if (ascii == NULL) {
    return 0;
  }
  size_t want = strlen(ascii);
  if ((size_t)len != want) {
    return 0;
  }
  for (size_t i = 0; i < want; i++) {
    if (u16[i] != (uint16_t)(unsigned char)ascii[i]) {
      return 0;
    }
  }
  return 1;
}

static int u16_equals_units(
    const uint16_t *actual,
    int32_t actual_len,
    const uint16_t *expected,
    int32_t expected_len) {
  if (actual_len != expected_len) {
    return 0;
  }
  if (actual_len == 0) {
    return 1;
  }
  return memcmp(actual, expected, (size_t)actual_len * sizeof(uint16_t)) == 0;
}

static int32_t mw_send_and_ack(
    uint64_t wh,
    mw_win_ctx_t *ctx,
    const prism_host_event_t *ev) {
  int32_t rc = prism_bridge_window_dispatch_event(wh, ev);
  if (rc != PRISM_OK) {
    return rc;
  }
  return mw_commit_and_ack(wh, ctx, NULL);
}

/* ---- Test 17: Q-05 Interaction vtable, non-reentrant queries, boundaries & reentrancy ---- */

static void test_interaction_vtable_and_query_boundaries(void) {
  /* 1. Interaction vtable version & size validation */
  CHECK_EQ_I32(
      prism_spine_set_window_interaction_vtable(NULL),
      PRISM_ERR_INVALID_ARG,
      "NULL interaction vtable rejected");
  prism_window_interaction_vtable_t bad_ivt;
  memset(&bad_ivt, 0, sizeof(bad_ivt));
  bad_ivt.abi_version = 99U;
  bad_ivt.struct_size = (uint32_t)sizeof(bad_ivt);
  CHECK_EQ_I32(
      prism_spine_set_window_interaction_vtable(&bad_ivt),
      PRISM_ERR_UNSUPPORTED_VERSION,
      "bad interaction vtable version rejected");
  bad_ivt.abi_version = PRISM_WINDOW_INTERACTION_ABI_VERSION;
  bad_ivt.struct_size = 8U;
  CHECK_EQ_I32(
      prism_spine_set_window_interaction_vtable(&bad_ivt),
      PRISM_ERR_UNSUPPORTED_VERSION,
      "bad interaction vtable struct_size rejected");
  /* Restore standard multi-window router */
  CHECK_EQ_I32(prism_bridge_window_router_init(), PRISM_OK, "router reinit ok");

  /* 2. NULL out pointers & invalid/unknown handles rejected */
  prism_interaction_state_t ist;
  prism_ime_rect_result_t rres;
  prism_ime_substring_result_t sres;
  prism_workspace_snapshot_t snap;
  uint16_t u16_buf[32];

  CHECK_EQ_I32(
      prism_bridge_window_query_interaction_state(0ULL, NULL),
      PRISM_ERR_INVALID_ARG,
      "NULL interaction state out ptr rejected");
  CHECK_EQ_I32(
      prism_bridge_window_query_ime_rect_for_range(0ULL, 0, 1, NULL),
      PRISM_ERR_INVALID_ARG,
      "NULL ime rect out ptr rejected");
  CHECK_EQ_I32(
      prism_bridge_window_query_ime_substring(0ULL, 0, 1, NULL, u16_buf, 32),
      PRISM_ERR_INVALID_ARG,
      "NULL ime substring out_res rejected");
  CHECK_EQ_I32(
      prism_bridge_window_query_ime_substring(0ULL, 0, 1, &sres, u16_buf, -1),
      PRISM_ERR_INVALID_ARG,
      "negative ime substring cap rejected");
  CHECK_EQ_I32(
      prism_bridge_window_query_workspace_snapshot(0ULL, NULL),
      PRISM_ERR_INVALID_ARG,
      "NULL workspace snapshot out ptr rejected");
  CHECK_EQ_I32(
      prism_bridge_window_set_interaction_callbacks(0ULL, NULL),
      PRISM_ERR_INVALID_ARG,
      "invalid handle set_interaction_callbacks rejected");
  CHECK_EQ_I32(
      prism_bridge_window_set_interaction_callbacks(0x0000000100000099ULL, NULL),
      PRISM_ERR_WINDOW_NOT_REGISTERED,
      "unregistered handle set_interaction_callbacks rejected");

  prism_bridge_window_router_reset_stats();
  CHECK_EQ_I32(
      prism_bridge_window_set_platform(0ULL, PRISM_PLATFORM_MACOS),
      PRISM_ERR_STALE_WINDOW,
      "invalid handle set_platform rejected");
  CHECK_EQ_I32(
      prism_bridge_window_set_platform(0x0000000100000099ULL, -1),
      PRISM_ERR_INVALID_ARG,
      "invalid platform_tag -1 rejected");
  CHECK_EQ_I32(
      prism_bridge_window_set_platform(0x0000000100000099ULL, 2),
      PRISM_ERR_INVALID_ARG,
      "invalid platform_tag 2 rejected");
  CHECK_EQ_I32(
      prism_bridge_window_query_interaction_state(0x0000000100000099ULL, &ist),
      PRISM_ERR_STALE_WINDOW,
      "unknown handle query_interaction_state rejected");
  CHECK_EQ_I32(
      prism_bridge_window_query_ime_rect_for_range(0x0000000100000099ULL, 0, 1, &rres),
      PRISM_ERR_STALE_WINDOW,
      "unknown handle query_ime_rect_for_range rejected");
  CHECK_EQ_I32(
      prism_bridge_window_query_ime_substring(0x0000000100000099ULL, 0, 1, &sres, u16_buf, 32),
      PRISM_ERR_STALE_WINDOW,
      "unknown handle query_ime_substring rejected");
  CHECK_EQ_I32(
      prism_bridge_window_query_workspace_snapshot(0x0000000100000099ULL, &snap),
      PRISM_ERR_STALE_WINDOW,
      "unknown handle query_workspace_snapshot rejected");
  prism_window_router_stats_t rstats = prism_bridge_window_get_router_stats();
  CHECK_EQ_I32((int32_t)rstats.stale_handle_rejects, 5, "all 5 stale query rejects counted");

  /* 3. Non-workspace window returns PRISM_ERR_NOT_AVAILABLE on query_workspace_snapshot */
  mw_win_ctx_t cnt_ctx;
  mw_win_ctx_init(&cnt_ctx, 1);
  prism_window_callbacks_t cnt_cbs = mw_make_callbacks(&cnt_ctx);
  uint64_t wh_cnt = 0;
  CHECK_EQ_I32(
      prism_bridge_window_create(PRISM_APP_KIND_COUNTER, 400.0, 300.0, 1.0, &cnt_cbs, &wh_cnt),
      PRISM_OK,
      "create counter window");
  cnt_ctx.expected_handle = wh_cnt;
  CHECK_EQ_I32(prism_bridge_window_render_frame(wh_cnt), PRISM_OK, "render counter");
  CHECK_EQ_I32(mw_commit_and_ack(wh_cnt, &cnt_ctx, NULL), PRISM_OK, "ack counter");
  CHECK_EQ_I32(
      prism_bridge_window_query_workspace_snapshot(wh_cnt, &snap),
      PRISM_ERR_NOT_AVAILABLE,
      "counter window has no workspace snapshot");
  CHECK_EQ_I32(prism_bridge_window_destroy(wh_cnt), PRISM_OK, "destroy counter");
  CHECK_EQ_I32(mw_apply_teardown_staged(&cnt_ctx), PRISM_OK, "teardown counter");
  mw_win_ctx_deinit(&cnt_ctx);

  /* 4. Live workspace window: unfocused IME queries, INT32_MAX saturation, buffer-too-small,
        reentrancy from measure_text/caret_rect/clipboard_write, malformed UTF-16 events, disposed reject */
  mw_win_ctx_t ws_ctx;
  mw_win_ctx_init(&ws_ctx, 1);
  prism_window_callbacks_t ws_cbs = mw_make_callbacks(&ws_ctx);
  prism_window_interaction_callbacks_t ws_icbs = mw_make_interaction_callbacks(&ws_ctx);
  uint64_t wh_ws = 0;
  CHECK_EQ_I32(
      prism_bridge_window_create(PRISM_APP_KIND_WORKSPACE, 960.0, 600.0, 1.0, &ws_cbs, &wh_ws),
      PRISM_OK,
      "create workspace window for boundary tests");
  ws_ctx.expected_handle = wh_ws;
  CHECK_EQ_I32(
      prism_bridge_window_set_interaction_callbacks(wh_ws, &ws_icbs),
      PRISM_OK,
      "attach workspace interaction callbacks");

  /* Reentrancy during measure_text must reject all 5 new Q-05 query/config symbols */
  ws_ctx.inject_interaction_reentrancy_on_measure = 1;
  CHECK_EQ_I32(prism_bridge_window_render_frame(wh_ws), PRISM_OK, "workspace initial render");
  CHECK_EQ_I32(ws_ctx.interaction_reentrancy_count, 5, "all 5 Q-05 reentrancy probes ran in measure_text");
  for (int32_t i = 0; i < ws_ctx.interaction_reentrancy_count; i++) {
    CHECK_EQ_I32(
        ws_ctx.interaction_reentrancy_rcs[i],
        PRISM_ERR_REENTRANCY,
        "Q-05 query reentrancy in measure_text returns PRISM_ERR_REENTRANCY");
  }
  CHECK_EQ_I32(mw_commit_and_ack(wh_ws, &ws_ctx, NULL), PRISM_OK, "ack workspace initial frame");

  /* Unfocused editor -> query_ime_rect_for_range & query_ime_substring return valid == 0 */
  CHECK_EQ_I32(
      prism_bridge_window_query_ime_rect_for_range(wh_ws, 0, 2, &rres),
      PRISM_OK,
      "unfocused ime rect query ok");
  CHECK_EQ_I32(rres.valid, 0, "unfocused ime rect valid == 0");
  CHECK_EQ_I32(
      prism_bridge_window_query_ime_substring(wh_ws, 0, 2, &sres, u16_buf, 32),
      PRISM_OK,
      "unfocused ime substring query ok");
  CHECK_EQ_I32(sres.valid, 0, "unfocused ime substring valid == 0");

  /* Focus editor -> test buffer-too-small, INT32_MAX saturation, and caret_rect + clipboard reentrancy */
  prism_host_event_t ev_focus = prism_event_workspace_action(PRISM_WORKSPACE_ACTION_FOCUS_EDITOR, 0, 0);
  CHECK_EQ_I32(mw_send_and_ack(wh_ws, &ws_ctx, &ev_focus), PRISM_OK, "focus editor");

  CHECK_EQ_I32(
      prism_bridge_window_query_ime_substring(wh_ws, 2, INT32_MAX, &sres, u16_buf, 2),
      PRISM_ERR_BUFFER_TOO_SMALL,
      "small buffer returns BUFFER_TOO_SMALL");
  CHECK_EQ_I32(sres.valid, 1, "small buffer still reports valid == 1");
  CHECK_EQ_I32(sres.actual_start, 2, "INT32_MAX saturated start == 2");
  CHECK_EQ_I32(sres.actual_len, 3, "INT32_MAX saturated len == 3");
  CHECK_EQ_I32(sres.utf16_len, 3, "exact utf16_len == 3");

  memset(u16_buf, 0, sizeof(u16_buf));
  CHECK_EQ_I32(
      prism_bridge_window_query_ime_substring(wh_ws, 2, INT32_MAX, &sres, u16_buf, 32),
      PRISM_OK,
      "adequate buffer succeeds for INT32_MAX substring");
  CHECK(u16_equals_ascii(u16_buf, sres.utf16_len, "llo"), "saturated substring == 'llo'");

  CHECK_EQ_I32(
      prism_bridge_window_query_ime_rect_for_range(wh_ws, 2, INT32_MAX, &rres),
      PRISM_OK,
      "INT32_MAX range rect query ok");
  CHECK_EQ_I32(rres.valid, 1, "INT32_MAX range rect valid");
  CHECK_EQ_I32(rres.actual_start, 2, "INT32_MAX range rect start == 2");
  CHECK_EQ_I32(rres.actual_len, 3, "INT32_MAX range rect len == 3");
  CHECK(rres.world_rect.width > 0.0 && rres.world_rect.height > 0.0, "range rect positive size");

  /* Reentrancy inside synchronous caret_rect callback during query_interaction_state */
  ws_ctx.interaction_reentrancy_count = 0;
  ws_ctx.inject_interaction_reentrancy_on_caret = 1;
  CHECK_EQ_I32(
      prism_bridge_window_query_interaction_state(wh_ws, &ist),
      PRISM_OK,
      "query_interaction_state ok while injecting caret_rect reentrancy");
  CHECK_EQ_I32(ws_ctx.interaction_reentrancy_count, 5, "all 5 Q-05 probes ran in caret_rect");
  for (int32_t i = 0; i < ws_ctx.interaction_reentrancy_count; i++) {
    CHECK_EQ_I32(
        ws_ctx.interaction_reentrancy_rcs[i],
        PRISM_ERR_REENTRANCY,
        "Q-05 query reentrancy in caret_rect returns PRISM_ERR_REENTRANCY");
  }

  /* Reentrancy inside synchronous clipboard_write_utf16 callback during Cmd+A + Cmd+C */
  const uint16_t u16_a[1] = {0x0061U};
  const uint16_t u16_c[1] = {0x0063U};
  prism_host_event_t ev_sel_all = prism_event_key(
      PRISM_KEY_KIND_DOWN, PRISM_KEY_CODE_CHAR, 97, PRISM_MODIFIER_META, u16_a, 1);
  prism_host_event_t ev_copy = prism_event_key(
      PRISM_KEY_KIND_DOWN, PRISM_KEY_CODE_CHAR, 99, PRISM_MODIFIER_META, u16_c, 1);
  CHECK_EQ_I32(mw_send_and_ack(wh_ws, &ws_ctx, &ev_sel_all), PRISM_OK, "Cmd+A ok");
  ws_ctx.interaction_reentrancy_count = 0;
  ws_ctx.inject_interaction_reentrancy_on_clipboard = 1;
  CHECK_EQ_I32(mw_send_and_ack(wh_ws, &ws_ctx, &ev_copy), PRISM_OK, "Cmd+C ok");
  CHECK_EQ_I32(ws_ctx.interaction_reentrancy_count, 5, "all 5 Q-05 probes ran in clipboard_write");
  for (int32_t i = 0; i < ws_ctx.interaction_reentrancy_count; i++) {
    CHECK_EQ_I32(
        ws_ctx.interaction_reentrancy_rcs[i],
        PRISM_ERR_REENTRANCY,
        "Q-05 query reentrancy in clipboard_write returns PRISM_ERR_REENTRANCY");
  }

  /* Malformed variable-length UTF-16 events over live wire dispatch: clean reject & balanced RC */
  prism_bridge_rc_stats_t rc_before = prism_bridge_get_rc_stats();
  uint8_t valid_ime[72];
  size_t ime_written = 0;
  const uint16_t u16_hi[2] = {0x4E2DU, 0x6587U};
  prism_host_event_t ev_ime = prism_event_ime_insert_text(u16_hi, 2, PRISM_IME_NO_REPLACEMENT, 0);
  CHECK_EQ_I32(
      prism_encode_host_event_ex(&ev_ime, valid_ime, sizeof(valid_ime), &ime_written),
      PRISM_OK,
      "encode base ime event");
  CHECK_EQ_I32((int32_t)ime_written, 64, "2 UTF-16 units align to 64B");

  /* Non-zero trailing UTF-16 padding */
  uint8_t bad_pad[64];
  memcpy(bad_pad, valid_ime, 64);
  bad_pad[63] = 0x7FU;
  CHECK_EQ_I32(
      prism_bridge_window_dispatch_raw_event_bytes(wh_ws, bad_pad, 64),
      PRISM_ERR_NON_ZERO_PADDING,
      "live window rejects non-zero trailing UTF-16 pad");

  /* Unaligned length */
  CHECK_EQ_I32(
      prism_bridge_window_dispatch_raw_event_bytes(wh_ws, valid_ime, 60),
      PRISM_ERR_UNALIGNED_LENGTH,
      "live window rejects unaligned UTF-16 event");

  /* Truncated length */
  CHECK_EQ_I32(
      prism_bridge_window_dispatch_raw_event_bytes(wh_ws, valid_ime, 56),
      PRISM_ERR_TRUNCATED_PAYLOAD,
      "live window rejects truncated UTF-16 event");

  /* Invalid rep_start = -2 */
  uint8_t bad_rep[64];
  memcpy(bad_rep, valid_ime, 64);
  write_i32_le_buf(bad_rep + 16, -2);
  CHECK_EQ_I32(
      prism_bridge_window_dispatch_raw_event_bytes(wh_ws, bad_rep, 64),
      PRISM_ERR_INVALID_VALUE,
      "live window rejects rep_start == -2");

  prism_bridge_rc_stats_t rc_after = prism_bridge_get_rc_stats();
  CHECK(rc_after.live_bytes_count == 0, "zero leaked moonbit_bytes after malformed variable events");
  CHECK(rc_after.bytes_alloc_count - rc_before.bytes_alloc_count == 4, "4 raw allocs");
  CHECK(rc_after.bytes_decref_count - rc_before.bytes_decref_count == 4, "4 paired decrefs");

  /* Destroy window -> all 5 Q-05 symbols reject stale/disposed handle cleanly */
  CHECK_EQ_I32(prism_bridge_window_destroy(wh_ws), PRISM_OK, "destroy boundary workspace window");
  CHECK_EQ_I32(mw_apply_teardown_staged(&ws_ctx), PRISM_OK, "apply teardown");
  CHECK_EQ_I32(
      prism_bridge_window_set_platform(wh_ws, PRISM_PLATFORM_WINDOWS),
      PRISM_ERR_STALE_WINDOW,
      "disposed handle set_platform rejected");
  CHECK_EQ_I32(
      prism_bridge_window_query_interaction_state(wh_ws, &ist),
      PRISM_ERR_STALE_WINDOW,
      "disposed handle query_interaction_state rejected");
  CHECK_EQ_I32(
      prism_bridge_window_query_ime_rect_for_range(wh_ws, 0, 1, &rres),
      PRISM_ERR_STALE_WINDOW,
      "disposed handle query_ime_rect_for_range rejected");
  CHECK_EQ_I32(
      prism_bridge_window_query_ime_substring(wh_ws, 0, 1, &sres, u16_buf, 32),
      PRISM_ERR_STALE_WINDOW,
      "disposed handle query_ime_substring rejected");
  CHECK_EQ_I32(
      prism_bridge_window_query_workspace_snapshot(wh_ws, &snap),
      PRISM_ERR_STALE_WINDOW,
      "disposed handle query_workspace_snapshot rejected");

  prism_session_diagnostics_t diag;
  CHECK_EQ_I32(prism_bridge_window_get_diagnostics(wh_ws, &diag), PRISM_OK, "post-destroy diag ok");
  CHECK_EQ_I32(diag.focus_clean, 1, "focus_clean == 1");
  CHECK_EQ_I32(diag.registered_editors, 0, "registered_editors == 0");
  CHECK_EQ_I32(diag.is_window_strictly_clean, 1, "window strictly clean");
  CHECK_EQ_I32(diag.is_strictly_clean, 1, "session strictly clean");
  CHECK_EQ_I32((int32_t)ws_ctx.pool.active_count, 0, "pool drained");
  CHECK_EQ_I32(ws_ctx.native_objects_live, 0, "native objects drained");
  CHECK_EQ_I32(ws_ctx.wrong_handle_callbacks, 0, "0 wrong handles");
  CHECK_EQ_I32(prism_bridge_window_active_count(), 0, "0 active windows");
  CHECK_EQ_I32(prism_bridge_runtime_is_clean(), 1, "runtime clean");
  mw_win_ctx_deinit(&ws_ctx);
}

/* ---- Test 18: APP_KIND_WORKSPACE exact deterministic replay parity with VirtualHost (D-04) ---- */

static void test_workspace_deterministic_replay_parity(void) {
  mw_win_ctx_t ctx;
  mw_win_ctx_init(&ctx, 1);
  prism_window_callbacks_t cbs = mw_make_callbacks(&ctx);
  prism_window_interaction_callbacks_t icbs = mw_make_interaction_callbacks(&ctx);

  uint64_t wh = 0;
  CHECK_EQ_I32(
      prism_bridge_window_create(PRISM_APP_KIND_WORKSPACE, 960.0, 600.0, 1.0, &cbs, &wh),
      PRISM_OK,
      "create workspace window for deterministic parity replay");
  ctx.expected_handle = wh;
  CHECK_EQ_I32(
      prism_bridge_window_set_interaction_callbacks(wh, &icbs),
      PRISM_OK,
      "register interaction callbacks");
  CHECK_EQ_I32(prism_bridge_window_render_frame(wh), PRISM_OK, "initial workspace render");
  CHECK_EQ_I32(mw_commit_and_ack(wh, &ctx, NULL), PRISM_OK, "initial workspace ack");

  /* Exact 24-event workspace_core_trajectory() from src/app/workspace_test.mbt */
  const uint16_t u16_marked[4] = {0x4E2DU, 0x6587U, 0x62FCU, 0x97F3U}; /* CJK marked text */
  const uint16_t u16_world[2] = {0x4E16U, 0x754CU};                   /* CJK world */
  const uint16_t u16_rocket[2] = {0xD83DU, 0xDE80U};                  /* U+1F680 rocket */
  const uint16_t u16_a[1] = {0x0061U};
  const uint16_t u16_c[1] = {0x0063U};
  const uint16_t u16_v[1] = {0x0076U};
  const uint16_t u16_z[1] = {0x007AU};
  const uint16_t u16_expected_final[9] = {
      0x0048U, 0x0065U, 0x006CU, 0x006CU, 0x006FU,
      0x4E16U, 0x754CU, 0xD83DU, 0xDE80U}; /* Hello + CJK + U+1F680 */

  prism_host_event_t traj[24];
  traj[0] = prism_event_pointer_move(0, 224.0, 200.0, 0);
  traj[1] = prism_event_pointer_down(0, 224.0, 200.0, PRISM_MOUSE_BUTTON_LEFT, 1, 0);
  traj[2] = prism_event_pointer_move(0, -40.0, 200.0, 0);
  traj[3] = prism_event_pointer_move(0, 320.0, 200.0, 0);
  traj[4] = prism_event_pointer_up(0, 320.0, 200.0, PRISM_MOUSE_BUTTON_LEFT, 1, 0);
  traj[5] = prism_event_workspace_action(PRISM_WORKSPACE_ACTION_RESET_SPLIT, 0, 0);
  traj[6] = prism_event_workspace_action(PRISM_WORKSPACE_ACTION_TOGGLE_TREE_NODE, 2, 0);
  traj[7] = prism_event_workspace_action(PRISM_WORKSPACE_ACTION_FOCUS_EDITOR, 0, 0);
  traj[8] = prism_event_key(PRISM_KEY_KIND_DOWN, PRISM_KEY_CODE_END, 0, 0, NULL, 0);
  traj[9] = prism_event_ime_set_marked_text(u16_marked, 4, 0, 2, PRISM_IME_NO_REPLACEMENT, 0);
  traj[10] = prism_event_workspace_action(PRISM_WORKSPACE_ACTION_REORDER_ROWS, 0, 2);
  traj[11] = prism_event_workspace_action(PRISM_WORKSPACE_ACTION_SCROLL_TABLE_TO_ROW, 5000, 0);
  traj[12] = prism_event_workspace_action(PRISM_WORKSPACE_ACTION_SCROLL_TABLE_TO_ROW, 0, 0);
  traj[13] = prism_event_ime_insert_text(u16_world, 2, PRISM_IME_NO_REPLACEMENT, 0);
  traj[14] = prism_event_ime_insert_text(u16_rocket, 2, PRISM_IME_NO_REPLACEMENT, 0);
  traj[15] = prism_event_key(PRISM_KEY_KIND_DOWN, PRISM_KEY_CODE_CHAR, 97, PRISM_MODIFIER_META, u16_a, 1);
  traj[16] = prism_event_key(PRISM_KEY_KIND_DOWN, PRISM_KEY_CODE_CHAR, 99, PRISM_MODIFIER_META, u16_c, 1);
  traj[17] = prism_event_key(PRISM_KEY_KIND_DOWN, PRISM_KEY_CODE_END, 0, 0, NULL, 0);
  traj[18] = prism_event_key(PRISM_KEY_KIND_DOWN, PRISM_KEY_CODE_CHAR, 118, PRISM_MODIFIER_META, u16_v, 1);
  traj[19] = prism_event_key(PRISM_KEY_KIND_DOWN, PRISM_KEY_CODE_CHAR, 122, PRISM_MODIFIER_META, u16_z, 1);
  traj[20] = prism_event_workspace_action(PRISM_WORKSPACE_ACTION_OPEN_MODAL, 0, 0);
  traj[21] = prism_event_key(PRISM_KEY_KIND_DOWN, PRISM_KEY_CODE_TAB, 0, 0, NULL, 0);
  traj[22] = prism_event_key(PRISM_KEY_KIND_DOWN, PRISM_KEY_CODE_TAB, 0, 0, NULL, 0);
  traj[23] = prism_event_key(PRISM_KEY_KIND_DOWN, PRISM_KEY_CODE_ENTER, 0, 0, NULL, 0);

  for (size_t i = 0; i < 24; i++) {
    CHECK_EQ_I32(mw_send_and_ack(wh, &ctx, &traj[i]), PRISM_OK, "replay trajectory event ok");
  }

  prism_workspace_snapshot_t snap;
  prism_interaction_state_t ist;
  CHECK_EQ_I32(prism_bridge_window_query_workspace_snapshot(wh, &snap), PRISM_OK, "query final snapshot");
  CHECK_EQ_I32(prism_bridge_window_query_interaction_state(wh, &ist), PRISM_OK, "query final interaction state");

  /* Exact field-by-field parity with VirtualHost & MultiWindowVirtualHost (src/app/workspace_test.mbt) */
  CHECK_EQ_I32(snap.valid, 1, "snapshot valid == 1");
  CHECK(fabs(snap.split_first_size - 220.0) < 0.01, "split_first_size == 220.0");
  CHECK_EQ_I32(snap.tree_visible_count, 24, "tree_visible_count == 24");
  CHECK_EQ_I32(snap.table_item_count, 100000, "table_item_count == 100000");
  CHECK(snap.table_mounted_count > 0 && snap.table_mounted_count <= 25, "100k table_mounted_count bounded");
  CHECK_EQ_I32(snap.table_pinned_count, 1, "table_pinned_count == 1");
  CHECK(fabs(snap.table_scroll_y - 0.0) < 0.01, "table_scroll_y == 0.0");
  CHECK_EQ_I32(snap.active_row_key, 0, "active_row_key == 0");
  CHECK_EQ_I32(snap.active_row_index, 2, "active_row_index == 2");
  CHECK_EQ_I32(snap.active_row_mount_count, 1, "active_row_mount_count == 1 (zero unmount)");
  CHECK(u16_equals_ascii(snap.focused_key_utf16, snap.focused_key_utf16_len, "editor-row-0"), "focused_key == editor-row-0");
  CHECK(u16_equals_units(snap.editor_text_utf16, snap.editor_text_utf16_len, u16_expected_final, 9), "editor_text == Hello+CJK+U+1F680");
  CHECK(u16_equals_units(snap.editor_committed_utf16, snap.editor_committed_utf16_len, u16_expected_final, 9), "editor_committed_text == Hello+CJK+U+1F680");
  CHECK_EQ_I32(snap.editor_marked_utf16_len, 0, "editor_marked_text empty");
  CHECK_EQ_I32(snap.editor_sel_start, 9, "editor_sel_start == 9");
  CHECK_EQ_I32(snap.editor_sel_end, 9, "editor_sel_end == 9");
  CHECK_EQ_I32(snap.editor_has_marked, 0, "editor_has_marked == 0");
  CHECK_EQ_I32(snap.editor_visible_ime_underlines, 0, "editor_visible_ime_underlines == 0");
  CHECK_EQ_I32(snap.modal_open, 0, "modal_open == 0");
  CHECK_EQ_I32(snap.modal_confirm_count, 1, "modal_confirm_count == 1");
  CHECK_EQ_I32(snap.context_menu_open, 0, "context_menu_open == 0");
  CHECK(snap.active_scopes < 900, "active_scopes bounded");
  CHECK(snap.active_layout_nodes < 350, "active_layout_nodes bounded");
  CHECK(snap.active_scene_nodes < 400, "active_scene_nodes bounded");
  CHECK(snap.active_shaped_texts < 120, "active_shaped_texts bounded");

  CHECK_EQ_I32(ist.has_pointer_capture, 0, "no pointer capture");
  CHECK_EQ_I32(ist.captured_pointer_id, -1, "captured_pointer_id == -1");
  CHECK_EQ_I32(ist.cursor_kind, snap.cursor_kind, "InteractionState & WorkspaceSnapshot cursor match");
  CHECK(u16_equals_ascii(ist.focused_key_utf16, ist.focused_key_utf16_len, "editor-row-0"), "ist focused_key == editor-row-0");
  CHECK_EQ_I32(ist.has_focused_editor, 1, "has_focused_editor == 1");
  CHECK_EQ_I32(ist.has_marked_text, 0, "ist has_marked_text == 0");
  CHECK_EQ_I32(ist.selected_start, 9, "ist selected_start == 9");
  CHECK_EQ_I32(ist.selected_len, 0, "ist selected_len == 0");
  CHECK_EQ_I32(ist.ime_candidate_valid, 1, "ime_candidate_valid == 1");
  CHECK(ist.ime_candidate_rect.width > 0.0 && ist.ime_candidate_rect.height > 0.0, "ime_candidate_rect non-empty");
  CHECK_EQ_I32(ist.trap_depth, 0, "trap_depth == 0");

  /* Verify synchronous TextLayoutQuery and host clipboard callbacks were actively exercised */
  CHECK(ctx.caret_rect_calls > 0, "host caret_rect callback invoked");
  CHECK(ctx.selection_rects_calls > 0, "host selection_rects callback invoked");
  CHECK(ctx.clipboard_write_calls >= 1, "host clipboard_write_utf16 invoked");
  CHECK(ctx.clipboard_read_calls >= 1, "host clipboard_read_utf16 invoked");
  CHECK(u16_equals_units(ctx.clipboard_utf16, ctx.clipboard_utf16_len, u16_expected_final, 9),
        "host clipboard holds exact UTF-16 Hello+CJK+U+1F680");

  /* Clean zero-leak teardown */
  CHECK_EQ_I32(prism_bridge_window_destroy(wh), PRISM_OK, "destroy parity workspace window");
  CHECK_EQ_I32(mw_apply_teardown_staged(&ctx), PRISM_OK, "apply parity teardown");
  prism_session_diagnostics_t diag;
  CHECK_EQ_I32(prism_bridge_window_get_diagnostics(wh, &diag), PRISM_OK, "parity diag ok");
  CHECK_EQ_I32(diag.focus_clean, 1, "focus_clean == 1");
  CHECK_EQ_I32(diag.registered_editors, 0, "registered_editors == 0");
  CHECK_EQ_I32(diag.is_window_strictly_clean, 1, "window strictly clean");
  CHECK_EQ_I32(diag.is_strictly_clean, 1, "session strictly clean");
  CHECK_EQ_I32(ctx.decode_errors, 0, "0 decode errors");
  CHECK_EQ_I32(ctx.wrong_handle_callbacks, 0, "0 wrong handles");
  CHECK_EQ_I32((int32_t)ctx.pool.active_count, 0, "pool drained == 0");
  CHECK_EQ_I32(ctx.pool.violation_count, 0, "0 pool violations");
  CHECK_EQ_I32(ctx.native_objects_live, 0, "native objects drained == 0");
  CHECK_EQ_I32(prism_bridge_window_active_count(), 0, "0 active windows");
  CHECK_EQ_I32(prism_bridge_runtime_is_clean(), 1, "runtime clean");
  mw_win_ctx_deinit(&ctx);
}

/* ---- Test 19: Full C11 workspace interaction, IME, hit_test, 4K <1000px^2 blink & zero leak ---- */

static void test_workspace_full_interaction_ime_4k_blink_and_zero_leak(void) {
  mw_win_ctx_t ctx;
  mw_win_ctx_init(&ctx, 1);
  prism_window_callbacks_t cbs = mw_make_callbacks(&ctx);
  prism_window_interaction_callbacks_t icbs = mw_make_interaction_callbacks(&ctx);

  uint64_t wh = 0;
  CHECK_EQ_I32(
      prism_bridge_window_create(PRISM_APP_KIND_WORKSPACE, 960.0, 600.0, 1.0, &cbs, &wh),
      PRISM_OK,
      "create full workspace window");
  ctx.expected_handle = wh;
  CHECK_EQ_I32(
      prism_bridge_window_set_interaction_callbacks(wh, &icbs),
      PRISM_OK,
      "set interaction callbacks");
  CHECK_EQ_I32(prism_bridge_window_render_frame(wh), PRISM_OK, "render full workspace");
  CHECK_EQ_I32(mw_commit_and_ack(wh, &ctx, NULL), PRISM_OK, "ack full workspace");

  prism_workspace_snapshot_t snap;
  prism_interaction_state_t ist;
  CHECK_EQ_I32(prism_bridge_window_query_workspace_snapshot(wh, &snap), PRISM_OK, "s0");
  CHECK(fabs(snap.split_first_size - 220.0) < 0.01, "initial split 220");
  CHECK_EQ_I32(snap.tree_visible_count, 11, "initial tree visible 11");
  CHECK_EQ_I32(snap.table_item_count, 100000, "100k table items");
  CHECK(snap.table_mounted_count > 0 && snap.table_mounted_count <= 25, "100k mounted <= 25");

  /* 1. SplitPane off-window negative X drag + PointerCancel capture release (with pointer_id=1) */
  prism_host_event_t ev;
  ev = prism_event_pointer_move(1, 224.0, 200.0, 0);
  CHECK_EQ_I32(mw_send_and_ack(wh, &ctx, &ev), PRISM_OK, "hover divider");
  CHECK_EQ_I32(ctx.last_cursor, PRISM_CURSOR_RESIZE_EW, "FrameCommit cursor ResizeEW");
  CHECK_EQ_I32(prism_bridge_window_query_interaction_state(wh, &ist), PRISM_OK, "ist hover divider");
  CHECK_EQ_I32(ist.cursor_kind, PRISM_CURSOR_RESIZE_EW, "InteractionState cursor ResizeEW");
  CHECK_EQ_I32(prism_bridge_window_query_workspace_snapshot(wh, &snap), PRISM_OK, "snap hover divider");
  CHECK_EQ_I32(snap.cursor_kind, PRISM_CURSOR_RESIZE_EW, "WorkspaceSnapshot cursor ResizeEW");

  ev = prism_event_pointer_down(1, 224.0, 200.0, PRISM_MOUSE_BUTTON_LEFT, 1, 0);
  CHECK_EQ_I32(mw_send_and_ack(wh, &ctx, &ev), PRISM_OK, "divider down");
  CHECK_EQ_I32(prism_bridge_window_query_interaction_state(wh, &ist), PRISM_OK, "ist captured");
  CHECK_EQ_I32(ist.has_pointer_capture, 1, "pointer capture active");
  CHECK_EQ_I32(ist.captured_pointer_id, 1, "captured pointer_id == 1");

  ev = prism_event_pointer_move(1, -50.0, 200.0, 0);
  CHECK_EQ_I32(mw_send_and_ack(wh, &ctx, &ev), PRISM_OK, "drag off-window negative X");
  CHECK_EQ_I32(prism_bridge_window_query_workspace_snapshot(wh, &snap), PRISM_OK, "snap neg drag");
  CHECK(fabs(snap.split_first_size - 120.0) < 0.01, "split clamped at min 120");

  ev = prism_event_pointer_move(1, 310.0, 200.0, 0);
  CHECK_EQ_I32(mw_send_and_ack(wh, &ctx, &ev), PRISM_OK, "drag wider");
  CHECK_EQ_I32(prism_bridge_window_query_workspace_snapshot(wh, &snap), PRISM_OK, "snap wider");
  CHECK(fabs(snap.split_first_size - 306.0) < 0.01, "split at 306");

  ev = prism_event_pointer_up(1, 310.0, 200.0, PRISM_MOUSE_BUTTON_LEFT, 1, 0);
  CHECK_EQ_I32(mw_send_and_ack(wh, &ctx, &ev), PRISM_OK, "divider up");
  CHECK_EQ_I32(prism_bridge_window_query_interaction_state(wh, &ist), PRISM_OK, "ist uncaptured");
  CHECK_EQ_I32(ist.has_pointer_capture, 0, "capture released on up");

  ev = prism_event_pointer_down(1, 310.0, 200.0, PRISM_MOUSE_BUTTON_LEFT, 1, 0);
  CHECK_EQ_I32(mw_send_and_ack(wh, &ctx, &ev), PRISM_OK, "re-capture divider");
  CHECK_EQ_I32(prism_bridge_window_query_interaction_state(wh, &ist), PRISM_OK, "ist recaptured");
  CHECK_EQ_I32(ist.has_pointer_capture, 1, "re-captured");
  ev = prism_event_pointer_cancel(1);
  CHECK_EQ_I32(mw_send_and_ack(wh, &ctx, &ev), PRISM_OK, "PointerCancel");
  CHECK_EQ_I32(prism_bridge_window_query_interaction_state(wh, &ist), PRISM_OK, "ist canceled");
  CHECK_EQ_I32(ist.has_pointer_capture, 0, "capture released on PointerCancel");

  ev = prism_event_workspace_action(PRISM_WORKSPACE_ACTION_RESET_SPLIT, 0, 0);
  CHECK_EQ_I32(mw_send_and_ack(wh, &ctx, &ev), PRISM_OK, "reset split");

  /* 2. Stationary pointer wheel scroll switches cursor IBeam <-> PointingHand */
  ev = prism_event_pointer_move(1, 400.0, 82.0, 0);
  CHECK_EQ_I32(mw_send_and_ack(wh, &ctx, &ev), PRISM_OK, "hover editor cell");
  CHECK_EQ_I32(ctx.last_cursor, PRISM_CURSOR_IBEAM, "cursor IBeam over editor");

  ev = prism_event_pointer_wheel(1, 400.0, 82.0, 0.0, 36.0, 0);
  CHECK_EQ_I32(mw_send_and_ack(wh, &ctx, &ev), PRISM_OK, "wheel down 36px");
  CHECK_EQ_I32(ctx.last_cursor, PRISM_CURSOR_POINTING_HAND, "stationary cursor switched to PointingHand");
  CHECK_EQ_I32(prism_bridge_window_query_interaction_state(wh, &ist), PRISM_OK, "ist wheel");
  CHECK_EQ_I32(ist.cursor_kind, PRISM_CURSOR_POINTING_HAND, "ist cursor PointingHand");

  ev = prism_event_pointer_wheel(1, 400.0, 82.0, 0.0, -36.0, 0);
  CHECK_EQ_I32(mw_send_and_ack(wh, &ctx, &ev), PRISM_OK, "wheel up 36px");
  CHECK_EQ_I32(ctx.last_cursor, PRISM_CURSOR_IBEAM, "stationary cursor switched back to IBeam");

  /* Direct pointer click inside editor exercises synchronous hit_test_point callback */
  int32_t hits_before = ctx.hit_test_calls;
  ev = prism_event_pointer_down(1, 400.0, 82.0, PRISM_MOUSE_BUTTON_LEFT, 1, 0);
  CHECK_EQ_I32(mw_send_and_ack(wh, &ctx, &ev), PRISM_OK, "click inside editor down");
  ev = prism_event_pointer_up(1, 400.0, 82.0, PRISM_MOUSE_BUTTON_LEFT, 1, 0);
  CHECK_EQ_I32(mw_send_and_ack(wh, &ctx, &ev), PRISM_OK, "click inside editor up");
  CHECK(ctx.hit_test_calls > hits_before, "synchronous host hit_test_point callback invoked");

  /* 3. Tab ring & Modal FocusTrap + Escape restore */
  ev = prism_event_workspace_action(PRISM_WORKSPACE_ACTION_FOCUS_EDITOR, 0, 0);
  CHECK_EQ_I32(mw_send_and_ack(wh, &ctx, &ev), PRISM_OK, "focus editor");
  ev = prism_event_workspace_action(PRISM_WORKSPACE_ACTION_OPEN_MODAL, 0, 0);
  CHECK_EQ_I32(mw_send_and_ack(wh, &ctx, &ev), PRISM_OK, "open modal");
  CHECK_EQ_I32(prism_bridge_window_query_interaction_state(wh, &ist), PRISM_OK, "ist modal");
  CHECK_EQ_I32(ist.trap_depth, 1, "FocusTrap depth == 1");
  CHECK(u16_equals_ascii(ist.focused_key_utf16, ist.focused_key_utf16_len, "modal-confirm"), "modal focused");
  ev = prism_event_key(PRISM_KEY_KIND_DOWN, PRISM_KEY_CODE_TAB, 0, 0, NULL, 0);
  CHECK_EQ_I32(mw_send_and_ack(wh, &ctx, &ev), PRISM_OK, "Tab inside FocusTrap 1");
  CHECK_EQ_I32(prism_bridge_window_query_interaction_state(wh, &ist), PRISM_OK, "ist modal tab 1");
  CHECK(u16_equals_ascii(ist.focused_key_utf16, ist.focused_key_utf16_len, "modal-cancel"), "modal-cancel focused");
  CHECK_EQ_I32(mw_send_and_ack(wh, &ctx, &ev), PRISM_OK, "Tab inside FocusTrap 2 wraps");
  CHECK_EQ_I32(prism_bridge_window_query_interaction_state(wh, &ist), PRISM_OK, "ist modal tab 2");
  CHECK(u16_equals_ascii(ist.focused_key_utf16, ist.focused_key_utf16_len, "modal-confirm"), "wrapped to modal-confirm");
  ev = prism_event_key(PRISM_KEY_KIND_DOWN, PRISM_KEY_CODE_ESCAPE, 0, 0, NULL, 0);
  CHECK_EQ_I32(mw_send_and_ack(wh, &ctx, &ev), PRISM_OK, "Escape closes modal");
  CHECK_EQ_I32(prism_bridge_window_query_interaction_state(wh, &ist), PRISM_OK, "ist restored");
  CHECK_EQ_I32(ist.trap_depth, 0, "trap_depth == 0");
  CHECK(u16_equals_ascii(ist.focused_key_utf16, ist.focused_key_utf16_len, "editor-row-0"), "focus restored to editor-row-0");

  /* 4. Right-click ContextMenu open & select "pin-row" */
  ev = prism_event_pointer_down(1, 400.0, 118.0, PRISM_MOUSE_BUTTON_RIGHT, 1, 0);
  CHECK_EQ_I32(mw_send_and_ack(wh, &ctx, &ev), PRISM_OK, "right down");
  ev = prism_event_pointer_up(1, 400.0, 118.0, PRISM_MOUSE_BUTTON_RIGHT, 1, 0);
  CHECK_EQ_I32(mw_send_and_ack(wh, &ctx, &ev), PRISM_OK, "right up");
  CHECK_EQ_I32(prism_bridge_window_query_workspace_snapshot(wh, &snap), PRISM_OK, "snap menu open");
  CHECK_EQ_I32(snap.context_menu_open, 1, "context menu open");
  ev = prism_event_pointer_down(1, 416.0, 134.0, PRISM_MOUSE_BUTTON_LEFT, 1, 0);
  CHECK_EQ_I32(mw_send_and_ack(wh, &ctx, &ev), PRISM_OK, "click menu item down");
  ev = prism_event_pointer_up(1, 416.0, 134.0, PRISM_MOUSE_BUTTON_LEFT, 1, 0);
  CHECK_EQ_I32(mw_send_and_ack(wh, &ctx, &ev), PRISM_OK, "click menu item up");
  CHECK_EQ_I32(prism_bridge_window_query_workspace_snapshot(wh, &snap), PRISM_OK, "snap menu selected");
  CHECK_EQ_I32(snap.context_menu_open, 0, "context menu closed");
  CHECK(u16_equals_ascii(snap.last_menu_action_utf16, snap.last_menu_action_utf16_len, "pin-row"), "menu action pin-row");

  /* 5. Nested scroll IME composition + scroll coordinate shift + reorder + offscreen 100k bounds */
  ev = prism_event_workspace_action(PRISM_WORKSPACE_ACTION_FOCUS_EDITOR, 0, 0);
  CHECK_EQ_I32(mw_send_and_ack(wh, &ctx, &ev), PRISM_OK, "re-focus editor");
  ev = prism_event_key(PRISM_KEY_KIND_DOWN, PRISM_KEY_CODE_END, 0, 0, NULL, 0);
  CHECK_EQ_I32(mw_send_and_ack(wh, &ctx, &ev), PRISM_OK, "End key");

  const uint16_t u16_marked[4] = {0x4E2DU, 0x6587U, 0x62FCU, 0x97F3U}; /* CJK marked */
  const uint16_t u16_world[2] = {0x4E16U, 0x754CU};                   /* CJK world */
  const uint16_t u16_rocket[2] = {0xD83DU, 0xDE80U};                  /* U+1F680 rocket */
  const uint16_t u16_party[2] = {0xD83CU, 0xDF89U};                   /* U+1F389 party */
  const uint16_t u16_hello_world_rocket[9] = {
      0x0048U, 0x0065U, 0x006CU, 0x006CU, 0x006FU,
      0x4E16U, 0x754CU, 0xD83DU, 0xDE80U};
  const uint16_t u16_hello_world[7] = {
      0x0048U, 0x0065U, 0x006CU, 0x006CU, 0x006FU, 0x4E16U, 0x754CU};
  const uint16_t u16_hello_world_party[9] = {
      0x0048U, 0x0065U, 0x006CU, 0x006CU, 0x006FU,
      0x4E16U, 0x754CU, 0xD83CU, 0xDF89U};
  const uint16_t u16_z[1] = {0x007AU};
  const uint16_t u16_a[1] = {0x0061U};
  const uint16_t u16_c[1] = {0x0063U};
  const uint16_t u16_v[1] = {0x0076U};

  ev = prism_event_ime_set_marked_text(u16_marked, 4, 0, 2, PRISM_IME_NO_REPLACEMENT, 0);
  CHECK_EQ_I32(mw_send_and_ack(wh, &ctx, &ev), PRISM_OK, "setMarkedText");

  prism_ime_substring_result_t sres;
  uint16_t sub_buf[16];
  CHECK_EQ_I32(
      prism_bridge_window_query_ime_substring(wh, 5, 4, &sres, sub_buf, 16),
      PRISM_OK,
      "query_ime_substring(5,4)");
  CHECK_EQ_I32(sres.valid, 1, "substring valid");
  CHECK(u16_equals_units(sub_buf, sres.utf16_len, u16_marked, 4), "substring == CJK marked");

  prism_interaction_state_t ist_before;
  prism_ime_rect_result_t r_before;
  CHECK_EQ_I32(prism_bridge_window_query_interaction_state(wh, &ist_before), PRISM_OK, "ist before scroll");
  CHECK_EQ_I32(prism_bridge_window_query_ime_rect_for_range(wh, 5, 4, &r_before), PRISM_OK, "rect before scroll");
  CHECK_EQ_I32(ist_before.ime_candidate_valid, 1, "candidate valid before scroll");
  CHECK_EQ_I32(r_before.valid, 1, "range rect valid before scroll");

  /* Scroll outer table +20px -> candidate & range rect shift by exactly -20.0px */
  ev = prism_event_pointer_wheel(1, 400.0, 82.0, 0.0, 20.0, 0);
  CHECK_EQ_I32(mw_send_and_ack(wh, &ctx, &ev), PRISM_OK, "scroll +20px");
  prism_interaction_state_t ist_after;
  prism_ime_rect_result_t r_after;
  CHECK_EQ_I32(prism_bridge_window_query_interaction_state(wh, &ist_after), PRISM_OK, "ist after scroll");
  CHECK_EQ_I32(prism_bridge_window_query_ime_rect_for_range(wh, 5, 4, &r_after), PRISM_OK, "rect after scroll");
  CHECK(fabs((ist_before.ime_candidate_rect.y - ist_after.ime_candidate_rect.y) - 20.0) < 0.01,
        "candidate rect shifted -20px on scroll");
  CHECK(fabs((r_before.world_rect.y - r_after.world_rect.y) - 20.0) < 0.01,
        "range rect shifted -20px on scroll");

  ev = prism_event_pointer_wheel(1, 400.0, 82.0, 0.0, -20.0, 0);
  CHECK_EQ_I32(mw_send_and_ack(wh, &ctx, &ev), PRISM_OK, "scroll back -20px");

  /* Reorder row 0 -> 2 during composition: zero unmount & +72px shift */
  ev = prism_event_workspace_action(PRISM_WORKSPACE_ACTION_REORDER_ROWS, 0, 2);
  CHECK_EQ_I32(mw_send_and_ack(wh, &ctx, &ev), PRISM_OK, "reorder 0 -> 2");
  CHECK_EQ_I32(prism_bridge_window_query_workspace_snapshot(wh, &snap), PRISM_OK, "snap reordered");
  CHECK_EQ_I32(snap.active_row_index, 2, "active row index == 2");
  CHECK_EQ_I32(snap.active_row_mount_count, 1, "zero unmount on reorder");
  CHECK_EQ_I32(snap.editor_has_marked, 1, "marked text preserved on reorder");
  CHECK(u16_equals_units(snap.editor_marked_utf16, snap.editor_marked_utf16_len, u16_marked, 4), "marked text intact");
  prism_interaction_state_t ist_reord;
  CHECK_EQ_I32(prism_bridge_window_query_interaction_state(wh, &ist_reord), PRISM_OK, "ist reordered");
  CHECK(fabs((ist_reord.ime_candidate_rect.y - ist_before.ime_candidate_rect.y) - 72.0) < 0.01,
        "candidate rect shifted +72px on reorder");

  /* Scroll to row 5000 offscreen -> constant 100k bounds + composition preserved -> scroll back */
  ev = prism_event_workspace_action(PRISM_WORKSPACE_ACTION_SCROLL_TABLE_TO_ROW, 5000, 0);
  CHECK_EQ_I32(mw_send_and_ack(wh, &ctx, &ev), PRISM_OK, "scroll offscreen to row 5000");
  CHECK_EQ_I32(prism_bridge_window_query_workspace_snapshot(wh, &snap), PRISM_OK, "snap offscreen");
  CHECK(snap.table_scroll_y >= 179000.0, "scrolled offscreen");
  CHECK(snap.table_mounted_count <= 25, "offscreen mounted <= 25");
  CHECK(snap.active_scopes < 950, "offscreen active_scopes bounded");
  CHECK(snap.active_layout_nodes < 380, "offscreen active_layout_nodes bounded");
  CHECK(snap.active_scene_nodes < 430, "offscreen active_scene_nodes bounded");
  CHECK(snap.active_shaped_texts < 130, "offscreen active_shaped_texts bounded");
  CHECK_EQ_I32(snap.active_row_mount_count, 1, "pinned row never unmounted offscreen");
  CHECK_EQ_I32(snap.editor_has_marked, 1, "composition alive offscreen");

  ev = prism_event_workspace_action(PRISM_WORKSPACE_ACTION_SCROLL_TABLE_TO_ROW, 0, 0);
  CHECK_EQ_I32(mw_send_and_ack(wh, &ctx, &ev), PRISM_OK, "scroll back to row 0");
  CHECK_EQ_I32(prism_bridge_window_query_workspace_snapshot(wh, &snap), PRISM_OK, "snap back");
  CHECK_EQ_I32(snap.editor_has_marked, 1, "composition intact after return");

  /* Commit Chinese + Emoji + Copy/Paste + Cmd+Z vs Windows Ctrl+Z */
  ev = prism_event_ime_insert_text(u16_world, 2, PRISM_IME_NO_REPLACEMENT, 0);
  CHECK_EQ_I32(mw_send_and_ack(wh, &ctx, &ev), PRISM_OK, "commit CJK world");
  ev = prism_event_ime_insert_text(u16_rocket, 2, PRISM_IME_NO_REPLACEMENT, 0);
  CHECK_EQ_I32(mw_send_and_ack(wh, &ctx, &ev), PRISM_OK, "insert U+1F680");
  ev = prism_event_key(PRISM_KEY_KIND_DOWN, PRISM_KEY_CODE_CHAR, 97, PRISM_MODIFIER_META, u16_a, 1);
  CHECK_EQ_I32(mw_send_and_ack(wh, &ctx, &ev), PRISM_OK, "Cmd+A");
  ev = prism_event_key(PRISM_KEY_KIND_DOWN, PRISM_KEY_CODE_CHAR, 99, PRISM_MODIFIER_META, u16_c, 1);
  CHECK_EQ_I32(mw_send_and_ack(wh, &ctx, &ev), PRISM_OK, "Cmd+C");
  ev = prism_event_key(PRISM_KEY_KIND_DOWN, PRISM_KEY_CODE_END, 0, 0, NULL, 0);
  CHECK_EQ_I32(mw_send_and_ack(wh, &ctx, &ev), PRISM_OK, "End");
  ev = prism_event_key(PRISM_KEY_KIND_DOWN, PRISM_KEY_CODE_CHAR, 118, PRISM_MODIFIER_META, u16_v, 1);
  CHECK_EQ_I32(mw_send_and_ack(wh, &ctx, &ev), PRISM_OK, "Cmd+V");
  ev = prism_event_key(PRISM_KEY_KIND_DOWN, PRISM_KEY_CODE_CHAR, 122, PRISM_MODIFIER_META, u16_z, 1);
  CHECK_EQ_I32(mw_send_and_ack(wh, &ctx, &ev), PRISM_OK, "Cmd+Z");
  CHECK_EQ_I32(prism_bridge_window_query_workspace_snapshot(wh, &snap), PRISM_OK, "snap after Cmd+Z");
  CHECK(u16_equals_units(snap.editor_text_utf16, snap.editor_text_utf16_len, u16_hello_world_rocket, 9),
        "Cmd+Z restored Hello+CJK+U+1F680");

  /* Switch platform to Windows -> Meta+Z ignored, Ctrl+Z undoes rocket, external clipboard paste works */
  CHECK_EQ_I32(prism_bridge_window_set_platform(wh, PRISM_PLATFORM_WINDOWS), PRISM_OK, "set Windows platform");
  ev = prism_event_key(PRISM_KEY_KIND_DOWN, PRISM_KEY_CODE_CHAR, 122, PRISM_MODIFIER_META, u16_z, 1);
  CHECK_EQ_I32(mw_send_and_ack(wh, &ctx, &ev), PRISM_OK, "Meta+Z on Windows ignored");
  CHECK_EQ_I32(prism_bridge_window_query_workspace_snapshot(wh, &snap), PRISM_OK, "snap Meta+Z ignored");
  CHECK(u16_equals_units(snap.editor_text_utf16, snap.editor_text_utf16_len, u16_hello_world_rocket, 9),
        "Meta+Z did not undo on Windows");

  ev = prism_event_key(PRISM_KEY_KIND_DOWN, PRISM_KEY_CODE_CHAR, 122, PRISM_MODIFIER_CTRL, u16_z, 1);
  CHECK_EQ_I32(mw_send_and_ack(wh, &ctx, &ev), PRISM_OK, "Ctrl+Z on Windows undoes");
  CHECK_EQ_I32(prism_bridge_window_query_workspace_snapshot(wh, &snap), PRISM_OK, "snap Ctrl+Z");
  CHECK(u16_equals_units(snap.editor_text_utf16, snap.editor_text_utf16_len, u16_hello_world, 7),
        "Ctrl+Z restored Hello+CJK");

  /* Inject external UTF-16 clipboard contents into host and press Ctrl+V */
  free(ctx.clipboard_utf16);
  ctx.clipboard_utf16 = (uint16_t *)malloc(2 * sizeof(uint16_t));
  CHECK(ctx.clipboard_utf16 != NULL, "alloc external clipboard");
  memcpy(ctx.clipboard_utf16, u16_party, 2 * sizeof(uint16_t));
  ctx.clipboard_utf16_len = 2;
  ctx.has_clipboard_text = 1;
  ev = prism_event_key(PRISM_KEY_KIND_DOWN, PRISM_KEY_CODE_CHAR, 118, PRISM_MODIFIER_CTRL, u16_v, 1);
  CHECK_EQ_I32(mw_send_and_ack(wh, &ctx, &ev), PRISM_OK, "Ctrl+V reads host clipboard");
  CHECK_EQ_I32(prism_bridge_window_query_workspace_snapshot(wh, &snap), PRISM_OK, "snap external paste");
  CHECK(u16_equals_units(snap.editor_text_utf16, snap.editor_text_utf16_len, u16_hello_world_party, 9),
        "Ctrl+V pasted external U+1F389 from host clipboard callback");

  /* 6. 4K (3840x2160 @ 2.0x) Resize + CaretBlinkTick micro-damage < 1000 px^2 & 0 text_measure_calls */
  ev = prism_event_resize(3840.0, 2160.0, 2.0);
  CHECK_EQ_I32(mw_send_and_ack(wh, &ctx, &ev), PRISM_OK, "resize 4K @ 2.0x");
  prism_frame_stats_t stats;
  CHECK_EQ_I32(prism_bridge_window_get_last_stats(wh, &stats), PRISM_OK, "4K resize stats");
  CHECK(stats.text_measure_calls > 0, "DPI scale change remeasured texts");

  ev = prism_event_idle_tick();
  CHECK_EQ_I32(mw_send_and_ack(wh, &ctx, &ev), PRISM_OK, "idle tick after 4K resize");
  CHECK((ctx.last_flags & PRISM_FRAME_FLAG_IS_NOOP) != 0, "4K idle frame is_noop");

  int32_t host_measures_before_blink = ctx.measure_calls;
  ev = prism_event_caret_blink_tick();
  CHECK_EQ_I32(mw_send_and_ack(wh, &ctx, &ev), PRISM_OK, "4K caret blink OFF");
  CHECK_EQ_I32(prism_bridge_window_get_last_stats(wh, &stats), PRISM_OK, "blink OFF stats");
  CHECK((ctx.last_flags & PRISM_FRAME_FLAG_IS_NOOP) == 0, "blink OFF not noop");
  CHECK_EQ_I32(stats.layout_patches, 0, "blink OFF 0 layout patches");
  CHECK_EQ_I32(stats.text_measure_calls, 0, "blink OFF 0 text_measure_calls");
  CHECK_EQ_I32(ctx.measure_calls, host_measures_before_blink, "blink OFF 0 host measure_text calls");
  CHECK_EQ_I32(stats.damage_rect_count, 1, "blink OFF 1 damage rect");
  CHECK(stats.damage_area > 0.0 && stats.damage_area < 1000.0, "blink OFF stats damage < 1000 px^2");
  CHECK(ctx.last_damage_area > 0.0 && ctx.last_damage_area < 1000.0, "blink OFF wire damage < 1000 px^2");
  CHECK_EQ_I32(prism_bridge_window_query_workspace_snapshot(wh, &snap), PRISM_OK, "snap blink OFF");
  CHECK_EQ_I32(snap.editor_caret_visible, 0, "caret invisible");

  CHECK_EQ_I32(mw_send_and_ack(wh, &ctx, &ev), PRISM_OK, "4K caret blink ON");
  CHECK_EQ_I32(prism_bridge_window_get_last_stats(wh, &stats), PRISM_OK, "blink ON stats");
  CHECK_EQ_I32(stats.layout_patches, 0, "blink ON 0 layout patches");
  CHECK_EQ_I32(stats.text_measure_calls, 0, "blink ON 0 text_measure_calls");
  CHECK_EQ_I32(ctx.measure_calls, host_measures_before_blink, "blink ON 0 host measure_text calls");
  CHECK_EQ_I32(stats.damage_rect_count, 1, "blink ON 1 damage rect");
  CHECK(stats.damage_area > 0.0 && stats.damage_area < 1000.0, "blink ON stats damage < 1000 px^2");
  CHECK(ctx.last_damage_area > 0.0 && ctx.last_damage_area < 1000.0, "blink ON wire damage < 1000 px^2");
  CHECK_EQ_I32(prism_bridge_window_query_workspace_snapshot(wh, &snap), PRISM_OK, "snap blink ON");
  CHECK_EQ_I32(snap.editor_caret_visible, 1, "caret visible");

  /* 7. PointerLeaveViewport clears hover -> Arrow */
  ev = prism_event_pointer_leave_viewport(1);
  CHECK_EQ_I32(mw_send_and_ack(wh, &ctx, &ev), PRISM_OK, "pointer leave viewport");
  CHECK_EQ_I32(ctx.last_cursor, PRISM_CURSOR_ARROW, "leave restored Arrow");

  /* 8. Strict zero-leak teardown */
  CHECK_EQ_I32(prism_bridge_window_destroy(wh), PRISM_OK, "destroy full workspace window");
  CHECK_EQ_I32(mw_apply_teardown_staged(&ctx), PRISM_OK, "apply full workspace teardown");
  prism_session_diagnostics_t diag;
  CHECK_EQ_I32(prism_bridge_window_get_diagnostics(wh, &diag), PRISM_OK, "final diag ok");
  CHECK_EQ_I32(diag.delta_clean, 1, "delta_clean == 1");
  CHECK_EQ_I32(diag.layout_clean, 1, "layout_clean == 1");
  CHECK_EQ_I32(diag.scene_strictly_clean, 1, "scene_strictly_clean == 1");
  CHECK_EQ_I32(diag.router_strictly_clean, 1, "router_strictly_clean == 1");
  CHECK_EQ_I32(diag.focus_clean, 1, "focus_clean == 1");
  CHECK_EQ_I32(diag.registered_editors, 0, "registered_editors == 0");
  CHECK_EQ_I32(diag.registered_node_cursors, 0, "registered_node_cursors == 0");
  CHECK_EQ_I32(diag.is_window_strictly_clean, 1, "is_window_strictly_clean == 1");
  CHECK_EQ_I32(diag.is_strictly_clean, 1, "is_strictly_clean == 1");
  CHECK_EQ_I32(ctx.decode_errors, 0, "0 decode errors");
  CHECK_EQ_I32(ctx.wrong_handle_callbacks, 0, "0 wrong handles");
  CHECK_EQ_I32((int32_t)ctx.pool.active_count, 0, "pool active_count == 0");
  CHECK_EQ_I32(ctx.pool.violation_count, 0, "0 pool violations");
  CHECK_EQ_I32(ctx.native_objects_live, 0, "native objects live == 0");
  CHECK_EQ_I32(prism_bridge_window_active_count(), 0, "0 active windows");
  CHECK_EQ_I32(prism_bridge_runtime_is_clean(), 1, "runtime clean");
  mw_win_ctx_deinit(&ctx);
}

/* ---- Q-06 Accessibility C11 test harness & roundtrip suite (Tests 20..23) ---- */

typedef struct test_a11y_ctx {
  uint64_t expected_handle;
  prism_a11y_tree_t tree;
  int32_t wrong_handle_count;
  int32_t apply_errors;
  int32_t callback_count;
  int32_t probe_reentrancy;
  int32_t reentrancy_rcs[4];
  int32_t reentrancy_count;
  int32_t hook_resets;
  int32_t hook_upserts;
  int32_t hook_removes;
  int32_t focus_events_prev[64];
  int32_t focus_events_curr[64];
  int32_t focus_event_count;
  int32_t modal_event_count;
  uint8_t *last_update_copy;
  size_t last_update_len;
} test_a11y_ctx_t;

static void a11y_hook_reset(void *ud) {
  test_a11y_ctx_t *a = (test_a11y_ctx_t *)ud;
  a->hook_resets += 1;
}

static void a11y_hook_upsert(void *ud, const prism_a11y_node_t *node, int32_t is_new) {
  (void)node;
  (void)is_new;
  test_a11y_ctx_t *a = (test_a11y_ctx_t *)ud;
  a->hook_upserts += 1;
}

static void a11y_hook_remove(void *ud, int32_t node_id) {
  (void)node_id;
  test_a11y_ctx_t *a = (test_a11y_ctx_t *)ud;
  a->hook_removes += 1;
}

static void a11y_hook_focus(void *ud, int32_t prev_id, int32_t curr_id) {
  test_a11y_ctx_t *a = (test_a11y_ctx_t *)ud;
  if (a->focus_event_count < 64) {
    a->focus_events_prev[a->focus_event_count] = prev_id;
    a->focus_events_curr[a->focus_event_count] = curr_id;
    a->focus_event_count += 1;
  }
}

static void a11y_hook_modal(void *ud, int32_t prev_id, int32_t curr_id) {
  (void)prev_id;
  (void)curr_id;
  test_a11y_ctx_t *a = (test_a11y_ctx_t *)ud;
  a->modal_event_count += 1;
}

static void test_a11y_ctx_init(test_a11y_ctx_t *a) {
  memset(a, 0, sizeof(*a));
  prism_a11y_tree_hooks_t hooks;
  memset(&hooks, 0, sizeof(hooks));
  hooks.user_data = a;
  hooks.on_tree_reset = a11y_hook_reset;
  hooks.on_node_upsert = a11y_hook_upsert;
  hooks.on_node_remove = a11y_hook_remove;
  hooks.on_focus_changed = a11y_hook_focus;
  hooks.on_modal_changed = a11y_hook_modal;
  prism_a11y_tree_init(&a->tree, &hooks);
}

static void test_a11y_ctx_deinit(test_a11y_ctx_t *a) {
  prism_a11y_tree_destroy(&a->tree);
  free(a->last_update_copy);
  a->last_update_copy = NULL;
  a->last_update_len = 0;
}

static void test_cb_on_a11y_update(
    void *user_data,
    uint64_t window_handle,
    const uint8_t *update_bytes,
    int32_t update_len) {
  test_a11y_ctx_t *a = (test_a11y_ctx_t *)user_data;
  a->callback_count += 1;
  if (a->expected_handle != 0ULL && window_handle != a->expected_handle) {
    a->wrong_handle_count += 1;
    return;
  }
  if (a->probe_reentrancy) {
    a->probe_reentrancy = 0;
    a->reentrancy_count = 0;
    prism_host_event_t idle = prism_event_idle_tick();
    a->reentrancy_rcs[a->reentrancy_count++] = prism_bridge_window_render_frame(window_handle);
    a->reentrancy_rcs[a->reentrancy_count++] = prism_bridge_window_dispatch_event(window_handle, &idle);
    a->reentrancy_rcs[a->reentrancy_count++] = prism_bridge_window_request_a11y_full_reset(window_handle);
    a->reentrancy_rcs[a->reentrancy_count++] = prism_bridge_window_destroy(window_handle);
  }
  if (update_len > 0 && update_bytes != NULL) {
    uint8_t *copy = (uint8_t *)malloc((size_t)update_len);
    if (copy != NULL) {
      memcpy(copy, update_bytes, (size_t)update_len);
      free(a->last_update_copy);
      a->last_update_copy = copy;
      a->last_update_len = (size_t)update_len;
    }
  }
  int32_t err_off = -1;
  int32_t rc = prism_a11y_tree_apply_bytes(
      &a->tree, update_bytes, (update_len > 0) ? (size_t)update_len : 0U, &err_off);
  if (rc != PRISM_OK) {
    a->apply_errors += 1;
  }
}

static void test_wr_i32_le(uint8_t *p, int32_t v) {
  uint32_t u;
  memcpy(&u, &v, sizeof(u));
  p[0] = (uint8_t)(u & 0xFFU);
  p[1] = (uint8_t)((u >> 8) & 0xFFU);
  p[2] = (uint8_t)((u >> 16) & 0xFFU);
  p[3] = (uint8_t)((u >> 24) & 0xFFU);
}

static void test_wr_u64_le(uint8_t *p, uint64_t v) {
  for (int i = 0; i < 8; i++) {
    p[i] = (uint8_t)((v >> (i * 8)) & 0xFFU);
  }
}

/* ---- Test 20: C11 A11yAction & A11yUpdate codec + adversarial mutation checks ---- */

static void test_a11y_wire_codec_and_adversarial_packets(void) {
  /* 1. A11y vtable validation */
  CHECK_EQ_I32(
      prism_spine_set_window_a11y_vtable(NULL),
      PRISM_ERR_INVALID_ARG,
      "NULL a11y vtable rejected");
  prism_window_a11y_vtable_t bad_avt;
  memset(&bad_avt, 0, sizeof(bad_avt));
  bad_avt.abi_version = 42U;
  bad_avt.struct_size = (uint32_t)sizeof(bad_avt);
  CHECK_EQ_I32(
      prism_spine_set_window_a11y_vtable(&bad_avt),
      PRISM_ERR_UNSUPPORTED_VERSION,
      "bad a11y vtable version rejected");
  bad_avt.abi_version = PRISM_WINDOW_A11Y_ABI_VERSION;
  bad_avt.struct_size = 4U;
  CHECK_EQ_I32(
      prism_spine_set_window_a11y_vtable(&bad_avt),
      PRISM_ERR_UNSUPPORTED_VERSION,
      "bad a11y vtable size rejected");
  CHECK_EQ_I32(prism_bridge_window_router_init(), PRISM_OK, "restore router after a11y vtable checks");

  /* 2. HostEvent::A11yAction (tag 23) positive & negative roundtrips */
  const uint16_t utf16_payload[5] = { 0x0041U, 0x0000U, 0xD83DU, 0xDE00U, 0x0021U };
  prism_host_event_t ev_set = prism_event_a11y_action(7, PRISM_A11Y_ACTION_SET_VALUE, utf16_payload, 5);
  size_t need = 0;
  CHECK_EQ_I32(prism_host_event_encoded_size(&ev_set, &need), PRISM_OK, "SetValue size ok");
  CHECK_EQ_I32((int32_t)need, 72, "SetValue 5 u16 -> align8(56+10)=72");
  uint8_t buf[128];
  size_t written = 0;
  CHECK_EQ_I32(prism_encode_host_event_ex(&ev_set, buf, sizeof(buf), &written), PRISM_OK, "encode SetValue ok");
  CHECK_EQ_I32((int32_t)written, 72, "written == 72");
  prism_host_event_t dec_ev;
  int32_t err_off = -1;
  CHECK_EQ_I32(prism_decode_host_event(buf, written, &dec_ev, &err_off), PRISM_OK, "decode SetValue ok");
  CHECK_EQ_I32(dec_ev.tag, PRISM_EVENT_TAG_A11Y_ACTION, "tag == 23");
  CHECK_EQ_I32(dec_ev.pointer_id, 7, "node_id == 7");
  CHECK_EQ_I32(dec_ev.button, PRISM_A11Y_ACTION_SET_VALUE, "action == SetValue");
  CHECK_EQ_I32(dec_ev.text_utf16_len, 5, "utf16_len == 5");
  uint16_t read_u16[5];
  CHECK_EQ_I32(prism_host_event_read_utf16(&dec_ev, read_u16, 5), PRISM_OK, "read SetValue utf16 ok");
  CHECK(memcmp(read_u16, utf16_payload, sizeof(utf16_payload)) == 0, "embedded NUL + emoji exact");

  /* Negative HostEvent::A11yAction cases */
  prism_host_event_t bad_id = prism_event_a11y_action(0, PRISM_A11Y_ACTION_PRESS, NULL, 0);
  CHECK_EQ_I32(prism_encode_host_event_ex(&bad_id, buf, sizeof(buf), &written), PRISM_ERR_INVALID_VALUE, "node_id=0 rejected");
  prism_host_event_t bad_act = prism_event_a11y_action(1, 6, NULL, 0);
  CHECK_EQ_I32(prism_encode_host_event_ex(&bad_act, buf, sizeof(buf), &written), PRISM_ERR_INVALID_ENUM_TAG, "action=6 rejected");
  prism_host_event_t bad_press_txt = prism_event_a11y_action(1, PRISM_A11Y_ACTION_PRESS, utf16_payload, 1);
  CHECK_EQ_I32(prism_encode_host_event_ex(&bad_press_txt, buf, sizeof(buf), &written), PRISM_ERR_INVALID_VALUE, "Press with text rejected");

  /* Corrupt trailing padding byte on encoded SetValue */
  CHECK_EQ_I32(prism_encode_host_event_ex(&ev_set, buf, sizeof(buf), &written), PRISM_OK, "re-encode SetValue");
  buf[written - 1] = 0x5AU;
  CHECK_EQ_I32(prism_decode_host_event(buf, written, &dec_ev, &err_off), PRISM_ERR_NON_ZERO_PADDING, "SetValue non-zero pad rejected");
  buf[written - 1] = 0x00U;
  buf[24] = 0x01U;
  CHECK_EQ_I32(prism_decode_host_event(buf, written, &dec_ev, &err_off), PRISM_ERR_NON_ZERO_PADDING, "A11yAction offset 24 pad rejected");

  /* 3. Capture a real A11yUpdate from MoonBit, then run exhaustive adversarial mutations */
  mw_win_ctx_t wctx;
  mw_win_ctx_init(&wctx, 1);
  test_a11y_ctx_t actx;
  test_a11y_ctx_init(&actx);
  prism_window_callbacks_t cbs = mw_make_callbacks(&wctx);
  uint64_t wh = 0ULL;
  CHECK_EQ_I32(prism_bridge_window_create(PRISM_APP_KIND_COUNTER, 400.0, 300.0, 1.0, &cbs, &wh), PRISM_OK, "create counter");
  actx.expected_handle = wh;
  prism_window_a11y_callbacks_t acbs = { &actx, test_cb_on_a11y_update };
  CHECK_EQ_I32(prism_bridge_window_set_a11y_callbacks(wh, &acbs), PRISM_OK, "set a11y cbs");
  CHECK_EQ_I32(prism_bridge_window_render_frame(wh), PRISM_OK, "render frame 0");
  CHECK_EQ_I32(mw_commit_and_ack(wh, &wctx, NULL), PRISM_OK, "ack frame 0");
  CHECK(actx.last_update_copy != NULL && actx.last_update_len >= 40U, "captured real A11yUpdate");

  int32_t live_before = prism_a11y_tree_live_count(&actx.tree);
  CHECK(live_before >= 5, "counter tree populated");

  uint8_t *mut = (uint8_t *)malloc(actx.last_update_len + 8U);
  CHECK(mut != NULL, "alloc mut buf");
  memcpy(mut, actx.last_update_copy, actx.last_update_len);

  /* Truncated header */
  CHECK_EQ_I32(prism_a11y_tree_apply_bytes(&actx.tree, mut, 32U, &err_off), PRISM_ERR_TRUNCATED_HEADER, "truncated header");
  /* Unaligned length */
  CHECK_EQ_I32(prism_a11y_tree_apply_bytes(&actx.tree, mut, actx.last_update_len - 4U, &err_off), PRISM_ERR_UNALIGNED_LENGTH, "unaligned len");
  /* Truncated payload */
  CHECK_EQ_I32(prism_a11y_tree_apply_bytes(&actx.tree, mut, actx.last_update_len - 8U, &err_off), PRISM_ERR_TRUNCATED_PAYLOAD, "truncated payload");
  /* Trailing bytes */
  memset(mut + actx.last_update_len, 0, 8U);
  CHECK_EQ_I32(prism_a11y_tree_apply_bytes(&actx.tree, mut, actx.last_update_len + 8U, &err_off), PRISM_ERR_TRAILING_BYTES, "trailing bytes");
  /* Bad magic */
  mut[0] ^= 0xFFU;
  CHECK_EQ_I32(prism_a11y_tree_apply_bytes(&actx.tree, mut, actx.last_update_len, &err_off), PRISM_ERR_INVALID_MAGIC, "bad magic");
  memcpy(mut, actx.last_update_copy, actx.last_update_len);
  /* Bad version */
  test_wr_i32_le(mut + 4, 2);
  CHECK_EQ_I32(prism_a11y_tree_apply_bytes(&actx.tree, mut, actx.last_update_len, &err_off), PRISM_ERR_UNSUPPORTED_VERSION, "bad version");
  memcpy(mut, actx.last_update_copy, actx.last_update_len);
  /* Bad top-level flags */
  test_wr_i32_le(mut + 28, 8);
  CHECK_EQ_I32(prism_a11y_tree_apply_bytes(&actx.tree, mut, actx.last_update_len, &err_off), PRISM_ERR_INVALID_FLAGS, "bad top flags");
  memcpy(mut, actx.last_update_copy, actx.last_update_len);
  /* First upsert record starts at offset 40 (remove_count == 0): corrupt role, flags, reserved, NaN bounds */
  test_wr_i32_le(mut + 40 + 8, 14);
  CHECK_EQ_I32(prism_a11y_tree_apply_bytes(&actx.tree, mut, actx.last_update_len, &err_off), PRISM_ERR_INVALID_ENUM_TAG, "role 14 rejected");
  memcpy(mut, actx.last_update_copy, actx.last_update_len);
  test_wr_i32_le(mut + 40 + 8, 0);
  CHECK_EQ_I32(prism_a11y_tree_apply_bytes(&actx.tree, mut, actx.last_update_len, &err_off), PRISM_ERR_INVALID_ENUM_TAG, "role 0 rejected");
  memcpy(mut, actx.last_update_copy, actx.last_update_len);
  test_wr_i32_le(mut + 40 + 12, PRISM_A11Y_STATE_SECURE);
  {
    prism_a11y_tree_t sec_tree;
    prism_a11y_tree_init(&sec_tree, NULL);
    CHECK_EQ_I32(prism_a11y_tree_apply_bytes(&sec_tree, mut, actx.last_update_len, &err_off), PRISM_OK, "state_flags 128 (SECURE) accepted");
    const prism_a11y_node_t *sec_root = prism_a11y_tree_find(&sec_tree, 1);
    CHECK(sec_root != NULL && (sec_root->state_flags & PRISM_A11Y_STATE_SECURE) != 0, "state_flags 128 (SECURE) preserved in mirror tree");
    test_wr_i32_le(mut + 40 + 12, PRISM_A11Y_STATE_VALID_MASK);
    CHECK_EQ_I32(prism_a11y_tree_apply_bytes(&sec_tree, mut, actx.last_update_len, &err_off), PRISM_OK, "state_flags 255 (VALID_MASK) accepted");
    sec_root = prism_a11y_tree_find(&sec_tree, 1);
    CHECK(sec_root != NULL && sec_root->state_flags == PRISM_A11Y_STATE_VALID_MASK, "state_flags 255 preserved in mirror tree");
    prism_a11y_tree_destroy(&sec_tree);
  }
  memcpy(mut, actx.last_update_copy, actx.last_update_len);
  test_wr_i32_le(mut + 40 + 12, 256);
  CHECK_EQ_I32(prism_a11y_tree_apply_bytes(&actx.tree, mut, actx.last_update_len, &err_off), PRISM_ERR_INVALID_FLAGS, "state_flags 256 rejected");
  memcpy(mut, actx.last_update_copy, actx.last_update_len);
  test_wr_i32_le(mut + 40 + 16, 32);
  CHECK_EQ_I32(prism_a11y_tree_apply_bytes(&actx.tree, mut, actx.last_update_len, &err_off), PRISM_ERR_INVALID_FLAGS, "action_mask 32 rejected");
  memcpy(mut, actx.last_update_copy, actx.last_update_len);
  /* +60 is now identifier_u16: verify negative, over-limit, and truncated identifier payload rejection */
  test_wr_i32_le(mut + 40 + 60, -1);
  CHECK_EQ_I32(prism_a11y_tree_apply_bytes(&actx.tree, mut, actx.last_update_len, &err_off), PRISM_ERR_NEGATIVE_COUNT, "negative identifier_u16@+60 rejected");
  CHECK_EQ_I32(err_off, 100, "negative identifier_u16 err_off == 100");
  memcpy(mut, actx.last_update_copy, actx.last_update_len);
  test_wr_i32_le(mut + 40 + 60, PRISM_A11Y_MAX_UTF16_LEN + 1);
  CHECK_EQ_I32(prism_a11y_tree_apply_bytes(&actx.tree, mut, actx.last_update_len, &err_off), PRISM_ERR_INVALID_VALUE, "over-limit identifier_u16@+60 rejected");
  CHECK_EQ_I32(err_off, 100, "over-limit identifier_u16 err_off == 100");
  memcpy(mut, actx.last_update_copy, actx.last_update_len);
  test_wr_i32_le(mut + 40 + 60, 512);
  CHECK_EQ_I32(prism_a11y_tree_apply_bytes(&actx.tree, mut, actx.last_update_len, &err_off), PRISM_ERR_TRUNCATED_PAYLOAD, "truncated identifier payload rejected");
  memcpy(mut, actx.last_update_copy, actx.last_update_len);
  test_wr_u64_le(mut + 40 + 64, 0x7FF8000000000000ULL); /* NaN */
  CHECK_EQ_I32(prism_a11y_tree_apply_bytes(&actx.tree, mut, actx.last_update_len, &err_off), PRISM_ERR_NON_FINITE_FLOAT, "NaN bounds.x rejected");
  memcpy(mut, actx.last_update_copy, actx.last_update_len);
  test_wr_i32_le(mut + 40 + 20, 999); /* selection_start > value_utf16_len */
  CHECK_EQ_I32(prism_a11y_tree_apply_bytes(&actx.tree, mut, actx.last_update_len, &err_off), PRISM_ERR_INVALID_VALUE, "selection_start > value_len rejected");
  memcpy(mut, actx.last_update_copy, actx.last_update_len);
  /* Synthetic odd-count remove packet with non-zero 4B pad */
  uint8_t odd_rem[48];
  memset(odd_rem, 0, sizeof(odd_rem));
  test_wr_i32_le(odd_rem + 0, (int32_t)PRISM_A11Y_UPDATE_MAGIC);
  test_wr_i32_le(odd_rem + 4, PRISM_PROTOCOL_VERSION);
  test_wr_i32_le(odd_rem + 8, 48);
  test_wr_i32_le(odd_rem + 12, 99);
  test_wr_i32_le(odd_rem + 16, 1);
  test_wr_i32_le(odd_rem + 36, 1);
  test_wr_i32_le(odd_rem + 40, 999);
  test_wr_i32_le(odd_rem + 44, 1); /* non-zero odd-count pad */
  CHECK_EQ_I32(prism_a11y_tree_apply_bytes(&actx.tree, odd_rem, sizeof(odd_rem), &err_off), PRISM_ERR_NON_ZERO_PADDING, "odd remove pad rejected");
  /* Mirror tree remained transactionally intact across all rejected packets */
  CHECK_EQ_I32(prism_a11y_tree_live_count(&actx.tree), live_before, "tree intact after rejections");
  free(mut);

  CHECK_EQ_I32(prism_bridge_window_destroy(wh), PRISM_OK, "destroy counter");
  CHECK_EQ_I32(mw_apply_teardown_staged(&wctx), PRISM_OK, "teardown staged");
  CHECK_EQ_I32(prism_a11y_tree_live_count(&actx.tree), 0, "a11y tree emptied on destroy");
  test_a11y_ctx_deinit(&actx);
  mw_win_ctx_deinit(&wctx);
}

/* ---- Test 21: APP_KIND_COUNTER C11 A11y roundtrip, reentrancy guard & Close teardown ---- */

static void test_a11y_counter_roundtrip_and_reentrancy_guard(void) {
  mw_win_ctx_t wctx;
  mw_win_ctx_init(&wctx, 1);
  test_a11y_ctx_t actx;
  test_a11y_ctx_init(&actx);
  prism_window_callbacks_t cbs = mw_make_callbacks(&wctx);
  uint64_t wh = 0ULL;
  CHECK_EQ_I32(prism_bridge_window_create(PRISM_APP_KIND_COUNTER, 420.0, 320.0, 1.0, &cbs, &wh), PRISM_OK, "create counter");
  actx.expected_handle = wh;
  actx.probe_reentrancy = 1;
  prism_window_a11y_callbacks_t acbs = { &actx, test_cb_on_a11y_update };
  CHECK_EQ_I32(prism_bridge_window_set_a11y_callbacks(wh, &acbs), PRISM_OK, "attach a11y cbs");
  CHECK_EQ_I32(prism_bridge_window_render_frame(wh), PRISM_OK, "render frame 0");
  CHECK_EQ_I32(mw_commit_and_ack(wh, &wctx, NULL), PRISM_OK, "ack frame 0");

  /* Reentrancy guard inside on_a11y_update rejected all 4 nested MoonBit calls */
  CHECK_EQ_I32(actx.reentrancy_count, 4, "4 reentrancy probes ran");
  for (int i = 0; i < 4; i++) {
    CHECK_EQ_I32(actx.reentrancy_rcs[i], PRISM_ERR_REENTRANCY, "reentrant call rejected");
  }
  CHECK_EQ_I32(actx.apply_errors, 0, "0 apply errors");
  CHECK_EQ_I32(actx.wrong_handle_count, 0, "0 wrong handles");

  const prism_a11y_node_t *lbl = prism_a11y_tree_find_exposed_by_role_and_name(
      &actx.tree, PRISM_A11Y_ROLE_GROUP, "Counter");
  const prism_a11y_node_t *inc = prism_a11y_tree_find_exposed_by_role_and_name(
      &actx.tree, PRISM_A11Y_ROLE_BUTTON, "Increment");
  const prism_a11y_node_t *thm = prism_a11y_tree_find_exposed_by_role_and_name(
      &actx.tree, PRISM_A11Y_ROLE_BUTTON, "Theme");
  CHECK(lbl != NULL && inc != NULL && thm != NULL, "counter a11y nodes present");
  CHECK_EQ_I32(prism_a11y_utf16_equals_ascii(lbl->value_utf16, lbl->value_utf16_len, "Count: 0"), 1, "Count: 0");
  int32_t lbl_id = lbl->node_id;
  int32_t inc_id = inc->node_id;
  int32_t thm_id = thm->node_id;

  /* Idle frame emits ZERO on_a11y_update callbacks */
  int32_t cbs_before_idle = actx.callback_count;
  prism_host_event_t ev = prism_event_idle_tick();
  CHECK_EQ_I32(mw_send_and_ack(wh, &wctx, &ev), PRISM_OK, "idle tick");
  CHECK_EQ_I32(actx.callback_count, cbs_before_idle, "idle emits 0 a11y callbacks");

  /* Press Increment -> O(1) incremental update to "Count: 1" */
  ev = prism_event_a11y_action(inc_id, PRISM_A11Y_ACTION_PRESS, NULL, 0);
  CHECK_EQ_I32(mw_send_and_ack(wh, &wctx, &ev), PRISM_OK, "Press Increment");
  CHECK(actx.tree.last_upsert_count >= 1 && actx.tree.last_upsert_count <= 2, "Press Increment O(1) upserts");
  CHECK_EQ_I32(actx.tree.last_remove_count, 0, "0 removes");
  lbl = prism_a11y_tree_find(&actx.tree, lbl_id);
  CHECK(lbl != NULL && prism_a11y_utf16_equals_ascii(lbl->value_utf16, lbl->value_utf16_len, "Count: 1") == 1, "Count: 1");

  /* Press Theme -> toggles CHECKED with 1 upsert & 0 layout patches */
  ev = prism_event_a11y_action(thm_id, PRISM_A11Y_ACTION_PRESS, NULL, 0);
  CHECK_EQ_I32(mw_send_and_ack(wh, &wctx, &ev), PRISM_OK, "Press Theme");
  CHECK_EQ_I32(actx.tree.last_upsert_count, 1, "Theme Press 1 upsert");
  prism_frame_stats_t st;
  CHECK_EQ_I32(prism_bridge_window_get_last_stats(wh, &st), PRISM_OK, "last stats");
  CHECK_EQ_I32(st.layout_patches, 0, "0 layout patches on visual-only Theme toggle");
  thm = prism_a11y_tree_find(&actx.tree, thm_id);
  CHECK(thm != NULL && (thm->state_flags & PRISM_A11Y_STATE_CHECKED) != 0, "Theme checked");

  /* Focus Increment -> Focus Theme: ordered focus notifications & <= 2 upserts */
  actx.focus_event_count = 0;
  ev = prism_event_a11y_action(inc_id, PRISM_A11Y_ACTION_FOCUS, NULL, 0);
  CHECK_EQ_I32(mw_send_and_ack(wh, &wctx, &ev), PRISM_OK, "Focus Increment");
  CHECK_EQ_I32(actx.tree.focused_id, inc_id, "focused == inc");
  CHECK_EQ_I32(actx.tree.last_upsert_count, 1, "focus 1 upsert");
  ev = prism_event_a11y_action(thm_id, PRISM_A11Y_ACTION_FOCUS, NULL, 0);
  CHECK_EQ_I32(mw_send_and_ack(wh, &wctx, &ev), PRISM_OK, "Focus Theme");
  CHECK_EQ_I32(actx.tree.focused_id, thm_id, "focused == thm");
  CHECK_EQ_I32(actx.tree.last_upsert_count, 2, "focus move 2 upserts");
  CHECK_EQ_I32(actx.focus_event_count, 2, "2 ordered focus hook events");
  CHECK_EQ_I32(actx.focus_events_curr[0], inc_id, "notif 0 -> inc");
  CHECK_EQ_I32(actx.focus_events_prev[1], inc_id, "notif 1 prev == inc");
  CHECK_EQ_I32(actx.focus_events_curr[1], thm_id, "notif 1 curr == thm");

  /* HostEvent::Close performs no-next-frame teardown and empties a11y mirror tree */
  ev = prism_event_close();
  CHECK_EQ_I32(prism_bridge_window_dispatch_event(wh, &ev), PRISM_OK, "Close counter");
  CHECK_EQ_I32(mw_apply_teardown_staged(&wctx), PRISM_OK, "teardown staged");
  CHECK_EQ_I32(prism_a11y_tree_live_count(&actx.tree), 0, "a11y live == 0 after Close");
  prism_session_diagnostics_t diag;
  CHECK_EQ_I32(prism_bridge_window_get_diagnostics(wh, &diag), PRISM_OK, "post-close diag");
  CHECK_EQ_I32(diag.a11y_clean, 1, "diag.a11y_clean == 1");
  CHECK_EQ_I32(diag.is_strictly_clean, 1, "diag.is_strictly_clean == 1");
  test_a11y_ctx_deinit(&actx);
  mw_win_ctx_deinit(&wctx);
}

/* ---- Test 22: APP_KIND_WORKSPACE 100k constant bound, modal isolation & all 5 actions in C11 ---- */

static void test_a11y_workspace_100k_modal_isolation_and_all_5_actions(void) {
  mw_win_ctx_t wctx;
  mw_win_ctx_init(&wctx, 1);
  test_a11y_ctx_t actx;
  test_a11y_ctx_init(&actx);
  prism_window_callbacks_t cbs = mw_make_callbacks(&wctx);
  uint64_t wh = 0ULL;
  CHECK_EQ_I32(prism_bridge_window_create(PRISM_APP_KIND_WORKSPACE, 960.0, 600.0, 1.0, &cbs, &wh), PRISM_OK, "create workspace");
  actx.expected_handle = wh;
  prism_window_interaction_callbacks_t icbs = mw_make_interaction_callbacks(&wctx);
  CHECK_EQ_I32(prism_bridge_window_set_interaction_callbacks(wh, &icbs), PRISM_OK, "set interaction cbs");
  prism_window_a11y_callbacks_t acbs = { &actx, test_cb_on_a11y_update };
  CHECK_EQ_I32(prism_bridge_window_set_a11y_callbacks(wh, &acbs), PRISM_OK, "set a11y cbs");
  CHECK_EQ_I32(prism_bridge_window_render_frame(wh), PRISM_OK, "render frame 0");
  CHECK_EQ_I32(mw_commit_and_ack(wh, &wctx, NULL), PRISM_OK, "ack frame 0");

  /* 100,000-row table exposes row_count == 100000 while keeping mirror tree <= 160 nodes */
  int32_t live0 = prism_a11y_tree_live_count(&actx.tree);
  CHECK(live0 > 20 && live0 <= 160, "initial workspace a11y node count <= 160");
  const prism_a11y_node_t *tbl = prism_a11y_tree_find_exposed_by_role_and_name(
      &actx.tree, PRISM_A11Y_ROLE_TABLE, "Workspace Table");
  CHECK(tbl != NULL && tbl->row_count == 100000 && tbl->col_count == 3, "Table 100000x3");
  const prism_a11y_node_t *r0 = prism_a11y_tree_find_exposed_by_role_and_name(
      &actx.tree, PRISM_A11Y_ROLE_ROW, "Row #0");
  CHECK(r0 != NULL && fabs(r0->bounds.x - 228.0) < 1e-6 &&
        fabs(r0->bounds.y - 64.0) < 1e-6 &&
        fabs(r0->bounds.width - 590.0) < 1e-6 &&
        fabs(r0->bounds.height - 36.0) < 1e-6,
        "Row #0 world bounds exact");
  CHECK_EQ_I32(prism_a11y_tree_count_exposed_by_role(&actx.tree, PRISM_A11Y_ROLE_SPLIT_GROUP), 1, "SplitGroup");
  CHECK_EQ_I32(prism_a11y_tree_count_exposed_by_role(&actx.tree, PRISM_A11Y_ROLE_LIST), 1, "List");
  CHECK_EQ_I32(prism_a11y_tree_count_exposed_by_role(&actx.tree, PRISM_A11Y_ROLE_TREE_ITEM), 11, "11 TreeItems");

  /* Idle tick produces 0 a11y callbacks */
  int32_t cbs_idle = actx.callback_count;
  prism_host_event_t ev = prism_event_idle_tick();
  CHECK_EQ_I32(mw_send_and_ack(wh, &wctx, &ev), PRISM_OK, "idle tick");
  CHECK_EQ_I32(actx.callback_count, cbs_idle, "workspace idle 0 a11y callbacks");

  const prism_a11y_node_t *btn_modal = prism_a11y_tree_find_exposed_by_role_and_name(
      &actx.tree, PRISM_A11Y_ROLE_BUTTON, "Modal");
  const prism_a11y_node_t *btn_reorder = prism_a11y_tree_find_exposed_by_role_and_name(
      &actx.tree, PRISM_A11Y_ROLE_BUTTON, "Reorder");
  const prism_a11y_node_t *btn_menu = prism_a11y_tree_find_exposed_by_role_and_name(
      &actx.tree, PRISM_A11Y_ROLE_BUTTON, "Menu");
  const prism_a11y_node_t *ed0 = prism_a11y_tree_find_exposed_by_role_and_name(
      &actx.tree, PRISM_A11Y_ROLE_TEXT_FIELD, "Editor #0");
  const prism_a11y_node_t *insp1 = prism_a11y_tree_find_exposed_by_role_and_name(
      &actx.tree, PRISM_A11Y_ROLE_BUTTON, "Inspect #1");
  const prism_a11y_node_t *arch = prism_a11y_tree_find_exposed_by_role_and_name(
      &actx.tree, PRISM_A11Y_ROLE_TREE_ITEM, "Archive");
  CHECK(btn_modal && btn_reorder && btn_menu && ed0 && insp1 && arch, "key workspace nodes present");
  int32_t modal_id = btn_modal->node_id;
  int32_t reorder_id = btn_reorder->node_id;
  int32_t menu_id = btn_menu->node_id;
  int32_t ed0_id = ed0->node_id;
  int32_t insp1_id = insp1->node_id;
  int32_t arch_id = arch->node_id;

  /* Focus transfer O(1) */
  ev = prism_event_a11y_action(modal_id, PRISM_A11Y_ACTION_FOCUS, NULL, 0);
  CHECK_EQ_I32(mw_send_and_ack(wh, &wctx, &ev), PRISM_OK, "Focus Modal");
  CHECK_EQ_I32(actx.tree.last_upsert_count, 1, "Focus Modal 1 upsert");
  ev = prism_event_a11y_action(reorder_id, PRISM_A11Y_ACTION_FOCUS, NULL, 0);
  CHECK_EQ_I32(mw_send_and_ack(wh, &wctx, &ev), PRISM_OK, "Focus Reorder");
  CHECK_EQ_I32(actx.tree.last_upsert_count, 2, "Focus transfer <= 2 upserts");

  /* SetValue with embedded NUL + Emoji surrogate pair roundtrips through C11 -> MoonBit -> C11 mirror */
  const uint16_t set_u16[5] = { 0x0041U, 0x0000U, 0xD83DU, 0xDE00U, 0x0021U };
  ev = prism_event_a11y_action(ed0_id, PRISM_A11Y_ACTION_SET_VALUE, set_u16, 5);
  CHECK_EQ_I32(mw_send_and_ack(wh, &wctx, &ev), PRISM_OK, "SetValue Editor #0");
  ed0 = prism_a11y_tree_find(&actx.tree, ed0_id);
  CHECK(ed0 != NULL && ed0->value_utf16_len == 5, "Editor #0 utf16_len == 5");
  CHECK(memcmp(ed0->value_utf16, set_u16, sizeof(set_u16)) == 0, "Editor #0 NUL+Emoji roundtrip exact");
  CHECK_EQ_I32(ed0->selection_start, 5, "Editor #0 sel_start == 5");
  CHECK_EQ_I32(ed0->selection_end, 5, "Editor #0 sel_end == 5");

  /* Press Inspect #1 & ExpandCollapse Archive */
  ev = prism_event_a11y_action(insp1_id, PRISM_A11Y_ACTION_PRESS, NULL, 0);
  CHECK_EQ_I32(mw_send_and_ack(wh, &wctx, &ev), PRISM_OK, "Press Inspect #1");
  ev = prism_event_a11y_action(arch_id, PRISM_A11Y_ACTION_EXPAND_COLLAPSE, NULL, 0);
  CHECK_EQ_I32(mw_send_and_ack(wh, &wctx, &ev), PRISM_OK, "Expand Archive");
  prism_workspace_snapshot_t snap;
  CHECK_EQ_I32(prism_bridge_window_query_workspace_snapshot(wh, &snap), PRISM_OK, "snap after expand");
  CHECK_EQ_I32(snap.tree_visible_count, 24, "Archive expanded to 24");
  CHECK(prism_a11y_tree_live_count(&actx.tree) <= 160, "expanded live count <= 160");
  ev = prism_event_a11y_action(arch_id, PRISM_A11Y_ACTION_EXPAND_COLLAPSE, NULL, 0);
  CHECK_EQ_I32(mw_send_and_ack(wh, &wctx, &ev), PRISM_OK, "Collapse Archive");

  /* Open ContextMenu -> Menu + 3 MenuItems -> Press Pin Active Row -> Menu unmounts */
  ev = prism_event_a11y_action(menu_id, PRISM_A11Y_ACTION_PRESS, NULL, 0);
  CHECK_EQ_I32(mw_send_and_ack(wh, &wctx, &ev), PRISM_OK, "Press Menu");
  CHECK_EQ_I32(prism_a11y_tree_count_exposed_by_role(&actx.tree, PRISM_A11Y_ROLE_MENU), 1, "Menu exposed");
  CHECK_EQ_I32(prism_a11y_tree_count_exposed_by_role(&actx.tree, PRISM_A11Y_ROLE_MENU_ITEM), 3, "3 MenuItems exposed");
  const prism_a11y_node_t *pin_mi = prism_a11y_tree_find_exposed_by_role_and_name(
      &actx.tree, PRISM_A11Y_ROLE_MENU_ITEM, "Pin Active Row");
  CHECK(pin_mi != NULL, "Pin Active Row menu item found");
  ev = prism_event_a11y_action(pin_mi->node_id, PRISM_A11Y_ACTION_PRESS, NULL, 0);
  CHECK_EQ_I32(mw_send_and_ack(wh, &wctx, &ev), PRISM_OK, "Press Pin Active Row");
  CHECK_EQ_I32(prism_a11y_tree_count_exposed_by_role(&actx.tree, PRISM_A11Y_ROLE_MENU), 0, "Menu closed");

  /* Scroll to row 50000 -> live count <= 160, then ScrollIntoView Editor #0 -> scroll_y == 0 */
  ev = prism_event_workspace_action(PRISM_WORKSPACE_ACTION_SCROLL_TABLE_TO_ROW, 50000, 0);
  CHECK_EQ_I32(mw_send_and_ack(wh, &wctx, &ev), PRISM_OK, "scroll to 50000");
  CHECK(prism_a11y_tree_live_count(&actx.tree) <= 160, "row 50000 live count <= 160");
  const prism_a11y_node_t *r50k = prism_a11y_tree_find_exposed_by_role_and_name(
      &actx.tree, PRISM_A11Y_ROLE_ROW, "Row #50000");
  CHECK(r50k != NULL && r50k->row_index == 50000, "Row #50000 exposed");
  ev = prism_event_a11y_action(ed0_id, PRISM_A11Y_ACTION_SCROLL_INTO_VIEW, NULL, 0);
  CHECK_EQ_I32(mw_send_and_ack(wh, &wctx, &ev), PRISM_OK, "ScrollIntoView Editor #0");
  CHECK_EQ_I32(prism_bridge_window_query_workspace_snapshot(wh, &snap), PRISM_OK, "snap after scroll back");
  CHECK(fabs(snap.table_scroll_y) <= 1e-6, "scrolled back to 0");

  /* Modal isolation & focus notification order */
  ev = prism_event_a11y_action(modal_id, PRISM_A11Y_ACTION_FOCUS, NULL, 0);
  CHECK_EQ_I32(mw_send_and_ack(wh, &wctx, &ev), PRISM_OK, "Focus Modal before open");
  actx.focus_event_count = 0;
  ev = prism_event_a11y_action(modal_id, PRISM_A11Y_ACTION_PRESS, NULL, 0);
  CHECK_EQ_I32(mw_send_and_ack(wh, &wctx, &ev), PRISM_OK, "Open modal via Press");
  CHECK(actx.tree.active_modal_id >= 1, "active_modal_id set");
  CHECK_EQ_I32(prism_a11y_tree_is_exposed(&actx.tree, modal_id), 0, "background Modal hidden");
  CHECK_EQ_I32(prism_a11y_tree_is_exposed(&actx.tree, reorder_id), 0, "background Reorder hidden");
  const prism_a11y_node_t *confirm = prism_a11y_tree_find_exposed_by_role_and_name(
      &actx.tree, PRISM_A11Y_ROLE_BUTTON, "Confirm");
  CHECK(confirm != NULL, "Confirm button exposed in Dialog");
  int32_t confirm_id = confirm->node_id;
  CHECK_EQ_I32(actx.tree.focused_id, confirm_id, "Confirm focused on modal open");

  /* Background action rejected while modal open */
  CHECK_EQ_I32(prism_bridge_window_query_workspace_snapshot(wh, &snap), PRISM_OK, "snap modal open");
  int32_t row_idx_before = snap.active_row_index;
  ev = prism_event_a11y_action(reorder_id, PRISM_A11Y_ACTION_PRESS, NULL, 0);
  CHECK_EQ_I32(mw_send_and_ack(wh, &wctx, &ev), PRISM_OK, "blocked Press Reorder");
  CHECK_EQ_I32(prism_bridge_window_query_workspace_snapshot(wh, &snap), PRISM_OK, "snap after blocked");
  CHECK_EQ_I32(snap.active_row_index, row_idx_before, "blocked background Reorder had zero effect");

  /* Press Confirm closes modal, restores exposure & restores focus to Modal button */
  ev = prism_event_a11y_action(confirm_id, PRISM_A11Y_ACTION_PRESS, NULL, 0);
  CHECK_EQ_I32(mw_send_and_ack(wh, &wctx, &ev), PRISM_OK, "Press Confirm");
  CHECK_EQ_I32(actx.tree.active_modal_id, 0, "modal cleared");
  CHECK_EQ_I32(prism_a11y_tree_is_exposed(&actx.tree, modal_id), 1, "background Modal restored");
  CHECK_EQ_I32(actx.tree.focused_id, modal_id, "focus restored to Modal");
  CHECK_EQ_I32(actx.focus_event_count, 2, "2 exact modal focus notifications");
  CHECK_EQ_I32(actx.focus_events_prev[0], modal_id, "notif 0 prev == modal");
  CHECK_EQ_I32(actx.focus_events_curr[0], confirm_id, "notif 0 curr == confirm");
  CHECK_EQ_I32(actx.focus_events_prev[1], confirm_id, "notif 1 prev == confirm");
  CHECK_EQ_I32(actx.focus_events_curr[1], modal_id, "notif 1 curr == modal");
  CHECK_EQ_I32(prism_bridge_window_query_workspace_snapshot(wh, &snap), PRISM_OK, "snap after confirm");
  CHECK_EQ_I32(snap.modal_confirm_count, 1, "modal_confirm_count == 1");

  /* Teardown & zero leaks */
  CHECK_EQ_I32(prism_bridge_window_destroy(wh), PRISM_OK, "destroy workspace");
  CHECK_EQ_I32(mw_apply_teardown_staged(&wctx), PRISM_OK, "teardown staged");
  CHECK_EQ_I32(prism_a11y_tree_live_count(&actx.tree), 0, "workspace a11y live == 0");
  CHECK_EQ_I32(actx.apply_errors, 0, "0 a11y apply errors");
  prism_session_diagnostics_t diag;
  CHECK_EQ_I32(prism_bridge_window_get_diagnostics(wh, &diag), PRISM_OK, "workspace final diag");
  CHECK_EQ_I32(diag.a11y_clean, 1, "workspace a11y_clean == 1");
  CHECK_EQ_I32(diag.is_strictly_clean, 1, "workspace is_strictly_clean == 1");
  test_a11y_ctx_deinit(&actx);
  mw_win_ctx_deinit(&wctx);
}

/* ---- Test 23: Multi-window accessibility isolation & request_a11y_full_reset ---- */

static void test_a11y_multiwindow_isolation_and_full_reset(void) {
  mw_win_ctx_t w1_ctx, w2_ctx;
  mw_win_ctx_init(&w1_ctx, 1);
  mw_win_ctx_init(&w2_ctx, 1000);
  test_a11y_ctx_t a1_ctx, a2_ctx;
  test_a11y_ctx_init(&a1_ctx);
  test_a11y_ctx_init(&a2_ctx);
  prism_window_callbacks_t cb1 = mw_make_callbacks(&w1_ctx);
  prism_window_callbacks_t cb2 = mw_make_callbacks(&w2_ctx);
  uint64_t wh1 = 0ULL, wh2 = 0ULL;
  CHECK_EQ_I32(prism_bridge_window_create(PRISM_APP_KIND_COUNTER, 400.0, 300.0, 1.0, &cb1, &wh1), PRISM_OK, "create w1");
  CHECK_EQ_I32(prism_bridge_window_create(PRISM_APP_KIND_WORKSPACE, 960.0, 600.0, 1.0, &cb2, &wh2), PRISM_OK, "create w2");
  a1_ctx.expected_handle = wh1;
  a2_ctx.expected_handle = wh2;
  prism_window_a11y_callbacks_t acb1 = { &a1_ctx, test_cb_on_a11y_update };
  prism_window_a11y_callbacks_t acb2 = { &a2_ctx, test_cb_on_a11y_update };
  CHECK_EQ_I32(prism_bridge_window_set_a11y_callbacks(wh1, &acb1), PRISM_OK, "set a11y w1");
  CHECK_EQ_I32(prism_bridge_window_set_a11y_callbacks(wh2, &acb2), PRISM_OK, "set a11y w2");
  CHECK_EQ_I32(prism_bridge_window_render_frame(wh1), PRISM_OK, "render w1");
  CHECK_EQ_I32(mw_commit_and_ack(wh1, &w1_ctx, NULL), PRISM_OK, "ack w1");
  CHECK_EQ_I32(prism_bridge_window_render_frame(wh2), PRISM_OK, "render w2");
  CHECK_EQ_I32(mw_commit_and_ack(wh2, &w2_ctx, NULL), PRISM_OK, "ack w2");

  int32_t w2_cbs_before = a2_ctx.callback_count;
  const prism_a11y_node_t *inc1 = prism_a11y_tree_find_exposed_by_role_and_name(
      &a1_ctx.tree, PRISM_A11Y_ROLE_BUTTON, "Increment");
  CHECK(inc1 != NULL, "w1 Increment found");
  prism_host_event_t ev = prism_event_a11y_action(inc1->node_id, PRISM_A11Y_ACTION_PRESS, NULL, 0);
  CHECK_EQ_I32(mw_send_and_ack(wh1, &w1_ctx, &ev), PRISM_OK, "Press w1 Increment");
  CHECK_EQ_I32(a2_ctx.callback_count, w2_cbs_before, "w2 unaffected by w1 action");

  /* request_a11y_full_reset on w1 triggers FULL_RESET on w1 only */
  int64_t r1_before = a1_ctx.tree.reset_count;
  int64_t r2_before = a2_ctx.tree.reset_count;
  CHECK_EQ_I32(prism_bridge_window_request_a11y_full_reset(wh1), PRISM_OK, "request full reset w1");
  CHECK_EQ_I32(prism_bridge_window_render_frame(wh1), PRISM_OK, "render w1 after reset");
  CHECK_EQ_I32(mw_commit_and_ack(wh1, &w1_ctx, NULL), PRISM_OK, "ack w1 after reset");
  CHECK_EQ_I32((int32_t)(a1_ctx.tree.reset_count - r1_before), 1, "w1 reset_count +1");
  CHECK_EQ_I32((int32_t)(a2_ctx.tree.reset_count - r2_before), 0, "w2 reset_count unchanged");

  /* Destroy w1 -> w1 tree emptied, w2 tree stays alive & interactive */
  int32_t w2_live_before = prism_a11y_tree_live_count(&a2_ctx.tree);
  CHECK_EQ_I32(prism_bridge_window_destroy(wh1), PRISM_OK, "destroy w1");
  CHECK_EQ_I32(mw_apply_teardown_staged(&w1_ctx), PRISM_OK, "teardown w1");
  CHECK_EQ_I32(prism_a11y_tree_live_count(&a1_ctx.tree), 0, "w1 a11y live == 0");
  CHECK_EQ_I32(prism_a11y_tree_live_count(&a2_ctx.tree), w2_live_before, "w2 a11y live unchanged");
  CHECK_EQ_I32(prism_bridge_window_request_a11y_full_reset(wh1), PRISM_ERR_STALE_WINDOW, "stale w1 reset rejected");

  CHECK_EQ_I32(prism_bridge_window_destroy(wh2), PRISM_OK, "destroy w2");
  CHECK_EQ_I32(mw_apply_teardown_staged(&w2_ctx), PRISM_OK, "teardown w2");
  CHECK_EQ_I32(prism_a11y_tree_live_count(&a2_ctx.tree), 0, "w2 a11y live == 0");
  CHECK_EQ_I32(a1_ctx.wrong_handle_count + a2_ctx.wrong_handle_count, 0, "0 cross-window leaks");
  CHECK_EQ_I32(a1_ctx.apply_errors + a2_ctx.apply_errors, 0, "0 apply errors");
  test_a11y_ctx_deinit(&a1_ctx);
  test_a11y_ctx_deinit(&a2_ctx);
  mw_win_ctx_deinit(&w1_ctx);
  mw_win_ctx_deinit(&w2_ctx);
}

/* ---- Q-07 Native Menu & Drag-and-Drop C11 Roundtrip Tests (R2, R-06) ---- */

typedef struct test_menu_ctx {
  uint64_t expected_handle;
  prism_menu_tree_t tree;
  int32_t callback_count;
  int32_t wrong_handle_count;
  int32_t apply_errors;
  int32_t test_reentrancy_once;
  int32_t reentrancy_render_rc;
  int32_t reentrancy_drag_rc;
  int32_t reentrancy_reset_rc;
  uint8_t *last_wire_copy;
  size_t last_wire_len;
} test_menu_ctx_t;

static void test_menu_ctx_init(test_menu_ctx_t *ctx, uint64_t expected_handle) {
  memset(ctx, 0, sizeof(*ctx));
  ctx->expected_handle = expected_handle;
  prism_menu_tree_init(&ctx->tree, NULL);
}

static void test_menu_ctx_deinit(test_menu_ctx_t *ctx) {
  prism_menu_tree_destroy(&ctx->tree);
  free(ctx->last_wire_copy);
  ctx->last_wire_copy = NULL;
  ctx->last_wire_len = 0;
}

static void test_on_menu_update(
    void *user_data,
    uint64_t window_handle,
    const uint8_t *update_bytes,
    int32_t update_len) {
  test_menu_ctx_t *ctx = (test_menu_ctx_t *)user_data;
  ctx->callback_count += 1;
  if (window_handle != ctx->expected_handle) {
    ctx->wrong_handle_count += 1;
  }
  if (update_len > 0 && update_bytes != NULL) {
    uint8_t *copy = (uint8_t *)malloc((size_t)update_len);
    if (copy != NULL) {
      memcpy(copy, update_bytes, (size_t)update_len);
      free(ctx->last_wire_copy);
      ctx->last_wire_copy = copy;
      ctx->last_wire_len = (size_t)update_len;
    }
  }
  int32_t err_off = 0;
  int32_t rc = prism_menu_tree_apply_bytes(
      &ctx->tree, update_bytes, (size_t)(update_len > 0 ? update_len : 0), &err_off);
  if (rc != PRISM_OK) {
    ctx->apply_errors += 1;
  }
  if (ctx->test_reentrancy_once) {
    ctx->test_reentrancy_once = 0;
    ctx->reentrancy_render_rc = prism_bridge_window_render_frame(window_handle);
    prism_drag_feedback_t fb;
    ctx->reentrancy_drag_rc = prism_bridge_window_query_drag_feedback(window_handle, &fb);
    ctx->reentrancy_reset_rc = prism_bridge_window_request_menu_full_reset(window_handle);
  }
}

static int u16_arrays_equal(
    const uint16_t *a,
    int32_t a_len,
    const uint16_t *b,
    int32_t b_len) {
  if (a_len != b_len) {
    return 0;
  }
  for (int32_t i = 0; i < a_len; i++) {
    if (a[i] != b[i]) {
      return 0;
    }
  }
  return 1;
}

static void test_shell_wire_codecs_and_adversarial_packets(void) {
  /* 1. HostEvent tags 24..28 positive encode/decode roundtrip (with Chinese & Emoji surrogates) */
  const uint16_t u16_text[] = {
      0x4F60, 0x597D, 0xD83D, 0xDE80, 'P', 'r', 'i', 's', 'm', 0xD83D, 0xDE00, 0x4E2D, 0x6587};
  const int32_t u16_text_len = (int32_t)(sizeof(u16_text) / sizeof(u16_text[0]));
  const uint16_t u16_path0[] = {
      'f', 'i', 'l', 'e', ':', '/', '/', '/', 't', 'm', 'p', '/',
      0x6D4B, 0x8BD5, '/', 0x62A5, 0x544A, '_', 0xD83D, 0xDE00, '.', 't', 'x', 't'};
  const int32_t u16_path0_len = (int32_t)(sizeof(u16_path0) / sizeof(u16_path0[0]));
  const uint16_t u16_path1[] = {
      'C', ':', '\\', 0x7528, 0x6237, '\\', 0x6C47, 0x603B, '_', 0xD83C, 0xDF89, '.', 'x', 'l', 's', 'x', '/'};
  const int32_t u16_path1_len = (int32_t)(sizeof(u16_path1) / sizeof(u16_path1[0]));
  prism_utf16_slice_t paths[2];
  paths[0].units = u16_path0;
  paths[0].len = u16_path0_len;
  paths[1].units = u16_path1;
  paths[1].len = u16_path1_len;

  uint8_t buf[512];
  size_t written = 0;
  int32_t err_off = 0;

  prism_host_event_t ev_cmd = prism_event_menu_command(102, PRISM_MENU_COMMAND_SOURCE_ACCELERATOR);
  CHECK_EQ_I32(prism_encode_host_event_ex(&ev_cmd, buf, sizeof(buf), &written), PRISM_OK, "encode MenuCommand");
  CHECK_EQ_I32((int32_t)written, PRISM_HOST_EVENT_BYTES, "MenuCommand is 56B");
  prism_host_event_t dec_cmd;
  CHECK_EQ_I32(prism_decode_host_event(buf, written, &dec_cmd, &err_off), PRISM_OK, "decode MenuCommand");
  CHECK_EQ_I32(dec_cmd.tag, PRISM_EVENT_TAG_MENU_COMMAND, "dec MenuCommand tag");
  CHECK_EQ_I32(dec_cmd.pointer_id, 102, "dec MenuCommand id");
  CHECK_EQ_I32(dec_cmd.button, PRISM_MENU_COMMAND_SOURCE_ACCELERATOR, "dec MenuCommand source");

  prism_host_event_t ev_leave = prism_event_drag_leave();
  CHECK_EQ_I32(prism_encode_host_event_ex(&ev_leave, buf, sizeof(buf), &written), PRISM_OK, "encode DragLeave");
  CHECK_EQ_I32((int32_t)written, PRISM_HOST_EVENT_BYTES, "DragLeave is 56B");
  prism_host_event_t dec_leave;
  CHECK_EQ_I32(prism_decode_host_event(buf, written, &dec_leave, &err_off), PRISM_OK, "decode DragLeave");
  CHECK_EQ_I32(dec_leave.tag, PRISM_EVENT_TAG_DRAG_LEAVE, "dec DragLeave tag");

  prism_host_event_t ev_drop = prism_event_drag_drop(
      110.5,
      490.25,
      PRISM_DROP_EFFECT_COPY | PRISM_DROP_EFFECT_MOVE,
      PRISM_DRAG_DATA_TEXT | PRISM_DRAG_DATA_FILES,
      PRISM_MODIFIER_SHIFT,
      u16_text,
      u16_text_len,
      paths,
      2);
  CHECK_EQ_I32(prism_encode_host_event_ex(&ev_drop, buf, sizeof(buf), &written), PRISM_OK, "encode DragDrop");
  CHECK((written % PRISM_WIRE_ALIGNMENT) == 0, "DragDrop 8B aligned");
  prism_host_event_t dec_drop;
  CHECK_EQ_I32(prism_decode_host_event(buf, written, &dec_drop, &err_off), PRISM_OK, "decode DragDrop");
  CHECK_EQ_I32(dec_drop.tag, PRISM_EVENT_TAG_DRAG_DROP, "dec DragDrop tag");
  CHECK_EQ_I32(dec_drop.text_utf16_len, u16_text_len, "dec DragDrop text len");
  CHECK_EQ_I32(dec_drop.path_count, 2, "dec DragDrop path_count");
  uint16_t tmp_u16[64];
  int32_t got_len = 0;
  CHECK_EQ_I32(prism_host_event_read_utf16(&dec_drop, tmp_u16, 64), PRISM_OK, "read drag text");
  CHECK(u16_arrays_equal(tmp_u16, dec_drop.text_utf16_len, u16_text, u16_text_len), "drag text lossless");
  CHECK_EQ_I32(prism_host_event_read_drag_path(&dec_drop, 0, tmp_u16, 64, &got_len), PRISM_OK, "read path 0");
  CHECK(u16_arrays_equal(tmp_u16, got_len, u16_path0, u16_path0_len), "drag path 0 lossless");
  CHECK_EQ_I32(prism_host_event_read_drag_path(&dec_drop, 1, tmp_u16, 64, &got_len), PRISM_OK, "read path 1");
  CHECK(u16_arrays_equal(tmp_u16, got_len, u16_path1, u16_path1_len), "drag path 1 lossless");

  /* 2. Negative HostEvent 24..28 checks */
  prism_host_event_t bad_cmd = prism_event_menu_command(0, PRISM_MENU_COMMAND_SOURCE_MENU);
  CHECK_EQ_I32(prism_encode_host_event_ex(&bad_cmd, buf, sizeof(buf), &written), PRISM_ERR_INVALID_VALUE, "reject cmd_id=0");
  prism_host_event_t bad_src = prism_event_menu_command(1, 99);
  CHECK_EQ_I32(prism_encode_host_event_ex(&bad_src, buf, sizeof(buf), &written), PRISM_ERR_INVALID_ENUM_TAG, "reject bad cmd source");
  prism_host_event_t bad_nan = prism_event_drag_enter(NAN, 10.0, PRISM_DROP_EFFECT_COPY, PRISM_DRAG_DATA_TEXT, 0, u16_text, 1, NULL, 0);
  CHECK_EQ_I32(prism_encode_host_event_ex(&bad_nan, buf, sizeof(buf), &written), PRISM_ERR_NON_FINITE_FLOAT, "reject NaN drag x");
  prism_host_event_t bad_kind = prism_event_drag_over(10.0, 10.0, PRISM_DROP_EFFECT_COPY, PRISM_DRAG_DATA_NONE, 0, u16_text, 1, NULL, 0);
  CHECK_EQ_I32(prism_encode_host_event_ex(&bad_kind, buf, sizeof(buf), &written), PRISM_ERR_INVALID_VALUE, "reject text without DRAG_DATA_TEXT");
  CHECK_EQ_I32(prism_encode_host_event_ex(&ev_drop, buf, sizeof(buf), &written), PRISM_OK, "re-encode valid DragDrop");
  /* Corrupt non-zero padding byte at offset 24 (reserved click_count in drag event) */
  buf[24] = 1;
  CHECK_EQ_I32(prism_decode_host_event(buf, written, &dec_drop, &err_off), PRISM_ERR_NON_ZERO_PADDING, "reject non-zero drag pad");
  buf[24] = 0;
  /* Truncated drag event */
  CHECK_EQ_I32(prism_decode_host_event(buf, written - 8, &dec_drop, &err_off), PRISM_ERR_TRUNCATED_PAYLOAD, "reject truncated drag event");

  /* 3. Adversarial MenuUpdate ("PRMM" v1) packets & transactional mirror tree rejection */
  prism_menu_update_view_t mview;
  uint8_t bad_hdr[32];
  memset(bad_hdr, 0, sizeof(bad_hdr));
  CHECK_EQ_I32(prism_decode_menu_update(bad_hdr, 16, &mview, &err_off), PRISM_ERR_TRUNCATED_HEADER, "reject truncated PRMM");
  CHECK_EQ_I32(prism_decode_menu_update(bad_hdr, 32, &mview, &err_off), PRISM_ERR_INVALID_MAGIC, "reject bad PRMM magic");

  /* Build a valid minimal empty PRMM packet (32B) and mutate fields */
  bad_hdr[0] = 'P'; bad_hdr[1] = 'R'; bad_hdr[2] = 'M'; bad_hdr[3] = 'M';
  bad_hdr[4] = 1;
  bad_hdr[8] = 32;
  CHECK_EQ_I32(prism_decode_menu_update(bad_hdr, 32, &mview, &err_off), PRISM_OK, "valid empty PRMM");
  bad_hdr[4] = 2;
  CHECK_EQ_I32(prism_decode_menu_update(bad_hdr, 32, &mview, &err_off), PRISM_ERR_UNSUPPORTED_VERSION, "reject PRMM v2");
  bad_hdr[4] = 1;
  bad_hdr[16] = 0x7F;
  CHECK_EQ_I32(prism_decode_menu_update(bad_hdr, 32, &mview, &err_off), PRISM_ERR_INVALID_FLAGS, "reject bad PRMM flags");
}

static void test_shell_workspace_menu_reactive_modal_rebuild_and_reentrancy(void) {
  CHECK_EQ_I32(prism_bridge_window_router_init(), PRISM_OK, "router init");
  mw_win_ctx_t wctx;
  mw_win_ctx_init(&wctx, 1);
  prism_window_callbacks_t cbs = mw_make_callbacks(&wctx);
  uint64_t wh = PRISM_INVALID_WINDOW_HANDLE;
  CHECK_EQ_I32(prism_bridge_window_create(PRISM_APP_KIND_WORKSPACE, 1000.0, 600.0, 1.0, &cbs, &wh), PRISM_OK, "create workspace");
  wctx.expected_handle = wh;

  test_menu_ctx_t mctx;
  test_menu_ctx_init(&mctx, wh);
  mctx.test_reentrancy_once = 1;
  prism_window_shell_callbacks_t scbs = {&mctx, test_on_menu_update};
  CHECK_EQ_I32(prism_bridge_window_set_shell_callbacks(wh, &scbs), PRISM_OK, "attach shell callbacks");

  /* Initial render -> full_reset PRMM + reentrancy guard verified inside on_menu_update */
  CHECK_EQ_I32(prism_bridge_window_render_frame(wh), PRISM_OK, "initial render");
  CHECK_EQ_I32(mw_commit_and_ack(wh, &wctx, NULL), PRISM_OK, "initial ack");
  CHECK_EQ_I32(mctx.callback_count, 1, "initial menu callback fired");
  CHECK_EQ_I32(mctx.apply_errors, 0, "0 apply errors");
  CHECK_EQ_I32(mctx.wrong_handle_count, 0, "0 wrong handle");
  CHECK_EQ_I32(mctx.reentrancy_render_rc, PRISM_ERR_REENTRANCY, "reentrant render rejected inside on_menu_update");
  CHECK_EQ_I32(mctx.reentrancy_drag_rc, PRISM_ERR_REENTRANCY, "reentrant drag query rejected inside on_menu_update");
  CHECK_EQ_I32(mctx.reentrancy_reset_rc, PRISM_ERR_REENTRANCY, "reentrant menu reset rejected inside on_menu_update");
  CHECK_EQ_I32(mctx.tree.root_count, 3, "3 root submenus (File, View, Window)");
  CHECK(prism_menu_tree_live_count(&mctx.tree) >= 12, "all workspace menu items mirrored");

  /* Verify transactional rejection of corrupted copy of real PRMM wire packet */
  CHECK(mctx.last_wire_copy != NULL && mctx.last_wire_len >= 48, "captured real PRMM wire");
  int32_t live_before_bad = prism_menu_tree_live_count(&mctx.tree);
  int32_t seq_before_bad = mctx.tree.seq;
  mctx.last_wire_copy[mctx.last_wire_len - 1] ^= 0xFF;
  int32_t bad_off = 0;
  int32_t bad_rc = prism_menu_tree_apply_bytes(&mctx.tree, mctx.last_wire_copy, mctx.last_wire_len, &bad_off);
  /* Either trailing pad non-zero or truncated/invalid; if tail byte was UTF-16 char, corrupt reserved byte at header+44 */
  if (bad_rc == PRISM_OK) {
    /* Restore and test guaranteed-invalid reserved/flags corruption instead */
    mctx.last_wire_copy[mctx.last_wire_len - 1] ^= 0xFF;
    CHECK_EQ_I32(prism_menu_tree_apply_bytes(&mctx.tree, mctx.last_wire_copy, mctx.last_wire_len, &bad_off), PRISM_OK, "restore valid");
    mctx.last_wire_copy[16] = 0x40;
    bad_rc = prism_menu_tree_apply_bytes(&mctx.tree, mctx.last_wire_copy, mctx.last_wire_len, &bad_off);
    CHECK_EQ_I32(bad_rc, PRISM_ERR_INVALID_FLAGS, "corrupt flags rejected");
  }
  CHECK_EQ_I32(prism_menu_tree_live_count(&mctx.tree), live_before_bad, "transactional: live count untouched");
  CHECK_EQ_I32(mctx.tree.seq, seq_before_bad, "transactional: seq untouched");

  /* Verify single-authority command gate & reactive enabled/checked sync */
  CHECK_EQ_I32(prism_menu_tree_can_invoke_command(&mctx.tree, PRISM_WORKSPACE_CMD_SAVE), 1, "Save initially enabled");
  const prism_menu_node_t *save_node = prism_menu_tree_find_by_command(&mctx.tree, PRISM_WORKSPACE_CMD_SAVE);
  CHECK(save_node != NULL, "found Save node");
  CHECK_EQ_I32(save_node->shortcut_modifiers, PRISM_MODIFIER_META, "macOS Cmd+S");

  prism_host_event_t ev = prism_event_menu_command(PRISM_WORKSPACE_CMD_SAVE, PRISM_MENU_COMMAND_SOURCE_MENU);
  CHECK_EQ_I32(prism_bridge_window_dispatch_event(wh, &ev), PRISM_OK, "dispatch Save command");
  CHECK_EQ_I32(mw_commit_and_ack(wh, &wctx, NULL), PRISM_OK, "ack Save");
  prism_workspace_snapshot_t snap;
  CHECK_EQ_I32(prism_bridge_window_query_workspace_snapshot(wh, &snap), PRISM_OK, "query snap");
  CHECK_EQ_I32(snap.app_menu_command_count, 1, "cmd count == 1");
  CHECK_EQ_I32(snap.last_app_menu_command_id, PRISM_WORKSPACE_CMD_SAVE, "last cmd == SAVE");

  /* Switch platform to Windows -> shortcuts update incrementally to Ctrl */
  CHECK_EQ_I32(prism_bridge_window_set_platform(wh, PRISM_PLATFORM_WINDOWS), PRISM_OK, "set Windows platform");
  ev = prism_event_idle_tick();
  CHECK_EQ_I32(prism_bridge_window_dispatch_event(wh, &ev), PRISM_OK, "sync Windows shortcuts");
  CHECK_EQ_I32(mw_commit_and_ack(wh, &wctx, NULL), PRISM_OK, "ack Windows shortcuts");
  save_node = prism_menu_tree_find_by_command(&mctx.tree, PRISM_WORKSPACE_CMD_SAVE);
  CHECK(save_node != NULL && save_node->shortcut_modifiers == PRISM_MODIFIER_CTRL, "Windows Ctrl+S");

  /* Disable Save reactively -> incremental update (1 upsert) & blocked on both C11 mirror and MoonBit */
  ev = prism_event_workspace_action(PRISM_WORKSPACE_ACTION_TOGGLE_MENU_SAVE_ENABLED, -1, 0);
  CHECK_EQ_I32(prism_bridge_window_dispatch_event(wh, &ev), PRISM_OK, "disable Save");
  CHECK_EQ_I32(mw_commit_and_ack(wh, &wctx, NULL), PRISM_OK, "ack disable Save");
  CHECK_EQ_I32(mctx.tree.last_upsert_count, 1, "O(1) single upsert on Save disabled");
  CHECK_EQ_I32(prism_menu_tree_can_invoke_command(&mctx.tree, PRISM_WORKSPACE_CMD_SAVE), 0, "C11 gate blocks disabled Save");
  ev = prism_event_menu_command(PRISM_WORKSPACE_CMD_SAVE, PRISM_MENU_COMMAND_SOURCE_ACCELERATOR);
  CHECK_EQ_I32(prism_bridge_window_dispatch_event(wh, &ev), PRISM_OK, "attempt disabled Save");
  CHECK_EQ_I32(mw_commit_and_ack(wh, &wctx, NULL), PRISM_OK, "ack attempt");
  CHECK_EQ_I32(prism_bridge_window_query_workspace_snapshot(wh, &snap), PRISM_OK, "query snap after blocked Save");
  CHECK_EQ_I32(snap.app_menu_command_count, 1, "disabled Save 0 execution");

  /* Toggle Auto-Save checkbox -> checked syncs to mirror tree */
  ev = prism_event_menu_command(PRISM_WORKSPACE_CMD_TOGGLE_AUTO_SAVE, PRISM_MENU_COMMAND_SOURCE_MENU);
  CHECK_EQ_I32(prism_bridge_window_dispatch_event(wh, &ev), PRISM_OK, "toggle Auto-Save");
  CHECK_EQ_I32(mw_commit_and_ack(wh, &wctx, NULL), PRISM_OK, "ack Auto-Save");
  const prism_menu_node_t *auto_node = prism_menu_tree_find_by_command(&mctx.tree, PRISM_WORKSPACE_CMD_TOGGLE_AUTO_SAVE);
  CHECK(auto_node != NULL && ((auto_node->state_flags & PRISM_MENU_STATE_CHECKED) != 0), "Auto-Save checked");

  /* Modal synergy: open modal -> Export CSV & New Item disabled, Dismiss Modal remains enabled */
  ev = prism_event_menu_command(PRISM_WORKSPACE_CMD_OPEN_MODAL, PRISM_MENU_COMMAND_SOURCE_MENU);
  CHECK_EQ_I32(prism_bridge_window_dispatch_event(wh, &ev), PRISM_OK, "open modal via menu");
  CHECK_EQ_I32(mw_commit_and_ack(wh, &wctx, NULL), PRISM_OK, "ack open modal");
  CHECK_EQ_I32(mctx.tree.modal_active, 1, "mirror modal_active == 1");
  CHECK_EQ_I32(prism_menu_tree_can_invoke_command(&mctx.tree, PRISM_WORKSPACE_CMD_NEW_ITEM), 0, "New Item blocked in modal");
  CHECK_EQ_I32(prism_menu_tree_can_invoke_command(&mctx.tree, PRISM_WORKSPACE_CMD_EXPORT_CSV), 0, "Export CSV blocked in modal");
  CHECK_EQ_I32(prism_menu_tree_can_invoke_command(&mctx.tree, PRISM_WORKSPACE_CMD_DISMISS_MODAL), 1, "Dismiss Modal allowed in modal");

  CHECK_EQ_I32(prism_bridge_window_query_workspace_snapshot(wh, &snap), PRISM_OK, "snap in modal");
  int32_t cnt_modal = snap.app_menu_command_count;
  ev = prism_event_menu_command(PRISM_WORKSPACE_CMD_EXPORT_CSV, PRISM_MENU_COMMAND_SOURCE_MENU);
  CHECK_EQ_I32(prism_bridge_window_dispatch_event(wh, &ev), PRISM_OK, "blocked Export CSV in modal");
  CHECK_EQ_I32(mw_commit_and_ack(wh, &wctx, NULL), PRISM_OK, "ack blocked Export CSV");
  CHECK_EQ_I32(prism_bridge_window_query_workspace_snapshot(wh, &snap), PRISM_OK, "snap after blocked Export CSV");
  CHECK_EQ_I32(snap.app_menu_command_count, cnt_modal, "Export CSV 0 execution in modal");

  ev = prism_event_menu_command(PRISM_WORKSPACE_CMD_DISMISS_MODAL, PRISM_MENU_COMMAND_SOURCE_MENU);
  CHECK_EQ_I32(prism_bridge_window_dispatch_event(wh, &ev), PRISM_OK, "dismiss modal via menu");
  CHECK_EQ_I32(mw_commit_and_ack(wh, &wctx, NULL), PRISM_OK, "ack dismiss modal");
  CHECK_EQ_I32(mctx.tree.modal_active, 0, "mirror modal_active == 0");
  CHECK_EQ_I32(prism_menu_tree_can_invoke_command(&mctx.tree, PRISM_WORKSPACE_CMD_EXPORT_CSV), 1, "Export CSV restored");

  /* Repeated menu rebuild x5 + request_menu_full_reset */
  for (int i = 0; i < 5; i++) {
    ev = prism_event_workspace_action(PRISM_WORKSPACE_ACTION_REBUILD_MENU, 0, 0);
    CHECK_EQ_I32(prism_bridge_window_dispatch_event(wh, &ev), PRISM_OK, "rebuild menu");
    CHECK_EQ_I32(mw_commit_and_ack(wh, &wctx, NULL), PRISM_OK, "ack rebuild menu");
  }
  CHECK_EQ_I32(prism_bridge_window_query_workspace_snapshot(wh, &snap), PRISM_OK, "snap after rebuild");
  CHECK_EQ_I32(snap.menu_rebuild_count, 5, "menu_rebuild_count == 5");
  CHECK(snap.active_scopes < 900, "active_scopes < 900 after 5 menu rebuilds");

  int64_t resets_before = mctx.tree.reset_count;
  CHECK_EQ_I32(prism_bridge_window_request_menu_full_reset(wh), PRISM_OK, "request menu full reset");
  CHECK_EQ_I32(prism_bridge_window_render_frame(wh), PRISM_OK, "render after menu full reset");
  CHECK_EQ_I32(mw_commit_and_ack(wh, &wctx, NULL), PRISM_OK, "ack after menu full reset");
  CHECK_EQ_I32((int32_t)(mctx.tree.reset_count - resets_before), 1, "menu reset_count +1");

  /* Teardown -> mirror tree emptied to 0 & diagnostics strictly clean */
  CHECK_EQ_I32(prism_bridge_window_destroy(wh), PRISM_OK, "destroy workspace");
  CHECK_EQ_I32(mw_apply_teardown_staged(&wctx), PRISM_OK, "apply teardown");
  CHECK_EQ_I32(prism_menu_tree_live_count(&mctx.tree), 0, "menu_live == 0 after teardown");
  prism_session_diagnostics_t diag;
  CHECK_EQ_I32(prism_bridge_window_get_diagnostics(wh, &diag), PRISM_OK, "get diag");
  CHECK_EQ_I32(diag.shell_clean, 1, "shell_clean == 1");
  CHECK_EQ_I32(diag.is_strictly_clean, 1, "is_strictly_clean == 1");
  CHECK_EQ_I32(mctx.apply_errors, 0, "0 apply errors");

  test_menu_ctx_deinit(&mctx);
  mw_win_ctx_deinit(&wctx);
}

static void test_shell_workspace_rounded_scroll_drop_dock_and_unicode_paths(void) {
  CHECK_EQ_I32(prism_bridge_window_router_init(), PRISM_OK, "router init");
  mw_win_ctx_t wctx;
  mw_win_ctx_init(&wctx, 1);
  prism_window_callbacks_t cbs = mw_make_callbacks(&wctx);
  uint64_t wh = PRISM_INVALID_WINDOW_HANDLE;
  CHECK_EQ_I32(prism_bridge_window_create(PRISM_APP_KIND_WORKSPACE, 1000.0, 600.0, 1.0, &cbs, &wh), PRISM_OK, "create workspace");
  wctx.expected_handle = wh;

  test_menu_ctx_t mctx;
  test_menu_ctx_init(&mctx, wh);
  prism_window_shell_callbacks_t scbs = {&mctx, test_on_menu_update};
  CHECK_EQ_I32(prism_bridge_window_set_shell_callbacks(wh, &scbs), PRISM_OK, "attach shell callbacks");
  CHECK_EQ_I32(prism_bridge_window_render_frame(wh), PRISM_OK, "initial render");
  CHECK_EQ_I32(mw_commit_and_ack(wh, &wctx, NULL), PRISM_OK, "initial ack");

  const uint16_t raw_p0[] = {
      'f', 'i', 'l', 'e', ':', '/', '/', '/', 't', 'm', 'p', '/',
      0x6D4B, 0x8BD5, 0x76EE, 0x5F55, '/', 0x62A5, 0x544A, '_', 0xD83D, 0xDE00, '.', 't', 'x', 't'};
  const int32_t raw_p0_len = (int32_t)(sizeof(raw_p0) / sizeof(raw_p0[0]));
  const uint16_t exp_p0[] = {
      '/', 't', 'm', 'p', '/',
      0x6D4B, 0x8BD5, 0x76EE, 0x5F55, '/', 0x62A5, 0x544A, '_', 0xD83D, 0xDE00, '.', 't', 'x', 't'};
  const int32_t exp_p0_len = (int32_t)(sizeof(exp_p0) / sizeof(exp_p0[0]));

  const uint16_t raw_p1[] = {
      'C', ':', '\\', 0x7528, 0x6237, '\\', 0x6587, 0x6863, '\\', 0x6C47, 0x603B, '_', 0xD83C, 0xDF89, '.', 'x', 'l', 's', 'x', '/'};
  const int32_t raw_p1_len = (int32_t)(sizeof(raw_p1) / sizeof(raw_p1[0]));
  const uint16_t exp_p1[] = {
      'C', ':', '/', 0x7528, 0x6237, '/', 0x6587, 0x6863, '/', 0x6C47, 0x603B, '_', 0xD83C, 0xDF89, '.', 'x', 'l', 's', 'x'};
  const int32_t exp_p1_len = (int32_t)(sizeof(exp_p1) / sizeof(exp_p1[0]));

  const uint16_t emoji_txt[] = {
      0x4F60, 0x597D, 0xD83D, 0xDE80, 'P', 'r', 'i', 's', 'm', 0xD83D, 0xDE00, 0x4E2D, 0x6587};
  const int32_t emoji_txt_len = (int32_t)(sizeof(emoji_txt) / sizeof(emoji_txt[0]));

  prism_utf16_slice_t paths[2];
  paths[0].units = raw_p0;
  paths[0].len = raw_p0_len;
  paths[1].units = raw_p1;
  paths[1].len = raw_p1_len;

  /* 1. RoundedRect 24px corner clip negative tests: (6,390), (214,390), (6,562) */
  const double corner_pts[3][2] = {{6.0, 390.0}, {214.0, 390.0}, {6.0, 562.0}};
  prism_drag_feedback_t fb;
  for (int i = 0; i < 3; i++) {
    prism_host_event_t ev = prism_event_drag_enter(
        corner_pts[i][0],
        corner_pts[i][1],
        PRISM_DROP_EFFECT_COPY | PRISM_DROP_EFFECT_MOVE,
        PRISM_DRAG_DATA_FILES | PRISM_DRAG_DATA_TEXT,
        0,
        emoji_txt,
        emoji_txt_len,
        paths,
        2);
    CHECK_EQ_I32(prism_bridge_window_dispatch_event(wh, &ev), PRISM_OK, "drag corner clip");
    CHECK_EQ_I32(mw_commit_and_ack(wh, &wctx, NULL), PRISM_OK, "ack corner clip");
    CHECK_EQ_I32(prism_bridge_window_query_drag_feedback(wh, &fb), PRISM_OK, "query corner fb");
    CHECK_EQ_I32(fb.drop_effect, PRISM_DROP_EFFECT_NONE, "rounded corner clip zero hit");
    CHECK_EQ_I32(fb.active_target_id, 0, "rounded corner clip active_target_id == 0");
  }

  /* 2. Positive hit on visible drop-files at (110, 428) + micro-damage verification */
  prism_host_event_t ev = prism_event_drag_over(
      110.0,
      428.0,
      PRISM_DROP_EFFECT_COPY | PRISM_DROP_EFFECT_MOVE,
      PRISM_DRAG_DATA_FILES,
      0,
      NULL,
      0,
      paths,
      2);
  CHECK_EQ_I32(prism_bridge_window_dispatch_event(wh, &ev), PRISM_OK, "drag over drop-files");
  CHECK_EQ_I32(mw_commit_and_ack(wh, &wctx, NULL), PRISM_OK, "ack drop-files");
  CHECK_EQ_I32(prism_bridge_window_query_drag_feedback(wh, &fb), PRISM_OK, "query drop-files fb");
  CHECK_EQ_I32(fb.drag_active, 1, "drag_active == 1");
  CHECK_EQ_I32(fb.drop_effect, PRISM_DROP_EFFECT_COPY, "drop-files Copy");
  CHECK(fb.active_target_id > 0, "drop-files active_target_id > 0");
  prism_frame_stats_t stats;
  CHECK_EQ_I32(prism_bridge_window_get_last_stats(wh, &stats), PRISM_OK, "get highlight stats");
  CHECK_EQ_I32(stats.layout_patches, 0, "highlight 0 layout patches");
  CHECK_EQ_I32(stats.text_measure_calls, 0, "highlight 0 text measure");
  CHECK(stats.damage_area > 0.0 && stats.damage_area < 25000.0, "highlight micro-damage area");

  /* DragLeave clears highlight */
  ev = prism_event_drag_leave();
  CHECK_EQ_I32(prism_bridge_window_dispatch_event(wh, &ev), PRISM_OK, "drag leave");
  CHECK_EQ_I32(mw_commit_and_ack(wh, &wctx, NULL), PRISM_OK, "ack drag leave");
  CHECK_EQ_I32(prism_bridge_window_query_drag_feedback(wh, &fb), PRISM_OK, "query leave fb");
  CHECK_EQ_I32(fb.drag_active, 0, "drag_active == 0 after leave");
  CHECK_EQ_I32(fb.drop_effect, PRISM_DROP_EFFECT_NONE, "drop_effect None after leave");

  /* 3. Scroll DropDock to 160: drop-files scrolled out (0 hit), drop-hidden visible & accepts Chinese+Emoji paths */
  ev = prism_event_workspace_action(PRISM_WORKSPACE_ACTION_SCROLL_DROP_DOCK, 160, 0);
  CHECK_EQ_I32(prism_bridge_window_dispatch_event(wh, &ev), PRISM_OK, "scroll drop dock 160");
  CHECK_EQ_I32(mw_commit_and_ack(wh, &wctx, NULL), PRISM_OK, "ack scroll drop dock");

  ev = prism_event_drag_enter(110.0, 268.0, PRISM_DROP_EFFECT_COPY, PRISM_DRAG_DATA_FILES, 0, NULL, 0, paths, 2);
  CHECK_EQ_I32(prism_bridge_window_dispatch_event(wh, &ev), PRISM_OK, "drag scrolled-out drop-files");
  CHECK_EQ_I32(mw_commit_and_ack(wh, &wctx, NULL), PRISM_OK, "ack scrolled-out");
  CHECK_EQ_I32(prism_bridge_window_query_drag_feedback(wh, &fb), PRISM_OK, "query scrolled-out fb");
  CHECK_EQ_I32(fb.drop_effect, PRISM_DROP_EFFECT_NONE, "scrolled-out drop-files zero hit");

  ev = prism_event_drag_drop(110.0, 490.0, PRISM_DROP_EFFECT_COPY, PRISM_DRAG_DATA_FILES, 0, NULL, 0, paths, 2);
  CHECK_EQ_I32(prism_bridge_window_dispatch_event(wh, &ev), PRISM_OK, "drop files on drop-hidden");
  CHECK_EQ_I32(mw_commit_and_ack(wh, &wctx, NULL), PRISM_OK, "ack drop files");
  CHECK_EQ_I32(prism_bridge_window_query_drag_feedback(wh, &fb), PRISM_OK, "query drop files fb");
  CHECK_EQ_I32(fb.last_drop_accepted, 1, "file drop accepted");
  CHECK_EQ_I32(fb.last_drop_effect, PRISM_DROP_EFFECT_COPY, "file drop Copy");
  CHECK_EQ_I32(fb.dropped_path_count, 2, "2 dropped paths");

  /* N-02: full UTF-16 readback of every normalized dropped path + buffer-too-small check */
  uint16_t got_path[64];
  int32_t got_plen = 0;
  CHECK_EQ_I32(prism_bridge_window_read_dropped_path(0, got_path, 2, &got_plen), PRISM_ERR_BUFFER_TOO_SMALL, "small cap rejected");
  CHECK_EQ_I32(got_plen, exp_p0_len, "reported exact needed len for path 0");
  CHECK_EQ_I32(prism_bridge_window_read_dropped_path(0, got_path, 64, &got_plen), PRISM_OK, "read dropped path 0");
  CHECK(u16_arrays_equal(got_path, got_plen, exp_p0, exp_p0_len), "normalized Chinese+Emoji path 0 matches 100%");
  CHECK_EQ_I32(prism_bridge_window_read_dropped_path(1, got_path, 64, &got_plen), PRISM_OK, "read dropped path 1");
  CHECK(u16_arrays_equal(got_path, got_plen, exp_p1, exp_p1_len), "normalized Win+Emoji path 1 matches 100%");
  CHECK_EQ_I32(prism_bridge_window_read_dropped_path(2, got_path, 64, &got_plen), PRISM_ERR_INVALID_ARG, "OOB path index rejected");

  /* 4. Scroll back to 0 and drop Emoji Unicode text onto drop-text at (110, 522) */
  ev = prism_event_workspace_action(PRISM_WORKSPACE_ACTION_SCROLL_DROP_DOCK, 0, 0);
  CHECK_EQ_I32(prism_bridge_window_dispatch_event(wh, &ev), PRISM_OK, "scroll back 0");
  CHECK_EQ_I32(mw_commit_and_ack(wh, &wctx, NULL), PRISM_OK, "ack scroll back");
  ev = prism_event_drag_drop(110.0, 522.0, PRISM_DROP_EFFECT_MOVE, PRISM_DRAG_DATA_TEXT, 0, emoji_txt, emoji_txt_len, NULL, 0);
  CHECK_EQ_I32(prism_bridge_window_dispatch_event(wh, &ev), PRISM_OK, "drop emoji text");
  CHECK_EQ_I32(mw_commit_and_ack(wh, &wctx, NULL), PRISM_OK, "ack drop text");
  CHECK_EQ_I32(prism_bridge_window_query_drag_feedback(wh, &fb), PRISM_OK, "query drop text fb");
  CHECK_EQ_I32(fb.last_drop_accepted, 1, "text drop accepted");
  CHECK_EQ_I32(fb.last_drop_effect, PRISM_DROP_EFFECT_MOVE, "text drop Move");
  CHECK(u16_arrays_equal(fb.dropped_text_utf16, fb.dropped_text_utf16_len, emoji_txt, emoji_txt_len), "dropped Emoji text matches 100%");

  /* 5. Modal occlusion: open modal -> background drop-files zero penetration */
  ev = prism_event_workspace_action(PRISM_WORKSPACE_ACTION_OPEN_MODAL, 0, 0);
  CHECK_EQ_I32(prism_bridge_window_dispatch_event(wh, &ev), PRISM_OK, "open modal");
  CHECK_EQ_I32(mw_commit_and_ack(wh, &wctx, NULL), PRISM_OK, "ack modal");
  ev = prism_event_drag_enter(110.0, 428.0, PRISM_DROP_EFFECT_COPY, PRISM_DRAG_DATA_FILES, 0, NULL, 0, paths, 2);
  CHECK_EQ_I32(prism_bridge_window_dispatch_event(wh, &ev), PRISM_OK, "drag during modal");
  CHECK_EQ_I32(mw_commit_and_ack(wh, &wctx, NULL), PRISM_OK, "ack drag during modal");
  CHECK_EQ_I32(prism_bridge_window_query_drag_feedback(wh, &fb), PRISM_OK, "query modal drag fb");
  CHECK_EQ_I32(fb.drop_effect, PRISM_DROP_EFFECT_NONE, "modal occludes background drop target");

  /* Close window -> strict zero-leak cleanup */
  CHECK_EQ_I32(prism_bridge_window_destroy(wh), PRISM_OK, "destroy workspace");
  CHECK_EQ_I32(mw_apply_teardown_staged(&wctx), PRISM_OK, "teardown workspace");
  CHECK_EQ_I32(prism_menu_tree_live_count(&mctx.tree), 0, "menu_live == 0");
  prism_session_diagnostics_t diag;
  CHECK_EQ_I32(prism_bridge_window_get_diagnostics(wh, &diag), PRISM_OK, "get diag");
  CHECK_EQ_I32(diag.shell_clean, 1, "shell_clean == 1");
  CHECK_EQ_I32(diag.is_strictly_clean, 1, "is_strictly_clean == 1");
  test_menu_ctx_deinit(&mctx);
  mw_win_ctx_deinit(&wctx);
}

static void test_shell_multiwindow_isolation_and_stale_handles(void) {
  CHECK_EQ_I32(prism_bridge_window_router_init(), PRISM_OK, "router init");
  mw_win_ctx_t w1, w2;
  mw_win_ctx_init(&w1, 1);
  mw_win_ctx_init(&w2, 1000);
  prism_window_callbacks_t cb1 = mw_make_callbacks(&w1);
  prism_window_callbacks_t cb2 = mw_make_callbacks(&w2);
  uint64_t wh1 = PRISM_INVALID_WINDOW_HANDLE;
  uint64_t wh2 = PRISM_INVALID_WINDOW_HANDLE;
  CHECK_EQ_I32(prism_bridge_window_create(PRISM_APP_KIND_WORKSPACE, 1000.0, 600.0, 1.0, &cb1, &wh1), PRISM_OK, "create w1");
  CHECK_EQ_I32(prism_bridge_window_create(PRISM_APP_KIND_WORKSPACE, 1000.0, 600.0, 1.0, &cb2, &wh2), PRISM_OK, "create w2");
  w1.expected_handle = wh1;
  w2.expected_handle = wh2;

  test_menu_ctx_t m1, m2;
  test_menu_ctx_init(&m1, wh1);
  test_menu_ctx_init(&m2, wh2);
  prism_window_shell_callbacks_t sc1 = {&m1, test_on_menu_update};
  prism_window_shell_callbacks_t sc2 = {&m2, test_on_menu_update};
  CHECK_EQ_I32(prism_bridge_window_set_shell_callbacks(wh1, &sc1), PRISM_OK, "set shell cb1");
  CHECK_EQ_I32(prism_bridge_window_set_shell_callbacks(wh2, &sc2), PRISM_OK, "set shell cb2");

  CHECK_EQ_I32(prism_bridge_window_render_frame(wh1), PRISM_OK, "render w1");
  CHECK_EQ_I32(mw_commit_and_ack(wh1, &w1, NULL), PRISM_OK, "ack w1");
  CHECK_EQ_I32(prism_bridge_window_render_frame(wh2), PRISM_OK, "render w2");
  CHECK_EQ_I32(mw_commit_and_ack(wh2, &w2, NULL), PRISM_OK, "ack w2");

  /* Disable Save only on w1; w2 remains enabled */
  prism_host_event_t ev = prism_event_workspace_action(PRISM_WORKSPACE_ACTION_TOGGLE_MENU_SAVE_ENABLED, -1, 0);
  CHECK_EQ_I32(prism_bridge_window_dispatch_event(wh1, &ev), PRISM_OK, "disable Save w1");
  CHECK_EQ_I32(mw_commit_and_ack(wh1, &w1, NULL), PRISM_OK, "ack disable Save w1");
  CHECK_EQ_I32(prism_menu_tree_can_invoke_command(&m1.tree, PRISM_WORKSPACE_CMD_SAVE), 0, "w1 Save disabled");
  CHECK_EQ_I32(prism_menu_tree_can_invoke_command(&m2.tree, PRISM_WORKSPACE_CMD_SAVE), 1, "w2 Save still enabled");

  /* Close w1 -> w1 menu_live == 0, w2 menu_live unchanged; stale handle rejected */
  int32_t m2_live = prism_menu_tree_live_count(&m2.tree);
  CHECK_EQ_I32(prism_bridge_window_destroy(wh1), PRISM_OK, "destroy w1");
  CHECK_EQ_I32(mw_apply_teardown_staged(&w1), PRISM_OK, "teardown w1");
  CHECK_EQ_I32(prism_menu_tree_live_count(&m1.tree), 0, "w1 menu_live == 0");
  CHECK_EQ_I32(prism_menu_tree_live_count(&m2.tree), m2_live, "w2 menu_live intact");
  prism_drag_feedback_t fb;
  CHECK_EQ_I32(prism_bridge_window_query_drag_feedback(wh1, &fb), PRISM_ERR_STALE_WINDOW, "stale w1 drag fb rejected");
  CHECK_EQ_I32(prism_bridge_window_request_menu_full_reset(wh1), PRISM_ERR_STALE_WINDOW, "stale w1 menu reset rejected");

  CHECK_EQ_I32(prism_bridge_window_destroy(wh2), PRISM_OK, "destroy w2");
  CHECK_EQ_I32(mw_apply_teardown_staged(&w2), PRISM_OK, "teardown w2");
  CHECK_EQ_I32(prism_menu_tree_live_count(&m2.tree), 0, "w2 menu_live == 0");
  CHECK_EQ_I32(m1.wrong_handle_count + m2.wrong_handle_count, 0, "0 cross-window menu leaks");
  CHECK_EQ_I32(m1.apply_errors + m2.apply_errors, 0, "0 menu apply errors");
  test_menu_ctx_deinit(&m1);
  test_menu_ctx_deinit(&m2);
  mw_win_ctx_deinit(&w1);
  mw_win_ctx_deinit(&w2);
}

static void test_custom_app_root_entry_and_boundaries(void) {
  CHECK_EQ_I32(prism_bridge_window_router_init(), PRISM_OK, "custom root router init");

  /* Negative boundary checks: NULL handle/callbacks and invalid app_kind must fail cleanly */
  uint64_t bad_h = PRISM_INVALID_WINDOW_HANDLE;
  mw_win_ctx_t bad_ctx;
  mw_win_ctx_init(&bad_ctx, 5000);
  prism_window_callbacks_t bad_cb = mw_make_callbacks(&bad_ctx);
  CHECK_EQ_I32(
      prism_bridge_window_create_app(800.0, 600.0, 1.0, NULL, &bad_h),
      PRISM_ERR_INVALID_ARG,
      "create_app NULL callbacks rejected");
  CHECK_EQ_I32(
      prism_bridge_window_create_app(800.0, 600.0, 1.0, &bad_cb, NULL),
      PRISM_ERR_INVALID_ARG,
      "create_app NULL out_handle rejected");
  CHECK_EQ_I32(
      prism_bridge_window_create_app(-10.0, 600.0, 1.0, &bad_cb, &bad_h),
      PRISM_ERR_INVALID_ARG,
      "create_app negative width rejected");
  CHECK_EQ_I32(
      prism_bridge_window_create(999, 800.0, 600.0, 1.0, &bad_cb, &bad_h),
      PRISM_ERR_INVALID_ARG,
      "invalid app_kind 999 rejected");
  mw_win_ctx_deinit(&bad_ctx);

  /* Path 1: direct prism_bridge_window_create_app (app_entry.mbt::custom_app_root) */
  mw_win_ctx_t w_app;
  mw_win_ctx_init(&w_app, 6000);
  prism_window_callbacks_t cb_app = mw_make_callbacks(&w_app);
  uint64_t wh_app = PRISM_INVALID_WINDOW_HANDLE;
  CHECK_EQ_I32(
      prism_bridge_window_create_app(1000.0, 600.0, 1.0, &cb_app, &wh_app),
      PRISM_OK,
      "prism_bridge_window_create_app succeeded");
  CHECK(prism_window_handle_is_valid(wh_app), "custom app handle valid");
  w_app.expected_handle = wh_app;

  /* Path 2: prism_bridge_window_create(PRISM_APP_KIND_CUSTOM, ...) concurrently */
  mw_win_ctx_t w_kind;
  mw_win_ctx_init(&w_kind, 7000);
  prism_window_callbacks_t cb_kind = mw_make_callbacks(&w_kind);
  uint64_t wh_kind = PRISM_INVALID_WINDOW_HANDLE;
  CHECK_EQ_I32(
      prism_bridge_window_create(
          PRISM_APP_KIND_CUSTOM, 1000.0, 600.0, 2.0, &cb_kind, &wh_kind),
      PRISM_OK,
      "prism_bridge_window_create(PRISM_APP_KIND_CUSTOM) succeeded");
  CHECK(prism_window_handle_is_valid(wh_kind) && wh_kind != wh_app, "distinct custom handles");
  w_kind.expected_handle = wh_kind;

  CHECK_EQ_I32(prism_bridge_window_render_frame(wh_app), PRISM_OK, "render create_app frame 0");
  CHECK_EQ_I32(mw_commit_and_ack(wh_app, &w_app, NULL), PRISM_OK, "ack create_app frame 0");
  CHECK_EQ_I32(prism_bridge_window_render_frame(wh_kind), PRISM_OK, "render CUSTOM frame 0");
  CHECK_EQ_I32(mw_commit_and_ack(wh_kind, &w_kind, NULL), PRISM_OK, "ack CUSTOM frame 0");

  /* Default app_entry.mbt mounts workspace_app_root: verify live snapshot & interaction */
  prism_workspace_snapshot_t snap;
  memset(&snap, 0, sizeof(snap));
  CHECK_EQ_I32(
      prism_bridge_window_query_workspace_snapshot(wh_app, &snap),
      PRISM_OK,
      "query snapshot on create_app window");
  CHECK_EQ_I32(snap.valid, 1, "default custom_app_root mounts workspace snapshot");
  CHECK_EQ_I32(snap.table_item_count, 100000, "custom_app_root 100k table items");

  prism_host_event_t ev = prism_event_workspace_action(
      PRISM_WORKSPACE_ACTION_SCROLL_TABLE_TO_ROW, 42, 0);
  CHECK_EQ_I32(prism_bridge_window_dispatch_event(wh_kind, &ev), PRISM_OK, "scroll custom root");
  CHECK_EQ_I32(mw_commit_and_ack(wh_kind, &w_kind, NULL), PRISM_OK, "ack scroll custom root");

  /* Strict no-next-frame destroy for both windows */
  CHECK_EQ_I32(prism_bridge_window_destroy(wh_app), PRISM_OK, "destroy wh_app");
  CHECK_EQ_I32(mw_apply_teardown_staged(&w_app), PRISM_OK, "teardown wh_app");
  CHECK_EQ_I32(prism_bridge_window_destroy(wh_kind), PRISM_OK, "destroy wh_kind");
  CHECK_EQ_I32(mw_apply_teardown_staged(&w_kind), PRISM_OK, "teardown wh_kind");

  prism_session_diagnostics_t diag1, diag2;
  CHECK_EQ_I32(prism_bridge_window_get_diagnostics(wh_app, &diag1), PRISM_OK, "diag wh_app");
  CHECK_EQ_I32(prism_bridge_window_get_diagnostics(wh_kind, &diag2), PRISM_OK, "diag wh_kind");
  CHECK_EQ_I32(diag1.is_window_strictly_clean, 1, "wh_app strictly clean");
  CHECK_EQ_I32(diag2.is_window_strictly_clean, 1, "wh_kind strictly clean");
  CHECK_EQ_I32((int32_t)w_app.pool.active_count, 0, "wh_app text pool drained");
  CHECK_EQ_I32((int32_t)w_kind.pool.active_count, 0, "wh_kind text pool drained");

  mw_win_ctx_deinit(&w_app);
  mw_win_ctx_deinit(&w_kind);
}

/* ---- Test 29 (Q-08 M-02.1): 200-round full-stack 8-stage endurance & OS RSS steady-state ---- */

typedef struct c11_endurance_acc {
  int64_t layout_visited;
  int64_t layout_cache_hits;
  int64_t scene_recomputed;
  int32_t max_scene_recomputed;
  int64_t commit_bytes;
} c11_endurance_acc_t;

static void c11_endurance_record_stats(uint64_t wh, c11_endurance_acc_t *acc) {
  prism_frame_stats_t st;
  memset(&st, 0, sizeof(st));
  if (prism_bridge_window_get_last_stats(wh, &st) == PRISM_OK) {
    acc->layout_visited += (int64_t)st.layout_visited_nodes;
    acc->layout_cache_hits += (int64_t)st.layout_cache_hits;
    acc->scene_recomputed += (int64_t)st.scene_recomputed_nodes;
    if (st.scene_recomputed_nodes > acc->max_scene_recomputed) {
      acc->max_scene_recomputed = st.scene_recomputed_nodes;
    }
    acc->commit_bytes += (int64_t)st.commit_bytes;
  }
}

typedef struct c11_endurance_img_tracker {
  int32_t live_count;
  int64_t alloc_count;
  int64_t release_count;
} c11_endurance_img_tracker_t;

static void c11_endurance_img_native_destroy(
    void *ctx_ptr,
    int32_t image_id,
    void *native_handle) {
  (void)image_id;
  c11_endurance_img_tracker_t *tr = (c11_endurance_img_tracker_t *)ctx_ptr;
  if (native_handle != NULL) {
    free(native_handle);
    if (tr != NULL) {
      tr->live_count -= 1;
      tr->release_count += 1;
    }
  }
}

static void test_m02_c11_endurance_200_rounds_and_rss_steady_state(void) {
  CHECK_EQ_I32(prism_bridge_window_router_init(), PRISM_OK, "endurance router init");

  const int32_t rounds = 250;
  c11_endurance_acc_t acc;
  memset(&acc, 0, sizeof(acc));
  int64_t total_shaped_alloc = 0;
  int64_t total_shaped_release = 0;
  int64_t total_linear_grad_ops = 0;
  int64_t total_radial_grad_ops = 0;
  int64_t total_path_fill_ops = 0;
  int64_t total_path_stroke_ops = 0;
  int64_t total_clip_path_ops = 0;
  int64_t total_box_shadow_ops = 0;
  int64_t total_image_ops = 0;
  int64_t total_image_pool_hits = 0;
  int32_t total_overlay_text_checks = 0;
  c11_endurance_img_tracker_t img_tracker;
  memset(&img_tracker, 0, sizeof(img_tracker));
  uint8_t showcase_rgba[16 * 16 * 4];
  for (int i = 0; i < 16 * 16; i++) {
    showcase_rgba[i * 4 + 0] = 236;
    showcase_rgba[i * 4 + 1] = 36;
    showcase_rgba[i * 4 + 2] = 164;
    showcase_rgba[i * 4 + 3] = 255;
  }
  int32_t blink_4k_samples = 0;
  double max_4k_blink_damage_area = 0.0;
  int32_t blink_4k_measure_calls = 0;

  const uint16_t u16_marked[4] = {0x4E2DU, 0x6587U, 0x62FCU, 0x97F3U}; /* 中文拼音 */
  const uint16_t u16_commit[2] = {0x4E2DU, 0x6587U};                   /* 中文 */
  const uint16_t u16_expected_text[7] = {'H', 'e', 'l', 'l', 'o', 0x4E2DU, 0x6587U};
  const uint16_t raw_p0[] = {
      'f', 'i', 'l', 'e', ':', '/', '/', '/', 't', 'm', 'p', '/',
      0x6D4B, 0x8BD5, 0x76EE, 0x5F55, '/', 0x62A5, 0x544A, '_', 0xD83D, 0xDE00, '.', 't', 'x', 't'};
  const int32_t raw_p0_len = (int32_t)(sizeof(raw_p0) / sizeof(raw_p0[0]));
  const uint16_t raw_p1[] = {
      'C', ':', '\\', 0x7528, 0x6237, '\\', 0x6587, 0x6863, '\\', 0x6C47, 0x603B, '_', 0xD83C, 0xDF89, '.', 'x', 'l', 's', 'x', '/'};
  const int32_t raw_p1_len = (int32_t)(sizeof(raw_p1) / sizeof(raw_p1[0]));
  const uint16_t emoji_txt[] = {
      0x4F60, 0x597D, 0xD83D, 0xDE80, 'P', 'r', 'i', 's', 'm', 0xD83D, 0xDE00, 0x4E2D, 0x6587};
  const int32_t emoji_txt_len = (int32_t)(sizeof(emoji_txt) / sizeof(emoji_txt[0]));
  prism_utf16_slice_t drag_paths[2];
  drag_paths[0].units = raw_p0;
  drag_paths[0].len = raw_p0_len;
  drag_paths[1].units = raw_p1;
  drag_paths[1].len = raw_p1_len;

  uint64_t rss_r0 = c11_sample_process_rss_bytes();
  CHECK(rss_r0 > 0ULL, "OS RSS sample before round 0 must be > 0");
  uint64_t rss_r25 = 0ULL;
  uint64_t rss_r50 = 0ULL;
  uint64_t rss_r100 = 0ULL;
  uint64_t rss_r150 = 0ULL;
  uint64_t rss_r200 = 0ULL;
  uint64_t rss_r250 = 0ULL;

  for (int32_t r = 0; r < rounds; r++) {
    int32_t use_windows = (r % 2 == 1);
    int32_t platform = use_windows ? PRISM_PLATFORM_WINDOWS : PRISM_PLATFORM_MACOS;
    int32_t primary_mod = use_windows ? PRISM_MODIFIER_CTRL : PRISM_MODIFIER_META;

    /* Stage 1: Multi-window concurrent creation (100k workspace + companion auxiliary window). */
    mw_win_ctx_t ws_ctx, aux_ctx;
    mw_win_ctx_init(&ws_ctx, 1);
    mw_win_ctx_init(&aux_ctx, 10000);
    prism_window_callbacks_t ws_cb = mw_make_callbacks(&ws_ctx);
    prism_window_callbacks_t aux_cb = mw_make_callbacks(&aux_ctx);
    uint64_t ws = PRISM_INVALID_WINDOW_HANDLE;
    uint64_t aux = PRISM_INVALID_WINDOW_HANDLE;
    CHECK_EQ_I32(
        prism_bridge_window_create(PRISM_APP_KIND_WORKSPACE, 1000.0, 600.0, 1.0, &ws_cb, &ws),
        PRISM_OK,
        "endurance create workspace");
    CHECK_EQ_I32(
        prism_bridge_window_create(
            (r % 2 == 0) ? PRISM_APP_KIND_COUNTER : PRISM_APP_KIND_DPI_SEAM_TEST,
            400.0,
            300.0,
            2.0,
            &aux_cb,
            &aux),
        PRISM_OK,
        "endurance create aux window");
    ws_ctx.expected_handle = ws;
    aux_ctx.expected_handle = aux;
    CHECK_EQ_I32(prism_bridge_window_active_count(), 2, "2 active windows");

    prism_window_interaction_callbacks_t ws_icbs = mw_make_interaction_callbacks(&ws_ctx);
    CHECK_EQ_I32(prism_bridge_window_set_interaction_callbacks(ws, &ws_icbs), PRISM_OK, "attach interaction cbs");
    CHECK_EQ_I32(prism_bridge_window_set_platform(ws, platform), PRISM_OK, "set platform");

    test_a11y_ctx_t actx;
    test_a11y_ctx_init(&actx);
    actx.expected_handle = ws;
    prism_window_a11y_callbacks_t acbs = {&actx, test_cb_on_a11y_update};
    CHECK_EQ_I32(prism_bridge_window_set_a11y_callbacks(ws, &acbs), PRISM_OK, "attach a11y cbs");

    test_menu_ctx_t mctx;
    test_menu_ctx_init(&mctx, ws);
    prism_window_shell_callbacks_t scbs = {&mctx, test_on_menu_update};
    CHECK_EQ_I32(prism_bridge_window_set_shell_callbacks(ws, &scbs), PRISM_OK, "attach shell cbs");

    /* Register WORKSPACE_SHOWCASE_IMAGE_ID (1001) in per-round prism_image_pool_t with native GPU mock. */
    prism_image_pool_t img_pool;
    CHECK_EQ_I32(
        prism_image_pool_init(&img_pool, 1, c11_endurance_img_native_destroy, &img_tracker),
        PRISM_OK,
        "endurance image pool init");
    CHECK_EQ_I32(
        prism_image_pool_register_rgba8_with_id(&img_pool, 1001, 16, 16, showcase_rgba, 16 * 4),
        PRISM_OK,
        "endurance register showcase image 1001");
    void *fake_tex = malloc(16);
    CHECK(fake_tex != NULL, "endurance mock native image alloc");
    img_tracker.live_count += 1;
    img_tracker.alloc_count += 1;
    CHECK_EQ_I32(
        prism_image_pool_set_native(&img_pool, 1001, fake_tex, (uint64_t)(r + 1)),
        PRISM_OK,
        "endurance attach mock native image");
    ws_ctx.image_pool = &img_pool;

    CHECK_EQ_I32(prism_bridge_window_render_frame(ws), PRISM_OK, "render ws frame 0");
    CHECK_EQ_I32(mw_commit_and_ack(ws, &ws_ctx, NULL), PRISM_OK, "ack ws frame 0");
    c11_endurance_record_stats(ws, &acc);
    CHECK(ws_ctx.last_linear_grad_ops >= 1, "frame 0 decoded linear gradient");
    CHECK(ws_ctx.last_radial_grad_ops >= 1, "frame 0 decoded radial gradient");
    CHECK(ws_ctx.last_path_fill_ops >= 1, "frame 0 decoded Bezier path fill");
    CHECK(ws_ctx.last_path_stroke_ops >= 1, "frame 0 decoded Bezier path stroke");
    CHECK(ws_ctx.last_clip_path_ops >= 1, "frame 0 decoded PushClipPath");
    CHECK(ws_ctx.last_showcase_image_ops >= 1, "frame 0 decoded DrawImage 1001");
    CHECK(ws_ctx.image_pool_verify_hits >= 1 && ws_ctx.image_pool_verify_errors == 0,
          "frame 0 image pool lookup verified RGBA8 + native handle");
    total_linear_grad_ops += (int64_t)ws_ctx.last_linear_grad_ops;
    total_radial_grad_ops += (int64_t)ws_ctx.last_radial_grad_ops;
    total_path_fill_ops += (int64_t)ws_ctx.last_path_fill_ops;
    total_path_stroke_ops += (int64_t)ws_ctx.last_path_stroke_ops;
    total_clip_path_ops += (int64_t)ws_ctx.last_clip_path_ops;
    total_image_ops += (int64_t)ws_ctx.last_showcase_image_ops;
    CHECK_EQ_I32(prism_bridge_window_render_frame(aux), PRISM_OK, "render aux frame 0");
    CHECK_EQ_I32(mw_commit_and_ack(aux, &aux_ctx, NULL), PRISM_OK, "ack aux frame 0");
    c11_endurance_record_stats(aux, &acc);

    /* Stage 2: 100,000-row virtual table scroll & same-key reorder. */
    prism_host_event_t ev;
    ev = prism_event_workspace_action(PRISM_WORKSPACE_ACTION_FOCUS_EDITOR, 0, 0);
    CHECK_EQ_I32(mw_send_and_ack(ws, &ws_ctx, &ev), PRISM_OK, "focus editor");
    c11_endurance_record_stats(ws, &acc);
    ev = prism_event_workspace_action(PRISM_WORKSPACE_ACTION_REORDER_ROWS, 0, 2);
    CHECK_EQ_I32(mw_send_and_ack(ws, &ws_ctx, &ev), PRISM_OK, "reorder 0->2");
    c11_endurance_record_stats(ws, &acc);
    ev = prism_event_workspace_action(
        PRISM_WORKSPACE_ACTION_SCROLL_TABLE_TO_ROW, 5000 + (r % 50) * 100, 0);
    CHECK_EQ_I32(mw_send_and_ack(ws, &ws_ctx, &ev), PRISM_OK, "scroll offscreen");
    c11_endurance_record_stats(ws, &acc);
    prism_workspace_snapshot_t snap;
    CHECK_EQ_I32(prism_bridge_window_query_workspace_snapshot(ws, &snap), PRISM_OK, "snap offscreen");
    CHECK_EQ_I32(snap.table_item_count, 100000, "100k table items");
    CHECK(snap.table_mounted_count > 0 && snap.table_mounted_count <= 25, "bounded mounted <= 25");
    CHECK_EQ_I32(snap.table_pinned_count, 1, "1 pinned row");
    CHECK_EQ_I32(snap.active_row_mount_count, 1, "pinned row zero unmount");
    CHECK_EQ_I32(snap.active_row_index, 2, "reordered index == 2");
    ev = prism_event_workspace_action(PRISM_WORKSPACE_ACTION_SCROLL_TABLE_TO_ROW, 0, 0);
    CHECK_EQ_I32(mw_send_and_ack(ws, &ws_ctx, &ev), PRISM_OK, "scroll back 0");
    c11_endurance_record_stats(ws, &acc);

    /* Stage 3: Live Resize & DPI switch + periodic 4K (3840x2160) caret blink micro-damage. */
    ev = prism_event_resize(1120.0, 660.0, 2.0);
    CHECK_EQ_I32(mw_send_and_ack(ws, &ws_ctx, &ev), PRISM_OK, "resize 2.0x");
    c11_endurance_record_stats(ws, &acc);
    ev = prism_event_resize(1000.0, 600.0, 1.25);
    CHECK_EQ_I32(mw_send_and_ack(ws, &ws_ctx, &ev), PRISM_OK, "resize 1.25x");
    c11_endurance_record_stats(ws, &acc);
    ev = prism_event_resize(1000.0, 600.0, 1.0);
    CHECK_EQ_I32(mw_send_and_ack(ws, &ws_ctx, &ev), PRISM_OK, "resize 1.0x");
    c11_endurance_record_stats(ws, &acc);

    if (r == 0 || r == 24 || r == 49 || r == 99 || r == 149 || r == 199 || r == 249) {
      ev = prism_event_resize(3840.0, 2160.0, 1.0);
      CHECK_EQ_I32(mw_send_and_ack(ws, &ws_ctx, &ev), PRISM_OK, "resize 4K");
      c11_endurance_record_stats(ws, &acc);
      ev = prism_event_idle_tick();
      CHECK_EQ_I32(mw_send_and_ack(ws, &ws_ctx, &ev), PRISM_OK, "4K idle tick");
      prism_frame_stats_t st_4k;
      CHECK_EQ_I32(prism_bridge_window_get_last_stats(ws, &st_4k), PRISM_OK, "4K idle stats");
      CHECK_EQ_I32(st_4k.is_noop, 1, "4K idle is noop");

      for (int b = 0; b < 2; b++) {
        ev = prism_event_caret_blink_tick();
        CHECK_EQ_I32(mw_send_and_ack(ws, &ws_ctx, &ev), PRISM_OK, "4K blink tick");
        CHECK_EQ_I32(prism_bridge_window_get_last_stats(ws, &st_4k), PRISM_OK, "4K blink stats");
        c11_endurance_record_stats(ws, &acc);
        CHECK_EQ_I32(st_4k.layout_patches, 0, "4K blink 0 layout patches");
        CHECK_EQ_I32(st_4k.text_measure_calls, 0, "4K blink 0 text measures");
        CHECK_EQ_I32(st_4k.damage_rect_count, 1, "4K blink 1 damage rect");
        CHECK(st_4k.damage_area > 0.0 && st_4k.damage_area < 1000.0, "4K blink damage < 1000 px^2");
        if (st_4k.damage_area > max_4k_blink_damage_area) {
          max_4k_blink_damage_area = st_4k.damage_area;
        }
        blink_4k_measure_calls += st_4k.text_measure_calls;
      }
      blink_4k_samples += 1;

      ev = prism_event_resize(1000.0, 600.0, 1.0);
      CHECK_EQ_I32(mw_send_and_ack(ws, &ws_ctx, &ev), PRISM_OK, "resize back from 4K");
      c11_endurance_record_stats(ws, &acc);
    }

    /* Stage 4: Chinese IME composition + clipboard copy/paste + platform primary Undo. */
    ev = prism_event_key(PRISM_KEY_KIND_DOWN, PRISM_KEY_CODE_END, 0, 0, NULL, 0);
    CHECK_EQ_I32(mw_send_and_ack(ws, &ws_ctx, &ev), PRISM_OK, "End key");
    c11_endurance_record_stats(ws, &acc);
    ev = prism_event_ime_set_marked_text(u16_marked, 4, 0, 2, PRISM_IME_NO_REPLACEMENT, 0);
    CHECK_EQ_I32(mw_send_and_ack(ws, &ws_ctx, &ev), PRISM_OK, "IME setMarkedText");
    c11_endurance_record_stats(ws, &acc);
    CHECK_EQ_I32(prism_bridge_window_query_workspace_snapshot(ws, &snap), PRISM_OK, "snap marked");
    CHECK_EQ_I32(snap.editor_has_marked, 1, "editor_has_marked == 1");
    ev = prism_event_ime_insert_text(u16_commit, 2, PRISM_IME_NO_REPLACEMENT, 0);
    CHECK_EQ_I32(mw_send_and_ack(ws, &ws_ctx, &ev), PRISM_OK, "IME commit 中文");
    c11_endurance_record_stats(ws, &acc);

    const uint16_t k_a = 'a', k_c = 'c', k_v = 'v', k_z = 'z';
    ev = prism_event_key(PRISM_KEY_KIND_DOWN, PRISM_KEY_CODE_CHAR, 'a', primary_mod, &k_a, 1);
    CHECK_EQ_I32(mw_send_and_ack(ws, &ws_ctx, &ev), PRISM_OK, "Select All");
    ev = prism_event_key(PRISM_KEY_KIND_DOWN, PRISM_KEY_CODE_CHAR, 'c', primary_mod, &k_c, 1);
    CHECK_EQ_I32(mw_send_and_ack(ws, &ws_ctx, &ev), PRISM_OK, "Copy");
    ev = prism_event_key(PRISM_KEY_KIND_DOWN, PRISM_KEY_CODE_END, 0, 0, NULL, 0);
    CHECK_EQ_I32(mw_send_and_ack(ws, &ws_ctx, &ev), PRISM_OK, "End");
    ev = prism_event_key(PRISM_KEY_KIND_DOWN, PRISM_KEY_CODE_CHAR, 'v', primary_mod, &k_v, 1);
    CHECK_EQ_I32(mw_send_and_ack(ws, &ws_ctx, &ev), PRISM_OK, "Paste");
    ev = prism_event_key(PRISM_KEY_KIND_DOWN, PRISM_KEY_CODE_CHAR, 'z', primary_mod, &k_z, 1);
    CHECK_EQ_I32(mw_send_and_ack(ws, &ws_ctx, &ev), PRISM_OK, "Undo");
    c11_endurance_record_stats(ws, &acc);
    CHECK_EQ_I32(prism_bridge_window_query_workspace_snapshot(ws, &snap), PRISM_OK, "snap post undo");
    CHECK_EQ_I32(snap.editor_has_marked, 0, "marked cleared");
    CHECK(u16_arrays_equal(snap.editor_text_utf16, snap.editor_text_utf16_len, u16_expected_text, 7),
          "editor_text == Hello中文 after paste+undo");

    /* Stage 5: Hover Tooltip + ContextMenu (blurred BoxShadow & visible DrawTextRun) + Modal FocusTrap. */
    ev = prism_event_pointer_move(0, 276.0, 18.0, 0);
    CHECK_EQ_I32(mw_send_and_ack(ws, &ws_ctx, &ev), PRISM_OK, "hover Modal tooltip");
    CHECK(ws_ctx.last_box_shadow_ops >= 1, "tooltip emitted BoxShadow");
    CHECK(mw_find_drawn_id_by_ascii(&ws_ctx, "Open confirm dialog (Cmd+Shift+M)") > 0,
          "tooltip emitted visible DrawTextRun");
    total_box_shadow_ops += (int64_t)ws_ctx.last_box_shadow_ops;
    ev = prism_event_pointer_move(0, 10.0, 10.0, 0);
    CHECK_EQ_I32(mw_send_and_ack(ws, &ws_ctx, &ev), PRISM_OK, "leave Modal tooltip");
    CHECK_EQ_I32(mw_find_drawn_id_by_ascii(&ws_ctx, "Open confirm dialog (Cmd+Shift+M)"), 0,
                 "tooltip DrawTextRun retired on leave");
    total_overlay_text_checks += 1;

    ev = prism_event_workspace_action(PRISM_WORKSPACE_ACTION_OPEN_CONTEXT_MENU, 420, 160);
    CHECK_EQ_I32(mw_send_and_ack(ws, &ws_ctx, &ev), PRISM_OK, "open context menu");
    CHECK_EQ_I32(prism_bridge_window_query_workspace_snapshot(ws, &snap), PRISM_OK, "snap ctx open");
    CHECK_EQ_I32(snap.context_menu_open, 1, "context_menu_open == 1");
    CHECK(ws_ctx.last_box_shadow_ops >= 1, "context menu emitted BoxShadow");
    CHECK(mw_find_drawn_id_by_ascii(&ws_ctx, "Pin Active Row") > 0, "menu emitted Pin Active Row");
    CHECK(mw_find_drawn_id_by_ascii(&ws_ctx, "Open Confirm Dialog") > 0, "menu emitted Open Confirm Dialog");
    total_box_shadow_ops += (int64_t)ws_ctx.last_box_shadow_ops;
    ev = prism_event_pointer_down(0, 436.0, 176.0, PRISM_MOUSE_BUTTON_LEFT, 1, 0);
    CHECK_EQ_I32(mw_send_and_ack(ws, &ws_ctx, &ev), PRISM_OK, "ctx menu click down");
    ev = prism_event_pointer_up(0, 436.0, 176.0, PRISM_MOUSE_BUTTON_LEFT, 1, 0);
    CHECK_EQ_I32(mw_send_and_ack(ws, &ws_ctx, &ev), PRISM_OK, "ctx menu click up");
    CHECK_EQ_I32(prism_bridge_window_query_workspace_snapshot(ws, &snap), PRISM_OK, "snap ctx close");
    CHECK_EQ_I32(snap.context_menu_open, 0, "context_menu_open == 0");
    CHECK_EQ_I32(mw_find_drawn_id_by_ascii(&ws_ctx, "Pin Active Row"), 0, "menu text retired on close");
    total_overlay_text_checks += 1;

    ev = prism_event_workspace_action(PRISM_WORKSPACE_ACTION_OPEN_MODAL, 0, 0);
    CHECK_EQ_I32(mw_send_and_ack(ws, &ws_ctx, &ev), PRISM_OK, "open modal");
    CHECK(ws_ctx.last_box_shadow_ops >= 1, "modal emitted BoxShadow");
    CHECK(mw_find_drawn_id_by_ascii(&ws_ctx, "Confirm Dialog") > 0, "modal emitted Confirm Dialog");
    total_box_shadow_ops += (int64_t)ws_ctx.last_box_shadow_ops;
    total_overlay_text_checks += 1;
    prism_interaction_state_t ist;
    CHECK_EQ_I32(prism_bridge_window_query_interaction_state(ws, &ist), PRISM_OK, "ist in modal");
    CHECK_EQ_I32(ist.trap_depth, 1, "trap_depth == 1");
    ev = prism_event_key(PRISM_KEY_KIND_DOWN, PRISM_KEY_CODE_TAB, 0, 0, NULL, 0);
    CHECK_EQ_I32(mw_send_and_ack(ws, &ws_ctx, &ev), PRISM_OK, "Tab inside modal");
    CHECK_EQ_I32(prism_bridge_window_query_interaction_state(ws, &ist), PRISM_OK, "ist after Tab");
    CHECK_EQ_I32(ist.trap_depth, 1, "still trapped");
    ev = prism_event_workspace_action(PRISM_WORKSPACE_ACTION_CLOSE_MODAL, 0, 0);
    CHECK_EQ_I32(mw_send_and_ack(ws, &ws_ctx, &ev), PRISM_OK, "close modal");
    CHECK_EQ_I32(prism_bridge_window_query_interaction_state(ws, &ist), PRISM_OK, "ist post modal");
    CHECK_EQ_I32(ist.trap_depth, 0, "trap_depth == 0");

    /* Stage 6: A11y query/action + Native Menu command/gate + External Unicode/Emoji DnD. */
    const prism_a11y_node_t *tbl = prism_a11y_tree_find_exposed_by_role_and_name(
        &actx.tree, PRISM_A11Y_ROLE_TABLE, "Workspace Table");
    CHECK(tbl != NULL && tbl->row_count == 100000, "a11y table 100k");
    const prism_a11y_node_t *arch = prism_a11y_tree_find_exposed_by_role_and_name(
        &actx.tree, PRISM_A11Y_ROLE_TREE_ITEM, "Archive");
    CHECK(arch != NULL && arch->node_id > 0, "a11y Archive node");
    ev = prism_event_a11y_action(arch->node_id, PRISM_A11Y_ACTION_EXPAND_COLLAPSE, NULL, 0);
    CHECK_EQ_I32(mw_send_and_ack(ws, &ws_ctx, &ev), PRISM_OK, "a11y expand Archive");
    CHECK_EQ_I32(prism_bridge_window_query_workspace_snapshot(ws, &snap), PRISM_OK, "snap expanded");
    CHECK_EQ_I32(snap.tree_visible_count, 24, "Archive expanded -> 24");

    ev = prism_event_menu_command(PRISM_WORKSPACE_CMD_SAVE, PRISM_MENU_COMMAND_SOURCE_MENU);
    CHECK_EQ_I32(mw_send_and_ack(ws, &ws_ctx, &ev), PRISM_OK, "menu Save");
    CHECK_EQ_I32(prism_bridge_window_query_workspace_snapshot(ws, &snap), PRISM_OK, "snap Save");
    CHECK_EQ_I32(snap.app_menu_command_count, 1, "Save executed");
    ev = prism_event_workspace_action(PRISM_WORKSPACE_ACTION_TOGGLE_MENU_SAVE_ENABLED, -1, 0);
    CHECK_EQ_I32(mw_send_and_ack(ws, &ws_ctx, &ev), PRISM_OK, "disable Save");
    CHECK_EQ_I32(prism_menu_tree_can_invoke_command(&mctx.tree, PRISM_WORKSPACE_CMD_SAVE), 0, "Save disabled");
    ev = prism_event_menu_command(PRISM_WORKSPACE_CMD_SAVE, PRISM_MENU_COMMAND_SOURCE_ACCELERATOR);
    CHECK_EQ_I32(mw_send_and_ack(ws, &ws_ctx, &ev), PRISM_OK, "blocked Save");
    CHECK_EQ_I32(prism_bridge_window_query_workspace_snapshot(ws, &snap), PRISM_OK, "snap blocked Save");
    CHECK_EQ_I32(snap.app_menu_command_count, 1, "blocked Save 0 execution");
    ev = prism_event_workspace_action(PRISM_WORKSPACE_ACTION_TOGGLE_MENU_SAVE_ENABLED, 1, 0);
    CHECK_EQ_I32(mw_send_and_ack(ws, &ws_ctx, &ev), PRISM_OK, "re-enable Save");

    ev = prism_event_drag_enter(
        110.0, 428.0, PRISM_DROP_EFFECT_COPY | PRISM_DROP_EFFECT_MOVE,
        PRISM_DRAG_DATA_FILES, 0, NULL, 0, drag_paths, 2);
    CHECK_EQ_I32(mw_send_and_ack(ws, &ws_ctx, &ev), PRISM_OK, "drag enter files");
    prism_drag_feedback_t fb;
    CHECK_EQ_I32(prism_bridge_window_query_drag_feedback(ws, &fb), PRISM_OK, "fb files enter");
    CHECK_EQ_I32(fb.drop_effect, PRISM_DROP_EFFECT_COPY, "drop-files Copy");
    ev = prism_event_drag_drop(
        110.0, 428.0, PRISM_DROP_EFFECT_COPY,
        PRISM_DRAG_DATA_FILES, 0, NULL, 0, drag_paths, 2);
    CHECK_EQ_I32(mw_send_and_ack(ws, &ws_ctx, &ev), PRISM_OK, "drag drop files");
    CHECK_EQ_I32(prism_bridge_window_query_drag_feedback(ws, &fb), PRISM_OK, "fb files drop");
    CHECK_EQ_I32(fb.last_drop_accepted, 1, "file drop accepted");
    CHECK_EQ_I32(fb.dropped_path_count, 2, "2 dropped paths");

    ev = prism_event_drag_drop(
        110.0, 522.0, PRISM_DROP_EFFECT_MOVE,
        PRISM_DRAG_DATA_TEXT, 0, emoji_txt, emoji_txt_len, NULL, 0);
    CHECK_EQ_I32(mw_send_and_ack(ws, &ws_ctx, &ev), PRISM_OK, "drag drop text");
    CHECK_EQ_I32(prism_bridge_window_query_drag_feedback(ws, &fb), PRISM_OK, "fb text drop");
    CHECK_EQ_I32(fb.last_drop_accepted, 1, "text drop accepted");
    CHECK(u16_arrays_equal(fb.dropped_text_utf16, fb.dropped_text_utf16_len, emoji_txt, emoji_txt_len),
          "emoji text drop exact");

    /* Stage 7: Frame rejection recovery + companion window tick. */
    ev = prism_event_pointer_move(0, 420.0, 120.0, 0);
    CHECK_EQ_I32(prism_bridge_window_dispatch_event(ws, &ev), PRISM_OK, "stage move for reject");
    CHECK_EQ_I32(mw_reject_staged(ws, &ws_ctx), PRISM_OK, "reject staged frame");
    ev = prism_event_pointer_move(0, 400.0, 82.0, 0);
    CHECK_EQ_I32(mw_send_and_ack(ws, &ws_ctx, &ev), PRISM_OK, "post-reject recovery move");
    c11_endurance_record_stats(ws, &acc);

    ev = prism_event_idle_tick();
    CHECK_EQ_I32(mw_send_and_ack(aux, &aux_ctx, &ev), PRISM_OK, "aux idle tick");
    c11_endurance_record_stats(aux, &acc);

    /* Stage 8: No-next-frame direct window close/destroy & per-round strict cleanliness. */
    CHECK_EQ_I32(prism_bridge_window_destroy(ws), PRISM_OK, "destroy ws");
    CHECK_EQ_I32(mw_apply_teardown_staged(&ws_ctx), PRISM_OK, "teardown ws");
    CHECK_EQ_I32(prism_bridge_window_destroy(aux), PRISM_OK, "destroy aux");
    CHECK_EQ_I32(mw_apply_teardown_staged(&aux_ctx), PRISM_OK, "teardown aux");

    prism_session_diagnostics_t d_ws, d_aux;
    CHECK_EQ_I32(prism_bridge_window_get_diagnostics(ws, &d_ws), PRISM_OK, "diag ws");
    CHECK_EQ_I32(prism_bridge_window_get_diagnostics(aux, &d_aux), PRISM_OK, "diag aux");
    CHECK_EQ_I32(d_ws.is_window_strictly_clean, 1, "ws strictly clean");
    CHECK_EQ_I32(d_aux.is_window_strictly_clean, 1, "aux strictly clean");
    CHECK_EQ_I32(prism_bridge_window_active_count(), 0, "0 active windows");
    CHECK_EQ_I32(prism_bridge_runtime_is_clean(), 1, "runtime clean");
    CHECK_EQ_I32((int32_t)ws_ctx.pool.active_count, 0, "ws pool active == 0");
    CHECK_EQ_I32((int32_t)aux_ctx.pool.active_count, 0, "aux pool active == 0");
    CHECK_EQ_I32(ws_ctx.pool.violation_count, 0, "ws pool violations == 0");
    CHECK_EQ_I32(aux_ctx.pool.violation_count, 0, "aux pool violations == 0");
    CHECK_EQ_I32(ws_ctx.native_objects_live, 0, "ws native_objects_live == 0");
    CHECK_EQ_I32(aux_ctx.native_objects_live, 0, "aux native_objects_live == 0");
    CHECK_EQ_I32(prism_a11y_tree_live_count(&actx.tree), 0, "a11y_live == 0");
    CHECK_EQ_I32(prism_menu_tree_live_count(&mctx.tree), 0, "menu_live == 0");
    CHECK_EQ_I32(ws_ctx.decode_errors + aux_ctx.decode_errors, 0, "0 decode errors");
    CHECK_EQ_I32(actx.apply_errors + mctx.apply_errors, 0, "0 a11y/menu apply errors");

    total_shaped_alloc += (int64_t)ws_ctx.pool.alloc_count + (int64_t)aux_ctx.pool.alloc_count;
    total_shaped_release +=
        (int64_t)ws_ctx.pool.physical_release_count + (int64_t)aux_ctx.pool.physical_release_count;
    total_image_pool_hits += (int64_t)ws_ctx.image_pool_verify_hits;
    CHECK_EQ_I32(ws_ctx.image_pool_verify_errors, 0, "0 image pool verify errors");

    /* Release & verify per-round image pool (alternate invalidate+release vs direct release). */
    ws_ctx.image_pool = NULL;
    if ((r % 2) == 1) {
      prism_image_pool_invalidate_all_native(&img_pool);
      CHECK_EQ_I32(img_tracker.live_count, 0, "invalidate_all_native destroyed mock GPU handle");
      CHECK_EQ_I32(prism_image_pool_is_live(&img_pool, 1001), 1, "RGBA8 pixels preserved after invalidate");
    }
    CHECK_EQ_I32(prism_image_pool_release(&img_pool, 1001), PRISM_OK, "release showcase image 1001");
    CHECK_EQ_I32((int32_t)prism_image_pool_live_count(&img_pool), 0, "image_live == 0 after release");
    CHECK_EQ_I32(img_tracker.live_count, 0, "mock native image handles == 0");
    CHECK_EQ_I32((int32_t)prism_image_pool_deinit(&img_pool), 0, "image pool clean deinit (0 leaked)");

    test_menu_ctx_deinit(&mctx);
    test_a11y_ctx_deinit(&actx);
    mw_win_ctx_deinit(&ws_ctx);
    mw_win_ctx_deinit(&aux_ctx);

    int32_t done = r + 1;
    if (done == 25) rss_r25 = c11_sample_process_rss_bytes();
    else if (done == 50) rss_r50 = c11_sample_process_rss_bytes();
    else if (done == 100) rss_r100 = c11_sample_process_rss_bytes();
    else if (done == 150) rss_r150 = c11_sample_process_rss_bytes();
    else if (done == 200) rss_r200 = c11_sample_process_rss_bytes();
    else if (done == 250) rss_r250 = c11_sample_process_rss_bytes();
  }

  CHECK(rss_r25 > 0ULL && rss_r50 > 0ULL && rss_r100 > 0ULL && rss_r150 > 0ULL && rss_r200 > 0ULL && rss_r250 > 0ULL,
        "all OS RSS checkpoints non-zero");
  double drift_mb = ((double)rss_r250 - (double)rss_r25) / (1024.0 * 1024.0);
  double slope_kb_r = ((double)rss_r250 - (double)rss_r25) / 1024.0 / 225.0;
  double tail_slope_kb_r = ((double)rss_r250 - (double)rss_r150) / 1024.0 / 100.0;
  uint64_t steady_pts[6] = {rss_r25, rss_r50, rss_r100, rss_r150, rss_r200, rss_r250};
  uint64_t steady_min = steady_pts[0];
  uint64_t steady_max = steady_pts[0];
  for (int i = 1; i < 6; i++) {
    if (steady_pts[i] < steady_min) steady_min = steady_pts[i];
    if (steady_pts[i] > steady_max) steady_max = steady_pts[i];
  }
  double span_mb = ((double)steady_max - (double)steady_min) / (1024.0 * 1024.0);
  int monotonic_tail =
      (rss_r100 > rss_r50 && rss_r150 > rss_r100 && rss_r200 > rss_r150 && rss_r250 > rss_r200);
  if (!(drift_mb < 32.0) || !(slope_kb_r < 64.0) || !(span_mb < 32.0) ||
      (monotonic_tail && tail_slope_kb_r >= 32.0)) {
    fprintf(stderr,
            "  [rss-fail] c11_endurance rss_mb=[r0:%.2f,r25:%.2f,r50:%.2f,r100:%.2f,r150:%.2f,r200:%.2f,r250:%.2f] drift_mb=%.2f span_mb=%.2f slope_kb_r=%.2f tail_slope_kb_r=%.2f mono=%d\n",
            (double)rss_r0 / (1024.0 * 1024.0),
            (double)rss_r25 / (1024.0 * 1024.0),
            (double)rss_r50 / (1024.0 * 1024.0),
            (double)rss_r100 / (1024.0 * 1024.0),
            (double)rss_r150 / (1024.0 * 1024.0),
            (double)rss_r200 / (1024.0 * 1024.0),
            (double)rss_r250 / (1024.0 * 1024.0),
            drift_mb,
            span_mb,
            slope_kb_r,
            tail_slope_kb_r,
            monotonic_tail);
  }

  CHECK(acc.layout_visited > 0 && acc.layout_cache_hits > 0, "layout cache hits > 0");
  CHECK(acc.scene_recomputed > 0 && acc.max_scene_recomputed < 1200, "scene recomputed bounded");
  CHECK_EQ_I32(blink_4k_samples, 7, "7 periodic 4K caret blink samples");
  CHECK(max_4k_blink_damage_area > 0.0 && max_4k_blink_damage_area < 1000.0,
        "4K blink max damage_area < 1000 px^2");
  CHECK_EQ_I32(blink_4k_measure_calls, 0, "4K blink 0 text_measure_calls");
  CHECK(acc.commit_bytes > 0, "protocol commit bytes recorded");
  CHECK(total_shaped_alloc > 0 && total_shaped_alloc == total_shaped_release,
        "shaped text alloc == release");
  CHECK(total_linear_grad_ops >= (int64_t)rounds, "C11 linear gradients decoded every round");
  CHECK(total_radial_grad_ops >= (int64_t)rounds, "C11 radial gradients decoded every round");
  CHECK(total_path_fill_ops >= (int64_t)rounds, "C11 Bezier path fills decoded every round");
  CHECK(total_path_stroke_ops >= (int64_t)rounds, "C11 Bezier path strokes decoded every round");
  CHECK(total_clip_path_ops >= (int64_t)rounds, "C11 PushClipPath decoded every round");
  CHECK(total_box_shadow_ops >= (int64_t)(rounds * 3), "C11 BoxShadow decoded across overlays");
  CHECK(total_image_ops >= (int64_t)rounds && total_image_pool_hits >= (int64_t)rounds,
        "C11 DrawImage & prism_image_pool_t verified every round");
  CHECK_EQ_I32(img_tracker.live_count, 0, "C11 mock native image live == 0");
  CHECK(img_tracker.alloc_count == (int64_t)rounds &&
            img_tracker.alloc_count == img_tracker.release_count,
        "C11 image native alloc == release == 250");
  CHECK_EQ_I32(total_overlay_text_checks, rounds * 3, "C11 overlay text checks == 3*rounds");
  CHECK(drift_mb < 32.0, "C11 steady-state RSS drift (r25..r250) < 32 MB");
  CHECK(slope_kb_r < 64.0, "C11 steady-state RSS slope (r25..r250) < 64 KB/round");
  CHECK(span_mb < 32.0, "C11 steady-state RSS peak-to-trough span (r25..r250) < 32 MB");
  CHECK(!(monotonic_tail && tail_slope_kb_r >= 32.0),
        "C11 steady-state RSS must not grow monotonically with tail slope >= 32 KB/round");

  int64_t hit_pct = (acc.layout_visited > 0)
                        ? (acc.layout_cache_hits * 100 / acc.layout_visited)
                        : 0;
  printf("ENDURANCE_200_C11_PASS rounds=%d layout_hits=%lld/%lld (%lld%%) scene_recomp=%lld max_scene=%d blink4k_samples=%d blink4k_max_area=%.1f commit_bytes=%lld shaped=%lld/%lld lin_grad=%lld rad_grad=%lld path_fill=%lld path_stroke=%lld clip_path=%lld box_shadow=%lld image_ops=%lld images=%lld/%lld overlay_text_checks=%d rss_mb=[r0:%.2f,r25:%.2f,r50:%.2f,r100:%.2f,r150:%.2f,r200:%.2f,r250:%.2f] drift_mb=%.2f slope_kb_r=%.2f tail_slope_kb_r=%.2f image_live=0 a11y_live=0 menu_live=0 text_live=0 runtime_clean=1\n",
         rounds,
         (long long)acc.layout_cache_hits,
         (long long)acc.layout_visited,
         (long long)hit_pct,
         (long long)acc.scene_recomputed,
         acc.max_scene_recomputed,
         blink_4k_samples,
         max_4k_blink_damage_area,
         (long long)acc.commit_bytes,
         (long long)total_shaped_alloc,
         (long long)total_shaped_release,
         (long long)total_linear_grad_ops,
         (long long)total_radial_grad_ops,
         (long long)total_path_fill_ops,
         (long long)total_path_stroke_ops,
         (long long)total_clip_path_ops,
         (long long)total_box_shadow_ops,
         (long long)total_image_ops,
         (long long)img_tracker.alloc_count,
         (long long)img_tracker.release_count,
         total_overlay_text_checks,
         (double)rss_r0 / (1024.0 * 1024.0),
         (double)rss_r25 / (1024.0 * 1024.0),
         (double)rss_r50 / (1024.0 * 1024.0),
         (double)rss_r100 / (1024.0 * 1024.0),
         (double)rss_r150 / (1024.0 * 1024.0),
         (double)rss_r200 / (1024.0 * 1024.0),
         (double)rss_r250 / (1024.0 * 1024.0),
         drift_mb,
         slope_kb_r,
         tail_slope_kb_r);
}

/* ---- Test 30 (R-01 / C-01): Lossless 17-op @locus wire decode & adversarial checks ---- */

typedef struct locus_buf {
  uint8_t data[16384];
  size_t len;
} locus_buf_t;

static void lb_u32(locus_buf_t *b, uint32_t v) {
  b->data[b->len++] = (uint8_t)(v & 0xFFU);
  b->data[b->len++] = (uint8_t)((v >> 8) & 0xFFU);
  b->data[b->len++] = (uint8_t)((v >> 16) & 0xFFU);
  b->data[b->len++] = (uint8_t)((v >> 24) & 0xFFU);
}

static void lb_i32(locus_buf_t *b, int32_t v) {
  uint32_t u = 0;
  memcpy(&u, &v, sizeof(u));
  lb_u32(b, u);
}

static void lb_f64(locus_buf_t *b, double v) {
  uint64_t u = 0;
  memcpy(&u, &v, sizeof(u));
  lb_u32(b, (uint32_t)(u & 0xFFFFFFFFULL));
  lb_u32(b, (uint32_t)((u >> 32) & 0xFFFFFFFFULL));
}

static void lb_vec2(locus_buf_t *b, double x, double y) {
  lb_f64(b, x);
  lb_f64(b, y);
}

static void lb_rect(locus_buf_t *b, double x, double y, double w, double h) {
  lb_f64(b, x);
  lb_f64(b, y);
  lb_f64(b, w);
  lb_f64(b, h);
}

static void lb_radii(
    locus_buf_t *b,
    double tlx, double tly,
    double trx, double try_,
    double brx, double bry,
    double blx, double bly) {
  lb_vec2(b, tlx, tly);
  lb_vec2(b, trx, try_);
  lb_vec2(b, brx, bry);
  lb_vec2(b, blx, bly);
}

static void lb_rrect(
    locus_buf_t *b,
    double x, double y, double w, double h,
    double tlx, double tly,
    double trx, double try_,
    double brx, double bry,
    double blx, double bly) {
  lb_rect(b, x, y, w, h);
  lb_radii(b, tlx, tly, trx, try_, brx, bry, blx, bly);
}

static void lb_color(locus_buf_t *b, double r, double g, double bl, double a) {
  lb_f64(b, r);
  lb_f64(b, g);
  lb_f64(b, bl);
  lb_f64(b, a);
}

static void lb_patch_i32(locus_buf_t *b, size_t off, int32_t v) {
  uint32_t u = 0;
  memcpy(&u, &v, sizeof(u));
  b->data[off + 0] = (uint8_t)(u & 0xFFU);
  b->data[off + 1] = (uint8_t)((u >> 8) & 0xFFU);
  b->data[off + 2] = (uint8_t)((u >> 16) & 0xFFU);
  b->data[off + 3] = (uint8_t)((u >> 24) & 0xFFU);
}

static void lb_patch_f64(locus_buf_t *b, size_t off, double v) {
  uint64_t u = 0;
  memcpy(&u, &v, sizeof(u));
  for (size_t i = 0; i < 8; i++) {
    b->data[off + i] = (uint8_t)((u >> (i * 8)) & 0xFFU);
  }
}

static void lb_write_sample_path(locus_buf_t *b, int32_t fill_rule) {
  /* 5 commands: MoveTo, LineTo, QuadTo, CubicTo, Close */
  lb_i32(b, fill_rule);
  lb_i32(b, 5);
  /* MoveTo(10, 20) */
  lb_i32(b, PRISM_PATH_CMD_MOVE_TO);
  lb_i32(b, 0);
  lb_vec2(b, 10.0, 20.0);
  /* LineTo(110, 20) */
  lb_i32(b, PRISM_PATH_CMD_LINE_TO);
  lb_i32(b, 0);
  lb_vec2(b, 110.0, 20.0);
  /* QuadTo(ctrl=(130, 60), to=(110, 100)) */
  lb_i32(b, PRISM_PATH_CMD_QUAD_TO);
  lb_i32(b, 0);
  lb_vec2(b, 130.0, 60.0);
  lb_vec2(b, 110.0, 100.0);
  /* CubicTo(c1=(80, 120), c2=(40, 120), to=(10, 100)) */
  lb_i32(b, PRISM_PATH_CMD_CUBIC_TO);
  lb_i32(b, 0);
  lb_vec2(b, 80.0, 120.0);
  lb_vec2(b, 40.0, 120.0);
  lb_vec2(b, 10.0, 100.0);
  /* Close */
  lb_i32(b, PRISM_PATH_CMD_CLOSE);
  lb_i32(b, 0);
}

static void lb_write_linear_gradient(locus_buf_t *b) {
  lb_i32(b, PRISM_PAINT_LINEAR_GRADIENT);
  lb_i32(b, 3); /* 3 stops */
  lb_vec2(b, 0.0, 10.0);
  lb_vec2(b, 200.0, 90.0);
  lb_f64(b, 0.0);
  lb_color(b, 1.0, 0.0, 0.0, 1.0);
  lb_f64(b, 0.5);
  lb_color(b, 0.0, 1.0, 0.0, 0.75);
  lb_f64(b, 1.0);
  lb_color(b, 0.0, 0.0, 1.0, 0.5);
}

static void lb_write_radial_gradient(locus_buf_t *b) {
  lb_i32(b, PRISM_PAINT_RADIAL_GRADIENT);
  lb_i32(b, 2); /* 2 stops */
  lb_vec2(b, 64.0, 48.0);
  lb_f64(b, 32.5);
  lb_f64(b, 0.125);
  lb_color(b, 0.9, 0.8, 0.1, 1.0);
  lb_f64(b, 0.875);
  lb_color(b, 0.2, 0.3, 0.4, 0.25);
}

static void test_locus_all_17_ops_lossless_wire_roundtrip(void) {
  locus_buf_t df;
  memset(&df, 0, sizeof(df));

  /* 24-byte @locus DisplayFrame header (byte_length & command_count patched at end) */
  lb_u32(&df, PRISM_LOCUS_WIRE_MAGIC);
  lb_i32(&df, PRISM_LOCUS_WIRE_VERSION);
  lb_i32(&df, 1); /* damage_count */
  lb_i32(&df, 0); /* command_count placeholder at offset 12 */
  lb_i32(&df, 0); /* byte_length placeholder at offset 16 */
  lb_i32(&df, PRISM_LOCUS_FLAG_PIXEL_SNAPPED);

  /* 1 damage rect */
  lb_rect(&df, 0.0, 0.0, 640.0, 480.0);

  int32_t op_count = 0;

  /* 1. OP_PUSH_TRANSFORM */
  {
    size_t start = df.len;
    lb_i32(&df, PRISM_LOCUS_OP_PUSH_TRANSFORM);
    lb_i32(&df, 0);
    lb_f64(&df, 1.0);
    lb_f64(&df, 0.25);
    lb_f64(&df, -0.25);
    lb_f64(&df, 2.0);
    lb_f64(&df, 12.5);
    lb_f64(&df, 24.5);
    lb_patch_i32(&df, start + 4, (int32_t)(df.len - start));
    op_count += 1;
  }
  /* 2. OP_PUSH_CLIP_RECT */
  {
    size_t start = df.len;
    lb_i32(&df, PRISM_LOCUS_OP_PUSH_CLIP_RECT);
    lb_i32(&df, 0);
    lb_rect(&df, 4.0, 8.0, 300.0, 200.0);
    lb_patch_i32(&df, start + 4, (int32_t)(df.len - start));
    op_count += 1;
  }
  /* 3. OP_PUSH_CLIP_ROUNDED_RECT */
  {
    size_t start = df.len;
    lb_i32(&df, PRISM_LOCUS_OP_PUSH_CLIP_ROUNDED_RECT);
    lb_i32(&df, 0);
    lb_rrect(&df, 6.0, 10.0, 280.0, 180.0, 4.0, 6.0, 8.0, 10.0, 12.0, 14.0, 16.0, 18.0);
    lb_patch_i32(&df, start + 4, (int32_t)(df.len - start));
    op_count += 1;
  }
  /* 4. OP_PUSH_CLIP_PATH (EvenOdd, all 5 path commands) */
  size_t clip_path_rec_off = df.len;
  {
    size_t start = df.len;
    lb_i32(&df, PRISM_LOCUS_OP_PUSH_CLIP_PATH);
    lb_i32(&df, 0);
    lb_write_sample_path(&df, PRISM_FILL_RULE_EVEN_ODD);
    lb_patch_i32(&df, start + 4, (int32_t)(df.len - start));
    op_count += 1;
  }
  /* 5. OP_PUSH_OPACITY_LAYER (Multiply blend mode) */
  size_t opacity_rec_off = df.len;
  {
    size_t start = df.len;
    lb_i32(&df, PRISM_LOCUS_OP_PUSH_OPACITY_LAYER);
    lb_i32(&df, 0);
    lb_f64(&df, 0.75);
    lb_rect(&df, 10.0, 12.0, 220.0, 140.0);
    lb_i32(&df, PRISM_BLEND_MODE_MULTIPLY);
    lb_i32(&df, 0);
    lb_patch_i32(&df, start + 4, (int32_t)(df.len - start));
    op_count += 1;
  }
  /* 6. OP_DRAW_RECT_FILL (LinearGradient with 3 stops) */
  size_t rect_fill_lin_off = df.len;
  {
    size_t start = df.len;
    lb_i32(&df, PRISM_LOCUS_OP_DRAW_RECT_FILL);
    lb_i32(&df, 0);
    lb_rect(&df, 12.0, 14.0, 180.0, 60.0);
    lb_write_linear_gradient(&df);
    lb_patch_i32(&df, start + 4, (int32_t)(df.len - start));
    op_count += 1;
  }
  /* 7. OP_DRAW_RECT_STROKE (Inside alignment + RadialGradient) */
  size_t rect_stroke_rad_off = df.len;
  {
    size_t start = df.len;
    lb_i32(&df, PRISM_LOCUS_OP_DRAW_RECT_STROKE);
    lb_i32(&df, 0);
    lb_rect(&df, 16.0, 18.0, 150.0, 50.0);
    lb_f64(&df, 4.0); /* width */
    lb_f64(&df, 6.0); /* miter_limit */
    lb_i32(&df, PRISM_STROKE_CAP_ROUND);
    lb_i32(&df, PRISM_STROKE_JOIN_BEVEL);
    lb_i32(&df, PRISM_STROKE_ALIGN_INSIDE);
    lb_i32(&df, 0);
    lb_write_radial_gradient(&df);
    lb_patch_i32(&df, start + 4, (int32_t)(df.len - start));
    op_count += 1;
  }
  /* 8. OP_DRAW_ROUNDED_RECT_FILL (RadialGradient) */
  {
    size_t start = df.len;
    lb_i32(&df, PRISM_LOCUS_OP_DRAW_ROUNDED_RECT_FILL);
    lb_i32(&df, 0);
    lb_rrect(&df, 20.0, 22.0, 120.0, 44.0, 8.0, 8.0, 8.0, 8.0, 8.0, 8.0, 8.0, 8.0);
    lb_write_radial_gradient(&df);
    lb_patch_i32(&df, start + 4, (int32_t)(df.len - start));
    op_count += 1;
  }
  /* 9. OP_DRAW_ROUNDED_RECT_STROKE (Outside alignment + LinearGradient) */
  {
    size_t start = df.len;
    lb_i32(&df, PRISM_LOCUS_OP_DRAW_ROUNDED_RECT_STROKE);
    lb_i32(&df, 0);
    lb_rrect(&df, 24.0, 26.0, 100.0, 40.0, 6.0, 6.0, 6.0, 6.0, 6.0, 6.0, 6.0, 6.0);
    lb_f64(&df, 3.0);
    lb_f64(&df, 4.0);
    lb_i32(&df, PRISM_STROKE_CAP_SQUARE);
    lb_i32(&df, PRISM_STROKE_JOIN_ROUND);
    lb_i32(&df, PRISM_STROKE_ALIGN_OUTSIDE);
    lb_i32(&df, 0);
    lb_write_linear_gradient(&df);
    lb_patch_i32(&df, start + 4, (int32_t)(df.len - start));
    op_count += 1;
  }
  /* 10. OP_DRAW_BOX_SHADOW (outer shadow with spread) */
  size_t box_shadow_off = df.len;
  {
    size_t start = df.len;
    lb_i32(&df, PRISM_LOCUS_OP_DRAW_BOX_SHADOW);
    lb_i32(&df, 0);
    lb_rrect(&df, 30.0, 32.0, 90.0, 48.0, 10.0, 10.0, 10.0, 10.0, 10.0, 10.0, 10.0, 10.0);
    lb_vec2(&df, 2.5, 5.5); /* shadow_offset */
    lb_f64(&df, 12.5);      /* blur_radius */
    lb_f64(&df, 3.5);       /* spread_radius */
    lb_color(&df, 0.1, 0.2, 0.3, 0.6);
    lb_i32(&df, 0);         /* inset = false */
    lb_i32(&df, 0);
    lb_patch_i32(&df, start + 4, (int32_t)(df.len - start));
    op_count += 1;
  }
  /* 11. OP_DRAW_BOX_SHADOW (inset shadow with negative spread) */
  {
    size_t start = df.len;
    lb_i32(&df, PRISM_LOCUS_OP_DRAW_BOX_SHADOW);
    lb_i32(&df, 0);
    lb_rrect(&df, 30.0, 32.0, 90.0, 48.0, 10.0, 10.0, 10.0, 10.0, 10.0, 10.0, 10.0, 10.0);
    lb_vec2(&df, -1.5, 2.0);
    lb_f64(&df, 8.0);
    lb_f64(&df, -2.0);
    lb_color(&df, 0.0, 0.0, 0.0, 0.45);
    lb_i32(&df, 1); /* inset = true */
    lb_i32(&df, 0);
    lb_patch_i32(&df, start + 4, (int32_t)(df.len - start));
    op_count += 1;
  }
  /* 12. OP_DRAW_PATH_FILL (NonZero + LinearGradient) */
  {
    size_t start = df.len;
    lb_i32(&df, PRISM_LOCUS_OP_DRAW_PATH_FILL);
    lb_i32(&df, 0);
    lb_write_sample_path(&df, PRISM_FILL_RULE_NON_ZERO);
    lb_write_linear_gradient(&df);
    lb_patch_i32(&df, start + 4, (int32_t)(df.len - start));
    op_count += 1;
  }
  /* 13. OP_DRAW_PATH_STROKE (EvenOdd + Center alignment + RadialGradient) */
  {
    size_t start = df.len;
    lb_i32(&df, PRISM_LOCUS_OP_DRAW_PATH_STROKE);
    lb_i32(&df, 0);
    lb_write_sample_path(&df, PRISM_FILL_RULE_EVEN_ODD);
    lb_f64(&df, 2.5);
    lb_f64(&df, 8.0);
    lb_i32(&df, PRISM_STROKE_CAP_BUTT);
    lb_i32(&df, PRISM_STROKE_JOIN_MITER);
    lb_i32(&df, PRISM_STROKE_ALIGN_CENTER);
    lb_i32(&df, 0);
    lb_write_radial_gradient(&df);
    lb_patch_i32(&df, start + 4, (int32_t)(df.len - start));
    op_count += 1;
  }
  /* 14. OP_DRAW_TEXT_RUN */
  {
    size_t start = df.len;
    lb_i32(&df, PRISM_LOCUS_OP_DRAW_TEXT_RUN);
    lb_i32(&df, 0);
    lb_i32(&df, 7); /* shaped_text_id */
    lb_i32(&df, 1); /* has_baseline */
    lb_f64(&df, 14.5);
    lb_rect(&df, 40.0, 44.0, 120.0, 20.0);
    lb_color(&df, 0.05, 0.1, 0.15, 1.0);
    lb_i32(&df, PRISM_TEXT_DECO_UNDERLINE);
    lb_i32(&df, 1); /* has_decoration_color */
    lb_color(&df, 0.8, 0.1, 0.2, 1.0);
    lb_f64(&df, 1.5);
    lb_patch_i32(&df, start + 4, (int32_t)(df.len - start));
    op_count += 1;
  }
  /* 15. OP_DRAW_IMAGE */
  size_t image_rec_off = df.len;
  {
    size_t start = df.len;
    lb_i32(&df, PRISM_LOCUS_OP_DRAW_IMAGE);
    lb_i32(&df, 0);
    lb_i32(&df, 42); /* image_id */
    lb_i32(&df, PRISM_IMAGE_FIT_COVER);
    lb_i32(&df, 1); /* has_source_rect */
    lb_i32(&df, 0); /* pad */
    lb_rect(&df, 50.0, 60.0, 96.0, 64.0);
    lb_rect(&df, 4.0, 8.0, 48.0, 32.0);
    lb_radii(&df, 6.0, 6.0, 8.0, 8.0, 10.0, 10.0, 12.0, 12.0);
    lb_patch_i32(&df, start + 4, (int32_t)(df.len - start));
    op_count += 1;
  }
  /* 16..20. Balanced pops (PopOpacityLayer, 3x PopClip, PopTransform) */
  {
    const int32_t pops[5] = {
        PRISM_LOCUS_OP_POP_OPACITY_LAYER,
        PRISM_LOCUS_OP_POP_CLIP,
        PRISM_LOCUS_OP_POP_CLIP,
        PRISM_LOCUS_OP_POP_CLIP,
        PRISM_LOCUS_OP_POP_TRANSFORM,
    };
    for (int i = 0; i < 5; i++) {
      lb_i32(&df, pops[i]);
      lb_i32(&df, 8);
      op_count += 1;
    }
  }

  lb_patch_i32(&df, 12, op_count);
  lb_patch_i32(&df, 16, (int32_t)df.len);

  /* Validate standalone @locus DisplayFrame */
  int32_t v_dmg = 0, v_ops = 0, v_flags = 0, v_err = 0;
  CHECK_EQ_I32(
      prism_validate_locus_display_frame(df.data, df.len, &v_dmg, &v_ops, &v_flags, &v_err),
      PRISM_OK,
      "standalone 17-op @locus DisplayFrame validated");
  CHECK_EQ_I32(v_dmg, 1, "damage_count == 1");
  CHECK_EQ_I32(v_ops, op_count, "command_count matches");
  CHECK_EQ_I32(v_flags, PRISM_LOCUS_FLAG_PIXEL_SNAPPED, "pixel snapped flag");

  /* Wrap inside a full PRMF FrameCommit envelope and decode end-to-end */
  locus_buf_t commit;
  memset(&commit, 0, sizeof(commit));
  lb_u32(&commit, PRISM_FRAME_COMMIT_MAGIC);
  lb_i32(&commit, PRISM_PROTOCOL_VERSION);
  lb_i32(&commit, 1); /* frame_seq */
  lb_i32(&commit, PRISM_FRAME_FLAG_HAS_DAMAGE | PRISM_FRAME_FLAG_HAS_OPS);
  lb_i32(&commit, PRISM_CURSOR_ARROW);
  lb_i32(&commit, 0); /* acq_count */
  lb_i32(&commit, 0); /* ret_count */
  lb_i32(&commit, (int32_t)df.len);
  lb_i32(&commit, (int32_t)(PRISM_FRAME_COMMIT_HEADER_BYTES + df.len));
  lb_i32(&commit, 0); /* reserved */
  memcpy(commit.data + commit.len, df.data, df.len);
  commit.len += df.len;

  prism_frame_commit_view_t view;
  int32_t err_off = 0;
  CHECK_EQ_I32(
      prism_decode_frame_commit(commit.data, commit.len, &view, &err_off),
      PRISM_OK,
      "17-op FrameCommit decoded");

  /* Iterate all ops via FrameCommit cursor AND assert every single field lossless */
  prism_locus_op_cursor_t cur;
  prism_locus_op_cursor_init(&cur, &view);
  prism_locus_op_t op;
  uint32_t seen_opcode_mask = 0U;
  int32_t decoded_count = 0;
  int32_t saw_outer_shadow = 0;
  int32_t saw_inner_shadow = 0;
  int32_t saw_path_clip = 0;
  int32_t saw_path_fill = 0;
  int32_t saw_path_stroke = 0;
  int32_t saw_lin_grad = 0;
  int32_t saw_rad_grad = 0;
  int32_t saw_image = 0;
  int32_t step = 0;
  while ((step = prism_locus_next_op(&cur, &op)) == 1) {
    decoded_count += 1;
    CHECK(op.opcode >= 1 && op.opcode <= 17, "opcode in 1..17");
    seen_opcode_mask |= (1U << (uint32_t)(op.opcode - 1));

    if (op.opcode == PRISM_LOCUS_OP_PUSH_OPACITY_LAYER) {
      CHECK(op.opacity == 0.75, "opacity 0.75");
      CHECK_EQ_I32(op.blend_mode, PRISM_BLEND_MODE_MULTIPLY, "blend_mode Multiply");
    } else if (op.opcode == PRISM_LOCUS_OP_DRAW_RECT_FILL) {
      CHECK_EQ_I32(op.paint_kind, PRISM_PAINT_LINEAR_GRADIENT, "RectFill LinearGradient");
      CHECK(op.gradient_start.x == 0.0 && op.gradient_start.y == 10.0, "lin start");
      CHECK(op.gradient_end.x == 200.0 && op.gradient_end.y == 90.0, "lin end");
      CHECK_EQ_I32(op.gradient_stop_count, 3, "lin 3 stops");
      double off0 = -1.0, off1 = -1.0, off2 = -1.0;
      prism_color_t c0, c1, c2;
      CHECK_EQ_I32(prism_locus_op_gradient_stop(&op, 0, &off0, &c0), PRISM_OK, "stop 0");
      CHECK_EQ_I32(prism_locus_op_gradient_stop(&op, 1, &off1, &c1), PRISM_OK, "stop 1");
      CHECK_EQ_I32(prism_locus_op_gradient_stop(&op, 2, &off2, &c2), PRISM_OK, "stop 2");
      CHECK(off0 == 0.0 && c0.r == 1.0 && c0.g == 0.0 && c0.b == 0.0 && c0.a == 1.0, "stop 0 exact");
      CHECK(off1 == 0.5 && c1.r == 0.0 && c1.g == 1.0 && c1.b == 0.0 && c1.a == 0.75, "stop 1 exact");
      CHECK(off2 == 1.0 && c2.r == 0.0 && c2.g == 0.0 && c2.b == 1.0 && c2.a == 0.5, "stop 2 exact");
      /* Negative out-of-range stop queries */
      CHECK_EQ_I32(prism_locus_op_gradient_stop(&op, -1, &off0, &c0), PRISM_ERR_INVALID_ARG, "stop -1");
      CHECK_EQ_I32(prism_locus_op_gradient_stop(&op, 3, &off0, &c0), PRISM_ERR_INVALID_ARG, "stop 3");
      saw_lin_grad += 1;
    } else if (op.opcode == PRISM_LOCUS_OP_DRAW_RECT_STROKE) {
      CHECK_EQ_I32(op.stroke_alignment, PRISM_STROKE_ALIGN_INSIDE, "RectStroke Inside");
      CHECK_EQ_I32(op.stroke_cap, PRISM_STROKE_CAP_ROUND, "RectStroke Round cap");
      CHECK_EQ_I32(op.stroke_join, PRISM_STROKE_JOIN_BEVEL, "RectStroke Bevel join");
      CHECK(op.stroke_width == 4.0 && op.stroke_miter_limit == 6.0, "stroke width/miter");
      CHECK_EQ_I32(op.paint_kind, PRISM_PAINT_RADIAL_GRADIENT, "RectStroke RadialGradient");
      CHECK(op.gradient_center.x == 64.0 && op.gradient_center.y == 48.0, "rad center");
      CHECK(op.gradient_radius == 32.5, "rad radius");
      CHECK_EQ_I32(op.gradient_stop_count, 2, "rad 2 stops");
      double off0 = -1.0, off1 = -1.0;
      prism_color_t c0, c1;
      CHECK_EQ_I32(prism_locus_op_gradient_stop(&op, 0, &off0, &c0), PRISM_OK, "rad stop 0");
      CHECK_EQ_I32(prism_locus_op_gradient_stop(&op, 1, &off1, &c1), PRISM_OK, "rad stop 1");
      CHECK(off0 == 0.125 && c0.r == 0.9 && c0.g == 0.8 && c0.b == 0.1 && c0.a == 1.0, "rad stop 0 exact");
      CHECK(off1 == 0.875 && c1.r == 0.2 && c1.g == 0.3 && c1.b == 0.4 && c1.a == 0.25, "rad stop 1 exact");
      saw_rad_grad += 1;
    } else if (op.opcode == PRISM_LOCUS_OP_DRAW_ROUNDED_RECT_STROKE) {
      CHECK_EQ_I32(op.stroke_alignment, PRISM_STROKE_ALIGN_OUTSIDE, "RoundedRectStroke Outside");
      CHECK_EQ_I32(op.paint_kind, PRISM_PAINT_LINEAR_GRADIENT, "RoundedRectStroke LinearGradient");
      CHECK_EQ_I32(op.gradient_stop_count, 3, "RoundedRectStroke 3 stops");
    } else if (op.opcode == PRISM_LOCUS_OP_DRAW_BOX_SHADOW) {
      if (op.shadow_inset == 0) {
        CHECK(op.shadow_offset.x == 2.5 && op.shadow_offset.y == 5.5, "outer shadow offset");
        CHECK(op.shadow_blur_radius == 12.5 && op.shadow_spread_radius == 3.5, "outer blur/spread");
        CHECK(op.color.r == 0.1 && op.color.g == 0.2 && op.color.b == 0.3 && op.color.a == 0.6, "outer color");
        saw_outer_shadow += 1;
      } else {
        CHECK_EQ_I32(op.shadow_inset, 1, "inset shadow flag");
        CHECK(op.shadow_offset.x == -1.5 && op.shadow_offset.y == 2.0, "inner shadow offset");
        CHECK(op.shadow_blur_radius == 8.0 && op.shadow_spread_radius == -2.0, "inner blur/spread");
        saw_inner_shadow += 1;
      }
      /* Non-gradient op must reject gradient stop query */
      CHECK_EQ_I32(prism_locus_op_gradient_stop(&op, 0, NULL, NULL), PRISM_ERR_INVALID_ARG, "non-gradient stop rejected");
    } else if (op.opcode == PRISM_LOCUS_OP_PUSH_CLIP_PATH ||
               op.opcode == PRISM_LOCUS_OP_DRAW_PATH_FILL ||
               op.opcode == PRISM_LOCUS_OP_DRAW_PATH_STROKE) {
      int32_t expected_rule = (op.opcode == PRISM_LOCUS_OP_DRAW_PATH_FILL)
                                  ? PRISM_FILL_RULE_NON_ZERO
                                  : PRISM_FILL_RULE_EVEN_ODD;
      CHECK_EQ_I32(op.path_fill_rule, expected_rule, "path fill_rule exact");
      CHECK_EQ_I32(op.path_command_count, 5, "path command_count == 5");
      CHECK(op.path_commands_le_bytes != NULL && op.path_commands_wire_bytes == 152, "path wire bytes == 152");

      prism_locus_path_cursor_t pcur;
      prism_locus_path_cursor_init(&pcur, &op);
      prism_locus_path_cmd_t cmd;
      CHECK_EQ_I32(prism_locus_path_next_cmd(&pcur, &cmd), 1, "cmd 0 MoveTo");
      CHECK_EQ_I32(cmd.tag, PRISM_PATH_CMD_MOVE_TO, "tag MoveTo");
      CHECK(cmd.p0.x == 10.0 && cmd.p0.y == 20.0, "MoveTo coords");

      CHECK_EQ_I32(prism_locus_path_next_cmd(&pcur, &cmd), 1, "cmd 1 LineTo");
      CHECK_EQ_I32(cmd.tag, PRISM_PATH_CMD_LINE_TO, "tag LineTo");
      CHECK(cmd.p0.x == 110.0 && cmd.p0.y == 20.0, "LineTo coords");

      CHECK_EQ_I32(prism_locus_path_next_cmd(&pcur, &cmd), 1, "cmd 2 QuadTo");
      CHECK_EQ_I32(cmd.tag, PRISM_PATH_CMD_QUAD_TO, "tag QuadTo");
      CHECK(cmd.p0.x == 130.0 && cmd.p0.y == 60.0 && cmd.p1.x == 110.0 && cmd.p1.y == 100.0, "QuadTo coords");

      CHECK_EQ_I32(prism_locus_path_next_cmd(&pcur, &cmd), 1, "cmd 3 CubicTo");
      CHECK_EQ_I32(cmd.tag, PRISM_PATH_CMD_CUBIC_TO, "tag CubicTo");
      CHECK(cmd.p0.x == 80.0 && cmd.p0.y == 120.0 &&
            cmd.p1.x == 40.0 && cmd.p1.y == 120.0 &&
            cmd.p2.x == 10.0 && cmd.p2.y == 100.0, "CubicTo coords");

      CHECK_EQ_I32(prism_locus_path_next_cmd(&pcur, &cmd), 1, "cmd 4 Close");
      CHECK_EQ_I32(cmd.tag, PRISM_PATH_CMD_CLOSE, "tag Close");
      CHECK_EQ_I32(prism_locus_path_next_cmd(&pcur, &cmd), 0, "path end");

      if (op.opcode == PRISM_LOCUS_OP_PUSH_CLIP_PATH) {
        saw_path_clip += 1;
      } else if (op.opcode == PRISM_LOCUS_OP_DRAW_PATH_FILL) {
        CHECK_EQ_I32(op.paint_kind, PRISM_PAINT_LINEAR_GRADIENT, "PathFill LinearGradient");
        CHECK_EQ_I32(op.gradient_stop_count, 3, "PathFill 3 stops");
        saw_path_fill += 1;
      } else {
        CHECK_EQ_I32(op.stroke_alignment, PRISM_STROKE_ALIGN_CENTER, "PathStroke Center");
        CHECK_EQ_I32(op.paint_kind, PRISM_PAINT_RADIAL_GRADIENT, "PathStroke RadialGradient");
        CHECK_EQ_I32(op.gradient_stop_count, 2, "PathStroke 2 stops");
        saw_path_stroke += 1;
      }
    } else if (op.opcode == PRISM_LOCUS_OP_DRAW_IMAGE) {
      CHECK_EQ_I32(op.image_id, 42, "image_id == 42");
      CHECK_EQ_I32(op.image_fit, PRISM_IMAGE_FIT_COVER, "image_fit Cover");
      CHECK_EQ_I32(op.has_source_rect, 1, "has_source_rect == 1");
      CHECK(op.rect.x == 50.0 && op.rect.y == 60.0 && op.rect.width == 96.0 && op.rect.height == 64.0, "dest_rect");
      CHECK(op.source_rect.x == 4.0 && op.source_rect.y == 8.0 && op.source_rect.width == 48.0 && op.source_rect.height == 32.0, "source_rect");
      CHECK(op.image_radii.top_left.x == 6.0 && op.image_radii.bottom_left.y == 12.0, "image_radii");
      /* Non-path op cursor must immediately yield 0 */
      prism_locus_path_cursor_t pcur;
      prism_locus_path_cmd_t cmd;
      prism_locus_path_cursor_init(&pcur, &op);
      CHECK_EQ_I32(prism_locus_path_next_cmd(&pcur, &cmd), 0, "non-path cursor yields 0");
      saw_image += 1;
    }
  }
  CHECK_EQ_I32(step, 0, "cursor reached clean end of stream");
  CHECK_EQ_I32(decoded_count, op_count, "decoded all ops");
  CHECK(seen_opcode_mask == ((1U << 17) - 1U), "all 17 @locus opcodes 1..17 covered");
  CHECK_EQ_I32(saw_outer_shadow, 1, "outer shadow verified");
  CHECK_EQ_I32(saw_inner_shadow, 1, "inner shadow verified");
  CHECK_EQ_I32(saw_path_clip, 1, "clip path verified");
  CHECK_EQ_I32(saw_path_fill, 1, "path fill verified");
  CHECK_EQ_I32(saw_path_stroke, 1, "path stroke verified");
  CHECK_EQ_I32(saw_lin_grad, 1, "linear gradient verified");
  CHECK_EQ_I32(saw_rad_grad, 1, "radial gradient verified");
  CHECK_EQ_I32(saw_image, 1, "image op verified");

  /* Also verify standalone cursor helper prism_locus_op_cursor_init_raw */
  {
    prism_locus_op_cursor_t raw_cur;
    prism_locus_op_cursor_init_raw(&raw_cur, df.data, (int32_t)df.len, v_dmg, v_ops);
    int32_t raw_n = 0;
    while (prism_locus_next_op(&raw_cur, &op) == 1) {
      raw_n += 1;
    }
    CHECK_EQ_I32(raw_n, op_count, "raw cursor iterated all ops");
  }

  /* Exhaustive enum sweep: all 10 BlendModes (0..9) and all 5 ImageFit (0..4) + Paint::None/Solid */
  for (int32_t bm = PRISM_BLEND_MODE_NORMAL; bm <= PRISM_BLEND_MODE_CLEAR; bm++) {
    locus_buf_t b;
    memset(&b, 0, sizeof(b));
    lb_u32(&b, PRISM_LOCUS_WIRE_MAGIC);
    lb_i32(&b, PRISM_LOCUS_WIRE_VERSION);
    lb_i32(&b, 0);
    lb_i32(&b, 2);
    lb_i32(&b, 0);
    lb_i32(&b, 0);
    lb_i32(&b, PRISM_LOCUS_OP_PUSH_OPACITY_LAYER);
    lb_i32(&b, 56);
    lb_f64(&b, 0.5);
    lb_rect(&b, 0.0, 0.0, 10.0, 10.0);
    lb_i32(&b, bm);
    lb_i32(&b, 0);
    lb_i32(&b, PRISM_LOCUS_OP_POP_OPACITY_LAYER);
    lb_i32(&b, 8);
    lb_patch_i32(&b, 16, (int32_t)b.len);
    CHECK_EQ_I32(
        prism_validate_locus_display_frame(b.data, b.len, &v_dmg, &v_ops, &v_flags, &v_err),
        PRISM_OK,
        "valid BlendMode accepted");
    prism_locus_op_cursor_t bc;
    prism_locus_op_cursor_init_raw(&bc, b.data, (int32_t)b.len, v_dmg, v_ops);
    CHECK_EQ_I32(prism_locus_next_op(&bc, &op), 1, "decode BlendMode op");
    CHECK_EQ_I32(op.blend_mode, bm, "BlendMode lossless roundtrip");
  }
  for (int32_t fit = PRISM_IMAGE_FIT_FILL; fit <= PRISM_IMAGE_FIT_NONE; fit++) {
    locus_buf_t b;
    memset(&b, 0, sizeof(b));
    lb_u32(&b, PRISM_LOCUS_WIRE_MAGIC);
    lb_i32(&b, PRISM_LOCUS_WIRE_VERSION);
    lb_i32(&b, 0);
    lb_i32(&b, 1);
    lb_i32(&b, 0);
    lb_i32(&b, 0);
    lb_i32(&b, PRISM_LOCUS_OP_DRAW_IMAGE);
    lb_i32(&b, 152);
    lb_i32(&b, 10 + fit);
    lb_i32(&b, fit);
    lb_i32(&b, 0); /* has_source_rect = 0 */
    lb_i32(&b, 0);
    lb_rect(&b, 1.0, 2.0, 30.0, 40.0);
    lb_rect(&b, 0.0, 0.0, 0.0, 0.0);
    lb_radii(&b, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0);
    lb_patch_i32(&b, 16, (int32_t)b.len);
    CHECK_EQ_I32(
        prism_validate_locus_display_frame(b.data, b.len, &v_dmg, &v_ops, &v_flags, &v_err),
        PRISM_OK,
        "valid ImageFit accepted");
    prism_locus_op_cursor_t ic;
    prism_locus_op_cursor_init_raw(&ic, b.data, (int32_t)b.len, v_dmg, v_ops);
    CHECK_EQ_I32(prism_locus_next_op(&ic, &op), 1, "decode ImageFit op");
    CHECK_EQ_I32(op.image_fit, fit, "ImageFit lossless roundtrip");
    CHECK_EQ_I32(op.has_source_rect, 0, "has_source_rect == 0");
  }

  /* Adversarial mutations on real 17-op @locus buffer must be strictly rejected */
  locus_buf_t mut;
  /* (a) Negative linear gradient stop count */
  mut = df;
  lb_patch_i32(&mut, rect_fill_lin_off + 8 + 32 + 4, -1);
  CHECK_EQ_I32(
      prism_validate_locus_display_frame(mut.data, mut.len, NULL, NULL, NULL, &v_err),
      PRISM_ERR_NEGATIVE_COUNT,
      "negative gradient stop count rejected");

  /* (b) Truncated linear gradient stops (count bumped beyond record length) */
  mut = df;
  lb_patch_i32(&mut, rect_fill_lin_off + 8 + 32 + 4, 99);
  CHECK_EQ_I32(
      prism_validate_locus_display_frame(mut.data, mut.len, NULL, NULL, NULL, &v_err),
      PRISM_ERR_TRUNCATED_PAYLOAD,
      "oversized gradient stop count rejected");

  /* (c) Out-of-range gradient stop offset (> 1.0) and NaN stop offset */
  mut = df;
  lb_patch_f64(&mut, rect_fill_lin_off + 8 + 32 + 8 + 32, 1.5);
  CHECK_EQ_I32(
      prism_validate_locus_display_frame(mut.data, mut.len, NULL, NULL, NULL, &v_err),
      PRISM_ERR_INVALID_VALUE,
      "gradient stop offset > 1.0 rejected");
  mut = df;
  lb_patch_f64(&mut, rect_fill_lin_off + 8 + 32 + 8 + 32, (double)NAN);
  CHECK_EQ_I32(
      prism_validate_locus_display_frame(mut.data, mut.len, NULL, NULL, NULL, &v_err),
      PRISM_ERR_NON_FINITE_FLOAT,
      "gradient stop NaN offset rejected");

  /* (d) Negative radial gradient radius */
  mut = df;
  lb_patch_f64(&mut, rect_stroke_rad_off + 8 + 32 + 32 + 8 + 16, -0.5);
  CHECK_EQ_I32(
      prism_validate_locus_display_frame(mut.data, mut.len, NULL, NULL, NULL, &v_err),
      PRISM_ERR_INVALID_VALUE,
      "negative radial gradient radius rejected");

  /* (e) Invalid StrokeAlignment (3) */
  mut = df;
  lb_patch_i32(&mut, rect_stroke_rad_off + 8 + 32 + 24, 3);
  CHECK_EQ_I32(
      prism_validate_locus_display_frame(mut.data, mut.len, NULL, NULL, NULL, &v_err),
      PRISM_ERR_INVALID_ENUM_TAG,
      "invalid StrokeAlignment rejected");

  /* (f) Invalid VectorPath fill_rule (2) */
  mut = df;
  lb_patch_i32(&mut, clip_path_rec_off + 8, 2);
  CHECK_EQ_I32(
      prism_validate_locus_display_frame(mut.data, mut.len, NULL, NULL, NULL, &v_err),
      PRISM_ERR_INVALID_ENUM_TAG,
      "invalid path fill_rule rejected");

  /* (g) Invalid VectorPath command tag (5) & non-zero path command padding */
  mut = df;
  lb_patch_i32(&mut, clip_path_rec_off + 16, 5);
  CHECK_EQ_I32(
      prism_validate_locus_display_frame(mut.data, mut.len, NULL, NULL, NULL, &v_err),
      PRISM_ERR_INVALID_ENUM_TAG,
      "invalid path command tag rejected");
  mut = df;
  lb_patch_i32(&mut, clip_path_rec_off + 20, 1);
  CHECK_EQ_I32(
      prism_validate_locus_display_frame(mut.data, mut.len, NULL, NULL, NULL, &v_err),
      PRISM_ERR_NON_ZERO_PADDING,
      "non-zero path command padding rejected");

  /* (h) Invalid BlendMode (10) */
  mut = df;
  lb_patch_i32(&mut, opacity_rec_off + 8 + 8 + 32, 10);
  CHECK_EQ_I32(
      prism_validate_locus_display_frame(mut.data, mut.len, NULL, NULL, NULL, &v_err),
      PRISM_ERR_INVALID_ENUM_TAG,
      "invalid BlendMode rejected");

  /* (i) Negative box shadow blur_radius & invalid shadow_inset (2) */
  mut = df;
  lb_patch_f64(&mut, box_shadow_off + 8 + 96 + 16, -1.0);
  CHECK_EQ_I32(
      prism_validate_locus_display_frame(mut.data, mut.len, NULL, NULL, NULL, &v_err),
      PRISM_ERR_INVALID_VALUE,
      "negative shadow blur_radius rejected");
  mut = df;
  lb_patch_i32(&mut, box_shadow_off + 8 + 96 + 16 + 16 + 32, 2);
  CHECK_EQ_I32(
      prism_validate_locus_display_frame(mut.data, mut.len, NULL, NULL, NULL, &v_err),
      PRISM_ERR_INVALID_ENUM_TAG,
      "invalid shadow_inset rejected");

  /* (j) Invalid ImageFit (5) & negative image_id */
  mut = df;
  lb_patch_i32(&mut, image_rec_off + 8 + 4, 5);
  CHECK_EQ_I32(
      prism_validate_locus_display_frame(mut.data, mut.len, NULL, NULL, NULL, &v_err),
      PRISM_ERR_INVALID_ENUM_TAG,
      "invalid ImageFit rejected");
  mut = df;
  lb_patch_i32(&mut, image_rec_off + 8, -3);
  CHECK_EQ_I32(
      prism_validate_locus_display_frame(mut.data, mut.len, NULL, NULL, NULL, &v_err),
      PRISM_ERR_INVALID_VALUE,
      "negative image_id rejected");
}

/* ---- Test 31 (R-02 / D-02): Shared RGBA8 Image Pool lifecycle & zero-leak ---- */

typedef struct test_img_native_tracker {
  int32_t live_count;
  int32_t destroy_calls;
  int32_t last_destroyed_id;
} test_img_native_tracker_t;

static void test_img_native_destroy(void *ctx_ptr, int32_t image_id, void *native_obj) {
  test_img_native_tracker_t *tr = (test_img_native_tracker_t *)ctx_ptr;
  if (native_obj != NULL) {
    free(native_obj);
    tr->live_count -= 1;
    tr->destroy_calls += 1;
    tr->last_destroyed_id = image_id;
  }
}

static void test_image_pool_rgba8_lifecycle_and_boundaries(void) {
  CHECK(prism_image_pool_abi_version() == PRISM_IMAGE_POOL_ABI_VERSION,
        "prism_image_pool_abi_version matches");

  test_img_native_tracker_t tracker;
  memset(&tracker, 0, sizeof(tracker));
  prism_image_pool_t pool;
  CHECK_EQ_I32(
      prism_image_pool_init(&pool, PRISM_IMAGE_ID_MAX, test_img_native_destroy, &tracker),
      PRISM_OK,
      "image pool init near MAX");

  /* Negative / invalid argument rejections */
  uint8_t px2x2[16] = {
      255, 0, 0, 255,   0, 255, 0, 255,
      0, 0, 255, 255,   128, 64, 32, 200,
  };
  int32_t bad_id = 0;
  CHECK_EQ_I32(
      prism_image_pool_register_rgba8(&pool, 0, 2, px2x2, 0, &bad_id),
      PRISM_ERR_INVALID_ARG,
      "zero width rejected");
  CHECK_EQ_I32(
      prism_image_pool_register_rgba8(&pool, 2, -1, px2x2, 0, &bad_id),
      PRISM_ERR_INVALID_ARG,
      "negative height rejected");
  CHECK_EQ_I32(
      prism_image_pool_register_rgba8(&pool, 2, 2, NULL, 0, &bad_id),
      PRISM_ERR_INVALID_ARG,
      "null pixels rejected");
  CHECK_EQ_I32(
      prism_image_pool_register_rgba8(&pool, 2, 2, px2x2, 4, &bad_id),
      PRISM_ERR_INVALID_ARG,
      "stride < width*4 rejected");
  CHECK_EQ_I32(
      prism_image_pool_register_rgba8_with_id(&pool, 0, 2, 2, px2x2, 0),
      PRISM_ERR_INVALID_ARG,
      "image_id 0 rejected");
  CHECK_EQ_I32(
      prism_image_pool_register_rgba8_with_id(&pool, -5, 2, 2, px2x2, 0),
      PRISM_ERR_INVALID_ARG,
      "negative image_id rejected");

  /* Auto-ID allocation with wraparound 2147483647 -> 1 and deep-copy verification */
  int32_t id_max = 0, id_wrap = 0;
  CHECK_EQ_I32(
      prism_image_pool_register_rgba8(&pool, 2, 2, px2x2, 0, &id_max),
      PRISM_OK,
      "register at MAX");
  CHECK_EQ_I32(id_max, PRISM_IMAGE_ID_MAX, "allocated PRISM_IMAGE_ID_MAX");
  /* Mutate caller buffer to prove deep copy */
  px2x2[0] = 0;
  const prism_image_view_t *v_max = prism_image_pool_get(&pool, id_max);
  CHECK(v_max != NULL && v_max->width == 2 && v_max->height == 2 && v_max->stride_bytes == 8,
        "v_max dimensions & tight stride");
  CHECK(v_max->rgba8_pixels[0] == 255 && v_max->rgba8_pixels[15] == 200, "deep copy preserved");

  /* Padded source stride normalization (stride = 12 for 2px wide row = 8B) */
  uint8_t padded[24] = {
      10, 20, 30, 255,  40, 50, 60, 255,  0xAA, 0xBB, 0xCC, 0xDD,
      70, 80, 90, 255,  100, 110, 120, 255, 0xEE, 0xFF, 0x11, 0x22,
  };
  CHECK_EQ_I32(
      prism_image_pool_register_rgba8(&pool, 2, 2, padded, 12, &id_wrap),
      PRISM_OK,
      "register padded stride wraparound");
  CHECK_EQ_I32(id_wrap, 1, "wrapped around to 1");
  const prism_image_view_t *v_wrap = prism_image_pool_get(&pool, id_wrap);
  CHECK(v_wrap != NULL && v_wrap->stride_bytes == 8, "tight packed stride");
  CHECK(v_wrap->rgba8_pixels[0] == 10 && v_wrap->rgba8_pixels[8] == 70 && v_wrap->rgba8_pixels[12] == 100,
        "padded row stripping exact");

  /* Duplicate explicit ID rejected */
  CHECK_EQ_I32(
      prism_image_pool_register_rgba8_with_id(&pool, id_wrap, 2, 2, padded, 12),
      PRISM_ERR_POOL_VIOLATION,
      "duplicate explicit image_id rejected");

  /* Explicit ID registration & native handle replacement + invalidation */
  CHECK_EQ_I32(
      prism_image_pool_register_rgba8_with_id(&pool, 777, 2, 2, padded, 12),
      PRISM_OK,
      "explicit id 777 registered");
  void *nat1 = malloc(16);
  void *nat2 = malloc(16);
  void *nat3 = malloc(16);
  CHECK(nat1 != NULL && nat2 != NULL && nat3 != NULL, "native dummy allocations");
  tracker.live_count = 3;

  CHECK_EQ_I32(prism_image_pool_set_native(&pool, 777, nat1, 1ULL), PRISM_OK, "attach nat1");
  CHECK(prism_image_pool_get(&pool, 777)->native_handle == nat1 &&
        prism_image_pool_get(&pool, 777)->native_generation == 1ULL,
        "nat1 attached");
  /* Replacing nat1 with nat2 must automatically destroy nat1 */
  CHECK_EQ_I32(prism_image_pool_set_native(&pool, 777, nat2, 2ULL), PRISM_OK, "replace with nat2");
  CHECK_EQ_I32(tracker.live_count, 2, "nat1 auto-destroyed on replace");
  CHECK_EQ_I32(prism_image_pool_set_native(&pool, id_wrap, nat3, 2ULL), PRISM_OK, "attach nat3");

  /* Device-lost native invalidation destroys all GPU handles while preserving RGBA8 pixels */
  prism_image_pool_invalidate_all_native(&pool);
  CHECK_EQ_I32(tracker.live_count, 0, "all native handles destroyed on invalidate");
  CHECK_EQ_I32(prism_image_pool_is_live(&pool, 777), 1, "id 777 still live after invalidate");
  CHECK(prism_image_pool_get(&pool, 777)->native_handle == NULL, "native cleared");
  CHECK(prism_image_pool_get(&pool, 777)->rgba8_pixels[0] == 10, "RGBA8 pixels preserved");

  /* Rehash stress: register 40 more images and verify lookups survive rehash */
  int32_t bulk_ids[40];
  for (int i = 0; i < 40; i++) {
    CHECK_EQ_I32(
        prism_image_pool_register_rgba8(&pool, 2, 2, padded, 12, &bulk_ids[i]),
        PRISM_OK,
        "bulk register");
  }
  CHECK_EQ_I32((int32_t)prism_image_pool_live_count(&pool), 43, "43 live entries");
  for (int i = 0; i < 40; i++) {
    CHECK_EQ_I32(prism_image_pool_is_live(&pool, bulk_ids[i]), 1, "bulk id live after rehash");
    CHECK_EQ_I32(prism_image_pool_release(&pool, bulk_ids[i]), PRISM_OK, "release bulk id");
  }
  /* Double release rejected */
  CHECK_EQ_I32(prism_image_pool_release(&pool, bulk_ids[0]), PRISM_ERR_POOL_VIOLATION, "double release rejected");
  CHECK_EQ_I32(prism_image_pool_set_native(&pool, bulk_ids[0], NULL, 0ULL), PRISM_ERR_POOL_VIOLATION, "set_native on dead id rejected");

  /* Release remaining 3 entries and confirm zero-leak deinit */
  CHECK_EQ_I32(prism_image_pool_release(&pool, id_max), PRISM_OK, "release id_max");
  CHECK_EQ_I32(prism_image_pool_release(&pool, id_wrap), PRISM_OK, "release id_wrap");
  CHECK_EQ_I32(prism_image_pool_release(&pool, 777), PRISM_OK, "release 777");
  CHECK_EQ_I32((int32_t)prism_image_pool_live_count(&pool), 0, "live_count == 0");
  CHECK_EQ_I32((int32_t)prism_image_pool_deinit(&pool), 0, "clean deinit returns 0 leaked");

  /* Dirty deinit leak-reporting + safe cleanup check */
  CHECK_EQ_I32(prism_image_pool_init(&pool, 1, test_img_native_destroy, &tracker), PRISM_OK, "re-init pool");
  int32_t d1 = 0, d2 = 0;
  CHECK_EQ_I32(prism_image_pool_register_rgba8(&pool, 2, 2, padded, 12, &d1), PRISM_OK, "d1");
  CHECK_EQ_I32(prism_image_pool_register_rgba8(&pool, 2, 2, padded, 12, &d2), PRISM_OK, "d2");
  void *dn1 = malloc(8);
  void *dn2 = malloc(8);
  CHECK(dn1 != NULL && dn2 != NULL, "dirty native allocs");
  tracker.live_count = 2;
  CHECK_EQ_I32(prism_image_pool_set_native(&pool, d1, dn1, 1ULL), PRISM_OK, "attach dn1");
  CHECK_EQ_I32(prism_image_pool_set_native(&pool, d2, dn2, 1ULL), PRISM_OK, "attach dn2");
  CHECK_EQ_I32((int32_t)prism_image_pool_deinit(&pool), 2, "dirty deinit reports 2 leaked");
  CHECK_EQ_I32(tracker.live_count, 0, "dirty deinit still frees all native handles");
}

/* ---- Test 32 (R-05 / D-03 / C-03): Incremental first-frame PlatformKind C-ABI & probe ---- */

static int mw_drawn_contains_ascii(const mw_win_ctx_t *w, const char *ascii) {
  size_t need_len = strlen(ascii);
  for (int32_t i = 0; i < w->last_drawn_count; i++) {
    const test_shaped_obj_t *obj =
        (const test_shaped_obj_t *)prism_text_pool_get(&w->pool, w->last_drawn_ids[i]);
    if (obj == NULL || (size_t)obj->utf16_len != need_len) {
      continue;
    }
    int match = 1;
    for (size_t j = 0; j < need_len; j++) {
      if (obj->utf16[j] != (uint16_t)(unsigned char)ascii[j]) {
        match = 0;
        break;
      }
    }
    if (match) {
      return 1;
    }
  }
  return 0;
}

static void test_first_frame_platform_abi_and_probe(void) {
  CHECK_EQ_I32(prism_bridge_window_router_init(), PRISM_OK, "platform probe router init");

  /* Negative checks: invalid platform_tag rejected by bridge AND raw MoonBit ABI */
  mw_win_ctx_t bad_ctx;
  mw_win_ctx_init(&bad_ctx, 9000);
  prism_window_callbacks_t bad_cb = mw_make_callbacks(&bad_ctx);
  uint64_t bad_h = 12345ULL;
  CHECK_EQ_I32(
      prism_bridge_window_create_with_platform(
          PRISM_APP_KIND_WORKSPACE, 800.0, 600.0, 1.0, -1, &bad_cb, &bad_h),
      PRISM_ERR_INVALID_ARG,
      "create_with_platform(-1) rejected");
  CHECK(bad_h == PRISM_INVALID_WINDOW_HANDLE, "bad_h reset to 0");
  CHECK_EQ_I32(
      prism_bridge_window_create_app_with_platform(800.0, 600.0, 1.0, 2, &bad_cb, &bad_h),
      PRISM_ERR_INVALID_ARG,
      "create_app_with_platform(2) rejected");
  CHECK_EQ_I32(
      prism_bridge_window_create_platform_probe_with_platform(
          800.0, 600.0, 1.0, 99, &bad_cb, &bad_h),
      PRISM_ERR_INVALID_ARG,
      "create_platform_probe_with_platform(99) rejected");
  /* Direct MoonBit exported symbol validation */
  CHECK(prism_window_create_with_platform(PRISM_APP_KIND_COUNTER, 800.0, 600.0, 1.0, 7) ==
            PRISM_INVALID_WINDOW_HANDLE,
        "raw prism_window_create_with_platform rejects invalid platform_tag");
  CHECK_EQ_I32(prism_spine_last_window_error(), PRISM_ERR_INVALID_ARG, "raw last_window_error INVALID_ARG");
  mw_win_ctx_deinit(&bad_ctx);

  /* Case 1: First-frame platform probe with PRISM_PLATFORM_WINDOWS */
  {
    mw_win_ctx_t wctx;
    mw_win_ctx_init(&wctx, 9100);
    prism_window_callbacks_t cb = mw_make_callbacks(&wctx);
    uint64_t wh = PRISM_INVALID_WINDOW_HANDLE;
    CHECK_EQ_I32(
        prism_bridge_window_create_platform_probe_with_platform(
            640.0, 480.0, 1.0, PRISM_PLATFORM_WINDOWS, &cb, &wh),
        PRISM_OK,
        "create Windows platform probe");
    wctx.expected_handle = wh;

    test_menu_ctx_t mctx;
    test_menu_ctx_init(&mctx, wh);
    prism_window_shell_callbacks_t scb;
    memset(&scb, 0, sizeof(scb));
    scb.user_data = &mctx;
    scb.on_menu_update = test_on_menu_update;
    CHECK_EQ_I32(prism_bridge_window_set_shell_callbacks(wh, &scb), PRISM_OK, "attach shell cb");

    /* Frame 1: Run-Once mounted text & MenuUpdate must ALREADY reflect Windows */
    CHECK_EQ_I32(prism_bridge_window_render_frame(wh), PRISM_OK, "render Windows probe frame 1");
    CHECK_EQ_I32(mw_commit_and_ack(wh, &wctx, NULL), PRISM_OK, "ack Windows probe frame 1");
    CHECK_EQ_I32(mw_drawn_contains_ascii(&wctx, "MOUNT_PLATFORM=Windows"), 1, "first-frame mount read Windows");
    CHECK_EQ_I32(mw_drawn_contains_ascii(&wctx, "MOUNT_PLATFORM=MacOS"), 0, "first-frame mount did NOT read MacOS");
    CHECK_EQ_I32(mw_drawn_contains_ascii(&wctx, "PROBE_SHORTCUT_HITS=0"), 1, "initial shortcut hits 0");
    const prism_menu_node_t *save_node = prism_menu_tree_find_by_command(&mctx.tree, 901);
    CHECK(save_node != NULL && save_node->shortcut_modifiers == PRISM_MODIFIER_CTRL,
          "first-frame menu shortcut resolved to Windows Ctrl+S");

    /* Cmd+K must NOT fire on Windows; Ctrl+K MUST fire on Windows */
    uint16_t k_u16[1] = {'k'};
    prism_host_event_t ev_cmd_k = prism_event_key(
        PRISM_KEY_KIND_DOWN, PRISM_KEY_CODE_CHAR, (int32_t)'k', PRISM_MODIFIER_META, k_u16, 1);
    CHECK_EQ_I32(prism_bridge_window_dispatch_event(wh, &ev_cmd_k), PRISM_OK, "dispatch Cmd+K on Windows");
    CHECK_EQ_I32(mw_commit_and_ack(wh, &wctx, NULL), PRISM_OK, "ack Cmd+K");
    CHECK_EQ_I32(mw_drawn_contains_ascii(&wctx, "PROBE_SHORTCUT_HITS=1"), 0, "Cmd+K ignored on Windows");

    prism_host_event_t ev_ctrl_k = prism_event_key(
        PRISM_KEY_KIND_DOWN, PRISM_KEY_CODE_CHAR, (int32_t)'k', PRISM_MODIFIER_CTRL, k_u16, 1);
    CHECK_EQ_I32(prism_bridge_window_dispatch_event(wh, &ev_ctrl_k), PRISM_OK, "dispatch Ctrl+K on Windows");
    CHECK_EQ_I32(mw_commit_and_ack(wh, &wctx, NULL), PRISM_OK, "ack Ctrl+K");
    CHECK_EQ_I32(mw_drawn_contains_ascii(&wctx, "PROBE_SHORTCUT_HITS=1"), 1, "Ctrl+K triggered on Windows");

    CHECK_EQ_I32(prism_bridge_window_destroy(wh), PRISM_OK, "destroy Windows probe");
    CHECK_EQ_I32(mw_apply_teardown_staged(&wctx), PRISM_OK, "teardown Windows probe");
    CHECK_EQ_I32(prism_menu_tree_live_count(&mctx.tree), 0, "Windows probe menu drained");
    CHECK_EQ_I32((int32_t)wctx.pool.active_count, 0, "Windows probe text pool drained");
    prism_session_diagnostics_t diag;
    CHECK_EQ_I32(prism_bridge_window_get_diagnostics(wh, &diag), PRISM_OK, "diag Windows probe");
    CHECK_EQ_I32(diag.is_window_strictly_clean, 1, "Windows probe strictly clean");
    test_menu_ctx_deinit(&mctx);
    mw_win_ctx_deinit(&wctx);
  }

  /* Case 2: First-frame platform probe with PRISM_PLATFORM_MACOS */
  {
    mw_win_ctx_t wctx;
    mw_win_ctx_init(&wctx, 9200);
    prism_window_callbacks_t cb = mw_make_callbacks(&wctx);
    uint64_t wh = PRISM_INVALID_WINDOW_HANDLE;
    CHECK_EQ_I32(
        prism_bridge_window_create_platform_probe_with_platform(
            640.0, 480.0, 1.0, PRISM_PLATFORM_MACOS, &cb, &wh),
        PRISM_OK,
        "create MacOS platform probe");
    wctx.expected_handle = wh;

    test_menu_ctx_t mctx;
    test_menu_ctx_init(&mctx, wh);
    prism_window_shell_callbacks_t scb;
    memset(&scb, 0, sizeof(scb));
    scb.user_data = &mctx;
    scb.on_menu_update = test_on_menu_update;
    CHECK_EQ_I32(prism_bridge_window_set_shell_callbacks(wh, &scb), PRISM_OK, "attach macOS shell cb");

    CHECK_EQ_I32(prism_bridge_window_render_frame(wh), PRISM_OK, "render MacOS probe frame 1");
    CHECK_EQ_I32(mw_commit_and_ack(wh, &wctx, NULL), PRISM_OK, "ack MacOS probe frame 1");
    CHECK_EQ_I32(mw_drawn_contains_ascii(&wctx, "MOUNT_PLATFORM=MacOS"), 1, "first-frame mount read MacOS");
    CHECK_EQ_I32(mw_drawn_contains_ascii(&wctx, "MOUNT_PLATFORM=Windows"), 0, "first-frame mount did NOT read Windows");
    const prism_menu_node_t *save_node = prism_menu_tree_find_by_command(&mctx.tree, 901);
    CHECK(save_node != NULL && save_node->shortcut_modifiers == PRISM_MODIFIER_META,
          "first-frame menu shortcut resolved to MacOS Cmd+S");

    uint16_t k_u16[1] = {'k'};
    prism_host_event_t ev_ctrl_k = prism_event_key(
        PRISM_KEY_KIND_DOWN, PRISM_KEY_CODE_CHAR, (int32_t)'k', PRISM_MODIFIER_CTRL, k_u16, 1);
    CHECK_EQ_I32(prism_bridge_window_dispatch_event(wh, &ev_ctrl_k), PRISM_OK, "dispatch Ctrl+K on MacOS");
    CHECK_EQ_I32(mw_commit_and_ack(wh, &wctx, NULL), PRISM_OK, "ack Ctrl+K on MacOS");
    CHECK_EQ_I32(mw_drawn_contains_ascii(&wctx, "PROBE_SHORTCUT_HITS=1"), 0, "Ctrl+K ignored on MacOS");

    prism_host_event_t ev_cmd_k = prism_event_key(
        PRISM_KEY_KIND_DOWN, PRISM_KEY_CODE_CHAR, (int32_t)'k', PRISM_MODIFIER_META, k_u16, 1);
    CHECK_EQ_I32(prism_bridge_window_dispatch_event(wh, &ev_cmd_k), PRISM_OK, "dispatch Cmd+K on MacOS");
    CHECK_EQ_I32(mw_commit_and_ack(wh, &wctx, NULL), PRISM_OK, "ack Cmd+K on MacOS");
    CHECK_EQ_I32(mw_drawn_contains_ascii(&wctx, "PROBE_SHORTCUT_HITS=1"), 1, "Cmd+K triggered on MacOS");

    CHECK_EQ_I32(prism_bridge_window_destroy(wh), PRISM_OK, "destroy MacOS probe");
    CHECK_EQ_I32(mw_apply_teardown_staged(&wctx), PRISM_OK, "teardown MacOS probe");
    CHECK_EQ_I32(prism_menu_tree_live_count(&mctx.tree), 0, "MacOS probe menu drained");
    CHECK_EQ_I32((int32_t)wctx.pool.active_count, 0, "MacOS probe text pool drained");
    test_menu_ctx_deinit(&mctx);
    mw_win_ctx_deinit(&wctx);
  }

  /* Case 3: create_with_platform(WORKSPACE/CUSTOM) & create_app_with_platform on Windows */
  {
    mw_win_ctx_t w_ws, w_app;
    mw_win_ctx_init(&w_ws, 9300);
    mw_win_ctx_init(&w_app, 9400);
    prism_window_callbacks_t cb_ws = mw_make_callbacks(&w_ws);
    prism_window_callbacks_t cb_app = mw_make_callbacks(&w_app);
    uint64_t wh_ws = PRISM_INVALID_WINDOW_HANDLE;
    uint64_t wh_app = PRISM_INVALID_WINDOW_HANDLE;
    CHECK_EQ_I32(
        prism_bridge_window_create_with_platform(
            PRISM_APP_KIND_WORKSPACE, 900.0, 600.0, 1.0, PRISM_PLATFORM_WINDOWS, &cb_ws, &wh_ws),
        PRISM_OK,
        "create_with_platform(WORKSPACE, Windows)");
    CHECK_EQ_I32(
        prism_bridge_window_create_app_with_platform(
            900.0, 600.0, 1.0, PRISM_PLATFORM_WINDOWS, &cb_app, &wh_app),
        PRISM_OK,
        "create_app_with_platform(Windows)");
    w_ws.expected_handle = wh_ws;
    w_app.expected_handle = wh_app;

    test_menu_ctx_t m_ws, m_app;
    test_menu_ctx_init(&m_ws, wh_ws);
    test_menu_ctx_init(&m_app, wh_app);
    prism_window_shell_callbacks_t scb_ws = {&m_ws, test_on_menu_update};
    prism_window_shell_callbacks_t scb_app = {&m_app, test_on_menu_update};
    CHECK_EQ_I32(prism_bridge_window_set_shell_callbacks(wh_ws, &scb_ws), PRISM_OK, "ws shell cb");
    CHECK_EQ_I32(prism_bridge_window_set_shell_callbacks(wh_app, &scb_app), PRISM_OK, "app shell cb");

    CHECK_EQ_I32(prism_bridge_window_render_frame(wh_ws), PRISM_OK, "render ws frame 1");
    CHECK_EQ_I32(mw_commit_and_ack(wh_ws, &w_ws, NULL), PRISM_OK, "ack ws frame 1");
    CHECK_EQ_I32(prism_bridge_window_render_frame(wh_app), PRISM_OK, "render app frame 1");
    CHECK_EQ_I32(mw_commit_and_ack(wh_app, &w_app, NULL), PRISM_OK, "ack app frame 1");

    const prism_menu_node_t *ws_save = prism_menu_tree_find_by_command(&m_ws.tree, PRISM_WORKSPACE_CMD_SAVE);
    const prism_menu_node_t *app_save = prism_menu_tree_find_by_command(&m_app.tree, PRISM_WORKSPACE_CMD_SAVE);
    CHECK(ws_save != NULL && ws_save->shortcut_modifiers == PRISM_MODIFIER_CTRL,
          "WORKSPACE first-frame Save shortcut is Windows Ctrl+S");
    CHECK(app_save != NULL && app_save->shortcut_modifiers == PRISM_MODIFIER_CTRL,
          "CUSTOM app first-frame Save shortcut is Windows Ctrl+S");

    CHECK_EQ_I32(prism_bridge_window_destroy(wh_ws), PRISM_OK, "destroy ws");
    CHECK_EQ_I32(mw_apply_teardown_staged(&w_ws), PRISM_OK, "teardown ws");
    CHECK_EQ_I32(prism_bridge_window_destroy(wh_app), PRISM_OK, "destroy app");
    CHECK_EQ_I32(mw_apply_teardown_staged(&w_app), PRISM_OK, "teardown app");
    CHECK_EQ_I32(prism_menu_tree_live_count(&m_ws.tree), 0, "ws menu drained");
    CHECK_EQ_I32(prism_menu_tree_live_count(&m_app.tree), 0, "app menu drained");
    test_menu_ctx_deinit(&m_ws);
    test_menu_ctx_deinit(&m_app);
    mw_win_ctx_deinit(&w_ws);
    mw_win_ctx_deinit(&w_app);
  }
}

/* ---- Test 33: R-01 Input-render decoupling (dispatch_event_only) & 100-MouseMove coalescing ---- */

static void test_dispatch_event_only_100_mouse_move_coalescing_and_close(void) {
  mw_win_ctx_t w;
  mw_win_ctx_init(&w, 9500);
  prism_window_callbacks_t cb = mw_make_callbacks(&w);
  uint64_t wh = PRISM_INVALID_WINDOW_HANDLE;
  CHECK_EQ_I32(
      prism_bridge_window_create_with_platform(
          PRISM_APP_KIND_COUNTER, 400.0, 300.0, 1.0, PRISM_PLATFORM_MACOS, &cb, &wh),
      PRISM_OK,
      "create counter window for dispatch_event_only test");
  w.expected_handle = wh;

  CHECK_EQ_I32(prism_bridge_window_render_frame(wh), PRISM_OK, "initial frame 0");
  CHECK_EQ_I32(mw_commit_and_ack(wh, &w, NULL), PRISM_OK, "ack frame 0");

  int32_t commits_before = w.commit_calls;
  int32_t measures_before = w.measure_calls;
  prism_frame_stats_t st_before;
  CHECK_EQ_I32(prism_bridge_window_get_last_stats(wh, &st_before), PRISM_OK, "stats before");

  /* Inject 100 consecutive high-frequency PointerMove events via dispatch_event_only:
   * alternating outside (350, 250) and over the Increment button (16..176, 56..96), ending OVER button at i=99. */
  for (int32_t i = 0; i < 100; i++) {
    double x = ((i % 2) == 0) ? 350.0 : (80.0 + (double)(i % 10));
    double y = ((i % 2) == 0) ? 250.0 : 76.0;
    prism_host_event_t ev = prism_event_pointer_move(0, x, y, 0);
    CHECK_EQ_I32(
        prism_bridge_window_dispatch_event_only(wh, &ev),
        PRISM_OK,
        "dispatch_event_only PointerMove ok");
  }

  /* Zero FrameCommit callbacks and zero text layout remeasures during all 100 coalesced events. */
  CHECK_EQ_I32(w.commit_calls, commits_before, "0 commits during 100 dispatch_event_only moves");
  CHECK_EQ_I32(w.measure_calls, measures_before, "0 measures during 100 dispatch_event_only moves");
  CHECK_EQ_I32(w.has_staged, 0, "no staged candidate after dispatch_event_only");
  prism_frame_stats_t st_mid;
  CHECK_EQ_I32(prism_bridge_window_get_last_stats(wh, &st_mid), PRISM_OK, "stats mid");
  CHECK_EQ_I32(st_mid.frame_seq, st_before.frame_seq, "frame_seq unchanged during 100 moves");

  /* Single render_frame emits exactly 1 FrameCommit reflecting the final hovered state. */
  CHECK_EQ_I32(prism_bridge_window_render_frame(wh), PRISM_OK, "single coalesced render_frame");
  CHECK_EQ_I32(w.commit_calls, commits_before + 1, "exactly 1 commit after 100 coalesced moves");
  CHECK_EQ_I32(mw_commit_and_ack(wh, &w, NULL), PRISM_OK, "ack coalesced frame");
  prism_frame_stats_t st_after;
  CHECK_EQ_I32(prism_bridge_window_get_last_stats(wh, &st_after), PRISM_OK, "stats after");
  CHECK_EQ_I32(st_after.frame_seq, st_before.frame_seq + 1, "frame_seq advanced by exactly 1");
  CHECK_EQ_I32(st_after.cursor_kind, PRISM_CURSOR_POINTING_HAND, "final hover cursor is PointingHand");

  /* Negative control: legacy synchronous dispatch_event commits on every single event. */
  int32_t sync_commits_before = w.commit_calls;
  for (int32_t i = 0; i < 10; i++) {
    double x = ((i % 2) == 0) ? 350.0 : 40.0;
    prism_host_event_t ev = prism_event_pointer_move(0, x, 20.0, 0);
    CHECK_EQ_I32(prism_bridge_window_dispatch_event(wh, &ev), PRISM_OK, "sync dispatch_event ok");
    CHECK_EQ_I32(mw_commit_and_ack(wh, &w, NULL), PRISM_OK, "sync ack ok");
  }
  CHECK_EQ_I32(w.commit_calls, sync_commits_before + 10, "sync negative control commits 10 times");

  /* Malformed raw bytes over dispatch_raw_event_bytes_only: rejected cleanly with balanced RC. */
  prism_bridge_rc_stats_t rc_before = prism_bridge_get_rc_stats();
  uint8_t truncated[12] = {0};
  CHECK_EQ_I32(
      prism_bridge_window_dispatch_raw_event_bytes_only(wh, truncated, sizeof(truncated)),
      PRISM_ERR_TRUNCATED_HEADER,
      "malformed raw bytes_only rejected");
  prism_bridge_rc_stats_t rc_after = prism_bridge_get_rc_stats();
  CHECK(rc_after.live_bytes_count == 0, "balanced RC after malformed dispatch_raw_event_bytes_only");
  CHECK(rc_after.bytes_alloc_count - rc_before.bytes_alloc_count == 1, "1 raw alloc");
  CHECK(rc_after.bytes_decref_count - rc_before.bytes_decref_count == 1, "1 paired decref");

  /* HostEvent::Close via dispatch_event_only must still immediately tear down without leak. */
  prism_host_event_t ev_close = prism_event_close();
  CHECK_EQ_I32(
      prism_bridge_window_dispatch_event_only(wh, &ev_close),
      PRISM_OK,
      "Close via dispatch_event_only ok");
  CHECK_EQ_I32(mw_apply_teardown_staged(&w), PRISM_OK, "teardown staged applied");
  CHECK_EQ_I32(
      prism_bridge_window_dispatch_event_only(wh, &ev_close),
      PRISM_ERR_STALE_WINDOW,
      "stale handle rejected after Close via dispatch_event_only");
  prism_session_diagnostics_t diag;
  CHECK_EQ_I32(prism_bridge_window_get_diagnostics(wh, &diag), PRISM_OK, "post-close diag ok");
  CHECK_EQ_I32(diag.is_strictly_clean, 1, "strictly clean after Close via dispatch_event_only");
  CHECK_EQ_I32((int32_t)w.pool.active_count, 0, "text pool drained");
  CHECK_EQ_I32(w.native_objects_live, 0, "native text drained");
  CHECK_EQ_I32(prism_bridge_window_active_count(), 0, "0 active windows");
  CHECK_EQ_I32(prism_bridge_runtime_is_clean(), 1, "runtime clean");
  mw_win_ctx_deinit(&w);
}

/* ---- Test 34: REQ-08 Wire alignment/offset signed overflow & negative bounds ---- */

static void test_wire_overflow_and_negative_bounds(void) {
  /* prism_host_event_aligned_bytes */
  CHECK_EQ_I32(prism_host_event_aligned_bytes(0), PRISM_HOST_EVENT_BYTES, "host_event aligned(0)");
  CHECK_EQ_I32(
      prism_host_event_aligned_bytes(1),
      PRISM_HOST_EVENT_BYTES + PRISM_WIRE_ALIGNMENT,
      "host_event aligned(1)");
  CHECK_EQ_I32(
      prism_host_event_aligned_bytes(PRISM_HOST_EVENT_MAX_UTF16_LEN),
      PRISM_HOST_EVENT_BYTES + ((PRISM_HOST_EVENT_MAX_UTF16_LEN + 3) / 4) * PRISM_WIRE_ALIGNMENT,
      "host_event aligned(MAX_UTF16_LEN)");
  CHECK_EQ_I32(prism_host_event_aligned_bytes(-1), -1, "host_event aligned(-1) rejected");
  CHECK_EQ_I32(prism_host_event_aligned_bytes(INT32_MIN), -1, "host_event aligned(INT32_MIN) rejected");
  CHECK_EQ_I32(
      prism_host_event_aligned_bytes(PRISM_HOST_EVENT_MAX_UTF16_LEN + 1),
      -1,
      "host_event aligned(MAX+1) rejected");
  CHECK_EQ_I32(prism_host_event_aligned_bytes(INT32_MAX), -1, "host_event aligned(INT32_MAX) rejected");

  /* Caller check: prism_host_event_encoded_size rejects negative & overflowing lengths */
  prism_host_event_t bad_ev = prism_event_clipboard_paste(NULL, 0);
  size_t sz = 0;
  bad_ev.text_utf16_len = -1;
  CHECK_EQ_I32(prism_host_event_encoded_size(&bad_ev, &sz), PRISM_ERR_NEGATIVE_COUNT, "encoded_size(-1)");
  bad_ev.text_utf16_len = PRISM_HOST_EVENT_MAX_UTF16_LEN + 1;
  CHECK_EQ_I32(prism_host_event_encoded_size(&bad_ev, &sz), PRISM_ERR_INVALID_VALUE, "encoded_size(MAX+1)");
  bad_ev.text_utf16_len = INT32_MAX;
  CHECK_EQ_I32(prism_host_event_encoded_size(&bad_ev, &sz), PRISM_ERR_INVALID_VALUE, "encoded_size(INT32_MAX)");

  /* prism_menu_update_upserts_offset */
  CHECK_EQ_I32(
      prism_menu_update_upserts_offset(0, 0),
      PRISM_MENU_UPDATE_HEADER_BYTES,
      "menu upserts_offset(0,0)");
  CHECK_EQ_I32(
      prism_menu_update_upserts_offset(1, 0),
      PRISM_MENU_UPDATE_HEADER_BYTES + 8,
      "menu upserts_offset(1,0) padded");
  CHECK_EQ_I32(prism_menu_update_upserts_offset(-1, 0), -1, "menu upserts_offset(-1,0) rejected");
  CHECK_EQ_I32(prism_menu_update_upserts_offset(0, -1), -1, "menu upserts_offset(0,-1) rejected");
  CHECK_EQ_I32(
      prism_menu_update_upserts_offset(536870912, 0),
      -1,
      "menu upserts_offset(536870912,0) overflow rejected");
  CHECK_EQ_I32(
      prism_menu_update_upserts_offset(300000000, 300000000),
      -1,
      "menu upserts_offset(3e8,3e8) overflow rejected");
  CHECK_EQ_I32(
      prism_menu_update_upserts_offset(INT32_MAX, INT32_MAX),
      -1,
      "menu upserts_offset(INT32_MAX,INT32_MAX) overflow rejected");

  /* prism_menu_node_record_aligned_bytes */
  CHECK_EQ_I32(
      prism_menu_node_record_aligned_bytes(0, 0, 0),
      PRISM_MENU_NODE_HEADER_BYTES,
      "menu_node aligned(0,0,0)");
  CHECK_EQ_I32(
      prism_menu_node_record_aligned_bytes(-1, 0, 0),
      -1,
      "menu_node aligned(-1,0,0) rejected");
  CHECK_EQ_I32(
      prism_menu_node_record_aligned_bytes(0, -1, 0),
      -1,
      "menu_node aligned(0,-1,0) rejected");
  CHECK_EQ_I32(
      prism_menu_node_record_aligned_bytes(0, 0, -1),
      -1,
      "menu_node aligned(0,0,-1) rejected");
  CHECK_EQ_I32(
      prism_menu_node_record_aligned_bytes(536870912, 0, 0),
      -1,
      "menu_node aligned(child overflow) rejected");
  CHECK_EQ_I32(
      prism_menu_node_record_aligned_bytes(0, 1073741824, 0),
      -1,
      "menu_node aligned(title overflow) rejected");
  CHECK_EQ_I32(
      prism_menu_node_record_aligned_bytes(0, 536870912, 536870912),
      -1,
      "menu_node aligned(title+shortcut overflow) rejected");
  CHECK_EQ_I32(
      prism_menu_node_record_aligned_bytes(INT32_MAX, INT32_MAX, INT32_MAX),
      -1,
      "menu_node aligned(INT32_MAX) rejected");

  /* Same-class check: prism_a11y_update_upserts_offset & prism_a11y_node_record_aligned_bytes */
  CHECK_EQ_I32(prism_a11y_update_upserts_offset(0), PRISM_A11Y_UPDATE_HEADER_BYTES, "a11y upserts(0)");
  CHECK_EQ_I32(prism_a11y_update_upserts_offset(-1), -1, "a11y upserts(-1) rejected");
  CHECK_EQ_I32(prism_a11y_update_upserts_offset(INT32_MAX), -1, "a11y upserts(INT32_MAX) rejected");
  CHECK_EQ_I32(prism_a11y_node_record_aligned_bytes(-1, 0, 0), -1, "a11y node(-1) rejected");
  CHECK_EQ_I32(
      prism_a11y_node_record_aligned_bytes(INT32_MAX, 0, 0),
      -1,
      "a11y node(INT32_MAX) rejected");
  CHECK_EQ_I32(
      prism_a11y_node_record_aligned_bytes_ex(0, 0, 0, -1),
      -1,
      "a11y node_ex(id=-1) rejected");
  CHECK_EQ_I32(
      prism_a11y_node_record_aligned_bytes_ex(0, 0, 0, INT32_MAX),
      -1,
      "a11y node_ex(id=INT32_MAX) rejected");
  CHECK_EQ_I32(
      prism_a11y_node_record_aligned_bytes_ex(0, 2, 1, 10),
      128,
      "a11y node_ex(0,2,1,10) == align8(96+4+2+20) == 128");

  /* Caller check: prism_menu_upsert_next rejects negative/overflowing record counts instead of rewinding */
  uint8_t raw_rec[PRISM_MENU_NODE_HEADER_BYTES];
  memset(raw_rec, 0, sizeof(raw_rec));
  write_i32_le_buf(raw_rec + 0, 1);          /* item_id */
  write_i32_le_buf(raw_rec + 8, PRISM_MENU_ITEM_KIND_SUBMENU);
  write_i32_le_buf(raw_rec + 32, 536870912); /* overflowing child_count -> aligned == -1 */

  prism_menu_upsert_cursor_t cur;
  memset(&cur, 0, sizeof(cur));
  cur.raw_bytes = raw_rec;
  cur.total_bytes = PRISM_MENU_NODE_HEADER_BYTES;
  cur.upsert_count = 1;
  cur.index = 0;
  cur.offset = 0;
  prism_menu_node_record_view_t rec_out;
  CHECK_EQ_I32(
      prism_menu_upsert_next(&cur, &rec_out),
      PRISM_ERR_TRUNCATED_PAYLOAD,
      "menu_upsert_next rejects overflowing child_count");
  CHECK_EQ_I32(cur.offset, 0, "menu_upsert_next did not rewind or corrupt offset");

  write_i32_le_buf(raw_rec + 32, -5); /* negative child_count */
  cur.index = 0;
  cur.offset = 0;
  CHECK_EQ_I32(
      prism_menu_upsert_next(&cur, &rec_out),
      PRISM_ERR_TRUNCATED_PAYLOAD,
      "menu_upsert_next rejects negative child_count");
}

/* ---- Test 35: REQ-08 prism_text_pool_apply_commit OOM/stage failure must never rasterize ---- */

static int32_t counting_raster_cb(void *ctx_ptr, const prism_frame_commit_view_t *commit) {
  (void)commit;
  int32_t *calls = (int32_t *)ctx_ptr;
  *calls += 1;
  return PRISM_OK;
}

static void build_single_text_commit(
    uint8_t buf[240],
    int32_t acq_id,
    int32_t ret_id,
    int32_t draw_id) {
  memset(buf, 0, 240);
  write_u32_le_buf(buf + 0, PRISM_FRAME_COMMIT_MAGIC);
  write_i32_le_buf(buf + 4, PRISM_PROTOCOL_VERSION);
  write_i32_le_buf(buf + 8, 1);
  write_i32_le_buf(buf + 12, PRISM_FRAME_FLAG_HAS_DAMAGE | PRISM_FRAME_FLAG_HAS_OPS);
  write_i32_le_buf(buf + 16, PRISM_CURSOR_ARROW);
  write_i32_le_buf(buf + 20, 1);   /* acq_count = 1 */
  write_i32_le_buf(buf + 24, 1);   /* ret_count = 1 */
  write_i32_le_buf(buf + 28, 192); /* display_len */
  write_i32_le_buf(buf + 32, 240); /* total_bytes */
  write_i32_le_buf(buf + 36, 0);
  write_i32_le_buf(buf + 40, acq_id);
  write_i32_le_buf(buf + 44, ret_id);

  uint8_t *df = buf + 48;
  write_u32_le_buf(df + 0, PRISM_LOCUS_WIRE_MAGIC);
  write_i32_le_buf(df + 4, PRISM_LOCUS_WIRE_VERSION);
  write_i32_le_buf(df + 8, 1);
  write_i32_le_buf(df + 12, 1);
  write_i32_le_buf(df + 16, 192);
  write_i32_le_buf(df + 20, 0);
  write_f64_le_buf(df + 24, 0.0);
  write_f64_le_buf(df + 32, 0.0);
  write_f64_le_buf(df + 40, 100.0);
  write_f64_le_buf(df + 48, 30.0);

  uint8_t *op = df + 56;
  write_i32_le_buf(op + 0, PRISM_LOCUS_OP_DRAW_TEXT_RUN);
  write_i32_le_buf(op + 4, 136);
  write_i32_le_buf(op + 8, draw_id);
  write_i32_le_buf(op + 12, 1);
  write_f64_le_buf(op + 16, 12.0);
  write_f64_le_buf(op + 24, 0.0);
  write_f64_le_buf(op + 32, 0.0);
  write_f64_le_buf(op + 40, 80.0);
  write_f64_le_buf(op + 48, 20.0);
  write_f64_le_buf(op + 80, 1.0);
}

static void test_text_pool_apply_commit_stage_failure_no_rasterize(void) {
  pool_unit_ctx_t uctx = {0, 0};
  prism_text_pool_t pool;
  CHECK_EQ_I32(prism_text_pool_init(&pool, 1, pool_unit_destroy, &uctx), PRISM_OK, "oom pool init");

  int sentinel = 77;
  int32_t id = prism_text_pool_alloc(&pool, &sentinel);
  CHECK_EQ_I32(id, 1, "oom alloc id 1");

  uint8_t buf[240];
  build_single_text_commit(buf, id, id, id);
  prism_frame_commit_view_t view;
  int32_t err_off = 0;
  CHECK_EQ_I32(prism_decode_frame_commit(buf, sizeof(buf), &view, &err_off), PRISM_OK, "oom frame decoded");

  /* Inject OOM at each staging allocation (acquired_ids, held_ids, retired_ids, drawn_ids) */
  for (int32_t fail_at = 0; fail_at < 4; fail_at++) {
    int32_t raster_calls = 0;
    prism_text_pool_debug_fail_next_alloc(fail_at);
    int32_t rc = prism_text_pool_apply_commit(&pool, &view, counting_raster_cb, &raster_calls);
    prism_text_pool_debug_fail_next_alloc(-1);

    CHECK_EQ_I32(rc, PRISM_ERR_OUT_OF_MEMORY, "apply_commit returns OOM when stage_candidate OOMs");
    CHECK_EQ_I32(raster_calls, 0, "rasterize_fn NEVER invoked when stage_candidate OOMs");
    prism_text_holder_counts_t hc;
    CHECK_EQ_I32(prism_text_pool_get_holders(&pool, id, &hc), 1, "id remains live after OOM");
    CHECK_EQ_I32(hc.layout_held, 1, "layout_held unchanged after OOM");
    CHECK_EQ_I32(hc.scene_held, 0, "scene_held unchanged after OOM");
    CHECK_EQ_I32(hc.candidate_held, 0, "candidate_held == 0 after OOM");
    CHECK_EQ_I32(hc.gpu_in_flight, 0, "gpu_in_flight == 0 after OOM");
    CHECK_EQ_I32(uctx.destroyed_count, 0, "not destroyed after OOM");
  }

  /* Non-OOM stage failure (unknown drawn id 999) must also cancel held_ids & skip rasterize_fn */
  uint8_t bad_buf[240];
  build_single_text_commit(bad_buf, id, id, 999);
  prism_frame_commit_view_t bad_view;
  CHECK_EQ_I32(prism_decode_frame_commit(bad_buf, sizeof(bad_buf), &bad_view, &err_off), PRISM_OK, "bad frame decoded");
  int32_t bad_raster_calls = 0;
  int32_t bad_rc = prism_text_pool_apply_commit(&pool, &bad_view, counting_raster_cb, &bad_raster_calls);
  CHECK_EQ_I32(bad_rc, PRISM_ERR_POOL_VIOLATION, "apply_commit returns POOL_VIOLATION on unknown draw id");
  CHECK_EQ_I32(bad_raster_calls, 0, "rasterize_fn NEVER invoked when stage_candidate reports violation");
  prism_text_holder_counts_t hc_after_bad;
  CHECK_EQ_I32(prism_text_pool_get_holders(&pool, id, &hc_after_bad), 1, "id still live after stage violation");
  CHECK_EQ_I32(hc_after_bad.candidate_held, 0, "candidate_held rolled back after stage violation");
  CHECK_EQ_I32(hc_after_bad.scene_held, 0, "scene_held untouched after stage violation");
  CHECK_EQ_I32(hc_after_bad.gpu_in_flight, 0, "gpu_in_flight == 0 after stage violation");

  /* Clean release & verify zero leaks */
  CHECK_EQ_I32(prism_text_pool_release_layout(&pool, id), PRISM_OK, "release layout id");
  CHECK_EQ_I32(uctx.destroyed_count, 1, "id destroyed cleanly");
  CHECK(prism_text_pool_deinit(&pool) == 0, "oom pool deinit clean");
}

/* ---- Test 36: REQ-08 prism_menu_tree OOM strong exception safety ---- */

typedef struct menu_oom_hook_ctx {
  int32_t upsert_calls;
  int32_t bad_nodes_seen;
} menu_oom_hook_ctx_t;

static void menu_oom_on_upsert(void *user_data, const prism_menu_node_t *node, int32_t is_new) {
  (void)is_new;
  menu_oom_hook_ctx_t *h = (menu_oom_hook_ctx_t *)user_data;
  h->upsert_calls += 1;
  if (node == NULL || node->item_id < 1 ||
      (node->child_count > 0 && node->children == NULL) ||
      (node->title_utf16_len > 0 && node->title_utf16 == NULL) ||
      (node->shortcut_text_utf16_len > 0 && node->shortcut_text_utf16 == NULL)) {
    h->bad_nodes_seen += 1;
  }
}

static void menu_oom_verify_visitor(const prism_menu_node_t *node, void *ctx) {
  menu_oom_hook_ctx_t *h = (menu_oom_hook_ctx_t *)ctx;
  if (node == NULL || node->item_id < 1 ||
      (node->child_count > 0 && node->children == NULL) ||
      (node->title_utf16_len > 0 && node->title_utf16 == NULL) ||
      (node->shortcut_text_utf16_len > 0 && node->shortcut_text_utf16 == NULL)) {
    h->bad_nodes_seen += 1;
  }
}

static size_t build_two_node_menu_update(
    uint8_t *buf,
    size_t cap,
    int32_t seq,
    int32_t action_cmd_id,
    const char *action_title,
    const char *action_shortcut) {
  const char *root_title = "File";
  int32_t root_title_len = (int32_t)strlen(root_title);
  int32_t act_title_len = (int32_t)strlen(action_title);
  int32_t act_sc_len = (int32_t)strlen(action_shortcut);

  int32_t upserts_off = prism_menu_update_upserts_offset(1, 0);
  int32_t rec0_bytes = prism_menu_node_record_aligned_bytes(1, root_title_len, 0);
  int32_t rec1_bytes = prism_menu_node_record_aligned_bytes(0, act_title_len, act_sc_len);
  int32_t total = upserts_off + rec0_bytes + rec1_bytes;
  if ((size_t)total > cap) {
    return 0;
  }
  memset(buf, 0, (size_t)total);
  /* Header (32B) */
  write_u32_le_buf(buf + 0, PRISM_MENU_UPDATE_MAGIC);
  write_i32_le_buf(buf + 4, PRISM_PROTOCOL_VERSION);
  write_i32_le_buf(buf + 8, total);
  write_i32_le_buf(buf + 12, seq);
  write_i32_le_buf(buf + 16, 0); /* flags */
  write_i32_le_buf(buf + 20, 1); /* root_count = 1 */
  write_i32_le_buf(buf + 24, 0); /* remove_count = 0 */
  write_i32_le_buf(buf + 28, 2); /* upsert_count = 2 */
  /* Root IDs (1 -> 4B + 4B pad) */
  write_i32_le_buf(buf + 32, 10);
  write_i32_le_buf(buf + 36, 0);

  /* Record 0: Submenu item_id=10, child=[20], title="File" */
  uint8_t *r0 = buf + upserts_off;
  write_i32_le_buf(r0 + 0, 10);
  write_i32_le_buf(r0 + 4, 0);
  write_i32_le_buf(r0 + 8, PRISM_MENU_ITEM_KIND_SUBMENU);
  write_i32_le_buf(r0 + 12, 0);
  write_i32_le_buf(r0 + 16, PRISM_MENU_STATE_ENABLED | PRISM_MENU_STATE_EFFECTIVE_ENABLED);
  write_i32_le_buf(r0 + 20, PRISM_MENU_SHORTCUT_KEY_NONE);
  write_i32_le_buf(r0 + 24, 0);
  write_i32_le_buf(r0 + 28, 0);
  write_i32_le_buf(r0 + 32, 1); /* child_count */
  write_i32_le_buf(r0 + 36, root_title_len);
  write_i32_le_buf(r0 + 40, 0);
  write_i32_le_buf(r0 + 44, 0);
  write_i32_le_buf(r0 + 48, 20); /* child[0] = 20 */
  for (int32_t i = 0; i < root_title_len; i++) {
    r0[52 + i * 2] = (uint8_t)root_title[i];
    r0[52 + i * 2 + 1] = 0;
  }

  /* Record 1: Action item_id=20, parent=10, cmd=action_cmd_id, title, shortcut */
  uint8_t *r1 = buf + upserts_off + rec0_bytes;
  write_i32_le_buf(r1 + 0, 20);
  write_i32_le_buf(r1 + 4, 10);
  write_i32_le_buf(r1 + 8, PRISM_MENU_ITEM_KIND_ACTION);
  write_i32_le_buf(r1 + 12, action_cmd_id);
  write_i32_le_buf(r1 + 16, PRISM_MENU_STATE_ENABLED | PRISM_MENU_STATE_EFFECTIVE_ENABLED);
  write_i32_le_buf(r1 + 20, PRISM_KEY_CODE_CHAR);
  write_i32_le_buf(r1 + 24, (int32_t)'s');
  write_i32_le_buf(r1 + 28, PRISM_MODIFIER_META);
  write_i32_le_buf(r1 + 32, 0);
  write_i32_le_buf(r1 + 36, act_title_len);
  write_i32_le_buf(r1 + 40, act_sc_len);
  write_i32_le_buf(r1 + 44, 0);
  uint8_t *p1 = r1 + 48;
  for (int32_t i = 0; i < act_title_len; i++) {
    p1[i * 2] = (uint8_t)action_title[i];
    p1[i * 2 + 1] = 0;
  }
  p1 += act_title_len * 2;
  for (int32_t i = 0; i < act_sc_len; i++) {
    p1[i * 2] = (uint8_t)action_shortcut[i];
    p1[i * 2 + 1] = 0;
  }
  return (size_t)total;
}

static void test_menu_tree_oom_strong_exception_safety(void) {
  uint8_t pkt1[512];
  size_t len1 = build_two_node_menu_update(pkt1, sizeof(pkt1), 1, 101, "Save", "Cmd+S");
  CHECK(len1 > 0, "built menu pkt1");
  prism_menu_update_view_t view1;
  int32_t err_off = 0;
  CHECK_EQ_I32(prism_decode_menu_update(pkt1, len1, &view1, &err_off), PRISM_OK, "decode menu pkt1");

  /* Phase A: Fail EVERY single allocation step during fresh insertion */
  int32_t oom_hits = 0;
  for (int32_t fail_at = 0; fail_at < 8; fail_at++) {
    prism_menu_tree_t tree;
    menu_oom_hook_ctx_t hctx = {0, 0};
    prism_menu_tree_hooks_t hooks;
    memset(&hooks, 0, sizeof(hooks));
    hooks.user_data = &hctx;
    hooks.on_item_upsert = menu_oom_on_upsert;
    prism_menu_tree_init(&tree, &hooks);

    prism_menu_tree_debug_fail_next_alloc(fail_at);
    int32_t rc = prism_menu_tree_apply_view(&tree, &view1);
    prism_menu_tree_debug_fail_next_alloc(-1);

    if (rc == PRISM_ERR_OUT_OF_MEMORY) {
      oom_hits += 1;
      /* live_count MUST equal exact count of nodes whose upsert fully succeeded (0 half-init slots) */
      CHECK_EQ_I32(
          prism_menu_tree_live_count(&tree),
          hctx.upsert_calls,
          "menu_tree live_count matches committed upserts on OOM");
      int32_t visited = prism_menu_tree_for_each(&tree, menu_oom_verify_visitor, &hctx);
      CHECK_EQ_I32(visited, hctx.upsert_calls, "visited live nodes matches committed upserts");
      CHECK_EQ_I32(hctx.bad_nodes_seen, 0, "zero half-initialized nodes on OOM");
      if (hctx.upsert_calls == 0) {
        CHECK(prism_menu_tree_find(&tree, 10) == NULL, "node 10 absent when its insert OOMed");
      }
      if (hctx.upsert_calls <= 1) {
        CHECK(prism_menu_tree_find(&tree, 20) == NULL, "node 20 absent when its insert OOMed");
      }
      /* Retry without OOM must cleanly converge */
      CHECK_EQ_I32(prism_menu_tree_apply_view(&tree, &view1), PRISM_OK, "retry after OOM succeeds");
      CHECK_EQ_I32(prism_menu_tree_live_count(&tree), 2, "live_count == 2 after recovery");
    } else {
      CHECK_EQ_I32(rc, PRISM_OK, "non-OOM iteration succeeds");
    }
    prism_menu_tree_destroy(&tree);
    CHECK_EQ_I32(prism_menu_tree_live_count(&tree), 0, "menu_tree live_count == 0 after destroy");
  }
  CHECK(oom_hits >= 4, "exercised at least 4 distinct OOM failure points during new-node insert");

  /* Phase B: Updating an existing node under OOM must preserve its prior state (no torn update) */
  uint8_t pkt2[512];
  size_t len2 = build_two_node_menu_update(pkt2, sizeof(pkt2), 2, 202, "Save As Long Title", "Cmd+Shift+S");
  CHECK(len2 > 0, "built menu pkt2");
  prism_menu_update_view_t view2;
  CHECK_EQ_I32(prism_decode_menu_update(pkt2, len2, &view2, &err_off), PRISM_OK, "decode menu pkt2");

  int32_t update_oom_hits = 0;
  for (int32_t fail_at = 0; fail_at < 6; fail_at++) {
    prism_menu_tree_t tree;
    prism_menu_tree_init(&tree, NULL);
    CHECK_EQ_I32(prism_menu_tree_apply_view(&tree, &view1), PRISM_OK, "seed tree with pkt1");
    CHECK_EQ_I32(prism_menu_tree_live_count(&tree), 2, "seeded live_count == 2");

    prism_menu_tree_debug_fail_next_alloc(fail_at);
    int32_t rc = prism_menu_tree_apply_view(&tree, &view2);
    prism_menu_tree_debug_fail_next_alloc(-1);

    if (rc == PRISM_ERR_OUT_OF_MEMORY) {
      update_oom_hits += 1;
      CHECK_EQ_I32(prism_menu_tree_live_count(&tree), 2, "live_count unchanged on update OOM");
      const prism_menu_node_t *n20 = prism_menu_tree_find(&tree, 20);
      CHECK(n20 != NULL, "existing node 20 still live");
      if (n20 != NULL) {
        /* Must be atomically either old (cmd=101, Save, Cmd+S) or new (cmd=202, Save As..., Cmd+Shift+S), never torn */
        int is_old = (n20->command_id == 101 &&
                      prism_menu_utf16_equals_ascii(n20->title_utf16, n20->title_utf16_len, "Save") &&
                      prism_menu_utf16_equals_ascii(n20->shortcut_text_utf16, n20->shortcut_text_utf16_len, "Cmd+S"));
        int is_new = (n20->command_id == 202 &&
                      prism_menu_utf16_equals_ascii(n20->title_utf16, n20->title_utf16_len, "Save As Long Title") &&
                      prism_menu_utf16_equals_ascii(n20->shortcut_text_utf16, n20->shortcut_text_utf16_len, "Cmd+Shift+S"));
        CHECK(is_old || is_new, "existing node 20 never torn between old and new state on OOM");
      }
    } else {
      CHECK_EQ_I32(rc, PRISM_OK, "non-OOM update iteration succeeds");
    }
    prism_menu_tree_destroy(&tree);
  }
  CHECK(update_oom_hits >= 2, "exercised at least 2 distinct OOM points during existing-node update");
}

static void prmi_write_u32_le(uint8_t *dst, uint32_t v) {
  dst[0] = (uint8_t)(v & 0xFFU);
  dst[1] = (uint8_t)((v >> 8) & 0xFFU);
  dst[2] = (uint8_t)((v >> 16) & 0xFFU);
  dst[3] = (uint8_t)((v >> 24) & 0xFFU);
}

static void prmi_write_i32_le(uint8_t *dst, int32_t v) {
  prmi_write_u32_le(dst, (uint32_t)v);
}

static void test_image_wire_prmi_decoder_and_adversarial(void) {
  printf("[test] image_wire_prmi_decoder_and_adversarial\n");
  CHECK_EQ_I32(prism_image_update_upserts_offset(0), 32, "upserts offset 0");
  CHECK_EQ_I32(prism_image_update_upserts_offset(1), 40, "upserts offset 1 (odd pad)");
  CHECK_EQ_I32(prism_image_update_upserts_offset(2), 40, "upserts offset 2");
  CHECK_EQ_I32(prism_image_upsert_record_aligned_bytes(0), 32, "record aligned 0");
  CHECK_EQ_I32(prism_image_upsert_record_aligned_bytes(1), 40, "record aligned 1");
  CHECK_EQ_I32(prism_image_upsert_record_aligned_bytes(8), 40, "record aligned 8");

  /* Build a valid PRMI packet: 1 removed ID (odd pad), 3 upserts (RGBA8 padded, Encoded, FilePath). */
  uint8_t pkt[256];
  memset(pkt, 0, sizeof(pkt));
  /* Header (32B) */
  prmi_write_u32_le(pkt + 0, PRISM_IMAGE_UPDATE_MAGIC);
  prmi_write_i32_le(pkt + 4, PRISM_PROTOCOL_VERSION);
  /* total_bytes filled after building records */
  prmi_write_i32_le(pkt + 12, 7); /* seq */
  prmi_write_i32_le(pkt + 16, PRISM_IMAGE_UPDATE_FLAG_FULL_RESET);
  prmi_write_i32_le(pkt + 20, 1); /* remove_count */
  prmi_write_i32_le(pkt + 24, 3); /* upsert_count */
  prmi_write_i32_le(pkt + 28, 0); /* reserved */
  /* removed_ids[0] = 55 + 4B zero pad */
  prmi_write_i32_le(pkt + 32, 55);
  prmi_write_i32_le(pkt + 36, 0);
  int32_t pos = 40;

  /* Record 0: RGBA8 2x2 stride=12 payload=20 (height-1)*12 + 8 = 20, aligned = 32+24 = 56 */
  prmi_write_i32_le(pkt + pos + 0, 101);
  prmi_write_i32_le(pkt + pos + 4, PRISM_IMAGE_SOURCE_RGBA8);
  prmi_write_i32_le(pkt + pos + 8, 2);
  prmi_write_i32_le(pkt + pos + 12, 2);
  prmi_write_i32_le(pkt + pos + 16, 12);
  prmi_write_i32_le(pkt + pos + 20, 20);
  memset(pkt + pos + 32, 0xCC, 20);
  pos += 56;

  /* Record 1: EncodedBytes len=5, aligned = 32+8 = 40 */
  prmi_write_i32_le(pkt + pos + 0, 102);
  prmi_write_i32_le(pkt + pos + 4, PRISM_IMAGE_SOURCE_ENCODED_BYTES);
  prmi_write_i32_le(pkt + pos + 20, 5);
  pkt[pos + 32] = 0x89U;
  pkt[pos + 33] = 0x50U;
  pkt[pos + 34] = 0x4EU;
  pkt[pos + 35] = 0x47U;
  pkt[pos + 36] = 0x0DU;
  pos += 40;

  /* Record 2: FilePath UTF-16 LE "a图" (2 units = 4 bytes), aligned = 32+8 = 40 */
  prmi_write_i32_le(pkt + pos + 0, 103);
  prmi_write_i32_le(pkt + pos + 4, PRISM_IMAGE_SOURCE_FILE_PATH);
  prmi_write_i32_le(pkt + pos + 20, 4);
  pkt[pos + 32] = 0x61U;
  pkt[pos + 33] = 0x00U;
  pkt[pos + 34] = 0xFEU; /* U+56FE '图' */
  pkt[pos + 35] = 0x56U;
  pos += 40;

  prmi_write_i32_le(pkt + 8, pos);

  prism_image_update_view_t view;
  int32_t err_off = -1;
  CHECK_EQ_I32(prism_decode_image_update(pkt, (size_t)pos, &view, &err_off), PRISM_OK,
               "valid PRMI decodes cleanly");
  CHECK_EQ_I32(view.seq, 7, "PRMI seq == 7");
  CHECK_EQ_I32(prism_image_update_is_full_reset(&view), 1, "PRMI full_reset == 1");
  CHECK_EQ_I32(view.remove_count, 1, "PRMI remove_count == 1");
  CHECK_EQ_I32(view.upsert_count, 3, "PRMI upsert_count == 3");
  CHECK_EQ_I32(prism_image_update_removed_id(&view, 0), 55, "PRMI removed_id[0] == 55");

  prism_image_upsert_cursor_t cur;
  prism_image_upsert_record_view_t rec;
  prism_image_upsert_cursor_init(&cur, &view);
  CHECK_EQ_I32(prism_image_upsert_next(&cur, &rec), 1, "yield rec 0");
  CHECK_EQ_I32(rec.image_id, 101, "rec 0 id");
  CHECK_EQ_I32(rec.source_kind, PRISM_IMAGE_SOURCE_RGBA8, "rec 0 RGBA8");
  CHECK_EQ_I32(rec.stride, 12, "rec 0 stride");
  CHECK_EQ_I32(rec.payload_len, 20, "rec 0 payload_len");
  CHECK_EQ_I32(prism_image_upsert_next(&cur, &rec), 1, "yield rec 1");
  CHECK_EQ_I32(rec.image_id, 102, "rec 1 id");
  CHECK_EQ_I32(rec.source_kind, PRISM_IMAGE_SOURCE_ENCODED_BYTES, "rec 1 EncodedBytes");
  CHECK_EQ_I32(rec.payload_len, 5, "rec 1 payload_len");
  CHECK_EQ_I32(prism_image_upsert_next(&cur, &rec), 1, "yield rec 2");
  CHECK_EQ_I32(rec.image_id, 103, "rec 2 id");
  CHECK_EQ_I32(rec.source_kind, PRISM_IMAGE_SOURCE_FILE_PATH, "rec 2 FilePath");
  CHECK_EQ_I32(rec.payload_len, 4, "rec 2 payload_len");
  CHECK_EQ_I32(prism_image_upsert_next(&cur, &rec), 0, "end of upsert stream");

  /* Adversarial mutations */
  uint8_t bad[256];
  CHECK_EQ_I32(prism_decode_image_update(pkt, 16, &view, &err_off), PRISM_ERR_TRUNCATED_HEADER, "truncated header");
  memcpy(bad, pkt, (size_t)pos);
  bad[0] ^= 0xFFU;
  CHECK_EQ_I32(prism_decode_image_update(bad, (size_t)pos, &view, &err_off), PRISM_ERR_INVALID_MAGIC, "bad magic");
  memcpy(bad, pkt, (size_t)pos);
  prmi_write_i32_le(bad + 4, 2);
  CHECK_EQ_I32(prism_decode_image_update(bad, (size_t)pos, &view, &err_off), PRISM_ERR_UNSUPPORTED_VERSION, "bad version");
  memcpy(bad, pkt, (size_t)pos);
  CHECK_EQ_I32(prism_decode_image_update(bad, (size_t)pos - 4U, &view, &err_off), PRISM_ERR_UNALIGNED_LENGTH, "unaligned len");
  memcpy(bad, pkt, (size_t)pos);
  prmi_write_i32_le(bad + 16, 2);
  CHECK_EQ_I32(prism_decode_image_update(bad, (size_t)pos, &view, &err_off), PRISM_ERR_INVALID_FLAGS, "invalid flags");
  memcpy(bad, pkt, (size_t)pos);
  prmi_write_i32_le(bad + 28, 1);
  CHECK_EQ_I32(prism_decode_image_update(bad, (size_t)pos, &view, &err_off), PRISM_ERR_NON_ZERO_PADDING, "non-zero header reserved");
  memcpy(bad, pkt, (size_t)pos);
  prmi_write_i32_le(bad + 36, 1);
  CHECK_EQ_I32(prism_decode_image_update(bad, (size_t)pos, &view, &err_off), PRISM_ERR_NON_ZERO_PADDING, "non-zero odd remove pad");
  memcpy(bad, pkt, (size_t)pos);
  prmi_write_i32_le(bad + 40, 55); /* overlap with removed_id 55 */
  CHECK_EQ_I32(prism_decode_image_update(bad, (size_t)pos, &view, &err_off), PRISM_ERR_INVALID_VALUE, "overlap removed & upsert");
  memcpy(bad, pkt, (size_t)pos);
  prmi_write_i32_le(bad + 44, 9); /* invalid source_kind */
  CHECK_EQ_I32(prism_decode_image_update(bad, (size_t)pos, &view, &err_off), PRISM_ERR_INVALID_ENUM_TAG, "invalid source tag");
  memcpy(bad, pkt, (size_t)pos);
  prmi_write_i32_le(bad + 40 + 16, 4); /* stride < width*4 */
  CHECK_EQ_I32(prism_decode_image_update(bad, (size_t)pos, &view, &err_off), PRISM_ERR_INVALID_VALUE, "RGBA8 stride < width*4");
  memcpy(bad, pkt, (size_t)pos);
  bad[40 + 32 + 20] = 0x01U; /* non-zero trailing pad byte */
  CHECK_EQ_I32(prism_decode_image_update(bad, (size_t)pos, &view, &err_off), PRISM_ERR_NON_ZERO_PADDING, "non-zero record pad");
  memcpy(bad, pkt, (size_t)pos);
  bad[40 + 56 + 40 + 34] = 0x00U;
  bad[40 + 56 + 40 + 35] = 0x00U; /* embedded UTF-16 NUL in file path */
  CHECK_EQ_I32(prism_decode_image_update(bad, (size_t)pos, &view, &err_off), PRISM_ERR_INVALID_VALUE, "embedded NUL in file path");
}

static void test_prmi_img_destroy_cb(void *ctx, int32_t image_id, void *native_obj) {
  (void)image_id;
  int32_t *counter = (int32_t *)ctx;
  if (counter != NULL) {
    *counter += 1;
  }
  free(native_obj);
}

static void test_prmi_free_text_cb(void *ctx, int32_t shaped_text_id, void *native_obj) {
  (void)ctx;
  (void)shaped_text_id;
  free(native_obj);
}

static void test_image_pool_upsert_atomic_and_register_dedup(void) {
  printf("[test] image_pool_upsert_atomic_and_register_dedup\n");
  int32_t destroyed_count = 0;
  prism_image_pool_t pool;
  CHECK_EQ_I32(prism_image_pool_init(&pool, 1, test_prmi_img_destroy_cb, &destroyed_count), PRISM_OK, "init pool");
  uint8_t px_a[4] = {10, 20, 30, 255};
  uint8_t px_b[16];
  memset(px_b, 0x77, sizeof(px_b));
  CHECK_EQ_I32(prism_image_pool_register_rgba8_with_id(&pool, 77, 1, 1, px_a, 4), PRISM_OK, "register 77");
  CHECK_EQ_I32(prism_image_pool_register_rgba8_with_id(&pool, 77, 1, 1, px_a, 4),
               PRISM_ERR_POOL_VIOLATION,
               "N-03: register_rgba8_with_id preserves duplicate PRISM_ERR_POOL_VIOLATION");
  void *nat1 = malloc(8);
  CHECK(nat1 != NULL, "alloc nat1");
  CHECK_EQ_I32(prism_image_pool_set_native(&pool, 77, nat1, 1), PRISM_OK, "set native 1");

  /* Invalid upsert leaves existing entry & native handle intact (strong atomicity). */
  CHECK_EQ_I32(prism_image_pool_upsert_rgba8_with_id(&pool, 77, 0, 1, px_b, 0), PRISM_ERR_INVALID_ARG, "invalid upsert width=0");
  CHECK_EQ_I32(destroyed_count, 0, "native handle untouched on failed upsert");
  const prism_image_view_t *v_old = prism_image_pool_get(&pool, 77);
  CHECK(v_old != NULL && v_old->width == 1 && v_old->rgba8_pixels[0] == 10 && v_old->native_handle == nat1,
        "old entry intact on failed upsert");

  /* Valid upsert atomically destroys old native handle and replaces pixels. */
  CHECK_EQ_I32(prism_image_pool_upsert_rgba8_with_id(&pool, 77, 2, 2, px_b, 8), PRISM_OK, "atomic upsert replace 77");
  CHECK_EQ_I32(destroyed_count, 1, "old native handle destroyed on upsert replace");
  CHECK_EQ_I32((int32_t)prism_image_pool_live_count(&pool), 1, "live count stays 1 on replace");
  const prism_image_view_t *v_new = prism_image_pool_get(&pool, 77);
  CHECK(v_new != NULL && v_new->width == 2 && v_new->height == 2 && v_new->rgba8_pixels[0] == 0x77 && v_new->native_handle == NULL,
        "new pixels installed and native cleared");

  /* Upsert on fresh ID inserts new entry. */
  CHECK_EQ_I32(prism_image_pool_upsert_rgba8_with_id(&pool, 88, 1, 1, px_a, 4), PRISM_OK, "upsert insert 88");
  CHECK_EQ_I32((int32_t)prism_image_pool_live_count(&pool), 2, "live count == 2");
  prism_image_pool_clear(&pool);
  CHECK_EQ_I32((int32_t)prism_image_pool_deinit(&pool), 0, "pool deinit leaked == 0");
}

typedef struct c11_prmi_probe_state {
  prism_text_pool_t text_pool;
  prism_image_pool_t image_pool;
  int32_t order_counter;
  int32_t last_image_order;
  int32_t last_commit_order;
  int32_t image_update_calls;
  int32_t last_seq;
  int32_t last_full_reset;
  int32_t last_remove_count;
  int32_t last_upsert_count;
  int32_t last_removed_ids[8];
  int32_t last_upsert_ids[8];
  int32_t last_upsert_kinds[8];
  int32_t last_frame_seq;
  int32_t last_frame_is_noop;
  int32_t reentrant_rc;
  int32_t test_reentrancy_once;
  uint64_t handle;
} c11_prmi_probe_state_t;

static int32_t prmi_probe_measure(
    void *user_data,
    uint64_t window_handle,
    const uint16_t *text_utf16,
    int32_t text_utf16_len,
    const uint16_t *font_family_utf16,
    int32_t font_family_utf16_len,
    const prism_text_measure_params_t *params,
    prism_text_measure_result_t *out_result) {
  (void)window_handle;
  (void)text_utf16;
  (void)font_family_utf16;
  (void)font_family_utf16_len;
  c11_prmi_probe_state_t *st = (c11_prmi_probe_state_t *)user_data;
  int32_t id = prism_text_pool_alloc(&st->text_pool, malloc(4));
  if (id < PRISM_SHAPED_TEXT_ID_MIN) {
    return id;
  }
  out_result->line_count = 1;
  out_result->shaped_text_id = id;
  out_result->width = (double)(text_utf16_len > 0 ? text_utf16_len : 1) * 7.0;
  out_result->height = (params != NULL && params->font_size > 0.0) ? params->font_size * 1.2 : 16.0;
  out_result->first_baseline = out_result->height * 0.8;
  out_result->last_baseline = out_result->first_baseline;
  return PRISM_OK;
}

static void prmi_probe_release(void *user_data, uint64_t window_handle, int32_t shaped_text_id) {
  (void)window_handle;
  c11_prmi_probe_state_t *st = (c11_prmi_probe_state_t *)user_data;
  (void)prism_text_pool_release_layout(&st->text_pool, shaped_text_id);
}

static void prmi_probe_on_image_update(
    void *user_data,
    uint64_t window_handle,
    const uint8_t *update_bytes,
    int32_t update_len) {
  c11_prmi_probe_state_t *st = (c11_prmi_probe_state_t *)user_data;
  st->order_counter += 1;
  st->last_image_order = st->order_counter;
  st->image_update_calls += 1;
  if (st->test_reentrancy_once) {
    st->test_reentrancy_once = 0;
    st->reentrant_rc = prism_bridge_window_render_frame(window_handle);
  }
  prism_image_update_view_t view;
  int32_t err_off = -1;
  int32_t rc = prism_decode_image_update(update_bytes, (size_t)update_len, &view, &err_off);
  CHECK_EQ_I32(rc, PRISM_OK, "on_image_update PRMI decodes cleanly");
  if (rc != PRISM_OK) {
    return;
  }
  st->last_seq = view.seq;
  st->last_full_reset = prism_image_update_is_full_reset(&view);
  st->last_remove_count = view.remove_count;
  st->last_upsert_count = view.upsert_count;
  if (st->last_full_reset) {
    prism_image_pool_clear(&st->image_pool);
  }
  for (int32_t i = 0; i < view.remove_count; i++) {
    int32_t rid = prism_image_update_removed_id(&view, i);
    if (i < 8) {
      st->last_removed_ids[i] = rid;
    }
    if (prism_image_pool_is_live(&st->image_pool, rid)) {
      CHECK_EQ_I32(prism_image_pool_release(&st->image_pool, rid), PRISM_OK, "pool release removed_id");
    }
  }
  prism_image_upsert_cursor_t cur;
  prism_image_upsert_record_view_t rec;
  prism_image_upsert_cursor_init(&cur, &view);
  int32_t idx = 0;
  while (prism_image_upsert_next(&cur, &rec) == 1) {
    if (idx < 8) {
      st->last_upsert_ids[idx] = rec.image_id;
      st->last_upsert_kinds[idx] = rec.source_kind;
    }
    idx += 1;
    if (rec.source_kind == PRISM_IMAGE_SOURCE_RGBA8) {
      CHECK_EQ_I32(
          prism_image_pool_upsert_rgba8_with_id(
              &st->image_pool, rec.image_id, rec.width, rec.height, rec.payload_bytes, rec.stride),
          PRISM_OK,
          "upsert RGBA8 into C11 pool");
    }
  }
}

static void prmi_probe_on_commit(
    void *user_data,
    uint64_t window_handle,
    const uint8_t *commit_bytes,
    int32_t commit_len) {
  (void)window_handle;
  c11_prmi_probe_state_t *st = (c11_prmi_probe_state_t *)user_data;
  st->order_counter += 1;
  st->last_commit_order = st->order_counter;
  prism_frame_commit_view_t cv;
  int32_t err_off = -1;
  CHECK_EQ_I32(prism_decode_frame_commit(commit_bytes, (size_t)commit_len, &cv, &err_off), PRISM_OK,
               "decode frame commit in prmi probe");
  st->last_frame_seq = cv.frame_seq;
  st->last_frame_is_noop = (cv.flags & PRISM_FRAME_FLAG_IS_NOOP) != 0 ? 1 : 0;
  CHECK_EQ_I32(prism_text_pool_apply_commit(&st->text_pool, &cv, NULL, NULL), PRISM_OK, "apply text pool commit");
}

static void test_image_prmi_roundtrip_order_scope_unmount_and_vsync_close(void) {
  printf("[test] image_prmi_roundtrip_order_scope_unmount_and_vsync_close\n");
  c11_prmi_probe_state_t st;
  memset(&st, 0, sizeof(st));
  CHECK_EQ_I32(prism_text_pool_init(&st.text_pool, 1, test_prmi_free_text_cb, NULL), PRISM_OK, "init text pool");
  CHECK_EQ_I32(prism_image_pool_init(&st.image_pool, 1, NULL, NULL), PRISM_OK, "init image pool");
  st.test_reentrancy_once = 1;

  prism_window_callbacks_t cbs;
  memset(&cbs, 0, sizeof(cbs));
  cbs.user_data = &st;
  cbs.measure_text = prmi_probe_measure;
  cbs.release_layout_text = prmi_probe_release;
  cbs.on_frame_commit = prmi_probe_on_commit;

  uint64_t handle = PRISM_INVALID_WINDOW_HANDLE;
  CHECK_EQ_I32(prism_bridge_window_create_image_probe(320.0, 200.0, 1.0, &cbs, &handle), PRISM_OK,
               "create image probe window");
  st.handle = handle;
  prism_window_image_callbacks_t imgcbs;
  memset(&imgcbs, 0, sizeof(imgcbs));
  imgcbs.user_data = &st;
  imgcbs.on_image_update = prmi_probe_on_image_update;
  CHECK_EQ_I32(prism_bridge_window_set_image_callbacks(handle, &imgcbs), PRISM_OK, "set image callbacks");

  /* Frame 0: PRMI arrives strictly BEFORE on_frame_commit with IDs 1001 & 2002. */
  CHECK_EQ_I32(prism_bridge_window_render_frame(handle), PRISM_OK, "render frame 0");
  CHECK_EQ_I32(prism_bridge_window_ack_frame(handle, st.last_frame_seq), PRISM_OK, "ack frame 0");
  CHECK(st.last_image_order > 0 && st.last_image_order < st.last_commit_order,
        "PRMI delivered strictly BEFORE on_frame_commit on Frame 0");
  CHECK_EQ_I32(st.reentrant_rc, PRISM_ERR_REENTRANCY, "reentrancy guard active inside on_image_update");
  CHECK_EQ_I32(st.last_upsert_count, 2, "Frame 0 upserts 1001 & 2002");
  CHECK_EQ_I32((int32_t)prism_image_pool_live_count(&st.image_pool), 2, "C11 pool has 2 live images");
  const prism_image_view_t *v1001 = prism_image_pool_get(&st.image_pool, 1001);
  CHECK(v1001 != NULL && v1001->width == 4 && v1001->height == 4 && v1001->rgba8_pixels[0] == 0xF0U &&
            v1001->rgba8_pixels[1] == 0x14U && v1001->rgba8_pixels[2] == 0x28U,
        "padded-stride RGBA8 1001 unpacked accurately");

  /* Register PNG, update to FilePath (with non-ASCII UTF-16), reject unsupported bytes. */
  static const uint8_t png_hdr[8] = {0x89U, 0x50U, 0x4EU, 0x47U, 0x0DU, 0x0AU, 0x1AU, 0x0AU};
  static const uint8_t bad_fmt[8] = {'N', 'O', 'T', 'A', 'N', 'I', 'M', 'G'};
  CHECK_EQ_I32(prism_bridge_window_register_image_encoded(handle, 3003, bad_fmt, sizeof(bad_fmt)),
               PRISM_ERR_INVALID_ARG,
               "reject unsupported encoded format");
  CHECK_EQ_I32(prism_bridge_window_register_image_encoded(handle, 3003, png_hdr, sizeof(png_hdr)), 3003,
               "register encoded PNG on 3003");
  CHECK_EQ_I32(prism_bridge_window_render_frame(handle), PRISM_OK, "render frame 1 (PNG)");
  CHECK_EQ_I32(prism_bridge_window_ack_frame(handle, st.last_frame_seq), PRISM_OK, "ack frame 1");
  CHECK_EQ_I32(st.last_frame_is_noop, 0, "N-01: image registration forces non-noop redraw");
  CHECK_EQ_I32(st.last_upsert_count, 1, "Frame 1 upserts 3003");
  CHECK_EQ_I32(st.last_upsert_ids[0], 3003, "upsert id == 3003");
  CHECK_EQ_I32(st.last_upsert_kinds[0], PRISM_IMAGE_SOURCE_ENCODED_BYTES, "upsert kind == EncodedBytes");

  uint16_t u16_path[6] = {'/', 't', 'm', 'p', 0x56FEU, 'p'};
  CHECK_EQ_I32(prism_bridge_window_update_image_file_utf16(handle, 3003, u16_path, 6), PRISM_OK,
               "update 3003 to non-ASCII FilePath");
  CHECK_EQ_I32(prism_bridge_window_render_frame(handle), PRISM_OK, "render frame 2 (FilePath)");
  CHECK_EQ_I32(prism_bridge_window_ack_frame(handle, st.last_frame_seq), PRISM_OK, "ack frame 2");
  CHECK_EQ_I32(st.last_frame_is_noop, 0, "N-01: file update forces non-noop redraw");
  CHECK_EQ_I32(st.last_upsert_kinds[0], PRISM_IMAGE_SOURCE_FILE_PATH, "upsert kind == FilePath");

  /* Click toggle button at (80, 104) to unmount dynamic OwnerScope -> removed_ids=[2002]. */
  prism_host_event_t ev_down = prism_event_pointer_down(1, 80.0, 104.0, PRISM_MOUSE_BUTTON_LEFT, 1, 0);
  prism_host_event_t ev_up = prism_event_pointer_up(1, 80.0, 104.0, PRISM_MOUSE_BUTTON_LEFT, 1, 0);
  CHECK_EQ_I32(prism_bridge_window_dispatch_event(handle, &ev_down), PRISM_OK, "click down toggle");
  CHECK_EQ_I32(prism_bridge_window_ack_frame(handle, st.last_frame_seq), PRISM_OK, "ack down");
  CHECK_EQ_I32(prism_bridge_window_dispatch_event(handle, &ev_up), PRISM_OK, "click up toggle");
  CHECK_EQ_I32(prism_bridge_window_ack_frame(handle, st.last_frame_seq), PRISM_OK, "ack up");
  CHECK_EQ_I32(st.last_remove_count, 1, "scope unmount emits 1 removed_id");
  CHECK_EQ_I32(st.last_removed_ids[0], 2002, "scope unmount removed_id == 2002");
  CHECK_EQ_I32(prism_image_pool_is_live(&st.image_pool, 2002), 0, "2002 removed from C11 pool");

  /* Explicit release of 3003 (absent from C11 RGBA8 pool) tests idempotent removal (N-03). */
  CHECK_EQ_I32(prism_bridge_window_release_image(handle, 3003), 1, "release 3003");
  CHECK_EQ_I32(prism_bridge_window_render_frame(handle), PRISM_OK, "render after release 3003");
  CHECK_EQ_I32(prism_bridge_window_ack_frame(handle, st.last_frame_seq), PRISM_OK, "ack release");
  CHECK_EQ_I32(st.last_remove_count, 1, "removed 3003 emitted");
  CHECK_EQ_I32(st.last_removed_ids[0], 3003, "removed_id == 3003");

  /* N-02: HostEvent::Close via dispatch_event_only emits PRMI full_reset BEFORE teardown commit! */
  prism_host_event_t ev_close = prism_event_close();
  int32_t prev_img_calls = st.image_update_calls;
  CHECK_EQ_I32(prism_bridge_window_dispatch_event_only(handle, &ev_close), PRISM_OK,
               "N-02: dispatch_event_only(Close)");
  CHECK_EQ_I32(st.image_update_calls, prev_img_calls + 1, "N-02: Close via dispatch_event_only emitted PRMI");
  CHECK_EQ_I32(st.last_full_reset, 1, "N-02: Close PRMI has full_reset == 1");
  CHECK(st.last_image_order < st.last_commit_order, "N-02: Close PRMI emitted before teardown commit");
  CHECK_EQ_I32((int32_t)prism_image_pool_live_count(&st.image_pool), 0, "C11 image pool empty after Close");

  prism_session_diagnostics_t diag;
  memset(&diag, 0, sizeof(diag));
  CHECK_EQ_I32(prism_bridge_window_get_diagnostics(handle, &diag), PRISM_OK, "post-close diag");
  CHECK_EQ_I32(diag.is_strictly_clean, 1, "window strictly clean after Close");
  CHECK_EQ_I32((int32_t)prism_image_pool_deinit(&st.image_pool), 0, "image pool leaked == 0");
  CHECK_EQ_I32((int32_t)prism_text_pool_deinit(&st.text_pool), 0, "text pool leaked == 0");

  /* Also verify workspace_app_root emits WORKSPACE_SHOWCASE_IMAGE_ID (1001) on Frame 0! */
  memset(&st, 0, sizeof(st));
  CHECK_EQ_I32(prism_text_pool_init(&st.text_pool, 1, test_prmi_free_text_cb, NULL), PRISM_OK, "init ws text pool");
  CHECK_EQ_I32(prism_image_pool_init(&st.image_pool, 1, NULL, NULL), PRISM_OK, "init ws image pool");
  uint64_t ws_h = PRISM_INVALID_WINDOW_HANDLE;
  CHECK_EQ_I32(prism_bridge_window_create(PRISM_APP_KIND_WORKSPACE, 1000.0, 600.0, 1.0, &cbs, &ws_h),
               PRISM_OK,
               "create workspace for PRMI check");
  CHECK_EQ_I32(prism_bridge_window_set_image_callbacks(ws_h, &imgcbs), PRISM_OK, "set ws image cbs");
  CHECK_EQ_I32(prism_bridge_window_render_frame(ws_h), PRISM_OK, "render ws frame 0");
  CHECK_EQ_I32(prism_bridge_window_ack_frame(ws_h, st.last_frame_seq), PRISM_OK, "ack ws frame 0");
  CHECK(prism_image_pool_is_live(&st.image_pool, 1001), "workspace_app_root auto-registered image 1001");
  CHECK_EQ_I32(prism_bridge_window_destroy(ws_h), PRISM_OK, "destroy ws");
  CHECK_EQ_I32((int32_t)prism_image_pool_live_count(&st.image_pool), 0, "ws image pool 0 after destroy");
  CHECK_EQ_I32((int32_t)prism_image_pool_deinit(&st.image_pool), 0, "ws image pool leaked == 0");
  CHECK_EQ_I32((int32_t)prism_text_pool_deinit(&st.text_pool), 0, "ws text pool leaked == 0");
}

typedef struct c11_m02_1_probe_state {
  prism_text_pool_t text_pool;
  uint64_t handle;
  int32_t last_frame_seq;
  int32_t saw_ext_v1;
  int32_t saw_ext_v2;
  int32_t saw_counter_0;
  int32_t saw_tooltip_500ms;
  int32_t saw_altgr_hit_1;
  int32_t saw_menu_hit_1;
  int32_t saw_shrink_btn;
  int32_t test_reentrancy_once;
  int32_t reentrant_cfg_rc;
  int32_t reentrant_probe_rc;
  int32_t reentrant_adv_rc;
  int32_t reentrant_timers_rc;
  int32_t reentrant_key_rc;
} c11_m02_1_probe_state_t;

static int c11_m02_1_utf16_eq_ascii(const uint16_t *u, int32_t len, const char *ascii) {
  size_t alen = strlen(ascii);
  if (len < 0 || (size_t)len != alen) {
    return 0;
  }
  for (size_t i = 0; i < alen; i++) {
    if (u[i] != (uint16_t)(unsigned char)ascii[i]) {
      return 0;
    }
  }
  return 1;
}

static int32_t m02_1_probe_measure(
    void *user_data,
    uint64_t window_handle,
    const uint16_t *text_utf16,
    int32_t text_utf16_len,
    const uint16_t *font_family_utf16,
    int32_t font_family_utf16_len,
    const prism_text_measure_params_t *params,
    prism_text_measure_result_t *out_result) {
  (void)window_handle;
  (void)font_family_utf16;
  (void)font_family_utf16_len;
  c11_m02_1_probe_state_t *st = (c11_m02_1_probe_state_t *)user_data;
  if (c11_m02_1_utf16_eq_ascii(text_utf16, text_utf16_len, "EXTERNAL_PROBE_V1")) {
    st->saw_ext_v1 = 1;
  } else if (c11_m02_1_utf16_eq_ascii(text_utf16, text_utf16_len, "EXTERNAL_PROBE_V2")) {
    st->saw_ext_v2 = 1;
  } else if (c11_m02_1_utf16_eq_ascii(text_utf16, text_utf16_len, "Count: 0")) {
    st->saw_counter_0 = 1;
  } else if (c11_m02_1_utf16_eq_ascii(text_utf16, text_utf16_len, "CLOCK_PROBE_TOOLTIP_500MS")) {
    st->saw_tooltip_500ms = 1;
  } else if (c11_m02_1_utf16_eq_ascii(text_utf16, text_utf16_len, "ALTGR_SHORTCUT_HITS=1 MENU_HITS=0")) {
    st->saw_altgr_hit_1 = 1;
  } else if (c11_m02_1_utf16_eq_ascii(text_utf16, text_utf16_len, "ALTGR_SHORTCUT_HITS=1 MENU_HITS=1")) {
    st->saw_menu_hit_1 = 1;
  } else if (c11_m02_1_utf16_eq_ascii(text_utf16, text_utf16_len, "Shrink Scroll Rows")) {
    st->saw_shrink_btn = 1;
  }
  int32_t *payload = (int32_t *)malloc(sizeof(int32_t));
  if (payload == NULL) {
    return PRISM_ERR_OUT_OF_MEMORY;
  }
  *payload = text_utf16_len;
  int32_t id = prism_text_pool_alloc(&st->text_pool, payload);
  if (id <= 0) {
    free(payload);
    return (id < 0) ? id : PRISM_ERR_INVALID_SHAPED_TEXT_ID;
  }
  double fs = (params->font_size > 0.0) ? params->font_size : 14.0;
  out_result->line_count = 1;
  out_result->shaped_text_id = id;
  out_result->width = (double)(text_utf16_len > 0 ? text_utf16_len : 1) * (fs * 0.6);
  out_result->height = fs * 1.4;
  out_result->first_baseline = fs;
  out_result->last_baseline = fs;
  return PRISM_OK;
}

static void m02_1_probe_release(void *user_data, uint64_t window_handle, int32_t shaped_text_id) {
  (void)window_handle;
  c11_m02_1_probe_state_t *st = (c11_m02_1_probe_state_t *)user_data;
  (void)prism_text_pool_release_layout(&st->text_pool, shaped_text_id);
}

static void m02_1_probe_on_commit(
    void *user_data,
    uint64_t window_handle,
    const uint8_t *commit_bytes,
    int32_t commit_len) {
  c11_m02_1_probe_state_t *st = (c11_m02_1_probe_state_t *)user_data;
  if (st->test_reentrancy_once) {
    st->test_reentrancy_once = 0;
    prism_initial_window_config_t tmp_cfg;
    memset(&tmp_cfg, 0, sizeof(tmp_cfg));
    st->reentrant_cfg_rc = prism_bridge_query_initial_window_config(&tmp_cfg);
    st->reentrant_probe_rc = prism_bridge_probe_configure_external_app(0);
    st->reentrant_adv_rc = prism_bridge_window_advance_clock(window_handle, 6000);
    st->reentrant_timers_rc = prism_bridge_window_has_active_timers(window_handle);
    st->reentrant_key_rc = prism_bridge_window_last_key_handled(window_handle);
  }
  prism_frame_commit_view_t cv;
  int32_t err_off = -1;
  CHECK_EQ_I32(prism_decode_frame_commit(commit_bytes, (size_t)commit_len, &cv, &err_off), PRISM_OK,
               "decode commit in m02_1 probe");
  st->last_frame_seq = cv.frame_seq;
  CHECK_EQ_I32(prism_text_pool_apply_commit(&st->text_pool, &cv, NULL, NULL), PRISM_OK,
               "apply text pool commit in m02_1 probe");
}

static void test_m02_1_external_root_and_initial_window_config(void) {
  printf("[test] m02_1_external_root_and_initial_window_config\n");
  CHECK_EQ_I32(prism_bridge_query_initial_window_config(NULL), PRISM_ERR_INVALID_ARG,
               "query_initial_window_config rejects NULL");
  CHECK_EQ_I32(prism_bridge_probe_configure_external_app(-1), PRISM_ERR_INVALID_ARG,
               "probe_configure_external_app rejects -1");
  CHECK_EQ_I32(prism_bridge_probe_configure_external_app(99), PRISM_ERR_INVALID_ARG,
               "probe_configure_external_app rejects 99");
  CHECK_EQ_I32(prism_bridge_probe_configure_external_app(0), PRISM_OK, "clear initial external fixture");

  prism_initial_window_config_t cfg;
  memset(&cfg, 0xA5, sizeof(cfg));
  CHECK_EQ_I32(prism_bridge_query_initial_window_config(&cfg), PRISM_OK, "query unconfigured window config");
  CHECK_EQ_I32(cfg.has_config, 0, "unconfigured has_config == 0");
  CHECK_EQ_I32(cfg.title_utf16_len, 0, "unconfigured title_utf16_len == 0");
  CHECK_EQ_I32(cfg.title_utf8_len, 0, "unconfigured title_utf8_len == 0");
  CHECK_EQ_I32((int32_t)(unsigned char)cfg.title_utf8[0], 0, "unconfigured title_utf8 NUL-terminated");

  /* Mode 1: register external v1 root + full onscreen dark WindowConfig with Unicode emoji title. */
  CHECK_EQ_I32(prism_bridge_probe_configure_external_app(1), PRISM_OK, "configure mode 1");
  memset(&cfg, 0, sizeof(cfg));
  CHECK_EQ_I32(prism_bridge_query_initial_window_config(&cfg), PRISM_OK, "query mode 1 config");
  CHECK_EQ_I32(cfg.has_config, 1, "mode 1 has_config == 1");
  CHECK_EQ_I32(cfg.platform_tag, PRISM_PLATFORM_WINDOWS, "mode 1 platform Windows");
  CHECK_EQ_I32(cfg.window_mode, PRISM_WINDOW_MODE_ONSCREEN, "mode 1 window_mode Onscreen");
  CHECK_EQ_I32(cfg.appearance, PRISM_WINDOW_APPEARANCE_DARK, "mode 1 appearance Dark");
  CHECK_EQ_I32(cfg.vsync_coalescing, 1, "mode 1 vsync_coalescing == 1");
  CHECK_EQ_I32(cfg.caret_blink_ms, 420, "mode 1 caret_blink_ms == 420");
  CHECK(cfg.width == 960.0 && cfg.height == 540.0 && cfg.scale_factor == 1.5, "mode 1 dimensions");
  CHECK(cfg.min_width == 400.0 && cfg.min_height == 300.0 &&
            cfg.max_width == 2560.0 && cfg.max_height == 1440.0,
        "mode 1 min/max constraints");
  /* "Prism External Probe " (21 ASCII units) + U+1F680 (surrogate pair 0xD83D, 0xDE80) = 23 UTF-16 units. */
  CHECK_EQ_I32(cfg.title_utf16_len, 23, "mode 1 title_utf16_len == 23");
  CHECK_EQ_I32((int32_t)cfg.title_utf16[21], 0xD83D, "mode 1 high surrogate");
  CHECK_EQ_I32((int32_t)cfg.title_utf16[22], 0xDE80, "mode 1 low surrogate");
  CHECK_EQ_I32(cfg.title_utf8_len, 25, "mode 1 title_utf8_len == 25");
  CHECK(strcmp(cfg.title_utf8, "Prism External Probe \xF0\x9F\x9A\x80") == 0,
        "mode 1 UTF-8 title matches exactly");

  /* Verify create_app, create(PRISM_APP_KIND_CUSTOM), create_app_with_platform mount v1,
     while built-in PRISM_APP_KIND_COUNTER stays completely isolated. */
  c11_m02_1_probe_state_t st_app, st_kind, st_plat, st_builtin;
  memset(&st_app, 0, sizeof(st_app));
  memset(&st_kind, 0, sizeof(st_kind));
  memset(&st_plat, 0, sizeof(st_plat));
  memset(&st_builtin, 0, sizeof(st_builtin));
  CHECK_EQ_I32(prism_text_pool_init(&st_app.text_pool, 1, test_prmi_free_text_cb, NULL), PRISM_OK, "init st_app");
  CHECK_EQ_I32(prism_text_pool_init(&st_kind.text_pool, 1, test_prmi_free_text_cb, NULL), PRISM_OK, "init st_kind");
  CHECK_EQ_I32(prism_text_pool_init(&st_plat.text_pool, 1, test_prmi_free_text_cb, NULL), PRISM_OK, "init st_plat");
  CHECK_EQ_I32(prism_text_pool_init(&st_builtin.text_pool, 1, test_prmi_free_text_cb, NULL), PRISM_OK, "init st_builtin");

  prism_window_callbacks_t cb_app = {&st_app, m02_1_probe_measure, m02_1_probe_release, m02_1_probe_on_commit};
  prism_window_callbacks_t cb_kind = {&st_kind, m02_1_probe_measure, m02_1_probe_release, m02_1_probe_on_commit};
  prism_window_callbacks_t cb_plat = {&st_plat, m02_1_probe_measure, m02_1_probe_release, m02_1_probe_on_commit};
  prism_window_callbacks_t cb_builtin = {&st_builtin, m02_1_probe_measure, m02_1_probe_release, m02_1_probe_on_commit};

  uint64_t h_app = PRISM_INVALID_WINDOW_HANDLE;
  uint64_t h_kind = PRISM_INVALID_WINDOW_HANDLE;
  uint64_t h_plat = PRISM_INVALID_WINDOW_HANDLE;
  uint64_t h_builtin = PRISM_INVALID_WINDOW_HANDLE;
  CHECK_EQ_I32(prism_bridge_window_create_app(320.0, 180.0, 1.0, &cb_app, &h_app), PRISM_OK, "create_app v1");
  CHECK_EQ_I32(prism_bridge_window_create(PRISM_APP_KIND_CUSTOM, 320.0, 180.0, 1.0, &cb_kind, &h_kind),
               PRISM_OK, "create CUSTOM v1");
  CHECK_EQ_I32(prism_bridge_window_create_app_with_platform(
                   320.0, 180.0, 1.0, PRISM_PLATFORM_WINDOWS, &cb_plat, &h_plat),
               PRISM_OK, "create_app_with_platform v1");
  CHECK_EQ_I32(prism_bridge_window_create(PRISM_APP_KIND_COUNTER, 320.0, 180.0, 1.0, &cb_builtin, &h_builtin),
               PRISM_OK, "create COUNTER builtin");

  CHECK_EQ_I32(prism_bridge_window_render_frame(h_app), PRISM_OK, "render h_app");
  CHECK_EQ_I32(prism_bridge_window_ack_frame(h_app, st_app.last_frame_seq), PRISM_OK, "ack h_app");
  CHECK_EQ_I32(prism_bridge_window_render_frame(h_kind), PRISM_OK, "render h_kind");
  CHECK_EQ_I32(prism_bridge_window_ack_frame(h_kind, st_kind.last_frame_seq), PRISM_OK, "ack h_kind");
  CHECK_EQ_I32(prism_bridge_window_render_frame(h_plat), PRISM_OK, "render h_plat");
  CHECK_EQ_I32(prism_bridge_window_ack_frame(h_plat, st_plat.last_frame_seq), PRISM_OK, "ack h_plat");
  CHECK_EQ_I32(prism_bridge_window_render_frame(h_builtin), PRISM_OK, "render h_builtin");
  CHECK_EQ_I32(prism_bridge_window_ack_frame(h_builtin, st_builtin.last_frame_seq), PRISM_OK, "ack h_builtin");

  CHECK_EQ_I32(st_app.saw_ext_v1, 1, "create_app mounted EXTERNAL_PROBE_V1");
  CHECK_EQ_I32(st_kind.saw_ext_v1, 1, "PRISM_APP_KIND_CUSTOM mounted EXTERNAL_PROBE_V1");
  CHECK_EQ_I32(st_plat.saw_ext_v1, 1, "create_app_with_platform mounted EXTERNAL_PROBE_V1");
  CHECK_EQ_I32(st_builtin.saw_counter_0, 1, "PRISM_APP_KIND_COUNTER mounted Count: 0");
  CHECK_EQ_I32(st_builtin.saw_ext_v1, 0, "PRISM_APP_KIND_COUNTER unaffected by custom root");

  CHECK_EQ_I32(prism_bridge_window_destroy(h_app), PRISM_OK, "destroy h_app");
  CHECK_EQ_I32(prism_bridge_window_destroy(h_kind), PRISM_OK, "destroy h_kind");
  CHECK_EQ_I32(prism_bridge_window_destroy(h_plat), PRISM_OK, "destroy h_plat");
  CHECK_EQ_I32(prism_bridge_window_destroy(h_builtin), PRISM_OK, "destroy h_builtin");
  CHECK_EQ_I32((int32_t)prism_text_pool_deinit(&st_app.text_pool), 0, "st_app leaked == 0");
  CHECK_EQ_I32((int32_t)prism_text_pool_deinit(&st_kind.text_pool), 0, "st_kind leaked == 0");
  CHECK_EQ_I32((int32_t)prism_text_pool_deinit(&st_plat.text_pool), 0, "st_plat leaked == 0");
  CHECK_EQ_I32((int32_t)prism_text_pool_deinit(&st_builtin.text_pool), 0, "st_builtin leaked == 0");

  /* Mode 2: override root to v2 + headless/light/empty-title WindowConfig. */
  CHECK_EQ_I32(prism_bridge_probe_configure_external_app(2), PRISM_OK, "configure mode 2");
  memset(&cfg, 0, sizeof(cfg));
  CHECK_EQ_I32(prism_bridge_query_initial_window_config(&cfg), PRISM_OK, "query mode 2 config");
  CHECK_EQ_I32(cfg.has_config, 1, "mode 2 has_config == 1");
  CHECK_EQ_I32(cfg.platform_tag, PRISM_PLATFORM_MACOS, "mode 2 platform MacOS");
  CHECK_EQ_I32(cfg.window_mode, PRISM_WINDOW_MODE_HEADLESS, "mode 2 window_mode Headless");
  CHECK_EQ_I32(cfg.appearance, PRISM_WINDOW_APPEARANCE_LIGHT, "mode 2 appearance Light");
  CHECK_EQ_I32(cfg.vsync_coalescing, 0, "mode 2 vsync_coalescing == 0");
  CHECK_EQ_I32(cfg.caret_blink_ms, 0, "mode 2 caret_blink_ms == 0");
  CHECK_EQ_I32(cfg.title_utf16_len, 0, "mode 2 empty title_utf16_len");
  CHECK_EQ_I32(cfg.title_utf8_len, 0, "mode 2 empty title_utf8_len");

  c11_m02_1_probe_state_t st_v2;
  memset(&st_v2, 0, sizeof(st_v2));
  CHECK_EQ_I32(prism_text_pool_init(&st_v2.text_pool, 1, test_prmi_free_text_cb, NULL), PRISM_OK, "init st_v2");
  prism_window_callbacks_t cb_v2 = {&st_v2, m02_1_probe_measure, m02_1_probe_release, m02_1_probe_on_commit};
  uint64_t h_v2 = PRISM_INVALID_WINDOW_HANDLE;
  CHECK_EQ_I32(prism_bridge_window_create_app(320.0, 180.0, 1.0, &cb_v2, &h_v2), PRISM_OK, "create_app v2");
  CHECK_EQ_I32(prism_bridge_window_render_frame(h_v2), PRISM_OK, "render h_v2");
  CHECK_EQ_I32(prism_bridge_window_ack_frame(h_v2, st_v2.last_frame_seq), PRISM_OK, "ack h_v2");
  CHECK_EQ_I32(st_v2.saw_ext_v2, 1, "override create_app mounted EXTERNAL_PROBE_V2");
  CHECK_EQ_I32(st_v2.saw_ext_v1, 0, "override did not mount v1");
  CHECK_EQ_I32(prism_bridge_window_destroy(h_v2), PRISM_OK, "destroy h_v2");
  CHECK_EQ_I32((int32_t)prism_text_pool_deinit(&st_v2.text_pool), 0, "st_v2 leaked == 0");

  /* Mode 3: root registered, initial window config cleared. */
  CHECK_EQ_I32(prism_bridge_probe_configure_external_app(3), PRISM_OK, "configure mode 3");
  memset(&cfg, 0, sizeof(cfg));
  CHECK_EQ_I32(prism_bridge_query_initial_window_config(&cfg), PRISM_OK, "query mode 3 config");
  CHECK_EQ_I32(cfg.has_config, 0, "mode 3 has_config == 0");

  /* Mode 0: clear both -> falls back cleanly to app_entry.mbt custom_app_root (workspace_app_root). */
  CHECK_EQ_I32(prism_bridge_probe_configure_external_app(0), PRISM_OK, "clear external fixture");
  memset(&cfg, 0, sizeof(cfg));
  CHECK_EQ_I32(prism_bridge_query_initial_window_config(&cfg), PRISM_OK, "query cleared config");
  CHECK_EQ_I32(cfg.has_config, 0, "cleared has_config == 0");

  c11_m02_1_probe_state_t st_fb;
  memset(&st_fb, 0, sizeof(st_fb));
  CHECK_EQ_I32(prism_text_pool_init(&st_fb.text_pool, 1, test_prmi_free_text_cb, NULL), PRISM_OK, "init st_fb");
  prism_window_callbacks_t cb_fb = {&st_fb, m02_1_probe_measure, m02_1_probe_release, m02_1_probe_on_commit};
  uint64_t h_fb = PRISM_INVALID_WINDOW_HANDLE;
  CHECK_EQ_I32(prism_bridge_window_create_app(1000.0, 600.0, 1.0, &cb_fb, &h_fb), PRISM_OK, "create_app fallback");
  CHECK_EQ_I32(prism_bridge_window_render_frame(h_fb), PRISM_OK, "render fallback");
  CHECK_EQ_I32(prism_bridge_window_ack_frame(h_fb, st_fb.last_frame_seq), PRISM_OK, "ack fallback");
  prism_workspace_snapshot_t ws_snap;
  memset(&ws_snap, 0, sizeof(ws_snap));
  CHECK_EQ_I32(prism_bridge_window_query_workspace_snapshot(h_fb, &ws_snap), PRISM_OK,
               "cleared custom root falls back to workspace_app_root");
  CHECK_EQ_I32(ws_snap.valid, 1, "fallback workspace snapshot valid");
  CHECK_EQ_I32(st_fb.saw_ext_v1, 0, "fallback did not mount v1");
  CHECK_EQ_I32(prism_bridge_window_destroy(h_fb), PRISM_OK, "destroy fallback");
  CHECK_EQ_I32((int32_t)prism_text_pool_deinit(&st_fb.text_pool), 0, "st_fb leaked == 0");
  CHECK_EQ_I32(prism_bridge_window_active_count(), 0, "m02_1 config active_count == 0");
  CHECK_EQ_I32(prism_bridge_runtime_is_clean(), 1, "m02_1 config runtime_clean == 1");
}

static void test_m02_1_clock_timers_and_last_key_handled_bridge(void) {
  printf("[test] m02_1_clock_timers_and_last_key_handled_bridge\n");
  c11_m02_1_probe_state_t st;
  memset(&st, 0, sizeof(st));
  CHECK_EQ_I32(prism_text_pool_init(&st.text_pool, 1, test_prmi_free_text_cb, NULL), PRISM_OK, "init clock pool");
  prism_window_callbacks_t cbs = {&st, m02_1_probe_measure, m02_1_probe_release, m02_1_probe_on_commit};

  uint64_t h = PRISM_INVALID_WINDOW_HANDLE;
  CHECK_EQ_I32(prism_bridge_window_create_clock_probe_with_platform(
                   360.0, 280.0, 1.0, PRISM_PLATFORM_WINDOWS, &cbs, &h),
               PRISM_OK, "create clock probe window");
  st.handle = h;
  CHECK_EQ_I32(prism_bridge_window_render_frame(h), PRISM_OK, "render clock probe frame 0");
  CHECK_EQ_I32(prism_bridge_window_ack_frame(h, st.last_frame_seq), PRISM_OK, "ack clock probe frame 0");

  /* Initial idle state: 0 timers, last_key_handled == 0. */
  CHECK_EQ_I32(prism_bridge_window_has_active_timers(h), 0, "initial has_active_timers == 0");
  CHECK_EQ_I32(prism_bridge_window_last_key_handled(h), 0, "initial last_key_handled == 0");
  CHECK_EQ_I32(prism_bridge_window_advance_clock(h, -1), PRISM_ERR_INVALID_ARG,
               "negative timestamp rejected with ERR_INVALID_ARG");

  /* REQ-04 rule 1: Sync monotonic clock to 5000ms BEFORE dispatching hover PointerMove. */
  CHECK_EQ_I32(prism_bridge_window_advance_clock(h, 5000), 0, "idle advance_clock(5000) == 0");
  CHECK_EQ_I32(prism_bridge_window_has_active_timers(h), 0, "still 0 active timers after idle sync");
  prism_host_event_t ev_hover = prism_event_pointer_move(0, 60.0, 30.0, 0);
  CHECK_EQ_I32(prism_bridge_window_dispatch_event(h, &ev_hover), PRISM_OK, "hover tooltip trigger");
  CHECK_EQ_I32(prism_bridge_window_ack_frame(h, st.last_frame_seq), PRISM_OK, "ack hover");
  CHECK_EQ_I32(prism_bridge_window_has_active_timers(h), 1, "500ms tooltip timer now active");
  CHECK_EQ_I32(st.saw_tooltip_500ms, 0, "tooltip NOT open immediately after hover");

  /* Step across 500ms wait: every advance_clock returns 0 (skipping render_frame_wire). */
  for (int64_t t = 5016; t < 5500; t += 16) {
    CHECK_EQ_I32(prism_bridge_window_advance_clock(h, t), 0, "wait tick advance_clock == 0");
    CHECK_EQ_I32(prism_bridge_window_has_active_timers(h), 1, "timer remains active before 5500");
  }
  CHECK_EQ_I32(prism_bridge_window_advance_clock(h, 5499), 0, "5499ms still waiting");
  CHECK_EQ_I32(prism_bridge_window_advance_clock(h, 4000), 0, "backward timestamp ignored monotonically");
  CHECK_EQ_I32(st.saw_tooltip_500ms, 0, "tooltip did NOT pop prematurely at 16ms..499ms");

  /* Exact 5500ms deadline triggers state change == 1 and converges active timers to 0. */
  CHECK_EQ_I32(prism_bridge_window_advance_clock(h, 5500), 1, "5500ms deadline returns 1");
  CHECK_EQ_I32(prism_bridge_window_has_active_timers(h), 0, "timers converged to 0 on tooltip open");
  CHECK_EQ_I32(prism_bridge_window_render_frame(h), PRISM_OK, "render tooltip open");
  CHECK_EQ_I32(prism_bridge_window_ack_frame(h, st.last_frame_seq), PRISM_OK, "ack tooltip open");
  CHECK_EQ_I32(st.saw_tooltip_500ms, 1, "CLOCK_PROBE_TOOLTIP_500MS rendered after 500ms");

  /* Leave trigger -> tooltip closes cleanly. */
  prism_host_event_t ev_leave = prism_event_pointer_move(0, 320.0, 20.0, 0);
  CHECK_EQ_I32(prism_bridge_window_dispatch_event(h, &ev_leave), PRISM_OK, "move off trigger");
  CHECK_EQ_I32(prism_bridge_window_ack_frame(h, st.last_frame_seq), PRISM_OK, "ack leave");
  CHECK_EQ_I32(prism_bridge_window_has_active_timers(h), 0, "0 active timers after leave");

  /* REQ-04 rule 3 + smooth scroll across C11: click "Grow Scroll Rows" at (80, 214)
     so ScrollView auto-syncs content_height (40px -> 320px inside 80px viewport),
     then wheel scroll and converge smooth_scroll via advance_clock. */
  prism_host_event_t btn_down = prism_event_pointer_down(1, 80.0, 214.0, PRISM_MOUSE_BUTTON_LEFT, 1, 0);
  prism_host_event_t btn_up = prism_event_pointer_up(1, 80.0, 214.0, PRISM_MOUSE_BUTTON_LEFT, 1, 0);
  CHECK_EQ_I32(prism_bridge_window_dispatch_event(h, &btn_down), PRISM_OK, "click grow rows down");
  CHECK_EQ_I32(prism_bridge_window_ack_frame(h, st.last_frame_seq), PRISM_OK, "ack grow down");
  CHECK_EQ_I32(prism_bridge_window_dispatch_event(h, &btn_up), PRISM_OK, "click grow rows up");
  CHECK_EQ_I32(prism_bridge_window_ack_frame(h, st.last_frame_seq), PRISM_OK, "ack grow up");
  CHECK_EQ_I32(st.saw_shrink_btn, 1, "Grow Scroll Rows button toggled");

  prism_host_event_t ev_wheel = prism_event_pointer_wheel(0, 80.0, 140.0, 0.0, 2.0, 0);
  CHECK_EQ_I32(prism_bridge_window_dispatch_event(h, &ev_wheel), PRISM_OK, "wheel smooth scroll");
  CHECK_EQ_I32(prism_bridge_window_ack_frame(h, st.last_frame_seq), PRISM_OK, "ack wheel");
  CHECK_EQ_I32(prism_bridge_window_has_active_timers(h), 1, "smooth_scroll animation active after auto-size sync");
  int32_t smooth_steps = 0;
  int64_t smooth_t = 5516;
  while (prism_bridge_window_has_active_timers(h) == 1 && smooth_steps < 64) {
    CHECK_EQ_I32(prism_bridge_window_advance_clock(h, smooth_t), 1, "smooth scroll step returns 1");
    smooth_t += 16;
    smooth_steps += 1;
  }
  CHECK(smooth_steps > 0 && smooth_steps < 64, "smooth scroll converged in bounded steps");
  CHECK_EQ_I32(prism_bridge_window_has_active_timers(h), 0, "smooth scroll timers converged to 0");

  /* REQ-04 rule 2 (last_key_handled across C11): FocusManager AltGr shortcut vs MenuBar vs unbound AltGr vs editor char. */
  const int32_t altgr_mods = PRISM_MODIFIER_CTRL | PRISM_MODIFIER_ALT;
  prism_host_event_t ev_altgr_k = prism_event_key(PRISM_KEY_KIND_DOWN, PRISM_KEY_CODE_CHAR, 'k', altgr_mods, NULL, 0);
  CHECK_EQ_I32(prism_bridge_window_dispatch_event(h, &ev_altgr_k), PRISM_OK, "dispatch Ctrl+Alt+k");
  CHECK_EQ_I32(prism_bridge_window_ack_frame(h, st.last_frame_seq), PRISM_OK, "ack Ctrl+Alt+k");
  CHECK_EQ_I32(prism_bridge_window_last_key_handled(h), 1, "Ctrl+Alt+k consumed -> last_key_handled == 1");
  CHECK_EQ_I32(st.saw_altgr_hit_1, 1, "ALTGR_SHORTCUT_HITS=1 rendered");

  /* Non-key event resets last_key_handled to 0. */
  CHECK_EQ_I32(prism_bridge_window_dispatch_event(h, &ev_leave), PRISM_OK, "non-key event resets last_key_handled");
  CHECK_EQ_I32(prism_bridge_window_ack_frame(h, st.last_frame_seq), PRISM_OK, "ack non-key");
  CHECK_EQ_I32(prism_bridge_window_last_key_handled(h), 0, "last_key_handled reset to 0 after non-key event");

  /* MenuBar shortcut via VSync coalescing path (`dispatch_event_only`) sets last_key_handled == 1. */
  prism_host_event_t ev_menu_m = prism_event_key(
      PRISM_KEY_KIND_DOWN, PRISM_KEY_CODE_CHAR, 'm', PRISM_MODIFIER_CTRL | PRISM_MODIFIER_SHIFT, NULL, 0);
  CHECK_EQ_I32(prism_bridge_window_dispatch_event_only(h, &ev_menu_m), PRISM_OK, "dispatch_event_only Ctrl+Shift+m");
  CHECK_EQ_I32(prism_bridge_window_last_key_handled(h), 1, "MenuBar shortcut -> last_key_handled == 1");
  CHECK_EQ_I32(prism_bridge_window_render_frame(h), PRISM_OK, "render after menu shortcut");
  CHECK_EQ_I32(prism_bridge_window_ack_frame(h, st.last_frame_seq), PRISM_OK, "ack menu shortcut render");
  CHECK_EQ_I32(prism_bridge_window_last_key_handled(h), 1, "render_frame preserves last_key_handled == 1");
  CHECK_EQ_I32(st.saw_menu_hit_1, 1, "MENU_HITS=1 rendered");

  /* Unbound AltGr WM_KEYDOWN (Ctrl+Alt+q, empty text) -> last_key_handled == 0. */
  prism_host_event_t ev_altgr_q = prism_event_key(PRISM_KEY_KIND_DOWN, PRISM_KEY_CODE_CHAR, 'q', altgr_mods, NULL, 0);
  CHECK_EQ_I32(prism_bridge_window_dispatch_event(h, &ev_altgr_q), PRISM_OK, "dispatch unbound Ctrl+Alt+q");
  CHECK_EQ_I32(prism_bridge_window_ack_frame(h, st.last_frame_seq), PRISM_OK, "ack unbound Ctrl+Alt+q");
  CHECK_EQ_I32(prism_bridge_window_last_key_handled(h), 0, "unbound AltGr keydown -> last_key_handled == 0");

  /* Focus editor at (80, 80) and send printable '@' char -> last_key_handled == 1. */
  prism_host_event_t ed_down = prism_event_pointer_down(1, 80.0, 80.0, PRISM_MOUSE_BUTTON_LEFT, 1, 0);
  prism_host_event_t ed_up = prism_event_pointer_up(1, 80.0, 80.0, PRISM_MOUSE_BUTTON_LEFT, 1, 0);
  CHECK_EQ_I32(prism_bridge_window_dispatch_event(h, &ed_down), PRISM_OK, "focus editor down");
  CHECK_EQ_I32(prism_bridge_window_ack_frame(h, st.last_frame_seq), PRISM_OK, "ack focus down");
  CHECK_EQ_I32(prism_bridge_window_dispatch_event(h, &ed_up), PRISM_OK, "focus editor up");
  CHECK_EQ_I32(prism_bridge_window_ack_frame(h, st.last_frame_seq), PRISM_OK, "ack focus up");
  uint16_t at_u16 = (uint16_t)'@';
  prism_host_event_t ev_at = prism_event_key(PRISM_KEY_KIND_DOWN, PRISM_KEY_CODE_CHAR, '@', 0, &at_u16, 1);
  CHECK_EQ_I32(prism_bridge_window_dispatch_event(h, &ev_at), PRISM_OK, "dispatch printable @");
  CHECK_EQ_I32(prism_bridge_window_ack_frame(h, st.last_frame_seq), PRISM_OK, "ack @");
  CHECK_EQ_I32(prism_bridge_window_last_key_handled(h), 1, "focused editor consumed @ -> last_key_handled == 1");

  /* Unbound F9 -> last_key_handled == 0. */
  prism_host_event_t ev_f9 = prism_event_key(PRISM_KEY_KIND_DOWN, PRISM_KEY_CODE_F, 9, 0, NULL, 0);
  CHECK_EQ_I32(prism_bridge_window_dispatch_event(h, &ev_f9), PRISM_OK, "dispatch unbound F9");
  CHECK_EQ_I32(prism_bridge_window_ack_frame(h, st.last_frame_seq), PRISM_OK, "ack F9");
  CHECK_EQ_I32(prism_bridge_window_last_key_handled(h), 0, "unbound F9 -> last_key_handled == 0");

  /* Reentrancy protection: all new C-ABI exports reject calls inside on_frame_commit. */
  st.test_reentrancy_once = 1;
  CHECK_EQ_I32(prism_bridge_window_render_frame(h), PRISM_OK, "render for reentrancy check");
  CHECK_EQ_I32(prism_bridge_window_ack_frame(h, st.last_frame_seq), PRISM_OK, "ack reentrancy frame");
  CHECK_EQ_I32(st.reentrant_cfg_rc, PRISM_ERR_REENTRANCY, "reentrant query_initial_window_config rejected");
  CHECK_EQ_I32(st.reentrant_probe_rc, PRISM_ERR_REENTRANCY, "reentrant probe_configure_external_app rejected");
  CHECK_EQ_I32(st.reentrant_adv_rc, PRISM_ERR_REENTRANCY, "reentrant advance_clock rejected");
  CHECK_EQ_I32(st.reentrant_timers_rc, PRISM_ERR_REENTRANCY, "reentrant has_active_timers rejected");
  CHECK_EQ_I32(st.reentrant_key_rc, PRISM_ERR_REENTRANCY, "reentrant last_key_handled rejected");

  /* Destroy window and verify stale/invalid handles return PRISM_ERR_STALE_WINDOW and increment stale_handle_rejects. */
  CHECK_EQ_I32(prism_bridge_window_destroy(h), PRISM_OK, "destroy clock probe window");
  prism_window_router_stats_t rs_before = prism_bridge_window_get_router_stats();
  CHECK_EQ_I32(prism_bridge_window_advance_clock(h, 7000), PRISM_ERR_STALE_WINDOW, "stale advance_clock");
  CHECK_EQ_I32(prism_bridge_window_has_active_timers(h), PRISM_ERR_STALE_WINDOW, "stale has_active_timers");
  CHECK_EQ_I32(prism_bridge_window_last_key_handled(h), PRISM_ERR_STALE_WINDOW, "stale last_key_handled");
  CHECK_EQ_I32(prism_bridge_window_advance_clock(PRISM_INVALID_WINDOW_HANDLE, 0), PRISM_ERR_STALE_WINDOW,
               "invalid handle advance_clock");
  CHECK_EQ_I32(prism_bridge_window_has_active_timers(PRISM_INVALID_WINDOW_HANDLE), PRISM_ERR_STALE_WINDOW,
               "invalid handle has_active_timers");
  CHECK_EQ_I32(prism_bridge_window_last_key_handled(PRISM_INVALID_WINDOW_HANDLE), PRISM_ERR_STALE_WINDOW,
               "invalid handle last_key_handled");
  prism_window_router_stats_t rs_after = prism_bridge_window_get_router_stats();
  CHECK(rs_after.stale_handle_rejects == rs_before.stale_handle_rejects + 6,
        "all 6 stale/invalid clock+timer+key calls incremented stale_handle_rejects");

  CHECK_EQ_I32((int32_t)prism_text_pool_deinit(&st.text_pool), 0, "clock probe text pool leaked == 0");
  CHECK_EQ_I32(prism_bridge_window_active_count(), 0, "clock probe active_count == 0");
  CHECK_EQ_I32(prism_bridge_runtime_is_clean(), 1, "clock probe runtime_clean == 1");
}

/* ---- M-01.1: ExternalFocusChanged wire codec + Dual-plane overlay state machine & 200-round stress ---- */

extern int32_t prism_window_render_frame(uint64_t window_handle);
extern int32_t prism_window_set_split_overlay_plane(uint64_t window_handle, int32_t enabled);
extern int32_t prism_window_ack_overlay_frame(uint64_t window_handle, int32_t frame_seq);
extern int32_t prism_window_reject_overlay_frame(uint64_t window_handle, int32_t frame_seq);
extern int32_t prism_window_hit_test_overlay(uint64_t window_handle, double logical_x, double logical_y);

static void test_m01_external_focus_changed_wire_and_editor_blur(void) {
  /* 1. Positive wire roundtrip for ExternalFocusChanged (tag 29, fixed 56B). */
  prism_host_event_t ev_gain = prism_event_external_focus_changed(7, 1);
  prism_host_event_t ev_loss = prism_event_external_focus_changed(0, 0);
  size_t need = 0;
  CHECK_EQ_I32(prism_host_event_encoded_size(&ev_gain, &need), PRISM_OK, "ext focus size ok");
  CHECK_EQ_I32((int32_t)need, PRISM_HOST_EVENT_BYTES, "ext focus size == 56");

  uint8_t buf_gain[PRISM_HOST_EVENT_BYTES];
  uint8_t buf_loss[PRISM_HOST_EVENT_BYTES];
  CHECK_EQ_I32(prism_encode_host_event(&ev_gain, buf_gain), PRISM_OK, "encode ext focus gain");
  CHECK_EQ_I32(prism_encode_host_event(&ev_loss, buf_loss), PRISM_OK, "encode ext focus loss");

  prism_host_event_t dec;
  int32_t err_off = -1;
  CHECK_EQ_I32(
      prism_decode_host_event(buf_gain, sizeof(buf_gain), &dec, &err_off),
      PRISM_OK,
      "decode ext focus gain");
  CHECK_EQ_I32(dec.tag, PRISM_EVENT_TAG_EXTERNAL_FOCUS_CHANGED, "dec ext focus tag");
  CHECK_EQ_I32(dec.pointer_id, 7, "dec ext focus slot_id == 7");
  CHECK_EQ_I32(dec.button, 1, "dec ext focus focused == 1");

  CHECK_EQ_I32(
      prism_decode_host_event(buf_loss, sizeof(buf_loss), &dec, &err_off),
      PRISM_OK,
      "decode ext focus loss");
  CHECK_EQ_I32(dec.pointer_id, 0, "dec ext focus slot_id == 0");
  CHECK_EQ_I32(dec.button, 0, "dec ext focus focused == 0");

  /* 2. Adversarial encode/decode rejections (negative slot_id, invalid focused tag, padding, length). */
  prism_host_event_t bad_slot = ev_gain;
  bad_slot.pointer_id = -1;
  CHECK_EQ_I32(prism_encode_host_event(&bad_slot, buf_loss), PRISM_ERR_INVALID_VALUE, "encode negative slot_id");
  prism_host_event_t bad_foc = ev_gain;
  bad_foc.button = 2;
  CHECK_EQ_I32(prism_encode_host_event(&bad_foc, buf_loss), PRISM_ERR_INVALID_VALUE, "encode focused=2 rejected");

  uint8_t mut_buf[PRISM_HOST_EVENT_BYTES];
  memcpy(mut_buf, buf_gain, sizeof(mut_buf));
  mut_buf[16] = 0xFFU; mut_buf[17] = 0xFFU; mut_buf[18] = 0xFFU; mut_buf[19] = 0xFFU;
  CHECK_EQ_I32(prism_decode_host_event(mut_buf, sizeof(mut_buf), &dec, &err_off), PRISM_ERR_INVALID_VALUE, "decode neg slot_id");
  CHECK_EQ_I32(err_off, 16, "decode neg slot_id offset == 16");

  memcpy(mut_buf, buf_gain, sizeof(mut_buf));
  mut_buf[20] = 2U;
  CHECK_EQ_I32(prism_decode_host_event(mut_buf, sizeof(mut_buf), &dec, &err_off), PRISM_ERR_INVALID_VALUE, "decode focused=2");
  CHECK_EQ_I32(err_off, 20, "decode focused=2 offset == 20");

  const int32_t pad_offsets[5] = {24, 28, 32, 40, 48};
  for (int i = 0; i < 5; i++) {
    memcpy(mut_buf, buf_gain, sizeof(mut_buf));
    mut_buf[pad_offsets[i]] = 1U;
    CHECK_EQ_I32(prism_decode_host_event(mut_buf, sizeof(mut_buf), &dec, &err_off), PRISM_ERR_NON_ZERO_PADDING, "decode ext focus non-zero pad");
    CHECK_EQ_I32(err_off, pad_offsets[i], "decode ext focus pad offset");
  }

  /* 3. End-to-end Workspace editor blur + IME cancel + caret blink stop via ExternalFocusChanged. */
  mw_win_ctx_t ws;
  mw_win_ctx_init(&ws, 1);
  prism_window_callbacks_t cbs = mw_make_callbacks(&ws);
  uint64_t wh = PRISM_INVALID_WINDOW_HANDLE;
  CHECK_EQ_I32(
      prism_bridge_window_create(PRISM_APP_KIND_WORKSPACE, 960.0, 640.0, 1.0, &cbs, &wh),
      PRISM_OK,
      "create workspace for ext focus test");
  ws.expected_handle = wh;
  prism_window_interaction_callbacks_t icbs = mw_make_interaction_callbacks(&ws);
  CHECK_EQ_I32(prism_bridge_window_set_interaction_callbacks(wh, &icbs), PRISM_OK, "attach icbs");
  CHECK_EQ_I32(prism_bridge_window_render_frame(wh), PRISM_OK, "render frame 0");
  CHECK_EQ_I32(mw_commit_and_ack(wh, &ws, NULL), PRISM_OK, "ack frame 0");

  prism_host_event_t ev_focus_ed = prism_event_workspace_action(PRISM_WORKSPACE_ACTION_FOCUS_EDITOR, 0, 0);
  CHECK_EQ_I32(prism_bridge_window_dispatch_event(wh, &ev_focus_ed), PRISM_OK, "focus workspace editor");
  CHECK_EQ_I32(mw_commit_and_ack(wh, &ws, NULL), PRISM_OK, "ack focus editor");

  prism_workspace_snapshot_t snap_before;
  CHECK_EQ_I32(prism_bridge_window_query_workspace_snapshot(wh, &snap_before), PRISM_OK, "snap before IME");
  int32_t base_text_len = snap_before.editor_text_utf16_len;

  const uint16_t marked_u16[] = {'n', 'i', 'h', 'a', 'o'};
  prism_host_event_t ev_ime = prism_event_ime_set_marked_text(marked_u16, 5, 5, 0, PRISM_IME_NO_REPLACEMENT, 0);
  CHECK_EQ_I32(prism_bridge_window_dispatch_event(wh, &ev_ime), PRISM_OK, "set marked text");
  CHECK_EQ_I32(mw_commit_and_ack(wh, &ws, NULL), PRISM_OK, "ack marked text");

  prism_interaction_state_t ist1;
  CHECK_EQ_I32(prism_bridge_window_query_interaction_state(wh, &ist1), PRISM_OK, "ist with IME");
  CHECK_EQ_I32(ist1.has_focused_editor, 1, "editor focused before ext focus");
  CHECK_EQ_I32(ist1.has_marked_text, 1, "IME marked active before ext focus");

  /* focused=0 does NOT blur Prism editor. */
  CHECK_EQ_I32(prism_bridge_window_dispatch_event(wh, &ev_loss), PRISM_OK, "dispatch ext focus loss");
  CHECK_EQ_I32(mw_commit_and_ack(wh, &ws, NULL), PRISM_OK, "ack ext focus loss");
  prism_interaction_state_t ist_loss;
  CHECK_EQ_I32(prism_bridge_window_query_interaction_state(wh, &ist_loss), PRISM_OK, "ist after ext focus loss");
  CHECK_EQ_I32(ist_loss.has_focused_editor, 1, "focused=0 preserves editor focus");
  CHECK_EQ_I32(ist_loss.has_marked_text, 1, "focused=0 preserves marked text");

  /* focused=1 cleanly blurs editor, cancels uncommitted IME, and hides caret. */
  CHECK_EQ_I32(prism_bridge_window_dispatch_event(wh, &ev_gain), PRISM_OK, "dispatch ext focus gain");
  CHECK_EQ_I32(mw_commit_and_ack(wh, &ws, NULL), PRISM_OK, "ack ext focus gain");
  prism_interaction_state_t ist2;
  CHECK_EQ_I32(prism_bridge_window_query_interaction_state(wh, &ist2), PRISM_OK, "ist after ext focus gain");
  CHECK_EQ_I32(ist2.focused_key_utf16_len, 0, "FocusManager cleared");
  CHECK_EQ_I32(ist2.has_focused_editor, 0, "editor blurred");
  CHECK_EQ_I32(ist2.has_marked_text, 0, "IME marked cancelled");

  prism_workspace_snapshot_t snap_after;
  CHECK_EQ_I32(prism_bridge_window_query_workspace_snapshot(wh, &snap_after), PRISM_OK, "snap after ext focus");
  CHECK_EQ_I32(snap_after.editor_caret_visible, 0, "caret hidden after ext focus");
  CHECK_EQ_I32(snap_after.editor_text_utf16_len, base_text_len, "uncommitted IME cancelled, NOT committed");

  /* CaretBlinkTick must be strict noop while blurred. */
  prism_host_event_t ev_blink = prism_event_caret_blink_tick();
  CHECK_EQ_I32(prism_bridge_window_dispatch_event(wh, &ev_blink), PRISM_OK, "blink tick after blur");
  CHECK((ws.last_flags & PRISM_FRAME_FLAG_IS_NOOP) != 0, "blink tick after blur is noop");
  CHECK_EQ_I32(mw_commit_and_ack(wh, &ws, NULL), PRISM_OK, "ack blink tick");

  CHECK_EQ_I32(prism_bridge_window_destroy(wh), PRISM_OK, "destroy ext focus window");
  CHECK_EQ_I32(prism_text_pool_commit_candidate_sync(&ws.pool, &ws.staged, NULL, NULL, NULL), PRISM_OK, "apply teardown commit");
  ws.has_staged = 0;
  prism_session_diagnostics_t diag;
  CHECK_EQ_I32(prism_bridge_window_get_diagnostics(wh, &diag), PRISM_OK, "ext focus diag");
  CHECK_EQ_I32(diag.is_strictly_clean, 1, "ext focus window strictly clean");
  CHECK_EQ_I32(ws.native_objects_live, 0, "ext focus native text live == 0");
  mw_win_ctx_deinit(&ws);
}

typedef struct dual_plane_ov_ctx {
  mw_win_ctx_t *base;
  int32_t overlay_commit_calls;
  int32_t decode_errors;
  int32_t has_staged;
  prism_staged_candidate_t staged;
  uint8_t *last_commit_copy;
  size_t last_commit_len;
  int32_t last_frame_seq;
  int32_t last_flags;
  int32_t last_acq_count;
  int32_t last_ret_count;
  int32_t last_op_count;
  int32_t last_drawn_text_count;
  int32_t inject_reentrancy_once;
  int32_t reentrant_set_split_rc;
  int32_t reentrant_ack_ov_rc;
  int32_t reentrant_rej_ov_rc;
  int32_t reentrant_hit_rc;
} dual_plane_ov_ctx_t;

static void dual_plane_ov_ctx_init(dual_plane_ov_ctx_t *ov, mw_win_ctx_t *base) {
  memset(ov, 0, sizeof(*ov));
  ov->base = base;
}

static void dual_plane_ov_ctx_deinit(dual_plane_ov_ctx_t *ov) {
  if (ov->has_staged) {
    (void)prism_text_pool_cancel_candidate(&ov->base->pool, &ov->staged);
    ov->has_staged = 0;
  }
  free(ov->last_commit_copy);
  ov->last_commit_copy = NULL;
  ov->last_commit_len = 0;
}

static void dual_plane_on_overlay_commit(
    void *user_data,
    uint64_t window_handle,
    const uint8_t *commit_bytes,
    int32_t commit_len) {
  dual_plane_ov_ctx_t *ov = (dual_plane_ov_ctx_t *)user_data;
  ov->overlay_commit_calls += 1;

  if (ov->inject_reentrancy_once) {
    ov->inject_reentrancy_once = 0;
    ov->reentrant_set_split_rc = prism_window_set_split_overlay_plane(window_handle, 0);
    ov->reentrant_ack_ov_rc = prism_window_ack_overlay_frame(window_handle, 0);
    ov->reentrant_rej_ov_rc = prism_window_reject_overlay_frame(window_handle, 0);
    ov->reentrant_hit_rc = prism_window_hit_test_overlay(window_handle, 10.0, 10.0);
  }

  if (ov->has_staged) {
    (void)prism_text_pool_cancel_candidate(&ov->base->pool, &ov->staged);
    ov->has_staged = 0;
  }
  free(ov->last_commit_copy);
  ov->last_commit_copy = NULL;
  ov->last_commit_len = 0;
  if (commit_len <= 0 || commit_bytes == NULL) {
    ov->decode_errors += 1;
    return;
  }
  ov->last_commit_copy = (uint8_t *)malloc((size_t)commit_len);
  if (ov->last_commit_copy == NULL) {
    ov->decode_errors += 1;
    return;
  }
  memcpy(ov->last_commit_copy, commit_bytes, (size_t)commit_len);
  ov->last_commit_len = (size_t)commit_len;

  prism_frame_commit_view_t view;
  int32_t err_off = -1;
  if (prism_decode_frame_commit(ov->last_commit_copy, ov->last_commit_len, &view, &err_off) != PRISM_OK) {
    ov->decode_errors += 1;
    return;
  }
  ov->last_frame_seq = view.frame_seq;
  ov->last_flags = view.flags;
  ov->last_acq_count = view.scene_acquired_count;
  ov->last_ret_count = view.scene_retired_count;
  ov->last_op_count = view.command_count;
  ov->last_drawn_text_count = 0;
  if (!prism_frame_commit_is_noop(&view) && prism_frame_commit_has_ops(&view)) {
    prism_locus_op_cursor_t cur;
    prism_locus_op_cursor_init(&cur, &view);
    prism_locus_op_t op;
    while (prism_locus_next_op(&cur, &op) == 1) {
      if (op.opcode == PRISM_LOCUS_OP_DRAW_TEXT_RUN && op.shaped_text_id > 0) {
        ov->last_drawn_text_count += 1;
      }
    }
  }
  if (prism_text_pool_stage_candidate(&ov->base->pool, &view, &ov->staged) != PRISM_OK) {
    ov->decode_errors += 1;
    return;
  }
  ov->has_staged = 1;
}

static int32_t dual_plane_commit_and_ack(
    uint64_t wh,
    mw_win_ctx_t *base,
    dual_plane_ov_ctx_t *ov,
    int32_t ack_base_first) {
  if (!base->has_staged || !ov->has_staged) {
    return PRISM_ERR_NO_PENDING_COMMIT;
  }
  /* Shared text pool atomic order (D-03): commit overlay first (acquired=[], retired=[]), then base! */
  int32_t ov_rc = prism_text_pool_commit_candidate_sync(&base->pool, &ov->staged, NULL, NULL, NULL);
  ov->has_staged = 0;
  if (ov_rc != PRISM_OK) {
    return ov_rc;
  }
  int32_t base_rc = prism_text_pool_commit_candidate_sync(&base->pool, &base->staged, NULL, NULL, NULL);
  base->has_staged = 0;
  if (base_rc != PRISM_OK) {
    return base_rc;
  }
  if (ack_base_first) {
    int32_t r1 = prism_bridge_window_ack_frame(wh, base->last_frame_seq);
    if (r1 != PRISM_OK) return r1;
    return prism_bridge_window_ack_overlay_frame(wh, ov->last_frame_seq);
  }
  int32_t r1 = prism_bridge_window_ack_overlay_frame(wh, ov->last_frame_seq);
  if (r1 != PRISM_OK) return r1;
  return prism_bridge_window_ack_frame(wh, base->last_frame_seq);
}

static void test_m01_dual_plane_overlay_state_machine_hit_test_and_200_round_stress(void) {
  mw_win_ctx_t base;
  mw_win_ctx_init(&base, 1);
  dual_plane_ov_ctx_t ov;
  dual_plane_ov_ctx_init(&ov, &base);

  prism_window_callbacks_t cbs = mw_make_callbacks(&base);
  uint64_t wh = PRISM_INVALID_WINDOW_HANDLE;
  CHECK_EQ_I32(
      prism_bridge_window_create(PRISM_APP_KIND_WORKSPACE, 960.0, 640.0, 1.0, &cbs, &wh),
      PRISM_OK,
      "create workspace for dual-plane test");
  base.expected_handle = wh;
  prism_window_interaction_callbacks_t icbs = mw_make_interaction_callbacks(&base);
  CHECK_EQ_I32(prism_bridge_window_set_interaction_callbacks(wh, &icbs), PRISM_OK, "attach icbs");

  /* 1. vtable guard: enabling split_overlay_plane without overlay callback returns PRISM_ERR_NO_VTABLE. */
  CHECK_EQ_I32(
      prism_bridge_window_set_split_overlay_plane(wh, 1),
      PRISM_ERR_NO_VTABLE,
      "enable split without per-window overlay cb -> PRISM_ERR_NO_VTABLE");

  /* 2. Single-plane Frame 0: zero overlay commits, ack/reject overlay rejected. */
  CHECK_EQ_I32(prism_bridge_window_render_frame(wh), PRISM_OK, "single-plane frame 0");
  CHECK_EQ_I32(ov.overlay_commit_calls, 0, "single-plane emits 0 overlay commits");
  CHECK_EQ_I32(prism_bridge_window_ack_overlay_frame(wh, 0), PRISM_ERR_NO_PENDING_COMMIT, "single-plane ack_overlay -> NO_PENDING_COMMIT");
  CHECK_EQ_I32(prism_bridge_window_reject_overlay_frame(wh, 0), PRISM_ERR_NO_PENDING_COMMIT, "single-plane reject_overlay -> NO_PENDING_COMMIT");
  CHECK_EQ_I32(mw_commit_and_ack(wh, &base, NULL), PRISM_OK, "ack single-plane frame 0");

  /* 3. Attach per-window overlay callback, enable split, verify clearing cb triggers PRISM_ERR_NO_VTABLE on render/dispatch. */
  prism_window_overlay_callbacks_t ov_cbs = {&ov, dual_plane_on_overlay_commit};
  CHECK_EQ_I32(prism_bridge_window_set_overlay_callbacks(wh, &ov_cbs), PRISM_OK, "attach overlay cbs");
  CHECK_EQ_I32(prism_bridge_window_set_split_overlay_plane(wh, 1), PRISM_OK, "enable split_overlay_plane");

  CHECK_EQ_I32(prism_bridge_window_set_overlay_callbacks(wh, NULL), PRISM_OK, "clear per-window overlay cbs");
  CHECK_EQ_I32(prism_bridge_window_render_frame(wh), PRISM_ERR_NO_VTABLE, "render without per-window overlay cb -> NO_VTABLE");
  prism_host_event_t ev_idle = prism_event_idle_tick();
  CHECK_EQ_I32(prism_bridge_window_dispatch_event(wh, &ev_idle), PRISM_ERR_NO_VTABLE, "dispatch without per-window overlay cb -> NO_VTABLE");
  CHECK_EQ_I32(prism_bridge_window_set_overlay_callbacks(wh, &ov_cbs), PRISM_OK, "re-attach overlay cbs");

  /* Global C-ABI vtable guard: clearing global overlay vtable causes direct C-ABI calls to return PRISM_ERR_NO_VTABLE. */
  prism_spine_clear_window_overlay_vtable();
  CHECK_EQ_I32(prism_window_set_split_overlay_plane(wh, 1), PRISM_ERR_NO_VTABLE, "global no vtable set_split -> NO_VTABLE");
  CHECK_EQ_I32(prism_window_render_frame(wh), PRISM_ERR_NO_VTABLE, "global no vtable render -> NO_VTABLE");
  CHECK_EQ_I32(prism_bridge_window_router_init(), PRISM_OK, "restore global router vtables");

  /* 4. Dual-plane Frame 1: both base & overlay emitted with matching frame_seq; test Order A (overlay then base) + dup ack. */
  CHECK_EQ_I32(prism_bridge_window_render_frame(wh), PRISM_OK, "dual-plane render 1");
  CHECK_EQ_I32(ov.overlay_commit_calls, 1, "overlay commit fired");
  CHECK_EQ_I32(base.last_frame_seq, ov.last_frame_seq, "base & overlay frame_seq match");
  CHECK_EQ_I32(ov.last_acq_count, 0, "overlay acquired == 0");
  CHECK_EQ_I32(ov.last_ret_count, 0, "overlay retired == 0");
  CHECK_EQ_I32(prism_bridge_window_ack_overlay_frame(wh, 999), PRISM_ERR_FRAME_SEQ_MISMATCH, "wrong overlay frame_seq");
  CHECK_EQ_I32(dual_plane_commit_and_ack(wh, &base, &ov, 0), PRISM_OK, "commit & ack Order A");
  CHECK_EQ_I32(prism_bridge_window_ack_overlay_frame(wh, ov.last_frame_seq), PRISM_ERR_NO_PENDING_COMMIT, "dup overlay ack rejected");
  CHECK_EQ_I32(prism_bridge_window_ack_frame(wh, base.last_frame_seq), PRISM_ERR_NO_PENDING_COMMIT, "dup base ack rejected");

  /* 5. Idle frame: BOTH planes emit matching noop PRMF; test Order B (base then overlay) + reentrancy guard! */
  ov.inject_reentrancy_once = 1;
  CHECK_EQ_I32(prism_bridge_window_dispatch_event(wh, &ev_idle), PRISM_OK, "dual-plane idle tick");
  CHECK_EQ_I32(base.last_frame_seq, ov.last_frame_seq, "idle seq match");
  CHECK((base.last_flags & PRISM_FRAME_FLAG_IS_NOOP) != 0, "base idle noop");
  CHECK((ov.last_flags & PRISM_FRAME_FLAG_IS_NOOP) != 0, "overlay idle noop emitted");
  CHECK_EQ_I32(ov.reentrant_set_split_rc, PRISM_ERR_REENTRANCY, "reentrant set_split rejected");
  CHECK_EQ_I32(ov.reentrant_ack_ov_rc, PRISM_ERR_REENTRANCY, "reentrant ack_overlay rejected");
  CHECK_EQ_I32(ov.reentrant_rej_ov_rc, PRISM_ERR_REENTRANCY, "reentrant reject_overlay rejected");
  CHECK_EQ_I32(ov.reentrant_hit_rc, PRISM_ERR_REENTRANCY, "reentrant hit_test_overlay rejected");
  CHECK_EQ_I32(dual_plane_commit_and_ack(wh, &base, &ov, 1), PRISM_OK, "commit & ack Order B");

  /* 6. hit_test_overlay: empty == 0, NaN/Inf == 0, ContextMenu == 1, Modal + scrim == 1, closed == 0! */
  CHECK_EQ_I32(prism_bridge_window_hit_test_overlay(wh, 480.0, 320.0), 0, "empty overlay hit == 0");
  uint64_t nan_bits = 0x7FF8000000000000ULL;
  uint64_t inf_bits = 0x7FF0000000000000ULL;
  double nan_v = 0.0;
  double inf_v = 0.0;
  memcpy(&nan_v, &nan_bits, sizeof(nan_v));
  memcpy(&inf_v, &inf_bits, sizeof(inf_v));
  CHECK_EQ_I32(prism_bridge_window_hit_test_overlay(wh, nan_v, 10.0), 0, "NaN overlay hit == 0");
  CHECK_EQ_I32(prism_bridge_window_hit_test_overlay(wh, 10.0, inf_v), 0, "Inf overlay hit == 0");

  /* Open ContextMenu -> overlay draws menu text & ops; simulate overlay reject AFTER ack_frame! */
  prism_host_event_t ev_open_menu = prism_event_workspace_action(PRISM_WORKSPACE_ACTION_OPEN_CONTEXT_MENU, 0, 0);
  CHECK_EQ_I32(prism_bridge_window_dispatch_event(wh, &ev_open_menu), PRISM_OK, "open context menu");
  CHECK((ov.last_flags & PRISM_FRAME_FLAG_IS_NOOP) == 0, "overlay non-noop on context menu");
  CHECK(ov.last_drawn_text_count >= 1, "overlay drew menu item text runs");
  CHECK_EQ_I32(ov.last_acq_count, 0, "overlay acquired == 0 on menu open");
  CHECK_EQ_I32(ov.last_ret_count, 0, "overlay retired == 0 on menu open");
  CHECK_EQ_I32(prism_bridge_window_hit_test_overlay(wh, 10.0, 10.0), 1, "ContextMenu DismissScrim intercepts hit == 1");
  /* Base acks, then overlay rejects -> zero pool violations, next frame resyncs cleanly! */
  CHECK_EQ_I32(prism_bridge_window_ack_frame(wh, base.last_frame_seq), PRISM_OK, "base ack before overlay reject");
  CHECK_EQ_I32(prism_text_pool_cancel_candidate(&base.pool, &ov.staged), PRISM_OK, "cancel staged overlay");
  ov.has_staged = 0;
  CHECK_EQ_I32(prism_text_pool_cancel_candidate(&base.pool, &base.staged), PRISM_OK, "cancel staged base");
  base.has_staged = 0;
  CHECK_EQ_I32(prism_bridge_window_reject_overlay_frame(wh, ov.last_frame_seq), PRISM_OK, "reject overlay frame");
  CHECK_EQ_I32(base.pool.violation_count, 0, "0 pool violations after overlay reject");
  /* Resync frame */
  CHECK_EQ_I32(prism_bridge_window_render_frame(wh), PRISM_OK, "resync render after overlay reject");
  CHECK_EQ_I32(dual_plane_commit_and_ack(wh, &base, &ov, 0), PRISM_OK, "resync ack after overlay reject");

  /* Open Modal -> overlay draws dialog + scrim; simulate base reject AFTER overlay ack! */
  prism_host_event_t ev_open_modal = prism_event_workspace_action(PRISM_WORKSPACE_ACTION_OPEN_MODAL, 0, 0);
  CHECK_EQ_I32(prism_bridge_window_dispatch_event(wh, &ev_open_modal), PRISM_OK, "open modal");
  CHECK((ov.last_flags & PRISM_FRAME_FLAG_IS_NOOP) == 0, "overlay non-noop on modal open");
  CHECK(ov.last_drawn_text_count >= 1, "overlay drew modal text runs");
  CHECK_EQ_I32(prism_bridge_window_hit_test_overlay(wh, 480.0, 320.0), 1, "Modal panel hit == 1");
  CHECK_EQ_I32(prism_bridge_window_hit_test_overlay(wh, 10.0, 10.0), 1, "Modal scrim hit == 1");
  CHECK_EQ_I32(prism_text_pool_commit_candidate_sync(&base.pool, &ov.staged, NULL, NULL, NULL), PRISM_OK, "commit overlay before base reject");
  ov.has_staged = 0;
  CHECK_EQ_I32(prism_bridge_window_ack_overlay_frame(wh, ov.last_frame_seq), PRISM_OK, "ack overlay before base reject");
  CHECK_EQ_I32(prism_text_pool_cancel_candidate(&base.pool, &base.staged), PRISM_OK, "cancel base candidate");
  base.has_staged = 0;
  CHECK_EQ_I32(prism_bridge_window_reject_frame(wh, base.last_frame_seq), PRISM_OK, "reject base frame");
  CHECK_EQ_I32(base.pool.violation_count, 0, "0 pool violations after base reject");
  /* Resync frame */
  CHECK_EQ_I32(prism_bridge_window_render_frame(wh), PRISM_OK, "resync render after base reject");
  CHECK_EQ_I32(dual_plane_commit_and_ack(wh, &base, &ov, 1), PRISM_OK, "resync ack after base reject");

  /* Close Modal -> overlay clears & hit_test_overlay returns 0! */
  prism_host_event_t ev_close_modal = prism_event_workspace_action(PRISM_WORKSPACE_ACTION_CLOSE_MODAL, 0, 0);
  CHECK_EQ_I32(prism_bridge_window_dispatch_event(wh, &ev_close_modal), PRISM_OK, "close modal");
  CHECK_EQ_I32(dual_plane_commit_and_ack(wh, &base, &ov, 0), PRISM_OK, "ack close modal");
  /* Also dismiss context menu by clicking scrim at (10, 10) if still open, then check hit == 0. */
  if (prism_bridge_window_hit_test_overlay(wh, 10.0, 10.0) == 1) {
    prism_host_event_t ev_down = prism_event_pointer_down(1, 10.0, 10.0, PRISM_MOUSE_BUTTON_LEFT, 1, 0);
    prism_host_event_t ev_up = prism_event_pointer_up(1, 10.0, 10.0, PRISM_MOUSE_BUTTON_LEFT, 1, 0);
    CHECK_EQ_I32(prism_bridge_window_dispatch_event(wh, &ev_down), PRISM_OK, "dismiss menu down");
    CHECK_EQ_I32(dual_plane_commit_and_ack(wh, &base, &ov, 0), PRISM_OK, "ack dismiss down");
    CHECK_EQ_I32(prism_bridge_window_dispatch_event(wh, &ev_up), PRISM_OK, "dismiss menu up");
    CHECK_EQ_I32(dual_plane_commit_and_ack(wh, &base, &ov, 0), PRISM_OK, "ack dismiss up");
  }
  CHECK_EQ_I32(prism_bridge_window_hit_test_overlay(wh, 480.0, 320.0), 0, "after closing overlays hit == 0");

  /* 7. 200-round dual-plane dynamic overlay open/close/reorder/reject stress test. */
  prism_host_event_t ev_reorder = prism_event_workspace_action(PRISM_WORKSPACE_ACTION_REORDER_ROWS, 0, 0);
  for (int32_t r = 1; r <= 200; r++) {
    const prism_host_event_t *ev = (r % 3 == 1)
        ? &ev_open_modal
        : ((r % 3 == 2) ? &ev_reorder : &ev_close_modal);
    CHECK_EQ_I32(prism_bridge_window_dispatch_event(wh, ev), PRISM_OK, "200r dual-plane dispatch");
    CHECK_EQ_I32(base.last_frame_seq, ov.last_frame_seq, "200r seq match");
    CHECK_EQ_I32(ov.last_acq_count, 0, "200r overlay acq == 0");
    CHECK_EQ_I32(ov.last_ret_count, 0, "200r overlay ret == 0");

    if (r % 25 == 0) {
      /* Overlay reject + resync */
      CHECK_EQ_I32(prism_text_pool_cancel_candidate(&base.pool, &ov.staged), PRISM_OK, "200r cancel ov");
      ov.has_staged = 0;
      CHECK_EQ_I32(prism_text_pool_cancel_candidate(&base.pool, &base.staged), PRISM_OK, "200r cancel base");
      base.has_staged = 0;
      CHECK_EQ_I32(prism_bridge_window_reject_overlay_frame(wh, ov.last_frame_seq), PRISM_OK, "200r reject ov");
      CHECK_EQ_I32(prism_bridge_window_render_frame(wh), PRISM_OK, "200r resync render");
      CHECK_EQ_I32(dual_plane_commit_and_ack(wh, &base, &ov, r & 1), PRISM_OK, "200r resync ack");
    } else {
      CHECK_EQ_I32(dual_plane_commit_and_ack(wh, &base, &ov, r & 1), PRISM_OK, "200r ack");
    }
    CHECK_EQ_I32(base.pool.violation_count, 0, "200r zero pool violations");
  }

  /* 8. Teardown: emits BOTH base teardown (retiring all remaining texts) and matching noop overlay teardown. */
  int32_t ov_calls_before_td = ov.overlay_commit_calls;
  CHECK_EQ_I32(prism_bridge_window_destroy(wh), PRISM_OK, "dual-plane destroy");
  CHECK_EQ_I32(ov.overlay_commit_calls, ov_calls_before_td + 1, "teardown emitted overlay commit");
  CHECK_EQ_I32(base.last_frame_seq, ov.last_frame_seq, "teardown base & overlay seq match");
  CHECK((base.last_flags & PRISM_FRAME_FLAG_IS_NOOP) != 0, "teardown base is noop");
  CHECK((ov.last_flags & PRISM_FRAME_FLAG_IS_NOOP) != 0, "teardown overlay is noop");
  CHECK_EQ_I32(ov.last_acq_count, 0, "teardown overlay acq == 0");
  CHECK_EQ_I32(ov.last_ret_count, 0, "teardown overlay ret == 0");

  /* Apply teardown commits to shared text pool (no subsequent ack needed). */
  CHECK_EQ_I32(prism_text_pool_commit_candidate_sync(&base.pool, &ov.staged, NULL, NULL, NULL), PRISM_OK, "apply teardown overlay");
  ov.has_staged = 0;
  CHECK_EQ_I32(prism_text_pool_commit_candidate_sync(&base.pool, &base.staged, NULL, NULL, NULL), PRISM_OK, "apply teardown base");
  base.has_staged = 0;

  /* Stale handle checks on all 4 new exports. */
  CHECK_EQ_I32(prism_bridge_window_set_split_overlay_plane(wh, 0), PRISM_ERR_STALE_WINDOW, "stale set_split");
  CHECK_EQ_I32(prism_bridge_window_ack_overlay_frame(wh, 0), PRISM_ERR_STALE_WINDOW, "stale ack_overlay");
  CHECK_EQ_I32(prism_bridge_window_reject_overlay_frame(wh, 0), PRISM_ERR_STALE_WINDOW, "stale reject_overlay");
  CHECK_EQ_I32(prism_bridge_window_hit_test_overlay(wh, 10.0, 10.0), PRISM_ERR_STALE_WINDOW, "stale hit_test_overlay");

  CHECK_EQ_I32(base.decode_errors, 0, "dual-plane base decode_errors == 0");
  CHECK_EQ_I32(ov.decode_errors, 0, "dual-plane overlay decode_errors == 0");
  CHECK_EQ_I32(base.pool.violation_count, 0, "dual-plane pool violations == 0");
  CHECK_EQ_I32(base.native_objects_live, 0, "dual-plane native text objects live == 0");

  prism_session_diagnostics_t diag;
  CHECK_EQ_I32(prism_bridge_window_get_diagnostics(wh, &diag), PRISM_OK, "dual-plane final diag");
  CHECK_EQ_I32(diag.is_strictly_clean, 1, "dual-plane is_strictly_clean == 1");
  dual_plane_ov_ctx_deinit(&ov);
  mw_win_ctx_deinit(&base);
  CHECK_EQ_I32(prism_bridge_window_active_count(), 0, "dual-plane active_count == 0");
  CHECK_EQ_I32(prism_bridge_runtime_is_clean(), 1, "dual-plane runtime_clean == 1");
}

/* ---- M-02.1: Cross-thread wake registry, CloseRequested & lifecycle vtable tests ---- */

typedef struct m02_wake_rec {
  int32_t calls;
  uint64_t last_handle;
  int32_t check_reentrancy;
  int32_t reentrancy_is_alive_rc;
  int32_t reentrancy_render_rc;
} m02_wake_rec_t;

static void m02_simple_wake_cb(void *user_data, uint64_t window_handle) {
  m02_wake_rec_t *rec = (m02_wake_rec_t *)user_data;
  if (rec == NULL) return;
  rec->calls += 1;
  rec->last_handle = window_handle;
  if (rec->check_reentrancy) {
    rec->reentrancy_is_alive_rc = prism_bridge_window_is_alive(window_handle);
    rec->reentrancy_render_rc = prism_bridge_window_render_frame(window_handle);
  }
}

#if !defined(_WIN32)
typedef struct m02_drain_state {
  pthread_mutex_t mu;
  pthread_cond_t entered_cond;
  pthread_cond_t release_cond;
  int32_t in_callback;
  int32_t release_callback;
  int32_t callback_finished;
  int32_t unreg_started;
  int32_t unreg_done;
  int32_t unreg_rc;
  uint64_t wh;
} m02_drain_state_t;

static void m02_blocking_wake_cb(void *user_data, uint64_t window_handle) {
  (void)window_handle;
  m02_drain_state_t *st = (m02_drain_state_t *)user_data;
  pthread_mutex_lock(&st->mu);
  st->in_callback = 1;
  pthread_cond_broadcast(&st->entered_cond);
  while (!st->release_callback) {
    pthread_cond_wait(&st->release_cond, &st->mu);
  }
  st->callback_finished = 1;
  pthread_mutex_unlock(&st->mu);
}

static void *m02_drain_caller_thread(void *arg) {
  m02_drain_state_t *st = (m02_drain_state_t *)arg;
  int32_t invoked = prism_bridge_request_frame(st->wh);
  if (invoked != 1) {
    fprintf(stderr, "FAIL: drain_caller expected invoked=1, got %d\n", invoked);
  }
  return NULL;
}

static void *m02_drain_unreg_thread(void *arg) {
  m02_drain_state_t *st = (m02_drain_state_t *)arg;
  pthread_mutex_lock(&st->mu);
  st->unreg_started = 1;
  pthread_cond_broadcast(&st->entered_cond);
  pthread_mutex_unlock(&st->mu);

  int32_t rc = prism_bridge_unregister_wake(st->wh, st);

  pthread_mutex_lock(&st->mu);
  st->unreg_rc = rc;
  st->unreg_done = 1;
  pthread_cond_broadcast(&st->entered_cond);
  pthread_mutex_unlock(&st->mu);
  return NULL;
}

typedef struct m02_stress_ctx {
  pthread_mutex_t mu;
  int64_t total_callbacks;
  uint64_t handles[4];
} m02_stress_ctx_t;

static void m02_stress_wake_cb(void *user_data, uint64_t window_handle) {
  (void)window_handle;
  m02_stress_ctx_t *ctx = (m02_stress_ctx_t *)user_data;
  pthread_mutex_lock(&ctx->mu);
  ctx->total_callbacks += 1;
  pthread_mutex_unlock(&ctx->mu);
}

static void *m02_stress_requester_thread(void *arg) {
  m02_stress_ctx_t *ctx = (m02_stress_ctx_t *)arg;
  for (int i = 0; i < 250; i++) {
    uint64_t target = (i % 5 == 0) ? 0ULL : ctx->handles[i & 3];
    int32_t n = prism_bridge_request_frame(target);
    if (n < 0) {
      fprintf(stderr, "FAIL: stress request_frame returned %d\n", n);
    }
  }
  return NULL;
}

static void *m02_stress_churn_thread(void *arg) {
  m02_stress_ctx_t *ctx = (m02_stress_ctx_t *)arg;
  for (int i = 0; i < 60; i++) {
    uint64_t h = ctx->handles[i & 3];
    (void)prism_bridge_unregister_wake(h, ctx);
    (void)prism_bridge_register_wake(h, m02_stress_wake_cb, ctx);
  }
  return NULL;
}
#endif

static void test_m02_wake_registry_multithread_and_drain(void) {
  uint64_t wh1 = prism_window_handle_pack(101, 1);
  uint64_t wh2 = prism_window_handle_pack(102, 1);
  m02_wake_rec_t rec1;
  m02_wake_rec_t rec_global;
  int32_t wrong_ud = 999;
  memset(&rec1, 0, sizeof(rec1));
  memset(&rec_global, 0, sizeof(rec_global));

  CHECK_EQ_I32(prism_bridge_register_wake(wh1, NULL, &rec1), PRISM_ERR_INVALID_ARG, "wake NULL fn rejected");
  CHECK_EQ_I32(prism_bridge_unregister_wake(wh1, &rec1), PRISM_ERR_WINDOW_NOT_REGISTERED, "wake unreg absent rejected");
  CHECK_EQ_I32(prism_bridge_request_frame(wh1), 0, "wake empty returns 0");

  CHECK_EQ_I32(prism_bridge_register_wake(wh1, m02_simple_wake_cb, &rec1), PRISM_OK, "register wake wh1");
  CHECK_EQ_I32(prism_bridge_register_wake(wh1, m02_simple_wake_cb, &rec1), PRISM_ERR_WINDOW_ALREADY_REGISTERED, "duplicate wake wh1 rejected");
  CHECK_EQ_I32(prism_bridge_register_wake(0ULL, m02_simple_wake_cb, &rec_global), PRISM_OK, "register global 0 wake");

  /* Targeted wh1 wakes both wh1 and global 0ULL. */
  CHECK_EQ_I32(prism_bridge_request_frame(wh1), 2, "request_frame(wh1) wakes wh1 + global");
  CHECK_EQ_I32(rec1.calls, 1, "rec1 called once");
  CHECK(rec1.last_handle == wh1, "rec1 received wh1");
  CHECK_EQ_I32(rec_global.calls, 1, "global called once");
  CHECK(rec_global.last_handle == wh1, "global received wh1");

  /* Targeted wh2 wakes only global 0ULL. */
  CHECK_EQ_I32(prism_bridge_request_frame(wh2), 1, "request_frame(wh2) wakes global only");
  CHECK_EQ_I32(rec1.calls, 1, "rec1 not called for wh2");
  CHECK_EQ_I32(rec_global.calls, 2, "global called for wh2");
  CHECK(rec_global.last_handle == wh2, "global received wh2");

  /* Broadcast 0ULL wakes all active slots. */
  CHECK_EQ_I32(prism_bridge_request_frame(0ULL), 2, "request_frame(0) broadcasts to all");
  CHECK_EQ_I32(rec1.calls, 2, "rec1 called on broadcast");
  CHECK(rec1.last_handle == 0ULL, "rec1 received 0ULL");
  CHECK_EQ_I32(rec_global.calls, 3, "global called on broadcast");
  CHECK(rec_global.last_handle == 0ULL, "global received 0ULL");

  /* expected_user_data mismatch must fail AND keep slot registered! */
  CHECK_EQ_I32(prism_bridge_unregister_wake(wh1, &wrong_ud), PRISM_ERR_INVALID_ARG, "unreg wrong user_data rejected");
  CHECK_EQ_I32(prism_bridge_request_frame(wh1), 2, "wh1 still active after mismatched unreg");
  CHECK_EQ_I32(rec1.calls, 3, "rec1 still invoked after mismatched unreg");

  CHECK_EQ_I32(prism_bridge_unregister_wake(wh1, &rec1), PRISM_OK, "unreg wh1 with matching user_data");
  CHECK_EQ_I32(prism_bridge_request_frame(wh1), 1, "only global active after wh1 unreg");
  CHECK_EQ_I32(rec1.calls, 3, "rec1 no longer invoked");

  /* Re-register wh1 after unregister succeeds, then clean up all slots. */
  CHECK_EQ_I32(prism_bridge_register_wake(wh1, m02_simple_wake_cb, &rec1), PRISM_OK, "re-register wh1");
  CHECK_EQ_I32(prism_bridge_unregister_wake(wh1, &rec1), PRISM_OK, "unreg wh1 again");
  CHECK_EQ_I32(prism_bridge_unregister_wake(0ULL, &rec_global), PRISM_OK, "unreg global 0");
  CHECK_EQ_I32(prism_bridge_request_frame(0ULL), 0, "all wake slots cleaned");

#if !defined(_WIN32)
  /* Deterministic pthread in_flight drain verification. */
  m02_drain_state_t dst;
  memset(&dst, 0, sizeof(dst));
  pthread_mutex_init(&dst.mu, NULL);
  pthread_cond_init(&dst.entered_cond, NULL);
  pthread_cond_init(&dst.release_cond, NULL);
  dst.wh = prism_window_handle_pack(201, 1);

  CHECK_EQ_I32(prism_bridge_register_wake(dst.wh, m02_blocking_wake_cb, &dst), PRISM_OK, "register blocking wake");

  pthread_t t_call;
  pthread_t t_unreg;
  CHECK_EQ_I32(pthread_create(&t_call, NULL, m02_drain_caller_thread, &dst), 0, "spawn drain caller");

  /* Wait until wake callback is actively running OUTSIDE internal wake lock. */
  pthread_mutex_lock(&dst.mu);
  while (!dst.in_callback) {
    pthread_cond_wait(&dst.entered_cond, &dst.mu);
  }
  pthread_mutex_unlock(&dst.mu);

  /* Spawn unregister thread which must wait until in_flight == 0. */
  CHECK_EQ_I32(pthread_create(&t_unreg, NULL, m02_drain_unreg_thread, &dst), 0, "spawn drain unreg");
  pthread_mutex_lock(&dst.mu);
  while (!dst.unreg_started) {
    pthread_cond_wait(&dst.entered_cond, &dst.mu);
  }
  pthread_mutex_unlock(&dst.mu);

  /* Prove internal wake lock is NOT held while callback runs / unregister waits:
   * another handle can register, wake, and unregister without deadlocking. */
  uint64_t wh_other = prism_window_handle_pack(202, 1);
  m02_wake_rec_t rec_other;
  memset(&rec_other, 0, sizeof(rec_other));
  CHECK_EQ_I32(prism_bridge_register_wake(wh_other, m02_simple_wake_cb, &rec_other), PRISM_OK, "other handle registers while drain waits");
  CHECK_EQ_I32(prism_bridge_request_frame(wh_other), 1, "other handle wakes while drain waits");
  CHECK_EQ_I32(rec_other.calls, 1, "other handle callback fired");
  CHECK_EQ_I32(prism_bridge_unregister_wake(wh_other, &rec_other), PRISM_OK, "other handle unregisters while drain waits");

  /* Unregister MUST still be blocked because in_flight == 1. */
  pthread_mutex_lock(&dst.mu);
  int32_t unreg_done_before_release = dst.unreg_done;
  dst.release_callback = 1;
  pthread_cond_broadcast(&dst.release_cond);
  pthread_mutex_unlock(&dst.mu);
  CHECK_EQ_I32(unreg_done_before_release, 0, "unregister_wake stayed blocked while in_flight > 0");

  CHECK_EQ_I32(pthread_join(t_call, NULL), 0, "join drain caller");
  CHECK_EQ_I32(pthread_join(t_unreg, NULL), 0, "join drain unreg");

  CHECK_EQ_I32(dst.callback_finished, 1, "in-flight callback finished before unreg returned");
  CHECK_EQ_I32(dst.unreg_done, 1, "unregister_wake completed after drain");
  CHECK_EQ_I32(dst.unreg_rc, PRISM_OK, "unregister_wake returned PRISM_OK");
  CHECK_EQ_I32(prism_bridge_request_frame(dst.wh), 0, "no callbacks fire after unregister");

  pthread_cond_destroy(&dst.release_cond);
  pthread_cond_destroy(&dst.entered_cond);
  pthread_mutex_destroy(&dst.mu);

  /* Multi-thread concurrent wake + churn stress test. */
  m02_stress_ctx_t sctx;
  memset(&sctx, 0, sizeof(sctx));
  pthread_mutex_init(&sctx.mu, NULL);
  for (int i = 0; i < 4; i++) {
    sctx.handles[i] = prism_window_handle_pack(300 + i, 1);
    CHECK_EQ_I32(prism_bridge_register_wake(sctx.handles[i], m02_stress_wake_cb, &sctx), PRISM_OK, "register stress slot");
  }
  CHECK_EQ_I32(prism_bridge_register_wake(0ULL, m02_stress_wake_cb, &sctx), PRISM_OK, "register stress global");

  pthread_t req_threads[4];
  pthread_t churn_thread;
  for (int i = 0; i < 4; i++) {
    CHECK_EQ_I32(pthread_create(&req_threads[i], NULL, m02_stress_requester_thread, &sctx), 0, "spawn stress req");
  }
  CHECK_EQ_I32(pthread_create(&churn_thread, NULL, m02_stress_churn_thread, &sctx), 0, "spawn stress churn");
  for (int i = 0; i < 4; i++) {
    CHECK_EQ_I32(pthread_join(req_threads[i], NULL), 0, "join stress req");
  }
  CHECK_EQ_I32(pthread_join(churn_thread, NULL), 0, "join stress churn");
  CHECK(sctx.total_callbacks >= 1000, "concurrent stress delivered >= 1000 wakes");

  for (int i = 0; i < 4; i++) {
    (void)prism_bridge_unregister_wake(sctx.handles[i], &sctx);
  }
  CHECK_EQ_I32(prism_bridge_unregister_wake(0ULL, &sctx), PRISM_OK, "unreg stress global");
  CHECK_EQ_I32(prism_bridge_request_frame(0ULL), 0, "stress wake table completely empty");
  pthread_mutex_destroy(&sctx.mu);
#endif
}

typedef struct m02_lifecycle_rec {
  int32_t open_window_calls;
  int32_t open_window_kind;
  double open_window_w;
  double open_window_h;
  uint32_t open_window_flags;
  int32_t open_window_title_len;
  uint16_t open_window_title[64];

  int32_t open_popup_calls;
  int32_t open_popup_id;
  double open_popup_x;
  double open_popup_y;
  double open_popup_w;
  double open_popup_h;
  uint32_t open_popup_flags;

  int32_t update_popup_calls;
  int32_t update_popup_id;
  double update_popup_x;
  double update_popup_y;
  double update_popup_w;
  double update_popup_h;
  int32_t update_popup_visible;

  int32_t set_title_calls;
  int32_t set_title_len;
  uint16_t set_title[64];

  int32_t close_window_calls;
  int32_t close_window_force;

  int32_t set_appearance_calls;
  int32_t set_appearance_tag;

  int32_t reentrancy_checks_passed;
  int32_t reentrancy_checks_total;
} m02_lifecycle_rec_t;

static void m02_check_lifecycle_reentrancy(m02_lifecycle_rec_t *r, uint64_t wh) {
  r->reentrancy_checks_total += 3;
  if (prism_bridge_window_is_alive(wh) == PRISM_ERR_REENTRANCY) {
    r->reentrancy_checks_passed += 1;
  }
  if (prism_bridge_window_render_frame(wh) == PRISM_ERR_REENTRANCY) {
    r->reentrancy_checks_passed += 1;
  }
  if (prism_bridge_window_destroy(wh) == PRISM_ERR_REENTRANCY) {
    r->reentrancy_checks_passed += 1;
  }
}

static int32_t m02_on_open_window(
    void *user_data,
    uint64_t window_handle,
    int32_t app_kind,
    double width,
    double height,
    const uint16_t *title_utf16,
    int32_t title_utf16_len,
    uint32_t flags) {
  m02_lifecycle_rec_t *r = (m02_lifecycle_rec_t *)user_data;
  r->open_window_calls += 1;
  r->open_window_kind = app_kind;
  r->open_window_w = width;
  r->open_window_h = height;
  r->open_window_flags = flags;
  int32_t n = (title_utf16_len < 64) ? title_utf16_len : 64;
  r->open_window_title_len = title_utf16_len;
  if (n > 0 && title_utf16 != NULL) {
    memcpy(r->open_window_title, title_utf16, (size_t)n * sizeof(uint16_t));
  }
  m02_check_lifecycle_reentrancy(r, window_handle);
  return PRISM_OK;
}

static int32_t m02_on_open_child_popup(
    void *user_data,
    uint64_t parent_window_handle,
    int32_t popup_id,
    double x,
    double y,
    double width,
    double height,
    uint32_t flags) {
  m02_lifecycle_rec_t *r = (m02_lifecycle_rec_t *)user_data;
  r->open_popup_calls += 1;
  r->open_popup_id = popup_id;
  r->open_popup_x = x;
  r->open_popup_y = y;
  r->open_popup_w = width;
  r->open_popup_h = height;
  r->open_popup_flags = flags;
  m02_check_lifecycle_reentrancy(r, parent_window_handle);
  return PRISM_OK;
}

static int32_t m02_on_update_child_popup_frame(
    void *user_data,
    uint64_t parent_window_handle,
    int32_t popup_id,
    double x,
    double y,
    double width,
    double height,
    int32_t visible) {
  m02_lifecycle_rec_t *r = (m02_lifecycle_rec_t *)user_data;
  r->update_popup_calls += 1;
  r->update_popup_id = popup_id;
  r->update_popup_x = x;
  r->update_popup_y = y;
  r->update_popup_w = width;
  r->update_popup_h = height;
  r->update_popup_visible = visible;
  m02_check_lifecycle_reentrancy(r, parent_window_handle);
  return PRISM_OK;
}

static int32_t m02_on_set_window_title(
    void *user_data,
    uint64_t window_handle,
    const uint16_t *title_utf16,
    int32_t title_utf16_len) {
  m02_lifecycle_rec_t *r = (m02_lifecycle_rec_t *)user_data;
  r->set_title_calls += 1;
  int32_t n = (title_utf16_len < 64) ? title_utf16_len : 64;
  r->set_title_len = title_utf16_len;
  if (n > 0 && title_utf16 != NULL) {
    memcpy(r->set_title, title_utf16, (size_t)n * sizeof(uint16_t));
  }
  m02_check_lifecycle_reentrancy(r, window_handle);
  return PRISM_OK;
}

static int32_t m02_on_close_window(
    void *user_data,
    uint64_t window_handle,
    int32_t force) {
  m02_lifecycle_rec_t *r = (m02_lifecycle_rec_t *)user_data;
  r->close_window_calls += 1;
  r->close_window_force = force;
  m02_check_lifecycle_reentrancy(r, window_handle);
  return PRISM_OK;
}

static int32_t m02_on_set_window_appearance(
    void *user_data,
    uint64_t window_handle,
    int32_t appearance_tag) {
  m02_lifecycle_rec_t *r = (m02_lifecycle_rec_t *)user_data;
  r->set_appearance_calls += 1;
  r->set_appearance_tag = appearance_tag;
  m02_check_lifecycle_reentrancy(r, window_handle);
  return PRISM_OK;
}

static void test_m02_close_requested_and_lifecycle_vtable(void) {
  /* 1. CloseRequested wire codec positive & adversarial padding/length tests. */
  prism_host_event_t ev_cr = prism_event_close_requested();
  size_t need = 0;
  CHECK_EQ_I32(prism_host_event_encoded_size(&ev_cr, &need), PRISM_OK, "CloseRequested encoded_size");
  CHECK(need == (size_t)PRISM_HOST_EVENT_BYTES, "CloseRequested is fixed 56B");
  uint8_t wire[PRISM_HOST_EVENT_BYTES];
  CHECK_EQ_I32(prism_encode_host_event(&ev_cr, wire), PRISM_OK, "encode CloseRequested");
  prism_host_event_t decoded;
  int32_t err_off = -1;
  CHECK_EQ_I32(prism_decode_host_event(wire, sizeof(wire), &decoded, &err_off), PRISM_OK, "decode CloseRequested");
  CHECK_EQ_I32(decoded.tag, PRISM_EVENT_TAG_CLOSE_REQUESTED, "decoded tag == 30");

  static const size_t pad_offsets[7] = {16, 20, 24, 28, 32, 40, 48};
  for (size_t i = 0; i < 7; i++) {
    uint8_t bad[PRISM_HOST_EVENT_BYTES];
    memcpy(bad, wire, sizeof(bad));
    bad[pad_offsets[i]] = 1;
    CHECK_EQ_I32(prism_decode_host_event(bad, sizeof(bad), &decoded, &err_off), PRISM_ERR_NON_ZERO_PADDING, "CloseRequested non-zero pad rejected");
    CHECK_EQ_I32(err_off, (int32_t)pad_offsets[i], "CloseRequested pad err_off matches");
  }
  uint8_t bad_len[PRISM_HOST_EVENT_BYTES];
  memcpy(bad_len, wire, sizeof(bad_len));
  bad_len[12] = 64;
  CHECK_EQ_I32(prism_decode_host_event(bad_len, sizeof(bad_len), &decoded, &err_off), PRISM_ERR_LENGTH_MISMATCH, "CloseRequested length mismatch rejected");
  CHECK_EQ_I32(prism_decode_host_event(wire, 48, &decoded, &err_off), PRISM_ERR_TRUNCATED_PAYLOAD, "CloseRequested truncated rejected");

  /* 2. Lifecycle vtable validation checks, then restore router. */
  CHECK_EQ_I32(prism_spine_set_window_lifecycle_vtable(NULL), PRISM_ERR_INVALID_ARG, "lifecycle vtable NULL rejected");
  prism_window_lifecycle_vtable_t bad_lvt;
  memset(&bad_lvt, 0, sizeof(bad_lvt));
  bad_lvt.abi_version = 99U;
  bad_lvt.struct_size = (uint32_t)sizeof(bad_lvt);
  CHECK_EQ_I32(prism_spine_set_window_lifecycle_vtable(&bad_lvt), PRISM_ERR_UNSUPPORTED_VERSION, "lifecycle vtable bad version rejected");
  bad_lvt.abi_version = PRISM_WINDOW_LIFECYCLE_ABI_VERSION;
  bad_lvt.struct_size = 8U;
  CHECK_EQ_I32(prism_spine_set_window_lifecycle_vtable(&bad_lvt), PRISM_ERR_UNSUPPORTED_VERSION, "lifecycle vtable bad size rejected");
  CHECK_EQ_I32(prism_bridge_window_router_init(), PRISM_OK, "re-init router after vtable probe");
  prism_bridge_window_router_reset_stats();

  /* 3. End-to-end wake_lifecycle_probe_root: wake, all 5 lifecycle callbacks + reentrancy,
   *    CloseRequested veto vs approval & g_routes unregistration. */
  mw_win_ctx_t wctx;
  mw_win_ctx_init(&wctx, 200);
  prism_window_callbacks_t wcb = {&wctx, mw_cb_measure_text, mw_cb_release_layout_text, mw_cb_on_frame_commit};
  uint64_t wh = PRISM_INVALID_WINDOW_HANDLE;
  CHECK_EQ_I32(prism_bridge_window_create_wake_lifecycle_probe(400.0, 240.0, 1.0, &wcb, &wh), PRISM_OK, "create wake_lifecycle_probe");
  CHECK_EQ_I32(prism_bridge_window_is_alive(wh), 1, "probe window is_alive == 1");
  CHECK_EQ_I32(prism_bridge_window_is_alive(0ULL), 0, "handle 0 is_alive == 0");

  m02_lifecycle_rec_t lrec;
  memset(&lrec, 0, sizeof(lrec));
  prism_window_lifecycle_callbacks_t lcb = {
      &lrec,
      m02_on_open_window,
      m02_on_open_child_popup,
      m02_on_update_child_popup_frame,
      m02_on_set_window_title,
      m02_on_close_window,
      m02_on_set_window_appearance,
      NULL,
      NULL,
      NULL,
  };
  CHECK_EQ_I32(prism_bridge_window_set_lifecycle_callbacks(wh, &lcb), PRISM_OK, "attach lifecycle callbacks");

  m02_wake_rec_t wrec;
  memset(&wrec, 0, sizeof(wrec));
  wrec.check_reentrancy = 1;
  CHECK_EQ_I32(prism_bridge_register_wake(wh, m02_simple_wake_cb, &wrec), PRISM_OK, "register wake for probe window");

  /* Frame 0 */
  CHECK_EQ_I32(prism_bridge_window_render_frame(wh), PRISM_OK, "probe render frame 0");
  CHECK_EQ_I32(mw_commit_and_ack(wh, &wctx, NULL), PRISM_OK, "probe ack frame 0");

  /* Trigger ViewCtx::request_frame() via MenuCommand 951 -> fires C wake callback with reentrancy guard! */
  prism_host_event_t ev_wake = prism_event_menu_command(951, PRISM_MENU_COMMAND_SOURCE_PROGRAMMATIC);
  CHECK_EQ_I32(prism_bridge_window_dispatch_event(wh, &ev_wake), PRISM_OK, "dispatch cmd 951 (request_frame)");
  CHECK_EQ_I32(mw_commit_and_ack(wh, &wctx, NULL), PRISM_OK, "ack cmd 951");
  CHECK_EQ_I32(wrec.calls, 1, "ViewCtx::request_frame fired C wake callback");
  CHECK(wrec.last_handle == wh, "C wake callback received probe window handle");
  CHECK_EQ_I32(wrec.reentrancy_is_alive_rc, PRISM_ERR_REENTRANCY, "wake callback blocked reentrant is_alive");
  CHECK_EQ_I32(wrec.reentrancy_render_rc, PRISM_ERR_REENTRANCY, "wake callback blocked reentrant render_frame");

  /* Trigger all 6 lifecycle callbacks via MenuCommands 952..957. */
  for (int32_t cmd = 952; cmd <= 957; cmd++) {
    prism_host_event_t ev_cmd = prism_event_menu_command(cmd, PRISM_MENU_COMMAND_SOURCE_PROGRAMMATIC);
    CHECK_EQ_I32(prism_bridge_window_dispatch_event_only(wh, &ev_cmd), PRISM_OK, "dispatch lifecycle cmd");
  }
  CHECK_EQ_I32(lrec.open_window_calls, 1, "request_open_window fired");
  CHECK_EQ_I32(lrec.open_window_kind, PRISM_APP_KIND_CUSTOM, "open_window app_kind");
  CHECK(lrec.open_window_w == 640.0 && lrec.open_window_h == 480.0, "open_window dims 640x480");
  CHECK(lrec.open_window_flags == 3U, "open_window flags == 3");
  /* "Child 窗口 🚀" in UTF-16: 'C','h','i','l','d',' ',0x7A97,0x53E3,' ',0xD83D,0xDE80 => 11 code units */
  CHECK_EQ_I32(lrec.open_window_title_len, 11, "open_window UTF-16 title len == 11");
  CHECK(lrec.open_window_title[6] == 0x7A97U && lrec.open_window_title[7] == 0x53E3U &&
            lrec.open_window_title[9] == 0xD83DU && lrec.open_window_title[10] == 0xDE80U,
        "open_window UTF-16 CJK + emoji surrogates exact");

  CHECK_EQ_I32(lrec.open_popup_calls, 1, "request_open_child_popup fired");
  CHECK_EQ_I32(lrec.open_popup_id, 77, "open_popup id == 77");
  CHECK(lrec.open_popup_x == 12.5 && lrec.open_popup_y == 34.25 &&
            lrec.open_popup_w == 200.0 && lrec.open_popup_h == 120.0,
        "open_popup frame matches");
  CHECK(lrec.open_popup_flags == 1U, "open_popup flags == 1");

  CHECK_EQ_I32(lrec.update_popup_calls, 1, "request_update_child_popup_frame fired");
  CHECK_EQ_I32(lrec.update_popup_id, 77, "update_popup id == 77");
  CHECK(lrec.update_popup_x == 20.0 && lrec.update_popup_y == 40.0 &&
            lrec.update_popup_w == 240.0 && lrec.update_popup_h == 150.0,
        "update_popup frame matches");
  CHECK_EQ_I32(lrec.update_popup_visible, 0, "update_popup visible == 0");

  CHECK_EQ_I32(lrec.set_title_calls, 1, "request_set_window_title fired");
  /* "Renamed 标题 ✨" in UTF-16: 8 ASCII + 0x6807,0x9898 + ' ' + 0x2728 => 12 code units */
  CHECK_EQ_I32(lrec.set_title_len, 12, "set_title UTF-16 len == 12");
  CHECK(lrec.set_title[8] == 0x6807U && lrec.set_title[9] == 0x9898U &&
            lrec.set_title[11] == 0x2728U,
        "set_title UTF-16 CJK + sparkle exact");

  CHECK_EQ_I32(lrec.close_window_calls, 1, "request_close_window fired");
  CHECK_EQ_I32(lrec.close_window_force, 1, "close_window force == 1");

  CHECK_EQ_I32(lrec.set_appearance_calls, 1, "request_set_window_appearance fired");
  CHECK_EQ_I32(lrec.set_appearance_tag, PRISM_WINDOW_APPEARANCE_DARK, "set_appearance tag == DARK");

  /* All 6 lifecycle callbacks * 3 reentrancy checks = 18/18 blocked! */
  CHECK_EQ_I32(lrec.reentrancy_checks_total, 18, "all 18 reentrancy probes ran");
  CHECK_EQ_I32(lrec.reentrancy_checks_passed, 18, "all 18 reentrant calls returned PRISM_ERR_REENTRANCY");

  /* 4. CloseRequested while allow_close == false (vetoed): window stays alive & route stays registered! */
  CHECK_EQ_I32(prism_bridge_window_dispatch_event(wh, &ev_cr), PRISM_OK, "vetoed CloseRequested dispatch");
  CHECK_EQ_I32(mw_commit_and_ack(wh, &wctx, NULL), PRISM_OK, "ack vetoed CloseRequested frame");
  CHECK_EQ_I32(prism_bridge_window_is_alive(wh), 1, "vetoed window still alive");
  CHECK_EQ_I32(prism_bridge_window_active_count(), 1, "vetoed active_count == 1");
  prism_window_router_stats_t rstats_veto = prism_bridge_window_get_router_stats();
  CHECK(rstats_veto.registered_windows == 1, "vetoed route kept registered");

  /* Vetoed CloseRequested via dispatch_event_only: no frame emitted, stays alive & registered. */
  int32_t commits_before_only = wctx.commit_calls;
  CHECK_EQ_I32(prism_bridge_window_dispatch_event_only(wh, &ev_cr), PRISM_OK, "vetoed CloseRequested dispatch_only");
  CHECK_EQ_I32(wctx.commit_calls, commits_before_only, "vetoed dispatch_only emitted 0 commits");
  CHECK_EQ_I32(prism_bridge_window_is_alive(wh), 1, "vetoed dispatch_only window still alive");
  CHECK(prism_bridge_window_get_router_stats().registered_windows == 1, "vetoed dispatch_only route kept");

  /* 5. Toggle allow_close = true (MenuCommand 950), then dispatch CloseRequested -> approved! */
  prism_host_event_t ev_allow = prism_event_menu_command(950, PRISM_MENU_COMMAND_SOURCE_PROGRAMMATIC);
  CHECK_EQ_I32(prism_bridge_window_dispatch_event_only(wh, &ev_allow), PRISM_OK, "enable allow_close");
  int32_t commits_before_close = wctx.commit_calls;
  CHECK_EQ_I32(prism_bridge_window_dispatch_event(wh, &ev_cr), PRISM_OK, "approved CloseRequested");
  CHECK_EQ_I32(wctx.commit_calls, commits_before_close + 1, "approved CloseRequested emitted teardown commit");
  CHECK_EQ_I32(prism_text_pool_commit_candidate_sync(&wctx.pool, &wctx.staged, NULL, NULL, NULL), PRISM_OK, "apply teardown commit");
  wctx.has_staged = 0;

  CHECK_EQ_I32(prism_bridge_window_is_alive(wh), 0, "approved CloseRequested window is_alive == 0");
  CHECK_EQ_I32(prism_bridge_window_active_count(), 0, "approved CloseRequested active_count == 0");
  prism_window_router_stats_t rstats_after = prism_bridge_window_get_router_stats();
  CHECK(rstats_after.registered_windows == 0, "approved CloseRequested unregistered g_routes");
  CHECK(rstats_after.dropped_commit_callbacks == 0 && rstats_after.dropped_lifecycle_callbacks == 0,
        "approved CloseRequested had zero dropped callbacks");

  prism_session_diagnostics_t diag;
  memset(&diag, 0, sizeof(diag));
  CHECK_EQ_I32(prism_bridge_window_get_diagnostics(wh, &diag), PRISM_OK, "post-CloseRequested diag");
  CHECK_EQ_I32(diag.is_strictly_clean, 1, "post-CloseRequested is_strictly_clean == 1");
  CHECK(wctx.pool.active_count == 0U, "post-CloseRequested text_pool active == 0");
  CHECK_EQ_I32(wctx.pool.violation_count, 0, "post-CloseRequested text_pool violations == 0");
  CHECK_EQ_I32(prism_bridge_unregister_wake(wh, &wrec), PRISM_OK, "unregister probe wake");
  mw_win_ctx_deinit(&wctx);

  /* 6. CloseRequested approved via dispatch_event_only (window without close interceptors). */
  mw_win_ctx_t wctx2;
  mw_win_ctx_init(&wctx2, 201);
  prism_window_callbacks_t wcb2 = {&wctx2, mw_cb_measure_text, mw_cb_release_layout_text, mw_cb_on_frame_commit};
  uint64_t wh2 = PRISM_INVALID_WINDOW_HANDLE;
  CHECK_EQ_I32(prism_bridge_window_create(PRISM_APP_KIND_COUNTER, 320.0, 200.0, 1.0, &wcb2, &wh2), PRISM_OK, "create counter for dispatch_only CloseRequested");
  CHECK_EQ_I32(prism_bridge_window_render_frame(wh2), PRISM_OK, "counter frame 0");
  CHECK_EQ_I32(mw_commit_and_ack(wh2, &wctx2, NULL), PRISM_OK, "counter ack frame 0");
  int32_t c2_before = wctx2.commit_calls;
  CHECK_EQ_I32(prism_bridge_window_dispatch_event_only(wh2, &ev_cr), PRISM_OK, "dispatch_only approved CloseRequested");
  CHECK_EQ_I32(wctx2.commit_calls, c2_before + 1, "dispatch_only CloseRequested emitted teardown commit");
  CHECK_EQ_I32(prism_text_pool_commit_candidate_sync(&wctx2.pool, &wctx2.staged, NULL, NULL, NULL), PRISM_OK, "apply dispatch_only teardown");
  wctx2.has_staged = 0;
  CHECK_EQ_I32(prism_bridge_window_is_alive(wh2), 0, "dispatch_only CloseRequested is_alive == 0");
  CHECK_EQ_I32(prism_bridge_window_active_count(), 0, "dispatch_only CloseRequested active_count == 0");
  CHECK(prism_bridge_window_get_router_stats().registered_windows == 0, "dispatch_only CloseRequested unregistered g_routes");
  CHECK_EQ_I32(prism_bridge_window_get_diagnostics(wh2, &diag), PRISM_OK, "dispatch_only CloseRequested diag");
  CHECK_EQ_I32(diag.is_strictly_clean, 1, "dispatch_only CloseRequested is_strictly_clean == 1");
  CHECK_EQ_I32(prism_bridge_runtime_is_clean(), 1, "runtime_is_clean == 1");
  mw_win_ctx_deinit(&wctx2);
}

/* ---- M-03.1: PRMS v1 codec, prism_native_slot_tree transactional safety & 200-round E2E ---- */

static void prms_write_u32_le(uint8_t *dst, uint32_t v) {
  dst[0] = (uint8_t)(v & 0xFFU);
  dst[1] = (uint8_t)((v >> 8) & 0xFFU);
  dst[2] = (uint8_t)((v >> 16) & 0xFFU);
  dst[3] = (uint8_t)((v >> 24) & 0xFFU);
}

static void prms_write_i32_le(uint8_t *dst, int32_t v) {
  prms_write_u32_le(dst, (uint32_t)v);
}

static void prms_write_f64_le(uint8_t *dst, double v) {
  uint64_t bits = 0;
  memcpy(&bits, &v, sizeof(bits));
  for (int i = 0; i < 8; i++) {
    dst[i] = (uint8_t)((bits >> (i * 8)) & 0xFFU);
  }
}

static void prms_write_record(
    uint8_t *dst,
    int32_t slot_id,
    int32_t kind,
    int32_t z_order,
    int32_t flags,
    double x,
    double y,
    double w,
    double h,
    double cx,
    double cy,
    double cw,
    double ch,
    double radius) {
  memset(dst, 0, PRISM_NATIVE_SLOT_RECORD_BYTES);
  prms_write_i32_le(dst + 0, slot_id);
  prms_write_i32_le(dst + 4, kind);
  prms_write_i32_le(dst + 8, z_order);
  prms_write_i32_le(dst + 12, flags);
  prms_write_i32_le(dst + 16, 0);
  prms_write_i32_le(dst + 20, 0);
  prms_write_f64_le(dst + 24, x);
  prms_write_f64_le(dst + 32, y);
  prms_write_f64_le(dst + 40, w);
  prms_write_f64_le(dst + 48, h);
  prms_write_f64_le(dst + 56, cx);
  prms_write_f64_le(dst + 64, cy);
  prms_write_f64_le(dst + 72, cw);
  prms_write_f64_le(dst + 80, ch);
  prms_write_f64_le(dst + 88, radius);
}

typedef struct nslot_hook_stats {
  int32_t reset_calls;
  int32_t upsert_new_calls;
  int32_t upsert_update_calls;
  int32_t remove_calls;
  int32_t last_removed_id;
} nslot_hook_stats_t;

static void nslot_on_reset(void *user_data) {
  nslot_hook_stats_t *st = (nslot_hook_stats_t *)user_data;
  st->reset_calls += 1;
}

static void nslot_on_upsert(
    void *user_data,
    const prism_native_slot_node_t *slot,
    int32_t is_new) {
  nslot_hook_stats_t *st = (nslot_hook_stats_t *)user_data;
  (void)slot;
  if (is_new) {
    st->upsert_new_calls += 1;
  } else {
    st->upsert_update_calls += 1;
  }
}

static void nslot_on_remove(void *user_data, int32_t slot_id) {
  nslot_hook_stats_t *st = (nslot_hook_stats_t *)user_data;
  st->remove_calls += 1;
  st->last_removed_id = slot_id;
}

static void nslot_visit_count(const prism_native_slot_node_t *slot, void *ctx) {
  int32_t *sum = (int32_t *)ctx;
  *sum += slot->slot_id;
}

static void test_m03_prms_decoder_and_slot_tree_transactional(void) {
  nslot_hook_stats_t hstats;
  memset(&hstats, 0, sizeof(hstats));
  prism_native_slot_tree_hooks_t hooks = {
      &hstats, nslot_on_reset, nslot_on_upsert, nslot_on_remove};
  prism_native_slot_tree_t tree;
  prism_native_slot_tree_init(&tree, &hooks);

  /* Build valid PRMS packet: 1 removed_id (odd -> 4B pad) + 2 upserts = 32 + 8 + 192 = 232B */
  uint8_t pkt[232];
  memset(pkt, 0, sizeof(pkt));
  prms_write_u32_le(pkt + 0, PRISM_NATIVE_SLOT_UPDATE_MAGIC);
  prms_write_i32_le(pkt + 4, PRISM_PROTOCOL_VERSION);
  prms_write_i32_le(pkt + 8, (int32_t)sizeof(pkt));
  prms_write_i32_le(pkt + 12, 1); /* seq */
  prms_write_i32_le(pkt + 16, 0); /* flags */
  prms_write_i32_le(pkt + 20, 1); /* remove_count */
  prms_write_i32_le(pkt + 24, 2); /* upsert_count */
  prms_write_i32_le(pkt + 28, 0); /* reserved */
  prms_write_i32_le(pkt + 32, 99); /* removed slot 99 */
  prms_write_i32_le(pkt + 36, 0);  /* odd remove_count zero pad */
  prms_write_record(
      pkt + 40,
      10,
      PRISM_NATIVE_SLOT_KIND_EXTERNAL_VIEW,
      -2,
      PRISM_NATIVE_SLOT_FLAG_VISIBLE,
      12.5,
      24.25,
      320.0,
      180.0,
      0.0,
      0.0,
      0.0,
      0.0,
      6.0);
  prms_write_record(
      pkt + 40 + 96,
      20,
      PRISM_NATIVE_SLOT_KIND_VIDEO_SURFACE,
      5,
      PRISM_NATIVE_SLOT_FLAG_HAS_CLIP,
      40.0,
      80.0,
      640.0,
      360.0,
      50.0,
      90.0,
      300.0,
      150.0,
      12.0);

  int32_t err_off = -1;
  CHECK_EQ_I32(prism_native_slot_tree_apply_bytes(&tree, pkt, sizeof(pkt), &err_off), PRISM_OK,
               "apply valid PRMS packet");
  CHECK_EQ_I32(prism_native_slot_tree_live_count(&tree), 2, "live_count == 2");
  CHECK_EQ_I32(prism_native_slot_tree_visible_count(&tree), 1, "visible_count == 1");
  CHECK_EQ_I32(hstats.upsert_new_calls, 2, "2 new slot upserts");
  int32_t id_sum = 0;
  CHECK_EQ_I32(prism_native_slot_tree_for_each(&tree, nslot_visit_count, &id_sum), 2, "for_each visited 2");
  CHECK_EQ_I32(id_sum, 30, "for_each slot_id sum == 30");

  const prism_native_slot_node_t *n10 = prism_native_slot_tree_find(&tree, 10);
  CHECK(n10 != NULL, "find slot 10");
  if (n10 != NULL) {
    CHECK_EQ_I32(n10->kind, PRISM_NATIVE_SLOT_KIND_EXTERNAL_VIEW, "slot 10 kind");
    CHECK_EQ_I32(n10->z_order, -2, "slot 10 z_order");
    CHECK_EQ_I32(prism_native_slot_node_is_visible(n10), 1, "slot 10 visible");
    CHECK_EQ_I32(prism_native_slot_node_has_clip(n10), 0, "slot 10 !has_clip");
    CHECK(fabs(n10->bounds.x - 12.5) < 1e-6 && fabs(n10->bounds.width - 320.0) < 1e-6, "slot 10 bounds");
    CHECK(fabs(n10->corner_radius - 6.0) < 1e-6, "slot 10 radius");
  }
  const prism_native_slot_node_t *n20 = prism_native_slot_tree_find(&tree, 20);
  CHECK(n20 != NULL, "find slot 20");
  if (n20 != NULL) {
    CHECK_EQ_I32(n20->kind, PRISM_NATIVE_SLOT_KIND_VIDEO_SURFACE, "slot 20 kind");
    CHECK_EQ_I32(prism_native_slot_node_is_visible(n20), 0, "slot 20 hidden");
    CHECK_EQ_I32(prism_native_slot_node_has_clip(n20), 1, "slot 20 has_clip");
    CHECK(fabs(n20->clip_rect.width - 300.0) < 1e-6 && fabs(n20->clip_rect.height - 150.0) < 1e-6,
          "slot 20 clip_rect");
  }

  /* Exhaustive malformed packet rejection & transactional non-pollution checks */
  int64_t updates_before = tree.update_count;
  nslot_hook_stats_t hooks_before = hstats;
  uint8_t bad[240];

  /* Truncated header */
  CHECK_EQ_I32(prism_native_slot_tree_apply_bytes(&tree, pkt, 24, &err_off), PRISM_ERR_TRUNCATED_HEADER, "truncated header");
  /* Bad magic */
  memcpy(bad, pkt, sizeof(pkt));
  prms_write_u32_le(bad + 0, PRISM_IMAGE_UPDATE_MAGIC);
  CHECK_EQ_I32(prism_native_slot_tree_apply_bytes(&tree, bad, sizeof(pkt), &err_off), PRISM_ERR_INVALID_MAGIC, "bad magic");
  /* Bad version */
  memcpy(bad, pkt, sizeof(pkt));
  prms_write_i32_le(bad + 4, 2);
  CHECK_EQ_I32(prism_native_slot_tree_apply_bytes(&tree, bad, sizeof(pkt), &err_off), PRISM_ERR_UNSUPPORTED_VERSION, "bad version");
  /* Unaligned length */
  CHECK_EQ_I32(prism_native_slot_tree_apply_bytes(&tree, pkt, sizeof(pkt) - 4, &err_off), PRISM_ERR_UNALIGNED_LENGTH, "unaligned len");
  /* Length mismatch (< 32) */
  memcpy(bad, pkt, sizeof(pkt));
  prms_write_i32_le(bad + 8, 24);
  CHECK_EQ_I32(prism_native_slot_tree_apply_bytes(&tree, bad, sizeof(pkt), &err_off), PRISM_ERR_LENGTH_MISMATCH, "len mismatch");
  /* Truncated payload */
  CHECK_EQ_I32(prism_native_slot_tree_apply_bytes(&tree, pkt, sizeof(pkt) - 8, &err_off), PRISM_ERR_TRUNCATED_PAYLOAD, "truncated payload");
  /* Trailing bytes */
  memset(bad, 0, sizeof(bad));
  memcpy(bad, pkt, sizeof(pkt));
  CHECK_EQ_I32(prism_native_slot_tree_apply_bytes(&tree, bad, sizeof(pkt) + 8, &err_off), PRISM_ERR_TRAILING_BYTES, "trailing bytes");
  /* Internal slack bytes */
  prms_write_i32_le(bad + 8, (int32_t)(sizeof(pkt) + 8));
  CHECK_EQ_I32(prism_native_slot_tree_apply_bytes(&tree, bad, sizeof(pkt) + 8, &err_off), PRISM_ERR_TRAILING_BYTES, "internal slack bytes");
  /* Non-zero header reserved */
  memcpy(bad, pkt, sizeof(pkt));
  prms_write_i32_le(bad + 28, 1);
  CHECK_EQ_I32(prism_native_slot_tree_apply_bytes(&tree, bad, sizeof(pkt), &err_off), PRISM_ERR_NON_ZERO_PADDING, "header reserved");
  /* Non-zero odd remove pad */
  memcpy(bad, pkt, sizeof(pkt));
  prms_write_i32_le(bad + 36, 1);
  CHECK_EQ_I32(prism_native_slot_tree_apply_bytes(&tree, bad, sizeof(pkt), &err_off), PRISM_ERR_NON_ZERO_PADDING, "odd remove pad");
  /* Invalid kind */
  memcpy(bad, pkt, sizeof(pkt));
  prms_write_i32_le(bad + 40 + 4, 3);
  CHECK_EQ_I32(prism_native_slot_tree_apply_bytes(&tree, bad, sizeof(pkt), &err_off), PRISM_ERR_INVALID_ENUM_TAG, "invalid kind");
  /* Invalid record flags */
  memcpy(bad, pkt, sizeof(pkt));
  prms_write_i32_le(bad + 40 + 12, 4);
  CHECK_EQ_I32(prism_native_slot_tree_apply_bytes(&tree, bad, sizeof(pkt), &err_off), PRISM_ERR_INVALID_FLAGS, "invalid rec flags");
  /* Non-zero record reserved0 / reserved1 */
  memcpy(bad, pkt, sizeof(pkt));
  prms_write_i32_le(bad + 40 + 16, 1);
  CHECK_EQ_I32(prism_native_slot_tree_apply_bytes(&tree, bad, sizeof(pkt), &err_off), PRISM_ERR_NON_ZERO_PADDING, "rec reserved0");
  memcpy(bad, pkt, sizeof(pkt));
  prms_write_i32_le(bad + 40 + 20, 1);
  CHECK_EQ_I32(prism_native_slot_tree_apply_bytes(&tree, bad, sizeof(pkt), &err_off), PRISM_ERR_NON_ZERO_PADDING, "rec reserved1");
  /* Duplicate slot_id in upserts */
  memcpy(bad, pkt, sizeof(pkt));
  prms_write_i32_le(bad + 40 + 96, 10);
  CHECK_EQ_I32(prism_native_slot_tree_apply_bytes(&tree, bad, sizeof(pkt), &err_off), PRISM_ERR_INVALID_VALUE, "duplicate slot_id");
  /* Overlap between removed_ids (99) and upsert */
  memcpy(bad, pkt, sizeof(pkt));
  prms_write_i32_le(bad + 40, 99);
  CHECK_EQ_I32(prism_native_slot_tree_apply_bytes(&tree, bad, sizeof(pkt), &err_off), PRISM_ERR_INVALID_VALUE, "removed/upsert overlap");
  /* NaN in x */
  memcpy(bad, pkt, sizeof(pkt));
  prms_write_u32_le(bad + 40 + 24, 0x00000000U);
  prms_write_u32_le(bad + 40 + 28, 0x7FF80000U);
  CHECK_EQ_I32(prism_native_slot_tree_apply_bytes(&tree, bad, sizeof(pkt), &err_off), PRISM_ERR_NON_FINITE_FLOAT, "NaN x");
  /* +Inf in height */
  memcpy(bad, pkt, sizeof(pkt));
  prms_write_u32_le(bad + 40 + 48, 0x00000000U);
  prms_write_u32_le(bad + 40 + 52, 0x7FF00000U);
  CHECK_EQ_I32(prism_native_slot_tree_apply_bytes(&tree, bad, sizeof(pkt), &err_off), PRISM_ERR_NON_FINITE_FLOAT, "Inf height");
  /* Negative width */
  memcpy(bad, pkt, sizeof(pkt));
  prms_write_f64_le(bad + 40 + 40, -1.0);
  CHECK_EQ_I32(prism_native_slot_tree_apply_bytes(&tree, bad, sizeof(pkt), &err_off), PRISM_ERR_INVALID_VALUE, "negative width");
  /* Negative corner_radius */
  memcpy(bad, pkt, sizeof(pkt));
  prms_write_f64_le(bad + 40 + 88, -0.5);
  CHECK_EQ_I32(prism_native_slot_tree_apply_bytes(&tree, bad, sizeof(pkt), &err_off), PRISM_ERR_INVALID_VALUE, "negative corner_radius");
  /* Non-zero clip_x when !has_clip */
  memcpy(bad, pkt, sizeof(pkt));
  prms_write_f64_le(bad + 40 + 56, 1.0);
  CHECK_EQ_I32(prism_native_slot_tree_apply_bytes(&tree, bad, sizeof(pkt), &err_off), PRISM_ERR_INVALID_VALUE, "non-zero clip when !has_clip");

  /* Verify transactional integrity: tree state & hooks completely untouched by all failed packets */
  CHECK(tree.update_count == updates_before, "transactional: update_count unchanged");
  CHECK_EQ_I32(prism_native_slot_tree_live_count(&tree), 2, "transactional: live_count unchanged");
  CHECK_EQ_I32(hstats.reset_calls, hooks_before.reset_calls, "transactional: reset_calls unchanged");
  CHECK_EQ_I32(hstats.upsert_new_calls, hooks_before.upsert_new_calls, "transactional: upsert_new unchanged");
  CHECK_EQ_I32(hstats.remove_calls, hooks_before.remove_calls, "transactional: remove_calls unchanged");

  /* Full reset clears all live slots and fires remove + reset hooks */
  uint8_t reset_pkt[32];
  memset(reset_pkt, 0, sizeof(reset_pkt));
  prms_write_u32_le(reset_pkt + 0, PRISM_NATIVE_SLOT_UPDATE_MAGIC);
  prms_write_i32_le(reset_pkt + 4, PRISM_PROTOCOL_VERSION);
  prms_write_i32_le(reset_pkt + 8, 32);
  prms_write_i32_le(reset_pkt + 12, 2);
  prms_write_i32_le(reset_pkt + 16, PRISM_NATIVE_SLOT_UPDATE_FLAG_FULL_RESET);
  CHECK_EQ_I32(prism_native_slot_tree_apply_bytes(&tree, reset_pkt, sizeof(reset_pkt), &err_off), PRISM_OK, "apply full_reset");
  CHECK_EQ_I32(prism_native_slot_tree_live_count(&tree), 0, "full_reset live_count == 0");
  CHECK_EQ_I32(hstats.remove_calls, 2, "full_reset fired 2 remove hooks");
  CHECK_EQ_I32(hstats.reset_calls, 1, "full_reset fired 1 reset hook");

  prism_native_slot_tree_destroy(&tree);
}

typedef struct m03_slot_cb_ctx {
  prism_native_slot_tree_t tree;
  int32_t callback_calls;
  int32_t last_apply_rc;
  int32_t probe_reentrancy;
  int32_t reentrancy_checks_total;
  int32_t reentrancy_checks_passed;
} m03_slot_cb_ctx_t;

static void m03_on_native_slot_update(
    void *user_data,
    uint64_t window_handle,
    const uint8_t *update_bytes,
    int32_t update_len) {
  m03_slot_cb_ctx_t *ctx = (m03_slot_cb_ctx_t *)user_data;
  ctx->callback_calls += 1;
  int32_t err_off = -1;
  ctx->last_apply_rc = prism_native_slot_tree_apply_bytes(
      &ctx->tree, update_bytes, (size_t)update_len, &err_off);
  if (ctx->probe_reentrancy) {
    ctx->reentrancy_checks_total += 3;
    if (prism_bridge_window_request_native_slot_full_reset(window_handle) == PRISM_ERR_REENTRANCY) {
      ctx->reentrancy_checks_passed += 1;
    }
    if (prism_bridge_window_render_frame(window_handle) == PRISM_ERR_REENTRANCY) {
      ctx->reentrancy_checks_passed += 1;
    }
    if (prism_bridge_window_is_alive(window_handle) == PRISM_ERR_REENTRANCY) {
      ctx->reentrancy_checks_passed += 1;
    }
    ctx->probe_reentrancy = 0;
  }
}

static void test_m03_native_slot_roundtrip_reentrancy_and_200_round_stress(void) {
  mw_win_ctx_t wctx;
  mw_win_ctx_init(&wctx, 300);
  prism_window_callbacks_t wcb = {
      &wctx, mw_cb_measure_text, mw_cb_release_layout_text, mw_cb_on_frame_commit};
  uint64_t wh = PRISM_INVALID_WINDOW_HANDLE;
  CHECK_EQ_I32(
      prism_bridge_window_create_native_slot_probe(400.0, 320.0, 1.0, &wcb, &wh),
      PRISM_OK,
      "create native_slot_probe");

  m03_slot_cb_ctx_t sctx;
  memset(&sctx, 0, sizeof(sctx));
  prism_native_slot_tree_init(&sctx.tree, NULL);
  sctx.probe_reentrancy = 1;
  prism_window_native_slot_callbacks_t scb = {&sctx, m03_on_native_slot_update};
  CHECK_EQ_I32(prism_bridge_window_set_native_slot_callbacks(wh, &scb), PRISM_OK,
               "set native_slot callbacks");

  /* Frame 0: slots 1 (unclipped), 2 (clipped in ScrollView), 3 (dynamic OwnerScope) */
  CHECK_EQ_I32(prism_bridge_window_render_frame(wh), PRISM_OK, "slot probe frame 0");
  CHECK_EQ_I32(mw_commit_and_ack(wh, &wctx, NULL), PRISM_OK, "ack frame 0");
  CHECK_EQ_I32(sctx.callback_calls, 1, "frame 0 emitted 1 PRMS packet");
  CHECK_EQ_I32(sctx.last_apply_rc, PRISM_OK, "frame 0 PRMS applied cleanly");
  CHECK_EQ_I32(sctx.reentrancy_checks_total, 3, "3 reentrancy checks ran inside on_native_slot_update");
  CHECK_EQ_I32(sctx.reentrancy_checks_passed, 3, "all 3 reentrant calls blocked by in_host_callback");
  CHECK_EQ_I32(prism_native_slot_tree_live_count(&sctx.tree), 3, "frame 0 live_count == 3");
  CHECK_EQ_I32(prism_native_slot_tree_visible_count(&sctx.tree), 3, "frame 0 visible_count == 3");

  const prism_native_slot_node_t *s1 = prism_native_slot_tree_find(&sctx.tree, 1);
  CHECK(s1 != NULL && s1->kind == PRISM_NATIVE_SLOT_KIND_EXTERNAL_VIEW &&
            prism_native_slot_node_is_visible(s1) == 1 &&
            prism_native_slot_node_has_clip(s1) == 0 &&
            fabs(s1->bounds.x - 20.0) < 1e-4 && fabs(s1->bounds.y - 10.0) < 1e-4 &&
            fabs(s1->bounds.width - 180.0) < 1e-4 && fabs(s1->bounds.height - 60.0) < 1e-4 &&
            fabs(s1->clip_rect.width) < 1e-6 && fabs(s1->corner_radius - 6.0) < 1e-4,
        "slot 1 unclipped ExternalView exact");

  const prism_native_slot_node_t *s2 = prism_native_slot_tree_find(&sctx.tree, 2);
  CHECK(s2 != NULL && s2->kind == PRISM_NATIVE_SLOT_KIND_VIDEO_SURFACE &&
            prism_native_slot_node_is_visible(s2) == 1 &&
            prism_native_slot_node_has_clip(s2) == 1 &&
            fabs(s2->bounds.width - 160.0) < 1e-4 && fabs(s2->bounds.height - 100.0) < 1e-4 &&
            fabs(s2->clip_rect.width - 160.0) < 1e-4 && fabs(s2->clip_rect.height - 60.0) < 1e-4 &&
            fabs(s2->corner_radius - 12.0) < 1e-4,
        "slot 2 clipped VideoSurface intersection exact");

  /* IdleTick emits 0 PRMS updates */
  prism_host_event_t ev_idle = prism_event_idle_tick();
  CHECK_EQ_I32(prism_bridge_window_dispatch_event(wh, &ev_idle), PRISM_OK, "idle tick");
  CHECK_EQ_I32(mw_commit_and_ack(wh, &wctx, NULL), PRISM_OK, "ack idle");
  CHECK_EQ_I32(sctx.callback_calls, 1, "idle frame emitted 0 PRMS updates");

  /* Cmd 960: visible() == false -> slot 1 hidden */
  prism_host_event_t ev_vis = prism_event_menu_command(960, PRISM_MENU_COMMAND_SOURCE_PROGRAMMATIC);
  CHECK_EQ_I32(prism_bridge_window_dispatch_event(wh, &ev_vis), PRISM_OK, "toggle slot1 visible off");
  CHECK_EQ_I32(mw_commit_and_ack(wh, &wctx, NULL), PRISM_OK, "ack vis off");
  CHECK_EQ_I32(prism_native_slot_node_is_visible(prism_native_slot_tree_find(&sctx.tree, 1)), 0,
               "slot 1 visible() == false hides slot");
  CHECK_EQ_I32(prism_bridge_window_dispatch_event(wh, &ev_vis), PRISM_OK, "toggle slot1 visible on");
  CHECK_EQ_I32(mw_commit_and_ack(wh, &wctx, NULL), PRISM_OK, "ack vis on");
  CHECK_EQ_I32(prism_native_slot_node_is_visible(prism_native_slot_tree_find(&sctx.tree, 1)), 1,
               "slot 1 visible() == true restores slot");

  /* Cmd 961: Display::None -> slot 1 hidden */
  prism_host_event_t ev_none = prism_event_menu_command(961, PRISM_MENU_COMMAND_SOURCE_PROGRAMMATIC);
  CHECK_EQ_I32(prism_bridge_window_dispatch_event(wh, &ev_none), PRISM_OK, "slot1 Display::None on");
  CHECK_EQ_I32(mw_commit_and_ack(wh, &wctx, NULL), PRISM_OK, "ack Display::None on");
  CHECK_EQ_I32(prism_native_slot_node_is_visible(prism_native_slot_tree_find(&sctx.tree, 1)), 0,
               "slot 1 Display::None hides slot");
  CHECK_EQ_I32(prism_bridge_window_dispatch_event(wh, &ev_none), PRISM_OK, "slot1 Display::None off");
  CHECK_EQ_I32(mw_commit_and_ack(wh, &wctx, NULL), PRISM_OK, "ack Display::None off");
  CHECK_EQ_I32(prism_native_slot_node_is_visible(prism_native_slot_tree_find(&sctx.tree, 1)), 1,
               "slot 1 Display::Block restores slot");

  /* Cmd 963/964: ScrollView scrolls slot 2 completely outside clip -> effective_visible = 0, then back */
  prism_host_event_t ev_scroll_out = prism_event_menu_command(963, PRISM_MENU_COMMAND_SOURCE_PROGRAMMATIC);
  CHECK_EQ_I32(prism_bridge_window_dispatch_event(wh, &ev_scroll_out), PRISM_OK, "scroll slot2 out");
  CHECK_EQ_I32(mw_commit_and_ack(wh, &wctx, NULL), PRISM_OK, "ack scroll out");
  s2 = prism_native_slot_tree_find(&sctx.tree, 2);
  CHECK(s2 != NULL && prism_native_slot_node_has_clip(s2) == 1 &&
            prism_native_slot_node_is_visible(s2) == 0 &&
            fabs(s2->clip_rect.height) < 1e-6,
        "completely clipped slot 2 has effective_visible == 0");

  prism_host_event_t ev_scroll_in = prism_event_menu_command(964, PRISM_MENU_COMMAND_SOURCE_PROGRAMMATIC);
  CHECK_EQ_I32(prism_bridge_window_dispatch_event(wh, &ev_scroll_in), PRISM_OK, "scroll slot2 in");
  CHECK_EQ_I32(mw_commit_and_ack(wh, &wctx, NULL), PRISM_OK, "ack scroll in");
  s2 = prism_native_slot_tree_find(&sctx.tree, 2);
  CHECK(s2 != NULL && prism_native_slot_node_is_visible(s2) == 1 &&
            fabs(s2->clip_rect.height - 60.0) < 1e-4,
        "scrolled-back slot 2 visible again");

  /* Cmd 965: OwnerScope unmount emits removal record for slot 3 */
  prism_host_event_t ev_slot3 = prism_event_menu_command(965, PRISM_MENU_COMMAND_SOURCE_PROGRAMMATIC);
  CHECK_EQ_I32(prism_bridge_window_dispatch_event(wh, &ev_slot3), PRISM_OK, "unmount slot 3");
  CHECK_EQ_I32(mw_commit_and_ack(wh, &wctx, NULL), PRISM_OK, "ack unmount slot 3");
  CHECK_EQ_I32(prism_native_slot_tree_live_count(&sctx.tree), 2, "unmount slot 3 -> live_count == 2");
  CHECK(prism_native_slot_tree_find(&sctx.tree, 3) == NULL, "slot 3 removed from C11 mirror");

  /* Request explicit full_reset */
  int64_t resets_before = sctx.tree.reset_count;
  CHECK_EQ_I32(prism_bridge_window_request_native_slot_full_reset(wh), PRISM_OK, "request full_reset");
  CHECK_EQ_I32(prism_bridge_window_render_frame(wh), PRISM_OK, "render full_reset");
  CHECK_EQ_I32(mw_commit_and_ack(wh, &wctx, NULL), PRISM_OK, "ack full_reset");
  CHECK(sctx.tree.reset_count == resets_before + 1, "full_reset applied");
  CHECK_EQ_I32(prism_native_slot_tree_live_count(&sctx.tree), 2, "full_reset preserved 2 live slots");

  /* 200-round dynamic add/remove stress (400 frames via cmd 966) */
  prism_host_event_t ev_stress = prism_event_menu_command(966, PRISM_MENU_COMMAND_SOURCE_PROGRAMMATIC);
  for (int32_t r = 1; r <= 200; r++) {
    CHECK_EQ_I32(prism_bridge_window_dispatch_event(wh, &ev_stress), PRISM_OK, "stress mount");
    CHECK_EQ_I32(mw_commit_and_ack(wh, &wctx, NULL), PRISM_OK, "stress ack mount");
    CHECK_EQ_I32(prism_native_slot_tree_live_count(&sctx.tree), 3, "stress live_count == 3");
    CHECK(prism_native_slot_tree_find(&sctx.tree, 100 + r) != NULL, "stress slot present");

    CHECK_EQ_I32(prism_bridge_window_dispatch_event(wh, &ev_stress), PRISM_OK, "stress unmount");
    CHECK_EQ_I32(mw_commit_and_ack(wh, &wctx, NULL), PRISM_OK, "stress ack unmount");
    CHECK_EQ_I32(prism_native_slot_tree_live_count(&sctx.tree), 2, "stress live_count == 2");
    CHECK(prism_native_slot_tree_find(&sctx.tree, 100 + r) == NULL, "stress slot removed");
  }

  /* Window destroy emits full_reset PRMS clearing all live slots */
  int64_t resets_before_destroy = sctx.tree.reset_count;
  CHECK_EQ_I32(prism_bridge_window_destroy(wh), PRISM_OK, "destroy slot probe window");
  CHECK_EQ_I32(prism_text_pool_commit_candidate_sync(&wctx.pool, &wctx.staged, NULL, NULL, NULL), PRISM_OK,
               "apply teardown commit");
  wctx.has_staged = 0;
  CHECK(sctx.tree.reset_count == resets_before_destroy + 1, "destroy emitted PRMS full_reset");
  CHECK_EQ_I32(prism_native_slot_tree_live_count(&sctx.tree), 0, "post-destroy slot_live == 0");

  prism_session_diagnostics_t diag;
  memset(&diag, 0, sizeof(diag));
  CHECK_EQ_I32(prism_bridge_window_get_diagnostics(wh, &diag), PRISM_OK, "slot probe diag");
  CHECK_EQ_I32(diag.is_window_strictly_clean, 1, "slot probe window strictly clean");
  CHECK_EQ_I32(diag.is_strictly_clean, 1, "slot probe runtime strictly clean");
  CHECK_EQ_I32(prism_bridge_window_active_count(), 0, "active_windows == 0");
  CHECK_EQ_I32(prism_bridge_runtime_is_clean(), 1, "runtime_clean == 1");

  prism_native_slot_tree_destroy(&sctx.tree);
  mw_win_ctx_deinit(&wctx);
}

/* ---- Test 48 (M-04 / D-05): PRMA v1 +60 identifier_u16 UTF-16 roundtrip, dynamic updates & adversarial checks ---- */

static size_t build_prma_single_node_pkt(
    uint8_t *buf,
    size_t cap,
    int32_t seq,
    int32_t flags,
    int32_t node_id,
    int32_t parent_id,
    int32_t role_tag,
    const uint16_t *name_u16,
    int32_t name_len,
    const uint16_t *val_u16,
    int32_t val_len,
    const uint16_t *id_u16,
    int32_t id_len) {
  int32_t aligned = prism_a11y_node_record_aligned_bytes_ex(0, name_len, val_len, id_len);
  size_t total = (size_t)PRISM_A11Y_UPDATE_HEADER_BYTES + (size_t)aligned;
  if (aligned < PRISM_A11Y_NODE_HEADER_BYTES || total > cap) {
    return 0U;
  }
  memset(buf, 0, total);
  test_wr_i32_le(buf + 0, (int32_t)PRISM_A11Y_UPDATE_MAGIC);
  test_wr_i32_le(buf + 4, PRISM_PROTOCOL_VERSION);
  test_wr_i32_le(buf + 8, (int32_t)total);
  test_wr_i32_le(buf + 12, seq);
  test_wr_i32_le(buf + 16, 1); /* root_id */
  test_wr_i32_le(buf + 20, 0); /* focused_id */
  test_wr_i32_le(buf + 24, 0); /* active_modal_id */
  test_wr_i32_le(buf + 28, flags);
  test_wr_i32_le(buf + 32, 1); /* upsert_count */
  test_wr_i32_le(buf + 36, 0); /* remove_count */

  uint8_t *rec = buf + PRISM_A11Y_UPDATE_HEADER_BYTES;
  test_wr_i32_le(rec + 0, node_id);
  test_wr_i32_le(rec + 4, parent_id);
  test_wr_i32_le(rec + 8, role_tag);
  test_wr_i32_le(rec + 12, 0);
  test_wr_i32_le(rec + 16, PRISM_A11Y_ACTION_MASK_PRESS);
  test_wr_i32_le(rec + 20, 0);
  test_wr_i32_le(rec + 24, 0);
  test_wr_i32_le(rec + 28, 0);
  test_wr_i32_le(rec + 32, -1);
  test_wr_i32_le(rec + 36, 0);
  test_wr_i32_le(rec + 40, -1);
  test_wr_i32_le(rec + 44, -1);
  test_wr_i32_le(rec + 48, 0); /* child_count */
  test_wr_i32_le(rec + 52, name_len);
  test_wr_i32_le(rec + 56, val_len);
  test_wr_i32_le(rec + 60, id_len);
  double bx = 10.0, by = 20.0, bw = 100.0, bh = 32.0;
  uint64_t ux = 0, uy = 0, uw = 0, uh = 0;
  memcpy(&ux, &bx, sizeof(ux));
  memcpy(&uy, &by, sizeof(uy));
  memcpy(&uw, &bw, sizeof(uw));
  memcpy(&uh, &bh, sizeof(uh));
  test_wr_u64_le(rec + 64, ux);
  test_wr_u64_le(rec + 72, uy);
  test_wr_u64_le(rec + 80, uw);
  test_wr_u64_le(rec + 88, uh);

  uint8_t *p = rec + PRISM_A11Y_NODE_HEADER_BYTES;
  for (int32_t i = 0; i < name_len; i++) {
    p[0] = (uint8_t)(name_u16[i] & 0xFFU);
    p[1] = (uint8_t)((name_u16[i] >> 8) & 0xFFU);
    p += 2;
  }
  for (int32_t i = 0; i < val_len; i++) {
    p[0] = (uint8_t)(val_u16[i] & 0xFFU);
    p[1] = (uint8_t)((val_u16[i] >> 8) & 0xFFU);
    p += 2;
  }
  for (int32_t i = 0; i < id_len; i++) {
    p[0] = (uint8_t)(id_u16[i] & 0xFFU);
    p[1] = (uint8_t)((id_u16[i] >> 8) & 0xFFU);
    p += 2;
  }
  return total;
}

static void test_m04_a11y_identifier_prma_roundtrip_unicode_and_adversarial(void) {
  /* 1. Real MoonBit APP_KIND_COUNTER end-to-end PRMA -> C11 mirror tree check */
  mw_win_ctx_t wctx;
  mw_win_ctx_init(&wctx, 1);
  test_a11y_ctx_t actx;
  test_a11y_ctx_init(&actx);
  prism_window_callbacks_t cbs = mw_make_callbacks(&wctx);
  uint64_t wh = 0ULL;
  CHECK_EQ_I32(
      prism_bridge_window_create(PRISM_APP_KIND_COUNTER, 420.0, 320.0, 1.0, &cbs, &wh),
      PRISM_OK,
      "m04 create counter");
  actx.expected_handle = wh;
  prism_window_a11y_callbacks_t acbs = { &actx, test_cb_on_a11y_update };
  CHECK_EQ_I32(prism_bridge_window_set_a11y_callbacks(wh, &acbs), PRISM_OK, "m04 set a11y cbs");
  CHECK_EQ_I32(prism_bridge_window_render_frame(wh), PRISM_OK, "m04 render counter frame 0");
  CHECK_EQ_I32(mw_commit_and_ack(wh, &wctx, NULL), PRISM_OK, "m04 ack counter frame 0");

  const prism_a11y_node_t *root_n = prism_a11y_tree_find(&actx.tree, actx.tree.root_id);
  CHECK(root_n != NULL && root_n->identifier_utf16_len == 0, "m04 root Window has empty identifier");
  const prism_a11y_node_t *app_box = prism_a11y_tree_find_exposed_by_role_and_name(
      &actx.tree, PRISM_A11Y_ROLE_GROUP, "Counter App");
  CHECK(app_box != NULL &&
            prism_a11y_utf16_equals_ascii(
                app_box->identifier_utf16, app_box->identifier_utf16_len, "counter.root") == 1,
        "m04 BoxBuilder a11y_id == counter.root");
  const prism_a11y_node_t *cnt_txt = prism_a11y_tree_find_exposed_by_role_and_name(
      &actx.tree, PRISM_A11Y_ROLE_GROUP, "Counter");
  CHECK(cnt_txt != NULL &&
            prism_a11y_utf16_equals_ascii(
                cnt_txt->identifier_utf16, cnt_txt->identifier_utf16_len, "counter.value") == 1,
        "m04 TextBuilder a11y_id == counter.value");
  const prism_a11y_node_t *inc_btn = prism_a11y_tree_find_exposed_by_role_and_name(
      &actx.tree, PRISM_A11Y_ROLE_BUTTON, "Increment");
  CHECK(inc_btn != NULL &&
            prism_a11y_utf16_equals_ascii(
                inc_btn->identifier_utf16, inc_btn->identifier_utf16_len, "counter.increment") == 1,
        "m04 ButtonBuilder a11y_id == counter.increment");
  const prism_a11y_node_t *theme_btn = prism_a11y_tree_find_exposed_by_role_and_name(
      &actx.tree, PRISM_A11Y_ROLE_BUTTON, "Theme");
  CHECK(theme_btn != NULL && theme_btn->identifier_utf16_len == 0,
        "m04 untagged Theme button has empty identifier");

  CHECK_EQ_I32(prism_bridge_window_destroy(wh), PRISM_OK, "m04 destroy counter");
  CHECK_EQ_I32(mw_apply_teardown_staged(&wctx), PRISM_OK, "m04 teardown counter");
  CHECK_EQ_I32(prism_a11y_tree_live_count(&actx.tree), 0, "m04 counter tree cleared on destroy");
  test_a11y_ctx_deinit(&actx);
  mw_win_ctx_deinit(&wctx);

  /* 2. Synthetic PRMA v1 UTF-16 identifier roundtrip (CJK + Emoji surrogate pair + embedded NUL), dynamic updates & adversarial rejections */
  prism_a11y_tree_t tree;
  prism_a11y_tree_init(&tree, NULL);
  uint8_t pkt[512];
  const uint16_t name_ok[2] = { 0x004FU, 0x004BU }; /* "OK" */
  const uint16_t id_uni[9] = {
      0x0069U, 0x0064U, 0x002DU, /* "id-" */
      0x4E2DU, 0x6587U,          /* "中文" */
      0xD83DU, 0xDE80U,          /* "🚀" surrogate pair */
      0x0000U, 0x0021U           /* embedded NUL + "!" */
  };
  size_t pkt_len = build_prma_single_node_pkt(
      pkt, sizeof(pkt), 1, PRISM_A11Y_UPDATE_FLAG_FULL_RESET,
      1, 0, PRISM_A11Y_ROLE_WINDOW,
      name_ok, 2, NULL, 0, id_uni, 9);
  CHECK(pkt_len == 40U + 120U, "m04 align8(96 + 4 + 0 + 18) == 120, total == 160");

  /* Verify low-level cursor view decodes identifier_utf16_len & slice directly */
  prism_a11y_update_view_t view;
  int32_t err_off = -1;
  CHECK_EQ_I32(prism_decode_a11y_update(pkt, pkt_len, &view, &err_off), PRISM_OK, "m04 decode unicode PRMA ok");
  prism_a11y_upsert_cursor_t cur;
  prism_a11y_upsert_cursor_init(&cur, &view);
  prism_a11y_node_record_view_t rec;
  CHECK_EQ_I32(prism_a11y_upsert_next(&cur, &rec), 1, "m04 cursor yields node");
  CHECK_EQ_I32(rec.identifier_utf16_len, 9, "m04 rec.identifier_utf16_len == 9");
  CHECK(rec.identifier_utf16_le_bytes != NULL, "m04 rec.identifier_utf16_le_bytes non-NULL");
  CHECK_EQ_I32(prism_a11y_upsert_next(&cur, &rec), 0, "m04 cursor EOF");

  /* Apply to mirror tree and verify exact UTF-16 code units */
  CHECK_EQ_I32(prism_a11y_tree_apply_bytes(&tree, pkt, pkt_len, &err_off), PRISM_OK, "m04 apply unicode PRMA");
  const prism_a11y_node_t *n = prism_a11y_tree_find(&tree, 1);
  CHECK(n != NULL && n->identifier_utf16_len == 9 &&
            memcmp(n->identifier_utf16, id_uni, sizeof(id_uni)) == 0,
        "m04 mirror tree preserves CJK + surrogate + embedded NUL identifier");

  /* Adversarial: non-zero trailing pad byte after identifier (raw=118 -> pad at 40+118=158, 40+119=159) */
  pkt[158] = 0x7FU;
  CHECK_EQ_I32(prism_a11y_tree_apply_bytes(&tree, pkt, pkt_len, &err_off), PRISM_ERR_NON_ZERO_PADDING,
               "m04 non-zero trailing pad after identifier rejected");
  CHECK_EQ_I32(err_off, 158, "m04 pad err_off == 158");
  pkt[158] = 0x00U;

  /* Dynamic update: shrink identifier to empty "" and verify length == 0 */
  size_t empty_len = build_prma_single_node_pkt(
      pkt, sizeof(pkt), 2, 0,
      1, 0, PRISM_A11Y_ROLE_WINDOW,
      name_ok, 2, NULL, 0, NULL, 0);
  CHECK(empty_len == 40U + 104U, "m04 empty identifier record == 104B");
  CHECK_EQ_I32(prism_a11y_tree_apply_bytes(&tree, pkt, empty_len, &err_off), PRISM_OK, "m04 clear identifier to empty");
  n = prism_a11y_tree_find(&tree, 1);
  CHECK(n != NULL && n->identifier_utf16_len == 0, "m04 cleared identifier len == 0");

  /* Dynamic update: grow identifier to longer ASCII string (reusing/reallocating buffer cleanly) */
  const uint16_t id_long[20] = {
      'm', 'a', 'i', 'n', '.', 'w', 'i', 'n', 'd', 'o',
      'w', '.', 'r', 'o', 'o', 't', '.', 'v', '0', '2'
  };
  size_t long_len = build_prma_single_node_pkt(
      pkt, sizeof(pkt), 3, 0,
      1, 0, PRISM_A11Y_ROLE_WINDOW,
      name_ok, 2, NULL, 0, id_long, 20);
  CHECK_EQ_I32(prism_a11y_tree_apply_bytes(&tree, pkt, long_len, &err_off), PRISM_OK, "m04 grow identifier");
  n = prism_a11y_tree_find(&tree, 1);
  CHECK(n != NULL &&
            prism_a11y_utf16_equals_ascii(n->identifier_utf16, n->identifier_utf16_len, "main.window.root.v02") == 1,
        "m04 grown identifier exact match");

  prism_a11y_tree_destroy(&tree);
  CHECK_EQ_I32(prism_a11y_tree_live_count(&tree), 0, "m04 destroyed tree live_count == 0");
}

static void test_m02_child_popup_dismiss_requested_wire_and_callback(void) {
  /* 1. Positive wire roundtrip for ChildPopupDismissRequested (tag 31, fixed 56B). */
  prism_host_event_t ev = prism_event_child_popup_dismiss_requested(9);
  size_t need = 0;
  CHECK_EQ_I32(prism_host_event_encoded_size(&ev, &need), PRISM_OK, "ChildPopupDismissRequested encoded_size");
  CHECK(need == (size_t)PRISM_HOST_EVENT_BYTES, "ChildPopupDismissRequested is fixed 56B");
  uint8_t wire[PRISM_HOST_EVENT_BYTES];
  CHECK_EQ_I32(prism_encode_host_event(&ev, wire), PRISM_OK, "encode ChildPopupDismissRequested");
  prism_host_event_t dec;
  int32_t err_off = -1;
  CHECK_EQ_I32(prism_decode_host_event(wire, sizeof(wire), &dec, &err_off), PRISM_OK, "decode ChildPopupDismissRequested");
  CHECK_EQ_I32(dec.tag, PRISM_EVENT_TAG_CHILD_POPUP_DISMISS_REQUESTED, "decoded tag == 31");
  CHECK_EQ_I32(dec.pointer_id, 9, "decoded popup_id == 9");

  /* 2. Reject popup_id <= 0 on encode and decode, plus non-zero padding & bad length. */
  prism_host_event_t ev_zero = prism_event_child_popup_dismiss_requested(0);
  prism_host_event_t ev_neg = prism_event_child_popup_dismiss_requested(-1);
  CHECK_EQ_I32(prism_encode_host_event(&ev_zero, wire), PRISM_ERR_INVALID_VALUE, "encode popup_id=0 rejected");
  CHECK_EQ_I32(prism_encode_host_event(&ev_neg, wire), PRISM_ERR_INVALID_VALUE, "encode popup_id=-1 rejected");
  CHECK_EQ_I32(prism_encode_host_event(&ev, wire), PRISM_OK, "re-encode valid ChildPopupDismissRequested");

  uint8_t bad_id[PRISM_HOST_EVENT_BYTES];
  memcpy(bad_id, wire, sizeof(bad_id));
  memset(bad_id + 16, 0, 4);
  CHECK_EQ_I32(prism_decode_host_event(bad_id, sizeof(bad_id), &dec, &err_off), PRISM_ERR_INVALID_VALUE, "decode popup_id=0 rejected");
  CHECK_EQ_I32(err_off, 16, "decode popup_id=0 err_off == 16");
  memset(bad_id + 16, 0xFF, 4);
  CHECK_EQ_I32(prism_decode_host_event(bad_id, sizeof(bad_id), &dec, &err_off), PRISM_ERR_INVALID_VALUE, "decode popup_id=-1 rejected");
  CHECK_EQ_I32(err_off, 16, "decode popup_id=-1 err_off == 16");

  static const size_t pad_offsets[6] = {20, 24, 28, 32, 40, 48};
  for (size_t i = 0; i < 6; i++) {
    uint8_t bad[PRISM_HOST_EVENT_BYTES];
    memcpy(bad, wire, sizeof(bad));
    bad[pad_offsets[i]] = 1;
    CHECK_EQ_I32(prism_decode_host_event(bad, sizeof(bad), &dec, &err_off), PRISM_ERR_NON_ZERO_PADDING, "ChildPopupDismissRequested non-zero pad rejected");
    CHECK_EQ_I32(err_off, (int32_t)pad_offsets[i], "ChildPopupDismissRequested pad err_off matches");
  }
  uint8_t bad_len[PRISM_HOST_EVENT_BYTES];
  memcpy(bad_len, wire, sizeof(bad_len));
  bad_len[12] = 64;
  CHECK_EQ_I32(prism_decode_host_event(bad_len, sizeof(bad_len), &dec, &err_off), PRISM_ERR_LENGTH_MISMATCH, "ChildPopupDismissRequested length mismatch rejected");
  CHECK_EQ_I32(prism_decode_host_event(wire, 48, &dec, &err_off), PRISM_ERR_TRUNCATED_PAYLOAD, "ChildPopupDismissRequested truncated rejected");

  /* 3. End-to-end sandwich_probe_root: ChildPopupDismissRequested(popup_id=1) invokes
   *    ViewCtx::on_child_popup_dismiss -> request_update_child_popup_frame(popup_id=1, visible=0). */
  mw_win_ctx_t wctx;
  mw_win_ctx_init(&wctx, 200);
  prism_window_callbacks_t wcb = {&wctx, mw_cb_measure_text, mw_cb_release_layout_text, mw_cb_on_frame_commit};
  uint64_t wh = PRISM_INVALID_WINDOW_HANDLE;
  CHECK_EQ_I32(prism_bridge_window_create_sandwich_probe(480.0, 360.0, 1.0, &wcb, &wh), PRISM_OK, "create sandwich_probe for ChildPopupDismissRequested");

  m02_lifecycle_rec_t lrec;
  memset(&lrec, 0, sizeof(lrec));
  prism_window_lifecycle_callbacks_t lcb = {
      &lrec,
      m02_on_open_window,
      m02_on_open_child_popup,
      m02_on_update_child_popup_frame,
      m02_on_set_window_title,
      m02_on_close_window,
      m02_on_set_window_appearance,
      NULL,
      NULL,
      NULL,
  };
  CHECK_EQ_I32(prism_bridge_window_set_lifecycle_callbacks(wh, &lcb), PRISM_OK, "attach lifecycle callbacks on sandwich_probe");
  CHECK_EQ_I32(prism_bridge_window_render_frame(wh), PRISM_OK, "sandwich_probe frame 0");
  CHECK_EQ_I32(mw_commit_and_ack(wh, &wctx, NULL), PRISM_OK, "sandwich_probe ack frame 0");

  prism_host_event_t ev_dismiss = prism_event_child_popup_dismiss_requested(1);
  CHECK_EQ_I32(prism_bridge_window_dispatch_event(wh, &ev_dismiss), PRISM_OK, "dispatch ChildPopupDismissRequested(1)");
  CHECK_EQ_I32(mw_commit_and_ack(wh, &wctx, NULL), PRISM_OK, "ack ChildPopupDismissRequested(1)");
  CHECK_EQ_I32(lrec.update_popup_calls, 1, "on_child_popup_dismiss triggered update_child_popup_frame");
  CHECK_EQ_I32(lrec.update_popup_id, 1, "update_child_popup_frame popup_id == 1");
  CHECK_EQ_I32(lrec.update_popup_visible, 0, "update_child_popup_frame visible == 0");
  CHECK_EQ_I32(lrec.reentrancy_checks_total, 3, "3 reentrancy checks ran inside dismiss lifecycle callback");
  CHECK_EQ_I32(lrec.reentrancy_checks_passed, 3, "all 3 reentrant calls returned PRISM_ERR_REENTRANCY");

  CHECK_EQ_I32(prism_bridge_window_destroy(wh), PRISM_OK, "destroy sandwich_probe");
  CHECK_EQ_I32(prism_text_pool_commit_candidate_sync(&wctx.pool, &wctx.staged, NULL, NULL, NULL), PRISM_OK, "apply sandwich_probe teardown");
  wctx.has_staged = 0;
  CHECK(wctx.pool.active_count == 0U, "sandwich_probe text_pool active == 0");
  CHECK_EQ_I32(wctx.pool.violation_count, 0, "sandwich_probe text_pool violations == 0");
  mw_win_ctx_deinit(&wctx);
  CHECK_EQ_I32(prism_bridge_runtime_is_clean(), 1, "runtime clean after ChildPopupDismissRequested test");
  printf("  [ok] m02_child_popup_dismiss_requested_wire_and_callback (tag=31 56B, popup_id<=0 rejected, on_child_popup_dismiss->visible=0)\n");
}

/* ---- M-03.2 F-04: SystemAppearanceChanged wire + SetWindowAppearance + v1/v2 vtable compat ---- */

typedef struct m03_lifecycle_vtable_v1 {
  uint32_t abi_version;
  uint32_t struct_size;
  void *user_data;
  prism_window_request_open_window_fn request_open_window;
  prism_window_request_open_child_popup_fn request_open_child_popup;
  prism_window_request_update_child_popup_frame_fn request_update_child_popup_frame;
  prism_window_request_set_window_title_fn request_set_window_title;
  prism_window_request_close_window_fn request_close_window;
} m03_lifecycle_vtable_v1_t;

static void test_m03_2_f04_system_appearance_wire_and_v1_v2_lifecycle_compat(void) {
  /* 1. Positive wire roundtrip for SystemAppearanceChanged (tag 32, fixed 56B). */
  prism_host_event_t ev_light = prism_event_system_appearance_changed(0);
  prism_host_event_t ev_dark = prism_event_system_appearance_changed(1);
  size_t need = 0;
  CHECK_EQ_I32(prism_host_event_encoded_size(&ev_light, &need), PRISM_OK, "SystemAppearanceChanged light encoded_size");
  CHECK(need == (size_t)PRISM_HOST_EVENT_BYTES, "SystemAppearanceChanged is fixed 56B");

  uint8_t wire_light[PRISM_HOST_EVENT_BYTES];
  uint8_t wire_dark[PRISM_HOST_EVENT_BYTES];
  CHECK_EQ_I32(prism_encode_host_event(&ev_light, wire_light), PRISM_OK, "encode SystemAppearanceChanged(0)");
  CHECK_EQ_I32(prism_encode_host_event(&ev_dark, wire_dark), PRISM_OK, "encode SystemAppearanceChanged(1)");

  prism_host_event_t dec;
  int32_t err_off = -1;
  CHECK_EQ_I32(prism_decode_host_event(wire_light, sizeof(wire_light), &dec, &err_off), PRISM_OK, "decode SystemAppearanceChanged(0)");
  CHECK_EQ_I32(dec.tag, PRISM_EVENT_TAG_SYSTEM_APPEARANCE_CHANGED, "decoded tag == 32");
  CHECK_EQ_I32(dec.pointer_id, 0, "decoded light arg0 == 0");

  CHECK_EQ_I32(prism_decode_host_event(wire_dark, sizeof(wire_dark), &dec, &err_off), PRISM_OK, "decode SystemAppearanceChanged(1)");
  CHECK_EQ_I32(dec.tag, PRISM_EVENT_TAG_SYSTEM_APPEARANCE_CHANGED, "decoded dark tag == 32");
  CHECK_EQ_I32(dec.pointer_id, 1, "decoded dark arg0 == 1");

  /* 2. Negative wire validation: invalid arg0 (!=0 && !=1), non-zero padding, length mismatch, truncation. */
  prism_host_event_t bad_ev = ev_dark;
  bad_ev.pointer_id = 2;
  CHECK_EQ_I32(prism_encode_host_event(&bad_ev, wire_dark), PRISM_ERR_INVALID_VALUE, "encode arg0=2 rejected");
  bad_ev.pointer_id = -1;
  CHECK_EQ_I32(prism_encode_host_event(&bad_ev, wire_dark), PRISM_ERR_INVALID_VALUE, "encode arg0=-1 rejected");
  CHECK_EQ_I32(prism_encode_host_event(&ev_dark, wire_dark), PRISM_OK, "re-encode valid SystemAppearanceChanged(1)");

  uint8_t bad_arg[PRISM_HOST_EVENT_BYTES];
  memcpy(bad_arg, wire_dark, sizeof(bad_arg));
  bad_arg[16] = 2;
  CHECK_EQ_I32(prism_decode_host_event(bad_arg, sizeof(bad_arg), &dec, &err_off), PRISM_ERR_INVALID_VALUE, "decode arg0=2 rejected");
  CHECK_EQ_I32(err_off, 16, "decode arg0=2 err_off == 16");

  static const size_t pad_offsets[6] = {20, 24, 28, 32, 40, 48};
  for (size_t i = 0; i < 6; i++) {
    uint8_t bad[PRISM_HOST_EVENT_BYTES];
    memcpy(bad, wire_dark, sizeof(bad));
    bad[pad_offsets[i]] = 1;
    CHECK_EQ_I32(prism_decode_host_event(bad, sizeof(bad), &dec, &err_off), PRISM_ERR_NON_ZERO_PADDING, "SystemAppearanceChanged non-zero pad rejected");
    CHECK_EQ_I32(err_off, (int32_t)pad_offsets[i], "SystemAppearanceChanged pad err_off matches");
  }
  uint8_t bad_len[PRISM_HOST_EVENT_BYTES];
  memcpy(bad_len, wire_dark, sizeof(bad_len));
  bad_len[12] = 64;
  CHECK_EQ_I32(prism_decode_host_event(bad_len, sizeof(bad_len), &dec, &err_off), PRISM_ERR_LENGTH_MISMATCH, "SystemAppearanceChanged len mismatch rejected");
  CHECK_EQ_I32(prism_decode_host_event(wire_dark, 48, &dec, &err_off), PRISM_ERR_TRUNCATED_PAYLOAD, "SystemAppearanceChanged truncated rejected");

  /* 3. Lifecycle vtable v1 backward compatibility vs v2 strict size validation. */
  m02_lifecycle_rec_t v1_rec;
  memset(&v1_rec, 0, sizeof(v1_rec));
  m03_lifecycle_vtable_v1_t v1_vt;
  memset(&v1_vt, 0, sizeof(v1_vt));
  v1_vt.abi_version = PRISM_WINDOW_LIFECYCLE_ABI_VERSION_V1;
  v1_vt.struct_size = (uint32_t)sizeof(m03_lifecycle_vtable_v1_t);
  v1_vt.user_data = &v1_rec;
  v1_vt.request_set_window_title = m02_on_set_window_title;
  CHECK_EQ_I32(
      prism_spine_set_window_lifecycle_vtable((const prism_window_lifecycle_vtable_t *)&v1_vt),
      PRISM_OK,
      "v1 lifecycle vtable accepted for backward compatibility");

  /* Mismatched v1 version + v2 size MUST be rejected; v2 version + v1 size MUST be rejected. */
  prism_window_lifecycle_vtable_t bad_mix;
  memset(&bad_mix, 0, sizeof(bad_mix));
  bad_mix.abi_version = PRISM_WINDOW_LIFECYCLE_ABI_VERSION_V1;
  bad_mix.struct_size = (uint32_t)sizeof(prism_window_lifecycle_vtable_t);
  CHECK_EQ_I32(prism_spine_set_window_lifecycle_vtable(&bad_mix), PRISM_ERR_UNSUPPORTED_VERSION, "v1 version with v2 size rejected");
  bad_mix.abi_version = PRISM_WINDOW_LIFECYCLE_ABI_VERSION;
  bad_mix.struct_size = (uint32_t)sizeof(m03_lifecycle_vtable_v1_t);
  CHECK_EQ_I32(prism_spine_set_window_lifecycle_vtable(&bad_mix), PRISM_ERR_UNSUPPORTED_VERSION, "v2 version with v1 size rejected");

  /* Re-install v1 vtable and verify SetTitle succeeds while SetAppearance safely returns NO_VTABLE without crashing. */
  CHECK_EQ_I32(
      prism_spine_set_window_lifecycle_vtable((const prism_window_lifecycle_vtable_t *)&v1_vt),
      PRISM_OK,
      "re-install v1 lifecycle vtable");
  mw_win_ctx_t wctx;
  mw_win_ctx_init(&wctx, 200);
  prism_window_callbacks_t wcb = {&wctx, mw_cb_measure_text, mw_cb_release_layout_text, mw_cb_on_frame_commit};
  uint64_t wh = PRISM_INVALID_WINDOW_HANDLE;
  CHECK_EQ_I32(prism_bridge_window_create_wake_lifecycle_probe(400.0, 240.0, 1.0, &wcb, &wh), PRISM_OK, "create wake probe for v1 compat");
  /* Re-install v1 vtable right after create (create calls ensure_window_router_init). */
  CHECK_EQ_I32(
      prism_spine_set_window_lifecycle_vtable((const prism_window_lifecycle_vtable_t *)&v1_vt),
      PRISM_OK,
      "force v1 vtable active");
  prism_host_event_t ev_title = prism_event_menu_command(955, PRISM_MENU_COMMAND_SOURCE_PROGRAMMATIC);
  prism_host_event_t ev_app_dark = prism_event_menu_command(957, PRISM_MENU_COMMAND_SOURCE_PROGRAMMATIC);
  CHECK_EQ_I32(prism_bridge_window_dispatch_event_only(wh, &ev_title), PRISM_OK, "v1 dispatch SetTitle");
  CHECK_EQ_I32(prism_bridge_window_dispatch_event_only(wh, &ev_app_dark), PRISM_OK, "v1 dispatch SetAppearance safely ignored");
  CHECK_EQ_I32(v1_rec.set_title_calls, 1, "v1 SetTitle fired");
  CHECK_EQ_I32(v1_rec.set_appearance_calls, 0, "v1 SetAppearance NULL safely not called");
  CHECK_EQ_I32(prism_bridge_window_destroy(wh), PRISM_OK, "destroy v1 probe");
  CHECK_EQ_I32(prism_text_pool_commit_candidate_sync(&wctx.pool, &wctx.staged, NULL, NULL, NULL), PRISM_OK, "apply v1 probe teardown");
  wctx.has_staged = 0;

  /* Restore v2 router and verify full appearance_probe_root bidirectional sync (mode 5). */
  CHECK_EQ_I32(prism_bridge_window_router_init(), PRISM_OK, "restore v2 lifecycle router");
  CHECK_EQ_I32(prism_bridge_probe_configure_external_app(5), PRISM_OK, "configure appearance_probe_root (mode 5)");

  uint64_t awh = PRISM_INVALID_WINDOW_HANDLE;
  CHECK_EQ_I32(
      prism_bridge_window_create_app_with_platform(360.0, 200.0, 1.0, PRISM_PLATFORM_MACOS, &wcb, &awh),
      PRISM_OK,
      "create appearance_probe window");
  m02_lifecycle_rec_t arec;
  memset(&arec, 0, sizeof(arec));
  prism_window_lifecycle_callbacks_t alcb = {
      &arec,
      m02_on_open_window,
      m02_on_open_child_popup,
      m02_on_update_child_popup_frame,
      m02_on_set_window_title,
      m02_on_close_window,
      m02_on_set_window_appearance,
      NULL,
      NULL,
      NULL,
  };
  CHECK_EQ_I32(prism_bridge_window_set_lifecycle_callbacks(awh, &alcb), PRISM_OK, "attach v2 lifecycle on appearance_probe");
  CHECK_EQ_I32(prism_bridge_window_render_frame(awh), PRISM_OK, "appearance_probe frame 0");
  CHECK_EQ_I32(mw_commit_and_ack(awh, &wctx, NULL), PRISM_OK, "appearance_probe ack frame 0");

  /* Dispatch SystemAppearanceChanged(dark=1) -> non-noop reactive update. */
  prism_frame_commit_view_t cview;
  memset(&cview, 0, sizeof(cview));
  CHECK_EQ_I32(prism_bridge_window_dispatch_event(awh, &ev_dark), PRISM_OK, "dispatch SystemAppearanceChanged(1)");
  CHECK_EQ_I32(
      prism_decode_frame_commit(wctx.last_commit_copy, wctx.last_commit_len, &cview, &err_off),
      PRISM_OK,
      "decode SystemAppearanceChanged(1) commit");
  CHECK_EQ_I32(mw_commit_and_ack(awh, &wctx, NULL), PRISM_OK, "ack SystemAppearanceChanged(1)");
  CHECK_EQ_I32(prism_frame_commit_is_noop(&cview), 0, "SystemAppearanceChanged(1) triggered reactive frame");

  /* Trigger SetAppearanceLight (cmd 931), SetAppearanceDark (cmd 932), SetAppearanceSystem (cmd 930). */
  prism_host_event_t ev_set_light = prism_event_menu_command(931, PRISM_MENU_COMMAND_SOURCE_PROGRAMMATIC);
  prism_host_event_t ev_set_dark = prism_event_menu_command(932, PRISM_MENU_COMMAND_SOURCE_PROGRAMMATIC);
  prism_host_event_t ev_set_sys = prism_event_menu_command(930, PRISM_MENU_COMMAND_SOURCE_PROGRAMMATIC);
  CHECK_EQ_I32(prism_bridge_window_dispatch_event(awh, &ev_set_light), PRISM_OK, "dispatch cmd 931 (Light)");
  CHECK_EQ_I32(mw_commit_and_ack(awh, &wctx, NULL), PRISM_OK, "ack cmd 931");
  CHECK_EQ_I32(arec.set_appearance_calls, 1, "set_appearance called (Light)");
  CHECK_EQ_I32(arec.set_appearance_tag, PRISM_WINDOW_APPEARANCE_LIGHT, "set_appearance tag == LIGHT");

  CHECK_EQ_I32(prism_bridge_window_dispatch_event(awh, &ev_set_dark), PRISM_OK, "dispatch cmd 932 (Dark)");
  CHECK_EQ_I32(mw_commit_and_ack(awh, &wctx, NULL), PRISM_OK, "ack cmd 932");
  CHECK_EQ_I32(arec.set_appearance_calls, 2, "set_appearance called (Dark)");
  CHECK_EQ_I32(arec.set_appearance_tag, PRISM_WINDOW_APPEARANCE_DARK, "set_appearance tag == DARK");

  CHECK_EQ_I32(prism_bridge_window_dispatch_event(awh, &ev_set_sys), PRISM_OK, "dispatch cmd 930 (System)");
  CHECK_EQ_I32(mw_commit_and_ack(awh, &wctx, NULL), PRISM_OK, "ack cmd 930");
  CHECK_EQ_I32(arec.set_appearance_calls, 3, "set_appearance called (System)");
  CHECK_EQ_I32(arec.set_appearance_tag, PRISM_WINDOW_APPEARANCE_SYSTEM, "set_appearance tag == SYSTEM");
  CHECK_EQ_I32(arec.reentrancy_checks_total, 9, "9 reentrancy checks ran inside set_window_appearance");
  CHECK_EQ_I32(arec.reentrancy_checks_passed, 9, "all 9 reentrant calls blocked");

  CHECK_EQ_I32(prism_bridge_window_destroy(awh), PRISM_OK, "destroy appearance_probe");
  CHECK_EQ_I32(prism_text_pool_commit_candidate_sync(&wctx.pool, &wctx.staged, NULL, NULL, NULL), PRISM_OK, "apply appearance_probe teardown");
  wctx.has_staged = 0;
  CHECK_EQ_I32(prism_bridge_probe_configure_external_app(0), PRISM_OK, "reset external probe");
  CHECK(wctx.pool.active_count == 0U, "appearance_probe text_pool active == 0");
  CHECK_EQ_I32(wctx.pool.violation_count, 0, "appearance_probe text_pool violations == 0");
  mw_win_ctx_deinit(&wctx);
  CHECK_EQ_I32(prism_bridge_runtime_is_clean(), 1, "runtime clean after F-04 C11 test");
  printf("  [ok] m03_2_f04_system_appearance_wire_and_v1_v2_lifecycle_compat (tag=32 56B, v1/v2 compat, 9/9 reentrancy)\n");
}

typedef struct c11_m03_1_f03_probe_state {
  prism_text_pool_t text_pool;
  int32_t last_frame_seq;
  int32_t saw_100_dark;
  int32_t saw_101_dark;
  int32_t saw_102_dark;
  int32_t saw_101_light;
  int32_t saw_counter_0;
} c11_m03_1_f03_probe_state_t;

static int32_t m03_1_f03_probe_measure(
    void *user_data,
    uint64_t window_handle,
    const uint16_t *text_utf16,
    int32_t text_utf16_len,
    const uint16_t *font_family_utf16,
    int32_t font_family_utf16_len,
    const prism_text_measure_params_t *params,
    prism_text_measure_result_t *out_result) {
  (void)window_handle;
  (void)font_family_utf16;
  (void)font_family_utf16_len;
  c11_m03_1_f03_probe_state_t *st = (c11_m03_1_f03_probe_state_t *)user_data;
  if (c11_m02_1_utf16_eq_ascii(text_utf16, text_utf16_len, "F03_KIND=100 APP=DARK EFF=1")) {
    st->saw_100_dark = 1;
  } else if (c11_m02_1_utf16_eq_ascii(text_utf16, text_utf16_len, "F03_KIND=101 APP=DARK EFF=1")) {
    st->saw_101_dark = 1;
  } else if (c11_m02_1_utf16_eq_ascii(text_utf16, text_utf16_len, "F03_KIND=102 APP=DARK EFF=1")) {
    st->saw_102_dark = 1;
  } else if (c11_m02_1_utf16_eq_ascii(text_utf16, text_utf16_len, "F03_KIND=101 APP=LIGHT EFF=0")) {
    st->saw_101_light = 1;
  } else if (c11_m02_1_utf16_eq_ascii(text_utf16, text_utf16_len, "Count: 0")) {
    st->saw_counter_0 = 1;
  }
  int32_t *payload = (int32_t *)malloc(sizeof(int32_t));
  if (payload == NULL) {
    return PRISM_ERR_OUT_OF_MEMORY;
  }
  *payload = text_utf16_len;
  int32_t id = prism_text_pool_alloc(&st->text_pool, payload);
  if (id <= 0) {
    free(payload);
    return (id < 0) ? id : PRISM_ERR_INVALID_SHAPED_TEXT_ID;
  }
  double fs = (params->font_size > 0.0) ? params->font_size : 14.0;
  out_result->line_count = 1;
  out_result->shaped_text_id = id;
  out_result->width = (double)(text_utf16_len > 0 ? text_utf16_len : 1) * (fs * 0.6);
  out_result->height = fs * 1.4;
  out_result->first_baseline = fs;
  out_result->last_baseline = fs;
  return PRISM_OK;
}

static void m03_1_f03_probe_release(void *user_data, uint64_t window_handle, int32_t shaped_text_id) {
  (void)window_handle;
  c11_m03_1_f03_probe_state_t *st = (c11_m03_1_f03_probe_state_t *)user_data;
  (void)prism_text_pool_release_layout(&st->text_pool, shaped_text_id);
}

static void m03_1_f03_probe_on_commit(
    void *user_data,
    uint64_t window_handle,
    const uint8_t *commit_bytes,
    int32_t commit_len) {
  (void)window_handle;
  c11_m03_1_f03_probe_state_t *st = (c11_m03_1_f03_probe_state_t *)user_data;
  prism_frame_commit_view_t cv;
  int32_t err_off = -1;
  CHECK_EQ_I32(prism_decode_frame_commit(commit_bytes, (size_t)commit_len, &cv, &err_off), PRISM_OK,
               "m03_1 f03 decode commit");
  st->last_frame_seq = cv.frame_seq;
  CHECK_EQ_I32(prism_text_pool_apply_commit(&st->text_pool, &cv, NULL, NULL), PRISM_OK,
               "m03_1 f03 apply commit");
}

static void test_m03_1_f03_multiwindow_custom_kind_and_appearance_passthrough(void) {
  printf("[test] m03_1_f03_multiwindow_custom_kind_and_appearance_passthrough\n");
  CHECK_EQ_I32(prism_bridge_probe_configure_external_app(9), PRISM_OK, "m03_1 f03 configure mode 9 (Dark, kinds 100/101/102)");

  c11_m03_1_f03_probe_state_t s100, s101_create, s101_plat, s102, s_builtin;
  memset(&s100, 0, sizeof(s100));
  memset(&s101_create, 0, sizeof(s101_create));
  memset(&s101_plat, 0, sizeof(s101_plat));
  memset(&s102, 0, sizeof(s102));
  memset(&s_builtin, 0, sizeof(s_builtin));
  CHECK_EQ_I32(prism_text_pool_init(&s100.text_pool, 1, test_prmi_free_text_cb, NULL), PRISM_OK, "init s100");
  CHECK_EQ_I32(prism_text_pool_init(&s101_create.text_pool, 1, test_prmi_free_text_cb, NULL), PRISM_OK, "init s101_create");
  CHECK_EQ_I32(prism_text_pool_init(&s101_plat.text_pool, 1, test_prmi_free_text_cb, NULL), PRISM_OK, "init s101_plat");
  CHECK_EQ_I32(prism_text_pool_init(&s102.text_pool, 1, test_prmi_free_text_cb, NULL), PRISM_OK, "init s102");
  CHECK_EQ_I32(prism_text_pool_init(&s_builtin.text_pool, 1, test_prmi_free_text_cb, NULL), PRISM_OK, "init s_builtin");

  prism_window_callbacks_t cb100 = {&s100, m03_1_f03_probe_measure, m03_1_f03_probe_release, m03_1_f03_probe_on_commit};
  prism_window_callbacks_t cb101c = {&s101_create, m03_1_f03_probe_measure, m03_1_f03_probe_release, m03_1_f03_probe_on_commit};
  prism_window_callbacks_t cb101p = {&s101_plat, m03_1_f03_probe_measure, m03_1_f03_probe_release, m03_1_f03_probe_on_commit};
  prism_window_callbacks_t cb102 = {&s102, m03_1_f03_probe_measure, m03_1_f03_probe_release, m03_1_f03_probe_on_commit};
  prism_window_callbacks_t cb_b = {&s_builtin, m03_1_f03_probe_measure, m03_1_f03_probe_release, m03_1_f03_probe_on_commit};

  uint64_t h100 = 0, h101c = 0, h101p = 0, h102 = 0, hb = 0, h_bad = 0;
  /* Exercise BOTH prism_bridge_window_create AND prism_bridge_window_create_with_platform for app_kind != 100. */
  CHECK_EQ_I32(prism_bridge_window_create(100, 360.0, 200.0, 1.0, &cb100, &h100), PRISM_OK, "create kind 100");
  CHECK_EQ_I32(prism_bridge_window_create(101, 360.0, 200.0, 1.0, &cb101c, &h101c), PRISM_OK, "window_create kind 101");
  CHECK_EQ_I32(prism_bridge_window_create_with_platform(101, 360.0, 200.0, 1.0, PRISM_PLATFORM_WINDOWS, &cb101p, &h101p),
               PRISM_OK, "window_create_with_platform kind 101");
  CHECK_EQ_I32(prism_bridge_window_create_with_platform(102, 360.0, 200.0, 1.0, PRISM_PLATFORM_MACOS, &cb102, &h102),
               PRISM_OK, "window_create_with_platform kind 102");
  CHECK_EQ_I32(prism_bridge_window_create(PRISM_APP_KIND_COUNTER, 360.0, 200.0, 1.0, &cb_b, &hb),
               PRISM_OK, "window_create built-in Counter");
  CHECK(prism_bridge_window_create(199, 360.0, 200.0, 1.0, &cb_b, &h_bad) != PRISM_OK,
        "unregistered custom kind 199 rejected");

  CHECK_EQ_I32(prism_bridge_window_render_frame(h100), PRISM_OK, "render h100");
  CHECK_EQ_I32(prism_bridge_window_ack_frame(h100, s100.last_frame_seq), PRISM_OK, "ack h100");
  CHECK_EQ_I32(prism_bridge_window_render_frame(h101c), PRISM_OK, "render h101c");
  CHECK_EQ_I32(prism_bridge_window_ack_frame(h101c, s101_create.last_frame_seq), PRISM_OK, "ack h101c");
  CHECK_EQ_I32(prism_bridge_window_render_frame(h101p), PRISM_OK, "render h101p");
  CHECK_EQ_I32(prism_bridge_window_ack_frame(h101p, s101_plat.last_frame_seq), PRISM_OK, "ack h101p");
  CHECK_EQ_I32(prism_bridge_window_render_frame(h102), PRISM_OK, "render h102");
  CHECK_EQ_I32(prism_bridge_window_ack_frame(h102, s102.last_frame_seq), PRISM_OK, "ack h102");
  CHECK_EQ_I32(prism_bridge_window_render_frame(hb), PRISM_OK, "render built-in Counter");
  CHECK_EQ_I32(prism_bridge_window_ack_frame(hb, s_builtin.last_frame_seq), PRISM_OK, "ack built-in Counter");

  CHECK_EQ_I32(s100.saw_100_dark, 1, "kind 100 mounted with Dark initial appearance");
  CHECK_EQ_I32(s101_create.saw_101_dark, 1, "window_create(101) inherited Dark initial appearance");
  CHECK_EQ_I32(s101_plat.saw_101_dark, 1, "window_create_with_platform(101) inherited Dark initial appearance");
  CHECK_EQ_I32(s102.saw_102_dark, 1, "window_create_with_platform(102) inherited Dark initial appearance");
  CHECK_EQ_I32(s_builtin.saw_counter_0, 1, "built-in Counter unaffected by custom kinds");

  CHECK_EQ_I32(prism_bridge_window_destroy(h100), PRISM_OK, "destroy h100");
  CHECK_EQ_I32(prism_bridge_window_destroy(h101c), PRISM_OK, "destroy h101c");
  CHECK_EQ_I32(prism_bridge_window_destroy(h101p), PRISM_OK, "destroy h101p");
  CHECK_EQ_I32(prism_bridge_window_destroy(h102), PRISM_OK, "destroy h102");
  CHECK_EQ_I32(prism_bridge_window_destroy(hb), PRISM_OK, "destroy hb");
  CHECK_EQ_I32((int32_t)prism_text_pool_deinit(&s100.text_pool), 0, "s100 leaked 0");
  CHECK_EQ_I32((int32_t)prism_text_pool_deinit(&s101_create.text_pool), 0, "s101_create leaked 0");
  CHECK_EQ_I32((int32_t)prism_text_pool_deinit(&s101_plat.text_pool), 0, "s101_plat leaked 0");
  CHECK_EQ_I32((int32_t)prism_text_pool_deinit(&s102.text_pool), 0, "s102 leaked 0");
  CHECK_EQ_I32((int32_t)prism_text_pool_deinit(&s_builtin.text_pool), 0, "s_builtin leaked 0");

  /* Mode 10: Light appearance on kind 101 via window_create AND window_create_with_platform. */
  CHECK_EQ_I32(prism_bridge_probe_configure_external_app(10), PRISM_OK, "m03_1 f03 configure mode 10 (Light, kind 101)");
  c11_m03_1_f03_probe_state_t sl_c, sl_p;
  memset(&sl_c, 0, sizeof(sl_c));
  memset(&sl_p, 0, sizeof(sl_p));
  CHECK_EQ_I32(prism_text_pool_init(&sl_c.text_pool, 1, test_prmi_free_text_cb, NULL), PRISM_OK, "init sl_c");
  CHECK_EQ_I32(prism_text_pool_init(&sl_p.text_pool, 1, test_prmi_free_text_cb, NULL), PRISM_OK, "init sl_p");
  prism_window_callbacks_t cblc = {&sl_c, m03_1_f03_probe_measure, m03_1_f03_probe_release, m03_1_f03_probe_on_commit};
  prism_window_callbacks_t cblp = {&sl_p, m03_1_f03_probe_measure, m03_1_f03_probe_release, m03_1_f03_probe_on_commit};
  uint64_t hlc = 0, hlp = 0;
  CHECK_EQ_I32(prism_bridge_window_create(101, 360.0, 200.0, 1.0, &cblc, &hlc), PRISM_OK, "window_create kind 101 Light");
  CHECK_EQ_I32(prism_bridge_window_create_with_platform(101, 360.0, 200.0, 1.0, PRISM_PLATFORM_MACOS, &cblp, &hlp),
               PRISM_OK, "window_create_with_platform kind 101 Light");
  CHECK_EQ_I32(prism_bridge_window_render_frame(hlc), PRISM_OK, "render hlc");
  CHECK_EQ_I32(prism_bridge_window_ack_frame(hlc, sl_c.last_frame_seq), PRISM_OK, "ack hlc");
  CHECK_EQ_I32(prism_bridge_window_render_frame(hlp), PRISM_OK, "render hlp");
  CHECK_EQ_I32(prism_bridge_window_ack_frame(hlp, sl_p.last_frame_seq), PRISM_OK, "ack hlp");
  CHECK_EQ_I32(sl_c.saw_101_light, 1, "window_create(101) inherited Light initial appearance");
  CHECK_EQ_I32(sl_p.saw_101_light, 1, "window_create_with_platform(101) inherited Light initial appearance");
  CHECK_EQ_I32(prism_bridge_window_destroy(hlc), PRISM_OK, "destroy hlc");
  CHECK_EQ_I32(prism_bridge_window_destroy(hlp), PRISM_OK, "destroy hlp");
  CHECK_EQ_I32((int32_t)prism_text_pool_deinit(&sl_c.text_pool), 0, "sl_c leaked 0");
  CHECK_EQ_I32((int32_t)prism_text_pool_deinit(&sl_p.text_pool), 0, "sl_p leaked 0");

  /* Mode 0 cleans up custom kinds 101 & 102 so runtime stays strictly clean and 101 is rejected again. */
  CHECK_EQ_I32(prism_bridge_probe_configure_external_app(0), PRISM_OK, "m03_1 f03 reset mode 0");
  CHECK(prism_bridge_window_create(101, 360.0, 200.0, 1.0, &cblc, &h_bad) != PRISM_OK,
        "kind 101 rejected after mode 0 cleanup");
  CHECK_EQ_I32(prism_bridge_runtime_is_clean(), 1, "m03_1 f03 runtime strictly clean");
  printf("  [ok] m03_1_f03_multiwindow_custom_kind_and_appearance_passthrough (kinds=100/101/102, Dark/Light, create+with_platform=OK)\n");
}

typedef struct m01_lifecycle_vtable_v2 {
  uint32_t abi_version;
  uint32_t struct_size;
  void *user_data;
  prism_window_request_open_window_fn request_open_window;
  prism_window_request_open_child_popup_fn request_open_child_popup;
  prism_window_request_update_child_popup_frame_fn request_update_child_popup_frame;
  prism_window_request_set_window_title_fn request_set_window_title;
  prism_window_request_close_window_fn request_close_window;
  prism_window_request_set_window_appearance_fn request_set_window_appearance;
} m01_lifecycle_vtable_v2_t;

typedef struct m01_lifecycle_v3_rec {
  int32_t open_legacy_calls;
  int32_t open_token_calls;
  uint64_t last_spawn_token;
  int32_t raise_calls;
  uint64_t last_raise_target;
  int32_t focus_slot_calls;
  int32_t last_focus_slot;
} m01_lifecycle_v3_rec_t;

static int32_t m01_on_open_legacy(
    void *user_data,
    uint64_t window_handle,
    int32_t app_kind,
    double width,
    double height,
    const uint16_t *title_utf16,
    int32_t title_utf16_len,
    uint32_t flags) {
  (void)window_handle;
  (void)app_kind;
  (void)width;
  (void)height;
  (void)title_utf16;
  (void)title_utf16_len;
  (void)flags;
  m01_lifecycle_v3_rec_t *r = (m01_lifecycle_v3_rec_t *)user_data;
  r->open_legacy_calls += 1;
  return PRISM_OK;
}

static int32_t m01_on_open_with_token(
    void *user_data,
    uint64_t window_handle,
    int32_t app_kind,
    double width,
    double height,
    const uint16_t *title_utf16,
    int32_t title_utf16_len,
    uint32_t flags,
    uint64_t spawn_token) {
  (void)window_handle;
  (void)app_kind;
  (void)width;
  (void)height;
  (void)title_utf16;
  (void)title_utf16_len;
  (void)flags;
  m01_lifecycle_v3_rec_t *r = (m01_lifecycle_v3_rec_t *)user_data;
  r->open_token_calls += 1;
  r->last_spawn_token = spawn_token;
  return PRISM_OK;
}

static int32_t m01_on_raise_window(
    void *user_data,
    uint64_t window_handle,
    uint64_t target_window_handle) {
  (void)window_handle;
  m01_lifecycle_v3_rec_t *r = (m01_lifecycle_v3_rec_t *)user_data;
  r->raise_calls += 1;
  r->last_raise_target = target_window_handle;
  return PRISM_OK;
}

static int32_t m01_on_focus_native_slot(
    void *user_data,
    uint64_t window_handle,
    int32_t slot_id) {
  (void)window_handle;
  m01_lifecycle_v3_rec_t *r = (m01_lifecycle_v3_rec_t *)user_data;
  r->focus_slot_calls += 1;
  r->last_focus_slot = slot_id;
  return PRISM_OK;
}

typedef struct m01_mw_probe_ctx {
  prism_text_pool_t text_pool;
  int32_t last_frame_seq;
  char last_measured_ascii[256];
} m01_mw_probe_ctx_t;

static int32_t m01_mw_probe_measure(
    void *user_data,
    uint64_t window_handle,
    const uint16_t *text_utf16,
    int32_t text_utf16_len,
    const uint16_t *font_family_utf16,
    int32_t font_family_utf16_len,
    const prism_text_measure_params_t *params,
    prism_text_measure_result_t *out_result) {
  (void)window_handle;
  (void)font_family_utf16;
  (void)font_family_utf16_len;
  m01_mw_probe_ctx_t *st = (m01_mw_probe_ctx_t *)user_data;
  char ascii[256];
  int32_t n = (text_utf16_len < 255) ? text_utf16_len : 255;
  for (int32_t i = 0; i < n; i++) {
    ascii[i] = (text_utf16[i] < 128U) ? (char)text_utf16[i] : '?';
  }
  ascii[n] = '\0';
  if (strstr(ascii, "MW_CTX ") != NULL) {
    memcpy(st->last_measured_ascii, ascii, (size_t)n + 1U);
  }
  int32_t *payload = (int32_t *)malloc(sizeof(int32_t));
  if (payload == NULL) {
    return PRISM_ERR_OUT_OF_MEMORY;
  }
  *payload = text_utf16_len;
  int32_t id = prism_text_pool_alloc(&st->text_pool, payload);
  if (id <= 0) {
    free(payload);
    return (id < 0) ? id : PRISM_ERR_INVALID_SHAPED_TEXT_ID;
  }
  double fs = (params->font_size > 0.0) ? params->font_size : 14.0;
  out_result->line_count = 1;
  out_result->shaped_text_id = id;
  out_result->width = (double)(text_utf16_len > 0 ? text_utf16_len : 1) * (fs * 0.6);
  out_result->height = fs * 1.4;
  out_result->first_baseline = fs;
  out_result->last_baseline = fs;
  return PRISM_OK;
}

static void m01_mw_probe_release(void *user_data, uint64_t window_handle, int32_t id) {
  (void)window_handle;
  m01_mw_probe_ctx_t *st = (m01_mw_probe_ctx_t *)user_data;
  (void)prism_text_pool_release_layout(&st->text_pool, id);
}

static void m01_mw_probe_on_commit(
    void *user_data,
    uint64_t window_handle,
    const uint8_t *commit_bytes,
    int32_t commit_len) {
  (void)window_handle;
  m01_mw_probe_ctx_t *st = (m01_mw_probe_ctx_t *)user_data;
  prism_frame_commit_view_t view;
  int32_t err_off = 0;
  if (prism_decode_frame_commit(commit_bytes, (size_t)commit_len, &view, &err_off) == PRISM_OK) {
    st->last_frame_seq = view.frame_seq;
    (void)prism_text_pool_apply_commit(&st->text_pool, &view, NULL, NULL);
  }
}

static void test_m01_lifecycle_v1_v2_v3_compat_spawn_token_and_raise_window(void) {
  /* 1. Verify exact v1 / v2 / v3 lifecycle vtable size offsets and backward compatibility. */
  CHECK(sizeof(m03_lifecycle_vtable_v1_t) ==
            offsetof(prism_window_lifecycle_vtable_t, request_set_window_appearance),
        "m01: v1 lifecycle struct_size matches offsetof(request_set_window_appearance)");
  CHECK(sizeof(m01_lifecycle_vtable_v2_t) ==
            offsetof(prism_window_lifecycle_vtable_t, request_open_window_with_token),
        "m01: v2 lifecycle struct_size matches offsetof(request_open_window_with_token)");

  m01_lifecycle_v3_rec_t v2_rec;
  memset(&v2_rec, 0, sizeof(v2_rec));
  m01_lifecycle_vtable_v2_t v2_vt;
  memset(&v2_vt, 0, sizeof(v2_vt));
  v2_vt.abi_version = PRISM_WINDOW_LIFECYCLE_ABI_VERSION_V2;
  v2_vt.struct_size = (uint32_t)sizeof(m01_lifecycle_vtable_v2_t);
  v2_vt.user_data = &v2_rec;
  v2_vt.request_open_window = m01_on_open_legacy;
  CHECK_EQ_I32(
      prism_spine_set_window_lifecycle_vtable((const prism_window_lifecycle_vtable_t *)&v2_vt),
      PRISM_OK,
      "m01: v2 lifecycle vtable accepted");

  /* Reject mismatched version/size combinations. */
  prism_window_lifecycle_vtable_t bad;
  memset(&bad, 0, sizeof(bad));
  bad.abi_version = PRISM_WINDOW_LIFECYCLE_ABI_VERSION_V2;
  bad.struct_size = (uint32_t)sizeof(prism_window_lifecycle_vtable_t);
  CHECK_EQ_I32(prism_spine_set_window_lifecycle_vtable(&bad), PRISM_ERR_UNSUPPORTED_VERSION,
               "m01: v2 version with v3 size rejected");
  bad.abi_version = PRISM_WINDOW_LIFECYCLE_ABI_VERSION;
  bad.struct_size = (uint32_t)sizeof(m01_lifecycle_vtable_v2_t);
  CHECK_EQ_I32(prism_spine_set_window_lifecycle_vtable(&bad), PRISM_ERR_UNSUPPORTED_VERSION,
               "m01: v3 version with v2 size rejected");

  /* 2. Under v2 vtable, cmd 958 (OpenWindowWithToken) falls back to request_open_window,
     and cmd 959 (RaiseSelfWindow) safely returns NO_VTABLE without crashing. */
  mw_win_ctx_t wctx;
  mw_win_ctx_init(&wctx, 300);
  prism_window_callbacks_t wcb = {&wctx, mw_cb_measure_text, mw_cb_release_layout_text, mw_cb_on_frame_commit};
  uint64_t wh = PRISM_INVALID_WINDOW_HANDLE;
  CHECK_EQ_I32(prism_bridge_window_create_wake_lifecycle_probe(400.0, 240.0, 1.0, &wcb, &wh),
               PRISM_OK, "m01: create wake probe for v2 compat");
  CHECK_EQ_I32(
      prism_spine_set_window_lifecycle_vtable((const prism_window_lifecycle_vtable_t *)&v2_vt),
      PRISM_OK,
      "m01: force v2 vtable active");
  prism_host_event_t ev_open_tok = prism_event_menu_command(958, PRISM_MENU_COMMAND_SOURCE_PROGRAMMATIC);
  prism_host_event_t ev_raise = prism_event_menu_command(959, PRISM_MENU_COMMAND_SOURCE_PROGRAMMATIC);
  CHECK_EQ_I32(prism_bridge_window_dispatch_event_only(wh, &ev_open_tok), PRISM_OK, "m01: v2 open_with_token fallback");
  CHECK_EQ_I32(prism_bridge_window_dispatch_event_only(wh, &ev_raise), PRISM_OK, "m01: v2 raise safely ignored");
  CHECK_EQ_I32(v2_rec.open_legacy_calls, 1, "m01: v2 fell back to request_open_window");
  CHECK_EQ_I32(v2_rec.raise_calls, 0, "m01: v2 raise NULL not called");
  CHECK_EQ_I32(prism_bridge_window_destroy(wh), PRISM_OK, "m01: destroy wake probe");
  CHECK_EQ_I32(mw_apply_teardown_staged(&wctx), PRISM_OK, "m01: teardown wake probe");
  mw_win_ctx_deinit(&wctx);

  /* Restore v3 router vtable. */
  CHECK_EQ_I32(prism_bridge_window_router_init(), PRISM_OK, "m01: restore v3 router");

  /* 3. Pre-allocated WindowHandle + spawn_token via create_app_with_token & create_with_token (mode 11). */
  CHECK_EQ_I32(prism_bridge_probe_configure_external_app(11), PRISM_OK, "m01: configure mode 11");
  m01_mw_probe_ctx_t p1, p2;
  memset(&p1, 0, sizeof(p1));
  memset(&p2, 0, sizeof(p2));
  CHECK_EQ_I32(prism_text_pool_init(&p1.text_pool, 1, test_prmi_free_text_cb, NULL), PRISM_OK, "m01: init p1 pool");
  CHECK_EQ_I32(prism_text_pool_init(&p2.text_pool, 1, test_prmi_free_text_cb, NULL), PRISM_OK, "m01: init p2 pool");
  prism_window_callbacks_t cb1 = {&p1, m01_mw_probe_measure, m01_mw_probe_release, m01_mw_probe_on_commit};
  prism_window_callbacks_t cb2 = {&p2, m01_mw_probe_measure, m01_mw_probe_release, m01_mw_probe_on_commit};

  uint64_t tok1 = 0xAABBCCDDEEFF0011ULL;
  uint64_t tok2 = 0x1122334455667788ULL;
  uint64_t h1 = PRISM_INVALID_WINDOW_HANDLE;
  uint64_t h2 = PRISM_INVALID_WINDOW_HANDLE;
  CHECK_EQ_I32(
      prism_bridge_window_create_app_with_token(
          360.0, 200.0, 1.0, PRISM_PLATFORM_MACOS, tok1, &cb1, &h1),
      PRISM_OK,
      "m01: create_app_with_token h1");
  CHECK_EQ_I32(
      prism_bridge_window_create_with_token(
          PRISM_APP_KIND_CUSTOM, 360.0, 200.0, 1.0, PRISM_PLATFORM_WINDOWS, tok2, &cb2, &h2),
      PRISM_OK,
      "m01: create_with_token h2");

  CHECK_EQ_I32(prism_bridge_window_render_frame(h1), PRISM_OK, "m01: render h1");
  CHECK_EQ_I32(prism_bridge_window_ack_frame(h1, p1.last_frame_seq), PRISM_OK, "m01: ack h1");
  CHECK_EQ_I32(prism_bridge_window_render_frame(h2), PRISM_OK, "m01: render h2");
  CHECK_EQ_I32(prism_bridge_window_ack_frame(h2, p2.last_frame_seq), PRISM_OK, "m01: ack h2");

  char expected1[128], expected2[128];
  snprintf(expected1, sizeof(expected1), "MW_CTX H=%llu T=%llu",
           (unsigned long long)h1, (unsigned long long)tok1);
  snprintf(expected2, sizeof(expected2), "MW_CTX H=%llu T=%llu",
           (unsigned long long)h2, (unsigned long long)tok2);
  CHECK(strcmp(p1.last_measured_ascii, expected1) == 0,
        "m01: root(ctx) line 1 read exact pre-allocated h1 and tok1");
  CHECK(strcmp(p2.last_measured_ascii, expected2) == 0,
        "m01: root(ctx) line 1 read exact pre-allocated h2 and tok2");

  /* 4. Per-window v3 lifecycle callbacks receive spawn_token & RaiseWindow; NULL with_token falls back. */
  m01_lifecycle_v3_rec_t rec1, rec2;
  memset(&rec1, 0, sizeof(rec1));
  memset(&rec2, 0, sizeof(rec2));
  prism_window_lifecycle_callbacks_t lcb1;
  memset(&lcb1, 0, sizeof(lcb1));
  lcb1.user_data = &rec1;
  lcb1.request_open_window = m01_on_open_legacy;
  lcb1.request_open_window_with_token = m01_on_open_with_token;
  lcb1.request_raise_window = m01_on_raise_window;
  lcb1.request_focus_native_slot = m01_on_focus_native_slot;
  CHECK_EQ_I32(prism_bridge_window_set_lifecycle_callbacks(h1, &lcb1), PRISM_OK, "m01: set lcb1");

  prism_window_lifecycle_callbacks_t lcb2;
  memset(&lcb2, 0, sizeof(lcb2));
  lcb2.user_data = &rec2;
  lcb2.request_open_window = m01_on_open_legacy; /* with_token == NULL -> fallback */
  CHECK_EQ_I32(prism_bridge_window_set_lifecycle_callbacks(h2, &lcb2), PRISM_OK, "m01: set lcb2");

  prism_host_event_t cmd_open = prism_event_menu_command(961, PRISM_MENU_COMMAND_SOURCE_PROGRAMMATIC);
  prism_host_event_t cmd_raise_self = prism_event_menu_command(962, PRISM_MENU_COMMAND_SOURCE_PROGRAMMATIC);
  CHECK_EQ_I32(prism_bridge_window_dispatch_event_only(h1, &cmd_open), PRISM_OK, "m01: h1 cmd 961");
  CHECK_EQ_I32(prism_bridge_window_dispatch_event_only(h1, &cmd_raise_self), PRISM_OK, "m01: h1 cmd 962");
  CHECK_EQ_I32(rec1.open_token_calls, 1, "m01: h1 received request_open_window_with_token");
  CHECK_EQ_I32(rec1.open_legacy_calls, 0, "m01: h1 did not double-fire legacy open");
  CHECK(rec1.last_spawn_token == 0x1122334455667788ULL, "m01: h1 spawn_token exact");
  CHECK_EQ_I32(rec1.raise_calls, 1, "m01: h1 received request_raise_window");
  CHECK(rec1.last_raise_target == h1, "m01: h1 raise target == h1");

  CHECK_EQ_I32(prism_bridge_window_dispatch_event_only(h2, &cmd_open), PRISM_OK, "m01: h2 cmd 961 fallback");
  CHECK_EQ_I32(rec2.open_legacy_calls, 1, "m01: h2 fell back to request_open_window");

  CHECK_EQ_I32(prism_bridge_window_destroy(h1), PRISM_OK, "m01: destroy h1");
  CHECK_EQ_I32(prism_bridge_window_destroy(h2), PRISM_OK, "m01: destroy h2");
  CHECK_EQ_I32((int32_t)prism_text_pool_deinit(&p1.text_pool), 0, "m01: p1 pool clean");
  CHECK_EQ_I32((int32_t)prism_text_pool_deinit(&p2.text_pool), 0, "m01: p2 pool clean");

  /* 5. Verify prism_interaction_state_t tail fields (has_focused_readonly_editor, focused_editor_can_redo). */
  CHECK_EQ_I32(prism_bridge_probe_configure_external_app(12), PRISM_OK, "m01: configure mode 12");
  m01_mw_probe_ctx_t p3;
  memset(&p3, 0, sizeof(p3));
  CHECK_EQ_I32(prism_text_pool_init(&p3.text_pool, 1, test_prmi_free_text_cb, NULL), PRISM_OK, "m01: init p3 pool");
  prism_window_callbacks_t cb3 = {&p3, m01_mw_probe_measure, m01_mw_probe_release, m01_mw_probe_on_commit};
  uint64_t h3 = PRISM_INVALID_WINDOW_HANDLE;
  CHECK_EQ_I32(
      prism_bridge_window_create_app_with_token(
          400.0, 240.0, 1.0, PRISM_PLATFORM_MACOS, 0ULL, &cb3, &h3),
      PRISM_OK,
      "m01: create mode 12 window");
  CHECK_EQ_I32(prism_bridge_window_render_frame(h3), PRISM_OK, "m01: render h3");
  CHECK_EQ_I32(prism_bridge_window_ack_frame(h3, p3.last_frame_seq), PRISM_OK, "m01: ack h3");

  prism_interaction_state_t ist;
  memset(&ist, 0, sizeof(ist));
  CHECK_EQ_I32(prism_bridge_window_query_interaction_state(h3, &ist), PRISM_OK, "m01: ist ro");
  CHECK_EQ_I32(ist.has_focused_editor, 0, "m01: ro has_focused_editor == 0");
  CHECK_EQ_I32(ist.has_focused_readonly_editor, 1, "m01: ro has_focused_readonly_editor == 1");
  CHECK_EQ_I32(ist.focused_editor_can_redo, 0, "m01: ro focused_editor_can_redo == 0");

  prism_host_event_t cmd_focus_ed = prism_event_menu_command(971, PRISM_MENU_COMMAND_SOURCE_PROGRAMMATIC);
  CHECK_EQ_I32(prism_bridge_window_dispatch_event_only(h3, &cmd_focus_ed), PRISM_OK, "m01: focus ed");
  CHECK_EQ_I32(prism_bridge_window_query_interaction_state(h3, &ist), PRISM_OK, "m01: ist ed");
  CHECK_EQ_I32(ist.has_focused_editor, 1, "m01: ed has_focused_editor == 1");
  CHECK_EQ_I32(ist.has_focused_readonly_editor, 0, "m01: ed has_focused_readonly_editor == 0");
  CHECK_EQ_I32(ist.focused_editor_can_redo, 0, "m01: ed can_redo == 0 initially");

  uint16_t bang = (uint16_t)'!';
  prism_host_event_t ev_ins = prism_event_ime_insert_text(&bang, 1, PRISM_IME_NO_REPLACEMENT, 0);
  CHECK_EQ_I32(prism_bridge_window_dispatch_event_only(h3, &ev_ins), PRISM_OK, "m01: insert !");
  uint16_t kz = (uint16_t)'z';
  prism_host_event_t ev_undo = prism_event_key(
      PRISM_KEY_KIND_DOWN, PRISM_KEY_CODE_CHAR, (int32_t)'z', PRISM_MODIFIER_META, &kz, 1);
  CHECK_EQ_I32(prism_bridge_window_dispatch_event_only(h3, &ev_undo), PRISM_OK, "m01: undo Cmd+Z");
  CHECK_EQ_I32(prism_bridge_window_query_interaction_state(h3, &ist), PRISM_OK, "m01: ist after undo");
  CHECK_EQ_I32(ist.focused_editor_can_redo, 1, "m01: ed can_redo == 1 after undo");

  uint16_t ky = (uint16_t)'y';
  prism_host_event_t ev_redo = prism_event_key(
      PRISM_KEY_KIND_DOWN, PRISM_KEY_CODE_CHAR, (int32_t)'y', PRISM_MODIFIER_META, &ky, 1);
  CHECK_EQ_I32(prism_bridge_window_dispatch_event_only(h3, &ev_redo), PRISM_OK, "m01: redo Cmd+Y");
  CHECK_EQ_I32(prism_bridge_window_query_interaction_state(h3, &ist), PRISM_OK, "m01: ist after redo");
  CHECK_EQ_I32(ist.focused_editor_can_redo, 0, "m01: ed can_redo == 0 after redo");

  CHECK_EQ_I32(prism_bridge_window_destroy(h3), PRISM_OK, "m01: destroy h3");
  CHECK_EQ_I32((int32_t)prism_text_pool_deinit(&p3.text_pool), 0, "m01: p3 pool clean");
  CHECK_EQ_I32(prism_bridge_probe_configure_external_app(0), PRISM_OK, "m01: reset mode 0");
  CHECK_EQ_I32(prism_bridge_runtime_is_clean(), 1, "m01: runtime strictly clean");
  printf("  [ok] m01_lifecycle_v1_v2_v3_compat_spawn_token_and_raise_window (v1/v2/v3=OK, prealloc+token=OK, ro+can_redo=OK)\n");
}

/* ---- M-02 (REQ-03, D-03): Unified Spine call depth guard prism_bridge_is_in_dispatch ---- */

typedef struct m02_dispatch_probe_ctx {
  prism_text_pool_t text_pool;
  int32_t next_text_id;
  int32_t measure_calls;
  int32_t measure_saw_in_dispatch;
  int32_t release_calls;
  int32_t release_saw_in_dispatch;
  int32_t commit_calls;
  int32_t commit_saw_in_dispatch;
  int32_t commit_reentrant_rc;
  int32_t commit_still_in_dispatch_after_nested;
  int32_t a11y_calls;
  int32_t a11y_saw_in_dispatch;
  int32_t menu_calls;
  int32_t menu_saw_in_dispatch;
  int32_t lifecycle_calls;
  int32_t lifecycle_saw_in_dispatch;
  int32_t wake_calls;
  int32_t wake_saw_in_dispatch;
  int32_t last_frame_seq;
} m02_dispatch_probe_ctx_t;

static int32_t m02_dispatch_measure_cb(
    void *user_data,
    uint64_t window_handle,
    const uint16_t *text_utf16,
    int32_t text_utf16_len,
    const uint16_t *font_family_utf16,
    int32_t font_family_utf16_len,
    const prism_text_measure_params_t *params,
    prism_text_measure_result_t *out_result) {
  (void)window_handle;
  (void)text_utf16;
  (void)font_family_utf16;
  (void)font_family_utf16_len;
  (void)params;
  m02_dispatch_probe_ctx_t *ctx = (m02_dispatch_probe_ctx_t *)user_data;
  ctx->measure_calls += 1;
  if (prism_bridge_is_in_dispatch() == 1) {
    ctx->measure_saw_in_dispatch += 1;
  }
  int32_t *payload = (int32_t *)malloc(sizeof(int32_t));
  if (payload == NULL) {
    return PRISM_ERR_OUT_OF_MEMORY;
  }
  *payload = text_utf16_len;
  int32_t id = prism_text_pool_alloc(&ctx->text_pool, payload);
  if (id <= 0) {
    free(payload);
    return (id < 0) ? id : PRISM_ERR_INVALID_SHAPED_TEXT_ID;
  }
  out_result->shaped_text_id = id;
  out_result->width = (double)(text_utf16_len > 0 ? text_utf16_len : 1) * 8.0;
  out_result->height = 18.0;
  out_result->first_baseline = 14.0;
  out_result->last_baseline = 14.0;
  out_result->line_count = 1;
  return PRISM_OK;
}

static void m02_dispatch_release_cb(
    void *user_data,
    uint64_t window_handle,
    int32_t shaped_text_id) {
  (void)window_handle;
  m02_dispatch_probe_ctx_t *ctx = (m02_dispatch_probe_ctx_t *)user_data;
  ctx->release_calls += 1;
  if (prism_bridge_is_in_dispatch() == 1) {
    ctx->release_saw_in_dispatch += 1;
  }
  (void)prism_text_pool_release_layout(&ctx->text_pool, shaped_text_id);
}

static void m02_dispatch_commit_cb(
    void *user_data,
    uint64_t window_handle,
    const uint8_t *commit_bytes,
    int32_t commit_len) {
  m02_dispatch_probe_ctx_t *ctx = (m02_dispatch_probe_ctx_t *)user_data;
  ctx->commit_calls += 1;
  if (prism_bridge_is_in_dispatch() == 1) {
    ctx->commit_saw_in_dispatch += 1;
  }
  /* Exercise nested reentrant bridge call: depth 1 -> 2 -> 1 must remain in dispatch! */
  if (ctx->commit_calls == 1) {
    ctx->commit_reentrant_rc = prism_bridge_window_render_frame(window_handle);
    ctx->commit_still_in_dispatch_after_nested = prism_bridge_is_in_dispatch();
  }
  prism_frame_commit_view_t view;
  int32_t err_off = 0;
  if (prism_decode_frame_commit(commit_bytes, (size_t)commit_len, &view, &err_off) == PRISM_OK) {
    ctx->last_frame_seq = view.frame_seq;
    (void)prism_text_pool_apply_commit(&ctx->text_pool, &view, NULL, NULL);
  }
}

static void m02_dispatch_a11y_cb(
    void *user_data,
    uint64_t window_handle,
    const uint8_t *bytes,
    int32_t len) {
  (void)window_handle;
  (void)bytes;
  (void)len;
  m02_dispatch_probe_ctx_t *ctx = (m02_dispatch_probe_ctx_t *)user_data;
  ctx->a11y_calls += 1;
  if (prism_bridge_is_in_dispatch() == 1) {
    ctx->a11y_saw_in_dispatch += 1;
  }
}

static void m02_dispatch_menu_cb(
    void *user_data,
    uint64_t window_handle,
    const uint8_t *bytes,
    int32_t len) {
  (void)window_handle;
  (void)bytes;
  (void)len;
  m02_dispatch_probe_ctx_t *ctx = (m02_dispatch_probe_ctx_t *)user_data;
  ctx->menu_calls += 1;
  if (prism_bridge_is_in_dispatch() == 1) {
    ctx->menu_saw_in_dispatch += 1;
  }
}

static int32_t m02_dispatch_raise_cb(
    void *user_data,
    uint64_t window_handle,
    uint64_t target_window_handle) {
  (void)window_handle;
  (void)target_window_handle;
  m02_dispatch_probe_ctx_t *ctx = (m02_dispatch_probe_ctx_t *)user_data;
  ctx->lifecycle_calls += 1;
  if (prism_bridge_is_in_dispatch() == 1) {
    ctx->lifecycle_saw_in_dispatch += 1;
  }
  return PRISM_OK;
}

static void m02_dispatch_wake_cb(void *user_data, uint64_t window_handle) {
  (void)window_handle;
  m02_dispatch_probe_ctx_t *ctx = (m02_dispatch_probe_ctx_t *)user_data;
  ctx->wake_calls += 1;
  ctx->wake_saw_in_dispatch = prism_bridge_is_in_dispatch();
}

static void test_m02_bridge_is_in_dispatch_depth_and_error_paths(void) {
  CHECK_EQ_I32(prism_bridge_is_in_dispatch(), 0, "m02_disp: idle == 0 before test");

  /* 1. Pure-C wake registry wrappers MUST NOT touch g_in_spine_call_depth. */
  m02_dispatch_probe_ctx_t ctx;
  memset(&ctx, 0, sizeof(ctx));
  CHECK_EQ_I32(prism_text_pool_init(&ctx.text_pool, 1, test_prmi_free_text_cb, NULL),
               PRISM_OK, "m02_disp: init pool");
  uint64_t fake_wake_handle = prism_window_handle_pack(999, 1);
  CHECK_EQ_I32(prism_bridge_register_wake(fake_wake_handle, m02_dispatch_wake_cb, &ctx),
               PRISM_OK, "m02_disp: register wake");
  CHECK_EQ_I32(prism_bridge_is_in_dispatch(), 0, "m02_disp: 0 after register_wake");
  CHECK_EQ_I32(prism_bridge_request_frame(fake_wake_handle), 1, "m02_disp: request_frame");
  CHECK_EQ_I32(ctx.wake_calls, 1, "m02_disp: wake callback fired");
  CHECK_EQ_I32(ctx.wake_saw_in_dispatch, 0, "m02_disp: wake callback sees is_in_dispatch == 0");
  CHECK_EQ_I32(prism_bridge_is_in_dispatch(), 0, "m02_disp: 0 after request_frame");
  CHECK_EQ_I32(prism_bridge_unregister_wake(fake_wake_handle, &ctx), PRISM_OK,
               "m02_disp: unregister wake");
  CHECK_EQ_I32(prism_bridge_is_in_dispatch(), 0, "m02_disp: 0 after unregister_wake");

  /* 2. All callbacks invoked during C -> MoonBit calls observe is_in_dispatch() == 1,
     nested reentrant bridge calls preserve depth 1->2->1, and outer return restores 0. */
  prism_window_callbacks_t cbs = {
      &ctx, m02_dispatch_measure_cb, m02_dispatch_release_cb, m02_dispatch_commit_cb};
  uint64_t wh = PRISM_INVALID_WINDOW_HANDLE;
  CHECK_EQ_I32(
      prism_bridge_window_create_wake_lifecycle_probe(400.0, 260.0, 1.0, &cbs, &wh),
      PRISM_OK,
      "m02_disp: create wake_lifecycle_probe");
  CHECK_EQ_I32(prism_bridge_is_in_dispatch(), 0, "m02_disp: 0 after create");

  prism_window_a11y_callbacks_t acbs = {&ctx, m02_dispatch_a11y_cb};
  prism_window_shell_callbacks_t scbs = {&ctx, m02_dispatch_menu_cb};
  prism_window_lifecycle_callbacks_t lcbs;
  memset(&lcbs, 0, sizeof(lcbs));
  lcbs.user_data = &ctx;
  lcbs.request_raise_window = m02_dispatch_raise_cb;
  CHECK_EQ_I32(prism_bridge_window_set_a11y_callbacks(wh, &acbs), PRISM_OK, "m02_disp: set a11y");
  CHECK_EQ_I32(prism_bridge_window_set_shell_callbacks(wh, &scbs), PRISM_OK, "m02_disp: set shell");
  CHECK_EQ_I32(prism_bridge_window_set_lifecycle_callbacks(wh, &lcbs), PRISM_OK,
               "m02_disp: set lifecycle");

  CHECK_EQ_I32(prism_bridge_window_render_frame(wh), PRISM_OK, "m02_disp: render frame 0");
  CHECK_EQ_I32(prism_bridge_is_in_dispatch(), 0, "m02_disp: 0 after render_frame");
  CHECK(ctx.measure_calls > 0 && ctx.measure_saw_in_dispatch == ctx.measure_calls,
        "m02_disp: measure_text always saw is_in_dispatch == 1");
  CHECK(ctx.commit_calls == 1 && ctx.commit_saw_in_dispatch == 1,
        "m02_disp: on_frame_commit saw is_in_dispatch == 1");
  CHECK_EQ_I32(ctx.commit_reentrant_rc, PRISM_ERR_REENTRANCY,
               "m02_disp: nested reentrant render_frame returned PRISM_ERR_REENTRANCY");
  CHECK_EQ_I32(ctx.commit_still_in_dispatch_after_nested, 1,
               "m02_disp: depth stayed >= 1 after nested reentrant call returned");
  CHECK(ctx.a11y_calls > 0 && ctx.a11y_saw_in_dispatch == ctx.a11y_calls,
        "m02_disp: on_a11y_update saw is_in_dispatch == 1");
  CHECK(ctx.menu_calls > 0 && ctx.menu_saw_in_dispatch == ctx.menu_calls,
        "m02_disp: on_menu_update saw is_in_dispatch == 1");

  CHECK_EQ_I32(prism_bridge_window_ack_frame(wh, ctx.last_frame_seq), PRISM_OK, "m02_disp: ack");
  CHECK_EQ_I32(prism_bridge_is_in_dispatch(), 0, "m02_disp: 0 after ack");

  prism_host_event_t ev_raise = prism_event_menu_command(959, PRISM_MENU_COMMAND_SOURCE_PROGRAMMATIC);
  CHECK_EQ_I32(prism_bridge_window_dispatch_event_only(wh, &ev_raise), PRISM_OK,
               "m02_disp: dispatch_event_only raise");
  CHECK_EQ_I32(prism_bridge_is_in_dispatch(), 0, "m02_disp: 0 after dispatch_event_only");
  CHECK(ctx.lifecycle_calls == 1 && ctx.lifecycle_saw_in_dispatch == 1,
        "m02_disp: lifecycle callback saw is_in_dispatch == 1");

  /* Destroy triggers release_layout_text callbacks, which must also see is_in_dispatch == 1. */
  CHECK_EQ_I32(prism_bridge_window_destroy(wh), PRISM_OK, "m02_disp: destroy wh");
  CHECK_EQ_I32(prism_bridge_is_in_dispatch(), 0, "m02_disp: 0 after destroy");
  CHECK(ctx.release_calls > 0 && ctx.release_saw_in_dispatch == ctx.release_calls,
        "m02_disp: release_layout_text always saw is_in_dispatch == 1");
  CHECK_EQ_I32((int32_t)prism_text_pool_deinit(&ctx.text_pool), 0, "m02_disp: pool clean");

  /* 3. Error / early-return branches across bridge entries MUST restore is_in_dispatch() == 0. */
  uint64_t stale = wh;
  prism_session_diagnostics_t diag;
  prism_frame_stats_t fstats;
  prism_interaction_state_t ist;
  prism_ime_rect_result_t irect;
  prism_ime_substring_result_t isub;
  prism_workspace_snapshot_t wsnap;
  prism_drag_feedback_t drag;
  prism_host_event_t ev_noop = prism_event_pointer_move(1, 0.0, 0.0, 0);
  uint8_t bad_bytes[4] = {1, 2, 3, 4};

  CHECK(prism_bridge_window_render_frame(stale) == PRISM_ERR_STALE_WINDOW, "m02_disp: stale render");
  CHECK_EQ_I32(prism_bridge_is_in_dispatch(), 0, "m02_disp: 0 after stale render");
  CHECK(prism_bridge_window_dispatch_event(stale, &ev_noop) == PRISM_ERR_STALE_WINDOW, "m02_disp: stale dispatch");
  CHECK_EQ_I32(prism_bridge_is_in_dispatch(), 0, "m02_disp: 0 after stale dispatch");
  CHECK(prism_bridge_window_dispatch_raw_event_bytes(stale, bad_bytes, sizeof(bad_bytes)) < 0,
        "m02_disp: malformed raw dispatch");
  CHECK_EQ_I32(prism_bridge_is_in_dispatch(), 0, "m02_disp: 0 after malformed raw dispatch");
  CHECK(prism_bridge_window_ack_frame(stale, 1) == PRISM_ERR_STALE_WINDOW, "m02_disp: stale ack");
  CHECK_EQ_I32(prism_bridge_is_in_dispatch(), 0, "m02_disp: 0 after stale ack");
  CHECK(prism_bridge_window_reject_frame(stale, 1) == PRISM_ERR_STALE_WINDOW, "m02_disp: stale reject");
  CHECK_EQ_I32(prism_bridge_is_in_dispatch(), 0, "m02_disp: 0 after stale reject");
  CHECK(prism_bridge_window_set_split_overlay_plane(stale, 1) == PRISM_ERR_STALE_WINDOW, "m02_disp: stale split");
  CHECK_EQ_I32(prism_bridge_is_in_dispatch(), 0, "m02_disp: 0 after stale split");
  CHECK(prism_bridge_window_hit_test_overlay(stale, 1.0, 1.0) == PRISM_ERR_STALE_WINDOW, "m02_disp: stale hit");
  CHECK_EQ_I32(prism_bridge_is_in_dispatch(), 0, "m02_disp: 0 after stale hit");
  CHECK(prism_bridge_window_surface_lost(stale) == PRISM_ERR_STALE_WINDOW, "m02_disp: stale surf_lost");
  CHECK_EQ_I32(prism_bridge_is_in_dispatch(), 0, "m02_disp: 0 after stale surf_lost");
  CHECK(prism_bridge_window_destroy(stale) == PRISM_ERR_STALE_WINDOW, "m02_disp: stale destroy");
  CHECK_EQ_I32(prism_bridge_is_in_dispatch(), 0, "m02_disp: 0 after stale destroy");
  CHECK(prism_bridge_window_get_diagnostics(stale, &diag) == PRISM_OK, "m02_disp: post-destroy diag");
  CHECK_EQ_I32(prism_bridge_is_in_dispatch(), 0, "m02_disp: 0 after post-destroy diag");
  uint64_t bogus = prism_window_handle_pack(9999, 77);
  CHECK(prism_bridge_window_get_diagnostics(bogus, &diag) == PRISM_ERR_STALE_WINDOW, "m02_disp: bogus diag");
  CHECK_EQ_I32(prism_bridge_is_in_dispatch(), 0, "m02_disp: 0 after bogus diag");
  CHECK(prism_bridge_window_get_last_stats(bogus, &fstats) == PRISM_ERR_STALE_WINDOW, "m02_disp: bogus stats");
  CHECK_EQ_I32(prism_bridge_is_in_dispatch(), 0, "m02_disp: 0 after bogus stats");
  CHECK(prism_bridge_window_query_interaction_state(stale, &ist) == PRISM_ERR_STALE_WINDOW, "m02_disp: stale ist");
  CHECK_EQ_I32(prism_bridge_is_in_dispatch(), 0, "m02_disp: 0 after stale ist");
  CHECK(prism_bridge_window_query_ime_rect_for_range(stale, 0, 1, &irect) == PRISM_ERR_STALE_WINDOW,
        "m02_disp: stale ime_rect");
  CHECK_EQ_I32(prism_bridge_is_in_dispatch(), 0, "m02_disp: 0 after stale ime_rect");
  CHECK(prism_bridge_window_query_ime_substring(stale, 0, 1, &isub, NULL, 0) == PRISM_ERR_STALE_WINDOW,
        "m02_disp: stale ime_sub");
  CHECK_EQ_I32(prism_bridge_is_in_dispatch(), 0, "m02_disp: 0 after stale ime_sub");
  CHECK(prism_bridge_window_query_workspace_snapshot(stale, &wsnap) == PRISM_ERR_STALE_WINDOW,
        "m02_disp: stale wsnap");
  CHECK_EQ_I32(prism_bridge_is_in_dispatch(), 0, "m02_disp: 0 after stale wsnap");
  CHECK(prism_bridge_window_query_drag_feedback(stale, &drag) == PRISM_ERR_STALE_WINDOW, "m02_disp: stale drag");
  CHECK_EQ_I32(prism_bridge_is_in_dispatch(), 0, "m02_disp: 0 after stale drag");
  CHECK(prism_bridge_window_advance_clock(stale, 100) == PRISM_ERR_STALE_WINDOW, "m02_disp: stale clock");
  CHECK_EQ_I32(prism_bridge_is_in_dispatch(), 0, "m02_disp: 0 after stale clock");
  CHECK(prism_bridge_window_has_active_timers(stale) == PRISM_ERR_STALE_WINDOW, "m02_disp: stale timers");
  CHECK_EQ_I32(prism_bridge_is_in_dispatch(), 0, "m02_disp: 0 after stale timers");
  CHECK(prism_bridge_window_last_key_handled(stale) == PRISM_ERR_STALE_WINDOW, "m02_disp: stale last_key");
  CHECK_EQ_I32(prism_bridge_is_in_dispatch(), 0, "m02_disp: 0 after stale last_key");
  CHECK(prism_bridge_window_is_alive(stale) == 0, "m02_disp: stale is_alive == 0");
  CHECK_EQ_I32(prism_bridge_is_in_dispatch(), 0, "m02_disp: 0 after stale is_alive");
  CHECK(prism_bridge_render_frame(99999) < 0, "m02_disp: Q-01 invalid session render");
  CHECK_EQ_I32(prism_bridge_is_in_dispatch(), 0, "m02_disp: 0 after Q-01 invalid session");
  uint64_t bad_h = PRISM_INVALID_WINDOW_HANDLE;
  CHECK(prism_bridge_window_create(-1, -10.0, -10.0, 0.0, &cbs, &bad_h) < 0, "m02_disp: invalid create");
  CHECK_EQ_I32(prism_bridge_is_in_dispatch(), 0, "m02_disp: 0 after invalid create");
  CHECK_EQ_I32(prism_bridge_runtime_is_clean(), 1, "m02_disp: runtime clean");
  printf("  [ok] m02_bridge_is_in_dispatch_depth_and_error_paths (measure=%d release=%d commit=%d a11y=%d menu=%d life=%d nested_depth=OK errors=0 wake_untouched=OK)\n",
         ctx.measure_calls, ctx.release_calls, ctx.commit_calls,
         ctx.a11y_calls, ctx.menu_calls, ctx.lifecycle_calls);
}

/* ---- PRISM-P1-01 (M-01.1): Run-Once first-frame lifecycle two-phase drain ---- */

typedef struct p1_01_c11_rec {
  int32_t native_slot_updates;
  int32_t first_life_saw_slot_updates;
  int32_t seq[16];
  int32_t seq_len;
  int32_t set_title_calls;
  int32_t set_appearance_calls;
  int32_t set_appearance_tag;
  int32_t open_window_calls;
  int32_t open_window_kind;
  double open_window_w;
  double open_window_h;
  uint32_t open_window_flags;
  uint64_t open_window_token;
  int32_t raise_window_calls;
  uint64_t raised_target;
  int32_t focus_slot_calls;
  int32_t focused_slot_id;
  int32_t open_popup_calls;
  int32_t open_popup_id;
  int32_t update_popup_calls;
  int32_t update_popup_id;
  int32_t update_popup_visible;
  int32_t close_window_calls;
  int32_t close_window_force;
  int32_t in_dispatch_ok;
  int32_t reentrancy_ok;
  int32_t total_life_calls;
} p1_01_c11_rec_t;

static void p1_01_record_event(p1_01_c11_rec_t *r, uint64_t wh, int32_t kind) {
  if (r->total_life_calls == 0) {
    r->first_life_saw_slot_updates = r->native_slot_updates;
  }
  r->total_life_calls += 1;
  if (r->seq_len < 16) {
    r->seq[r->seq_len++] = kind;
  }
  if (prism_bridge_is_in_dispatch() == 1) {
    r->in_dispatch_ok += 1;
  }
  if (prism_bridge_window_render_frame(wh) == PRISM_ERR_REENTRANCY) {
    r->reentrancy_ok += 1;
  }
}

static void p1_01_on_native_slot_update(
    void *user_data,
    uint64_t window_handle,
    const uint8_t *slot_bytes,
    int32_t slot_len) {
  (void)window_handle;
  (void)slot_bytes;
  (void)slot_len;
  p1_01_c11_rec_t *r = (p1_01_c11_rec_t *)user_data;
  r->native_slot_updates += 1;
}

static int32_t p1_01_on_set_title(
    void *user_data,
    uint64_t wh,
    const uint16_t *title_utf16,
    int32_t title_utf16_len) {
  (void)title_utf16;
  (void)title_utf16_len;
  p1_01_c11_rec_t *r = (p1_01_c11_rec_t *)user_data;
  r->set_title_calls += 1;
  p1_01_record_event(r, wh, 1);
  return PRISM_OK;
}

static int32_t p1_01_on_set_appearance(void *user_data, uint64_t wh, int32_t tag) {
  p1_01_c11_rec_t *r = (p1_01_c11_rec_t *)user_data;
  r->set_appearance_calls += 1;
  r->set_appearance_tag = tag;
  p1_01_record_event(r, wh, 2);
  return PRISM_OK;
}

static int32_t p1_01_on_open_window_with_token(
    void *user_data,
    uint64_t wh,
    int32_t app_kind,
    double width,
    double height,
    const uint16_t *title_utf16,
    int32_t title_utf16_len,
    uint32_t flags,
    uint64_t spawn_token) {
  (void)title_utf16;
  (void)title_utf16_len;
  p1_01_c11_rec_t *r = (p1_01_c11_rec_t *)user_data;
  r->open_window_calls += 1;
  r->open_window_kind = app_kind;
  r->open_window_w = width;
  r->open_window_h = height;
  r->open_window_flags = flags;
  r->open_window_token = spawn_token;
  p1_01_record_event(r, wh, 3);
  return PRISM_OK;
}

static int32_t p1_01_on_raise_window(
    void *user_data,
    uint64_t wh,
    uint64_t target_window_handle) {
  p1_01_c11_rec_t *r = (p1_01_c11_rec_t *)user_data;
  r->raise_window_calls += 1;
  r->raised_target = target_window_handle;
  p1_01_record_event(r, wh, 4);
  return PRISM_OK;
}

static int32_t p1_01_on_focus_native_slot(
    void *user_data,
    uint64_t wh,
    int32_t slot_id) {
  p1_01_c11_rec_t *r = (p1_01_c11_rec_t *)user_data;
  r->focus_slot_calls += 1;
  r->focused_slot_id = slot_id;
  p1_01_record_event(r, wh, 5);
  return PRISM_OK;
}

static int32_t p1_01_on_open_child_popup(
    void *user_data,
    uint64_t wh,
    int32_t popup_id,
    double x,
    double y,
    double width,
    double height,
    uint32_t flags) {
  (void)x;
  (void)y;
  (void)width;
  (void)height;
  (void)flags;
  p1_01_c11_rec_t *r = (p1_01_c11_rec_t *)user_data;
  r->open_popup_calls += 1;
  r->open_popup_id = popup_id;
  p1_01_record_event(r, wh, 6);
  return PRISM_OK;
}

static int32_t p1_01_on_update_child_popup_frame(
    void *user_data,
    uint64_t wh,
    int32_t popup_id,
    double x,
    double y,
    double width,
    double height,
    int32_t visible) {
  (void)x;
  (void)y;
  (void)width;
  (void)height;
  p1_01_c11_rec_t *r = (p1_01_c11_rec_t *)user_data;
  r->update_popup_calls += 1;
  r->update_popup_id = popup_id;
  r->update_popup_visible = visible;
  p1_01_record_event(r, wh, 7);
  return PRISM_OK;
}

static int32_t p1_01_on_close_window(
    void *user_data,
    uint64_t wh,
    int32_t force) {
  p1_01_c11_rec_t *r = (p1_01_c11_rec_t *)user_data;
  r->close_window_calls += 1;
  r->close_window_force = force;
  p1_01_record_event(r, wh, 8);
  return PRISM_OK;
}

static void test_m01_1_run_once_first_frame_lifecycle_drain(void) {
  /* Part A: Frame 0 render_frame drains all 8 Run-Once requests strictly AFTER native slots, once only. */
  CHECK_EQ_I32(prism_bridge_probe_configure_external_app(14), PRISM_OK,
               "p1_01 c11 A: configure mode 14");
  mw_win_ctx_t wctx;
  mw_win_ctx_init(&wctx, 300);
  prism_window_callbacks_t wcb = {
      &wctx, mw_cb_measure_text, mw_cb_release_layout_text, mw_cb_on_frame_commit};
  uint64_t wh = PRISM_INVALID_WINDOW_HANDLE;
  CHECK_EQ_I32(
      prism_bridge_window_create_app_with_token(
          420.0, 260.0, 1.0, PRISM_PLATFORM_MACOS, 0x1234ULL, &wcb, &wh),
      PRISM_OK, "p1_01 c11 A: create window");

  p1_01_c11_rec_t rec;
  memset(&rec, 0, sizeof(rec));
  prism_window_native_slot_callbacks_t nscb = {&rec, p1_01_on_native_slot_update};
  prism_window_lifecycle_callbacks_t lcb;
  memset(&lcb, 0, sizeof(lcb));
  lcb.user_data = &rec;
  lcb.request_set_window_title = p1_01_on_set_title;
  lcb.request_set_window_appearance = p1_01_on_set_appearance;
  lcb.request_open_window_with_token = p1_01_on_open_window_with_token;
  lcb.request_raise_window = p1_01_on_raise_window;
  lcb.request_focus_native_slot = p1_01_on_focus_native_slot;
  lcb.request_open_child_popup = p1_01_on_open_child_popup;
  lcb.request_update_child_popup_frame = p1_01_on_update_child_popup_frame;
  lcb.request_close_window = p1_01_on_close_window;
  CHECK_EQ_I32(prism_bridge_window_set_native_slot_callbacks(wh, &nscb), PRISM_OK,
               "p1_01 c11 A: set native slot cb");
  CHECK_EQ_I32(prism_bridge_window_set_lifecycle_callbacks(wh, &lcb), PRISM_OK,
               "p1_01 c11 A: set lifecycle cb");
  /* Must NOT drain prematurely during create/attach/set_lifecycle_callbacks. */
  CHECK_EQ_I32(rec.total_life_calls, 0, "p1_01 c11 A: 0 lifecycle calls before frame 0");

  CHECK_EQ_I32(prism_bridge_window_render_frame(wh), PRISM_OK, "p1_01 c11 A: render frame 0");
  CHECK_EQ_I32(prism_bridge_window_ack_frame(wh, wctx.last_frame_seq), PRISM_OK, "p1_01 c11 A: ack frame 0");
  CHECK_EQ_I32(rec.total_life_calls, 8, "p1_01 c11 A: all 8 Run-Once lifecycle requests drained on frame 0");
  CHECK(rec.first_life_saw_slot_updates >= 1, "p1_01 c11 A: lifecycle drained AFTER native_slot update");
  CHECK_EQ_I32(rec.set_title_calls, 1, "p1_01 c11 A: SetWindowTitle == 1");
  CHECK_EQ_I32(rec.set_appearance_calls, 1, "p1_01 c11 A: SetWindowAppearance == 1");
  CHECK_EQ_I32(rec.set_appearance_tag, PRISM_WINDOW_APPEARANCE_DARK, "p1_01 c11 A: appearance == Dark");
  CHECK_EQ_I32(rec.open_window_calls, 1, "p1_01 c11 A: OpenWindow == 1");
  CHECK_EQ_I32(rec.open_window_kind, PRISM_APP_KIND_COUNTER, "p1_01 c11 A: OpenWindow app_kind");
  CHECK(rec.open_window_token == 0xDEAD1234BEEF5678ULL, "p1_01 c11 A: OpenWindow spawn_token");
  CHECK_EQ_I32(rec.raise_window_calls, 1, "p1_01 c11 A: RaiseWindow == 1");
  CHECK(rec.raised_target == wh, "p1_01 c11 A: RaiseWindow target == self handle");
  CHECK_EQ_I32(rec.focus_slot_calls, 1, "p1_01 c11 A: FocusNativeSlot == 1");
  CHECK_EQ_I32(rec.focused_slot_id, 1, "p1_01 c11 A: FocusNativeSlot id == 1");
  CHECK_EQ_I32(rec.open_popup_calls, 1, "p1_01 c11 A: OpenChildPopup == 1");
  CHECK_EQ_I32(rec.open_popup_id, 42, "p1_01 c11 A: OpenChildPopup id == 42");
  CHECK_EQ_I32(rec.update_popup_calls, 1, "p1_01 c11 A: UpdateChildPopupFrame == 1");
  CHECK_EQ_I32(rec.update_popup_id, 42, "p1_01 c11 A: UpdateChildPopupFrame id == 42");
  CHECK_EQ_I32(rec.update_popup_visible, 1, "p1_01 c11 A: UpdateChildPopupFrame visible == 1");
  CHECK_EQ_I32(rec.close_window_calls, 1, "p1_01 c11 A: CloseWindow == 1");
  CHECK_EQ_I32(rec.close_window_force, 1, "p1_01 c11 A: CloseWindow force == 1");
  CHECK_EQ_I32(rec.in_dispatch_ok, 8, "p1_01 c11 A: all 8 saw is_in_dispatch == 1");
  CHECK_EQ_I32(rec.reentrancy_ok, 8, "p1_01 c11 A: all 8 enforced PRISM_ERR_REENTRANCY");
  for (int i = 0; i < 8; i++) {
    CHECK_EQ_I32(rec.seq[i], i + 1, "p1_01 c11 A: strict FIFO order 1..8");
  }
  /* Frame 1 must not replay any drained requests. */
  CHECK_EQ_I32(prism_bridge_window_render_frame(wh), PRISM_OK, "p1_01 c11 A: render frame 1");
  CHECK_EQ_I32(prism_bridge_window_ack_frame(wh, wctx.last_frame_seq), PRISM_OK, "p1_01 c11 A: ack frame 1");
  CHECK_EQ_I32(rec.total_life_calls, 8, "p1_01 c11 A: zero duplicate replay on frame 1");
  CHECK_EQ_I32(prism_bridge_window_destroy(wh), PRISM_OK, "p1_01 c11 A: destroy");
  CHECK_EQ_I32((int32_t)prism_text_pool_deinit(&wctx.pool), 0, "p1_01 c11 A: pool clean");

  /* Part B: dispatch_event_only (Ok(None) path) before frame 0 drains all 8 exactly once. */
  mw_win_ctx_t wctx_b;
  mw_win_ctx_init(&wctx_b, 301);
  prism_window_callbacks_t wcb_b = {
      &wctx_b, mw_cb_measure_text, mw_cb_release_layout_text, mw_cb_on_frame_commit};
  uint64_t wh_b = PRISM_INVALID_WINDOW_HANDLE;
  CHECK_EQ_I32(
      prism_bridge_window_create_app_with_token(
          420.0, 260.0, 1.0, PRISM_PLATFORM_WINDOWS, 0x5678ULL, &wcb_b, &wh_b),
      PRISM_OK, "p1_01 c11 B: create window");
  p1_01_c11_rec_t rec_b;
  memset(&rec_b, 0, sizeof(rec_b));
  lcb.user_data = &rec_b;
  CHECK_EQ_I32(prism_bridge_window_set_lifecycle_callbacks(wh_b, &lcb), PRISM_OK,
               "p1_01 c11 B: set lifecycle cb");
  CHECK_EQ_I32(rec_b.total_life_calls, 0, "p1_01 c11 B: 0 calls before dispatch_event_only");
  prism_host_event_t ev_move = prism_event_pointer_move(0, 10.0, 10.0, 0);
  CHECK_EQ_I32(prism_bridge_window_dispatch_event_only(wh_b, &ev_move), PRISM_OK,
               "p1_01 c11 B: dispatch_event_only");
  CHECK_EQ_I32(rec_b.total_life_calls, 8, "p1_01 c11 B: Ok(None) drained all 8 requests");
  CHECK_EQ_I32(prism_bridge_window_render_frame(wh_b), PRISM_OK, "p1_01 c11 B: render after drain");
  CHECK_EQ_I32(prism_bridge_window_ack_frame(wh_b, wctx_b.last_frame_seq), PRISM_OK, "p1_01 c11 B: ack");
  CHECK_EQ_I32(rec_b.total_life_calls, 8, "p1_01 c11 B: zero duplicate replay after render");
  CHECK_EQ_I32(prism_bridge_window_destroy(wh_b), PRISM_OK, "p1_01 c11 B: destroy");
  CHECK_EQ_I32((int32_t)prism_text_pool_deinit(&wctx_b.pool), 0, "p1_01 c11 B: pool clean");

  /* Part C: dispatch_event before frame 0 (mode 15: 6 cross-platform requests, force=false). */
  CHECK_EQ_I32(prism_bridge_probe_configure_external_app(15), PRISM_OK,
               "p1_01 c11 C: configure mode 15");
  mw_win_ctx_t wctx_c;
  mw_win_ctx_init(&wctx_c, 302);
  prism_window_callbacks_t wcb_c = {
      &wctx_c, mw_cb_measure_text, mw_cb_release_layout_text, mw_cb_on_frame_commit};
  uint64_t wh_c = PRISM_INVALID_WINDOW_HANDLE;
  CHECK_EQ_I32(
      prism_bridge_window_create_app_with_token(
          420.0, 260.0, 1.0, PRISM_PLATFORM_WINDOWS, 0x9ABCULL, &wcb_c, &wh_c),
      PRISM_OK, "p1_01 c11 C: create window");
  p1_01_c11_rec_t rec_c;
  memset(&rec_c, 0, sizeof(rec_c));
  nscb.user_data = &rec_c;
  lcb.user_data = &rec_c;
  CHECK_EQ_I32(prism_bridge_window_set_native_slot_callbacks(wh_c, &nscb), PRISM_OK,
               "p1_01 c11 C: set native slot cb");
  CHECK_EQ_I32(prism_bridge_window_set_lifecycle_callbacks(wh_c, &lcb), PRISM_OK,
               "p1_01 c11 C: set lifecycle cb");
  CHECK_EQ_I32(rec_c.total_life_calls, 0, "p1_01 c11 C: 0 calls before dispatch_event");
  CHECK_EQ_I32(prism_bridge_window_dispatch_event(wh_c, &ev_move), PRISM_OK,
               "p1_01 c11 C: dispatch_event");
  CHECK_EQ_I32(prism_bridge_window_ack_frame(wh_c, wctx_c.last_frame_seq), PRISM_OK, "p1_01 c11 C: ack");
  CHECK_EQ_I32(rec_c.total_life_calls, 6, "p1_01 c11 C: all 6 requests drained");
  CHECK(rec_c.first_life_saw_slot_updates >= 1, "p1_01 c11 C: drained AFTER native_slot update");
  CHECK_EQ_I32(rec_c.close_window_calls, 1, "p1_01 c11 C: CloseWindow == 1");
  CHECK_EQ_I32(rec_c.close_window_force, 0, "p1_01 c11 C: CloseWindow force == 0");
  CHECK_EQ_I32(prism_bridge_window_destroy(wh_c), PRISM_OK, "p1_01 c11 C: destroy");
  CHECK_EQ_I32((int32_t)prism_text_pool_deinit(&wctx_c.pool), 0, "p1_01 c11 C: pool clean");

  CHECK_EQ_I32(prism_bridge_probe_configure_external_app(0), PRISM_OK, "p1_01 c11: reset mode 0");
  CHECK_EQ_I32(prism_bridge_runtime_is_clean(), 1, "p1_01 c11: runtime strictly clean");
  printf("  [ok] m01_1_run_once_first_frame_lifecycle_drain (render_frame=8/8 dispatch_only=8/8 dispatch_event=6/6 fifo=OK reentrancy=OK)\n");
}

static void test_m03_1_c11_editor_multiwindow_160_rounds_rss_steady_state(void) {
  CHECK_EQ_I32(prism_bridge_window_router_init(), PRISM_OK, "m03_1 c11 rss: router init");
  CHECK_EQ_I32(prism_bridge_probe_configure_external_app(6), PRISM_OK,
               "m03_1 c11 rss: configure editor_reactivity_clipboard_probe_root (mode 6)");

  const int32_t warmup_rounds = 20;
  const int32_t segment_count = 4;
  const int32_t rounds_per_segment = 40;
  const int32_t total_measured_rounds = segment_count * rounds_per_segment;
  const int32_t total_rounds = warmup_rounds + total_measured_rounds;

  const uint16_t u16_x[1] = {'x'};
  const uint16_t u16_ni[2] = {'n', 'i'};
  const uint16_t u16_commit[1] = {'X'};
  const uint16_t u16_draft[2] = {'z', 'z'};
  const uint16_t u16_z[1] = {'z'};
  const uint16_t u16_Z[1] = {'Z'};

  uint64_t rss_seg[5];
  memset(rss_seg, 0, sizeof(rss_seg));
  int64_t total_shaped_alloc = 0;
  int64_t total_shaped_release = 0;

  for (int32_t r = 0; r < total_rounds; r++) {
    int32_t use_windows = (r % 2 == 1);
    int32_t platform = use_windows ? PRISM_PLATFORM_WINDOWS : PRISM_PLATFORM_MACOS;
    int32_t primary_mod = use_windows ? PRISM_MODIFIER_CTRL : PRISM_MODIFIER_META;

    mw_win_ctx_t wctx;
    mw_win_ctx_init(&wctx, 1);
    prism_window_callbacks_t wcb = mw_make_callbacks(&wctx);
    uint64_t wh = PRISM_INVALID_WINDOW_HANDLE;
    CHECK_EQ_I32(
        prism_bridge_window_create_app_with_platform(480.0, 220.0, 1.0, platform, &wcb, &wh),
        PRISM_OK,
        "m03_1 c11 rss: create app window");
    wctx.expected_handle = wh;
    CHECK_EQ_I32(prism_bridge_window_active_count(), 1, "m03_1 c11 rss: 1 active window");

    prism_window_interaction_callbacks_t icbs = mw_make_interaction_callbacks(&wctx);
    CHECK_EQ_I32(prism_bridge_window_set_interaction_callbacks(wh, &icbs), PRISM_OK,
                 "m03_1 c11 rss: set interaction cbs");

    test_a11y_ctx_t actx;
    test_a11y_ctx_init(&actx);
    actx.expected_handle = wh;
    prism_window_a11y_callbacks_t acbs = {&actx, test_cb_on_a11y_update};
    CHECK_EQ_I32(prism_bridge_window_set_a11y_callbacks(wh, &acbs), PRISM_OK,
                 "m03_1 c11 rss: set a11y cbs");

    test_menu_ctx_t mctx;
    test_menu_ctx_init(&mctx, wh);
    prism_window_shell_callbacks_t scbs = {&mctx, test_on_menu_update};
    CHECK_EQ_I32(prism_bridge_window_set_shell_callbacks(wh, &scbs), PRISM_OK,
                 "m03_1 c11 rss: set shell cbs");

    /* Frame 0 */
    CHECK_EQ_I32(prism_bridge_window_render_frame(wh), PRISM_OK, "m03_1 c11 rss: render frame 0");
    CHECK_EQ_I32(mw_commit_and_ack(wh, &wctx, NULL), PRISM_OK, "m03_1 c11 rss: ack frame 0");
    CHECK(mw_find_drawn_id_by_ascii(&wctx, "ED_STATE C=init D=init CH=0 IN=0 SUB=0 BLK=0") > 0,
          "m03_1 c11 rss: initial editor state drawn");

    /* Text input + IME commit + IME cancel + Undo/Redo + Enter + programmatic bind_value */
    prism_host_event_t ev;
    ev = prism_event_key(PRISM_KEY_KIND_DOWN, PRISM_KEY_CODE_CHAR, 'x', 0, u16_x, 1);
    CHECK_EQ_I32(mw_send_and_ack(wh, &wctx, &ev), PRISM_OK, "m03_1 c11 rss: type x");

    ev = prism_event_ime_set_marked_text(u16_ni, 2, 2, 0, PRISM_IME_NO_REPLACEMENT, 0);
    CHECK_EQ_I32(mw_send_and_ack(wh, &wctx, &ev), PRISM_OK, "m03_1 c11 rss: IME setMarkedText");
    ev = prism_event_ime_insert_text(u16_commit, 1, PRISM_IME_NO_REPLACEMENT, 0);
    CHECK_EQ_I32(mw_send_and_ack(wh, &wctx, &ev), PRISM_OK, "m03_1 c11 rss: IME insertText");

    ev = prism_event_ime_set_marked_text(u16_draft, 2, 2, 0, PRISM_IME_NO_REPLACEMENT, 0);
    CHECK_EQ_I32(mw_send_and_ack(wh, &wctx, &ev), PRISM_OK, "m03_1 c11 rss: IME draft");
    ev = prism_event_ime_cancel_composition();
    CHECK_EQ_I32(mw_send_and_ack(wh, &wctx, &ev), PRISM_OK, "m03_1 c11 rss: IME cancel");

    ev = prism_event_key(PRISM_KEY_KIND_DOWN, PRISM_KEY_CODE_CHAR, 'z', primary_mod, u16_z, 1);
    CHECK_EQ_I32(mw_send_and_ack(wh, &wctx, &ev), PRISM_OK, "m03_1 c11 rss: undo");
    ev = prism_event_key(PRISM_KEY_KIND_DOWN, PRISM_KEY_CODE_CHAR, 'z',
                         primary_mod | PRISM_MODIFIER_SHIFT, u16_Z, 1);
    CHECK_EQ_I32(mw_send_and_ack(wh, &wctx, &ev), PRISM_OK, "m03_1 c11 rss: redo");

    ev = prism_event_key(PRISM_KEY_KIND_DOWN, PRISM_KEY_CODE_ENTER, 0, 0, NULL, 0);
    CHECK_EQ_I32(mw_send_and_ack(wh, &wctx, &ev), PRISM_OK, "m03_1 c11 rss: submit enter");

    ev = prism_event_menu_command(940, PRISM_MENU_COMMAND_SOURCE_PROGRAMMATIC);
    CHECK_EQ_I32(mw_send_and_ack(wh, &wctx, &ev), PRISM_OK, "m03_1 c11 rss: bind_value sync");
    CHECK(mw_find_drawn_id_by_ascii(&wctx, "ED_STATE C=prog D=prog CH=4 IN=7 SUB=1 BLK=0") > 0,
          "m03_1 c11 rss: post-interaction editor state verified");

    /* Direct window destroy & strict cleanliness checks */
    CHECK_EQ_I32(prism_bridge_window_destroy(wh), PRISM_OK, "m03_1 c11 rss: destroy window");
    CHECK_EQ_I32(mw_apply_teardown_staged(&wctx), PRISM_OK, "m03_1 c11 rss: teardown staged");

    prism_session_diagnostics_t diag;
    CHECK_EQ_I32(prism_bridge_window_get_diagnostics(wh, &diag), PRISM_OK,
                 "m03_1 c11 rss: window diagnostics");
    CHECK_EQ_I32(diag.is_window_strictly_clean, 1, "m03_1 c11 rss: window strictly clean");
    CHECK_EQ_I32(prism_bridge_window_active_count(), 0, "m03_1 c11 rss: active windows == 0");
    CHECK_EQ_I32(prism_bridge_runtime_is_clean(), 1, "m03_1 c11 rss: runtime strictly clean");
    CHECK_EQ_I32((int32_t)wctx.pool.active_count, 0, "m03_1 c11 rss: text pool active == 0");
    CHECK_EQ_I32(wctx.pool.violation_count, 0, "m03_1 c11 rss: text pool violations == 0");
    CHECK_EQ_I32(wctx.native_objects_live, 0, "m03_1 c11 rss: native objects live == 0");
    CHECK_EQ_I32(prism_a11y_tree_live_count(&actx.tree), 0, "m03_1 c11 rss: a11y live == 0");
    CHECK_EQ_I32(prism_menu_tree_live_count(&mctx.tree), 0, "m03_1 c11 rss: menu live == 0");
    CHECK_EQ_I32(wctx.decode_errors + actx.apply_errors + mctx.apply_errors, 0,
                 "m03_1 c11 rss: zero decode/apply errors");

    total_shaped_alloc += (int64_t)wctx.pool.alloc_count;
    total_shaped_release += (int64_t)wctx.pool.physical_release_count;

    test_menu_ctx_deinit(&mctx);
    test_a11y_ctx_deinit(&actx);
    mw_win_ctx_deinit(&wctx);

    int32_t done = r + 1;
    if (done == warmup_rounds) {
      rss_seg[0] = c11_sample_process_rss_bytes();
    } else if (done > warmup_rounds && ((done - warmup_rounds) % rounds_per_segment) == 0) {
      int32_t seg_idx = (done - warmup_rounds) / rounds_per_segment;
      if (seg_idx >= 1 && seg_idx <= segment_count) {
        rss_seg[seg_idx] = c11_sample_process_rss_bytes();
      }
    }
  }

  CHECK_EQ_I32(prism_bridge_probe_configure_external_app(0), PRISM_OK,
               "m03_1 c11 rss: reset external app mode 0");
  CHECK_EQ_I32(prism_bridge_window_active_count(), 0, "m03_1 c11 rss: final active_windows == 0");
  CHECK_EQ_I32(prism_bridge_runtime_is_clean(), 1, "m03_1 c11 rss: final runtime_clean == 1");
  CHECK(total_shaped_alloc > 0 && total_shaped_alloc == total_shaped_release,
        "m03_1 c11 rss: shaped alloc == release");

  for (int i = 0; i <= segment_count; i++) {
    CHECK(rss_seg[i] > 0ULL, "m03_1 c11 rss: OS RSS sample must be > 0");
  }
  double seg_delta_mib[4];
  for (int i = 0; i < segment_count; i++) {
    seg_delta_mib[i] = ((double)rss_seg[i + 1] - (double)rss_seg[i]) / (1024.0 * 1024.0);
  }
  double total_delta_mib = ((double)rss_seg[4] - (double)rss_seg[0]) / (1024.0 * 1024.0);
  int monotonic_ramp_4 =
      (seg_delta_mib[0] > 1.5 && seg_delta_mib[1] > 1.5 &&
       seg_delta_mib[2] > 1.5 && seg_delta_mib[3] > 1.5);
  if (!(total_delta_mib < 8.0) || monotonic_ramp_4) {
    fprintf(stderr,
            "  [rss-fail] m03_1_c11_editor rss_mib=[base:%.2f,s1:%.2f,s2:%.2f,s3:%.2f,s4:%.2f] seg_delta_mib=[%.2f,%.2f,%.2f,%.2f] total_delta_mib=%.2f monotonic_ramp_4=%d\n",
            (double)rss_seg[0] / (1024.0 * 1024.0),
            (double)rss_seg[1] / (1024.0 * 1024.0),
            (double)rss_seg[2] / (1024.0 * 1024.0),
            (double)rss_seg[3] / (1024.0 * 1024.0),
            (double)rss_seg[4] / (1024.0 * 1024.0),
            seg_delta_mib[0],
            seg_delta_mib[1],
            seg_delta_mib[2],
            seg_delta_mib[3],
            total_delta_mib,
            monotonic_ramp_4);
  }
  CHECK(total_delta_mib < 8.0, "m03_1 c11 rss: 4-segment total RSS delta < 8.0 MiB");
  CHECK(!monotonic_ramp_4,
        "m03_1 c11 rss: must not ramp monotonically > 1.5 MiB across all 4 segments");

  printf("EDITOR_RSS_STEADY_STATE_C11_PASS warmup=%d segments=%dx%d total_rounds=%d shaped=%lld/%lld rss_mib=[base:%.2f,s1:%.2f,s2:%.2f,s3:%.2f,s4:%.2f] seg_delta_mib=[%.2f,%.2f,%.2f,%.2f] total_delta_mib=%.2f monotonic_ramp_4=%d active_windows=0 runtime_clean=1\n",
         warmup_rounds,
         segment_count,
         rounds_per_segment,
         total_measured_rounds,
         (long long)total_shaped_alloc,
         (long long)total_shaped_release,
         (double)rss_seg[0] / (1024.0 * 1024.0),
         (double)rss_seg[1] / (1024.0 * 1024.0),
         (double)rss_seg[2] / (1024.0 * 1024.0),
         (double)rss_seg[3] / (1024.0 * 1024.0),
         (double)rss_seg[4] / (1024.0 * 1024.0),
         seg_delta_mib[0],
         seg_delta_mib[1],
         seg_delta_mib[2],
         seg_delta_mib[3],
         total_delta_mib,
         monotonic_ramp_4);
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
  test_wire_surface_lost_and_probe_step_codec();
  test_multiwindow_concurrent_isolation_and_aba_stale_handles();
  test_four_party_text_pool_unit_and_async_gpu_lifecycle();
  test_goal3_shared_text_aba_and_user_tag_zero_remeasure();
  test_goal3_frame_rejection_click_resync_and_surface_lost_both_paths();
  test_goal3_async_gpu_in_flight_early_window_close_deferred_release();
  test_window_utf16_probe_and_unregistered_callback_drop();
  test_extended_wire_host_events_tags_12_to_22();
  test_interaction_vtable_and_query_boundaries();
  test_workspace_deterministic_replay_parity();
  test_workspace_full_interaction_ime_4k_blink_and_zero_leak();
  test_a11y_wire_codec_and_adversarial_packets();
  test_a11y_counter_roundtrip_and_reentrancy_guard();
  test_a11y_workspace_100k_modal_isolation_and_all_5_actions();
  test_a11y_multiwindow_isolation_and_full_reset();
  test_shell_wire_codecs_and_adversarial_packets();
  test_shell_workspace_menu_reactive_modal_rebuild_and_reentrancy();
  test_shell_workspace_rounded_scroll_drop_dock_and_unicode_paths();
  test_shell_multiwindow_isolation_and_stale_handles();
  test_custom_app_root_entry_and_boundaries();
  test_locus_all_17_ops_lossless_wire_roundtrip();
  test_image_pool_rgba8_lifecycle_and_boundaries();
  test_first_frame_platform_abi_and_probe();
  test_dispatch_event_only_100_mouse_move_coalescing_and_close();
  test_wire_overflow_and_negative_bounds();
  test_text_pool_apply_commit_stage_failure_no_rasterize();
  test_menu_tree_oom_strong_exception_safety();
  test_image_wire_prmi_decoder_and_adversarial();
  test_image_pool_upsert_atomic_and_register_dedup();
  test_image_prmi_roundtrip_order_scope_unmount_and_vsync_close();
  test_m02_1_external_root_and_initial_window_config();
  test_m02_1_clock_timers_and_last_key_handled_bridge();
  test_m01_external_focus_changed_wire_and_editor_blur();
  test_m01_dual_plane_overlay_state_machine_hit_test_and_200_round_stress();
  test_m02_wake_registry_multithread_and_drain();
  test_m02_close_requested_and_lifecycle_vtable();
  test_m02_child_popup_dismiss_requested_wire_and_callback();
  test_m03_2_f04_system_appearance_wire_and_v1_v2_lifecycle_compat();
  test_m03_1_f03_multiwindow_custom_kind_and_appearance_passthrough();
  test_m01_lifecycle_v1_v2_v3_compat_spawn_token_and_raise_window();
  test_m02_bridge_is_in_dispatch_depth_and_error_paths();
  test_m03_prms_decoder_and_slot_tree_transactional();
  test_m03_native_slot_roundtrip_reentrancy_and_200_round_stress();
  test_m04_a11y_identifier_prma_roundtrip_unicode_and_adversarial();
  test_m01_1_run_once_first_frame_lifecycle_drain();
  test_m02_c11_endurance_200_rounds_and_rss_steady_state();
  test_m03_1_c11_editor_multiwindow_160_rounds_rss_steady_state();

  prism_bridge_rc_stats_t rc = prism_bridge_get_rc_stats();
  prism_window_router_stats_t rstats = prism_bridge_window_get_router_stats();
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
  if (prism_bridge_window_active_count() != 0) {
    fprintf(stderr, "FAIL: active_window_count=%d expected 0\n", prism_bridge_window_active_count());
    g_failures += 1;
  }
  if (prism_bridge_runtime_is_clean() != 1) {
    fprintf(stderr, "FAIL: runtime_is_clean=%d expected 1\n", prism_bridge_runtime_is_clean());
    g_failures += 1;
  }
  if (rstats.registered_windows != 0) {
    fprintf(stderr, "FAIL: router registered_windows=%lld expected 0\n", (long long)rstats.registered_windows);
    g_failures += 1;
  }

  if (g_failures != 0) {
    fprintf(stderr, "C11_ROUNDTRIP_FAILED failures=%d\n", g_failures);
    return 1;
  }
  printf("C11_ROUNDTRIP_PASS tests=55 moonbit_init=%lld bytes_rc=%lld/%lld active_sessions=0 active_windows=0 runtime_clean=1 a11y_live=0 menu_live=0 text_live=0 image_live=0 slot_live=0\n",
         (long long)rc.moonbit_init_calls,
         (long long)rc.bytes_alloc_count,
         (long long)rc.bytes_decref_count);
  return 0;
}
