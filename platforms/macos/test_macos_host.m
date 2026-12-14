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

  prism_host_event_t ev_resize = prism_event_resize(500.0, 360.0, 2.0);
  CHECK_EQ_I32(prism_macos_host_dispatch_event(host, &ev_resize), PRISM_OK, "resize 500x360@2x ok");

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

  /* Post-Close dispatch must fail with PRISM_ERR_SESSION_DISPOSED without mutating backing */
  prism_host_event_t ev_resize = prism_event_resize(640.0, 480.0, 2.0);
  CHECK_EQ_I32(
      prism_macos_host_dispatch_event(host, &ev_resize),
      PRISM_ERR_SESSION_DISPOSED,
      "post-Close Resize rejected with PRISM_ERR_SESSION_DISPOSED");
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

    if (g_failures != 0) {
      fprintf(stderr, "MACOS_HOST_FAIL failures=%d tests=%d\n", g_failures, g_tests_run);
      return 1;
    }
    printf("MACOS_HOST_PASS tests=%d moonbit_init=%lld bytes_rc=%lld/%lld active_sessions=%d\n",
           g_tests_run,
           (long long)rc.moonbit_init_calls,
           (long long)rc.bytes_alloc_count,
           (long long)rc.bytes_decref_count,
           prism_bridge_active_session_count());
    return 0;
  }
}
