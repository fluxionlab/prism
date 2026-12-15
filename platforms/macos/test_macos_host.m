#import <math.h>
#import <stdint.h>
#import <stdio.h>
#import <stdlib.h>
#import <string.h>

#import "prism_macos_host.h"
#import "prism_macos_text.h"
#import "prism_spine_bridge.h"
#import "prism_wire.h"

static int g_failures = 0;
static int g_tests_run = 0;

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

/* ---- Pixel inspection helpers ---- */

static void sample_pixel(
    const uint8_t *rgba,
    int32_t width,
    int32_t height,
    int32_t x,
    int32_t y,
    uint8_t out[4]) {
  if (x < 0 || y < 0 || x >= width || y >= height) {
    memset(out, 0, 4);
    return;
  }
  size_t idx = ((size_t)y * (size_t)width + (size_t)x) * 4U;
  memcpy(out, rgba + idx, 4);
}

static int color_near(const uint8_t px[4], uint8_t r, uint8_t g, uint8_t b, int tol) {
  int dr = abs((int)px[0] - (int)r);
  int dg = abs((int)px[1] - (int)g);
  int db = abs((int)px[2] - (int)b);
  return dr <= tol && dg <= tol && db <= tol && px[3] >= 250;
}

static int32_t count_non_bg_pixels(
    const uint8_t *rgba,
    int32_t width,
    int32_t height,
    int32_t x0,
    int32_t y0,
    int32_t x1,
    int32_t y1,
    uint8_t bg_r,
    uint8_t bg_g,
    uint8_t bg_b) {
  if (x0 < 0) x0 = 0;
  if (y0 < 0) y0 = 0;
  if (x1 > width) x1 = width;
  if (y1 > height) y1 = height;
  int32_t count = 0;
  for (int32_t y = y0; y < y1; y++) {
    for (int32_t x = x0; x < x1; x++) {
      size_t idx = ((size_t)y * (size_t)width + (size_t)x) * 4U;
      if (rgba[idx + 0] != bg_r || rgba[idx + 1] != bg_g ||
          rgba[idx + 2] != bg_b || rgba[idx + 3] != 255) {
        count += 1;
      }
    }
  }
  return count;
}

static int32_t count_dark_pixels(
    const uint8_t *rgba,
    int32_t width,
    int32_t height,
    int32_t x0,
    int32_t y0,
    int32_t x1,
    int32_t y1) {
  if (x0 < 0) x0 = 0;
  if (y0 < 0) y0 = 0;
  if (x1 > width) x1 = width;
  if (y1 > height) y1 = height;
  int32_t count = 0;
  for (int32_t y = y0; y < y1; y++) {
    for (int32_t x = x0; x < x1; x++) {
      size_t idx = ((size_t)y * (size_t)width + (size_t)x) * 4U;
      if (rgba[idx + 0] < 160 && rgba[idx + 1] < 160 && rgba[idx + 2] < 160) {
        count += 1;
      }
    }
  }
  return count;
}

static int32_t count_bright_white_pixels(
    const uint8_t *rgba,
    int32_t width,
    int32_t height,
    int32_t x0,
    int32_t y0,
    int32_t x1,
    int32_t y1) {
  if (x0 < 0) x0 = 0;
  if (y0 < 0) y0 = 0;
  if (x1 > width) x1 = width;
  if (y1 > height) y1 = height;
  int32_t count = 0;
  for (int32_t y = y0; y < y1; y++) {
    for (int32_t x = x0; x < x1; x++) {
      size_t idx = ((size_t)y * (size_t)width + (size_t)x) * 4U;
      if (rgba[idx + 0] > 210 && rgba[idx + 1] > 210 && rgba[idx + 2] > 210) {
        count += 1;
      }
    }
  }
  return count;
}

static int32_t count_differing_pixels(
    const uint8_t *a,
    const uint8_t *b,
    int32_t width,
    int32_t height,
    int32_t x0,
    int32_t y0,
    int32_t x1,
    int32_t y1) {
  if (x0 < 0) x0 = 0;
  if (y0 < 0) y0 = 0;
  if (x1 > width) x1 = width;
  if (y1 > height) y1 = height;
  int32_t diff = 0;
  for (int32_t y = y0; y < y1; y++) {
    for (int32_t x = x0; x < x1; x++) {
      size_t idx = ((size_t)y * (size_t)width + (size_t)x) * 4U;
      if (memcmp(a + idx, b + idx, 4) != 0) {
        diff += 1;
      }
    }
  }
  return diff;
}

static void write_u32_le(uint8_t *p, uint32_t v) {
  p[0] = (uint8_t)(v & 0xFFU);
  p[1] = (uint8_t)((v >> 8) & 0xFFU);
  p[2] = (uint8_t)((v >> 16) & 0xFFU);
  p[3] = (uint8_t)((v >> 24) & 0xFFU);
}

static void write_i32_le(uint8_t *p, int32_t v) {
  uint32_t u;
  memcpy(&u, &v, sizeof(u));
  write_u32_le(p, u);
}

static void write_f64_le(uint8_t *p, double v) {
  uint64_t bits;
  memcpy(&bits, &v, sizeof(bits));
  write_u32_le(p, (uint32_t)(bits & 0xFFFFFFFFULL));
  write_u32_le(p + 4, (uint32_t)(bits >> 32));
}

/* ---- Test 1 & 2: Full counter_app_root pixel & lifecycle sequence (AUTO Metal + CG fallback) ---- */

static void test_counter_app_full_pixel_sequence(
    prism_macos_backend_t requested_backend,
    const char *label) {
  g_tests_run += 1;

  prism_macos_host_config_t cfg = prism_macos_host_default_config(PRISM_APP_KIND_COUNTER);
  cfg.logical_width = 400.0;
  cfg.logical_height = 300.0;
  cfg.scale_factor = 1.0;
  cfg.requested_backend = requested_backend;

  prism_macos_host_t *host = prism_macos_host_create(&cfg);
  CHECK(host != NULL, "prism_macos_host_create succeeded");

  int32_t pw = 0;
  int32_t ph = 0;
  prism_macos_host_get_physical_size(host, &pw, &ph);
  CHECK_EQ_I32(pw, 400, "physical width == 400");
  CHECK_EQ_I32(ph, 300, "physical height == 300");

  prism_macos_host_stats_t st = prism_macos_host_get_stats(host);
  CHECK_EQ_I32(st.nswindow_created, 1, "real NSWindow created");
  CHECK_EQ_I32(st.nswindow_released_when_closed, 0, "R-02 ARC safety: releasedWhenClosed == NO");
  CHECK_EQ_I32(st.nsview_is_flipped, 1, "PrismHostView isFlipped == YES");
  CHECK_EQ_I32(st.current_cursor_kind, PRISM_CURSOR_ARROW, "initial cursor Arrow");
  CHECK_EQ_I32(st.nscursor_matches_kind, 1, "initial NSCursor matches Arrow");
  if (requested_backend == PRISM_MACOS_BACKEND_CG) {
    CHECK_EQ_I32((int32_t)st.active_backend, (int32_t)PRISM_MACOS_BACKEND_CG, "forced CG fallback active");
  }

  size_t fb_bytes = (size_t)pw * (size_t)ph * 4U;
  uint8_t *fb0 = (uint8_t *)malloc(fb_bytes);
  uint8_t *fb1 = (uint8_t *)malloc(fb_bytes);
  uint8_t *fb2 = (uint8_t *)malloc(fb_bytes);
  CHECK(fb0 != NULL && fb1 != NULL && fb2 != NULL, "allocated readback buffers");

  /* 1. Initial frame: real CoreText glyphs + rounded buttons + pure white far background */
  CHECK_EQ_I32(prism_macos_host_render_frame(host), PRISM_OK, "frame 0 render ok");
  CHECK_EQ_I32(prism_macos_host_read_pixels(host, fb0, fb_bytes), PRISM_OK, "read frame 0 pixels");

  st = prism_macos_host_get_stats(host);
  CHECK_EQ_I32(st.decode_errors, 0, "frame 0 decode_errors == 0");
  CHECK_EQ_I32(st.raster_errors, 0, "frame 0 raster_errors == 0");
  CHECK_EQ_I32(st.backing_draw_count, 1, "frame 0 backing_draw_count == 1");
  CHECK(st.ct_measure_calls >= 3, "frame 0 invoked real CoreText measure >= 3 times");
  CHECK(st.ct_live_count >= 3, "frame 0 has >= 3 live CoreText objects");
  CHECK(st.ct_draw_calls >= 3, "frame 0 drew >= 3 CoreText text runs");
  if (st.active_backend == PRISM_MACOS_BACKEND_METAL) {
    CHECK_EQ_I32(st.metal_upload_frames, 1, "Metal uploaded frame 0");
  }

  /* Verify "Count: 0" text box (16..180, 16..44) contains real dark glyph pixels */
  int32_t label_dark_0 = count_dark_pixels(fb0, pw, ph, 16, 16, 180, 44);
  CHECK(label_dark_0 >= 40, "first frame label contains real CoreText glyph pixels");

  /* Verify Increment button (16..176, 56..96): blue normal fill (#2563EB) + white text glyphs */
  uint8_t btn_px[4];
  sample_pixel(fb0, pw, ph, 24, 64, btn_px);
  CHECK(color_near(btn_px, 37, 99, 235, 3), "Increment button normal fill matches #2563EB");
  int32_t btn_glyphs_0 = count_bright_white_pixels(fb0, pw, ph, 36, 62, 156, 90);
  CHECK(btn_glyphs_0 >= 40, "Increment button contains white CoreText glyph pixels");

  /* Verify far background (240..395, 180..295) is 100% pure white */
  CHECK_EQ_I32(
      count_non_bg_pixels(fb0, pw, ph, 240, 180, 395, 295, 255, 255, 255),
      0,
      "far background is pure white");

  /* 2. Hover onto Increment button (96, 76) via genuine AppKit NSEvent -> Enter highlight + PointingHand + 0 layout + 0 CoreText remeasure */
  int32_t ct_measures_before_hover = st.ct_measure_calls;
  CHECK_EQ_I32(prism_macos_host_send_ns_mouse_move(host, 96.0, 76.0, 0), PRISM_OK, "NS mouseMoved hover ok");
  CHECK_EQ_I32(prism_macos_host_read_pixels(host, fb1, fb_bytes), PRISM_OK, "read hover pixels");

  st = prism_macos_host_get_stats(host);
  prism_frame_stats_t fstats;
  CHECK_EQ_I32(prism_macos_host_get_frame_stats(host, &fstats), PRISM_OK, "hover frame stats ok");
  CHECK_EQ_I32(st.current_cursor_kind, PRISM_CURSOR_POINTING_HAND, "hover cursor PointingHand");
  CHECK_EQ_I32(st.nscursor_matches_kind, 1, "NSCursor matches pointingHandCursor");
  CHECK_EQ_I32(fstats.layout_patches, 0, "hover caused 0 layout patches");
  CHECK_EQ_I32(fstats.text_measure_calls, 0, "hover caused 0 layout text_measure_calls");
  CHECK_EQ_I32(st.ct_measure_calls, ct_measures_before_hover, "hover caused 0 CoreText remeasures");
  CHECK(st.ns_mouse_events_handled >= 1, "AppKit PrismHostView handled mouseMoved");

  sample_pixel(fb1, pw, ph, 24, 64, btn_px);
  CHECK(color_near(btn_px, 59, 130, 246, 3), "Increment button hover fill matches #3B82F6");
  CHECK_EQ_I32(
      count_differing_pixels(fb0, fb1, pw, ph, 16, 16, 180, 44),
      0,
      "hover left label pixels untouched");
  CHECK_EQ_I32(
      count_differing_pixels(fb0, fb1, pw, ph, 240, 180, 395, 295),
      0,
      "hover left far background untouched");
  if (st.active_backend == PRISM_MACOS_BACKEND_METAL) {
    CHECK(st.last_metal_upload_pixels > 0 && st.last_metal_upload_pixels < (int64_t)(pw * ph / 2),
          "Metal hover upload strictly local (< half viewport)");
  }

  /* 3. Leave viewport via genuine AppKit NSEventTypeMouseExited -> Arrow cursor + pixels restored */
  CHECK_EQ_I32(prism_macos_host_send_ns_mouse_exit(host), PRISM_OK, "NS mouseExited ok");
  CHECK_EQ_I32(prism_macos_host_read_pixels(host, fb1, fb_bytes), PRISM_OK, "read post-exit pixels");

  st = prism_macos_host_get_stats(host);
  CHECK_EQ_I32(prism_macos_host_get_frame_stats(host, &fstats), PRISM_OK, "exit frame stats ok");
  CHECK_EQ_I32(st.current_cursor_kind, PRISM_CURSOR_ARROW, "exit restored Arrow cursor");
  CHECK_EQ_I32(st.nscursor_matches_kind, 1, "NSCursor matches arrowCursor");
  CHECK_EQ_I32(fstats.layout_patches, 0, "exit caused 0 layout patches");
  CHECK_EQ_I32(st.ct_measure_calls, ct_measures_before_hover, "exit caused 0 CoreText remeasures");
  CHECK(memcmp(fb0, fb1, fb_bytes) == 0, "exit restored framebuffer byte-for-byte to frame 0");

  /* 4. Click Increment button via genuine AppKit NSEvent move -> down -> up */
  CHECK_EQ_I32(prism_macos_host_send_ns_mouse_move(host, 96.0, 76.0, 0), PRISM_OK, "pre-click move ok");
  CHECK_EQ_I32(
      prism_macos_host_send_ns_mouse_down(host, 96.0, 76.0, PRISM_MOUSE_BUTTON_LEFT, 1, 0),
      PRISM_OK,
      "NS mouseDown ok");
  CHECK_EQ_I32(prism_macos_host_read_pixels(host, fb1, fb_bytes), PRISM_OK, "read pressed pixels");
  sample_pixel(fb1, pw, ph, 24, 64, btn_px);
  CHECK(color_near(btn_px, 29, 78, 216, 3), "Increment button pressed fill matches #1D4ED8");

  CHECK_EQ_I32(
      prism_macos_host_send_ns_mouse_up(host, 96.0, 76.0, PRISM_MOUSE_BUTTON_LEFT, 1, 0),
      PRISM_OK,
      "NS mouseUp ok");
  CHECK_EQ_I32(prism_macos_host_read_pixels(host, fb1, fb_bytes), PRISM_OK, "read clicked pixels");

  st = prism_macos_host_get_stats(host);
  CHECK(st.ct_release_count >= 1, "click physically CFReleased superseded 'Count: 0' CTFrame");
  int32_t label_diff = count_differing_pixels(fb0, fb1, pw, ph, 16, 16, 180, 44);
  int32_t label_dark_1 = count_dark_pixels(fb1, pw, ph, 16, 16, 180, 44);
  CHECK(label_diff > 10, "click updated label pixels ('Count: 0' -> 'Count: 1')");
  CHECK(label_dark_1 >= 40, "updated 'Count: 1' label has non-empty glyph pixels");
  /* Untouched Theme button (16..176, 108..144) and far background must be byte-for-byte unchanged */
  CHECK_EQ_I32(
      count_differing_pixels(fb0, fb1, pw, ph, 16, 108, 176, 144),
      0,
      "click left Theme button untouched (strict local damage repaint)");
  CHECK_EQ_I32(
      count_differing_pixels(fb0, fb1, pw, ph, 240, 180, 395, 295),
      0,
      "click left far background byte-for-byte unchanged");

  /* 5. Move away to clear hover, then visual-only button color update -> 0 layout, 0 CoreText remeasure */
  CHECK_EQ_I32(prism_macos_host_send_ns_mouse_move(host, 340.0, 240.0, 0), PRISM_OK, "move away ok");
  CHECK_EQ_I32(prism_macos_host_read_pixels(host, fb1, fb_bytes), PRISM_OK, "read pre-visual pixels");
  st = prism_macos_host_get_stats(host);
  CHECK_EQ_I32(st.current_cursor_kind, PRISM_CURSOR_ARROW, "move away restored Arrow cursor");
  int32_t ct_measures_before_vis = st.ct_measure_calls;

  prism_host_event_t ev_vis = prism_event_visual_only_update();
  CHECK_EQ_I32(prism_macos_host_dispatch_event(host, &ev_vis), PRISM_OK, "visual-only update ok");
  CHECK_EQ_I32(prism_macos_host_read_pixels(host, fb2, fb_bytes), PRISM_OK, "read post-visual pixels");

  st = prism_macos_host_get_stats(host);
  CHECK_EQ_I32(prism_macos_host_get_frame_stats(host, &fstats), PRISM_OK, "visual frame stats ok");
  CHECK_EQ_I32(fstats.layout_patches, 0, "visual-only update 0 layout patches");
  CHECK_EQ_I32(fstats.text_measure_calls, 0, "visual-only update 0 layout text_measure_calls");
  CHECK_EQ_I32(st.ct_measure_calls, ct_measures_before_vis, "visual-only update 0 CoreText remeasures");

  sample_pixel(fb2, pw, ph, 24, 64, btn_px);
  CHECK(color_near(btn_px, 16, 185, 129, 3), "Increment button visual-only fill matches #10B981");
  sample_pixel(fb2, pw, ph, 24, 116, btn_px);
  CHECK(color_near(btn_px, 124, 58, 237, 3), "Theme button visual-only fill matches #7C3AED");
  CHECK_EQ_I32(
      count_differing_pixels(fb1, fb2, pw, ph, 16, 16, 180, 44),
      0,
      "visual-only update left label pixels untouched");
  CHECK_EQ_I32(
      count_differing_pixels(fb1, fb2, pw, ph, 240, 180, 395, 295),
      0,
      "visual-only update left far background untouched");

  /* 6. Idle tick -> IS_NOOP strictly skips backing draw & Metal upload */
  int32_t draws_before_idle = st.backing_draw_count;
  int32_t metal_frames_before_idle = st.metal_upload_frames;
  int32_t noop_before_idle = st.skipped_noop_frames;

  prism_host_event_t ev_idle = prism_event_idle_tick();
  CHECK_EQ_I32(prism_macos_host_dispatch_event(host, &ev_idle), PRISM_OK, "idle tick ok");
  CHECK_EQ_I32(prism_macos_host_read_pixels(host, fb1, fb_bytes), PRISM_OK, "read post-idle pixels");

  st = prism_macos_host_get_stats(host);
  CHECK_EQ_I32(st.last_flags, PRISM_FRAME_FLAG_IS_NOOP, "idle frame IS_NOOP");
  CHECK_EQ_I32(st.backing_draw_count, draws_before_idle, "idle frame skipped backing draw");
  CHECK_EQ_I32(st.metal_upload_frames, metal_frames_before_idle, "idle frame skipped Metal upload");
  CHECK_EQ_I32(st.skipped_noop_frames, noop_before_idle + 1, "skipped_noop_frames incremented");
  CHECK(memcmp(fb1, fb2, fb_bytes) == 0, "idle frame left persistent backing untouched");

  /* 7. Clear last visible node -> has_damage && !has_ops erases every pixel to pure background */
  prism_host_event_t ev_clear = prism_event_clear_last_node();
  CHECK_EQ_I32(prism_macos_host_dispatch_event(host, &ev_clear), PRISM_OK, "clear last node ok");
  CHECK_EQ_I32(prism_macos_host_read_pixels(host, fb1, fb_bytes), PRISM_OK, "read post-clear pixels");

  st = prism_macos_host_get_stats(host);
  CHECK_EQ_I32(st.last_flags, PRISM_FRAME_FLAG_HAS_DAMAGE, "clear-last-node has_damage && !has_ops");
  CHECK_EQ_I32(st.clear_only_frames, 1, "clear_only_frames == 1");
  CHECK_EQ_I32(st.last_command_count, 0, "clear-last-node command_count == 0");
  CHECK(st.last_damage_count >= 1, "clear-last-node damage_count >= 1");
  CHECK_EQ_I32(
      count_non_bg_pixels(fb1, pw, ph, 0, 0, pw, ph, 255, 255, 255),
      0,
      "clear-last-node erased ALL pixels to pure white with zero ghost remnants");

  /* 8. Destroy window -> strict clean diagnostics + CFRelease live count == 0 */
  prism_session_diagnostics_t final_diag;
  prism_macos_host_stats_t final_stats;
  memset(&final_diag, 0, sizeof(final_diag));
  memset(&final_stats, 0, sizeof(final_stats));
  size_t leaked = prism_macos_host_destroy(host, &final_diag, &final_stats);

  free(fb0);
  free(fb1);
  free(fb2);

  CHECK_EQ_I32((int32_t)leaked, 0, "text pool leaked 0 entries");
  CHECK_EQ_I32(final_diag.is_strictly_clean, 1, "MoonBit session strictly clean");
  CHECK_EQ_I32(final_diag.delta_clean, 1, "delta is_clean()");
  CHECK_EQ_I32(final_diag.layout_clean, 1, "layout is_clean()");
  CHECK_EQ_I32(final_diag.scene_strictly_clean, 1, "scene is_strictly_clean()");
  CHECK_EQ_I32(final_diag.router_strictly_clean, 1, "router is_strictly_clean()");
  CHECK_EQ_I32(final_diag.disposed, 1, "disposed == 1");
  CHECK_EQ_I32(final_stats.decode_errors, 0, "0 decode errors across full run");
  CHECK_EQ_I32(final_stats.raster_errors, 0, "0 raster errors across full run");
  CHECK_EQ_I32(final_stats.pool_active_count, 0, "shared pool active count == 0");
  CHECK_EQ_I32(final_stats.pool_violation_count, 0, "shared pool violation count == 0");
  CHECK_EQ_I32(final_stats.ct_live_count, 0, "CoreText live CTFrame/CTFont count == 0");
  CHECK_EQ_I32(final_stats.ct_alloc_count, final_stats.ct_release_count, "all CoreText objects CFReleased");
  CHECK_EQ_I32(prism_bridge_active_session_count(), 0, "active MoonBit sessions == 0");

  printf("  [ok] counter_app_root (%s, backend=%s, ct_alloc=%d, ct_rel=%d, ct_live=%d, label_px=%d)\n",
         label,
         final_stats.active_backend == PRISM_MACOS_BACKEND_METAL ? "MTLTexture" : "CGBitmapContext",
         final_stats.ct_alloc_count,
         final_stats.ct_release_count,
         final_stats.ct_live_count,
         label_dark_0);
}

/* ---- Test 3: Second business root (toggle_banner_root) at Retina 2.0x + direct no-next-frame destroy ---- */

static void test_toggle_banner_root_retina_2x_direct_destroy(void) {
  g_tests_run += 1;

  prism_macos_host_config_t cfg = prism_macos_host_default_config(PRISM_APP_KIND_TOGGLE_BANNER);
  cfg.logical_width = 420.0;
  cfg.logical_height = 280.0;
  cfg.scale_factor = 2.0;
  cfg.requested_backend = PRISM_MACOS_BACKEND_AUTO;

  prism_macos_host_t *host = prism_macos_host_create(&cfg);
  CHECK(host != NULL, "toggle_banner host created");

  int32_t pw = 0;
  int32_t ph = 0;
  prism_macos_host_get_physical_size(host, &pw, &ph);
  CHECK_EQ_I32(pw, 840, "Retina 2x physical width == 840");
  CHECK_EQ_I32(ph, 560, "Retina 2x physical height == 560");

  size_t fb_bytes = (size_t)pw * (size_t)ph * 4U;
  uint8_t *fb0 = (uint8_t *)malloc(fb_bytes);
  uint8_t *fb1 = (uint8_t *)malloc(fb_bytes);
  CHECK(fb0 != NULL && fb1 != NULL, "allocated 2x readback buffers");

  CHECK_EQ_I32(prism_macos_host_render_frame(host), PRISM_OK, "toggle_banner frame 0 ok");
  CHECK_EQ_I32(prism_macos_host_read_pixels(host, fb0, fb_bytes), PRISM_OK, "read toggle_banner frame 0");

  /* Banner (16..276, 16..60 logical -> 32..552, 32..120 physical): standby bg #E2E8F0 + dark text */
  uint8_t px[4];
  sample_pixel(fb0, pw, ph, 520, 76, px);
  CHECK(color_near(px, 226, 232, 240, 3), "banner standby bg matches #E2E8F0");
  int32_t banner_dark = count_dark_pixels(fb0, pw, ph, 48, 36, 480, 112);
  CHECK(banner_dark >= 120, "Retina 2x banner text has crisp non-empty CoreText glyphs");

  /* Toggle Mode button (16..196, 72..112 logical -> 32..392, 144..224 physical): #0F766E */
  sample_pixel(fb0, pw, ph, 48, 160, px);
  CHECK(color_near(px, 15, 118, 110, 3), "Toggle Mode button normal fill matches #0F766E");

  /* Hover Toggle Mode button (logical 106, 92) -> PointingHand + #14B8A6 + 0 layout + 0 CoreText remeasure */
  prism_macos_host_stats_t st_before = prism_macos_host_get_stats(host);
  CHECK_EQ_I32(prism_macos_host_send_ns_mouse_move(host, 106.0, 92.0, 0), PRISM_OK, "toggle hover ok");
  CHECK_EQ_I32(prism_macos_host_read_pixels(host, fb1, fb_bytes), PRISM_OK, "read toggle hover");

  prism_macos_host_stats_t st = prism_macos_host_get_stats(host);
  prism_frame_stats_t fstats;
  CHECK_EQ_I32(prism_macos_host_get_frame_stats(host, &fstats), PRISM_OK, "toggle hover stats ok");
  CHECK_EQ_I32(st.current_cursor_kind, PRISM_CURSOR_POINTING_HAND, "toggle hover cursor PointingHand");
  CHECK_EQ_I32(fstats.layout_patches, 0, "toggle hover 0 layout patches");
  CHECK_EQ_I32(st.ct_measure_calls, st_before.ct_measure_calls, "toggle hover 0 CoreText remeasures");
  sample_pixel(fb1, pw, ph, 48, 160, px);
  CHECK(color_near(px, 20, 184, 166, 3), "Toggle Mode hover fill matches #14B8A6");

  /* Click Toggle Mode -> banner flips to Active green #BBF7D0 + text updates + far bg untouched */
  CHECK_EQ_I32(
      prism_macos_host_send_ns_mouse_down(host, 106.0, 92.0, PRISM_MOUSE_BUTTON_LEFT, 1, 0),
      PRISM_OK,
      "toggle down ok");
  CHECK_EQ_I32(
      prism_macos_host_send_ns_mouse_up(host, 106.0, 92.0, PRISM_MOUSE_BUTTON_LEFT, 1, 0),
      PRISM_OK,
      "toggle up ok");
  CHECK_EQ_I32(prism_macos_host_read_pixels(host, fb1, fb_bytes), PRISM_OK, "read toggle active");

  sample_pixel(fb1, pw, ph, 520, 76, px);
  CHECK(color_near(px, 187, 247, 208, 3), "banner active bg matches #BBF7D0");
  CHECK_EQ_I32(
      count_differing_pixels(fb0, fb1, pw, ph, 600, 320, 820, 540),
      0,
      "toggle click left far Retina background byte-for-byte unchanged");

  /* Direct destroy with live CoreText objects held (NO ClearLastNode, NO Close, NO next frame) */
  st = prism_macos_host_get_stats(host);
  CHECK(st.ct_live_count >= 2, "at least 2 live CoreText objects prior to direct destroy");

  prism_session_diagnostics_t final_diag;
  prism_macos_host_stats_t final_stats;
  size_t leaked = prism_macos_host_destroy(host, &final_diag, &final_stats);

  free(fb0);
  free(fb1);

  CHECK_EQ_I32((int32_t)leaked, 0, "direct destroy leaked 0 pool entries");
  CHECK_EQ_I32(final_diag.is_strictly_clean, 1, "toggle_banner strictly clean after direct destroy");
  CHECK_EQ_I32(final_stats.ct_live_count, 0, "CoreText live count == 0 after direct destroy");
  CHECK_EQ_I32(final_stats.ct_alloc_count, final_stats.ct_release_count, "all CT objects CFReleased");
  CHECK_EQ_I32(prism_bridge_active_session_count(), 0, "active sessions == 0");

  printf("  [ok] toggle_banner_root (Retina 2x 840x560, ct_alloc=%d, ct_rel=%d, ct_live=%d, banner_px=%d)\n",
         final_stats.ct_alloc_count,
         final_stats.ct_release_count,
         final_stats.ct_live_count,
         banner_dark);
}

/* ---- Test 4: UTF-16 embedded NUL & color Emoji ("A\0😀") real CoreText rendering ---- */

static void test_utf16_embedded_nul_and_emoji_coretext_pixels(void) {
  g_tests_run += 1;

  prism_macos_host_config_t cfg = prism_macos_host_default_config(PRISM_APP_KIND_COUNTER);
  cfg.use_utf16_probe = 1;
  cfg.logical_width = 300.0;
  cfg.logical_height = 120.0;
  cfg.scale_factor = 1.0;

  prism_macos_host_t *host = prism_macos_host_create(&cfg);
  CHECK(host != NULL, "utf16 probe macOS host created");

  int32_t pw = 0;
  int32_t ph = 0;
  prism_macos_host_get_physical_size(host, &pw, &ph);
  size_t fb_bytes = (size_t)pw * (size_t)ph * 4U;
  uint8_t *fb = (uint8_t *)malloc(fb_bytes);
  CHECK(fb != NULL, "allocated utf16 probe fb");

  CHECK_EQ_I32(prism_macos_host_render_frame(host), PRISM_OK, "utf16 probe render ok");
  CHECK_EQ_I32(prism_macos_host_read_pixels(host, fb, fb_bytes), PRISM_OK, "read utf16 probe pixels");

  /* Verify both non-white glyph pixels AND chromatic (color Emoji 😀) pixels exist */
  int32_t non_white = count_non_bg_pixels(fb, pw, ph, 0, 0, 160, 80, 255, 255, 255);
  int32_t chromatic = 0;
  for (int32_t y = 0; y < 80; y++) {
    for (int32_t x = 0; x < 160; x++) {
      uint8_t px[4];
      sample_pixel(fb, pw, ph, x, y, px);
      if (abs((int)px[0] - (int)px[2]) > 30) {
        chromatic += 1;
      }
    }
  }
  CHECK(non_white >= 60, "UTF-16 probe 'A\\0😀' rendered non-empty CoreText pixels");
  CHECK(chromatic >= 20, "UTF-16 probe rendered color Emoji surrogate pair pixels");

  prism_session_diagnostics_t final_diag;
  prism_macos_host_stats_t final_stats;
  size_t leaked = prism_macos_host_destroy(host, &final_diag, &final_stats);
  free(fb);

  CHECK_EQ_I32((int32_t)leaked, 0, "utf16 probe leaked 0 entries");
  CHECK_EQ_I32(final_diag.is_strictly_clean, 1, "utf16 probe strictly clean");
  CHECK_EQ_I32(final_stats.ct_live_count, 0, "utf16 probe CoreText live count == 0");

  printf("  [ok] utf16_probe ('A\\0😀', non_white_px=%d, emoji_chromatic_px=%d, ct_live=%d)\n",
         non_white, chromatic, final_stats.ct_live_count);
}

/* ---- Test 5: D-05 single non-overlapping union clip (overlapping damage rects + alpha 0.5) ---- */

static void test_overlapping_damage_rects_no_double_blend(void) {
  g_tests_run += 1;

  prism_macos_host_config_t cfg = prism_macos_host_default_config(PRISM_APP_KIND_COUNTER);
  cfg.logical_width = 240.0;
  cfg.logical_height = 240.0;
  cfg.scale_factor = 1.0;

  prism_macos_host_t *host = prism_macos_host_create(&cfg);
  CHECK(host != NULL, "union-clip host created");

  /*
   * Build a valid FrameCommit carrying:
   * - 2 overlapping damage rects: (20, 20, 100, 100) and (60, 60, 100, 100)
   *   Overlap region: (60..120, 60..120).
   *   Point (140, 35) is inside the bounding box (20..160, 20..160) but OUTSIDE the union!
   * - 1 DrawRectFill (20, 20, 140, 140) with semi-transparent red (1.0, 0.0, 0.0, 0.5).
   *
   * Single-pass union clipping MUST yield identical RGBA at (35,35), (90,90), and (140,140),
   * while leaving (10,10) and (140,35) pure white (255,255,255,255).
   */
  const int32_t display_len = 24 + 2 * 32 + 80; /* 24 hdr + 64 damage + 80 DrawRectFill = 168 */
  const int32_t total_len = 40 + display_len;   /* 208 */
  uint8_t buf[208];
  memset(buf, 0, sizeof(buf));

  /* FrameCommit envelope */
  write_u32_le(buf + 0, PRISM_FRAME_COMMIT_MAGIC);
  write_i32_le(buf + 4, PRISM_PROTOCOL_VERSION);
  write_i32_le(buf + 8, 1);
  write_i32_le(buf + 12, PRISM_FRAME_FLAG_HAS_DAMAGE | PRISM_FRAME_FLAG_HAS_OPS);
  write_i32_le(buf + 16, PRISM_CURSOR_ARROW);
  write_i32_le(buf + 20, 0);
  write_i32_le(buf + 24, 0);
  write_i32_le(buf + 28, display_len);
  write_i32_le(buf + 32, total_len);
  write_i32_le(buf + 36, 0);

  /* Embedded LCDS header at offset 40 */
  uint8_t *d = buf + 40;
  write_u32_le(d + 0, PRISM_LOCUS_WIRE_MAGIC);
  write_i32_le(d + 4, PRISM_LOCUS_WIRE_VERSION);
  write_i32_le(d + 8, 2);           /* damage_count = 2 */
  write_i32_le(d + 12, 1);          /* command_count = 1 */
  write_i32_le(d + 16, display_len);
  write_i32_le(d + 20, 0);

  /* Damage rect 0: (20, 20, 100, 100) */
  write_f64_le(d + 24, 20.0);
  write_f64_le(d + 32, 20.0);
  write_f64_le(d + 40, 100.0);
  write_f64_le(d + 48, 100.0);

  /* Damage rect 1: (60, 60, 100, 100) */
  write_f64_le(d + 56, 60.0);
  write_f64_le(d + 64, 60.0);
  write_f64_le(d + 72, 100.0);
  write_f64_le(d + 80, 100.0);

  /* DrawRectFill (80 bytes: 8 hdr + 32 rect + 8 paint hdr + 32 color) at d + 88 */
  uint8_t *op = d + 88;
  write_i32_le(op + 0, PRISM_LOCUS_OP_DRAW_RECT_FILL);
  write_i32_le(op + 4, 80);
  write_f64_le(op + 8, 20.0);
  write_f64_le(op + 16, 20.0);
  write_f64_le(op + 24, 140.0);
  write_f64_le(op + 32, 140.0);
  write_i32_le(op + 40, PRISM_PAINT_SOLID);
  write_i32_le(op + 44, 0);
  write_f64_le(op + 48, 1.0); /* r */
  write_f64_le(op + 56, 0.0); /* g */
  write_f64_le(op + 64, 0.0); /* b */
  write_f64_le(op + 72, 0.5); /* a */

  prism_frame_commit_view_t view;
  int32_t err_off = 0;
  CHECK_EQ_I32(
      prism_decode_frame_commit(buf, sizeof(buf), &view, &err_off),
      PRISM_OK,
      "synthetic overlapping-damage FrameCommit decoded cleanly");

  CHECK_EQ_I32(
      prism_macos_host_rasterize_commit_for_test(host, &view),
      PRISM_OK,
      "synthetic overlapping-damage rasterization ok");

  int32_t pw = 0;
  int32_t ph = 0;
  prism_macos_host_get_physical_size(host, &pw, &ph);
  size_t fb_bytes = (size_t)pw * (size_t)ph * 4U;
  uint8_t *fb = (uint8_t *)malloc(fb_bytes);
  CHECK(fb != NULL, "allocated union-clip fb");
  CHECK_EQ_I32(prism_macos_host_read_pixels(host, fb, fb_bytes), PRISM_OK, "read union-clip pixels");

  uint8_t px_r1[4], px_overlap[4], px_r2[4], px_out_corner[4], px_out_bbox[4];
  sample_pixel(fb, pw, ph, 35, 35, px_r1);
  sample_pixel(fb, pw, ph, 90, 90, px_overlap);
  sample_pixel(fb, pw, ph, 140, 140, px_r2);
  sample_pixel(fb, pw, ph, 10, 10, px_out_corner);
  sample_pixel(fb, pw, ph, 140, 35, px_out_bbox);

  /* Semi-transparent 0.5 red over white -> ~(255, 128, 128, 255); double blend would give G/B ~64 */
  CHECK(color_near(px_r1, 255, 128, 128, 3), "rect-1-only pixel blended once (~255,128,128)");
  CHECK(memcmp(px_r1, px_overlap, 4) == 0, "overlap pixel IDENTICAL to rect-1-only (ZERO double-blending)");
  CHECK(memcmp(px_r1, px_r2, 4) == 0, "rect-2-only pixel IDENTICAL to rect-1-only");
  CHECK(color_near(px_out_corner, 255, 255, 255, 0), "outside-bbox corner untouched pure white");
  CHECK(color_near(px_out_bbox, 255, 255, 255, 0), "inside-bbox-outside-union pixel untouched pure white");

  prism_session_diagnostics_t final_diag;
  prism_macos_host_stats_t final_stats;
  size_t leaked = prism_macos_host_destroy(host, &final_diag, &final_stats);
  free(fb);

  CHECK_EQ_I32((int32_t)leaked, 0, "union-clip host leaked 0 entries");
  CHECK_EQ_I32(final_diag.is_strictly_clean, 1, "union-clip host strictly clean");
  CHECK_EQ_I32(final_stats.ct_live_count, 0, "union-clip host CoreText live == 0");

  printf("  [ok] overlapping_damage_union_clip (r1=(%u,%u,%u) overlap=(%u,%u,%u) bbox_outside=(%u,%u,%u))\n",
         px_r1[0], px_r1[1], px_r1[2],
         px_overlap[0], px_overlap[1], px_overlap[2],
         px_out_bbox[0], px_out_bbox[1], px_out_bbox[2]);
}

/* ---- Test 6: Dynamic Resize + DPI change backing reallocation ---- */

static void test_resize_and_scale_change(void) {
  g_tests_run += 1;

  prism_macos_host_config_t cfg = prism_macos_host_default_config(PRISM_APP_KIND_COUNTER);
  cfg.logical_width = 400.0;
  cfg.logical_height = 300.0;
  cfg.scale_factor = 1.0;

  prism_macos_host_t *host = prism_macos_host_create(&cfg);
  CHECK(host != NULL, "resize host created");
  CHECK_EQ_I32(prism_macos_host_render_frame(host), PRISM_OK, "pre-resize frame 0 ok");

  int32_t commits_pre_resize = prism_macos_host_get_stats(host).commit_calls;
  prism_host_event_t ev_resize = prism_event_resize(500.0, 360.0, 2.0);
  CHECK_EQ_I32(prism_macos_host_dispatch_event(host, &ev_resize), PRISM_OK, "resize 500x360@2x ok");
  CHECK_EQ_I32(
      prism_macos_host_get_stats(host).commit_calls,
      commits_pre_resize + 1,
      "N-03 programmatic resize guard prevented duplicate recursive Resize commit");

  int32_t pw = 0;
  int32_t ph = 0;
  prism_macos_host_get_physical_size(host, &pw, &ph);
  CHECK_EQ_I32(pw, 1000, "resized physical width == 1000");
  CHECK_EQ_I32(ph, 720, "resized physical height == 720");

  size_t fb_bytes = (size_t)pw * (size_t)ph * 4U;
  uint8_t *fb = (uint8_t *)malloc(fb_bytes);
  CHECK(fb != NULL, "allocated resized fb");
  CHECK_EQ_I32(prism_macos_host_read_pixels(host, fb, fb_bytes), PRISM_OK, "read resized pixels");

  uint8_t px[4];
  sample_pixel(fb, pw, ph, 48, 128, px);
  CHECK(color_near(px, 37, 99, 235, 3), "resized 2x Increment button rendered at scaled physical coords");
  int32_t dark_2x = count_dark_pixels(fb, pw, ph, 32, 32, 360, 88);
  CHECK(dark_2x >= 120, "resized 2x label glyphs non-empty");

  prism_session_diagnostics_t final_diag;
  prism_macos_host_stats_t final_stats;
  size_t leaked = prism_macos_host_destroy(host, &final_diag, &final_stats);
  free(fb);

  CHECK_EQ_I32((int32_t)leaked, 0, "resize host leaked 0 entries");
  CHECK_EQ_I32(final_diag.is_strictly_clean, 1, "resize host strictly clean");
  CHECK_EQ_I32(final_stats.ct_live_count, 0, "resize host CoreText live == 0");

  printf("  [ok] resize_and_scale_change (1000x720, label_px=%d, ct_live=%d)\n",
         dark_2x, final_stats.ct_live_count);
}

/* ---- Test 7: CoreText Y-axis uprightness proof ('TTTT' top-heavy vs 'LLLL' bottom-heavy) ---- */

static void test_coretext_y_axis_upright_orientation(void) {
  g_tests_run += 1;

  prism_text_pool_t pool;
  prism_macos_text_engine_t engine;
  CHECK_EQ_I32(
      prism_text_pool_init(&pool, 1, prism_macos_text_destroy_callback, &engine),
      PRISM_OK,
      "uprightness test pool init");
  prism_macos_text_engine_init(&engine, &pool);

  const uint16_t t_chars[4] = {'T', 'T', 'T', 'T'};
  const uint16_t l_chars[4] = {'L', 'L', 'L', 'L'};
  prism_text_measure_params_t params;
  memset(&params, 0, sizeof(params));
  params.font_weight = 700;
  params.font_style_tag = PRISM_FONT_STYLE_NORMAL;
  params.wrap_mode_tag = PRISM_TEXT_WRAP_NO_WRAP;
  params.line_height_kind = PRISM_LINE_HEIGHT_NORMAL;
  params.avail_width_kind = PRISM_AVAIL_MAX_CONTENT;
  params.avail_height_kind = PRISM_AVAIL_MAX_CONTENT;
  params.font_size = 32.0;

  prism_text_measure_result_t res_t, res_l;
  CHECK_EQ_I32(
      prism_macos_text_measure(&engine, t_chars, 4, NULL, 0, &params, &res_t),
      PRISM_OK,
      "measure TTTT");
  CHECK_EQ_I32(
      prism_macos_text_measure(&engine, l_chars, 4, NULL, 0, &params, &res_l),
      PRISM_OK,
      "measure LLLL");

  int32_t w = 200;
  int32_t h = 80;
  uint8_t *buf_t = (uint8_t *)malloc((size_t)w * (size_t)h * 4U);
  uint8_t *buf_l = (uint8_t *)malloc((size_t)w * (size_t)h * 4U);
  CHECK(buf_t != NULL && buf_l != NULL, "malloc uprightness buffers");
  memset(buf_t, 255, (size_t)w * (size_t)h * 4U);
  memset(buf_l, 255, (size_t)w * (size_t)h * 4U);

  CGColorSpaceRef cs = CGColorSpaceCreateWithName(kCGColorSpaceSRGB);
  CGContextRef cg_t = CGBitmapContextCreate(
      buf_t, (size_t)w, (size_t)h, 8, (size_t)w * 4U, cs,
      (CGBitmapInfo)(kCGImageAlphaPremultipliedLast | kCGBitmapByteOrder32Big));
  CGContextRef cg_l = CGBitmapContextCreate(
      buf_l, (size_t)w, (size_t)h, 8, (size_t)w * 4U, cs,
      (CGBitmapInfo)(kCGImageAlphaPremultipliedLast | kCGBitmapByteOrder32Big));
  CHECK(cg_t != NULL && cg_l != NULL, "created uprightness CGContexts");

  /* Set identical top-down CTM as prism_macos_host.m */
  CGContextTranslateCTM(cg_t, 0.0, (CGFloat)h);
  CGContextScaleCTM(cg_t, 1.0, -1.0);
  CGContextTranslateCTM(cg_l, 0.0, (CGFloat)h);
  CGContextScaleCTM(cg_l, 1.0, -1.0);

  prism_locus_op_t op;
  memset(&op, 0, sizeof(op));
  op.opcode = PRISM_LOCUS_OP_DRAW_TEXT_RUN;
  op.rect.x = 10.0;
  op.rect.y = 10.0;
  op.rect.width = res_t.width;
  op.rect.height = res_t.height;
  op.has_baseline = 1;
  op.baseline = res_t.first_baseline;
  op.color.r = 0.0;
  op.color.g = 0.0;
  op.color.b = 0.0;
  op.color.a = 1.0;

  op.shaped_text_id = res_t.shaped_text_id;
  CHECK_EQ_I32(prism_macos_text_draw(&engine, cg_t, &op), PRISM_OK, "draw TTTT");
  op.shaped_text_id = res_l.shaped_text_id;
  op.rect.width = res_l.width;
  op.rect.height = res_l.height;
  op.baseline = res_l.first_baseline;
  CHECK_EQ_I32(prism_macos_text_draw(&engine, cg_l, &op), PRISM_OK, "draw LLLL");

  /* Find tight ink vertical bounds for TTTT and LLLL and compare top-half vs bottom-half ink */
  int32_t t_min_y = h, t_max_y = -1;
  int32_t l_min_y = h, l_max_y = -1;
  for (int32_t y = 0; y < h; y++) {
    for (int32_t x = 0; x < w; x++) {
      uint8_t pt[4], pl[4];
      sample_pixel(buf_t, w, h, x, y, pt);
      sample_pixel(buf_l, w, h, x, y, pl);
      if (pt[0] < 160) {
        if (y < t_min_y) t_min_y = y;
        if (y > t_max_y) t_max_y = y;
      }
      if (pl[0] < 160) {
        if (y < l_min_y) l_min_y = y;
        if (y > l_max_y) l_max_y = y;
      }
    }
  }
  CHECK(t_max_y > t_min_y + 10 && l_max_y > l_min_y + 10, "both TTTT and LLLL produced full-height glyphs");
  int32_t t_mid = (t_min_y + t_max_y + 1) / 2;
  int32_t l_mid = (l_min_y + l_max_y + 1) / 2;
  int32_t t_top = count_dark_pixels(buf_t, w, h, 0, t_min_y, w, t_mid);
  int32_t t_bot = count_dark_pixels(buf_t, w, h, 0, t_mid, w, t_max_y + 1);
  int32_t l_top = count_dark_pixels(buf_l, w, h, 0, l_min_y, w, l_mid);
  int32_t l_bot = count_dark_pixels(buf_l, w, h, 0, l_mid, w, l_max_y + 1);

  CHECK(t_top > t_bot, "upright 'TTTT' MUST have more ink in top half than bottom half");
  CHECK(l_bot > l_top, "upright 'LLLL' MUST have more ink in bottom half than top half");

  CGContextRelease(cg_t);
  CGContextRelease(cg_l);
  CGColorSpaceRelease(cs);
  free(buf_t);
  free(buf_l);

  CHECK_EQ_I32(prism_text_pool_release_layout(&pool, res_t.shaped_text_id), PRISM_OK, "release TTTT");
  CHECK_EQ_I32(prism_text_pool_release_layout(&pool, res_l.shaped_text_id), PRISM_OK, "release LLLL");
  CHECK_EQ_I32(engine.stats.ct_live_count, 0, "uprightness test CT live == 0");
  CHECK_EQ_I32((int32_t)prism_text_pool_deinit(&pool), 0, "uprightness test pool leaked == 0");

  printf("  [ok] coretext_y_axis_upright (TTTT top=%d>bot=%d, LLLL bot=%d>top=%d, ct_live=%d)\n",
         t_top, t_bot, l_bot, l_top, engine.stats.ct_live_count);
}

/* ---- Test 8: Close event teardown + invalid config boundary checks ---- */

static void test_close_event_and_invalid_create_boundaries(void) {
  g_tests_run += 1;

  /* Invalid configs must return NULL cleanly without leaking sessions or crashing */
  prism_macos_host_config_t bad = prism_macos_host_default_config(99);
  CHECK(prism_macos_host_create(&bad) == NULL, "invalid app_kind=99 rejected");
  bad = prism_macos_host_default_config(PRISM_APP_KIND_COUNTER);
  bad.logical_width = 0.0;
  CHECK(prism_macos_host_create(&bad) == NULL, "invalid width=0 rejected");
  CHECK_EQ_I32(prism_bridge_active_session_count(), 0, "0 sessions leaked after rejected creates");

  /* Valid host closed explicitly via HostEvent::Close before prism_macos_host_destroy */
  prism_macos_host_config_t cfg = prism_macos_host_default_config(PRISM_APP_KIND_COUNTER);
  prism_macos_host_t *host = prism_macos_host_create(&cfg);
  CHECK(host != NULL, "close-event host created");
  CHECK_EQ_I32(prism_macos_host_render_frame(host), PRISM_OK, "close-event frame 0 ok");

  prism_macos_host_stats_t st = prism_macos_host_get_stats(host);
  CHECK(st.ct_live_count >= 3, "live CoreText objects before Close event");

  prism_host_event_t ev_close = prism_event_close();
  CHECK_EQ_I32(prism_macos_host_dispatch_event(host, &ev_close), PRISM_OK, "HostEvent::Close ok");

  /* CoreText live count must ALREADY be 0 immediately upon Close event (no next frame!) */
  st = prism_macos_host_get_stats(host);
  CHECK_EQ_I32(st.ct_live_count, 0, "Close event immediately CFReleased all CoreText objects to 0");
  CHECK_EQ_I32(st.pool_active_count, 0, "Close event emptied shared text pool to 0");

  /* Post-Close dispatch must fail with PRISM_ERR_STALE_WINDOW without mutating backing */
  prism_host_event_t ev_resize = prism_event_resize(640.0, 480.0, 2.0);
  CHECK_EQ_I32(
      prism_macos_host_dispatch_event(host, &ev_resize),
      PRISM_ERR_STALE_WINDOW,
      "post-Close Resize rejected with PRISM_ERR_STALE_WINDOW");
  int32_t pw = 0, ph = 0;
  prism_macos_host_get_physical_size(host, &pw, &ph);
  CHECK_EQ_I32(pw, 400, "post-Close Resize did not mutate backing width");
  CHECK_EQ_I32(ph, 300, "post-Close Resize did not mutate backing height");

  prism_session_diagnostics_t final_diag;
  prism_macos_host_stats_t final_stats;
  size_t leaked = prism_macos_host_destroy(host, &final_diag, &final_stats);
  CHECK_EQ_I32((int32_t)leaked, 0, "post-Close destroy leaked 0 entries");
  CHECK_EQ_I32(final_diag.is_strictly_clean, 1, "post-Close diagnostics strictly clean");
  CHECK_EQ_I32(final_stats.ct_live_count, 0, "post-Close CoreText live == 0");
  CHECK_EQ_I32(prism_bridge_active_session_count(), 0, "active sessions == 0");

  printf("  [ok] close_event_and_invalid_create_boundaries (ct_live_after_close=0, clean=1)\n");
}

/* ---- Q-02 Helper: Verify adjacent 50.5px red/blue boxes have 0 seam pixels ---- */

static void check_50_5px_boxes_zero_seam(
    const uint8_t *fb,
    int32_t pw,
    int32_t ph,
    double scale,
    int32_t *out_red_px,
    int32_t *out_blue_px,
    int32_t *out_seam_px) {
  int32_t px_left = (int32_t)llround(16.0 * scale);
  int32_t px_right = (int32_t)llround(117.0 * scale);
  int32_t py_top = (int32_t)llround(16.0 * scale);
  int32_t py_bot = (int32_t)llround(56.0 * scale);
  if (px_left < 0) px_left = 0;
  if (px_right > pw) px_right = pw;
  if (py_top < 0) py_top = 0;
  if (py_bot > ph) py_bot = ph;

  int32_t red_px = 0;
  int32_t blue_px = 0;
  int32_t seam_px = 0;

  for (int32_t y = py_top; y < py_bot; y++) {
    int seen_blue_in_row = 0;
    for (int32_t x = px_left; x < px_right; x++) {
      uint8_t px[4];
      sample_pixel(fb, pw, ph, x, y, px);
      int is_red = color_near(px, 220, 38, 38, 3);
      int is_blue = color_near(px, 37, 99, 235, 3);
      if (is_red && !seen_blue_in_row) {
        red_px += 1;
      } else if (is_blue) {
        seen_blue_in_row = 1;
        blue_px += 1;
      } else {
        seam_px += 1;
      }
    }
  }
  if (out_red_px != NULL) *out_red_px = red_px;
  if (out_blue_px != NULL) *out_blue_px = blue_px;
  if (out_seam_px != NULL) *out_seam_px = seam_px;
}

static int32_t count_black_or_uninit_border_pixels(
    const uint8_t *fb,
    int32_t pw,
    int32_t ph,
    int32_t prev_pw,
    int32_t prev_ph) {
  int32_t bad = 0;
  /* Newly expanded right edge (if grew) + rightmost 4 columns */
  int32_t right_start = (prev_pw > 0 && prev_pw < pw) ? prev_pw : (pw > 4 ? pw - 4 : 0);
  for (int32_t y = 0; y < ph; y++) {
    for (int32_t x = right_start; x < pw; x++) {
      uint8_t px[4];
      sample_pixel(fb, pw, ph, x, y, px);
      if (px[0] != 255 || px[1] != 255 || px[2] != 255 || px[3] != 255) {
        bad += 1;
      }
    }
  }
  /* Newly expanded bottom edge (if grew) + bottommost 4 rows */
  int32_t bot_start = (prev_ph > 0 && prev_ph < ph) ? prev_ph : (ph > 4 ? ph - 4 : 0);
  for (int32_t y = bot_start; y < ph; y++) {
    for (int32_t x = 0; x < pw; x++) {
      uint8_t px[4];
      sample_pixel(fb, pw, ph, x, y, px);
      if (px[0] != 255 || px[1] != 255 || px[2] != 255 || px[3] != 255) {
        bad += 1;
      }
    }
  }
  return bad;
}

/* ---- Test 9: Concurrent dual NSWindow (1.0x & 2.0x) isolation, close cleanup & ABA stale handles ---- */

static void test_multiwindow_concurrent_nswindow_isolation_and_aba_stale_handles(void) {
  g_tests_run += 1;
  prism_bridge_window_router_reset_stats();

  prism_macos_host_config_t cfg1 = prism_macos_host_default_config(PRISM_APP_KIND_COUNTER);
  cfg1.logical_width = 400.0;
  cfg1.logical_height = 300.0;
  cfg1.scale_factor = 1.0;
  cfg1.requested_backend = PRISM_MACOS_BACKEND_AUTO;

  prism_macos_host_config_t cfg2 = prism_macos_host_default_config(PRISM_APP_KIND_DPI_SEAM_TEST);
  cfg2.logical_width = 420.0;
  cfg2.logical_height = 280.0;
  cfg2.scale_factor = 2.0;
  cfg2.requested_backend = PRISM_MACOS_BACKEND_AUTO;

  prism_macos_host_t *w1 = prism_macos_host_create(&cfg1);
  prism_macos_host_t *w2 = prism_macos_host_create(&cfg2);
  CHECK(w1 != NULL && w2 != NULL, "concurrent w1 (1.0x) and w2 (2.0x) created");

  uint64_t h1 = prism_macos_host_get_window_handle(w1);
  uint64_t h2 = prism_macos_host_get_window_handle(w2);
  CHECK(prism_window_handle_is_valid(h1) && prism_window_handle_is_valid(h2) && h1 != h2,
        "distinct valid generational handles");
  int32_t w1_id = prism_window_handle_id(h1);
  int32_t w1_gen = prism_window_handle_generation(h1);
  CHECK_EQ_I32(prism_bridge_window_active_count(), 2, "2 active concurrent windows");
  CHECK_EQ_I32(prism_bridge_runtime_is_clean(), 0, "runtime not clean while 2 windows open");

  int32_t pw1 = 0, ph1 = 0, pw2 = 0, ph2 = 0;
  prism_macos_host_get_physical_size(w1, &pw1, &ph1);
  prism_macos_host_get_physical_size(w2, &pw2, &ph2);
  CHECK_EQ_I32(pw1, 400, "w1 physical width == 400");
  CHECK_EQ_I32(ph1, 300, "w1 physical height == 300");
  CHECK_EQ_I32(pw2, 840, "w2 physical width == 840");
  CHECK_EQ_I32(ph2, 560, "w2 physical height == 560");

  CHECK_EQ_I32(prism_macos_host_render_frame(w1), PRISM_OK, "w1 initial render ok");
  CHECK_EQ_I32(prism_macos_host_render_frame(w2), PRISM_OK, "w2 initial render ok");

  CHECK(prism_macos_host_find_drawn_text_id_ascii(w1, "Count: 0") > 0, "w1 drew Count: 0");
  CHECK(prism_macos_host_find_drawn_text_id_ascii(w2, "Scale: 2 Clicks: 0") > 0,
        "w2 drew Scale: 2 Clicks: 0");

  size_t bytes1 = (size_t)pw1 * (size_t)ph1 * 4U;
  size_t bytes2 = (size_t)pw2 * (size_t)ph2 * 4U;
  uint8_t *fb1_a = (uint8_t *)malloc(bytes1);
  uint8_t *fb1_b = (uint8_t *)malloc(bytes1);
  uint8_t *fb2_a = (uint8_t *)malloc(bytes2);
  uint8_t *fb2_b = (uint8_t *)malloc(bytes2);
  CHECK(fb1_a != NULL && fb1_b != NULL && fb2_a != NULL && fb2_b != NULL, "alloc dual fb");

  CHECK_EQ_I32(prism_macos_host_read_pixels(w1, fb1_a, bytes1), PRISM_OK, "read w1 initial");
  CHECK_EQ_I32(prism_macos_host_read_pixels(w2, fb2_a, bytes2), PRISM_OK, "read w2 initial");

  /* Interact with w1 (hover + click Increment) -> w2 gets ZERO callbacks & ZERO pixel changes */
  prism_macos_host_stats_t st2_before = prism_macos_host_get_stats(w2);
  CHECK_EQ_I32(prism_macos_host_send_ns_mouse_move(w1, 96.0, 76.0, 0), PRISM_OK, "w1 hover");
  CHECK_EQ_I32(
      prism_macos_host_send_ns_mouse_down(w1, 96.0, 76.0, PRISM_MOUSE_BUTTON_LEFT, 1, 0),
      PRISM_OK,
      "w1 down");
  CHECK_EQ_I32(
      prism_macos_host_send_ns_mouse_up(w1, 96.0, 76.0, PRISM_MOUSE_BUTTON_LEFT, 1, 0),
      PRISM_OK,
      "w1 up");
  CHECK(prism_macos_host_find_drawn_text_id_ascii(w1, "Count: 1") > 0, "w1 updated to Count: 1");

  prism_macos_host_stats_t st2_after = prism_macos_host_get_stats(w2);
  CHECK_EQ_I32(st2_after.commit_calls, st2_before.commit_calls, "w2 received 0 commits from w1 click");
  CHECK_EQ_I32(prism_macos_host_read_pixels(w2, fb2_b, bytes2), PRISM_OK, "read w2 post-w1-click");
  CHECK(memcmp(fb2_a, fb2_b, bytes2) == 0, "w2 framebuffer byte-for-byte untouched by w1 click");

  CHECK_EQ_I32(prism_macos_host_read_pixels(w1, fb1_a, bytes1), PRISM_OK, "snapshot w1 post-click");

  /* Interact with w2 (click Bump at 96, 128) -> w1 gets ZERO callbacks & ZERO pixel changes */
  prism_macos_host_stats_t st1_before = prism_macos_host_get_stats(w1);
  CHECK_EQ_I32(
      prism_macos_host_send_ns_mouse_down(w2, 96.0, 128.0, PRISM_MOUSE_BUTTON_LEFT, 1, 0),
      PRISM_OK,
      "w2 down");
  CHECK_EQ_I32(
      prism_macos_host_send_ns_mouse_up(w2, 96.0, 128.0, PRISM_MOUSE_BUTTON_LEFT, 1, 0),
      PRISM_OK,
      "w2 up");
  CHECK(prism_macos_host_find_drawn_text_id_ascii(w2, "Scale: 2 Clicks: 1") > 0,
        "w2 updated to Clicks: 1");

  prism_macos_host_stats_t st1_after = prism_macos_host_get_stats(w1);
  CHECK_EQ_I32(st1_after.commit_calls, st1_before.commit_calls, "w1 received 0 commits from w2 click");
  CHECK_EQ_I32(prism_macos_host_read_pixels(w1, fb1_b, bytes1), PRISM_OK, "read w1 post-w2-click");
  CHECK(memcmp(fb1_a, fb1_b, bytes1) == 0, "w1 framebuffer byte-for-byte untouched by w2 click");

  /* Live-resize & DPI hot-switch w2 (2.0x -> 1.25x) while w1 (1.0x) is open -> w1 strictly isolated */
  CHECK_EQ_I32(prism_macos_host_live_resize_to(w2, 460.0, 300.0), PRISM_OK, "w2 live resize");
  CHECK_EQ_I32(prism_macos_host_trigger_backing_scale_change(w2, 1.25), PRISM_OK, "w2 dpi -> 1.25x");
  int32_t w2_new_pw = 0, w2_new_ph = 0;
  prism_macos_host_get_physical_size(w2, &w2_new_pw, &w2_new_ph);
  CHECK_EQ_I32(w2_new_pw, 575, "w2 resized 1.25x pw == 575");
  CHECK_EQ_I32(w2_new_ph, 375, "w2 resized 1.25x ph == 375");
  CHECK_EQ_I32(prism_macos_host_get_stats(w1).commit_calls, st1_before.commit_calls,
               "w1 received 0 commits from w2 live resize & DPI hot-switch");
  CHECK(fabs(prism_macos_host_get_scale_factor(w1) - 1.0) < 1e-6, "w1 scale stayed 1.0x");
  CHECK_EQ_I32(prism_macos_host_read_pixels(w1, fb1_b, bytes1), PRISM_OK, "read w1 post-w2-dpi");
  CHECK(memcmp(fb1_a, fb1_b, bytes1) == 0, "w1 framebuffer byte-for-byte untouched by w2 DPI switch");

  /* Close & destroy w1 while w2 stays alive (N-01 window clean vs shared runtime clean) */
  prism_session_diagnostics_t d1;
  prism_macos_host_stats_t final_st1;
  memset(&d1, 0, sizeof(d1));
  memset(&final_st1, 0, sizeof(final_st1));
  size_t leaked1 = prism_macos_host_destroy(w1, &d1, &final_st1);
  CHECK_EQ_I32((int32_t)leaked1, 0, "w1 leaked 0 pool entries");
  CHECK_EQ_I32(d1.disposed, 1, "w1 disposed == 1");
  CHECK_EQ_I32(d1.is_window_strictly_clean, 1, "w1 window strictly clean == 1 (N-01)");
  CHECK_EQ_I32(d1.tracked_text_nodes, 0, "w1 tracked_text_nodes == 0");
  CHECK_EQ_I32(d1.delta_clean, 0, "shared delta still alive for w2");
  CHECK_EQ_I32(final_st1.ct_live_count, 0, "w1 CoreText objects immediately CFReleased to 0");
  CHECK_EQ_I32(final_st1.wrong_handle_callbacks, 0, "w1 0 wrong-handle callbacks");
  CHECK_EQ_I32(prism_bridge_window_active_count(), 1, "1 active window remains");
  CHECK_EQ_I32(prism_bridge_runtime_is_clean(), 0, "runtime not clean while w2 alive");

  /* Open w3 -> reuses w1's slot ID with incremented generation (ABA protection) */
  prism_macos_host_config_t cfg3 = prism_macos_host_default_config(PRISM_APP_KIND_TOGGLE_BANNER);
  cfg3.logical_width = 380.0;
  cfg3.logical_height = 260.0;
  cfg3.scale_factor = 1.5;
  cfg3.requested_backend = PRISM_MACOS_BACKEND_CG;
  prism_macos_host_t *w3 = prism_macos_host_create(&cfg3);
  CHECK(w3 != NULL, "w3 created reusing slot");
  uint64_t h3 = prism_macos_host_get_window_handle(w3);
  CHECK_EQ_I32(prism_window_handle_id(h3), w1_id, "w3 reused w1 slot id");
  CHECK_EQ_I32(prism_window_handle_generation(h3), w1_gen + 1, "w3 bumped generation == w1_gen + 1");
  CHECK(h3 != h1, "w3 handle != stale w1 handle");
  CHECK_EQ_I32(prism_macos_host_render_frame(w3), PRISM_OK, "w3 initial render ok");
  CHECK(prism_macos_host_find_drawn_text_id_ascii(w3, "Status: Standby") > 0, "w3 drew Standby");

  /* Inject late events/operations to STALE handle h1 -> ALL safely rejected with PRISM_ERR_STALE_WINDOW */
  int32_t w2_commits_pre_stale = prism_macos_host_get_stats(w2).commit_calls;
  int32_t w3_commits_pre_stale = prism_macos_host_get_stats(w3).commit_calls;
  prism_host_event_t ev_move = prism_event_pointer_move(0, 80.0, 80.0, 0);
  CHECK_EQ_I32(prism_bridge_window_render_frame(h1), PRISM_ERR_STALE_WINDOW, "stale render rejected");
  CHECK_EQ_I32(prism_bridge_window_dispatch_event(h1, &ev_move), PRISM_ERR_STALE_WINDOW, "stale dispatch rejected");
  CHECK_EQ_I32(prism_bridge_window_ack_frame(h1, 0), PRISM_ERR_STALE_WINDOW, "stale ack rejected");
  CHECK_EQ_I32(prism_bridge_window_reject_frame(h1, 0), PRISM_ERR_STALE_WINDOW, "stale reject rejected");
  CHECK_EQ_I32(prism_bridge_window_surface_lost(h1), PRISM_ERR_STALE_WINDOW, "stale surface_lost rejected");
  CHECK_EQ_I32(prism_bridge_window_destroy(h1), PRISM_ERR_STALE_WINDOW, "stale destroy rejected");
  CHECK_EQ_I32(prism_macos_host_get_stats(w2).commit_calls, w2_commits_pre_stale, "w2 untouched by stale h1");
  CHECK_EQ_I32(prism_macos_host_get_stats(w3).commit_calls, w3_commits_pre_stale, "w3 untouched by stale h1");

  /* Destroy remaining windows -> shared DesktopRuntime strictly clean */
  prism_session_diagnostics_t d2, d3;
  prism_macos_host_stats_t final_st2, final_st3;
  size_t leaked2 = prism_macos_host_destroy(w2, &d2, &final_st2);
  size_t leaked3 = prism_macos_host_destroy(w3, &d3, &final_st3);

  free(fb1_a);
  free(fb1_b);
  free(fb2_a);
  free(fb2_b);

  CHECK_EQ_I32((int32_t)leaked2, 0, "w2 leaked 0");
  CHECK_EQ_I32((int32_t)leaked3, 0, "w3 leaked 0");
  CHECK_EQ_I32(d2.is_window_strictly_clean, 1, "w2 window strictly clean");
  CHECK_EQ_I32(d3.is_window_strictly_clean, 1, "w3 window strictly clean");
  CHECK_EQ_I32(d3.delta_clean, 1, "shared delta clean after last window closed");
  CHECK_EQ_I32(d3.is_strictly_clean, 1, "w3 full is_strictly_clean == 1");
  CHECK_EQ_I32(final_st2.ct_live_count, 0, "w2 ct_live == 0");
  CHECK_EQ_I32(final_st3.ct_live_count, 0, "w3 ct_live == 0");
  CHECK_EQ_I32(final_st2.wrong_handle_callbacks + final_st3.wrong_handle_callbacks, 0, "0 wrong handles");
  CHECK_EQ_I32(prism_bridge_window_active_count(), 0, "0 active windows");
  CHECK_EQ_I32(prism_bridge_runtime_is_clean(), 1, "shared DesktopRuntime clean == 1");

  printf("  [ok] multiwindow_nswindow_isolation_aba (w1@1x + w2@2x + w3@1.5x gen=%d->%d, stale_rejects=6, clean=1)\n",
         w1_gen, w1_gen + 1);
}

/* ---- Test 10 & 11: Real NSWindowDelegate Live Resize + DPI 1.0x->2.0x->1.25x + 50.5px seam + micro-damage ---- */

static void test_live_resize_dpi_hot_switch_50_5px_seam_and_micro_damage(
    prism_macos_backend_t requested_backend,
    const char *label) {
  g_tests_run += 1;

  prism_macos_host_config_t cfg = prism_macos_host_default_config(PRISM_APP_KIND_DPI_SEAM_TEST);
  cfg.logical_width = 400.0;
  cfg.logical_height = 300.0;
  cfg.scale_factor = 1.0;
  cfg.requested_backend = requested_backend;

  prism_macos_host_t *host = prism_macos_host_create(&cfg);
  CHECK(host != NULL, "dpi_seam host created");
  CHECK_EQ_I32(prism_macos_host_render_frame(host), PRISM_OK, "dpi_seam initial render ok");

  /* Verify 1.0x initial 50.5px seam == 0 */
  int32_t pw = 0, ph = 0;
  prism_macos_host_get_physical_size(host, &pw, &ph);
  CHECK_EQ_I32(pw, 400, "1.0x pw == 400");
  CHECK_EQ_I32(ph, 300, "1.0x ph == 300");
  size_t fb_bytes = (size_t)pw * (size_t)ph * 4U;
  uint8_t *fb = (uint8_t *)malloc(fb_bytes);
  CHECK(fb != NULL, "alloc 1.0x fb");
  CHECK_EQ_I32(prism_macos_host_read_pixels(host, fb, fb_bytes), PRISM_OK, "read 1.0x pixels");
  int32_t red1 = 0, blue1 = 0, seam1 = -1;
  check_50_5px_boxes_zero_seam(fb, pw, ph, 1.0, &red1, &blue1, &seam1);
  CHECK(red1 > 0 && blue1 > 0, "1.0x both 50.5px boxes rendered");
  CHECK_EQ_I32(seam1, 0, "1.0x adjacent 50.5px boxes seam_pixels == 0");
  free(fb);

  /* Continuous Live Resize sequence via real NSWindowDelegate + PrismHostView::setFrameSize: */
  const double resize_w[4] = {440.0, 510.0, 620.0, 480.0};
  const double resize_h[4] = {320.0, 370.0, 440.0, 340.0};
  int32_t prev_pw = pw;
  int32_t prev_ph = ph;

  CHECK_EQ_I32(prism_macos_host_begin_live_resize(host), PRISM_OK, "begin live resize");
  for (int i = 0; i < 4; i++) {
    CHECK_EQ_I32(
        prism_macos_host_live_resize_to(host, resize_w[i], resize_h[i]),
        PRISM_OK,
        "live_resize_to step ok");
    prism_macos_host_get_physical_size(host, &pw, &ph);
    CHECK_EQ_I32(pw, (int32_t)ceil(resize_w[i] * 1.0), "live resize physical width matches");
    CHECK_EQ_I32(ph, (int32_t)ceil(resize_h[i] * 1.0), "live resize physical height matches");

    fb_bytes = (size_t)pw * (size_t)ph * 4U;
    fb = (uint8_t *)malloc(fb_bytes);
    CHECK(fb != NULL, "alloc live resize fb");
    CHECK_EQ_I32(prism_macos_host_read_pixels(host, fb, fb_bytes), PRISM_OK, "read live resize fb");
    CHECK_EQ_I32(
        count_black_or_uninit_border_pixels(fb, pw, ph, prev_pw, prev_ph),
        0,
        "live resize step has ZERO black/uninitialized border pixels");
    int32_t rpx = 0, bpx = 0, spx = -1;
    check_50_5px_boxes_zero_seam(fb, pw, ph, 1.0, &rpx, &bpx, &spx);
    CHECK(rpx > 0 && bpx > 0 && spx == 0, "live resize step 50.5px seam_pixels == 0");
    free(fb);
    prev_pw = pw;
    prev_ph = ph;
  }
  CHECK_EQ_I32(prism_macos_host_end_live_resize(host), PRISM_OK, "end live resize");

  prism_macos_host_stats_t st = prism_macos_host_get_stats(host);
  CHECK_EQ_I32(st.live_resize_start_count, 1, "windowWillStartLiveResize fired once");
  CHECK_EQ_I32(st.live_resize_end_count, 1, "windowDidEndLiveResize fired once");
  CHECK(st.delegate_did_resize_count >= 4, "windowDidResize fired for all live resize steps");
  CHECK(st.view_set_frame_size_count >= 4, "PrismHostView::setFrameSize fired for all live resize steps");

  /* DPI hot-switch 1.0x -> 2.0x via real windowDidChangeBackingProperties: */
  int32_t ct_measures_before_2x = st.ct_measure_calls;
  int32_t bp_before_2x = st.backing_properties_change_count;
  CHECK_EQ_I32(
      prism_macos_host_trigger_backing_scale_change(host, 2.0),
      PRISM_OK,
      "DPI hot-switch 1.0x -> 2.0x ok");
  st = prism_macos_host_get_stats(host);
  prism_frame_stats_t fstats;
  CHECK_EQ_I32(prism_macos_host_get_frame_stats(host, &fstats), PRISM_OK, "2.0x frame stats");
  CHECK(st.backing_properties_change_count >= bp_before_2x + 1,
        "windowDidChangeBackingProperties fired for 1.0x -> 2.0x");
  CHECK(fstats.text_measure_calls >= 2, "2.0x DPI switch invalidated & remeasured text nodes");
  CHECK(st.ct_measure_calls >= ct_measures_before_2x + 2, "2.0x CoreText measure_calls increased >= 2");
  CHECK(prism_macos_host_find_drawn_text_id_ascii(host, "Scale: 2 Clicks: 0") > 0,
        "2.0x drew Scale: 2 Clicks: 0");

  prism_macos_host_get_physical_size(host, &pw, &ph);
  CHECK_EQ_I32(pw, 960, "2.0x physical width == 960");
  CHECK_EQ_I32(ph, 680, "2.0x physical height == 680");
  fb_bytes = (size_t)pw * (size_t)ph * 4U;
  fb = (uint8_t *)malloc(fb_bytes);
  CHECK(fb != NULL, "alloc 2.0x fb");
  CHECK_EQ_I32(prism_macos_host_read_pixels(host, fb, fb_bytes), PRISM_OK, "read 2.0x pixels");
  int32_t red2 = 0, blue2 = 0, seam2 = -1;
  check_50_5px_boxes_zero_seam(fb, pw, ph, 2.0, &red2, &blue2, &seam2);
  CHECK(red2 > 0 && blue2 > 0, "2.0x both 50.5px boxes rendered");
  CHECK_EQ_I32(seam2, 0, "2.0x adjacent 50.5px boxes seam_pixels == 0");
  CHECK_EQ_I32(count_black_or_uninit_border_pixels(fb, pw, ph, 0, 0), 0, "2.0x zero black borders");
  free(fb);

  /* DPI hot-switch 2.0x -> 1.25x via real windowDidChangeBackingProperties: */
  int32_t ct_measures_before_125 = st.ct_measure_calls;
  int32_t bp_before_125 = st.backing_properties_change_count;
  CHECK_EQ_I32(
      prism_macos_host_trigger_backing_scale_change(host, 1.25),
      PRISM_OK,
      "DPI hot-switch 2.0x -> 1.25x ok");
  st = prism_macos_host_get_stats(host);
  CHECK_EQ_I32(prism_macos_host_get_frame_stats(host, &fstats), PRISM_OK, "1.25x frame stats");
  CHECK(st.backing_properties_change_count >= bp_before_125 + 1,
        "windowDidChangeBackingProperties fired for 2.0x -> 1.25x");
  CHECK(fstats.text_measure_calls >= 2, "1.25x DPI switch invalidated & remeasured text nodes");
  CHECK(st.ct_measure_calls >= ct_measures_before_125 + 2, "1.25x CoreText measure_calls increased >= 2");
  CHECK(prism_macos_host_find_drawn_text_id_ascii(host, "Scale: 1.25 Clicks: 0") > 0,
        "1.25x drew Scale: 1.25 Clicks: 0");

  prism_macos_host_get_physical_size(host, &pw, &ph);
  CHECK_EQ_I32(pw, 600, "1.25x physical width == 600 (480*1.25)");
  CHECK_EQ_I32(ph, 425, "1.25x physical height == 425 (340*1.25)");
  fb_bytes = (size_t)pw * (size_t)ph * 4U;
  uint8_t *fb_125_0 = (uint8_t *)malloc(fb_bytes);
  uint8_t *fb_125_1 = (uint8_t *)malloc(fb_bytes);
  CHECK(fb_125_0 != NULL && fb_125_1 != NULL, "alloc 1.25x steady-state fbs");
  CHECK_EQ_I32(prism_macos_host_read_pixels(host, fb_125_0, fb_bytes), PRISM_OK, "read 1.25x pixels");
  int32_t red125 = 0, blue125 = 0, seam125 = -1;
  check_50_5px_boxes_zero_seam(fb_125_0, pw, ph, 1.25, &red125, &blue125, &seam125);
  CHECK(red125 >= 2500 && blue125 >= 2500, "1.25x both 50.5px boxes have full expected area (~63x50 each)");
  CHECK_EQ_I32(seam125, 0, "1.25x adjacent 50.5px boxes seam_pixels == 0");
  CHECK_EQ_I32(count_black_or_uninit_border_pixels(fb_125_0, pw, ph, 0, 0), 0, "1.25x zero black borders");

  /* Steady-state recovery at 1.25x: hover, click, visual-only update MUST stay local micro-damage */
  int32_t ct_measures_steady = st.ct_measure_calls;
  CHECK_EQ_I32(prism_macos_host_send_ns_mouse_move(host, 96.0, 128.0, 0), PRISM_OK, "1.25x hover Bump");
  CHECK_EQ_I32(prism_macos_host_read_pixels(host, fb_125_1, fb_bytes), PRISM_OK, "read 1.25x hover");
  st = prism_macos_host_get_stats(host);
  CHECK_EQ_I32(prism_macos_host_get_frame_stats(host, &fstats), PRISM_OK, "1.25x hover stats");
  CHECK_EQ_I32(fstats.layout_patches, 0, "1.25x hover 0 layout patches");
  CHECK_EQ_I32(fstats.text_measure_calls, 0, "1.25x hover 0 text_measure_calls");
  CHECK_EQ_I32(st.ct_measure_calls, ct_measures_steady, "1.25x hover 0 CoreText remeasures");
  CHECK(st.last_damage_area > 0.0 && st.last_damage_area < 480.0 * 340.0 * 0.25,
        "1.25x hover strictly local micro-damage (< 25% viewport)");
  if (st.active_backend == PRISM_MACOS_BACKEND_METAL) {
    CHECK(st.last_metal_upload_pixels > 0 && st.last_metal_upload_pixels < (int64_t)(pw * ph / 4),
          "1.25x Metal hover uploaded strictly local sub-rect (< 25% texture)");
  }
  /* Non-damaged top 50.5px box band (0..600, 0..75) & far bg (300..600, 220..425) byte-for-byte unchanged */
  CHECK_EQ_I32(
      count_differing_pixels(fb_125_0, fb_125_1, pw, ph, 0, 0, pw, 75),
      0,
      "1.25x hover left top 50.5px boxes byte-for-byte unchanged");
  CHECK_EQ_I32(
      count_differing_pixels(fb_125_0, fb_125_1, pw, ph, 300, 220, pw, ph),
      0,
      "1.25x hover left far background byte-for-byte unchanged");

  /* Click Bump at 1.25x -> label updates locally, top boxes & far bg byte-for-byte unchanged */
  CHECK_EQ_I32(
      prism_macos_host_send_ns_mouse_down(host, 96.0, 128.0, PRISM_MOUSE_BUTTON_LEFT, 1, 0),
      PRISM_OK,
      "1.25x click down");
  CHECK_EQ_I32(
      prism_macos_host_send_ns_mouse_up(host, 96.0, 128.0, PRISM_MOUSE_BUTTON_LEFT, 1, 0),
      PRISM_OK,
      "1.25x click up");
  CHECK_EQ_I32(prism_macos_host_read_pixels(host, fb_125_1, fb_bytes), PRISM_OK, "read 1.25x click");
  st = prism_macos_host_get_stats(host);
  CHECK(st.last_damage_area > 0.0 && st.last_damage_area < 480.0 * 340.0 * 0.5,
        "1.25x click strictly local micro-damage");
  CHECK(prism_macos_host_find_drawn_text_id_ascii(host, "Scale: 1.25 Clicks: 1") > 0,
        "1.25x click updated label to Clicks: 1");
  CHECK_EQ_I32(
      count_differing_pixels(fb_125_0, fb_125_1, pw, ph, 0, 0, pw, 75),
      0,
      "1.25x click left top 50.5px boxes byte-for-byte unchanged");
  CHECK_EQ_I32(
      count_differing_pixels(fb_125_0, fb_125_1, pw, ph, 300, 220, pw, ph),
      0,
      "1.25x click left far background byte-for-byte unchanged");

  /* Visual-only update at 1.25x after leaving hover -> 0 layout, 0 CoreText remeasure, local micro-damage */
  CHECK_EQ_I32(prism_macos_host_send_ns_mouse_exit(host), PRISM_OK, "1.25x mouse exit");
  CHECK_EQ_I32(prism_macos_host_read_pixels(host, fb_125_0, fb_bytes), PRISM_OK, "read pre-vis 1.25x");
  int32_t ct_measures_pre_vis = prism_macos_host_get_stats(host).ct_measure_calls;
  prism_host_event_t ev_vis = prism_event_visual_only_update();
  CHECK_EQ_I32(prism_macos_host_dispatch_event(host, &ev_vis), PRISM_OK, "1.25x visual-only update");
  CHECK_EQ_I32(prism_macos_host_read_pixels(host, fb_125_1, fb_bytes), PRISM_OK, "read post-vis 1.25x");
  st = prism_macos_host_get_stats(host);
  CHECK_EQ_I32(prism_macos_host_get_frame_stats(host, &fstats), PRISM_OK, "1.25x vis stats");
  CHECK_EQ_I32(fstats.layout_patches, 0, "1.25x visual-only 0 layout patches");
  CHECK_EQ_I32(st.ct_measure_calls, ct_measures_pre_vis, "1.25x visual-only 0 CoreText remeasures");
  CHECK(st.last_damage_area > 0.0 && st.last_damage_area < 480.0 * 340.0 * 0.25,
        "1.25x visual-only strictly local micro-damage");
  CHECK_EQ_I32(
      count_differing_pixels(fb_125_0, fb_125_1, pw, ph, 0, 0, pw, 125),
      0,
      "1.25x visual-only left top boxes & label byte-for-byte unchanged");

  prism_session_diagnostics_t final_diag;
  prism_macos_host_stats_t final_stats;
  size_t leaked = prism_macos_host_destroy(host, &final_diag, &final_stats);
  free(fb_125_0);
  free(fb_125_1);

  CHECK_EQ_I32((int32_t)leaked, 0, "dpi_seam host leaked 0");
  CHECK_EQ_I32(final_diag.is_strictly_clean, 1, "dpi_seam host strictly clean");
  CHECK_EQ_I32(final_stats.ct_live_count, 0, "dpi_seam CoreText live == 0");
  CHECK_EQ_I32(final_stats.decode_errors + final_stats.raster_errors, 0, "0 decode/raster errors");

  printf("  [ok] live_resize_dpi_50_5px_seam (%s, seams=[1x:%d,2x:%d,1.25x:%d], live_resizes=%d, backing_changes=%d, ct_live=%d)\n",
         label, seam1, seam2, seam125, final_stats.delegate_did_resize_count,
         final_stats.backing_properties_change_count, final_stats.ct_live_count);
}

/* ---- Test 12: Core Goal 3 Scenarios (1) shared split-frame delete, (2) A->B->A, (3) user_tag 0-remeasure ---- */

static void test_goal3_shared_text_aba_and_user_tag_zero_remeasure_macos(void) {
  g_tests_run += 1;

  prism_macos_host_config_t cfg = prism_macos_host_default_config(PRISM_APP_KIND_LIFECYCLE_PROBE);
  cfg.logical_width = 400.0;
  cfg.logical_height = 300.0;
  cfg.scale_factor = 1.0;

  prism_macos_host_t *host = prism_macos_host_create(&cfg);
  CHECK(host != NULL, "lifecycle_probe macOS host created");
  CHECK_EQ_I32(prism_macos_host_render_frame(host), PRISM_OK, "lifecycle_probe initial render");

  int32_t s1 = prism_macos_host_find_drawn_text_id_ascii(host, "Shared Paragraph");
  int32_t aba_a = prism_macos_host_find_drawn_text_id_ascii(host, "ABA-Alpha");
  int32_t rebind_id = prism_macos_host_find_drawn_text_id_ascii(host, "Rebind-Text");
  CHECK(s1 >= 1 && aba_a >= 1 && rebind_id >= 1, "found real positive 31-bit CoreText IDs");

  /* Scenario 1: Dual-node sharing of S1 + split-frame deletion (ProbeStep 1 -> 2 -> 3) */
  prism_host_event_t ev_s1 = prism_event_probe_step(1);
  CHECK_EQ_I32(prism_macos_host_dispatch_event(host, &ev_s1), PRISM_OK, "ProbeStep(1) attach node_b");
  prism_text_holder_counts_t hc;
  CHECK(prism_macos_host_get_text_holders(host, s1, &hc) == 1, "S1 live after ProbeStep(1)");
  CHECK_EQ_I32(hc.layout_held, 1, "S1 layout_held == 1");
  CHECK_EQ_I32(hc.scene_held, 1, "S1 scene_held == 1");

  /* Verify second shared node actually rendered real CoreText glyphs at (200..380, 96..118) */
  int32_t pw = 0, ph = 0;
  prism_macos_host_get_physical_size(host, &pw, &ph);
  size_t fb_bytes = (size_t)pw * (size_t)ph * 4U;
  uint8_t *fb = (uint8_t *)malloc(fb_bytes);
  CHECK(fb != NULL, "alloc probe fb");
  CHECK_EQ_I32(prism_macos_host_read_pixels(host, fb, fb_bytes), PRISM_OK, "read step 1 pixels");
  int32_t shared_b_glyphs = count_dark_pixels(fb, pw, ph, 200, 94, 380, 122);
  CHECK(shared_b_glyphs >= 30, "second shared node rendered real CoreText glyphs using same S1");
  free(fb);

  /* ProbeStep(2): delete node_a while node_b keeps S1 -> S1 NOT retired, NOT CFReleased */
  int32_t ct_rel_before_s2 = prism_macos_host_get_stats(host).ct_release_count;
  prism_host_event_t ev_s2 = prism_event_probe_step(2);
  CHECK_EQ_I32(prism_macos_host_dispatch_event(host, &ev_s2), PRISM_OK, "ProbeStep(2) remove node_a");
  CHECK(!prism_macos_host_last_retired_contains(host, s1), "S1 NOT retired while node_b alive");
  CHECK(prism_macos_host_get_text_holders(host, s1, &hc) == 1, "S1 STILL live after first delete");
  CHECK_EQ_I32(hc.layout_held, 0, "S1 layout_held == 0 after node_a disposed");
  CHECK_EQ_I32(hc.scene_held, 1, "S1 scene_held == 1 while node_b alive");
  CHECK_EQ_I32(prism_macos_host_get_stats(host).ct_release_count, ct_rel_before_s2,
               "S1 NOT CFReleased on first split-frame delete");

  /* ProbeStep(3) with deferred ack: S1 alive before ack, physically CFReleased ONLY after ack */
  prism_macos_host_set_defer_commit(host, 1);
  prism_host_event_t ev_s3 = prism_event_probe_step(3);
  CHECK_EQ_I32(prism_macos_host_dispatch_event(host, &ev_s3), PRISM_OK, "ProbeStep(3) remove node_b");
  CHECK(prism_macos_host_last_retired_contains(host, s1), "S1 retired when last holder removed");
  CHECK(prism_macos_host_get_text_holders(host, s1, &hc) == 1, "S1 STILL live before ack");
  CHECK(hc.scene_held == 1 && hc.candidate_held >= 1, "S1 held by scene & candidate before ack");
  CHECK_EQ_I32(prism_macos_host_get_stats(host).ct_release_count, ct_rel_before_s2,
               "S1 NOT CFReleased before ack");
  CHECK_EQ_I32(prism_macos_host_commit_pending_frame(host), PRISM_OK, "commit & ack ProbeStep(3)");
  CHECK(prism_macos_host_get_text_holders(host, s1, &hc) == 0, "S1 physically destroyed after ack");
  CHECK_EQ_I32(prism_macos_host_get_stats(host).ct_release_count, ct_rel_before_s2 + 1,
               "S1 physically CFReleased exactly once after ack");
  prism_macos_host_set_defer_commit(host, 0);

  /* Scenario 2: Same-frame A -> B -> A roundtrip (ProbeStep 4) -> 0 premature CFRelease */
  int32_t ct_rel_before_aba = prism_macos_host_get_stats(host).ct_release_count;
  prism_host_event_t ev_s4 = prism_event_probe_step(4);
  CHECK_EQ_I32(prism_macos_host_dispatch_event(host, &ev_s4), PRISM_OK, "ProbeStep(4) A->B->A");
  CHECK(!prism_macos_host_last_retired_contains(host, aba_a), "ABA-Alpha NOT retired");
  CHECK(prism_macos_host_get_text_holders(host, aba_a, &hc) == 1, "ABA-Alpha remains live");
  CHECK_EQ_I32(hc.scene_held, 1, "ABA-Alpha scene_held == 1");
  CHECK_EQ_I32(prism_macos_host_get_stats(host).ct_release_count, ct_rel_before_aba,
               "0 premature CFReleases on same-frame A->B->A");

  /* Scenario 3: set_user_tag zero-remeasure rebind (ProbeStep 5) */
  int32_t ct_measures_before_rebind = prism_macos_host_get_stats(host).ct_measure_calls;
  prism_host_event_t ev_s5 = prism_event_probe_step(5);
  CHECK_EQ_I32(prism_macos_host_dispatch_event(host, &ev_s5), PRISM_OK, "ProbeStep(5) user_tag rebind");
  CHECK(!prism_macos_host_last_retired_contains(host, rebind_id), "Rebind-Text NOT retired");

  prism_frame_stats_t fstats;
  CHECK_EQ_I32(prism_macos_host_get_frame_stats(host, &fstats), PRISM_OK, "rebind frame stats");
  CHECK_EQ_I32(fstats.text_measure_calls, 0, "user_tag rebind layout text_measure_calls == 0");
  CHECK(fstats.layout_upserts >= 1, "user_tag rebind layout_upserts >= 1");
  CHECK_EQ_I32(prism_macos_host_get_stats(host).ct_measure_calls, ct_measures_before_rebind,
               "user_tag rebind CoreText measure_calls delta == 0");
  CHECK(prism_macos_host_get_text_holders(host, rebind_id, &hc) == 1, "rebind_id remains live");
  CHECK_EQ_I32(prism_macos_host_find_drawn_text_id_ascii(host, "Rebind-Text"), rebind_id,
               "same ShapedTextId preserved & drawn after user_tag rebind");

  prism_session_diagnostics_t final_diag;
  prism_macos_host_stats_t final_stats;
  size_t leaked = prism_macos_host_destroy(host, &final_diag, &final_stats);
  CHECK_EQ_I32((int32_t)leaked, 0, "lifecycle_probe leaked 0");
  CHECK_EQ_I32(final_diag.is_strictly_clean, 1, "lifecycle_probe strictly clean");
  CHECK_EQ_I32(final_stats.ct_live_count, 0, "lifecycle_probe ct_live == 0");
  CHECK_EQ_I32(final_stats.pool_violation_count, 0, "0 pool violations");

  printf("  [ok] goal3_shared_aba_user_tag_macos (s1=%d shared_b_px=%d, aba_rel_delta=0, rebind_measures=0, ct_live=%d)\n",
         s1, shared_b_glyphs, final_stats.ct_live_count);
}

/* ---- Test 13: Core Goal 3 Scenario (4) frame rejection + continued clicks auto full-viewport resync ---- */

static void test_goal3_frame_rejection_and_click_resync_macos(void) {
  g_tests_run += 1;

  prism_macos_host_config_t cfg = prism_macos_host_default_config(PRISM_APP_KIND_LIFECYCLE_PROBE);
  cfg.logical_width = 400.0;
  cfg.logical_height = 300.0;
  cfg.scale_factor = 1.0;

  prism_macos_host_t *host = prism_macos_host_create(&cfg);
  CHECK(host != NULL, "reject_resync host created");
  CHECK_EQ_I32(prism_macos_host_render_frame(host), PRISM_OK, "reject_resync initial render");

  int32_t clicks0_id = prism_macos_host_find_drawn_text_id_ascii(host, "ProbeClicks: 0");
  CHECK(clicks0_id >= 1, "found ProbeClicks: 0 ID");

  int32_t pw = 0, ph = 0;
  prism_macos_host_get_physical_size(host, &pw, &ph);
  size_t fb_bytes = (size_t)pw * (size_t)ph * 4U;
  uint8_t *fb_before = (uint8_t *)malloc(fb_bytes);
  uint8_t *fb_after_reject = (uint8_t *)malloc(fb_bytes);
  uint8_t *fb_after_resync = (uint8_t *)malloc(fb_bytes);
  CHECK(fb_before != NULL && fb_after_reject != NULL && fb_after_resync != NULL, "alloc reject fbs");

  /* Click 1 down (committed) */
  CHECK_EQ_I32(
      prism_macos_host_send_ns_mouse_down(host, 96.0, 36.0, PRISM_MOUSE_BUTTON_LEFT, 1, 0),
      PRISM_OK,
      "click 1 down");
  CHECK_EQ_I32(prism_macos_host_read_pixels(host, fb_before, fb_bytes), PRISM_OK, "read pre-reject");

  /* Click 1 up with deferred commit -> REJECT candidate frame! */
  int32_t ct_rel_before_rej = prism_macos_host_get_stats(host).ct_release_count;
  prism_macos_host_set_defer_commit(host, 1);
  CHECK_EQ_I32(
      prism_macos_host_send_ns_mouse_up(host, 96.0, 36.0, PRISM_MOUSE_BUTTON_LEFT, 1, 0),
      PRISM_OK,
      "click 1 up staged");
  CHECK(prism_macos_host_last_retired_contains(host, clicks0_id),
        "staged click 1 up proposed retiring ProbeClicks: 0");
  int32_t clicks1_id = prism_macos_host_find_drawn_text_id_ascii(host, "ProbeClicks: 1");
  CHECK(clicks1_id >= 1 && clicks1_id != clicks0_id, "staged ProbeClicks: 1 allocated");

  CHECK_EQ_I32(prism_macos_host_reject_pending_frame(host), PRISM_OK, "explicitly reject candidate");
  prism_macos_host_stats_t st = prism_macos_host_get_stats(host);
  CHECK_EQ_I32(st.rejected_frames, 1, "rejected_frames == 1");
  CHECK_EQ_I32(st.ct_release_count, ct_rel_before_rej, "reject did NOT CFRelease ProbeClicks: 0");
  prism_text_holder_counts_t hc;
  CHECK(prism_macos_host_get_text_holders(host, clicks0_id, &hc) == 1, "clicks0_id STILL live after reject");
  CHECK_EQ_I32(hc.scene_held, 1, "clicks0_id scene_held == 1 (baseline NOT advanced)");
  CHECK_EQ_I32(hc.candidate_held, 0, "candidate_held == 0 after reject");
  CHECK_EQ_I32(prism_macos_host_read_pixels(host, fb_after_reject, fb_bytes), PRISM_OK, "read post-reject");
  CHECK(memcmp(fb_before, fb_after_reject, fb_bytes) == 0, "rejected frame did NOT mutate backing pixels");

  /* Re-enable auto-commit and continue responding to real click -> automatic full-viewport resync! */
  prism_macos_host_set_defer_commit(host, 0);
  CHECK_EQ_I32(
      prism_macos_host_send_ns_mouse_down(host, 96.0, 36.0, PRISM_MOUSE_BUTTON_LEFT, 1, 0),
      PRISM_OK,
      "click 2 down resync");
  st = prism_macos_host_get_stats(host);
  CHECK(st.last_damage_area >= 400.0 * 300.0 - 1.0,
        "first frame after rejection triggered full-viewport resync");
  CHECK(prism_macos_host_last_retired_contains(host, clicks0_id),
        "resync frame retired confirmed clicks0_id");
  CHECK(prism_macos_host_last_acquired_contains(host, clicks1_id),
        "resync frame acquired clicks1_id");
  CHECK(prism_macos_host_get_text_holders(host, clicks0_id, &hc) == 0,
        "clicks0_id physically CFReleased after resync ack");

  CHECK_EQ_I32(
      prism_macos_host_send_ns_mouse_up(host, 96.0, 36.0, PRISM_MOUSE_BUTTON_LEFT, 1, 0),
      PRISM_OK,
      "click 2 up");
  CHECK(prism_macos_host_find_drawn_text_id_ascii(host, "ProbeClicks: 2") > 0,
        "continued click advanced to ProbeClicks: 2");
  CHECK_EQ_I32(prism_macos_host_read_pixels(host, fb_after_resync, fb_bytes), PRISM_OK, "read post-resync");
  CHECK(count_differing_pixels(fb_before, fb_after_resync, pw, ph, 16, 60, 220, 92) > 5,
        "backing pixels updated with ProbeClicks: 2 glyphs");

  prism_session_diagnostics_t final_diag;
  prism_macos_host_stats_t final_stats;
  size_t leaked = prism_macos_host_destroy(host, &final_diag, &final_stats);
  free(fb_before);
  free(fb_after_reject);
  free(fb_after_resync);

  CHECK_EQ_I32((int32_t)leaked, 0, "reject_resync leaked 0");
  CHECK_EQ_I32(final_diag.is_strictly_clean, 1, "reject_resync strictly clean");
  CHECK_EQ_I32(final_stats.ct_live_count, 0, "reject_resync ct_live == 0");
  CHECK_EQ_I32(final_stats.pool_violation_count, 0, "0 pool violations");

  printf("  [ok] goal3_frame_rejection_click_resync_macos (rejected=%d, full_resync=1, clicks=2, ct_live=%d)\n",
         final_stats.rejected_frames, final_stats.ct_live_count);
}

/* ---- Test 14 & 15: Core Goal 3 Scenario (5) GPU surface loss + rebuild byte-for-byte == cold render ---- */

static void test_goal3_surface_loss_recovery_cold_render_byte_exact(
    prism_macos_backend_t requested_backend,
    const char *label) {
  g_tests_run += 1;

  prism_macos_host_config_t cfg = prism_macos_host_default_config(PRISM_APP_KIND_DPI_SEAM_TEST);
  cfg.logical_width = 420.0;
  cfg.logical_height = 300.0;
  cfg.scale_factor = 1.25;
  cfg.requested_backend = requested_backend;

  /* Window A: runs normal interaction -> surface loss -> mid-flight reject -> rebuild & recovery */
  prism_macos_host_t *win_a = prism_macos_host_create(&cfg);
  CHECK(win_a != NULL, "surface_loss win_a created");
  CHECK_EQ_I32(prism_macos_host_render_frame(win_a), PRISM_OK, "win_a frame 0 ok");

  /* Click 1 + visual-only update + leave viewport */
  CHECK_EQ_I32(prism_macos_host_send_ns_mouse_move(win_a, 96.0, 128.0, 0), PRISM_OK, "win_a move 1");
  CHECK_EQ_I32(
      prism_macos_host_send_ns_mouse_down(win_a, 96.0, 128.0, PRISM_MOUSE_BUTTON_LEFT, 1, 0),
      PRISM_OK,
      "win_a down 1");
  CHECK_EQ_I32(
      prism_macos_host_send_ns_mouse_up(win_a, 96.0, 128.0, PRISM_MOUSE_BUTTON_LEFT, 1, 0),
      PRISM_OK,
      "win_a up 1");
  prism_host_event_t ev_vis = prism_event_visual_only_update();
  CHECK_EQ_I32(prism_macos_host_dispatch_event(win_a, &ev_vis), PRISM_OK, "win_a visual update");
  CHECK_EQ_I32(prism_macos_host_send_ns_mouse_exit(win_a), PRISM_OK, "win_a leave 1");

  /* Inject GPU/backing surface loss (destroys MTLTexture + CGBitmapContext) */
  CHECK_EQ_I32(prism_macos_host_inject_surface_loss(win_a), PRISM_OK, "inject surface loss");

  /* Mid-flight click 2 hits lost surface -> fails with PRISM_ERR_MACOS_SURFACE_LOST & rejects candidate */
  CHECK_EQ_I32(
      prism_macos_host_send_ns_mouse_down(win_a, 96.0, 128.0, PRISM_MOUSE_BUTTON_LEFT, 1, 0),
      PRISM_ERR_MACOS_SURFACE_LOST,
      "mid-flight down fails & rejects on lost surface");
  CHECK_EQ_I32(
      prism_macos_host_send_ns_mouse_up(win_a, 96.0, 128.0, PRISM_MOUSE_BUTTON_LEFT, 1, 0),
      PRISM_ERR_MACOS_SURFACE_LOST,
      "mid-flight up fails & rejects on lost surface");
  CHECK_EQ_I32(
      prism_macos_host_send_ns_mouse_exit(win_a),
      PRISM_ERR_MACOS_SURFACE_LOST,
      "mid-flight leave fails & rejects on lost surface");

  prism_macos_host_stats_t st_a = prism_macos_host_get_stats(win_a);
  CHECK_EQ_I32(st_a.surface_loss_count, 1, "surface_loss_count == 1");
  CHECK_EQ_I32(st_a.surface_loss_rejects, 3, "all 3 mid-flight frames cleanly rejected");
  CHECK_EQ_I32(st_a.rejected_frames, 3, "rejected_frames == 3");
  CHECK_EQ_I32(st_a.raster_errors, 0, "0 unexpected raster_errors");
  CHECK_EQ_I32(st_a.pool_violation_count, 0, "0 pool violations during surface loss");

  /* Recover surface: surface_lost -> rebuild persistent backing -> full-viewport render & ack */
  CHECK_EQ_I32(prism_macos_host_recover_surface(win_a), PRISM_OK, "recover surface ok");
  st_a = prism_macos_host_get_stats(win_a);
  CHECK_EQ_I32(st_a.surface_recovery_count, 1, "surface_recovery_count == 1");
  CHECK(st_a.last_damage_area >= 420.0 * 300.0 - 1.0, "recovery rendered full viewport");
  CHECK(prism_macos_host_find_drawn_text_id_ascii(win_a, "Scale: 1.25 Clicks: 2") > 0,
        "recovered frame drew Scale: 1.25 Clicks: 2");

  int32_t pw = 0, ph = 0;
  prism_macos_host_get_physical_size(win_a, &pw, &ph);
  size_t fb_bytes = (size_t)pw * (size_t)ph * 4U;
  uint8_t *fb_recovered = (uint8_t *)malloc(fb_bytes);
  uint8_t *fb_recovered_wire = (uint8_t *)malloc(fb_bytes);
  uint8_t *fb_cold = (uint8_t *)malloc(fb_bytes);
  CHECK(fb_recovered != NULL && fb_recovered_wire != NULL && fb_cold != NULL, "alloc recovery fbs");
  CHECK_EQ_I32(prism_macos_host_read_pixels(win_a, fb_recovered, fb_bytes), PRISM_OK, "read recovered");

  /* Verify 50.5px seam == 0 after recovery */
  int32_t rpx = 0, bpx = 0, spx = -1;
  check_50_5px_boxes_zero_seam(fb_recovered, pw, ph, 1.25, &rpx, &bpx, &spx);
  CHECK(rpx > 0 && bpx > 0 && spx == 0, "recovered 1.25x 50.5px seam_pixels == 0");

  /* Also verify Path B: surface loss + HostEvent::SurfaceLost over 56-byte wire protocol */
  CHECK_EQ_I32(prism_macos_host_inject_surface_loss(win_a), PRISM_OK, "inject 2nd surface loss");
  prism_host_event_t ev_sl = prism_event_surface_lost();
  CHECK_EQ_I32(prism_macos_host_dispatch_event(win_a, &ev_sl), PRISM_OK, "wire SurfaceLost recovery ok");
  CHECK_EQ_I32(prism_macos_host_read_pixels(win_a, fb_recovered_wire, fb_bytes), PRISM_OK, "read wire recovered");

  /* Window B: brand-new cold-rendered window brought to the exact same state */
  prism_macos_host_t *win_b = prism_macos_host_create(&cfg);
  CHECK(win_b != NULL, "cold-render win_b created");
  CHECK_EQ_I32(prism_macos_host_render_frame(win_b), PRISM_OK, "win_b frame 0");
  CHECK_EQ_I32(prism_macos_host_send_ns_mouse_move(win_b, 96.0, 128.0, 0), PRISM_OK, "win_b move 1");
  CHECK_EQ_I32(
      prism_macos_host_send_ns_mouse_down(win_b, 96.0, 128.0, PRISM_MOUSE_BUTTON_LEFT, 1, 0),
      PRISM_OK,
      "win_b down 1");
  CHECK_EQ_I32(
      prism_macos_host_send_ns_mouse_up(win_b, 96.0, 128.0, PRISM_MOUSE_BUTTON_LEFT, 1, 0),
      PRISM_OK,
      "win_b up 1");
  CHECK_EQ_I32(prism_macos_host_dispatch_event(win_b, &ev_vis), PRISM_OK, "win_b visual update");
  CHECK_EQ_I32(
      prism_macos_host_send_ns_mouse_down(win_b, 96.0, 128.0, PRISM_MOUSE_BUTTON_LEFT, 1, 0),
      PRISM_OK,
      "win_b down 2");
  CHECK_EQ_I32(
      prism_macos_host_send_ns_mouse_up(win_b, 96.0, 128.0, PRISM_MOUSE_BUTTON_LEFT, 1, 0),
      PRISM_OK,
      "win_b up 2");
  CHECK_EQ_I32(prism_macos_host_send_ns_mouse_exit(win_b), PRISM_OK, "win_b leave");
  CHECK_EQ_I32(prism_macos_host_read_pixels(win_b, fb_cold, fb_bytes), PRISM_OK, "read cold pixels");

  /* Byte-for-byte identity against cold render (0 bytes difference!) */
  CHECK(memcmp(fb_recovered, fb_cold, fb_bytes) == 0,
        "surface-loss recovered framebuffer IDENTICAL byte-for-byte to cold render (memcmp == 0)");
  CHECK(memcmp(fb_recovered_wire, fb_cold, fb_bytes) == 0,
        "wire SurfaceLost recovered framebuffer IDENTICAL byte-for-byte to cold render (memcmp == 0)");

  /* Steady-state update after recovery returns to local micro-damage */
  CHECK_EQ_I32(prism_macos_host_dispatch_event(win_a, &ev_vis), PRISM_OK, "post-recovery visual update");
  st_a = prism_macos_host_get_stats(win_a);
  CHECK(st_a.last_damage_area > 0.0 && st_a.last_damage_area < 420.0 * 300.0 * 0.25,
        "post-recovery steady-state returned to local micro-damage");

  prism_session_diagnostics_t da, db;
  prism_macos_host_stats_t fsa, fsb;
  size_t la = prism_macos_host_destroy(win_a, &da, &fsa);
  size_t lb = prism_macos_host_destroy(win_b, &db, &fsb);
  free(fb_recovered);
  free(fb_recovered_wire);
  free(fb_cold);

  CHECK_EQ_I32((int32_t)la, 0, "win_a leaked 0");
  CHECK_EQ_I32((int32_t)lb, 0, "win_b leaked 0");
  CHECK_EQ_I32(da.is_window_strictly_clean, 1, "win_a clean");
  CHECK_EQ_I32(db.is_strictly_clean, 1, "win_b & runtime clean");
  CHECK_EQ_I32(fsa.ct_live_count, 0, "win_a ct_live == 0");
  CHECK_EQ_I32(fsb.ct_live_count, 0, "win_b ct_live == 0");
  CHECK_EQ_I32(fsa.pool_violation_count + fsb.pool_violation_count, 0, "0 pool violations");

  printf("  [ok] goal3_surface_loss_cold_render_exact (%s, %dx%d %zu bytes memcmp==0, recoveries=%d, ct_live=0)\n",
         label, pw, ph, fb_bytes, fsa.surface_recovery_count);
}

/* ---- Test 16: Core Goal 3 Scenario (6) Async GPU in-flight outliving early close -> deferred CFRelease ---- */

static void test_goal3_async_gpu_in_flight_early_close_deferred_cfrelease(void) {
  g_tests_run += 1;

  prism_macos_host_config_t cfg = prism_macos_host_default_config(PRISM_APP_KIND_COUNTER);
  cfg.logical_width = 400.0;
  cfg.logical_height = 300.0;
  cfg.scale_factor = 1.0;

  prism_macos_host_t *host = prism_macos_host_create(&cfg);
  CHECK(host != NULL, "async_gpu host created");
  prism_macos_host_set_async_gpu_flight(host, 1);

  CHECK_EQ_I32(prism_macos_host_render_frame(host), PRISM_OK, "async_gpu frame 0 render & ack");
  int32_t id_count0 = prism_macos_host_find_drawn_text_id_ascii(host, "Count: 0");
  int32_t id_inc = prism_macos_host_find_drawn_text_id_ascii(host, "Increment");
  int32_t id_theme = prism_macos_host_find_drawn_text_id_ascii(host, "Theme");
  CHECK(id_count0 >= 1 && id_inc >= 1 && id_theme >= 1, "found all 3 CoreText IDs in flight");

  prism_macos_host_stats_t st = prism_macos_host_get_stats(host);
  CHECK_EQ_I32(st.active_gpu_flights, 1, "1 async GPU flight active");
  CHECK(st.ct_live_count >= 3, "at least 3 CoreText objects live");

  /* Also stage an unconfirmed candidate (click down + up -> Count: 1) WITHOUT acking before early close */
  prism_macos_host_set_defer_commit(host, 1);
  CHECK_EQ_I32(
      prism_macos_host_send_ns_mouse_down(host, 96.0, 76.0, PRISM_MOUSE_BUTTON_LEFT, 1, 0),
      PRISM_OK,
      "stage unacked down");
  CHECK_EQ_I32(
      prism_macos_host_send_ns_mouse_up(host, 96.0, 76.0, PRISM_MOUSE_BUTTON_LEFT, 1, 0),
      PRISM_OK,
      "stage unacked up");
  CHECK_EQ_I32(prism_macos_host_get_stats(host).has_staged_commit, 1, "unconfirmed candidate staged");

  /* Early window close WHILE GPU flight is still running AND unconfirmed candidate is staged */
  prism_session_diagnostics_t close_diag;
  memset(&close_diag, 0, sizeof(close_diag));
  CHECK_EQ_I32(prism_macos_host_close_window(host, &close_diag), PRISM_OK, "early window close ok");

  /* MoonBit side is IMMEDIATELY strictly clean, while CoreText objects stay alive for in-flight GPU */
  CHECK_EQ_I32(close_diag.is_window_strictly_clean, 1, "MoonBit window immediately strictly clean");
  CHECK_EQ_I32(close_diag.disposed, 1, "MoonBit window disposed == 1");
  CHECK_EQ_I32(prism_bridge_window_active_count(), 0, "0 active MoonBit windows");
  CHECK_EQ_I32(prism_bridge_runtime_is_clean(), 1, "shared DesktopRuntime immediately clean");

  st = prism_macos_host_get_stats(host);
  CHECK(st.ct_live_count >= 3, "CoreText objects stay alive (ct_live > 0) during in-flight GPU draw");
  CHECK(st.pool_active_count >= 3, "pool retains in-flight entries after early close");
  CHECK_EQ_I32(st.pool_violation_count, 0, "0 pool violations on early close");

  int32_t flight_ids[3] = {id_count0, id_inc, id_theme};
  for (int i = 0; i < 3; i++) {
    prism_text_holder_counts_t hc;
    CHECK(prism_macos_host_get_text_holders(host, flight_ids[i], &hc) == 1,
          "in-flight CoreText ID still live after early close");
    CHECK(hc.layout_held == 0 && hc.scene_held == 0 && hc.candidate_held == 0 && hc.gpu_in_flight >= 1,
          "ONLY gpu_in_flight keeps CoreText object alive");
  }

  /* GPU finishes later -> deferred CFRelease drains ct_live to 0! */
  CHECK_EQ_I32(prism_macos_host_finish_gpu_flights(host), PRISM_OK, "finish async GPU flights");
  st = prism_macos_host_get_stats(host);
  CHECK_EQ_I32(st.active_gpu_flights, 0, "0 active GPU flights left");
  CHECK_EQ_I32(st.ct_live_count, 0, "deferred CFRelease drained ct_live to 0");
  CHECK_EQ_I32(st.ct_alloc_count, st.ct_release_count, "all CoreText objects CFReleased");
  CHECK_EQ_I32(st.pool_active_count, 0, "pool active_count == 0");
  CHECK_EQ_I32(st.pool_violation_count, 0, "0 pool violations");

  prism_macos_host_stats_t final_stats;
  size_t leaked = prism_macos_host_destroy(host, NULL, &final_stats);
  CHECK_EQ_I32((int32_t)leaked, 0, "destroy leaked 0 entries");
  CHECK_EQ_I32(final_stats.ct_live_count, 0, "final ct_live == 0");

  printf("  [ok] goal3_async_gpu_early_close_deferred_cfrelease (ct_alloc=%d, ct_rel=%d, ct_live=%d, violations=0)\n",
         final_stats.ct_alloc_count, final_stats.ct_release_count, final_stats.ct_live_count);
}

int main(void) {
  @autoreleasepool {
    printf("==> Running macOS headless/offscreen native host pixel & lifecycle tests...\n");
    test_counter_app_full_pixel_sequence(PRISM_MACOS_BACKEND_AUTO, "AUTO/Metal");
    test_counter_app_full_pixel_sequence(PRISM_MACOS_BACKEND_CG, "CG-fallback");
    test_toggle_banner_root_retina_2x_direct_destroy();
    test_utf16_embedded_nul_and_emoji_coretext_pixels();
    test_overlapping_damage_rects_no_double_blend();
    test_resize_and_scale_change();
    test_coretext_y_axis_upright_orientation();
    test_close_event_and_invalid_create_boundaries();
    /* Q-02 Multi-window, Live Resize, DPI 1.0x->2.0x->1.25x seam & Core Goal 3 all 6 scenarios */
    test_multiwindow_concurrent_nswindow_isolation_and_aba_stale_handles();
    test_live_resize_dpi_hot_switch_50_5px_seam_and_micro_damage(PRISM_MACOS_BACKEND_AUTO, "AUTO/Metal");
    test_live_resize_dpi_hot_switch_50_5px_seam_and_micro_damage(PRISM_MACOS_BACKEND_CG, "CG-fallback");
    test_goal3_shared_text_aba_and_user_tag_zero_remeasure_macos();
    test_goal3_frame_rejection_and_click_resync_macos();
    test_goal3_surface_loss_recovery_cold_render_byte_exact(PRISM_MACOS_BACKEND_AUTO, "AUTO/Metal");
    test_goal3_surface_loss_recovery_cold_render_byte_exact(PRISM_MACOS_BACKEND_CG, "CG-fallback");
    test_goal3_async_gpu_in_flight_early_close_deferred_cfrelease();

    prism_bridge_rc_stats_t rc = prism_bridge_get_rc_stats();
    if (rc.moonbit_init_calls != 1) {
      fprintf(stderr, "FAIL: expected moonbit_init_calls == 1, got %lld\n", (long long)rc.moonbit_init_calls);
      g_failures += 1;
    }
    if (rc.live_bytes_count != 0 || rc.bytes_alloc_count != rc.bytes_decref_count) {
      fprintf(stderr, "FAIL: unbalanced moonbit bytes rc alloc=%lld decref=%lld live=%lld\n",
              (long long)rc.bytes_alloc_count,
              (long long)rc.bytes_decref_count,
              (long long)rc.live_bytes_count);
      g_failures += 1;
    }
    if (prism_bridge_active_session_count() != 0) {
      fprintf(stderr, "FAIL: leaked active sessions = %d\n", prism_bridge_active_session_count());
      g_failures += 1;
    }
    if (prism_bridge_window_active_count() != 0) {
      fprintf(stderr, "FAIL: leaked active windows = %d\n", prism_bridge_window_active_count());
      g_failures += 1;
    }
    if (prism_bridge_runtime_is_clean() != 1) {
      fprintf(stderr, "FAIL: shared DesktopRuntime not clean at exit\n");
      g_failures += 1;
    }
    prism_window_router_stats_t rstats = prism_bridge_window_get_router_stats();
    if (rstats.registered_windows != 0) {
      fprintf(stderr, "FAIL: leaked router registrations = %lld\n",
              (long long)rstats.registered_windows);
      g_failures += 1;
    }

    if (g_failures != 0) {
      fprintf(stderr, "MACOS_HOST_FAIL failures=%d tests=%d\n", g_failures, g_tests_run);
      return 1;
    }
    printf("MACOS_HOST_PASS tests=%d moonbit_init=%lld bytes_rc=%lld/%lld active_sessions=%d active_windows=%d runtime_clean=%d\n",
           g_tests_run,
           (long long)rc.moonbit_init_calls,
           (long long)rc.bytes_alloc_count,
           (long long)rc.bytes_decref_count,
           prism_bridge_active_session_count(),
           prism_bridge_window_active_count(),
           prism_bridge_runtime_is_clean());
    return 0;
  }
}
