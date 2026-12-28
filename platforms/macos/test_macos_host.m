#import <CoreVideo/CoreVideo.h>
#import <IOSurface/IOSurface.h>
#import <QuartzCore/QuartzCore.h>
#import <mach/mach.h>
#import <math.h>
#import <pthread.h>
#import <stdatomic.h>
#import <stdint.h>
#import <stdio.h>
#import <stdlib.h>
#import <string.h>
#import <unistd.h>

#import "prism_macos_a11y.h"
#import "prism_macos_app.h"
#import "prism_macos_host.h"
#import "prism_macos_menu.h"
#import "prism_macos_text.h"
#import "prism_macos_video.h"
#import "prism_spine_bridge.h"
#import "prism_wire.h"

static uint64_t macos_sample_process_rss_bytes(void) {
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
}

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

/* ---- Test 17 (M-02.1): CoreText cached zero-reshape caret_rect / selection_rects / hit_test_point ---- */

static void test_m02_1_coretext_zero_reshape_layout_queries(void) {
  g_tests_run += 1;

  prism_text_pool_t pool;
  prism_macos_text_engine_t engine;
  CHECK_EQ_I32(
      prism_text_pool_init(&pool, 1, prism_macos_text_destroy_callback, &engine),
      PRISM_OK,
      "init standalone text pool");
  prism_macos_text_engine_init(&engine, &pool);

  prism_text_measure_params_t params;
  memset(&params, 0, sizeof(params));
  params.font_weight = 400;
  params.font_style_tag = PRISM_FONT_STYLE_NORMAL;
  params.wrap_mode_tag = PRISM_TEXT_WRAP_WRAP;
  params.line_height_kind = PRISM_LINE_HEIGHT_NORMAL;
  params.max_lines = 0;
  params.avail_width_kind = PRISM_AVAIL_DEFINITE;
  params.avail_width_value = 400.0;
  params.avail_height_kind = PRISM_AVAIL_MAX_CONTENT;
  params.font_size = 16.0;

  /* 1. Empty string */
  prism_text_measure_result_t res_empty;
  memset(&res_empty, 0, sizeof(res_empty));
  CHECK_EQ_I32(
      prism_macos_text_measure(&engine, NULL, 0, NULL, 0, &params, &res_empty),
      PRISM_OK,
      "measure empty string");
  CHECK(res_empty.shaped_text_id >= PRISM_SHAPED_TEXT_ID_MIN, "empty shaped id valid");

  /* 2. CJK + 4-byte Emoji surrogate pair: "A你好😀B" (UTF-16 len = 6: A=0, 你=1, 好=2, 😀=3..4, B=5) */
  const uint16_t u16_mix[6] = {0x0041U, 0x4F60U, 0x597DU, 0xD83DU, 0xDE00U, 0x0042U};
  prism_text_measure_result_t res_mix;
  memset(&res_mix, 0, sizeof(res_mix));
  CHECK_EQ_I32(
      prism_macos_text_measure(&engine, u16_mix, 6, NULL, 0, &params, &res_mix),
      PRISM_OK,
      "measure CJK+Emoji string");
  CHECK(res_mix.shaped_text_id >= PRISM_SHAPED_TEXT_ID_MIN, "mix shaped id valid");
  CHECK(res_mix.width > 20.0 && res_mix.height > 10.0, "mix measured positive bounds");

  /* 3. Multi-line string with explicit newlines + CJK + Emoji: "Line0你\nLine1😀\nEnd" */
  const uint16_t u16_ml[18] = {
      'L', 'i', 'n', 'e', '0', 0x4F60U, '\n',
      'L', 'i', 'n', 'e', '1', 0xD83DU, 0xDE00U, '\n',
      'E', 'n', 'd',
  };
  prism_text_measure_result_t res_ml;
  memset(&res_ml, 0, sizeof(res_ml));
  CHECK_EQ_I32(
      prism_macos_text_measure(&engine, u16_ml, 18, NULL, 0, &params, &res_ml),
      PRISM_OK,
      "measure multi-line string");
  CHECK_EQ_I32(res_ml.line_count, 3, "multi-line has 3 lines");

  /* 3b. Soft-wrapped multi-line text (narrow avail_width, no '\n') + embedded NUL ("A\0😀") */
  prism_text_measure_params_t wrap_params = params;
  wrap_params.avail_width_value = 55.0;
  const uint16_t u16_wrap[17] = {
      'H', 'e', 'l', 'l', 'o', ' ', 'w', 'o', 'r', 'l', 'd', ' ', 'p', 'r', 'i', 's', 'm',
  };
  prism_text_measure_result_t res_wrap;
  memset(&res_wrap, 0, sizeof(res_wrap));
  CHECK_EQ_I32(
      prism_macos_text_measure(&engine, u16_wrap, 17, NULL, 0, &wrap_params, &res_wrap),
      PRISM_OK,
      "measure soft-wrapped string");
  CHECK(res_wrap.line_count >= 2, "narrow width produced >= 2 soft-wrapped lines");

  const uint16_t u16_nul[4] = {0x0041U, 0x0000U, 0xD83DU, 0xDE00U};
  prism_text_measure_result_t res_nul;
  memset(&res_nul, 0, sizeof(res_nul));
  CHECK_EQ_I32(
      prism_macos_text_measure(&engine, u16_nul, 4, NULL, 0, &params, &res_nul),
      PRISM_OK,
      "measure embedded NUL + Emoji string");

  /* Snapshot measure & alloc counters: ALL subsequent queries MUST cause ZERO reshapes! */
  int32_t measures_before = engine.stats.measure_calls;
  int32_t allocs_before = engine.stats.ct_alloc_count;

  /* Verify soft-wrap & embedded-NUL queries (0 reshapes) */
  prism_rect_t wrap_c0, wrap_cend;
  int32_t valid = 0;
  CHECK_EQ_I32(prism_macos_text_caret_rect(&engine, res_wrap.shaped_text_id, 0, &valid, &wrap_c0), PRISM_OK, "wrap c0");
  CHECK_EQ_I32(valid, 1, "wrap c0 valid");
  CHECK_EQ_I32(prism_macos_text_caret_rect(&engine, res_wrap.shaped_text_id, 17, &valid, &wrap_cend), PRISM_OK, "wrap cend");
  CHECK_EQ_I32(valid, 1, "wrap cend valid");
  CHECK(wrap_cend.y > wrap_c0.y, "soft-wrapped end caret sits on lower line (top-down +Y)");

  prism_rect_t nul_c0, nul_c2, nul_c3_mid, nul_c4;
  CHECK_EQ_I32(prism_macos_text_caret_rect(&engine, res_nul.shaped_text_id, 0, &valid, &nul_c0), PRISM_OK, "nul c0");
  CHECK_EQ_I32(prism_macos_text_caret_rect(&engine, res_nul.shaped_text_id, 2, &valid, &nul_c2), PRISM_OK, "nul c2");
  CHECK_EQ_I32(prism_macos_text_caret_rect(&engine, res_nul.shaped_text_id, 3, &valid, &nul_c3_mid), PRISM_OK, "nul c3_mid");
  CHECK_EQ_I32(prism_macos_text_caret_rect(&engine, res_nul.shaped_text_id, 4, &valid, &nul_c4), PRISM_OK, "nul c4");
  CHECK(nul_c0.x < nul_c2.x && fabs(nul_c3_mid.x - nul_c2.x) < 1e-6 && nul_c2.x < nul_c4.x,
        "embedded NUL preserved UTF-16 indexing and Emoji surrogate boundary");

  /* 1a. Empty string queries */
  prism_rect_t cr;
  CHECK_EQ_I32(
      prism_macos_text_caret_rect(&engine, res_empty.shaped_text_id, 0, &valid, &cr),
      PRISM_OK,
      "empty caret_rect ok");
  CHECK_EQ_I32(valid, 1, "empty caret valid");
  CHECK(fabs(cr.x) < 1e-6 && fabs(cr.y) < 1e-6 && cr.width > 0.0 && cr.height > 0.0,
        "empty caret at origin with positive height");

  prism_rect_t sel_buf[8];
  int32_t sel_count = -1;
  CHECK_EQ_I32(
      prism_macos_text_selection_rects(&engine, res_empty.shaped_text_id, 0, 0, sel_buf, 8, &sel_count),
      PRISM_OK,
      "empty selection_rects ok");
  CHECK_EQ_I32(sel_count, 0, "empty selection_rects count == 0");

  prism_text_hit_result_t hit;
  CHECK_EQ_I32(
      prism_macos_text_hit_test_point(&engine, res_empty.shaped_text_id, 12.0, 4.0, &valid, &hit),
      PRISM_OK,
      "empty hit_test ok");
  CHECK_EQ_I32(valid, 1, "empty hit valid");
  CHECK_EQ_I32(hit.utf16_offset, 0, "empty hit offset == 0");
  CHECK_EQ_I32(hit.line_index, 0, "empty hit line == 0");
  CHECK_EQ_I32(hit.affinity, PRISM_TEXT_AFFINITY_LEADING, "empty hit leading");

  /* 2a. CJK + Emoji caret monotonicity & surrogate boundary protection */
  prism_rect_t c0, c1, c2, c3, c4_mid, c5, c6, c_neg, c_over;
  CHECK_EQ_I32(prism_macos_text_caret_rect(&engine, res_mix.shaped_text_id, 0, &valid, &c0), PRISM_OK, "c0");
  CHECK_EQ_I32(valid, 1, "c0 valid");
  CHECK_EQ_I32(prism_macos_text_caret_rect(&engine, res_mix.shaped_text_id, 1, &valid, &c1), PRISM_OK, "c1");
  CHECK_EQ_I32(prism_macos_text_caret_rect(&engine, res_mix.shaped_text_id, 2, &valid, &c2), PRISM_OK, "c2");
  CHECK_EQ_I32(prism_macos_text_caret_rect(&engine, res_mix.shaped_text_id, 3, &valid, &c3), PRISM_OK, "c3");
  CHECK_EQ_I32(prism_macos_text_caret_rect(&engine, res_mix.shaped_text_id, 4, &valid, &c4_mid), PRISM_OK, "c4_mid");
  CHECK_EQ_I32(prism_macos_text_caret_rect(&engine, res_mix.shaped_text_id, 5, &valid, &c5), PRISM_OK, "c5");
  CHECK_EQ_I32(prism_macos_text_caret_rect(&engine, res_mix.shaped_text_id, 6, &valid, &c6), PRISM_OK, "c6");
  CHECK_EQ_I32(prism_macos_text_caret_rect(&engine, res_mix.shaped_text_id, -9, &valid, &c_neg), PRISM_OK, "c_neg");
  CHECK_EQ_I32(prism_macos_text_caret_rect(&engine, res_mix.shaped_text_id, 999, &valid, &c_over), PRISM_OK, "c_over");

  CHECK(c0.x < c1.x && c1.x < c2.x && c2.x < c3.x && c3.x < c5.x && c5.x < c6.x,
        "UTF-16 caret x strictly increasing across ASCII, CJK & Emoji");
  CHECK(fabs(c4_mid.x - c3.x) < 1e-6, "mid-surrogate offset 4 snapped down to 3 (no split)");
  CHECK(fabs(c_neg.x - c0.x) < 1e-6 && fabs(c_over.x - c6.x) < 1e-6,
        "out-of-range offsets clamped safely");

  /* 2b. Selection rects: normal, reversed, mid-surrogate snap-up, collapsed */
  CHECK_EQ_I32(
      prism_macos_text_selection_rects(&engine, res_mix.shaped_text_id, 1, 5, sel_buf, 8, &sel_count),
      PRISM_OK,
      "selection [1,5] ok");
  CHECK_EQ_I32(sel_count, 1, "single-line selection count == 1");
  CHECK(fabs(sel_buf[0].x - c1.x) < 0.01 &&
            fabs((sel_buf[0].x + sel_buf[0].width) - c5.x) < 0.01,
        "selection [1,5] matches caret[1]..caret[5]");

  prism_rect_t sel_rev[8];
  int32_t sel_rev_count = 0;
  CHECK_EQ_I32(
      prism_macos_text_selection_rects(&engine, res_mix.shaped_text_id, 5, 1, sel_rev, 8, &sel_rev_count),
      PRISM_OK,
      "reversed selection [5,1] ok");
  CHECK_EQ_I32(sel_rev_count, 1, "reversed selection count == 1");
  CHECK(fabs(sel_rev[0].x - sel_buf[0].x) < 1e-6 &&
            fabs(sel_rev[0].width - sel_buf[0].width) < 1e-6,
        "reversed selection matches forward selection");

  /* Partial surrogate ranges [3,4), [4,5), [4,3), [5,4) must expand to full Emoji [3,5) */
  const int32_t partial_pairs[4][2] = {{3, 4}, {4, 5}, {4, 3}, {5, 4}};
  for (int i = 0; i < 4; i++) {
    CHECK_EQ_I32(
        prism_macos_text_selection_rects(
            &engine, res_mix.shaped_text_id, partial_pairs[i][0], partial_pairs[i][1], sel_buf, 8, &sel_count),
        PRISM_OK,
        "surrogate partial selection ok");
    CHECK_EQ_I32(sel_count, 1, "surrogate partial selection count == 1");
    CHECK(fabs(sel_buf[0].x - c3.x) < 0.01 &&
              fabs((sel_buf[0].x + sel_buf[0].width) - c5.x) < 0.01,
          "partial surrogate selection expanded to whole Emoji cluster [3,5]");
  }

  /* DEF-03 regression: ALL collapsed ranges (including mid-surrogate [4,4), high [3,3), OOB) return 0 rects */
  const int32_t collapsed_offsets[6] = {0, 2, 3, 4, 5, 999};
  for (int i = 0; i < 6; i++) {
    int32_t off = collapsed_offsets[i];
    CHECK_EQ_I32(
        prism_macos_text_selection_rects(
            &engine, res_mix.shaped_text_id, off, off, sel_buf, 8, &sel_count),
        PRISM_OK,
        "collapsed selection ok");
    CHECK_EQ_I32(sel_count, 0, "collapsed selection (including mid-surrogate [4,4)) returns 0 rects");
  }
  CHECK_EQ_I32(
      prism_macos_text_selection_rects(&engine, res_mix.shaped_text_id, -5, -5, sel_buf, 8, &sel_count),
      PRISM_OK,
      "collapsed negative selection [-5,-5] ok");
  CHECK_EQ_I32(sel_count, 0, "collapsed negative selection [-5,-5] returns 0 rects");

  /* 2c. Hit testing across ASCII, CJK, Emoji surrogate cluster & out-of-bounds */
  double emoji_left_q = c3.x + (c5.x - c3.x) * 0.2;
  double emoji_right_q = c3.x + (c5.x - c3.x) * 0.8;
  CHECK_EQ_I32(
      prism_macos_text_hit_test_point(&engine, res_mix.shaped_text_id, emoji_left_q, c3.y + 4.0, &valid, &hit),
      PRISM_OK,
      "hit emoji left quarter");
  CHECK_EQ_I32(valid, 1, "hit emoji left valid");
  CHECK_EQ_I32(hit.utf16_offset, 3, "emoji left quarter snaps to 3 (never 4)");

  CHECK_EQ_I32(
      prism_macos_text_hit_test_point(&engine, res_mix.shaped_text_id, emoji_right_q, c3.y + 4.0, &valid, &hit),
      PRISM_OK,
      "hit emoji right quarter");
  CHECK_EQ_I32(valid, 1, "hit emoji right valid");
  CHECK_EQ_I32(hit.utf16_offset, 5, "emoji right quarter snaps to 5 (never 4)");

  CHECK_EQ_I32(
      prism_macos_text_hit_test_point(&engine, res_mix.shaped_text_id, -20.0, 2.0, &valid, &hit),
      PRISM_OK,
      "hit far left");
  CHECK_EQ_I32(hit.utf16_offset, 0, "far left clamps to 0");
  CHECK_EQ_I32(
      prism_macos_text_hit_test_point(&engine, res_mix.shaped_text_id, 500.0, 2.0, &valid, &hit),
      PRISM_OK,
      "hit far right");
  CHECK_EQ_I32(hit.utf16_offset, 6, "far right clamps to len 6");
  CHECK_EQ_I32(
      prism_macos_text_hit_test_point(&engine, res_mix.shaped_text_id, NAN, 0.0, &valid, &hit),
      PRISM_ERR_NON_FINITE_FLOAT,
      "NaN hit_test rejected with PRISM_ERR_NON_FINITE_FLOAT");

  /* 3a. Multi-line top-left Y-flip, selection retry buffer-too-small, and line hit testing */
  prism_rect_t ml_c0, ml_c1, ml_c2;
  CHECK_EQ_I32(prism_macos_text_caret_rect(&engine, res_ml.shaped_text_id, 0, &valid, &ml_c0), PRISM_OK, "ml_c0");
  CHECK_EQ_I32(prism_macos_text_caret_rect(&engine, res_ml.shaped_text_id, 7, &valid, &ml_c1), PRISM_OK, "ml_c1");
  CHECK_EQ_I32(prism_macos_text_caret_rect(&engine, res_ml.shaped_text_id, 15, &valid, &ml_c2), PRISM_OK, "ml_c2");
  CHECK(ml_c0.y < ml_c1.y && ml_c1.y < ml_c2.y,
        "multi-line top-down Y strictly increases across lines 0 < 1 < 2");

  /* Buffer-too-small retry check on 3-line selection */
  CHECK_EQ_I32(
      prism_macos_text_selection_rects(&engine, res_ml.shaped_text_id, 2, 17, sel_buf, 1, &sel_count),
      PRISM_ERR_BUFFER_TOO_SMALL,
      "3-line selection with max_rects=1 returns PRISM_ERR_BUFFER_TOO_SMALL");
  CHECK_EQ_I32(sel_count, 3, "reports exact needed rect count == 3");
  CHECK_EQ_I32(
      prism_macos_text_selection_rects(&engine, res_ml.shaped_text_id, 2, 17, sel_buf, 8, &sel_count),
      PRISM_OK,
      "3-line selection retry succeeds");
  CHECK_EQ_I32(sel_count, 3, "3-line selection returns 3 rects");
  CHECK(sel_buf[0].y < sel_buf[1].y && sel_buf[1].y < sel_buf[2].y,
        "3-line selection rects strictly ordered top-to-bottom");

  /* Clicking far right of line 0 must land before '\n' (offset 6, not line 1 offset 7) */
  CHECK_EQ_I32(
      prism_macos_text_hit_test_point(
          &engine, res_ml.shaped_text_id, 300.0, ml_c0.y + ml_c0.height * 0.5, &valid, &hit),
      PRISM_OK,
      "hit line 0 right edge");
  CHECK_EQ_I32(hit.line_index, 0, "hit line 0 index == 0");
  CHECK_EQ_I32(hit.utf16_offset, 6, "line 0 right edge lands before newline (offset 6)");

  CHECK_EQ_I32(
      prism_macos_text_hit_test_point(
          &engine, res_ml.shaped_text_id, 1.0, ml_c2.y + ml_c2.height * 0.5, &valid, &hit),
      PRISM_OK,
      "hit line 2 left edge");
  CHECK_EQ_I32(hit.line_index, 2, "hit line 2 index == 2");
  CHECK_EQ_I32(hit.utf16_offset, 15, "line 2 start offset == 15");

  /* 4. Invalid ShapedTextId returns valid=0 / count=0 safely */
  CHECK_EQ_I32(prism_macos_text_caret_rect(&engine, 999999, 0, &valid, &cr), PRISM_OK, "invalid id caret ok");
  CHECK_EQ_I32(valid, 0, "invalid id caret valid == 0");
  CHECK_EQ_I32(
      prism_macos_text_selection_rects(&engine, 999999, 0, 5, sel_buf, 8, &sel_count),
      PRISM_OK,
      "invalid id selection ok");
  CHECK_EQ_I32(sel_count, 0, "invalid id selection count == 0");
  CHECK_EQ_I32(
      prism_macos_text_hit_test_point(&engine, 999999, 10.0, 10.0, &valid, &hit),
      PRISM_OK,
      "invalid id hit ok");
  CHECK_EQ_I32(valid, 0, "invalid id hit valid == 0");

  /* 5. ZERO reshaping verified & clean CFRelease teardown */
  CHECK_EQ_I32(engine.stats.measure_calls, measures_before, "ZERO CoreText reshapes during all queries");
  CHECK_EQ_I32(engine.stats.ct_alloc_count, allocs_before, "ZERO new CoreText objects allocated during queries");
  CHECK(engine.stats.caret_rect_calls >= 14, "caret_rect queries recorded");
  CHECK(engine.stats.selection_rects_calls >= 7, "selection_rects queries recorded");
  CHECK(engine.stats.hit_test_calls >= 8, "hit_test queries recorded");

  CHECK_EQ_I32(prism_text_pool_release_layout(&pool, res_empty.shaped_text_id), PRISM_OK, "release empty");
  CHECK_EQ_I32(prism_text_pool_release_layout(&pool, res_mix.shaped_text_id), PRISM_OK, "release mix");
  CHECK_EQ_I32(prism_text_pool_release_layout(&pool, res_ml.shaped_text_id), PRISM_OK, "release ml");
  CHECK_EQ_I32(prism_text_pool_release_layout(&pool, res_wrap.shaped_text_id), PRISM_OK, "release wrap");
  CHECK_EQ_I32(prism_text_pool_release_layout(&pool, res_nul.shaped_text_id), PRISM_OK, "release nul");
  size_t leaked = prism_text_pool_deinit(&pool);
  CHECK_EQ_I32((int32_t)leaked, 0, "standalone pool leaked 0");
  CHECK_EQ_I32(engine.stats.ct_live_count, 0, "ct_live_count == 0 after release");
  CHECK_EQ_I32(engine.stats.ct_alloc_count, engine.stats.ct_release_count, "alloc == release");

  printf("  [ok] m02_1_coretext_zero_reshape_layout_queries (measures=%d, caret=%d, sel=%d, hit=%d, ct_live=%d)\n",
         engine.stats.measure_calls,
         engine.stats.caret_rect_calls,
         engine.stats.selection_rects_calls,
         engine.stats.hit_test_calls,
         engine.stats.ct_live_count);
}

/* ---- Test 18 (M-02.1): NSTextInputClient, screen Y-flip, NSPasteboard, keys, scroll, drag, 5 cursors & N-03 ---- */

static void test_m02_1_nstextinputclient_pasteboard_keys_scroll_drag_cursors(void) {
  g_tests_run += 1;

  prism_macos_host_config_t cfg = prism_macos_host_default_config(PRISM_APP_KIND_WORKSPACE);
  cfg.logical_width = 960.0;
  cfg.logical_height = 960.0; /* Tall viewport so >64 text runs are drawn in frame 0 (N-03 check) */
  cfg.scale_factor = 1.0;
  cfg.use_isolated_pasteboard = 1;

  prism_macos_host_t *host = prism_macos_host_create(&cfg);
  CHECK(host != NULL, "workspace macOS host created");

  CHECK_EQ_I32(prism_macos_host_set_window_origin(host, 120.0, 240.0), PRISM_OK, "set window origin");
  CHECK_EQ_I32(prism_macos_host_render_frame(host), PRISM_OK, "workspace frame 0 ok");

  prism_macos_host_stats_t st = prism_macos_host_get_stats(host);
  CHECK_EQ_I32(st.nswindow_created, 1, "NSWindow created");
  CHECK_EQ_I32(st.nswindow_released_when_closed, 0, "ARC safe releasedWhenClosed == NO");
  CHECK_EQ_I32(st.nsview_is_flipped, 1, "PrismHostView isFlipped == YES");
  CHECK_EQ_I32(st.nsview_conforms_text_input_client, 1, "PrismHostView conforms to <NSTextInputClient>");
  int32_t drawn_f0 = prism_macos_host_get_last_drawn_count(host);
  CHECK(drawn_f0 > 64,
        "N-03: dynamic tracked drawn IDs exceed legacy 64-entry cap without truncation");

  /* Focus row 0 editor ("Hello") */
  CHECK_EQ_I32(
      prism_macos_host_send_workspace_action(host, PRISM_WORKSPACE_ACTION_FOCUS_EDITOR, 0, 0),
      PRISM_OK,
      "focus row 0 editor");

  CHECK_EQ_I32(prism_macos_host_ime_has_marked_text(host), 0, "initially hasMarkedText == NO");
  int32_t m_loc = 0;
  int32_t m_len = 0;
  CHECK_EQ_I32(prism_macos_host_ime_marked_range(host, &m_loc, &m_len), 0, "markedRange == NSNotFound");
  int32_t s_loc = -1;
  int32_t s_len = -1;
  CHECK_EQ_I32(prism_macos_host_ime_selected_range(host, &s_loc, &s_len), 1, "selectedRange valid");
  CHECK_EQ_I32(s_loc, 5, "initial caret at end of 'Hello' (5)");
  CHECK_EQ_I32(s_len, 0, "initial selection collapsed");

  /* attributedSubstringForProposedRange: normal & INT32_MAX overflow saturation */
  uint16_t sub_buf[32];
  int32_t a_start = -1;
  int32_t a_len = -1;
  int32_t u_len = -1;
  CHECK_EQ_I32(
      prism_macos_host_ime_attributed_substring(
          host, 2, INT32_MAX, &a_start, &a_len, sub_buf, 32, &u_len),
      PRISM_OK,
      "attributedSubstring overflow saturates safely");
  CHECK_EQ_I32(a_start, 2, "actual_start == 2");
  CHECK_EQ_I32(a_len, 3, "actual_len == 3");
  CHECK_EQ_I32(u_len, 3, "utf16_len == 3");
  CHECK(sub_buf[0] == 'l' && sub_buf[1] == 'l' && sub_buf[2] == 'o', "substring == 'llo'");

  /* setMarkedText("nihao") via real NSTextInputClient method */
  const uint16_t u16_nihao[5] = {'n', 'i', 'h', 'a', 'o'};
  CHECK_EQ_I32(
      prism_macos_host_ime_set_marked_text(
          host, u16_nihao, 5, 5, 0, PRISM_IME_NO_REPLACEMENT, 0),
      PRISM_OK,
      "NSTextInputClient setMarkedText ok");
  CHECK_EQ_I32(prism_macos_host_ime_has_marked_text(host), 1, "hasMarkedText == YES");
  CHECK_EQ_I32(prism_macos_host_ime_marked_range(host, &m_loc, &m_len), 1, "markedRange valid");
  CHECK_EQ_I32(m_loc, 5, "markedRange.location == 5");
  CHECK_EQ_I32(m_len, 5, "markedRange.length == 5");

  /* Verify firstRectForCharacterRange: bottom-left screen coordinate Y-flip + scroll translation */
  prism_rect_t win_content;
  CHECK_EQ_I32(
      prism_macos_host_get_window_content_screen_rect(host, &win_content),
      PRISM_OK,
      "read NSWindow content screen rect");

  prism_ime_rect_result_t world_ime_0;
  CHECK_EQ_I32(
      prism_macos_host_query_ime_rect_for_range(host, 5, 5, &world_ime_0),
      PRISM_OK,
      "query world IME rect before scroll");
  CHECK_EQ_I32(world_ime_0.valid, 1, "world IME rect valid");
  CHECK(world_ime_0.world_rect.width > 0.0 && world_ime_0.world_rect.height > 0.0,
        "world IME rect positive size");

  prism_rect_t screen_ime_0;
  CHECK_EQ_I32(
      prism_macos_host_ime_first_rect_for_range(host, 5, 5, &a_start, &a_len, &screen_ime_0),
      PRISM_OK,
      "NSTextInputClient firstRectForCharacterRange before scroll");
  CHECK_EQ_I32(a_start, 5, "firstRect actual_start == 5");
  CHECK_EQ_I32(a_len, 5, "firstRect actual_len == 5");

  double expected_sx0 = win_content.x + world_ime_0.world_rect.x;
  double expected_sy0 =
      win_content.y + win_content.height - (world_ime_0.world_rect.y + world_ime_0.world_rect.height);
  CHECK(fabs(screen_ime_0.x - expected_sx0) < 0.05 && fabs(screen_ime_0.y - expected_sy0) < 0.05,
        "firstRectForCharacterRange exactly flips top-left world rect to macOS bottom-left screen rect");

  /* Scroll table down by 18px via genuine AppKit precise scrollWheel: -> screen Y increases by +18px */
  CHECK_EQ_I32(
      prism_macos_host_send_ns_scroll_wheel(host, 400.0, 200.0, 0.0, 18.0, 1, 0),
      PRISM_OK,
      "NS precise scrollWheel down 18px");

  prism_ime_rect_result_t world_ime_1;
  prism_rect_t screen_ime_1;
  CHECK_EQ_I32(
      prism_macos_host_query_ime_rect_for_range(host, 5, 5, &world_ime_1),
      PRISM_OK,
      "query world IME rect after scroll");
  CHECK_EQ_I32(
      prism_macos_host_ime_first_rect_for_range(host, 5, 5, &a_start, &a_len, &screen_ime_1),
      PRISM_OK,
      "firstRectForCharacterRange after scroll");
  CHECK(fabs((world_ime_0.world_rect.y - world_ime_1.world_rect.y) - 18.0) < 0.05,
        "world IME rect Y shifted up by -18px after scroll");
  CHECK(fabs((screen_ime_1.y - screen_ime_0.y) - 18.0) < 0.05,
        "macOS screen bottom-left IME rect Y shifted up by +18px after scroll");

  /* Non-precise line wheel back up (-1 line = -20px, clamped to 0) */
  CHECK_EQ_I32(
      prism_macos_host_send_ns_scroll_wheel(host, 400.0, 200.0, 0.0, -1.0, 0, 0),
      PRISM_OK,
      "NS non-precise scrollWheel up 1 line");
  prism_workspace_snapshot_t snap;
  CHECK_EQ_I32(prism_macos_host_query_workspace_snapshot(host, &snap), PRISM_OK, "query snap after wheel up");
  CHECK(fabs(snap.table_scroll_y) < 0.05, "table_scroll_y returned to 0.0 after line wheel up");

  /* insertText("你好😀") commits CJK + Emoji surrogate pair via NSTextInputClient */
  const uint16_t u16_commit[4] = {0x4F60U, 0x597DU, 0xD83DU, 0xDE00U};
  CHECK_EQ_I32(
      prism_macos_host_ime_insert_text(host, u16_commit, 4, PRISM_IME_NO_REPLACEMENT, 0),
      PRISM_OK,
      "NSTextInputClient insertText ok");
  CHECK_EQ_I32(prism_macos_host_ime_has_marked_text(host), 0, "hasMarkedText == NO after commit");
  CHECK_EQ_I32(prism_macos_host_query_workspace_snapshot(host, &snap), PRISM_OK, "query snap after commit");
  CHECK_EQ_I32(snap.editor_text_utf16_len, 9, "committed text UTF-16 len == 9 ('Hello你好😀')");

  /* characterIndexForPoint: real CoreText glyph hit inside editor & NSNotFound outside view */
  prism_rect_t screen_end_rect;
  CHECK_EQ_I32(
      prism_macos_host_ime_first_rect_for_range(host, 9, 0, &a_start, &a_len, &screen_end_rect),
      PRISM_OK,
      "firstRectForCharacterRange at offset 9 ok");
  int32_t char_idx = -1;
  CHECK_EQ_I32(
      prism_macos_host_ime_character_index_for_screen_point(
          host,
          screen_end_rect.x + 2.0,
          screen_end_rect.y + screen_end_rect.height * 0.5,
          &char_idx),
      PRISM_OK,
      "characterIndexForPoint inside view ok");
  CHECK_EQ_I32(char_idx, 9, "characterIndexForPoint at trailing edge matches offset 9");
  CHECK_EQ_I32(
      prism_macos_host_ime_character_index_for_screen_point(
          host, win_content.x - 50.0, win_content.y - 50.0, &char_idx),
      PRISM_ERR_NOT_AVAILABLE,
      "characterIndexForPoint outside view returns NSNotFound");

  /* Real NSPasteboard + Cmd+A / Cmd+C / Cmd+V / Cmd+Z via genuine AppKit NSEvent keyDown:/keyUp: */
  const uint16_t k_a[1] = {'a'};
  const uint16_t k_c[1] = {'c'};
  const uint16_t k_v[1] = {'v'};
  const uint16_t k_z[1] = {'z'};
  CHECK_EQ_I32(
      prism_macos_host_send_ns_key_down(host, 0x00, k_a, 1, k_a, 1, PRISM_MODIFIER_META, 0),
      PRISM_OK,
      "Cmd+A keyDown");
  CHECK_EQ_I32(
      prism_macos_host_send_ns_key_up(host, 0x00, k_a, 1, k_a, 1, PRISM_MODIFIER_META),
      PRISM_OK,
      "Cmd+A keyUp");
  CHECK_EQ_I32(prism_macos_host_ime_selected_range(host, &s_loc, &s_len), 1, "selectedRange after Cmd+A");
  CHECK_EQ_I32(s_loc, 0, "Cmd+A selection start == 0");
  CHECK_EQ_I32(s_len, 9, "Cmd+A selection len == 9");

  CHECK_EQ_I32(
      prism_macos_host_send_ns_key_down(host, 0x08, k_c, 1, k_c, 1, PRISM_MODIFIER_META, 0),
      PRISM_OK,
      "Cmd+C keyDown");
  uint16_t pb_buf[32];
  int32_t pb_len = 0;
  CHECK_EQ_I32(
      prism_macos_host_pasteboard_read_utf16(host, pb_buf, 32, &pb_len),
      PRISM_OK,
      "read real NSPasteboard after Cmd+C");
  CHECK_EQ_I32(pb_len, 9, "NSPasteboard holds 9 UTF-16 units ('Hello你好😀')");
  CHECK(pb_buf[5] == 0x4F60U && pb_buf[7] == 0xD83DU && pb_buf[8] == 0xDE00U,
        "NSPasteboard preserved CJK and Emoji surrogate pair");

  const uint16_t u16_paste[4] = {0xD83DU, 0xDCCBU, 'O', 'K'}; /* "📋OK" */
  CHECK_EQ_I32(
      prism_macos_host_pasteboard_write_utf16(host, u16_paste, 4),
      PRISM_OK,
      "write '📋OK' to real NSPasteboard");
  CHECK_EQ_I32(
      prism_macos_host_send_ns_key_down(host, 0x09, k_v, 1, k_v, 1, PRISM_MODIFIER_META, 0),
      PRISM_OK,
      "Cmd+V keyDown");
  CHECK_EQ_I32(prism_macos_host_query_workspace_snapshot(host, &snap), PRISM_OK, "snap after Cmd+V");
  CHECK_EQ_I32(snap.editor_text_utf16_len, 4, "editor text len == 4 after Cmd+V");
  CHECK(snap.editor_text_utf16[0] == 0xD83DU && snap.editor_text_utf16[1] == 0xDCCBU &&
            snap.editor_text_utf16[2] == 'O' && snap.editor_text_utf16[3] == 'K',
        "Cmd+V pasted '📋OK' from real NSPasteboard");

  CHECK_EQ_I32(
      prism_macos_host_send_ns_key_down(host, 0x06, k_z, 1, k_z, 1, PRISM_MODIFIER_META, 0),
      PRISM_OK,
      "Cmd+Z keyDown");
  CHECK_EQ_I32(prism_macos_host_query_workspace_snapshot(host, &snap), PRISM_OK, "snap after Cmd+Z");
  CHECK_EQ_I32(snap.editor_text_utf16_len, 9, "Cmd+Z restored 'Hello你好😀'");

  /* Explicit replacementRange + unmarkText check */
  const uint16_t u16_hi[2] = {'H', 'i'};
  CHECK_EQ_I32(
      prism_macos_host_ime_set_marked_text(host, u16_hi, 2, 2, 0, 0, 5),
      PRISM_OK,
      "setMarkedText with explicit replacementRange (0,5)");
  CHECK_EQ_I32(prism_macos_host_ime_unmark_text(host), PRISM_OK, "unmarkText ok");
  CHECK_EQ_I32(prism_macos_host_ime_has_marked_text(host), 0, "unmarkText cleared marked state");
  CHECK_EQ_I32(prism_macos_host_query_workspace_snapshot(host, &snap), PRISM_OK, "snap after unmark");
  CHECK_EQ_I32(snap.editor_text_utf16_len, 6, "explicit replacement replaced 'Hello' with 'Hi' -> 'Hi你好😀'");

  /* Cross-edge SplitPane drag with negative X coordinate + NSWindowDidResignKey capture cancel */
  CHECK_EQ_I32(prism_macos_host_send_ns_mouse_move(host, 224.0, 200.0, 0), PRISM_OK, "hover divider");
  st = prism_macos_host_get_stats(host);
  CHECK_EQ_I32(st.current_cursor_kind, PRISM_CURSOR_RESIZE_EW, "divider hover cursor ResizeEW");
  CHECK_EQ_I32(st.nscursor_matches_kind, 1, "NSCursor matches resizeLeftRightCursor");

  CHECK_EQ_I32(
      prism_macos_host_send_ns_mouse_down(host, 224.0, 200.0, PRISM_MOUSE_BUTTON_LEFT, 1, 0),
      PRISM_OK,
      "mouseDown on divider");
  st = prism_macos_host_get_stats(host);
  CHECK_EQ_I32(st.has_pointer_capture, 1, "pointer capture active on divider drag");

  CHECK_EQ_I32(
      prism_macos_host_send_ns_mouse_drag(host, -40.0, 200.0, PRISM_MOUSE_BUTTON_LEFT, 0),
      PRISM_OK,
      "mouseDragged to negative x=-40");
  CHECK_EQ_I32(prism_macos_host_query_workspace_snapshot(host, &snap), PRISM_OK, "snap after drag");
  CHECK(fabs(snap.split_first_size - 120.0) < 0.05, "cross-edge drag clamped split_first_size to min 120.0");

  CHECK_EQ_I32(prism_macos_host_trigger_resign_key(host), PRISM_OK, "resignKey cancels capture");
  st = prism_macos_host_get_stats(host);
  CHECK_EQ_I32(st.has_pointer_capture, 0, "capture cleared after windowDidResignKey");

  /* Verify all 5 NSCursor kinds map cleanly */
  const int32_t all_cursors[5] = {
      PRISM_CURSOR_ARROW,
      PRISM_CURSOR_POINTING_HAND,
      PRISM_CURSOR_IBEAM,
      PRISM_CURSOR_RESIZE_EW,
      PRISM_CURSOR_RESIZE_NS,
  };
  for (int i = 0; i < 5; i++) {
    CHECK_EQ_I32(prism_macos_host_apply_cursor_for_test(host, all_cursors[i]), PRISM_OK, "apply cursor");
    st = prism_macos_host_get_stats(host);
    CHECK_EQ_I32(st.current_cursor_kind, all_cursors[i], "cursor kind matches");
    CHECK_EQ_I32(st.nscursor_matches_kind, 1, "NSCursor singleton matches kind");
  }

  st = prism_macos_host_get_stats(host);
  CHECK(st.ct_caret_rect_calls > 0 && st.ct_selection_rects_calls > 0,
        "CoreText synchronous caret & selection queries ran live");
  CHECK(st.clipboard_write_calls >= 1 && st.clipboard_read_calls >= 1,
        "real NSPasteboard write & read callbacks ran live");
  CHECK(st.ns_key_events_handled >= 5 && st.ns_scroll_events_handled >= 2 &&
            st.ns_ime_events_handled >= 4,
        "keyDown/scrollWheel/NSTextInputClient handlers all exercised");

  /* Strict zero-leak teardown */
  prism_session_diagnostics_t final_diag;
  prism_macos_host_stats_t final_stats;
  memset(&final_diag, 0, sizeof(final_diag));
  memset(&final_stats, 0, sizeof(final_stats));
  size_t leaked = prism_macos_host_destroy(host, &final_diag, &final_stats);
  CHECK_EQ_I32((int32_t)leaked, 0, "workspace host pool leaked 0");
  CHECK_EQ_I32(final_diag.is_strictly_clean, 1, "workspace session strictly clean");
  CHECK_EQ_I32(final_diag.focus_clean, 1, "focus_clean == 1");
  CHECK_EQ_I32(final_diag.registered_editors, 0, "registered_editors == 0");
  CHECK_EQ_I32(final_stats.ct_live_count, 0, "ct_live_count == 0");
  CHECK_EQ_I32(final_stats.ct_alloc_count, final_stats.ct_release_count, "ct_alloc == ct_release");

  printf("  [ok] m02_1_nstextinputclient_pasteboard_keys_scroll_drag_cursors (drawn_f0=%d, ime=%d, keys=%d, scroll=%d, ct_live=%d)\n",
         drawn_f0,
         final_stats.ns_ime_events_handled,
         final_stats.ns_key_events_handled,
         final_stats.ns_scroll_events_handled,
         final_stats.ct_live_count);
}

/* ---- Test 19 (M-02.1 DEF-04): AppKit Ctrl+<key> control codes must NOT hijack special keys ---- */

static int u16_equals_ascii(const uint16_t *u16, int32_t len, const char *ascii) {
  size_t alen = strlen(ascii);
  if (len < 0 || (size_t)len != alen) {
    return 0;
  }
  for (size_t i = 0; i < alen; i++) {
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
  if (actual_len != expected_len || actual_len < 0) {
    return 0;
  }
  if (actual_len == 0) {
    return 1;
  }
  return memcmp(actual, expected, (size_t)actual_len * sizeof(uint16_t)) == 0;
}

static int32_t count_color_near_pixels(
    const uint8_t *rgba,
    int32_t width,
    int32_t height,
    int32_t x0,
    int32_t y0,
    int32_t x1,
    int32_t y1,
    uint8_t r,
    uint8_t g,
    uint8_t b,
    int tol) {
  if (x0 < 0) x0 = 0;
  if (y0 < 0) y0 = 0;
  if (x1 > width) x1 = width;
  if (y1 > height) y1 = height;
  int32_t count = 0;
  for (int32_t y = y0; y < y1; y++) {
    for (int32_t x = x0; x < x1; x++) {
      uint8_t px[4];
      sample_pixel(rgba, width, height, x, y, px);
      if (color_near(px, r, g, b, tol)) {
        count += 1;
      }
    }
  }
  return count;
}

static void test_m02_1_def04_ctrl_control_chars_do_not_hijack_special_keys(void) {
  g_tests_run += 1;

  prism_macos_host_config_t cfg = prism_macos_host_default_config(PRISM_APP_KIND_WORKSPACE);
  cfg.logical_width = 960.0;
  cfg.logical_height = 700.0;
  cfg.scale_factor = 1.0;
  cfg.use_isolated_pasteboard = 1;

  prism_macos_host_t *host = prism_macos_host_create(&cfg);
  CHECK(host != NULL, "workspace host created for DEF-04 regression");
  CHECK_EQ_I32(prism_macos_host_render_frame(host), PRISM_OK, "frame 0 ok");

  /* Focus row 0 editor ("Hello") */
  CHECK_EQ_I32(
      prism_macos_host_send_workspace_action(host, PRISM_WORKSPACE_ACTION_FOCUS_EDITOR, 0, 0),
      PRISM_OK,
      "focus editor-row-0");

  prism_workspace_snapshot_t snap;
  CHECK_EQ_I32(prism_macos_host_query_workspace_snapshot(host, &snap), PRISM_OK, "snap initial");
  CHECK(u16_equals_ascii(snap.editor_text_utf16, snap.editor_text_utf16_len, "Hello"),
        "initial editor text == 'Hello'");
  CHECK(u16_equals_ascii(snap.focused_key_utf16, snap.focused_key_utf16_len, "editor-row-0"),
        "initial focused_key == 'editor-row-0'");

  /* Send all 8 colliding AppKit Ctrl+<key> control codes on focused editor: none may delete/tab/enter/escape */
  const struct {
    uint16_t key_code;
    uint16_t ctrl_char;
    uint16_t base_char;
    int32_t mods;
    const char *label;
  } ctrl_cases[8] = {
      {0x04, 0x0008U, 'h', PRISM_MODIFIER_CTRL, "Ctrl+H (0x08 vs Backspace)"},
      {0x2C, 0x007FU, '?', PRISM_MODIFIER_CTRL | PRISM_MODIFIER_SHIFT, "Ctrl+? (0x7F vs Backspace)"},
      {0x22, 0x0009U, 'i', PRISM_MODIFIER_CTRL, "Ctrl+I (0x09 vs Tab)"},
      {0x10, 0x0019U, 'y', PRISM_MODIFIER_CTRL, "Ctrl+Y (0x19 vs BackTab)"},
      {0x08, 0x0003U, 'c', PRISM_MODIFIER_CTRL, "Ctrl+C (0x03 vs Keypad Enter)"},
      {0x26, 0x000AU, 'j', PRISM_MODIFIER_CTRL, "Ctrl+J (0x0A vs Enter)"},
      {0x2E, 0x000DU, 'm', PRISM_MODIFIER_CTRL, "Ctrl+M (0x0D vs Enter)"},
      {0x21, 0x001BU, '[', PRISM_MODIFIER_CTRL, "Ctrl+[ (0x1B vs Escape)"},
  };
  for (int i = 0; i < 8; i++) {
    uint16_t c = ctrl_cases[i].ctrl_char;
    uint16_t b = ctrl_cases[i].base_char;
    CHECK_EQ_I32(
        prism_macos_host_send_ns_key_down(
            host, ctrl_cases[i].key_code, &c, 1, &b, 1, ctrl_cases[i].mods, 0),
        PRISM_OK,
        ctrl_cases[i].label);
    CHECK_EQ_I32(
        prism_macos_host_send_ns_key_up(
            host, ctrl_cases[i].key_code, &c, 1, &b, 1, ctrl_cases[i].mods),
        PRISM_OK,
        ctrl_cases[i].label);
    CHECK_EQ_I32(prism_macos_host_query_workspace_snapshot(host, &snap), PRISM_OK, "snap after ctrl key");
    CHECK_EQ_I32(snap.editor_text_utf16_len, 5, "DEF-04: Ctrl+<key> did NOT delete characters from 'Hello'");
    CHECK(u16_equals_ascii(snap.focused_key_utf16, snap.focused_key_utf16_len, "editor-row-0"),
          "DEF-04: Ctrl+<key> did NOT move focus off editor-row-0");
  }

  /* Positive control: genuine Backspace, Tab, Shift+Tab (BackTab 0x0019) & empty chars_ign fallback still work */
  const uint16_t ch_bs[1] = {0x007FU};
  CHECK_EQ_I32(prism_macos_host_send_ns_key_down(host, 0x33, ch_bs, 1, ch_bs, 1, 0, 0), PRISM_OK, "real Backspace");
  CHECK_EQ_I32(prism_macos_host_query_workspace_snapshot(host, &snap), PRISM_OK, "snap after Backspace");
  CHECK(u16_equals_ascii(snap.editor_text_utf16, snap.editor_text_utf16_len, "Hell"),
        "real Backspace deleted 'o' -> 'Hell'");

  const uint16_t ch_tab[1] = {'\t'};
  const uint16_t ch_backtab[1] = {0x0019U};
  CHECK_EQ_I32(prism_macos_host_send_ns_key_down(host, 0x30, ch_tab, 1, ch_tab, 1, 0, 0), PRISM_OK, "real Tab");
  CHECK_EQ_I32(prism_macos_host_query_workspace_snapshot(host, &snap), PRISM_OK, "snap after Tab");
  CHECK(!u16_equals_ascii(snap.focused_key_utf16, snap.focused_key_utf16_len, "editor-row-0"),
        "real Tab moved focus forward");

  CHECK_EQ_I32(
      prism_macos_host_send_ns_key_down(host, 0x30, ch_backtab, 1, ch_backtab, 1, PRISM_MODIFIER_SHIFT, 0),
      PRISM_OK,
      "real Shift+Tab BackTab (0x0019)");
  CHECK_EQ_I32(prism_macos_host_query_workspace_snapshot(host, &snap), PRISM_OK, "snap after BackTab");
  CHECK(u16_equals_ascii(snap.focused_key_utf16, snap.focused_key_utf16_len, "editor-row-0"),
        "real Shift+Tab BackTab restored focus to editor-row-0");

  /* Open modal FocusTrap dialog and verify Ctrl+C/J/M/[/I/Y do NOT confirm, close, or escape trap */
  CHECK_EQ_I32(
      prism_macos_host_send_workspace_action(host, PRISM_WORKSPACE_ACTION_OPEN_MODAL, 0, 0),
      PRISM_OK,
      "open modal dialog");
  CHECK_EQ_I32(prism_macos_host_query_workspace_snapshot(host, &snap), PRISM_OK, "snap modal open");
  CHECK_EQ_I32(snap.modal_open, 1, "modal_open == 1");
  CHECK_EQ_I32(snap.modal_confirm_count, 0, "modal_confirm_count == 0");
  CHECK(u16_equals_ascii(snap.focused_key_utf16, snap.focused_key_utf16_len, "modal-confirm"),
        "modal initial focus == modal-confirm");

  for (int i = 0; i < 8; i++) {
    uint16_t c = ctrl_cases[i].ctrl_char;
    uint16_t b = ctrl_cases[i].base_char;
    CHECK_EQ_I32(
        prism_macos_host_send_ns_key_down(
            host, ctrl_cases[i].key_code, &c, 1, &b, 1, ctrl_cases[i].mods, 0),
        PRISM_OK,
        "modal ctrl key");
    CHECK_EQ_I32(prism_macos_host_query_workspace_snapshot(host, &snap), PRISM_OK, "snap modal after ctrl");
    CHECK_EQ_I32(snap.modal_open, 1, "DEF-04: Ctrl+<key> did NOT close modal dialog");
    CHECK_EQ_I32(snap.modal_confirm_count, 0, "DEF-04: Ctrl+<key> did NOT confirm modal dialog");
    CHECK(u16_equals_ascii(snap.focused_key_utf16, snap.focused_key_utf16_len, "modal-confirm"),
          "DEF-04: Ctrl+<key> did NOT move focus inside modal");
  }

  /* Positive control on modal: real Escape dismisses, Keypad Enter & Return confirm */
  const uint16_t ch_esc[1] = {0x001BU};
  CHECK_EQ_I32(prism_macos_host_send_ns_key_down(host, 0x35, ch_esc, 1, ch_esc, 1, 0, 0), PRISM_OK, "real Escape");
  CHECK_EQ_I32(prism_macos_host_query_workspace_snapshot(host, &snap), PRISM_OK, "snap after Escape");
  CHECK_EQ_I32(snap.modal_open, 0, "real Escape closed modal");
  CHECK_EQ_I32(snap.modal_confirm_count, 0, "Escape did not increment confirm count");

  /* Re-open modal -> real Keypad Enter (keyCode=0x4C, chars_ign=0x0003) confirms */
  CHECK_EQ_I32(
      prism_macos_host_send_workspace_action(host, PRISM_WORKSPACE_ACTION_OPEN_MODAL, 0, 0),
      PRISM_OK,
      "reopen modal for Keypad Enter");
  const uint16_t ch_kp_enter[1] = {0x0003U};
  CHECK_EQ_I32(
      prism_macos_host_send_ns_key_down(host, 0x4C, ch_kp_enter, 1, ch_kp_enter, 1, 0, 0),
      PRISM_OK,
      "real Keypad Enter");
  CHECK_EQ_I32(prism_macos_host_query_workspace_snapshot(host, &snap), PRISM_OK, "snap after Keypad Enter");
  CHECK_EQ_I32(snap.modal_open, 0, "real Keypad Enter closed modal");
  CHECK_EQ_I32(snap.modal_confirm_count, 1, "real Keypad Enter confirmed modal (count=1)");

  /* Re-open modal -> real Return (keyCode=0x24, chars_ign='\r') confirms */
  CHECK_EQ_I32(
      prism_macos_host_send_workspace_action(host, PRISM_WORKSPACE_ACTION_OPEN_MODAL, 0, 0),
      PRISM_OK,
      "reopen modal for Return");
  const uint16_t ch_ret[1] = {'\r'};
  CHECK_EQ_I32(prism_macos_host_send_ns_key_down(host, 0x24, ch_ret, 1, ch_ret, 1, 0, 0), PRISM_OK, "real Return");
  CHECK_EQ_I32(prism_macos_host_query_workspace_snapshot(host, &snap), PRISM_OK, "snap after Return");
  CHECK_EQ_I32(snap.modal_open, 0, "real Return closed modal");
  CHECK_EQ_I32(snap.modal_confirm_count, 2, "real Return confirmed modal (count=2)");

  /* Synthetic fallback: empty charactersIgnoringModifiers with non-empty characters="\t" still maps to Tab */
  CHECK_EQ_I32(
      prism_macos_host_send_workspace_action(host, PRISM_WORKSPACE_ACTION_FOCUS_EDITOR, 0, 0),
      PRISM_OK,
      "refocus editor-row-0");
  const uint16_t empty_u16[1] = {0};
  CHECK_EQ_I32(
      prism_macos_host_send_ns_key_down(host, 0x00, ch_tab, 1, empty_u16, 0, 0, 0),
      PRISM_OK,
      "synthetic fallback Tab with empty charsIgnoringModifiers");
  CHECK_EQ_I32(prism_macos_host_query_workspace_snapshot(host, &snap), PRISM_OK, "snap after synthetic Tab");
  CHECK(!u16_equals_ascii(snap.focused_key_utf16, snap.focused_key_utf16_len, "editor-row-0"),
        "synthetic fallback Tab moved focus forward");

  prism_session_diagnostics_t final_diag;
  prism_macos_host_stats_t final_stats;
  memset(&final_diag, 0, sizeof(final_diag));
  memset(&final_stats, 0, sizeof(final_stats));
  size_t leaked = prism_macos_host_destroy(host, &final_diag, &final_stats);
  CHECK_EQ_I32((int32_t)leaked, 0, "DEF-04 test pool leaked 0");
  CHECK_EQ_I32(final_diag.is_strictly_clean, 1, "DEF-04 test strictly clean");
  CHECK_EQ_I32(final_stats.ct_live_count, 0, "DEF-04 test ct_live == 0");

  printf("  [ok] m02_1_def04_ctrl_control_chars_do_not_hijack_special_keys (confirm=%d, ct_live=%d)\n",
         snap.modal_confirm_count,
         final_stats.ct_live_count);
}

/* ---- Test 20 (M-02.2): Workspace 24-event deterministic trajectory parity with VirtualHost & C11 ---- */

static void test_m02_2_workspace_deterministic_replay_parity(void) {
  g_tests_run += 1;

  prism_macos_host_config_t cfg = prism_macos_host_default_config(PRISM_APP_KIND_WORKSPACE);
  cfg.logical_width = 960.0;
  cfg.logical_height = 600.0;
  cfg.scale_factor = 1.0;
  cfg.requested_backend = PRISM_MACOS_BACKEND_AUTO;
  cfg.use_isolated_pasteboard = 1;

  prism_macos_host_t *host = prism_macos_host_create(&cfg);
  CHECK(host != NULL, "create macOS workspace host for deterministic parity replay");
  CHECK_EQ_I32(prism_macos_host_render_frame(host), PRISM_OK, "initial workspace render ok");

  prism_workspace_snapshot_t s0;
  CHECK_EQ_I32(prism_macos_host_query_workspace_snapshot(host, &s0), PRISM_OK, "query s0");
  CHECK_EQ_I32(s0.valid, 1, "s0 valid");
  CHECK(fabs(s0.split_first_size - 220.0) < 0.01, "s0 split_first_size == 220.0");
  CHECK_EQ_I32(s0.tree_visible_count, 11, "s0 tree_visible_count == 11");
  CHECK_EQ_I32(s0.table_item_count, 100000, "s0 table_item_count == 100000");
  CHECK(s0.table_mounted_count > 0 && s0.table_mounted_count <= 25, "s0 100k mounted bounded <= 25");
  CHECK_EQ_I32(s0.table_pinned_count, 1, "s0 table_pinned_count == 1");
  CHECK(u16_equals_ascii(s0.editor_text_utf16, s0.editor_text_utf16_len, "Hello"), "s0 editor == Hello");

  /* Exact 24-event workspace_core_trajectory() routed through genuine AppKit/NSTextInputClient/NSPasteboard */
  const uint16_t u16_marked[4] = {0x4E2DU, 0x6587U, 0x62FCU, 0x97F3U}; /* 中文拼音 */
  const uint16_t u16_world[2] = {0x4E16U, 0x754CU};                   /* 世界 */
  const uint16_t u16_rocket[2] = {0xD83DU, 0xDE80U};                  /* 🚀 */
  const uint16_t u16_end[1] = {0xF72BU};                              /* NSEndFunctionKey */
  const uint16_t u16_tab[1] = {'\t'};
  const uint16_t u16_ret[1] = {'\r'};
  const uint16_t u16_a[1] = {'a'};
  const uint16_t u16_c[1] = {'c'};
  const uint16_t u16_v[1] = {'v'};
  const uint16_t u16_z[1] = {'z'};
  const uint16_t u16_expected_final[9] = {
      0x0048U, 0x0065U, 0x006CU, 0x006CU, 0x006FU,
      0x4E16U, 0x754CU, 0xD83DU, 0xDE80U}; /* Hello世界🚀 */

  /* 0..4: SplitPane drag off-window negative X then wider then release */
  CHECK_EQ_I32(prism_macos_host_send_ns_mouse_move(host, 224.0, 200.0, 0), PRISM_OK, "traj[0] move divider");
  CHECK_EQ_I32(prism_macos_host_send_ns_mouse_down(host, 224.0, 200.0, PRISM_MOUSE_BUTTON_LEFT, 1, 0), PRISM_OK, "traj[1] down divider");
  CHECK_EQ_I32(prism_macos_host_send_ns_mouse_drag(host, -40.0, 200.0, PRISM_MOUSE_BUTTON_LEFT, 0), PRISM_OK, "traj[2] drag neg X");
  CHECK_EQ_I32(prism_macos_host_send_ns_mouse_drag(host, 320.0, 200.0, PRISM_MOUSE_BUTTON_LEFT, 0), PRISM_OK, "traj[3] drag 320");
  CHECK_EQ_I32(prism_macos_host_send_ns_mouse_up(host, 320.0, 200.0, PRISM_MOUSE_BUTTON_LEFT, 1, 0), PRISM_OK, "traj[4] up 320");
  /* 5..7: Reset split, expand tree node 2, focus editor row 0 */
  CHECK_EQ_I32(prism_macos_host_send_workspace_action(host, PRISM_WORKSPACE_ACTION_RESET_SPLIT, 0, 0), PRISM_OK, "traj[5] reset split");
  CHECK_EQ_I32(prism_macos_host_send_workspace_action(host, PRISM_WORKSPACE_ACTION_TOGGLE_TREE_NODE, 2, 0), PRISM_OK, "traj[6] toggle tree");
  CHECK_EQ_I32(prism_macos_host_send_workspace_action(host, PRISM_WORKSPACE_ACTION_FOCUS_EDITOR, 0, 0), PRISM_OK, "traj[7] focus editor");
  /* 8..9: End + NSTextInputClient setMarkedText("中文拼音", sub_sel=[0,2)) */
  CHECK_EQ_I32(prism_macos_host_send_ns_key_down(host, 0x77, u16_end, 1, u16_end, 1, 0, 0), PRISM_OK, "traj[8] End");
  CHECK_EQ_I32(prism_macos_host_ime_set_marked_text(host, u16_marked, 4, 0, 2, PRISM_IME_NO_REPLACEMENT, 0), PRISM_OK, "traj[9] setMarkedText");
  /* 10..12: Same-key Reorder 0->2 + scroll offscreen to 5000 + scroll back to 0 */
  CHECK_EQ_I32(prism_macos_host_send_workspace_action(host, PRISM_WORKSPACE_ACTION_REORDER_ROWS, 0, 2), PRISM_OK, "traj[10] reorder 0->2");
  CHECK_EQ_I32(prism_macos_host_send_workspace_action(host, PRISM_WORKSPACE_ACTION_SCROLL_TABLE_TO_ROW, 5000, 0), PRISM_OK, "traj[11] scroll 5000");
  CHECK_EQ_I32(prism_macos_host_send_workspace_action(host, PRISM_WORKSPACE_ACTION_SCROLL_TABLE_TO_ROW, 0, 0), PRISM_OK, "traj[12] scroll 0");
  /* 13..14: Commit Chinese "世界" + 4-byte Emoji "🚀" */
  CHECK_EQ_I32(prism_macos_host_ime_insert_text(host, u16_world, 2, PRISM_IME_NO_REPLACEMENT, 0), PRISM_OK, "traj[13] insert 世界");
  CHECK_EQ_I32(prism_macos_host_ime_insert_text(host, u16_rocket, 2, PRISM_IME_NO_REPLACEMENT, 0), PRISM_OK, "traj[14] insert 🚀");
  /* 15..19: Cmd+A -> Cmd+C -> End -> Cmd+V -> Cmd+Z via real NSPasteboard */
  CHECK_EQ_I32(prism_macos_host_send_ns_key_down(host, 0x00, u16_a, 1, u16_a, 1, PRISM_MODIFIER_META, 0), PRISM_OK, "traj[15] Cmd+A");
  CHECK_EQ_I32(prism_macos_host_send_ns_key_down(host, 0x08, u16_c, 1, u16_c, 1, PRISM_MODIFIER_META, 0), PRISM_OK, "traj[16] Cmd+C");
  CHECK_EQ_I32(prism_macos_host_send_ns_key_down(host, 0x77, u16_end, 1, u16_end, 1, 0, 0), PRISM_OK, "traj[17] End");
  CHECK_EQ_I32(prism_macos_host_send_ns_key_down(host, 0x09, u16_v, 1, u16_v, 1, PRISM_MODIFIER_META, 0), PRISM_OK, "traj[18] Cmd+V");
  CHECK_EQ_I32(prism_macos_host_send_ns_key_down(host, 0x06, u16_z, 1, u16_z, 1, PRISM_MODIFIER_META, 0), PRISM_OK, "traj[19] Cmd+Z");
  /* 20..23: Open modal FocusTrap, Tab twice (trapped), Enter confirms */
  CHECK_EQ_I32(prism_macos_host_send_workspace_action(host, PRISM_WORKSPACE_ACTION_OPEN_MODAL, 0, 0), PRISM_OK, "traj[20] open modal");
  CHECK_EQ_I32(prism_macos_host_send_ns_key_down(host, 0x30, u16_tab, 1, u16_tab, 1, 0, 0), PRISM_OK, "traj[21] Tab 1");
  CHECK_EQ_I32(prism_macos_host_send_ns_key_down(host, 0x30, u16_tab, 1, u16_tab, 1, 0, 0), PRISM_OK, "traj[22] Tab 2");
  CHECK_EQ_I32(prism_macos_host_send_ns_key_down(host, 0x24, u16_ret, 1, u16_ret, 1, 0, 0), PRISM_OK, "traj[23] Return");

  prism_workspace_snapshot_t snap;
  prism_interaction_state_t ist;
  CHECK_EQ_I32(prism_macos_host_query_workspace_snapshot(host, &snap), PRISM_OK, "query final snapshot");
  CHECK_EQ_I32(prism_macos_host_query_interaction_state(host, &ist), PRISM_OK, "query final interaction state");

  /* Field-by-field parity with VirtualHost (src/app/workspace_test.mbt) & C11 (test_c11_roundtrip.c Test 18) */
  CHECK_EQ_I32(snap.valid, 1, "snapshot valid == 1");
  CHECK(fabs(snap.split_first_size - 220.0) < 0.01, "split_first_size == 220.0");
  CHECK_EQ_I32(snap.tree_visible_count, 24, "tree_visible_count == 24");
  CHECK_EQ_I32(snap.table_item_count, 100000, "table_item_count == 100000");
  CHECK(snap.table_mounted_count > 0 && snap.table_mounted_count <= 25, "100k table_mounted_count bounded <= 25");
  CHECK_EQ_I32(snap.table_pinned_count, 1, "table_pinned_count == 1");
  CHECK(fabs(snap.table_scroll_y - 0.0) < 0.01, "table_scroll_y == 0.0");
  CHECK_EQ_I32(snap.active_row_key, 0, "active_row_key == 0");
  CHECK_EQ_I32(snap.active_row_index, 2, "active_row_index == 2");
  CHECK_EQ_I32(snap.active_row_mount_count, 1, "active_row_mount_count == 1 (zero unmount)");
  CHECK(u16_equals_ascii(snap.focused_key_utf16, snap.focused_key_utf16_len, "editor-row-0"), "focused_key == editor-row-0");
  CHECK(u16_equals_units(snap.editor_text_utf16, snap.editor_text_utf16_len, u16_expected_final, 9), "editor_text == Hello世界🚀");
  CHECK(u16_equals_units(snap.editor_committed_utf16, snap.editor_committed_utf16_len, u16_expected_final, 9), "editor_committed_text == Hello世界🚀");
  CHECK_EQ_I32(snap.editor_marked_utf16_len, 0, "editor_marked_text empty");
  CHECK_EQ_I32(snap.editor_sel_start, 9, "editor_sel_start == 9");
  CHECK_EQ_I32(snap.editor_sel_end, 9, "editor_sel_end == 9");
  CHECK_EQ_I32(snap.editor_has_marked, 0, "editor_has_marked == 0");
  CHECK_EQ_I32(snap.editor_visible_ime_underlines, 0, "editor_visible_ime_underlines == 0");
  CHECK_EQ_I32(snap.modal_open, 0, "modal_open == 0");
  CHECK_EQ_I32(snap.modal_confirm_count, 1, "modal_confirm_count == 1");
  CHECK_EQ_I32(snap.context_menu_open, 0, "context_menu_open == 0");
  CHECK(snap.active_scopes < 900, "active_scopes < 900");
  CHECK(snap.active_layout_nodes < 350, "active_layout_nodes < 350");
  CHECK(snap.active_scene_nodes < 400, "active_scene_nodes < 400");
  CHECK(snap.active_shaped_texts < 120, "active_shaped_texts < 120");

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

  /* Verify real NSPasteboard contents & host telemetry */
  uint16_t pb_buf[32];
  int32_t pb_len = 0;
  CHECK_EQ_I32(prism_macos_host_pasteboard_read_utf16(host, pb_buf, 32, &pb_len), PRISM_OK, "read NSPasteboard");
  CHECK(u16_equals_units(pb_buf, pb_len, u16_expected_final, 9), "NSPasteboard == Hello世界🚀");

  prism_macos_host_stats_t st = prism_macos_host_get_stats(host);
  CHECK_EQ_I32(st.current_cursor_kind, snap.cursor_kind, "host cursor matches snapshot");
  CHECK_EQ_I32(st.nscursor_matches_kind, 1, "NSCursor matches cursor kind");
  CHECK(st.ct_caret_rect_calls > 0 && st.ct_selection_rects_calls > 0, "CoreText caret & selection queries ran");
  CHECK(st.clipboard_write_calls >= 1 && st.clipboard_read_calls >= 1, "NSPasteboard write/read ran");
  CHECK_EQ_I32(st.decode_errors, 0, "0 decode errors");
  CHECK_EQ_I32(st.raster_errors, 0, "0 raster errors");
  CHECK_EQ_I32(st.wrong_handle_callbacks, 0, "0 wrong handle callbacks");

  /* Strict zero-leak teardown */
  prism_session_diagnostics_t final_diag;
  prism_macos_host_stats_t final_stats;
  memset(&final_diag, 0, sizeof(final_diag));
  memset(&final_stats, 0, sizeof(final_stats));
  size_t leaked = prism_macos_host_destroy(host, &final_diag, &final_stats);
  CHECK_EQ_I32((int32_t)leaked, 0, "parity pool leaked 0");
  CHECK_EQ_I32(final_diag.delta_clean, 1, "delta_clean == 1");
  CHECK_EQ_I32(final_diag.layout_clean, 1, "layout_clean == 1");
  CHECK_EQ_I32(final_diag.scene_strictly_clean, 1, "scene_strictly_clean == 1");
  CHECK_EQ_I32(final_diag.router_strictly_clean, 1, "router_strictly_clean == 1");
  CHECK_EQ_I32(final_diag.focus_clean, 1, "focus_clean == 1");
  CHECK_EQ_I32(final_diag.registered_editors, 0, "registered_editors == 0");
  CHECK_EQ_I32(final_diag.registered_node_cursors, 0, "registered_node_cursors == 0");
  CHECK_EQ_I32(final_diag.is_window_strictly_clean, 1, "is_window_strictly_clean == 1");
  CHECK_EQ_I32(final_diag.is_strictly_clean, 1, "is_strictly_clean == 1");
  CHECK_EQ_I32(final_stats.ct_live_count, 0, "ct_live_count == 0");
  CHECK_EQ_I32(final_stats.ct_alloc_count, final_stats.ct_release_count, "ct_alloc == ct_release");
  CHECK_EQ_I32(final_stats.pool_active_count, 0, "pool_active_count == 0");
  CHECK_EQ_I32(final_stats.pool_violation_count, 0, "pool_violation_count == 0");

  printf("  [ok] m02_2_workspace_deterministic_replay_parity (mounted=%d, scopes=%d, layout=%d, scene=%d, shaped=%d, ct_live=%d)\n",
         snap.table_mounted_count,
         snap.active_scopes,
         snap.active_layout_nodes,
         snap.active_scene_nodes,
         snap.active_shaped_texts,
         final_stats.ct_live_count);
}

/* ---- Test 21 & 22 (M-02.2, R-05): Native IME underline pixels, scroll & 2x Retina coords, reorder/offscreen survival, Emoji/NSPasteboard/Cmd+Z ---- */

static void test_m02_2_ime_pixels_scroll_retina_reorder_offscreen_emoji_clipboard_undo(
    prism_macos_backend_t requested_backend,
    const char *label) {
  g_tests_run += 1;

  prism_macos_host_config_t cfg = prism_macos_host_default_config(PRISM_APP_KIND_WORKSPACE);
  cfg.logical_width = 960.0;
  cfg.logical_height = 600.0;
  cfg.scale_factor = 1.0;
  cfg.requested_backend = requested_backend;
  cfg.use_isolated_pasteboard = 1;

  prism_macos_host_t *host = prism_macos_host_create(&cfg);
  CHECK(host != NULL, "create macOS workspace host for IME pixel/coord test");
  CHECK_EQ_I32(prism_macos_host_set_window_origin(host, 140.0, 260.0), PRISM_OK, "set window origin (140,260)");
  CHECK_EQ_I32(prism_macos_host_render_frame(host), PRISM_OK, "initial render ok");

  /* Focus row 0 editor ("Hello") and move caret to end */
  const uint16_t u16_end[1] = {0xF72BU};
  const uint16_t u16_left[1] = {0xF702U};
  const uint16_t u16_right[1] = {0xF703U};
  const uint16_t u16_a[1] = {'a'};
  const uint16_t u16_c[1] = {'c'};
  const uint16_t u16_v[1] = {'v'};
  const uint16_t u16_z[1] = {'z'};
  const uint16_t u16_marked[4] = {0x4E2DU, 0x6587U, 0x62FCU, 0x97F3U}; /* 中文拼音 */
  const uint16_t u16_world[2] = {0x4E16U, 0x754CU};                   /* 世界 */
  const uint16_t u16_rocket[2] = {0xD83DU, 0xDE80U};                  /* 🚀 */
  const uint16_t u16_ext[4] = {0xD83CU, 0xDF89U, 0x6D4BU, 0x8BD5U};   /* 🎉测试 */
  const uint16_t u16_hello_world[7] = {
      'H', 'e', 'l', 'l', 'o', 0x4E16U, 0x754CU};
  const uint16_t u16_hello_world_rocket[9] = {
      'H', 'e', 'l', 'l', 'o', 0x4E16U, 0x754CU, 0xD83DU, 0xDE80U};
  const uint16_t u16_hello_world_rocket_x2[18] = {
      'H', 'e', 'l', 'l', 'o', 0x4E16U, 0x754CU, 0xD83DU, 0xDE80U,
      'H', 'e', 'l', 'l', 'o', 0x4E16U, 0x754CU, 0xD83DU, 0xDE80U};
  const uint16_t u16_hello_world_rocket_ext[13] = {
      'H', 'e', 'l', 'l', 'o', 0x4E16U, 0x754CU, 0xD83DU, 0xDE80U,
      0xD83CU, 0xDF89U, 0x6D4BU, 0x8BD5U};

  CHECK_EQ_I32(prism_macos_host_send_workspace_action(host, PRISM_WORKSPACE_ACTION_FOCUS_EDITOR, 0, 0), PRISM_OK, "focus row 0");
  CHECK_EQ_I32(prism_macos_host_send_ns_key_down(host, 0x77, u16_end, 1, u16_end, 1, 0, 0), PRISM_OK, "End key");

  /* Snapshot 1.0x offscreen backing pixels BEFORE IME composition */
  int32_t pw1 = 0, ph1 = 0;
  prism_macos_host_get_physical_size(host, &pw1, &ph1);
  CHECK_EQ_I32(pw1, 960, "1.0x phys_w == 960");
  CHECK_EQ_I32(ph1, 600, "1.0x phys_h == 600");
  size_t bytes1 = (size_t)pw1 * (size_t)ph1 * 4U;
  uint8_t *px_before = (uint8_t *)malloc(bytes1);
  uint8_t *px_marked = (uint8_t *)malloc(bytes1);
  CHECK(px_before != NULL && px_marked != NULL, "alloc 1.0x pixel buffers");
  CHECK_EQ_I32(prism_macos_host_read_pixels(host, px_before, bytes1), PRISM_OK, "read px_before");

  /* 1. Drive real NSTextInputClient setMarkedText("中文拼音", sub_sel=[0,2)) */
  CHECK_EQ_I32(
      prism_macos_host_ime_set_marked_text(host, u16_marked, 4, 0, 2, PRISM_IME_NO_REPLACEMENT, 0),
      PRISM_OK,
      "setMarkedText('中文拼音', sub_sel=[0,2))");
  CHECK_EQ_I32(prism_macos_host_ime_has_marked_text(host), 1, "hasMarkedText == YES");
  int32_t m_loc = -1, m_len = -1, s_loc = -1, s_len = -1;
  CHECK_EQ_I32(prism_macos_host_ime_marked_range(host, &m_loc, &m_len), 1, "markedRange valid");
  CHECK_EQ_I32(m_loc, 5, "markedRange.location == 5");
  CHECK_EQ_I32(m_len, 4, "markedRange.length == 4");
  CHECK_EQ_I32(prism_macos_host_ime_selected_range(host, &s_loc, &s_len), 1, "selectedRange valid");
  CHECK_EQ_I32(s_loc, 5, "selectedRange.location == 5");
  CHECK_EQ_I32(s_len, 2, "selectedRange.length == 2");

  prism_workspace_snapshot_t snap;
  CHECK_EQ_I32(prism_macos_host_query_workspace_snapshot(host, &snap), PRISM_OK, "snap during marked");
  CHECK_EQ_I32(snap.editor_has_marked, 1, "snap editor_has_marked == 1");
  CHECK(snap.editor_visible_ime_underlines >= 2, "visible IME underlines >= 2 (base + sub-selection)");

  /* Verify ZERO CoreText reshapes during NSTextInputClient queries & exact bottom-left screen Y-flip */
  prism_rect_t win_content;
  CHECK_EQ_I32(prism_macos_host_get_window_content_screen_rect(host, &win_content), PRISM_OK, "win content screen rect");

  prism_macos_host_stats_t st_q0 = prism_macos_host_get_stats(host);
  prism_ime_rect_result_t world_marked, world_sub, world_tail;
  CHECK_EQ_I32(prism_macos_host_query_ime_rect_for_range(host, 5, 4, &world_marked), PRISM_OK, "world [5,4)");
  CHECK_EQ_I32(prism_macos_host_query_ime_rect_for_range(host, 5, 2, &world_sub), PRISM_OK, "world [5,2)");
  CHECK_EQ_I32(prism_macos_host_query_ime_rect_for_range(host, 7, 2, &world_tail), PRISM_OK, "world [7,2)");
  CHECK(world_marked.valid == 1 && world_sub.valid == 1 && world_tail.valid == 1, "all world IME rects valid");
  CHECK(world_sub.world_rect.width > 10.0 && world_tail.world_rect.width > 10.0, "CJK marked ranges have positive width");

  int32_t a_start = -1, a_len = -1;
  prism_rect_t screen_marked_0;
  CHECK_EQ_I32(
      prism_macos_host_ime_first_rect_for_range(host, 5, 4, &a_start, &a_len, &screen_marked_0),
      PRISM_OK,
      "firstRectForCharacterRange [5,4) at 1.0x");
  CHECK_EQ_I32(a_start, 5, "firstRect actual_start == 5");
  CHECK_EQ_I32(a_len, 4, "firstRect actual_len == 4");

  uint16_t sub_buf[16];
  int32_t u_len = 0;
  CHECK_EQ_I32(
      prism_macos_host_ime_attributed_substring(host, 5, 4, &a_start, &a_len, sub_buf, 16, &u_len),
      PRISM_OK,
      "attributedSubstring [5,4)");
  CHECK(u16_equals_units(sub_buf, u_len, u16_marked, 4), "attributedSubstring == 中文拼音");

  prism_macos_host_stats_t st_q1 = prism_macos_host_get_stats(host);
  CHECK_EQ_I32(st_q1.ct_measure_calls, st_q0.ct_measure_calls, "ZERO CoreText reshapes during IME queries at 1.0x");

  double exp_sx0 = win_content.x + world_marked.world_rect.x;
  double exp_sy0 = win_content.y + win_content.height - (world_marked.world_rect.y + world_marked.world_rect.height);
  CHECK(fabs(screen_marked_0.x - exp_sx0) < 0.05 && fabs(screen_marked_0.y - exp_sy0) < 0.05,
        "1.0x firstRectForCharacterRange exactly converts top-left world rect to macOS bottom-left screen rect");

  /* Offscreen pixel readback: prove workspace IME sub-selection underline (29,78,216, 3px) & base underline (37,99,235, 2px) are drawn */
  CHECK_EQ_I32(prism_macos_host_read_pixels(host, px_marked, bytes1), PRISM_OK, "read px_marked");

  int32_t sub_x0 = (int32_t)floor(world_sub.world_rect.x);
  int32_t sub_x1 = (int32_t)ceil(world_sub.world_rect.x + world_sub.world_rect.width);
  int32_t sub_y0 = (int32_t)floor(world_sub.world_rect.y + world_sub.world_rect.height - 3.5);
  int32_t sub_y1 = (int32_t)ceil(world_sub.world_rect.y + world_sub.world_rect.height + 0.5);

  int32_t sub_blue_before = count_color_near_pixels(px_before, pw1, ph1, sub_x0, sub_y0, sub_x1, sub_y1, 29, 78, 216, 3);
  int32_t sub_blue_marked = count_color_near_pixels(px_marked, pw1, ph1, sub_x0, sub_y0, sub_x1, sub_y1, 29, 78, 216, 3);
  int32_t diff_sub_strip = count_differing_pixels(px_before, px_marked, pw1, ph1, sub_x0, sub_y0, sub_x1, sub_y1);
  CHECK_EQ_I32(sub_blue_before, 0, "0 sub-selection underline pixels before setMarkedText");
  CHECK(sub_blue_marked >= 20, "genuine (29,78,216) IME sub-selection underline rendered in offscreen backing");
  CHECK(diff_sub_strip >= 20, "deterministic non-zero pixel diff in IME underline strip");

  int32_t tail_x0 = (int32_t)floor(world_tail.world_rect.x);
  int32_t tail_x1 = (int32_t)ceil(world_tail.world_rect.x + world_tail.world_rect.width);
  int32_t tail_y0 = (int32_t)floor(world_tail.world_rect.y + world_tail.world_rect.height - 2.5);
  int32_t tail_y1 = (int32_t)ceil(world_tail.world_rect.y + world_tail.world_rect.height + 0.5);

  int32_t base_blue_before = count_color_near_pixels(px_before, pw1, ph1, tail_x0, tail_y0, tail_x1, tail_y1, 37, 99, 235, 3);
  int32_t base_blue_marked = count_color_near_pixels(px_marked, pw1, ph1, tail_x0, tail_y0, tail_x1, tail_y1, 37, 99, 235, 3);
  CHECK_EQ_I32(base_blue_before, 0, "0 base underline pixels before setMarkedText");
  CHECK(base_blue_marked >= 10, "genuine (37,99,235) IME base underline rendered in offscreen backing");

  /* 2. Scroll nested table down +10px via real scrollWheel: -> screen Y shifts +10px & backing underline moves -10px */
  CHECK_EQ_I32(prism_macos_host_send_ns_scroll_wheel(host, 400.0, 200.0, 0.0, 10.0, 1, 0), PRISM_OK, "scrollWheel +10px");
  st_q0 = prism_macos_host_get_stats(host);
  prism_ime_rect_result_t world_scrolled;
  prism_rect_t screen_scrolled;
  CHECK_EQ_I32(prism_macos_host_query_ime_rect_for_range(host, 5, 4, &world_scrolled), PRISM_OK, "world after +10 scroll");
  CHECK_EQ_I32(prism_macos_host_ime_first_rect_for_range(host, 5, 4, &a_start, &a_len, &screen_scrolled), PRISM_OK, "screen after +10 scroll");
  st_q1 = prism_macos_host_get_stats(host);
  CHECK_EQ_I32(st_q1.ct_measure_calls, st_q0.ct_measure_calls, "ZERO CoreText reshapes during post-scroll IME query");
  CHECK(fabs((world_marked.world_rect.y - world_scrolled.world_rect.y) - 10.0) < 0.05,
        "world IME rect shifted up -10px on scroll");
  CHECK(fabs((screen_scrolled.y - screen_marked_0.y) - 10.0) < 0.05,
        "macOS bottom-left screen IME rect shifted up +10px on scroll");

  /* Verify offscreen pixels show the sub-selection underline translated up by -10px inside body clip */
  CHECK_EQ_I32(prism_macos_host_read_pixels(host, px_marked, bytes1), PRISM_OK, "read px after scroll");
  int32_t blue_scrolled = count_color_near_pixels(
      px_marked, pw1, ph1, sub_x0, sub_y0 - 10, sub_x1, sub_y1 - 10, 29, 78, 216, 3);
  CHECK(blue_scrolled >= 20, "IME sub-selection underline pixels shifted up -10px in offscreen backing");
  free(px_before);
  free(px_marked);
  px_before = NULL;
  px_marked = NULL;

  /* 3. Retina 2.0x DPI hot-switch -> verify screen rect & 2x physical underline pixels & post-switch scroll */
  CHECK_EQ_I32(prism_macos_host_trigger_backing_scale_change(host, 2.0), PRISM_OK, "DPI hot-switch to 2.0x Retina");
  CHECK(fabs(prism_macos_host_get_scale_factor(host) - 2.0) < 1e-6, "scale_factor == 2.0");
  int32_t pw2 = 0, ph2 = 0;
  prism_macos_host_get_physical_size(host, &pw2, &ph2);
  CHECK_EQ_I32(pw2, 1920, "2.0x phys_w == 1920");
  CHECK_EQ_I32(ph2, 1200, "2.0x phys_h == 1200");

  st_q0 = prism_macos_host_get_stats(host);
  prism_ime_rect_result_t world_2x, world_sub_2x;
  prism_rect_t screen_2x;
  CHECK_EQ_I32(prism_macos_host_query_ime_rect_for_range(host, 5, 4, &world_2x), PRISM_OK, "world [5,4) at 2x");
  CHECK_EQ_I32(prism_macos_host_query_ime_rect_for_range(host, 5, 2, &world_sub_2x), PRISM_OK, "world [5,2) at 2x");
  CHECK_EQ_I32(prism_macos_host_ime_first_rect_for_range(host, 5, 4, &a_start, &a_len, &screen_2x), PRISM_OK, "firstRect at 2x");
  st_q1 = prism_macos_host_get_stats(host);
  CHECK_EQ_I32(st_q1.ct_measure_calls, st_q0.ct_measure_calls, "ZERO CoreText reshapes during 2.0x Retina IME query");

  double exp_sx2 = win_content.x + world_2x.world_rect.x;
  double exp_sy2 = win_content.y + win_content.height - (world_2x.world_rect.y + world_2x.world_rect.height);
  CHECK(fabs(screen_2x.x - exp_sx2) < 0.05 && fabs(screen_2x.y - exp_sy2) < 0.05,
        "2.0x Retina firstRectForCharacterRange matches bottom-left screen coordinate formula");

  size_t bytes2 = (size_t)pw2 * (size_t)ph2 * 4U;
  uint8_t *px_2x = (uint8_t *)malloc(bytes2);
  CHECK(px_2x != NULL, "alloc 2.0x pixel buffer");
  CHECK_EQ_I32(prism_macos_host_read_pixels(host, px_2x, bytes2), PRISM_OK, "read 2.0x Retina pixels");
  int32_t sub2_x0 = (int32_t)floor(world_sub_2x.world_rect.x * 2.0);
  int32_t sub2_x1 = (int32_t)ceil((world_sub_2x.world_rect.x + world_sub_2x.world_rect.width) * 2.0);
  int32_t sub2_y0 = (int32_t)floor((world_sub_2x.world_rect.y + world_sub_2x.world_rect.height - 3.5) * 2.0);
  int32_t sub2_y1 = (int32_t)ceil((world_sub_2x.world_rect.y + world_sub_2x.world_rect.height + 0.5) * 2.0);
  int32_t blue_2x = count_color_near_pixels(px_2x, pw2, ph2, sub2_x0, sub2_y0, sub2_x1, sub2_y1, 29, 78, 216, 3);
  CHECK(blue_2x >= 80, "2.0x Retina backing renders scaled IME sub-selection underline (>= 80 physical px)");
  free(px_2x);
  px_2x = NULL;

  /* Additional +6px scroll at 2.0x Retina shifts screen Y by +6.0 logical points */
  CHECK_EQ_I32(prism_macos_host_send_ns_scroll_wheel(host, 400.0, 200.0, 0.0, 6.0, 1, 0), PRISM_OK, "2x scrollWheel +6px");
  st_q0 = prism_macos_host_get_stats(host);
  prism_rect_t screen_2x_s2;
  CHECK_EQ_I32(prism_macos_host_ime_first_rect_for_range(host, 5, 4, &a_start, &a_len, &screen_2x_s2), PRISM_OK, "2x firstRect after +6");
  st_q1 = prism_macos_host_get_stats(host);
  CHECK_EQ_I32(st_q1.ct_measure_calls, st_q0.ct_measure_calls, "ZERO reshapes after 2x scroll");
  CHECK(fabs((screen_2x_s2.y - screen_2x.y) - 6.0) < 0.05, "2x Retina screen IME rect shifted +6px on scroll");

  /* Scroll back to 0.0 and return to 1.0x for reorder + offscreen + commit pixel erasure checks */
  CHECK_EQ_I32(prism_macos_host_send_ns_scroll_wheel(host, 400.0, 200.0, 0.0, -16.0, 1, 0), PRISM_OK, "scroll back -16px");
  CHECK_EQ_I32(prism_macos_host_trigger_backing_scale_change(host, 1.0), PRISM_OK, "DPI back to 1.0x");
  CHECK_EQ_I32(prism_macos_host_query_workspace_snapshot(host, &snap), PRISM_OK, "snap at scroll 0");
  CHECK(fabs(snap.table_scroll_y) < 0.05, "table_scroll_y == 0.0");

  /* 4. Same-key Reorder (0 -> 2) & far-offscreen scroll (row 5000 -> 0) during active composition */
  prism_rect_t screen_pre_reorder;
  CHECK_EQ_I32(prism_macos_host_ime_first_rect_for_range(host, 5, 4, &a_start, &a_len, &screen_pre_reorder), PRISM_OK, "pre-reorder screen rect");

  CHECK_EQ_I32(prism_macos_host_send_workspace_action(host, PRISM_WORKSPACE_ACTION_REORDER_ROWS, 0, 2), PRISM_OK, "reorder 0->2");
  CHECK_EQ_I32(prism_macos_host_query_workspace_snapshot(host, &snap), PRISM_OK, "snap post reorder");
  CHECK_EQ_I32(snap.active_row_key, 0, "active_row_key == 0");
  CHECK_EQ_I32(snap.active_row_index, 2, "active_row_index == 2");
  CHECK_EQ_I32(snap.active_row_mount_count, 1, "zero unmount on reorder");
  CHECK_EQ_I32(snap.editor_has_marked, 1, "composition alive on reorder");
  CHECK(u16_equals_units(snap.editor_marked_utf16, snap.editor_marked_utf16_len, u16_marked, 4), "marked text intact on reorder");
  CHECK(u16_equals_ascii(snap.focused_key_utf16, snap.focused_key_utf16_len, "editor-row-0"), "focus kept on editor-row-0");
  CHECK_EQ_I32(prism_macos_host_ime_has_marked_text(host), 1, "NSTextInputClient hasMarkedText == YES after reorder");

  st_q0 = prism_macos_host_get_stats(host);
  prism_rect_t screen_post_reorder;
  CHECK_EQ_I32(prism_macos_host_ime_first_rect_for_range(host, 5, 4, &a_start, &a_len, &screen_post_reorder), PRISM_OK, "post-reorder screen rect");
  st_q1 = prism_macos_host_get_stats(host);
  CHECK_EQ_I32(st_q1.ct_measure_calls, st_q0.ct_measure_calls, "ZERO reshapes during post-reorder firstRect");
  CHECK(fabs((screen_pre_reorder.y - screen_post_reorder.y) - 72.0) < 0.05,
        "macOS bottom-left screen IME rect moved down -72px (2 rows * 36px) after reorder");

  /* Scroll active composing row far offscreen (row 5000) and back to row 0 */
  CHECK_EQ_I32(prism_macos_host_send_workspace_action(host, PRISM_WORKSPACE_ACTION_SCROLL_TABLE_TO_ROW, 5000, 0), PRISM_OK, "scroll offscreen 5000");
  CHECK_EQ_I32(prism_macos_host_query_workspace_snapshot(host, &snap), PRISM_OK, "snap offscreen");
  CHECK(snap.table_scroll_y >= 179000.0, "scrolled offscreen >= 179000");
  CHECK(snap.table_mounted_count <= 25, "100k offscreen mounted <= 25");
  CHECK_EQ_I32(snap.table_pinned_count, 1, "active row pinned offscreen");
  CHECK_EQ_I32(snap.active_row_mount_count, 1, "zero unmount offscreen");
  CHECK(snap.active_scopes < 950 && snap.active_layout_nodes < 380 &&
            snap.active_scene_nodes < 430 && snap.active_shaped_texts < 130,
        "100k offscreen resource counts strictly bounded");
  CHECK_EQ_I32(prism_macos_host_ime_has_marked_text(host), 1, "hasMarkedText == YES while offscreen");
  CHECK(u16_equals_units(snap.editor_marked_utf16, snap.editor_marked_utf16_len, u16_marked, 4), "marked text intact offscreen");
  CHECK(u16_equals_ascii(snap.focused_key_utf16, snap.focused_key_utf16_len, "editor-row-0"), "focus intact offscreen");

  CHECK_EQ_I32(prism_macos_host_send_workspace_action(host, PRISM_WORKSPACE_ACTION_SCROLL_TABLE_TO_ROW, 0, 0), PRISM_OK, "scroll back to 0");
  CHECK_EQ_I32(prism_macos_host_query_workspace_snapshot(host, &snap), PRISM_OK, "snap returned");
  CHECK(fabs(snap.table_scroll_y) < 0.05, "returned to scroll_y == 0");
  CHECK_EQ_I32(snap.active_row_mount_count, 1, "still mount_count == 1 after scroll return");
  CHECK_EQ_I32(prism_macos_host_ime_has_marked_text(host), 1, "hasMarkedText == YES after scroll return");
  CHECK_EQ_I32(prism_macos_host_ime_marked_range(host, &m_loc, &m_len), 1, "markedRange intact after return");
  CHECK_EQ_I32(m_loc, 5, "markedRange.location == 5 after return");
  CHECK_EQ_I32(m_len, 4, "markedRange.length == 4 after return");
  CHECK_EQ_I32(prism_macos_host_ime_selected_range(host, &s_loc, &s_len), 1, "selectedRange intact after return");
  CHECK_EQ_I32(s_loc, 5, "selectedRange.location == 5 after return");
  CHECK_EQ_I32(s_len, 2, "selectedRange.length == 2 after return");

  /* 5. Commit Chinese "世界" -> verify underline cleanly erased in offscreen backing */
  prism_ime_rect_result_t world_sub_row2;
  CHECK_EQ_I32(prism_macos_host_query_ime_rect_for_range(host, 5, 2, &world_sub_row2), PRISM_OK, "row2 world sub rect");
  CHECK_EQ_I32(prism_macos_host_ime_insert_text(host, u16_world, 2, PRISM_IME_NO_REPLACEMENT, 0), PRISM_OK, "commit 世界");
  CHECK_EQ_I32(prism_macos_host_ime_has_marked_text(host), 0, "hasMarkedText == NO after commit");
  CHECK_EQ_I32(prism_macos_host_query_workspace_snapshot(host, &snap), PRISM_OK, "snap after commit");
  CHECK_EQ_I32(snap.editor_visible_ime_underlines, 0, "0 visible underlines after commit");
  CHECK(u16_equals_units(snap.editor_text_utf16, snap.editor_text_utf16_len, u16_hello_world, 7), "text == Hello世界");

  uint8_t *px_commit = (uint8_t *)malloc(bytes1);
  CHECK(px_commit != NULL, "alloc commit pixel buffer");
  CHECK_EQ_I32(prism_macos_host_read_pixels(host, px_commit, bytes1), PRISM_OK, "read px after commit");
  int32_t blue_after_commit = count_color_near_pixels(
      px_commit,
      pw1,
      ph1,
      (int32_t)floor(world_sub_row2.world_rect.x),
      (int32_t)floor(world_sub_row2.world_rect.y + world_sub_row2.world_rect.height - 3.5),
      (int32_t)ceil(world_sub_row2.world_rect.x + world_sub_row2.world_rect.width),
      (int32_t)ceil(world_sub_row2.world_rect.y + world_sub_row2.world_rect.height + 0.5),
      29,
      78,
      216,
      3);
  int32_t base_after_commit = count_color_near_pixels(
      px_commit,
      pw1,
      ph1,
      (int32_t)floor(world_sub_row2.world_rect.x),
      (int32_t)floor(world_sub_row2.world_rect.y + world_sub_row2.world_rect.height - 3.5),
      (int32_t)ceil(world_sub_row2.world_rect.x + world_sub_row2.world_rect.width),
      (int32_t)ceil(world_sub_row2.world_rect.y + world_sub_row2.world_rect.height + 0.5),
      37,
      99,
      235,
      3);
  CHECK_EQ_I32(blue_after_commit, 0, "sub-selection IME underline cleanly erased from backing after commit");
  CHECK_EQ_I32(base_after_commit, 0, "base IME underline cleanly erased from backing after commit");
  free(px_commit);
  px_commit = NULL;

  /* 6. Insert 4-byte Emoji "🚀" (no surrogate split) + Left/Right arrow step + NSPasteboard + Cmd+Z */
  CHECK_EQ_I32(prism_macos_host_ime_insert_text(host, u16_rocket, 2, PRISM_IME_NO_REPLACEMENT, 0), PRISM_OK, "insert 🚀");
  CHECK_EQ_I32(prism_macos_host_query_workspace_snapshot(host, &snap), PRISM_OK, "snap after 🚀");
  CHECK(u16_equals_units(snap.editor_text_utf16, snap.editor_text_utf16_len, u16_hello_world_rocket, 9), "text == Hello世界🚀");
  CHECK_EQ_I32(prism_macos_host_ime_selected_range(host, &s_loc, &s_len), 1, "selectedRange after 🚀");
  CHECK_EQ_I32(s_loc, 9, "caret at UTF-16 offset 9");
  CHECK_EQ_I32(s_len, 0, "selection collapsed");

  /* Left arrow across 4-byte Emoji jumps 9 -> 7 (never splits surrogate at 8), Right jumps 7 -> 9 */
  CHECK_EQ_I32(prism_macos_host_send_ns_key_down(host, 0x7B, u16_left, 1, u16_left, 1, 0, 0), PRISM_OK, "LeftArrow across 🚀");
  CHECK_EQ_I32(prism_macos_host_ime_selected_range(host, &s_loc, &s_len), 1, "selectedRange after Left");
  CHECK_EQ_I32(s_loc, 7, "LeftArrow jumped whole Emoji surrogate pair 9 -> 7");
  CHECK_EQ_I32(prism_macos_host_send_ns_key_down(host, 0x7C, u16_right, 1, u16_right, 1, 0, 0), PRISM_OK, "RightArrow across 🚀");
  CHECK_EQ_I32(prism_macos_host_ime_selected_range(host, &s_loc, &s_len), 1, "selectedRange after Right");
  CHECK_EQ_I32(s_loc, 9, "RightArrow jumped whole Emoji surrogate pair 7 -> 9");

  /* Cmd+A -> Cmd+C -> End -> Cmd+V -> Cmd+Z -> external NSPasteboard paste -> Cmd+Z */
  CHECK_EQ_I32(prism_macos_host_send_ns_key_down(host, 0x00, u16_a, 1, u16_a, 1, PRISM_MODIFIER_META, 0), PRISM_OK, "Cmd+A");
  CHECK_EQ_I32(prism_macos_host_send_ns_key_down(host, 0x08, u16_c, 1, u16_c, 1, PRISM_MODIFIER_META, 0), PRISM_OK, "Cmd+C");
  uint16_t pb_buf[32];
  int32_t pb_len = 0;
  CHECK_EQ_I32(prism_macos_host_pasteboard_read_utf16(host, pb_buf, 32, &pb_len), PRISM_OK, "read NSPasteboard");
  CHECK(u16_equals_units(pb_buf, pb_len, u16_hello_world_rocket, 9), "NSPasteboard holds Hello世界🚀");

  CHECK_EQ_I32(prism_macos_host_send_ns_key_down(host, 0x77, u16_end, 1, u16_end, 1, 0, 0), PRISM_OK, "End");
  CHECK_EQ_I32(prism_macos_host_send_ns_key_down(host, 0x09, u16_v, 1, u16_v, 1, PRISM_MODIFIER_META, 0), PRISM_OK, "Cmd+V");
  CHECK_EQ_I32(prism_macos_host_query_workspace_snapshot(host, &snap), PRISM_OK, "snap after Cmd+V");
  CHECK(u16_equals_units(snap.editor_text_utf16, snap.editor_text_utf16_len, u16_hello_world_rocket_x2, 18), "Cmd+V duplicated text");

  CHECK_EQ_I32(prism_macos_host_send_ns_key_down(host, 0x06, u16_z, 1, u16_z, 1, PRISM_MODIFIER_META, 0), PRISM_OK, "Cmd+Z 1");
  CHECK_EQ_I32(prism_macos_host_query_workspace_snapshot(host, &snap), PRISM_OK, "snap after Cmd+Z 1");
  CHECK(u16_equals_units(snap.editor_text_utf16, snap.editor_text_utf16_len, u16_hello_world_rocket, 9), "Cmd+Z restored Hello世界🚀");

  CHECK_EQ_I32(prism_macos_host_pasteboard_write_utf16(host, u16_ext, 4), PRISM_OK, "write external 🎉测试 to NSPasteboard");
  CHECK_EQ_I32(prism_macos_host_send_ns_key_down(host, 0x09, u16_v, 1, u16_v, 1, PRISM_MODIFIER_META, 0), PRISM_OK, "Cmd+V external");
  CHECK_EQ_I32(prism_macos_host_query_workspace_snapshot(host, &snap), PRISM_OK, "snap after external Cmd+V");
  CHECK(u16_equals_units(snap.editor_text_utf16, snap.editor_text_utf16_len, u16_hello_world_rocket_ext, 13), "Cmd+V pasted 🎉测试");
  CHECK_EQ_I32(prism_macos_host_send_ns_key_down(host, 0x06, u16_z, 1, u16_z, 1, PRISM_MODIFIER_META, 0), PRISM_OK, "Cmd+Z 2");
  CHECK_EQ_I32(prism_macos_host_query_workspace_snapshot(host, &snap), PRISM_OK, "snap after Cmd+Z 2");
  CHECK(u16_equals_units(snap.editor_text_utf16, snap.editor_text_utf16_len, u16_hello_world_rocket, 9), "Cmd+Z restored Hello世界🚀 again");

  /* Strict zero-leak teardown */
  prism_session_diagnostics_t final_diag;
  prism_macos_host_stats_t final_stats;
  memset(&final_diag, 0, sizeof(final_diag));
  memset(&final_stats, 0, sizeof(final_stats));
  size_t leaked = prism_macos_host_destroy(host, &final_diag, &final_stats);
  CHECK_EQ_I32((int32_t)leaked, 0, "IME pixel test pool leaked 0");
  CHECK_EQ_I32(final_diag.is_strictly_clean, 1, "IME pixel test strictly clean");
  CHECK_EQ_I32(final_diag.focus_clean, 1, "focus_clean == 1");
  CHECK_EQ_I32(final_diag.registered_editors, 0, "registered_editors == 0");
  CHECK_EQ_I32(final_stats.ct_live_count, 0, "ct_live_count == 0");
  CHECK_EQ_I32(final_stats.ct_alloc_count, final_stats.ct_release_count, "ct_alloc == ct_release");
  CHECK_EQ_I32(final_stats.pool_violation_count, 0, "pool_violation_count == 0");

  printf("  [ok] m02_2_ime_pixels_scroll_retina_reorder_offscreen_emoji_clipboard_undo [%s] "
         "(sub_1x=%d, base_1x=%d, sub_scroll=%d, sub_2x=%d, ct_live=%d)\n",
         label,
         sub_blue_marked,
         base_blue_marked,
         blue_scrolled,
         blue_2x,
         final_stats.ct_live_count);
}

/* ---- Test 23 (M-02.2): 4K (3840x2160) CaretBlinkTick micro-damage < 1000 px^2 & 0 CoreText reshapes ---- */

static void test_m02_2_4k_caret_blink_micro_damage_and_zero_remeasure(void) {
  g_tests_run += 1;

  prism_macos_host_config_t cfg = prism_macos_host_default_config(PRISM_APP_KIND_WORKSPACE);
  cfg.logical_width = 3840.0;
  cfg.logical_height = 2160.0;
  cfg.scale_factor = 1.0;
  cfg.requested_backend = PRISM_MACOS_BACKEND_AUTO;
  cfg.use_isolated_pasteboard = 1;

  prism_macos_host_t *host = prism_macos_host_create(&cfg);
  CHECK(host != NULL, "create 4K (3840x2160) macOS workspace host");
  CHECK_EQ_I32(prism_macos_host_render_frame(host), PRISM_OK, "4K frame 0 ok");

  int32_t pw = 0, ph = 0;
  prism_macos_host_get_physical_size(host, &pw, &ph);
  CHECK_EQ_I32(pw, 3840, "4K phys_width == 3840");
  CHECK_EQ_I32(ph, 2160, "4K phys_height == 2160");

  /* Focus row 0 editor so caret is visible on the 4K surface */
  CHECK_EQ_I32(prism_macos_host_send_workspace_action(host, PRISM_WORKSPACE_ACTION_FOCUS_EDITOR, 0, 0), PRISM_OK, "focus row 0 in 4K");
  prism_workspace_snapshot_t snap;
  prism_interaction_state_t ist;
  CHECK_EQ_I32(prism_macos_host_query_workspace_snapshot(host, &snap), PRISM_OK, "4K snap focused");
  CHECK_EQ_I32(snap.editor_caret_visible, 1, "caret initially visible");
  CHECK_EQ_I32(prism_macos_host_query_interaction_state(host, &ist), PRISM_OK, "4K interaction state");
  CHECK_EQ_I32(ist.ime_candidate_valid, 1, "4K caret rect valid");

  /* Idle frame on 4K must be skipped as no-op */
  prism_macos_host_stats_t st_idle_before = prism_macos_host_get_stats(host);
  prism_host_event_t ev_idle = prism_event_idle_tick();
  CHECK_EQ_I32(prism_macos_host_dispatch_event(host, &ev_idle), PRISM_OK, "4K idle tick ok");
  prism_macos_host_stats_t st_idle_after = prism_macos_host_get_stats(host);
  CHECK_EQ_I32(st_idle_after.skipped_noop_frames, st_idle_before.skipped_noop_frames + 1, "4K idle skipped as noop");
  CHECK_EQ_I32(st_idle_after.ct_measure_calls, st_idle_before.ct_measure_calls, "4K idle 0 CoreText measures");

  int32_t ct_measures_before = st_idle_after.ct_measure_calls;
  int32_t ct_allocs_before = st_idle_after.ct_alloc_count;
  int32_t draws_before = st_idle_after.backing_draw_count;

  /* Blink OFF on 4K */
  CHECK_EQ_I32(prism_macos_host_send_caret_blink_tick(host), PRISM_OK, "4K CaretBlinkTick OFF");
  prism_frame_stats_t fstats_off;
  CHECK_EQ_I32(prism_macos_host_get_frame_stats(host, &fstats_off), PRISM_OK, "4K blink OFF frame stats");
  prism_macos_host_stats_t st_off = prism_macos_host_get_stats(host);
  CHECK_EQ_I32(prism_macos_host_query_workspace_snapshot(host, &snap), PRISM_OK, "4K snap blink OFF");
  CHECK_EQ_I32(snap.editor_caret_visible, 0, "4K caret invisible after blink OFF");
  CHECK_EQ_I32(fstats_off.layout_patches, 0, "4K blink OFF 0 layout patches");
  CHECK_EQ_I32(fstats_off.text_measure_calls, 0, "4K blink OFF 0 text_measure_calls");
  CHECK_EQ_I32(st_off.ct_measure_calls, ct_measures_before, "4K blink OFF 0 CoreText measure_calls");
  CHECK_EQ_I32(st_off.ct_alloc_count, ct_allocs_before, "4K blink OFF 0 CoreText allocs");
  CHECK_EQ_I32(fstats_off.damage_rect_count, 1, "4K blink OFF 1 damage rect");
  CHECK(fstats_off.damage_area > 0.0 && fstats_off.damage_area < 1000.0, "4K blink OFF stats damage_area < 1000 px^2");
  CHECK_EQ_I32(st_off.last_damage_count, 1, "4K blink OFF host damage_count == 1");
  CHECK(st_off.last_damage_area > 0.0 && st_off.last_damage_area < 1000.0, "4K blink OFF host damage_area < 1000 px^2");
  CHECK_EQ_I32(st_off.backing_draw_count, draws_before + 1, "4K blink OFF rasterized once");
  if (st_off.active_backend == PRISM_MACOS_BACKEND_METAL) {
    CHECK(st_off.last_metal_upload_pixels > 0 && st_off.last_metal_upload_pixels < 1000,
          "4K blink OFF Metal partial texture upload < 1000 pixels");
  }

  /* Read back 4K backing pixels during blink OFF */
  size_t bytes_4k = (size_t)pw * (size_t)ph * 4U;
  uint8_t *px_off = (uint8_t *)malloc(bytes_4k);
  CHECK(px_off != NULL, "alloc 4K px_off");
  CHECK_EQ_I32(prism_macos_host_read_pixels(host, px_off, bytes_4k), PRISM_OK, "read 4K px_off");

  int32_t cx0 = (int32_t)floor(ist.ime_candidate_rect.x) - 2;
  int32_t cy0 = (int32_t)floor(ist.ime_candidate_rect.y) - 2;
  int32_t cx1 = (int32_t)ceil(ist.ime_candidate_rect.x + ist.ime_candidate_rect.width) + 2;
  int32_t cy1 = (int32_t)ceil(ist.ime_candidate_rect.y + ist.ime_candidate_rect.height) + 2;
  int32_t caret_dark_off = count_dark_pixels(px_off, pw, ph, cx0, cy0, cx1, cy1);
  uint8_t far_px_off[4];
  sample_pixel(px_off, pw, ph, 3200, 1800, far_px_off);
  free(px_off);
  px_off = NULL;

  /* Blink ON on 4K */
  CHECK_EQ_I32(prism_macos_host_send_caret_blink_tick(host), PRISM_OK, "4K CaretBlinkTick ON");
  prism_frame_stats_t fstats_on;
  CHECK_EQ_I32(prism_macos_host_get_frame_stats(host, &fstats_on), PRISM_OK, "4K blink ON frame stats");
  prism_macos_host_stats_t st_on = prism_macos_host_get_stats(host);
  CHECK_EQ_I32(prism_macos_host_query_workspace_snapshot(host, &snap), PRISM_OK, "4K snap blink ON");
  CHECK_EQ_I32(snap.editor_caret_visible, 1, "4K caret visible after blink ON");
  CHECK_EQ_I32(fstats_on.layout_patches, 0, "4K blink ON 0 layout patches");
  CHECK_EQ_I32(fstats_on.text_measure_calls, 0, "4K blink ON 0 text_measure_calls");
  CHECK_EQ_I32(st_on.ct_measure_calls, ct_measures_before, "4K blink ON 0 CoreText measure_calls");
  CHECK_EQ_I32(st_on.ct_alloc_count, ct_allocs_before, "4K blink ON 0 CoreText allocs");
  CHECK_EQ_I32(fstats_on.damage_rect_count, 1, "4K blink ON 1 damage rect");
  CHECK(fstats_on.damage_area > 0.0 && fstats_on.damage_area < 1000.0, "4K blink ON stats damage_area < 1000 px^2");
  CHECK_EQ_I32(st_on.last_damage_count, 1, "4K blink ON host damage_count == 1");
  CHECK(st_on.last_damage_area > 0.0 && st_on.last_damage_area < 1000.0, "4K blink ON host damage_area < 1000 px^2");
  CHECK_EQ_I32(st_on.backing_draw_count, draws_before + 2, "4K blink ON rasterized once");
  if (st_on.active_backend == PRISM_MACOS_BACKEND_METAL) {
    CHECK(st_on.last_metal_upload_pixels > 0 && st_on.last_metal_upload_pixels < 1000,
          "4K blink ON Metal partial texture upload < 1000 pixels");
  }

  /* Verify caret pixels actually appeared in 4K backing while far pixel stayed untouched */
  uint8_t *px_on = (uint8_t *)malloc(bytes_4k);
  CHECK(px_on != NULL, "alloc 4K px_on");
  CHECK_EQ_I32(prism_macos_host_read_pixels(host, px_on, bytes_4k), PRISM_OK, "read 4K px_on");
  int32_t caret_dark_on = count_dark_pixels(px_on, pw, ph, cx0, cy0, cx1, cy1);
  uint8_t far_px_on[4];
  sample_pixel(px_on, pw, ph, 3200, 1800, far_px_on);
  free(px_on);
  px_on = NULL;

  CHECK(caret_dark_on > caret_dark_off, "4K backing caret pixels visibly toggled OFF -> ON");
  CHECK(memcmp(far_px_off, far_px_on, 4) == 0, "4K far background pixel untouched during caret blink");

  /* Strict zero-leak teardown */
  prism_session_diagnostics_t final_diag;
  prism_macos_host_stats_t final_stats;
  memset(&final_diag, 0, sizeof(final_diag));
  memset(&final_stats, 0, sizeof(final_stats));
  size_t leaked = prism_macos_host_destroy(host, &final_diag, &final_stats);
  CHECK_EQ_I32((int32_t)leaked, 0, "4K host pool leaked 0");
  CHECK_EQ_I32(final_diag.is_strictly_clean, 1, "4K host strictly clean");
  CHECK_EQ_I32(final_diag.focus_clean, 1, "4K focus_clean == 1");
  CHECK_EQ_I32(final_stats.ct_live_count, 0, "4K ct_live_count == 0");
  CHECK_EQ_I32(final_stats.ct_alloc_count, final_stats.ct_release_count, "4K ct_alloc == ct_release");

  printf("  [ok] m02_2_4k_caret_blink_micro_damage_and_zero_remeasure "
         "(viewport=3840x2160, area_off=%.1f, area_on=%.1f, metal_px=%lld, caret_dark=%d->%d, ct_live=%d)\n",
         st_off.last_damage_area,
         st_on.last_damage_area,
         (long long)st_on.last_metal_upload_pixels,
         caret_dark_off,
         caret_dark_on,
         final_stats.ct_live_count);
}

/* ---- Test 24 (M-02.2): Cross-edge negative-X SplitPane drag & release, Tab/FocusTrap, wheel IBeam<->PointingHand, ContextMenu & mouseExited ---- */

static void test_m02_2_cross_edge_split_drag_focustrap_wheel_cursor_context_menu_and_exit(void) {
  g_tests_run += 1;

  prism_macos_host_config_t cfg = prism_macos_host_default_config(PRISM_APP_KIND_WORKSPACE);
  cfg.logical_width = 960.0;
  cfg.logical_height = 600.0;
  cfg.scale_factor = 1.0;
  cfg.requested_backend = PRISM_MACOS_BACKEND_AUTO;
  cfg.use_isolated_pasteboard = 1;

  prism_macos_host_t *host = prism_macos_host_create(&cfg);
  CHECK(host != NULL, "create workspace host for interaction/cursor/trap suite");
  CHECK_EQ_I32(prism_macos_host_render_frame(host), PRISM_OK, "frame 0 ok");

  prism_workspace_snapshot_t snap;
  prism_interaction_state_t ist;
  prism_macos_host_stats_t st;

  /* 1. Cross-edge SplitPane drag to negative X and release OUTSIDE window boundary */
  CHECK_EQ_I32(prism_macos_host_send_ns_mouse_move(host, 224.0, 200.0, 0), PRISM_OK, "hover divider");
  st = prism_macos_host_get_stats(host);
  CHECK_EQ_I32(st.current_cursor_kind, PRISM_CURSOR_RESIZE_EW, "divider hover cursor ResizeEW");
  CHECK_EQ_I32(st.nscursor_matches_kind, 1, "NSCursor matches ResizeEW");

  CHECK_EQ_I32(prism_macos_host_send_ns_mouse_down(host, 224.0, 200.0, PRISM_MOUSE_BUTTON_LEFT, 1, 0), PRISM_OK, "divider down");
  st = prism_macos_host_get_stats(host);
  CHECK_EQ_I32(st.has_pointer_capture, 1, "capture active during divider drag");
  CHECK_EQ_I32(st.captured_pointer_id, 0, "captured_pointer_id == 0");

  CHECK_EQ_I32(prism_macos_host_send_ns_mouse_drag(host, -60.0, 200.0, PRISM_MOUSE_BUTTON_LEFT, 0), PRISM_OK, "drag outside left edge x=-60");
  CHECK_EQ_I32(prism_macos_host_query_workspace_snapshot(host, &snap), PRISM_OK, "snap neg drag");
  CHECK(fabs(snap.split_first_size - 120.0) < 0.05, "split clamped to min 120.0 at x=-60");
  st = prism_macos_host_get_stats(host);
  CHECK_EQ_I32(st.has_pointer_capture, 1, "capture still held outside window before release");

  CHECK_EQ_I32(prism_macos_host_send_ns_mouse_up(host, -60.0, 200.0, PRISM_MOUSE_BUTTON_LEFT, 1, 0), PRISM_OK, "release outside window x=-60");
  CHECK_EQ_I32(prism_macos_host_query_workspace_snapshot(host, &snap), PRISM_OK, "snap after off-window release");
  CHECK(fabs(snap.split_first_size - 120.0) < 0.05, "split proportion 120.0 preserved after off-window release");
  st = prism_macos_host_get_stats(host);
  CHECK_EQ_I32(st.has_pointer_capture, 0, "capture safely released after off-window mouseUp");

  /* Drag wider from new divider position (124, 200) -> (340, 200) and release */
  CHECK_EQ_I32(prism_macos_host_send_ns_mouse_down(host, 124.0, 200.0, PRISM_MOUSE_BUTTON_LEFT, 1, 0), PRISM_OK, "divider down at 124");
  CHECK_EQ_I32(prism_macos_host_send_ns_mouse_drag(host, 340.0, 200.0, PRISM_MOUSE_BUTTON_LEFT, 0), PRISM_OK, "drag wider to 340");
  CHECK_EQ_I32(prism_macos_host_send_ns_mouse_up(host, 340.0, 200.0, PRISM_MOUSE_BUTTON_LEFT, 1, 0), PRISM_OK, "release at 340");
  CHECK_EQ_I32(prism_macos_host_query_workspace_snapshot(host, &snap), PRISM_OK, "snap after wider drag");
  CHECK(fabs(snap.split_first_size - 336.0) < 0.05, "split updated accurately to 336.0");
  st = prism_macos_host_get_stats(host);
  CHECK_EQ_I32(st.has_pointer_capture, 0, "capture released after wider drag");

  /* Window focus loss (windowDidResignKey:) cancels active drag capture safely */
  CHECK_EQ_I32(prism_macos_host_send_ns_mouse_down(host, 340.0, 200.0, PRISM_MOUSE_BUTTON_LEFT, 1, 0), PRISM_OK, "re-capture divider");
  st = prism_macos_host_get_stats(host);
  CHECK_EQ_I32(st.has_pointer_capture, 1, "re-captured");
  CHECK_EQ_I32(prism_macos_host_trigger_resign_key(host), PRISM_OK, "resignKey");
  st = prism_macos_host_get_stats(host);
  CHECK_EQ_I32(st.has_pointer_capture, 0, "capture released on resignKey");

  CHECK_EQ_I32(prism_macos_host_send_workspace_action(host, PRISM_WORKSPACE_ACTION_RESET_SPLIT, 0, 0), PRISM_OK, "reset split to 220");

  /* 2. Stationary pointer wheel scroll switches NSCursor IBeam <-> PointingHand + mouseExited clears hover */
  CHECK_EQ_I32(prism_macos_host_send_ns_mouse_move(host, 400.0, 82.0, 0), PRISM_OK, "hover row 0 editor cell");
  st = prism_macos_host_get_stats(host);
  CHECK_EQ_I32(st.current_cursor_kind, PRISM_CURSOR_IBEAM, "cursor IBeam over editor cell");
  CHECK_EQ_I32(st.nscursor_matches_kind, 1, "NSCursor matches IBeamCursor");
  int32_t cursor_changes_0 = st.cursor_change_count;

  /* Scroll table down +36px with stationary pointer at (400, 82) -> odd row 1 action button slides under cursor */
  CHECK_EQ_I32(prism_macos_host_send_ns_scroll_wheel(host, 400.0, 82.0, 0.0, 36.0, 1, 0), PRISM_OK, "wheel down +36px");
  CHECK_EQ_I32(prism_macos_host_query_workspace_snapshot(host, &snap), PRISM_OK, "snap after wheel +36");
  CHECK(fabs(snap.table_scroll_y - 36.0) < 0.05, "table_scroll_y == 36.0");
  st = prism_macos_host_get_stats(host);
  CHECK_EQ_I32(st.current_cursor_kind, PRISM_CURSOR_POINTING_HAND, "stationary pointer switched to PointingHand");
  CHECK_EQ_I32(st.nscursor_matches_kind, 1, "NSCursor matches pointingHandCursor");
  CHECK(st.cursor_change_count > cursor_changes_0, "cursor_change_count incremented on wheel sync_hover");

  /* Scroll back up -36px with stationary pointer -> even row 0 editor slides back under cursor */
  CHECK_EQ_I32(prism_macos_host_send_ns_scroll_wheel(host, 400.0, 82.0, 0.0, -36.0, 1, 0), PRISM_OK, "wheel up -36px");
  CHECK_EQ_I32(prism_macos_host_query_workspace_snapshot(host, &snap), PRISM_OK, "snap after wheel -36");
  CHECK(fabs(snap.table_scroll_y) < 0.05, "table_scroll_y == 0.0");
  st = prism_macos_host_get_stats(host);
  CHECK_EQ_I32(st.current_cursor_kind, PRISM_CURSOR_IBEAM, "stationary pointer switched back to IBeam");
  CHECK_EQ_I32(st.nscursor_matches_kind, 1, "NSCursor matches IBeamCursor again");

  /* mouseExited: clears hover and restores Arrow cursor */
  CHECK_EQ_I32(prism_macos_host_send_ns_mouse_exit(host), PRISM_OK, "mouseExited clears hover");
  st = prism_macos_host_get_stats(host);
  CHECK_EQ_I32(st.current_cursor_kind, PRISM_CURSOR_ARROW, "mouseExited restored Arrow cursor");
  CHECK_EQ_I32(st.nscursor_matches_kind, 1, "NSCursor matches arrowCursor after mouseExited");

  /* 3. Direct mouseDown/mouseUp inside editor triggers synchronous CoreText hit_test_point & focuses editor */
  int32_t hits_before = st.ct_hit_test_calls;
  CHECK_EQ_I32(prism_macos_host_send_ns_mouse_down(host, 400.0, 82.0, PRISM_MOUSE_BUTTON_LEFT, 1, 0), PRISM_OK, "click editor down");
  CHECK_EQ_I32(prism_macos_host_send_ns_mouse_up(host, 400.0, 82.0, PRISM_MOUSE_BUTTON_LEFT, 1, 0), PRISM_OK, "click editor up");
  st = prism_macos_host_get_stats(host);
  CHECK(st.ct_hit_test_calls > hits_before, "clicking editor invoked CoreText hit_test_point synchronously");
  CHECK_EQ_I32(prism_macos_host_query_workspace_snapshot(host, &snap), PRISM_OK, "snap after editor click");
  CHECK(u16_equals_ascii(snap.focused_key_utf16, snap.focused_key_utf16_len, "editor-row-0"), "click focused editor-row-0");

  /* 4. Full Tab / Shift+Tab focus ring traversal + Modal FocusTrap containment + Escape restore */
  const uint16_t u16_tab[1] = {'\t'};
  const uint16_t u16_backtab[1] = {0x0019U};
  const uint16_t u16_esc[1] = {0x001BU};
  const char *ring_after_editor[6] = {
      "btn-status", "tree-root", "btn-modal", "btn-reorder", "btn-menu", "editor-row-0"};
  for (int idx = 0; idx < 6; idx++) {
    CHECK_EQ_I32(prism_macos_host_send_ns_key_down(host, 0x30, u16_tab, 1, u16_tab, 1, 0, 0), PRISM_OK, "Tab ring step");
    CHECK_EQ_I32(prism_macos_host_query_workspace_snapshot(host, &snap), PRISM_OK, "snap Tab ring");
    CHECK(u16_equals_ascii(snap.focused_key_utf16, snap.focused_key_utf16_len, ring_after_editor[idx]),
          "Tab traversed expected focus ring order");
  }
  CHECK_EQ_I32(
      prism_macos_host_send_ns_key_down(host, 0x30, u16_backtab, 1, u16_backtab, 1, PRISM_MODIFIER_SHIFT, 0),
      PRISM_OK,
      "Shift+Tab reverse step");
  CHECK_EQ_I32(prism_macos_host_query_workspace_snapshot(host, &snap), PRISM_OK, "snap Shift+Tab");
  CHECK(u16_equals_ascii(snap.focused_key_utf16, snap.focused_key_utf16_len, "btn-menu"), "Shift+Tab moved back to btn-menu");
  CHECK_EQ_I32(prism_macos_host_send_ns_key_down(host, 0x30, u16_tab, 1, u16_tab, 1, 0, 0), PRISM_OK, "Tab back to editor-row-0");

  /* Open modal FocusTrap dialog */
  CHECK_EQ_I32(prism_macos_host_send_workspace_action(host, PRISM_WORKSPACE_ACTION_OPEN_MODAL, 0, 0), PRISM_OK, "open modal");
  CHECK_EQ_I32(prism_macos_host_query_interaction_state(host, &ist), PRISM_OK, "ist modal open");
  CHECK_EQ_I32(ist.trap_depth, 1, "FocusTrap depth == 1");
  CHECK(u16_equals_ascii(ist.focused_key_utf16, ist.focused_key_utf16_len, "modal-confirm"), "modal focused confirm");

  const char *trap_seq[4] = {"modal-cancel", "modal-confirm", "modal-cancel", "modal-confirm"};
  for (int idx = 0; idx < 4; idx++) {
    CHECK_EQ_I32(prism_macos_host_send_ns_key_down(host, 0x30, u16_tab, 1, u16_tab, 1, 0, 0), PRISM_OK, "Tab inside modal trap");
    CHECK_EQ_I32(prism_macos_host_query_interaction_state(host, &ist), PRISM_OK, "ist modal Tab");
    CHECK_EQ_I32(ist.trap_depth, 1, "FocusTrap depth stays 1");
    CHECK(u16_equals_ascii(ist.focused_key_utf16, ist.focused_key_utf16_len, trap_seq[idx]),
          "Tab strictly trapped inside modal");
  }
  CHECK_EQ_I32(
      prism_macos_host_send_ns_key_down(host, 0x30, u16_backtab, 1, u16_backtab, 1, PRISM_MODIFIER_SHIFT, 0),
      PRISM_OK,
      "Shift+Tab inside modal trap");
  CHECK_EQ_I32(prism_macos_host_query_interaction_state(host, &ist), PRISM_OK, "ist modal Shift+Tab");
  CHECK(u16_equals_ascii(ist.focused_key_utf16, ist.focused_key_utf16_len, "modal-cancel"),
        "Shift+Tab trapped inside modal");

  /* Clicking outside the modal on editor-row-0 cannot steal focus while FocusTrap is active */
  CHECK_EQ_I32(prism_macos_host_send_ns_mouse_down(host, 400.0, 82.0, PRISM_MOUSE_BUTTON_LEFT, 1, 0), PRISM_OK, "click outside modal down");
  CHECK_EQ_I32(prism_macos_host_send_ns_mouse_up(host, 400.0, 82.0, PRISM_MOUSE_BUTTON_LEFT, 1, 0), PRISM_OK, "click outside modal up");
  CHECK_EQ_I32(prism_macos_host_query_interaction_state(host, &ist), PRISM_OK, "ist after outside click");
  CHECK_EQ_I32(ist.trap_depth, 1, "FocusTrap still active after outside click");
  CHECK(u16_equals_ascii(ist.focused_key_utf16, ist.focused_key_utf16_len, "modal-cancel"),
        "outside click could not steal focus from active modal FocusTrap");

  /* Escape dismisses modal and restores focus to editor-row-0 */
  CHECK_EQ_I32(prism_macos_host_send_ns_key_down(host, 0x35, u16_esc, 1, u16_esc, 1, 0, 0), PRISM_OK, "Escape closes modal");
  CHECK_EQ_I32(prism_macos_host_query_interaction_state(host, &ist), PRISM_OK, "ist post Escape");
  CHECK_EQ_I32(ist.trap_depth, 0, "FocusTrap depth == 0 after Escape");
  CHECK(u16_equals_ascii(ist.focused_key_utf16, ist.focused_key_utf16_len, "editor-row-0"),
        "Escape restored focus to editor-row-0");

  /* 5. Right-click ContextMenu open & item select via real AppKit rightMouseDown/Up */
  CHECK_EQ_I32(prism_macos_host_send_ns_mouse_down(host, 400.0, 118.0, PRISM_MOUSE_BUTTON_RIGHT, 1, 0), PRISM_OK, "rightMouseDown");
  CHECK_EQ_I32(prism_macos_host_send_ns_mouse_up(host, 400.0, 118.0, PRISM_MOUSE_BUTTON_RIGHT, 1, 0), PRISM_OK, "rightMouseUp");
  CHECK_EQ_I32(prism_macos_host_query_workspace_snapshot(host, &snap), PRISM_OK, "snap context menu open");
  CHECK_EQ_I32(snap.context_menu_open, 1, "context menu opened on right click");

  CHECK_EQ_I32(prism_macos_host_send_ns_mouse_down(host, 416.0, 134.0, PRISM_MOUSE_BUTTON_LEFT, 1, 0), PRISM_OK, "click menu item down");
  CHECK_EQ_I32(prism_macos_host_send_ns_mouse_up(host, 416.0, 134.0, PRISM_MOUSE_BUTTON_LEFT, 1, 0), PRISM_OK, "click menu item up");
  CHECK_EQ_I32(prism_macos_host_query_workspace_snapshot(host, &snap), PRISM_OK, "snap context menu selected");
  CHECK_EQ_I32(snap.context_menu_open, 0, "context menu closed after selection");
  CHECK(u16_equals_ascii(snap.last_menu_action_utf16, snap.last_menu_action_utf16_len, "pin-row"),
        "context menu selected pin-row");

  /* 6. Strict zero-leak teardown */
  prism_session_diagnostics_t final_diag;
  prism_macos_host_stats_t final_stats;
  memset(&final_diag, 0, sizeof(final_diag));
  memset(&final_stats, 0, sizeof(final_stats));
  size_t leaked = prism_macos_host_destroy(host, &final_diag, &final_stats);
  CHECK_EQ_I32((int32_t)leaked, 0, "interaction suite pool leaked 0");
  CHECK_EQ_I32(final_diag.delta_clean, 1, "delta_clean == 1");
  CHECK_EQ_I32(final_diag.layout_clean, 1, "layout_clean == 1");
  CHECK_EQ_I32(final_diag.scene_strictly_clean, 1, "scene_strictly_clean == 1");
  CHECK_EQ_I32(final_diag.router_strictly_clean, 1, "router_strictly_clean == 1");
  CHECK_EQ_I32(final_diag.focus_clean, 1, "focus_clean == 1");
  CHECK_EQ_I32(final_diag.registered_editors, 0, "registered_editors == 0");
  CHECK_EQ_I32(final_diag.registered_node_cursors, 0, "registered_node_cursors == 0");
  CHECK_EQ_I32(final_diag.is_strictly_clean, 1, "is_strictly_clean == 1");
  CHECK_EQ_I32(final_stats.ct_live_count, 0, "ct_live_count == 0");
  CHECK_EQ_I32(final_stats.ct_alloc_count, final_stats.ct_release_count, "ct_alloc == ct_release");
  CHECK_EQ_I32(final_stats.pool_violation_count, 0, "pool_violation_count == 0");

  printf("  [ok] m02_2_cross_edge_split_drag_focustrap_wheel_cursor_context_menu_and_exit "
         "(cursor_changes=%d, hit_tests=%d, ct_live=%d)\n",
         final_stats.cursor_change_count,
         final_stats.ct_hit_test_calls,
         final_stats.ct_live_count);
}

/* ---- Q-06 M-02.1 macOS NSAccessibility tree, screen flip, focus notifications, actions & ARC zero-leak tests ---- */

typedef struct macos_a11y_focus_obs_ctx {
  prism_macos_host_t *host;
  int32_t call_count;
  int32_t reentrancy_errors;
  int32_t query_ok_count;
  int32_t last_prev_id;
  int32_t last_cur_id;
} macos_a11y_focus_obs_ctx_t;

static void macos_a11y_test_focus_observer(
    void *ctx,
    int32_t previous_id,
    int32_t current_id,
    id posted_element) {
  macos_a11y_focus_obs_ctx_t *o = (macos_a11y_focus_obs_ctx_t *)ctx;
  if (o == NULL) {
    return;
  }
  o->call_count += 1;
  o->last_prev_id = previous_id;
  o->last_cur_id = current_id;
  /*
   * Proof of D-04 non-reentrancy: calling bridge query synchronously inside the
   * OS focus notification observer MUST succeed (PRISM_OK, never PRISM_ERR_REENTRANCY).
   */
  if (o->host != NULL) {
    prism_interaction_state_t ist;
    int32_t rc = prism_macos_host_query_interaction_state(o->host, &ist);
    if (rc == PRISM_ERR_REENTRANCY) {
      o->reentrancy_errors += 1;
    } else if (rc == PRISM_OK) {
      o->query_ok_count += 1;
    }
  }
  if ([posted_element isKindOfClass:[PrismA11yElement class]]) {
    (void)[(PrismA11yElement *)posted_element accessibilityFrame];
    (void)[(PrismA11yElement *)posted_element accessibilityValue];
  }
}

static void collect_a11y_elements_recursive(
    id root,
    NSMutableArray<PrismA11yElement *> *out,
    int32_t depth) {
  if (root == nil || depth > 64) {
    return;
  }
  NSArray *kids = nil;
  if ([root isKindOfClass:[NSView class]]) {
    kids = [(NSView *)root accessibilityChildren];
  } else if ([root isKindOfClass:[PrismA11yElement class]]) {
    PrismA11yElement *elem = (PrismA11yElement *)root;
    [out addObject:elem];
    kids = [elem accessibilityChildren];
  }
  for (id child in kids) {
    collect_a11y_elements_recursive(child, out, depth + 1);
  }
}

static PrismA11yElement *find_a11y_element(
    NSView *view,
    NSAccessibilityRole role,
    NSAccessibilitySubrole subrole,
    NSString *title) {
  PrismA11yElement *found = nil;
  @autoreleasepool {
    NSMutableArray<PrismA11yElement *> *all = [NSMutableArray array];
    collect_a11y_elements_recursive(view, all, 0);
    for (PrismA11yElement *elem in all) {
      NSAccessibilityRole r = [elem accessibilityRole];
      if (role != nil && (r == nil || ![r isEqualToString:role])) {
        continue;
      }
      NSAccessibilitySubrole sr = [elem accessibilitySubrole];
      if (subrole != nil) {
        if (sr == nil || ![sr isEqualToString:subrole]) {
          continue;
        }
      } else if (role != nil && [role isEqualToString:NSAccessibilityRowRole] && sr != nil) {
        /* Distinguish plain Row (subrole == nil) from TreeItem (AXOutlineRow). */
        continue;
      }
      NSString *t = [elem accessibilityTitle];
      if (title != nil && (t == nil || ![t isEqualToString:title])) {
        continue;
      }
      found = elem;
      break;
    }
  }
  return found;
}

static int32_t count_a11y_elements(
    NSView *view,
    NSAccessibilityRole role,
    NSAccessibilitySubrole subrole) {
  int32_t count = 0;
  @autoreleasepool {
    NSMutableArray<PrismA11yElement *> *all = [NSMutableArray array];
    collect_a11y_elements_recursive(view, all, 0);
    for (PrismA11yElement *elem in all) {
      NSAccessibilityRole r = [elem accessibilityRole];
      if (role != nil && (r == nil || ![r isEqualToString:role])) {
        continue;
      }
      NSAccessibilitySubrole sr = [elem accessibilitySubrole];
      if (subrole != nil) {
        if (sr == nil || ![sr isEqualToString:subrole]) {
          continue;
        }
      } else if (role != nil &&
                 ([role isEqualToString:NSAccessibilityRowRole] ||
                  [role isEqualToString:NSAccessibilityGroupRole]) &&
                 sr != nil) {
        continue;
      }
      count += 1;
    }
  }
  return count;
}

static int verify_all_exposed_frames_match_screen_flip(
    const prism_macos_host_t *host,
    NSView *view,
    prism_rect_t win_content) {
  const prism_a11y_tree_t *tree = prism_macos_host_get_a11y_tree(host);
  if (tree == NULL || view == nil) {
    return 0;
  }
  int ok = 1;
  @autoreleasepool {
    NSMutableArray<PrismA11yElement *> *all = [NSMutableArray array];
    collect_a11y_elements_recursive(view, all, 0);
    if ([all count] == 0) {
      ok = 0;
    } else {
      for (PrismA11yElement *elem in all) {
        const prism_a11y_node_t *node = prism_a11y_tree_find(tree, elem.prismNodeId);
        if (node == NULL) {
          ok = 0;
          break;
        }
        NSRect frame = [elem accessibilityFrame];
        double exp_x = win_content.x + node->bounds.x;
        double exp_y = win_content.y + win_content.height - (node->bounds.y + node->bounds.height);
        if (fabs((double)frame.origin.x - exp_x) > 0.05 ||
            fabs((double)frame.origin.y - exp_y) > 0.05 ||
            fabs((double)frame.size.width - node->bounds.width) > 0.05 ||
            fabs((double)frame.size.height - node->bounds.height) > 0.05) {
          fprintf(stderr,
                  "FAIL frame mismatch node=%d got=(%.2f,%.2f,%.2f,%.2f) exp=(%.2f,%.2f,%.2f,%.2f)\n",
                  elem.prismNodeId,
                  (double)frame.origin.x,
                  (double)frame.origin.y,
                  (double)frame.size.width,
                  (double)frame.size.height,
                  exp_x,
                  exp_y,
                  node->bounds.width,
                  node->bounds.height);
          ok = 0;
          break;
        }
      }
    }
  }
  return ok;
}

/* ---- Test 25 (Q-06 M-02.1): APP_KIND_COUNTER NSAccessibility tree, screen flip, actions, pixels, focus order & closed-window negative control ---- */

static void test_m02_1_macos_a11y_counter_tree_coords_actions_pixels_and_focus_order(void) {
  g_tests_run += 1;

  int32_t live_before = prism_macos_a11y_live_element_count();
  CHECK_EQ_I32(live_before, 0, "a11y global live elements == 0 before Counter test");

  prism_macos_host_config_t cfg = prism_macos_host_default_config(PRISM_APP_KIND_COUNTER);
  cfg.logical_width = 420.0;
  cfg.logical_height = 320.0;
  cfg.scale_factor = 1.0;
  cfg.requested_backend = PRISM_MACOS_BACKEND_AUTO;

  prism_macos_host_t *host = prism_macos_host_create(&cfg);
  CHECK(host != NULL, "create macOS Counter host for NSAccessibility test");

  macos_a11y_focus_obs_ctx_t obs;
  memset(&obs, 0, sizeof(obs));
  obs.host = host;
  prism_macos_host_set_a11y_focus_observer(host, macos_a11y_test_focus_observer, &obs);

  CHECK_EQ_I32(prism_macos_host_set_window_origin(host, 120.0, 240.0), PRISM_OK, "set Counter origin (120,240)");
  CHECK_EQ_I32(prism_macos_host_render_frame(host), PRISM_OK, "render Counter frame 0");

  /* Verify role tag mapping covers all 13 roles and rejects unknown tags. */
  for (int32_t r = PRISM_A11Y_ROLE_MIN; r <= PRISM_A11Y_ROLE_MAX; r++) {
    CHECK(prism_macos_a11y_role_for_tag(r) != nil, "every valid role tag 1..13 maps to NSAccessibilityRole");
  }
  CHECK(prism_macos_a11y_role_for_tag(0) == nil, "unknown role tag 0 returns nil");
  CHECK(prism_macos_a11y_role_for_tag(99) == nil, "unknown role tag 99 returns nil");

  int32_t inc_id = 0;
  int32_t theme_id = 0;
  int32_t stale_close_press_ok = -1;
  int32_t stale_close_role_nil = 0;
  int32_t stale_close_frame_zero = 0;

  @autoreleasepool {
    NSView *view = prism_macos_host_get_nsview(host);
    NSWindow *window = prism_macos_host_get_nswindow(host);
    CHECK(view != nil && window != nil, "host NSView and NSWindow available");
    CHECK(![view isAccessibilityElement], "PrismHostView isAccessibilityElement == NO");

    NSArray *topKids = [view accessibilityChildren];
    CHECK_EQ_I32((int32_t)[topKids count], 1, "PrismHostView has 1 root Window a11y child");
    PrismA11yElement *winElem = topKids[0];
    CHECK([[winElem accessibilityRole] isEqualToString:NSAccessibilityWindowRole], "root role == AXWindow");
    CHECK([winElem accessibilityParent] == view, "root parent == PrismHostView");
    CHECK([winElem accessibilityWindow] == window, "root accessibilityWindow == PrismHostWindow");

    PrismA11yElement *counterElem =
        find_a11y_element(view, NSAccessibilityGroupRole, nil, @"Counter");
    PrismA11yElement *incElem =
        find_a11y_element(view, NSAccessibilityButtonRole, nil, @"Increment");
    PrismA11yElement *themeElem =
        find_a11y_element(view, NSAccessibilityButtonRole, nil, @"Theme");
    CHECK(counterElem != nil && incElem != nil && themeElem != nil,
          "Counter, Increment, and Theme elements found via real NSAccessibility traversal");
    CHECK([[counterElem accessibilityValue] isEqualToString:@"Count: 0"], "initial Counter value == Count: 0");
    CHECK([incElem isAccessibilityEnabled], "Increment isAccessibilityEnabled == YES");
    CHECK([themeElem accessibilityValue] == nil, "Theme initially unchecked");
    CHECK([incElem isAccessibilitySelectorAllowed:@selector(accessibilityPerformPress)],
          "Increment allows accessibilityPerformPress");
    CHECK(![incElem isAccessibilitySelectorAllowed:@selector(setAccessibilityValue:)],
          "Increment does not advertise setAccessibilityValue:");

    inc_id = incElem.prismNodeId;
    theme_id = themeElem.prismNodeId;

    /* Verify exact macOS screen bottom-left coordinate flip for Increment (16,56,160,40) and all exposed nodes. */
    prism_rect_t win_content;
    CHECK_EQ_I32(prism_macos_host_get_window_content_screen_rect(host, &win_content), PRISM_OK, "get Counter screen rect");
    CHECK(verify_all_exposed_frames_match_screen_flip(host, view, win_content),
          "all Counter exposed elements match exact bottom-left screen coordinate flip at 1x");

    NSRect incFrame = [incElem accessibilityFrame];
    double exp_inc_x = win_content.x + 16.0;
    double exp_inc_y = win_content.y + win_content.height - (56.0 + 40.0);
    CHECK(fabs((double)incFrame.origin.x - exp_inc_x) < 0.05 &&
              fabs((double)incFrame.origin.y - exp_inc_y) < 0.05 &&
              fabs((double)incFrame.size.width - 160.0) < 0.05 &&
              fabs((double)incFrame.size.height - 40.0) < 0.05,
          "Increment accessibilityFrame exactly matches (16,56,160,40) flipped to screen bottom-left");

    /* Verify accessibilityHitTest: on Increment button center in global screen coordinates. */
    NSPoint incCenterScreen = NSMakePoint(NSMidX(incFrame), NSMidY(incFrame));
    id hitElem = [view accessibilityHitTest:incCenterScreen];
    CHECK(hitElem == incElem, "accessibilityHitTest at Increment screen center returns incElem");

    /* Snapshot backing pixels before assistive Press, then verify real Press updates both value & pixels. */
    int32_t pw = 0, ph = 0;
    prism_macos_host_get_physical_size(host, &pw, &ph);
    size_t pbytes = (size_t)pw * (size_t)ph * 4U;
    uint8_t *px_before = (uint8_t *)malloc(pbytes);
    uint8_t *px_after = (uint8_t *)malloc(pbytes);
    CHECK(px_before != NULL && px_after != NULL, "alloc Counter pixel buffers");
    CHECK_EQ_I32(prism_macos_host_read_pixels(host, px_before, pbytes), PRISM_OK, "read Counter px_before");

    CHECK([incElem accessibilityPerformPress] == YES, "Increment accessibilityPerformPress == YES");
    CHECK([[counterElem accessibilityValue] isEqualToString:@"Count: 1"],
          "Counter accessibilityValue updated to Count: 1 after real accessibilityPerformPress");

    CHECK_EQ_I32(prism_macos_host_read_pixels(host, px_after, pbytes), PRISM_OK, "read Counter px_after");
    const prism_a11y_node_t *cnt_node =
        prism_a11y_tree_find(prism_macos_host_get_a11y_tree(host), counterElem.prismNodeId);
    CHECK(cnt_node != NULL, "Counter node present in mirror tree");
    int32_t diff_cnt = count_differing_pixels(
        px_before,
        px_after,
        pw,
        ph,
        (int32_t)floor(cnt_node->bounds.x),
        (int32_t)floor(cnt_node->bounds.y),
        (int32_t)ceil(cnt_node->bounds.x + cnt_node->bounds.width),
        (int32_t)ceil(cnt_node->bounds.y + cnt_node->bounds.height));
    CHECK(diff_cnt > 0, "Counter label backing pixels visibly changed inside accessibilityFrame region");
    free(px_before);
    free(px_after);

    /* Theme Press toggles checked state with 0 layout patches & O(1) incremental a11y upsert. */
    CHECK([themeElem accessibilityPerformPress] == YES, "Theme accessibilityPerformPress == YES");
    CHECK([[themeElem accessibilityValue] isEqual:@(1)], "Theme accessibilityValue == @(1) after Press");
    prism_frame_stats_t fstats;
    CHECK_EQ_I32(prism_macos_host_get_frame_stats(host, &fstats), PRISM_OK, "get frame stats after Theme Press");
    CHECK_EQ_I32(fstats.layout_patches, 0, "Theme toggle caused 0 layout patches");
    const prism_a11y_tree_t *tree = prism_macos_host_get_a11y_tree(host);
    CHECK_EQ_I32(tree->last_upsert_count, 1, "Theme toggle emitted strictly 1 a11y upsert");
    CHECK_EQ_I32(tree->last_remove_count, 0, "Theme toggle emitted 0 a11y removes");

    /* IdleTick emits strictly 0 a11y updates. */
    prism_macos_host_stats_t st_pre_idle = prism_macos_host_get_stats(host);
    prism_host_event_t ev_idle = prism_event_idle_tick();
    CHECK_EQ_I32(prism_macos_host_dispatch_event(host, &ev_idle), PRISM_OK, "IdleTick ok");
    prism_macos_host_stats_t st_post_idle = prism_macos_host_get_stats(host);
    CHECK_EQ_I32(st_post_idle.a11y_update_calls, st_pre_idle.a11y_update_calls, "IdleTick emits 0 a11y updates");

    /* Ordered focus transfer via setAccessibilityFocused:YES + non-reentrant observer proof (D-04). */
    prism_macos_host_clear_a11y_focus_notifications(host);
    obs.call_count = 0;
    obs.query_ok_count = 0;
    obs.reentrancy_errors = 0;

    [incElem setAccessibilityFocused:YES];
    CHECK([view accessibilityFocusedUIElement] == incElem, "view focused element == incElem");
    CHECK([window accessibilityFocusedUIElement] == incElem, "window focused element == incElem");
    CHECK([incElem isAccessibilityFocused] == YES, "incElem isAccessibilityFocused == YES");

    [themeElem setAccessibilityFocused:YES];
    CHECK([view accessibilityFocusedUIElement] == themeElem, "view focused element == themeElem");
    CHECK([themeElem isAccessibilityFocused] == YES, "themeElem isAccessibilityFocused == YES");
    CHECK([incElem isAccessibilityFocused] == NO, "incElem isAccessibilityFocused == NO");

    CHECK_EQ_I32(prism_macos_host_get_a11y_focus_notification_count(host), 2, "exactly 2 focus notifications posted");
    prism_macos_a11y_focus_notif_t fn0, fn1;
    CHECK_EQ_I32(prism_macos_host_get_a11y_focus_notification(host, 0, &fn0), PRISM_OK, "read focus notif 0");
    CHECK_EQ_I32(prism_macos_host_get_a11y_focus_notification(host, 1, &fn1), PRISM_OK, "read focus notif 1");
    CHECK_EQ_I32(fn0.previous_id, 0, "notif 0 prev == 0");
    CHECK_EQ_I32(fn0.current_id, inc_id, "notif 0 cur == inc_id");
    CHECK_EQ_I32(fn1.previous_id, inc_id, "notif 1 prev == inc_id");
    CHECK_EQ_I32(fn1.current_id, theme_id, "notif 1 cur == theme_id");
    CHECK_EQ_I32(obs.call_count, 2, "focus observer ran twice");
    CHECK_EQ_I32(obs.query_ok_count, 2, "synchronous bridge query inside OS focus notification succeeded (in_host_callback==0)");
    CHECK_EQ_I32(obs.reentrancy_errors, 0, "0 reentrancy errors during OS focus notification");

    /* Resize + 2x Retina updates root Window & button accessibilityFrame accurately. */
    prism_host_event_t ev_res = prism_event_resize(640.0, 480.0, 2.0);
    CHECK_EQ_I32(prism_macos_host_dispatch_event(host, &ev_res), PRISM_OK, "Resize Counter to 640x480@2x");
    prism_rect_t win_content_2x;
    CHECK_EQ_I32(prism_macos_host_get_window_content_screen_rect(host, &win_content_2x), PRISM_OK, "get 2x screen rect");
    CHECK(verify_all_exposed_frames_match_screen_flip(host, view, win_content_2x),
          "all Counter elements match exact bottom-left screen coordinate flip at 640x480@2x");

    /* Close via HostEvent::Close while retaining strong ref to `incElem`: negative control must safely reject. */
    PrismA11yElement *retainedClosedElem = incElem;
    prism_host_event_t ev_close = prism_event_close();
    CHECK_EQ_I32(prism_macos_host_dispatch_event(host, &ev_close), PRISM_OK, "HostEvent::Close ok");
    CHECK_EQ_I32((int32_t)[[view accessibilityChildren] count], 0, "closed window exposes 0 a11y children");
    CHECK([view accessibilityFocusedUIElement] == nil, "closed window exposes nil focused element");

    stale_close_press_ok = [retainedClosedElem accessibilityPerformPress] ? 1 : 0;
    stale_close_role_nil = ([retainedClosedElem accessibilityRole] == nil) ? 1 : 0;
    stale_close_frame_zero = NSEqualRects([retainedClosedElem accessibilityFrame], NSZeroRect) ? 1 : 0;
    [retainedClosedElem setAccessibilityFocused:YES];
    [retainedClosedElem setAccessibilityValue:@"stale"];

    /* Destroy host while `retainedClosedElem` is STILL strongly held -> zero UAF under ASan! */
    prism_session_diagnostics_t final_diag_inner;
    prism_macos_host_stats_t final_stats_inner;
    memset(&final_diag_inner, 0, sizeof(final_diag_inner));
    memset(&final_stats_inner, 0, sizeof(final_stats_inner));
    size_t leaked_inner = prism_macos_host_destroy(host, &final_diag_inner, &final_stats_inner);
    host = NULL;
    CHECK_EQ_I32((int32_t)leaked_inner, 0, "Counter a11y pool leaked 0");
    CHECK_EQ_I32(final_diag_inner.a11y_clean, 1, "Counter a11y_clean == 1");
    CHECK_EQ_I32(final_diag_inner.is_strictly_clean, 1, "Counter is_strictly_clean == 1");
    CHECK_EQ_I32(final_stats_inner.ct_live_count, 0, "Counter ct_live == 0");
    CHECK_EQ_I32(final_stats_inner.a11y_live_node_count, 0, "Counter a11y_live_node_count == 0");
    CHECK_EQ_I32(final_stats_inner.a11y_element_live_count, 0, "Counter a11y_element_live_count == 0");
    CHECK_EQ_I32(final_stats_inner.a11y_decode_errors, 0, "Counter a11y_decode_errors == 0");
    CHECK_EQ_I32(final_stats_inner.a11y_reentrancy_errors, 0, "Counter a11y_reentrancy_errors == 0");

    /* Post-destroy negative control: calling NSAccessibility methods after host free must never UAF! */
    CHECK([retainedClosedElem accessibilityPerformPress] == NO, "post-destroy element rejects Press");
    CHECK([retainedClosedElem accessibilityPerformScrollIntoView] == NO, "post-destroy element rejects ScrollIntoView");
    CHECK([retainedClosedElem accessibilityRole] == nil, "post-destroy element role == nil");
    CHECK([retainedClosedElem accessibilityParent] == nil, "post-destroy element parent == nil");
    CHECK_EQ_I32((int32_t)[[retainedClosedElem accessibilityChildren] count], 0, "post-destroy element children == 0");
    CHECK(NSEqualRects([retainedClosedElem accessibilityFrame], NSZeroRect), "post-destroy element frame == NSZeroRect");
    [retainedClosedElem setAccessibilityFocused:YES];
    [retainedClosedElem setAccessibilityValue:@"post-destroy"];
    [retainedClosedElem setAccessibilityDisclosed:YES];
    retainedClosedElem = nil;
    incElem = nil;
    themeElem = nil;
    counterElem = nil;
    winElem = nil;
  }

  CHECK_EQ_I32(stale_close_press_ok, 0, "closed-window PrismA11yElement safely rejects accessibilityPerformPress");
  CHECK_EQ_I32(stale_close_role_nil, 1, "closed-window PrismA11yElement reports nil accessibilityRole");
  CHECK_EQ_I32(stale_close_frame_zero, 1, "closed-window PrismA11yElement reports NSZeroRect accessibilityFrame");
  CHECK_EQ_I32(prism_macos_a11y_live_element_count(), 0, "global PrismA11yElement live count == 0 after Counter teardown");

  printf("  [ok] m02_1_macos_a11y_counter_tree_coords_actions_pixels_and_focus_order "
         "(a11y_live=%d, ct_live=%d)\n",
         prism_macos_a11y_live_element_count(),
         prism_macos_text_global_live_count());
}

/* ---- Test 26 (Q-06 M-02.1, R-04): APP_KIND_WORKSPACE all 13 roles, 5 actions, 100k bound, scroll/split/2x Retina coords, modal isolation & ARC zero leak ---- */

static void test_m02_1_macos_a11y_workspace_all_13_roles_5_actions_100k_bound_scroll_retina_and_modal(void) {
  g_tests_run += 1;

  CHECK_EQ_I32(prism_macos_a11y_live_element_count(), 0, "a11y global live elements == 0 before Workspace test");

  prism_macos_host_config_t cfg = prism_macos_host_default_config(PRISM_APP_KIND_WORKSPACE);
  cfg.logical_width = 960.0;
  cfg.logical_height = 600.0;
  cfg.scale_factor = 1.0;
  cfg.requested_backend = PRISM_MACOS_BACKEND_AUTO;
  cfg.use_isolated_pasteboard = 1;

  prism_macos_host_t *host = prism_macos_host_create(&cfg);
  CHECK(host != NULL, "create macOS Workspace host for NSAccessibility test");

  macos_a11y_focus_obs_ctx_t obs;
  memset(&obs, 0, sizeof(obs));
  obs.host = host;
  prism_macos_host_set_a11y_focus_observer(host, macos_a11y_test_focus_observer, &obs);

  CHECK_EQ_I32(prism_macos_host_set_window_origin(host, 140.0, 260.0), PRISM_OK, "set Workspace origin (140,260)");
  CHECK_EQ_I32(prism_macos_host_render_frame(host), PRISM_OK, "render Workspace frame 0");

  uint32_t roles_seen_mask = 0U;
  int32_t peak_live_elements = 0;

  @autoreleasepool {
    NSView *view = prism_macos_host_get_nsview(host);
    NSWindow *window = prism_macos_host_get_nswindow(host);
    CHECK(view != nil && window != nil, "Workspace NSView & NSWindow valid");

    prism_rect_t win_content;
    CHECK_EQ_I32(prism_macos_host_get_window_content_screen_rect(host, &win_content), PRISM_OK, "get Workspace screen rect");
    CHECK(verify_all_exposed_frames_match_screen_flip(host, view, win_content),
          "all initial Workspace elements match bottom-left screen coordinate flip at 1x");

    /* 1. Verify initial roles (10 of 13; Menu, MenuItem, Dialog verified below) & 100,000-row constant bound. */
    CHECK_EQ_I32(count_a11y_elements(view, NSAccessibilityWindowRole, nil), 1, "1 AXWindow");
    CHECK_EQ_I32(count_a11y_elements(view, NSAccessibilitySplitGroupRole, nil), 1, "1 AXSplitGroup");
    CHECK(count_a11y_elements(view, NSAccessibilityGroupRole, nil) >= 3, ">= 3 AXGroup");
    CHECK_EQ_I32(count_a11y_elements(view, NSAccessibilityListRole, nil), 1, "1 AXList");
    CHECK_EQ_I32(count_a11y_elements(view, NSAccessibilityRowRole, NSAccessibilityOutlineRowSubrole), 11, "11 TreeItem (AXRow+AXOutlineRow)");
    CHECK_EQ_I32(count_a11y_elements(view, NSAccessibilityTableRole, nil), 1, "1 AXTable");
    CHECK(count_a11y_elements(view, NSAccessibilityRowRole, nil) >= 10, ">= 10 visible AXRow");
    CHECK(count_a11y_elements(view, NSAccessibilityCellRole, nil) >= 30, ">= 30 AXCell");
    CHECK(count_a11y_elements(view, NSAccessibilityTextFieldRole, nil) >= 5, ">= 5 AXTextField");
    CHECK(count_a11y_elements(view, NSAccessibilityButtonRole, nil) >= 9, ">= 9 AXButton");
    roles_seen_mask |= (1U << 0) | (1U << 1) | (1U << 2) | (1U << 3) | (1U << 4) |
                       (1U << 5) | (1U << 6) | (1U << 7) | (1U << 8) | (1U << 9);

    int32_t live_init = prism_macos_a11y_live_element_count();
    peak_live_elements = live_init;
    CHECK(live_init > 20 && live_init <= 160,
          "100,000-row Workspace live PrismA11yElement count strictly bounded <= 160");

    PrismA11yElement *tableElem =
        find_a11y_element(view, NSAccessibilityTableRole, nil, @"Workspace Table");
    PrismA11yElement *navList =
        find_a11y_element(view, NSAccessibilityListRole, nil, @"Navigation Tree");
    PrismA11yElement *row0Elem =
        find_a11y_element(view, NSAccessibilityRowRole, nil, @"Row #0");
    PrismA11yElement *editor0 =
        find_a11y_element(view, NSAccessibilityTextFieldRole, nil, @"Editor #0");
    PrismA11yElement *inspect1 =
        find_a11y_element(view, NSAccessibilityButtonRole, nil, @"Inspect #1");
    PrismA11yElement *modalBtn =
        find_a11y_element(view, NSAccessibilityButtonRole, nil, @"Modal");
    PrismA11yElement *reorderBtn =
        find_a11y_element(view, NSAccessibilityButtonRole, nil, @"Reorder");
    PrismA11yElement *menuBtn =
        find_a11y_element(view, NSAccessibilityButtonRole, nil, @"Menu");
    PrismA11yElement *archiveItem =
        find_a11y_element(view, NSAccessibilityRowRole, NSAccessibilityOutlineRowSubrole, @"Archive");
    PrismA11yElement *statusElem =
        find_a11y_element(view, NSAccessibilityGroupRole, nil, @"Workspace Status");

    CHECK(tableElem != nil && navList != nil && row0Elem != nil && editor0 != nil &&
              inspect1 != nil && modalBtn != nil && reorderBtn != nil && menuBtn != nil &&
              archiveItem != nil && statusElem != nil,
          "all core Workspace NSAccessibility elements discovered");
    CHECK_EQ_I32((int32_t)[tableElem accessibilityRowCount], 100000, "Workspace Table exposes row_count == 100000");
    CHECK_EQ_I32((int32_t)[tableElem accessibilityColumnCount], 3, "Workspace Table exposes col_count == 3");
    NSUInteger visibleRowCount = 0;
    @autoreleasepool {
      visibleRowCount = [[tableElem accessibilityVisibleRows] count];
    }
    CHECK(visibleRowCount >= 10 && visibleRowCount <= 25,
          "Workspace Table accessibilityVisibleRows bounded <= 25");
    CHECK_EQ_I32((int32_t)[row0Elem accessibilityIndex], 0, "Row #0 accessibilityIndex == 0");
    CHECK_EQ_I32((int32_t)[navList accessibilityRowCount], 11, "Navigation Tree initial row_count == 11");
    CHECK([[editor0 accessibilityValue] isEqualToString:@"Hello"], "Editor #0 initial accessibilityValue == Hello");
    CHECK_EQ_I32((int32_t)[editor0 accessibilityNumberOfCharacters], 5, "Editor #0 numberOfCharacters == 5");

    /* 2. Action 1 (Focus) + Action 2 (SetValue with embedded NUL & Emoji surrogate pair) + pixel verification. */
    [editor0 setAccessibilityFocused:YES];
    CHECK([view accessibilityFocusedUIElement] == editor0, "Editor #0 focused via setAccessibilityFocused:YES");
    CHECK([window accessibilityFocusedUIElement] == editor0, "window accessibilityFocusedUIElement == Editor #0");

    /* CaretBlinkTick emits 0 a11y updates. */
    prism_macos_host_stats_t st_pre_blink = prism_macos_host_get_stats(host);
    CHECK_EQ_I32(prism_macos_host_send_caret_blink_tick(host), PRISM_OK, "CaretBlinkTick ok");
    CHECK_EQ_I32(prism_macos_host_get_stats(host).a11y_update_calls, st_pre_blink.a11y_update_calls,
                 "CaretBlinkTick emits 0 a11y updates");

    int32_t pw1 = 0, ph1 = 0;
    prism_macos_host_get_physical_size(host, &pw1, &ph1);
    size_t bytes1 = (size_t)pw1 * (size_t)ph1 * 4U;
    uint8_t *px_before = (uint8_t *)malloc(bytes1);
    uint8_t *px_after = (uint8_t *)malloc(bytes1);
    CHECK(px_before != NULL && px_after != NULL, "alloc Workspace pixel buffers");
    CHECK_EQ_I32(prism_macos_host_read_pixels(host, px_before, bytes1), PRISM_OK, "read px before SetValue");

    const uint16_t payload_units[5] = {'A', 0x0000U, 0xD83DU, 0xDE00U, '!'};
    NSString *payloadStr = [[NSString alloc] initWithCharacters:(const unichar *)payload_units length:5];
    [editor0 setAccessibilityValue:payloadStr];

    NSString *readVal = (NSString *)[editor0 accessibilityValue];
    CHECK(readVal != nil && [readVal length] == 5, "Editor #0 SetValue readback UTF-16 length == 5");
    uint16_t read_units[5] = {0, 0, 0, 0, 0};
    [readVal getCharacters:(unichar *)read_units range:NSMakeRange(0, 5)];
    CHECK(u16_equals_units(read_units, 5, payload_units, 5),
          "Editor #0 SetValue preserved embedded NUL and Emoji surrogate pair verbatim");
    NSRange selAfterSet = [editor0 accessibilitySelectedTextRange];
    CHECK_EQ_I32((int32_t)selAfterSet.location, 5, "Editor #0 caret at UTF-16 offset 5 after SetValue");
    CHECK_EQ_I32((int32_t)selAfterSet.length, 0, "Editor #0 selection length == 0 after SetValue");
    CHECK_EQ_I32((int32_t)[editor0 accessibilityNumberOfCharacters], 5, "Editor #0 numberOfCharacters == 5");

    /* Cmd+A updates UTF-16 accessibilitySelectedTextRange & accessibilitySelectedText. */
    const uint16_t u16_a[1] = {'a'};
    CHECK_EQ_I32(prism_macos_host_send_ns_key_down(host, 0x00, u16_a, 1, u16_a, 1, PRISM_MODIFIER_META, 0),
                 PRISM_OK, "Cmd+A on Editor #0");
    NSRange selAll = [editor0 accessibilitySelectedTextRange];
    CHECK_EQ_I32((int32_t)selAll.location, 0, "Cmd+A selectedTextRange.location == 0");
    CHECK_EQ_I32((int32_t)selAll.length, 5, "Cmd+A selectedTextRange.length == 5");
    NSString *selText = [editor0 accessibilitySelectedText];
    CHECK(selText != nil && [selText length] == 5, "Cmd+A accessibilitySelectedText length == 5");

    /* Confirm offscreen backing pixels visibly updated inside Editor #0 bounds. */
    CHECK_EQ_I32(prism_macos_host_read_pixels(host, px_after, bytes1), PRISM_OK, "read px after SetValue+Cmd+A");
    const prism_a11y_node_t *ed_node =
        prism_a11y_tree_find(prism_macos_host_get_a11y_tree(host), editor0.prismNodeId);
    CHECK(ed_node != NULL, "Editor #0 node in mirror tree");
    int32_t ed_diff = count_differing_pixels(
        px_before,
        px_after,
        pw1,
        ph1,
        (int32_t)floor(ed_node->bounds.x),
        (int32_t)floor(ed_node->bounds.y),
        (int32_t)ceil(ed_node->bounds.x + ed_node->bounds.width),
        (int32_t)ceil(ed_node->bounds.y + ed_node->bounds.height));
    CHECK(ed_diff > 20, "Editor #0 backing pixels visibly updated after SetValue + Cmd+A");
    free(px_before);
    free(px_after);

    /* 3. Action 3 (Press): Inspect #1 button & Context Menu (roles #11 Menu & #12 MenuItem). */
    CHECK([inspect1 accessibilityPerformPress] == YES, "Inspect #1 accessibilityPerformPress == YES");
    NSString *statusVal = (NSString *)[statusElem accessibilityValue];
    CHECK(statusVal != nil && [statusVal containsString:@"Inspect: 1"],
          "Workspace Status updated to contain 'Inspect: 1'");

    CHECK([menuBtn accessibilityPerformPress] == YES, "Menu button accessibilityPerformPress == YES");
    CHECK_EQ_I32(count_a11y_elements(view, NSAccessibilityMenuRole, nil), 1, "1 AXMenu exposed when ContextMenu open");
    CHECK_EQ_I32(count_a11y_elements(view, NSAccessibilityMenuItemRole, nil), 3, "3 AXMenuItem exposed when ContextMenu open");
    roles_seen_mask |= (1U << 10) | (1U << 11);

    PrismA11yElement *pinItem =
        find_a11y_element(view, NSAccessibilityMenuItemRole, nil, @"Pin Active Row");
    CHECK(pinItem != nil, "Pin Active Row AXMenuItem found");
    CHECK([pinItem accessibilityPerformPress] == YES, "Pin Active Row accessibilityPerformPress == YES");
    CHECK_EQ_I32(count_a11y_elements(view, NSAccessibilityMenuRole, nil), 0, "AXMenu unmounted after MenuItem Press");
    CHECK_EQ_I32(count_a11y_elements(view, NSAccessibilityMenuItemRole, nil), 0, "AXMenuItem unmounted after MenuItem Press");
    prism_workspace_snapshot_t snap;
    CHECK_EQ_I32(prism_macos_host_query_workspace_snapshot(host, &snap), PRISM_OK, "query snap after menu press");
    CHECK(u16_equals_ascii(snap.last_menu_action_utf16, snap.last_menu_action_utf16_len, "pin-row"),
          "last_menu_action == pin-row");

    /* 4. Action 4 (ExpandCollapse): Archive TreeItem expands 11 -> 24, idempotent YES, collapses 24 -> 11. */
    CHECK(![archiveItem isAccessibilityDisclosed], "Archive initially collapsed");
    [archiveItem setAccessibilityDisclosed:YES];
    CHECK([archiveItem isAccessibilityDisclosed], "Archive expanded after setAccessibilityDisclosed:YES");
    CHECK_EQ_I32((int32_t)[navList accessibilityRowCount], 24, "Navigation Tree row_count == 24 after expand");
    int32_t expanded_tree_items =
        count_a11y_elements(view, NSAccessibilityRowRole, NSAccessibilityOutlineRowSubrole);
    CHECK(expanded_tree_items > 11 && expanded_tree_items <= 24,
          "virtualized Navigation Tree mounts > 11 and <= 24 TreeItem elements after expand");
    CHECK(prism_macos_a11y_live_element_count() <= 160, "live elements remain <= 160 after Tree expand");
    /* Idempotent setAccessibilityDisclosed:YES keeps Archive expanded. */
    [archiveItem setAccessibilityDisclosed:YES];
    CHECK([archiveItem isAccessibilityDisclosed], "repeated setAccessibilityDisclosed:YES is idempotent");
    CHECK_EQ_I32((int32_t)[navList accessibilityRowCount], 24, "row_count stays 24 on repeated expand");
    /* Collapse back to 11. */
    [archiveItem setAccessibilityDisclosed:NO];
    CHECK(![archiveItem isAccessibilityDisclosed], "Archive collapsed after setAccessibilityDisclosed:NO");
    CHECK_EQ_I32((int32_t)[navList accessibilityRowCount], 11, "Navigation Tree row_count == 11 after collapse");

    /* 5. Real scrollWheel + SplitPane drag + 2.0x Retina DPI hot-switch: accessibilityFrame tracks every move. */
    NSRect edFrameBeforeScroll = [editor0 accessibilityFrame];
    CHECK_EQ_I32(prism_macos_host_send_ns_scroll_wheel(host, 400.0, 200.0, 0.0, 10.0, 1, 0),
                 PRISM_OK, "scrollWheel +10px on table");
    NSRect edFrameAfterScroll = [editor0 accessibilityFrame];
    CHECK(fabs((double)(edFrameAfterScroll.origin.y - edFrameBeforeScroll.origin.y) - 10.0) < 0.05,
          "scrollWheel +10px shifts Editor #0 bottom-left screen Y up by +10.0pt");
    CHECK(verify_all_exposed_frames_match_screen_flip(host, view, win_content),
          "all Workspace elements match flipped screen coords after scrollWheel");
    NSPoint edScrolledCenter = NSMakePoint(NSMidX(edFrameAfterScroll), NSMidY(edFrameAfterScroll));
    CHECK([view accessibilityHitTest:edScrolledCenter] == editor0,
          "accessibilityHitTest hits scrolled Editor #0 at shifted screen coordinates");

    /* SplitPane drag from 224 -> 300 (+76pt) shifts right pane Modal button X by +76pt. */
    NSRect modalFrameBeforeSplit = [modalBtn accessibilityFrame];
    CHECK_EQ_I32(prism_macos_host_send_ns_mouse_move(host, 224.0, 200.0, 0), PRISM_OK, "split move");
    CHECK_EQ_I32(prism_macos_host_send_ns_mouse_down(host, 224.0, 200.0, PRISM_MOUSE_BUTTON_LEFT, 1, 0), PRISM_OK, "split down");
    CHECK_EQ_I32(prism_macos_host_send_ns_mouse_drag(host, 300.0, 200.0, PRISM_MOUSE_BUTTON_LEFT, 0), PRISM_OK, "split drag 300");
    CHECK_EQ_I32(prism_macos_host_send_ns_mouse_up(host, 300.0, 200.0, PRISM_MOUSE_BUTTON_LEFT, 1, 0), PRISM_OK, "split up 300");
    NSRect modalFrameAfterSplit = [modalBtn accessibilityFrame];
    CHECK(fabs((double)(modalFrameAfterSplit.origin.x - modalFrameBeforeSplit.origin.x) - 76.0) < 0.5,
          "SplitPane drag +76pt shifts Modal button accessibilityFrame X by +76pt");
    CHECK(verify_all_exposed_frames_match_screen_flip(host, view, win_content),
          "all Workspace elements match flipped screen coords after SplitPane drag");

    /* Reset split so coordinates match default layout, then hot-switch to 2.0x Retina DPI. */
    CHECK_EQ_I32(prism_macos_host_send_workspace_action(host, PRISM_WORKSPACE_ACTION_RESET_SPLIT, 0, 0),
                 PRISM_OK, "reset split");
    CHECK_EQ_I32(prism_macos_host_trigger_backing_scale_change(host, 2.0), PRISM_OK, "Retina 2.0x hot-switch");
    int32_t pw2 = 0, ph2 = 0;
    prism_macos_host_get_physical_size(host, &pw2, &ph2);
    CHECK_EQ_I32(pw2, 1920, "2.0x phys_w == 1920");
    CHECK_EQ_I32(ph2, 1200, "2.0x phys_h == 1200");
    prism_rect_t win_content_2x;
    CHECK_EQ_I32(prism_macos_host_get_window_content_screen_rect(host, &win_content_2x), PRISM_OK, "get 2x screen rect");
    CHECK(verify_all_exposed_frames_match_screen_flip(host, view, win_content_2x),
          "all Workspace elements match flipped screen coords at 2.0x Retina");
    /* Cross-verify 2.0x Retina rendered backing pixels align inside Editor #0 accessibilityFrame. */
    size_t bytes2 = (size_t)pw2 * (size_t)ph2 * 4U;
    uint8_t *px_2x = (uint8_t *)malloc(bytes2);
    CHECK(px_2x != NULL, "alloc 2x pixel buffer for a11y alignment check");
    CHECK_EQ_I32(prism_macos_host_read_pixels(host, px_2x, bytes2), PRISM_OK, "read 2x pixels");
    NSRect edFrame2x = [editor0 accessibilityFrame];
    double ed2_lx = (double)edFrame2x.origin.x - win_content_2x.x;
    double ed2_ly = win_content_2x.height - ((double)edFrame2x.origin.y - win_content_2x.y + (double)edFrame2x.size.height);
    int32_t ed2_non_white = count_non_bg_pixels(
        px_2x,
        pw2,
        ph2,
        (int32_t)floor(ed2_lx * 2.0),
        (int32_t)floor(ed2_ly * 2.0),
        (int32_t)ceil((ed2_lx + (double)edFrame2x.size.width) * 2.0),
        (int32_t)ceil((ed2_ly + (double)edFrame2x.size.height) * 2.0),
        255,
        255,
        255);
    CHECK(ed2_non_white > 100, "2.0x Retina backing contains rendered Editor #0 pixels inside accessibilityFrame");
    free(px_2x);

    /* 6. Scroll to row 50000 of 100,000-row table + Action 5 (ScrollIntoView via NSAccessibilityCustomAction). */
    row0Elem = nil;
    inspect1 = nil;
    CHECK_EQ_I32(prism_macos_host_send_workspace_action(host, PRISM_WORKSPACE_ACTION_SCROLL_TABLE_TO_ROW, 50000, 0),
                 PRISM_OK, "scroll table to row 50000");
    prism_macos_host_stats_t st_50k = prism_macos_host_get_stats(host);
    int32_t live_50k = prism_macos_a11y_live_element_count();
    if (live_50k > peak_live_elements) peak_live_elements = live_50k;
    CHECK(st_50k.a11y_element_live_count <= 160 && live_50k <= 160,
          "live PrismA11yElement count stays <= 160 at row 50000 of 100,000");
    PrismA11yElement *row50000 =
        find_a11y_element(view, NSAccessibilityRowRole, nil, @"Row #50000");
    CHECK(row50000 != nil, "Row #50000 exposed in AXTable at scroll row 50000");
    CHECK_EQ_I32((int32_t)[row50000 accessibilityIndex], 50000, "Row #50000 accessibilityIndex == 50000");

    NSArray<NSAccessibilityCustomAction *> *customActions = [editor0 accessibilityCustomActions];
    CHECK(customActions != nil && [customActions count] == 1, "Editor #0 advertises 1 NSAccessibilityCustomAction");
    NSAccessibilityCustomAction *scrollAction = customActions[0];
    CHECK([scrollAction.name isEqualToString:@"ScrollIntoView"], "custom action name == ScrollIntoView");
    CHECK(scrollAction.target == editor0 &&
              scrollAction.selector == @selector(accessibilityPerformScrollIntoView),
          "custom action targets editor0 accessibilityPerformScrollIntoView");
    CHECK([(PrismA11yElement *)scrollAction.target accessibilityPerformScrollIntoView] == YES,
          "ScrollIntoView custom action returned YES");
    CHECK_EQ_I32(prism_macos_host_query_workspace_snapshot(host, &snap), PRISM_OK, "query snap after ScrollIntoView");
    CHECK(fabs(snap.table_scroll_y) < 0.05, "ScrollIntoView scrolled table back to row 0 (scroll_y == 0)");

    /* 7. Modal FocusTrap isolation (role #13 Dialog), negative controls & exact focus notification order. */
    [modalBtn setAccessibilityFocused:YES];
    CHECK([view accessibilityFocusedUIElement] == modalBtn, "Modal button focused before opening modal");
    prism_macos_host_clear_a11y_focus_notifications(host);
    obs.call_count = 0;
    obs.query_ok_count = 0;
    obs.reentrancy_errors = 0;

    int32_t modal_btn_id = modalBtn.prismNodeId;
    NSRect bgReorderFrameBefore = [reorderBtn accessibilityFrame];
    NSPoint bgReorderCenter = NSMakePoint(NSMidX(bgReorderFrameBefore), NSMidY(bgReorderFrameBefore));

    CHECK([modalBtn accessibilityPerformPress] == YES, "Modal button accessibilityPerformPress opens modal");
    CHECK_EQ_I32(count_a11y_elements(view, NSAccessibilityGroupRole, NSAccessibilityDialogSubrole), 1,
                 "1 AXGroup+AXDialog exposed when modal open");
    roles_seen_mask |= (1U << 12);

    PrismA11yElement *dialogElem =
        find_a11y_element(view, NSAccessibilityGroupRole, NSAccessibilityDialogSubrole, @"Confirm Dialog");
    PrismA11yElement *confirmBtn =
        find_a11y_element(view, NSAccessibilityButtonRole, nil, @"Confirm");
    PrismA11yElement *cancelBtn =
        find_a11y_element(view, NSAccessibilityButtonRole, nil, @"Cancel");
    CHECK(dialogElem != nil && confirmBtn != nil && cancelBtn != nil,
          "Confirm Dialog, Confirm, and Cancel elements exposed during modal");
    int32_t confirm_btn_id = confirmBtn.prismNodeId;

    /* Background controls MUST disappear from accessibilityChildren & reject all actions & hit-tests! */
    CHECK(find_a11y_element(view, NSAccessibilityButtonRole, nil, @"Modal") == nil,
          "background Modal button hidden from accessibilityChildren during modal");
    CHECK(find_a11y_element(view, NSAccessibilityButtonRole, nil, @"Reorder") == nil,
          "background Reorder button hidden from accessibilityChildren during modal");
    CHECK(find_a11y_element(view, NSAccessibilityButtonRole, nil, @"Inspect #1") == nil,
          "background Inspect #1 button hidden from accessibilityChildren during modal");
    CHECK(find_a11y_element(view, NSAccessibilityTableRole, nil, @"Workspace Table") == nil,
          "background Workspace Table hidden from accessibilityChildren during modal");
    CHECK(![reorderBtn isAccessibilityElement], "retained bg reorderBtn isAccessibilityElement == NO during modal");
    CHECK([reorderBtn accessibilityRole] == nil, "retained bg reorderBtn accessibilityRole == nil during modal");
    CHECK(NSEqualRects([reorderBtn accessibilityFrame], NSZeroRect),
          "retained bg reorderBtn accessibilityFrame == NSZeroRect during modal");

    prism_macos_host_stats_t st_pre_rej = prism_macos_host_get_stats(host);
    CHECK([reorderBtn accessibilityPerformPress] == NO,
          "negative control: background Reorder button rejects accessibilityPerformPress during modal");
    [reorderBtn setAccessibilityFocused:YES];
    CHECK([view accessibilityFocusedUIElement] == confirmBtn,
          "negative control: background Focus rejected; focus stays on Confirm inside modal");
    CHECK([view accessibilityHitTest:bgReorderCenter] != reorderBtn,
          "negative control: accessibilityHitTest does not return modal-hidden background button");
    prism_macos_host_stats_t st_post_rej = prism_macos_host_get_stats(host);
    CHECK(st_post_rej.a11y_actions_rejected >= st_pre_rej.a11y_actions_rejected + 2,
          "rejected background actions recorded in host telemetry");

    /* Close modal via Confirm button Press -> background controls restored & focus restored in exact order! */
    CHECK([confirmBtn accessibilityPerformPress] == YES, "Confirm button accessibilityPerformPress closes modal");
    CHECK_EQ_I32(count_a11y_elements(view, NSAccessibilityGroupRole, NSAccessibilityDialogSubrole), 0,
                 "Dialog gone after Confirm Press");
    CHECK(find_a11y_element(view, NSAccessibilityButtonRole, nil, @"Modal") == modalBtn,
          "background Modal button restored to accessibilityChildren after modal close");
    CHECK(find_a11y_element(view, NSAccessibilityButtonRole, nil, @"Reorder") == reorderBtn,
          "background Reorder button restored to accessibilityChildren after modal close");
    CHECK([reorderBtn isAccessibilityElement] == YES, "reorderBtn isAccessibilityElement == YES after modal close");
    CHECK([view accessibilityFocusedUIElement] == modalBtn,
          "focus restored to Modal button after closing modal");

    CHECK_EQ_I32(prism_macos_host_get_a11y_focus_notification_count(host), 2,
                 "exact 2 focus notifications across modal open + close");
    prism_macos_a11y_focus_notif_t mf0, mf1;
    CHECK_EQ_I32(prism_macos_host_get_a11y_focus_notification(host, 0, &mf0), PRISM_OK, "modal notif 0");
    CHECK_EQ_I32(prism_macos_host_get_a11y_focus_notification(host, 1, &mf1), PRISM_OK, "modal notif 1");
    CHECK_EQ_I32(mf0.previous_id, modal_btn_id, "modal notif 0 prev == modal_btn_id");
    CHECK_EQ_I32(mf0.current_id, confirm_btn_id, "modal notif 0 cur == confirm_btn_id");
    CHECK_EQ_I32(mf1.previous_id, confirm_btn_id, "modal notif 1 prev == confirm_btn_id");
    CHECK_EQ_I32(mf1.current_id, modal_btn_id, "modal notif 1 cur == modal_btn_id");
    CHECK_EQ_I32(obs.call_count, 2, "modal focus observer called twice");
    CHECK_EQ_I32(obs.query_ok_count, 2, "0 reentrancy on modal focus notifications");
    CHECK_EQ_I32(obs.reentrancy_errors, 0, "obs.reentrancy_errors == 0");

    CHECK_EQ_I32(prism_macos_host_query_workspace_snapshot(host, &snap), PRISM_OK, "query final snap");
    CHECK_EQ_I32(snap.modal_open, 0, "modal_open == 0");
    CHECK_EQ_I32(snap.modal_confirm_count, 1, "modal_confirm_count == 1");
  }

  /* All 13 distinct accessibility roles observed via live NSAccessibility traversal! */
  CHECK_EQ_I32((int32_t)roles_seen_mask, (1 << 13) - 1, "all 13 accessibility roles verified live on macOS");

  /* Strict zero-leak teardown across ARC, CoreText, and MoonBit! */
  prism_session_diagnostics_t final_diag;
  prism_macos_host_stats_t final_stats;
  memset(&final_diag, 0, sizeof(final_diag));
  memset(&final_stats, 0, sizeof(final_stats));
  size_t leaked = prism_macos_host_destroy(host, &final_diag, &final_stats);
  CHECK_EQ_I32((int32_t)leaked, 0, "Workspace a11y pool leaked 0");
  CHECK_EQ_I32(final_diag.a11y_clean, 1, "Workspace a11y_clean == 1");
  CHECK_EQ_I32(final_diag.is_strictly_clean, 1, "Workspace is_strictly_clean == 1");
  CHECK_EQ_I32(final_stats.ct_live_count, 0, "Workspace ct_live == 0");
  CHECK_EQ_I32(final_stats.a11y_live_node_count, 0, "Workspace a11y_live_node_count == 0");
  CHECK_EQ_I32(final_stats.a11y_element_live_count, 0, "Workspace a11y_element_live_count == 0");
  CHECK_EQ_I32(final_stats.a11y_decode_errors, 0, "Workspace a11y_decode_errors == 0");
  CHECK_EQ_I32(final_stats.a11y_reentrancy_errors, 0, "Workspace a11y_reentrancy_errors == 0");
  CHECK_EQ_I32(prism_macos_a11y_live_element_count(), 0,
               "global PrismA11yElement live count == 0 after Workspace teardown");

  printf("  [ok] m02_1_macos_a11y_workspace_all_13_roles_5_actions_100k_bound_scroll_retina_and_modal "
         "(roles=13/13, peak_elems=%d<=160, actions=%d, rejected=%d, a11y_live=%d, ct_live=%d)\n",
         peak_live_elements,
         final_stats.a11y_actions_dispatched,
         final_stats.a11y_actions_rejected,
         prism_macos_a11y_live_element_count(),
         final_stats.ct_live_count);
}

/* ---- Test 27 (Q-06 M-02.1): Multi-window NSAccessibility isolation, full-reset rebuild & ARC zero-leak ---- */

static void test_m02_1_macos_a11y_multiwindow_isolation_and_full_reset(void) {
  g_tests_run += 1;

  CHECK_EQ_I32(prism_macos_a11y_live_element_count(), 0, "a11y global live elements == 0 before multiwindow test");

  prism_macos_host_config_t cfg_a = prism_macos_host_default_config(PRISM_APP_KIND_COUNTER);
  cfg_a.logical_width = 400.0;
  cfg_a.logical_height = 300.0;
  cfg_a.scale_factor = 1.0;

  prism_macos_host_config_t cfg_b = prism_macos_host_default_config(PRISM_APP_KIND_COUNTER);
  cfg_b.logical_width = 420.0;
  cfg_b.logical_height = 320.0;
  cfg_b.scale_factor = 2.0;

  prism_macos_host_t *win_a = prism_macos_host_create(&cfg_a);
  prism_macos_host_t *win_b = prism_macos_host_create(&cfg_b);
  CHECK(win_a != NULL && win_b != NULL, "create two concurrent macOS windows");
  CHECK_EQ_I32(prism_macos_host_render_frame(win_a), PRISM_OK, "render win_a");
  CHECK_EQ_I32(prism_macos_host_render_frame(win_b), PRISM_OK, "render win_b");

  int32_t count_a_only = 0;
  int32_t count_b_only = 0;

  @autoreleasepool {
    NSView *view_a = prism_macos_host_get_nsview(win_a);
    NSView *view_b = prism_macos_host_get_nsview(win_b);
    PrismA11yElement *inc_a = find_a11y_element(view_a, NSAccessibilityButtonRole, nil, @"Increment");
    PrismA11yElement *cnt_a = find_a11y_element(view_a, NSAccessibilityGroupRole, nil, @"Counter");
    PrismA11yElement *inc_b = find_a11y_element(view_b, NSAccessibilityButtonRole, nil, @"Increment");
    PrismA11yElement *cnt_b = find_a11y_element(view_b, NSAccessibilityGroupRole, nil, @"Counter");
    CHECK(inc_a != nil && cnt_a != nil && inc_b != nil && cnt_b != nil, "both windows expose independent elements");
    CHECK(inc_a != inc_b, "distinct PrismA11yElement instances across windows");

    CHECK([inc_a accessibilityPerformPress] == YES, "press win_a Increment");
    CHECK([[cnt_a accessibilityValue] isEqualToString:@"Count: 1"], "win_a Counter == Count: 1");
    CHECK([[cnt_b accessibilityValue] isEqualToString:@"Count: 0"], "win_b Counter unaffected (Count: 0)");

    count_a_only = prism_macos_host_get_stats(win_a).a11y_element_live_count;
    count_b_only = prism_macos_host_get_stats(win_b).a11y_element_live_count;
    CHECK_EQ_I32(prism_macos_a11y_live_element_count(), count_a_only + count_b_only,
                 "global live elements == sum of both windows");

    /* Request full reset on win_a and verify zero element leak after rebuild. */
    CHECK_EQ_I32(prism_macos_host_a11y_request_full_reset(win_a), PRISM_OK, "request full reset on win_a");
    CHECK_EQ_I32(prism_macos_host_render_frame(win_a), PRISM_OK, "render win_a after full reset");
    CHECK_EQ_I32(prism_macos_host_get_stats(win_a).a11y_element_live_count, count_a_only,
                 "win_a element count stable after full reset");
    PrismA11yElement *cnt_a2 = find_a11y_element(view_a, NSAccessibilityGroupRole, nil, @"Counter");
    CHECK(cnt_a2 != nil && [[cnt_a2 accessibilityValue] isEqualToString:@"Count: 1"],
          "win_a rebuilt tree preserves Count: 1");
  }

  /* Destroy win_a first -> win_b remains intact, global count drops cleanly to win_b's count. */
  prism_session_diagnostics_t diag_a, diag_b;
  prism_macos_host_stats_t st_a, st_b;
  CHECK_EQ_I32((int32_t)prism_macos_host_destroy(win_a, &diag_a, &st_a), 0, "win_a pool leaked 0");
  CHECK_EQ_I32(diag_a.a11y_clean, 1, "win_a a11y_clean == 1");
  CHECK_EQ_I32(prism_macos_a11y_live_element_count(), count_b_only,
               "destroying win_a leaves strictly win_b elements alive");

  @autoreleasepool {
    NSView *view_b = prism_macos_host_get_nsview(win_b);
    PrismA11yElement *inc_b = find_a11y_element(view_b, NSAccessibilityButtonRole, nil, @"Increment");
    PrismA11yElement *cnt_b = find_a11y_element(view_b, NSAccessibilityGroupRole, nil, @"Counter");
    CHECK(inc_b != nil && cnt_b != nil, "win_b elements intact after win_a destroyed");
    CHECK([inc_b accessibilityPerformPress] == YES, "win_b Increment still works");
    CHECK([[cnt_b accessibilityValue] isEqualToString:@"Count: 1"], "win_b Counter updated to Count: 1");
  }

  CHECK_EQ_I32((int32_t)prism_macos_host_destroy(win_b, &diag_b, &st_b), 0, "win_b pool leaked 0");
  CHECK_EQ_I32(diag_b.a11y_clean, 1, "win_b a11y_clean == 1");
  CHECK_EQ_I32(diag_b.is_strictly_clean, 1, "shared runtime strictly clean after both windows closed");
  CHECK_EQ_I32(prism_macos_a11y_live_element_count(), 0, "global PrismA11yElement live count == 0");

  printf("  [ok] m02_1_macos_a11y_multiwindow_isolation_and_full_reset (win_a=%d, win_b=%d, a11y_live=%d)\n",
         count_a_only,
         count_b_only,
         prism_macos_a11y_live_element_count());
}

/* ---- Test 28 (Q-07 M-02.1): macOS native NSMenu incremental sync, performKeyEquivalent:, popup NSMenu, modal synergy & rebuilds ---- */

static void test_m02_1_macos_native_menu_sync_shortcuts_popup_modal_and_rebuilds(void) {
  g_tests_run += 1;

  CHECK_EQ_I32(prism_macos_menu_live_object_count(), 0, "menu_live == 0 before native menu test");

  prism_macos_host_config_t cfg = prism_macos_host_default_config(PRISM_APP_KIND_WORKSPACE);
  cfg.logical_width = 1000.0;
  cfg.logical_height = 600.0;
  cfg.scale_factor = 1.0;
  cfg.requested_backend = PRISM_MACOS_BACKEND_AUTO;
  cfg.use_isolated_pasteboard = 1;

  prism_macos_host_t *host = prism_macos_host_create(&cfg);
  CHECK(host != NULL, "create workspace host for macOS native menu test");
  CHECK_EQ_I32(prism_macos_host_render_frame(host), PRISM_OK, "render initial frame");

  prism_workspace_snapshot_t snap;
  prism_interaction_state_t ist;
  prism_macos_host_stats_t st;
  CHECK_EQ_I32(prism_macos_host_query_workspace_snapshot(host, &snap), PRISM_OK, "initial snap");
  CHECK_EQ_I32(snap.app_menu_command_count, 0, "initial app_menu_command_count == 0");
  CHECK_EQ_I32(snap.menu_can_save, 1, "initial menu_can_save == 1");
  CHECK_EQ_I32(snap.menu_auto_save_checked, 0, "initial menu_auto_save_checked == 0");

  @autoreleasepool {
    NSMenu *mainMenu = prism_macos_host_get_main_menu(host);
    CHECK(mainMenu != nil, "mainMenu created");
    CHECK([NSApp mainMenu] == mainMenu, "NSApp.mainMenu attached to workspace host");
    CHECK(![mainMenu autoenablesItems], "mainMenu autoenablesItems == NO");
    CHECK_EQ_I32((int32_t)[[mainMenu itemArray] count], 4,
                 "4 top menus: slot 0 Application Menu + File, View, Window");

    NSMenuItem *appTop = [mainMenu itemAtIndex:0];
    NSMenu *appMenu = [appTop submenu];
    CHECK(appTop != nil && appMenu != nil, "slot 0 Application Menu present");
    CHECK_EQ_I32((int32_t)[[appMenu itemArray] count], 5,
                 "slot 0 Application Menu has 5 items (Hide, Hide Others, Show All, Sep, Quit)");
    NSMenuItem *fileTop = [mainMenu itemAtIndex:1];
    NSMenuItem *viewTop = [mainMenu itemAtIndex:2];
    NSMenuItem *winTop = [mainMenu itemAtIndex:3];
    CHECK([[fileTop title] isEqualToString:@"File"], "root 1 == File");
    CHECK([[viewTop title] isEqualToString:@"View"], "root 2 == View");
    CHECK([[winTop title] isEqualToString:@"Window"], "root 3 == Window");

    NSMenu *fileMenu = [fileTop submenu];
    NSMenu *viewMenu = [viewTop submenu];
    NSMenu *winMenu = [winTop submenu];
    CHECK(fileMenu != nil && viewMenu != nil && winMenu != nil, "all 3 root submenus present");
    CHECK(![fileMenu autoenablesItems] && ![viewMenu autoenablesItems] && ![winMenu autoenablesItems],
          "all root submenus disable AppKit autoenablesItems");
    CHECK_EQ_I32((int32_t)[[fileMenu itemArray] count], 4, "File menu has 4 entries (New, Save, Sep, Export)");
    CHECK([[fileMenu itemAtIndex:2] isSeparatorItem], "File index 2 is real NSMenuItem separator");

    NSMenuItem *newItem = prism_macos_host_menu_item_for_command(host, PRISM_WORKSPACE_CMD_NEW_ITEM);
    NSMenuItem *saveItem = prism_macos_host_menu_item_for_command(host, PRISM_WORKSPACE_CMD_SAVE);
    NSMenuItem *exportCsvItem = prism_macos_host_menu_item_for_command(host, PRISM_WORKSPACE_CMD_EXPORT_CSV);
    NSMenuItem *autoSaveItem = prism_macos_host_menu_item_for_command(host, PRISM_WORKSPACE_CMD_TOGGLE_AUTO_SAVE);
    NSMenuItem *openModalItem = prism_macos_host_menu_item_for_command(host, PRISM_WORKSPACE_CMD_OPEN_MODAL);
    NSMenuItem *dismissModalItem = prism_macos_host_menu_item_for_command(host, PRISM_WORKSPACE_CMD_DISMISS_MODAL);
    CHECK(newItem != nil && saveItem != nil && exportCsvItem != nil &&
              autoSaveItem != nil && openModalItem != nil && dismissModalItem != nil,
          "all expected NSMenuItems indexed");

    /* Verify multi-level nested submenu File -> Export -> Export CSV */
    NSMenuItem *exportTop = [fileMenu itemAtIndex:3];
    CHECK([[exportTop title] isEqualToString:@"Export"], "nested Export submenu present");
    NSMenu *exportMenu = [exportTop submenu];
    CHECK(exportMenu != nil && ![exportMenu autoenablesItems], "Export submenu has autoenablesItems == NO");
    CHECK([exportMenu itemAtIndex:0] == exportCsvItem, "Export -> Export CSV linked");
    CHECK([[exportCsvItem title] isEqualToString:@"Export CSV"], "Export CSV title matches");
    CHECK([[exportCsvItem keyEquivalent] isEqualToString:@"e"], "Export CSV keyEquivalent == 'e'");
    CHECK([exportCsvItem keyEquivalentModifierMask] ==
              (NSEventModifierFlagCommand | NSEventModifierFlagShift),
          "Export CSV modifier mask == Cmd+Shift");
    CHECK([saveItem isEnabled] == YES, "Save Workspace initially enabled");
    CHECK([[saveItem keyEquivalent] isEqualToString:@"s"], "Save Workspace keyEquivalent == 's'");
    CHECK([saveItem keyEquivalentModifierMask] == NSEventModifierFlagCommand, "Save Workspace Cmd modifier");
    CHECK([autoSaveItem state] == NSControlStateValueOff, "Toggle Auto-Save initially Off");

    /* 1. Independent native popup NSMenu mirroring File submenu & triggering action */
    const prism_menu_tree_t *mtree = prism_macos_host_get_menu_tree(host);
    CHECK(mtree != NULL, "menu mirror tree available");
    const prism_menu_node_t *fileNode = prism_menu_tree_find_by_title_ascii(mtree, "File");
    CHECK(fileNode != NULL, "found File node in mirror tree");
    NSMenu *popupFile = prism_macos_host_create_native_popup_menu(host, fileNode->item_id);
    CHECK(popupFile != nil && ![popupFile autoenablesItems], "native popup NSMenu created with autoenablesItems=NO");
    CHECK_EQ_I32((int32_t)[[popupFile itemArray] count], 4, "popup File menu has 4 entries");
    CHECK([[popupFile itemAtIndex:2] isSeparatorItem], "popup File preserves separator");
    NSMenuItem *popupSave = [popupFile itemAtIndex:1];
    CHECK([[popupSave title] isEqualToString:@"Save Workspace"] && [popupSave isEnabled],
          "popup Save Workspace enabled");
    NSMenuItem *popupExport = [popupFile itemAtIndex:3];
    CHECK([popupExport submenu] != nil &&
              [[[[popupExport submenu] itemAtIndex:0] title] isEqualToString:@"Export CSV"],
          "popup preserves nested Export -> Export CSV");

    [popupFile performActionForItemAtIndex:1];
    CHECK_EQ_I32(prism_macos_host_query_workspace_snapshot(host, &snap), PRISM_OK, "snap after popup Save");
    CHECK_EQ_I32(snap.app_menu_command_count, 1, "popup Save triggered command count == 1");
    CHECK_EQ_I32(snap.last_app_menu_command_id, PRISM_WORKSPACE_CMD_SAVE, "last cmd == SAVE");
    CHECK(u16_equals_ascii(snap.last_menu_action_utf16, snap.last_menu_action_utf16_len, "app-save"),
          "last_menu_action == app-save");

    /* 2. Reactive enabled=false -> O(1) in-place update on same NSMenuItem, 0 triggers across all paths */
    st = prism_macos_host_get_stats(host);
    int32_t creates_before = st.menu_item_create_count;
    int32_t rebuilds_before = st.menu_full_rebuild_count;

    CHECK_EQ_I32(
        prism_macos_host_send_workspace_action(host, PRISM_WORKSPACE_ACTION_TOGGLE_MENU_SAVE_ENABLED, -1, 0),
        PRISM_OK,
        "disable Save Workspace reactively");
    st = prism_macos_host_get_stats(host);
    CHECK_EQ_I32(st.menu_item_create_count, creates_before, "incremental disable created 0 new NSMenuItems");
    CHECK_EQ_I32(st.menu_full_rebuild_count, rebuilds_before, "incremental disable did 0 full rebuilds");
    CHECK(prism_macos_host_menu_item_for_command(host, PRISM_WORKSPACE_CMD_SAVE) == saveItem,
          "Save NSMenuItem pointer identity preserved across incremental sync");
    CHECK([saveItem isEnabled] == NO, "Save NSMenuItem enabled == NO after reactive update");

    /* Disabled negative tests: menu click, performKeyEquivalent:, direct target call, and stale popup */
    [fileMenu performActionForItemAtIndex:1];
    const uint16_t u16_s[1] = {'s'};
    (void)prism_macos_host_perform_menu_key_equivalent(host, 0x01, u16_s, 1, u16_s, 1, PRISM_MODIFIER_META);
    int32_t rej_before = prism_macos_host_get_stats(host).menu_commands_rejected;
#pragma clang diagnostic push
#pragma clang diagnostic ignored "-Warc-performSelector-leaks"
    [[saveItem target] performSelector:[saveItem action] withObject:saveItem];
#pragma clang diagnostic pop
    /* Stale popup NSMenu created before Save was disabled is ALSO blocked by single-authority gate! */
    [popupFile performActionForItemAtIndex:1];
    int32_t rej_after = prism_macos_host_get_stats(host).menu_commands_rejected;
    CHECK(rej_after >= rej_before + 2, "single-authority gate rejected direct & stale-popup disabled triggers");
    CHECK_EQ_I32(prism_macos_host_query_workspace_snapshot(host, &snap), PRISM_OK, "snap after disabled probes");
    CHECK_EQ_I32(snap.app_menu_command_count, 1, "disabled Save Workspace had ZERO triggers across all entrypoints");

    /* 3. Re-enable Save Workspace -> Cmd+S via performKeyEquivalent: fires reliably */
    CHECK_EQ_I32(
        prism_macos_host_send_workspace_action(host, PRISM_WORKSPACE_ACTION_TOGGLE_MENU_SAVE_ENABLED, 1, 0),
        PRISM_OK,
        "re-enable Save Workspace reactively");
    CHECK([saveItem isEnabled] == YES, "Save NSMenuItem enabled == YES again");
    CHECK_EQ_I32(
        prism_macos_host_perform_menu_key_equivalent(host, 0x01, u16_s, 1, u16_s, 1, PRISM_MODIFIER_META),
        1,
        "Cmd+S performKeyEquivalent: handled");
    CHECK_EQ_I32(prism_macos_host_query_workspace_snapshot(host, &snap), PRISM_OK, "snap after Cmd+S");
    CHECK_EQ_I32(snap.app_menu_command_count, 2, "Cmd+S incremented command count -> 2");

    /* 4. Reactive Checkbox toggle via Cmd+Shift+T & direct View menu click */
    const uint16_t u16_t[1] = {'t'};
    const uint16_t u16_T[1] = {'T'};
    CHECK_EQ_I32(
        prism_macos_host_perform_menu_key_equivalent(
            host, 0x11, u16_T, 1, u16_t, 1, PRISM_MODIFIER_META | PRISM_MODIFIER_SHIFT),
        1,
        "Cmd+Shift+T handled");
    CHECK_EQ_I32(prism_macos_host_query_workspace_snapshot(host, &snap), PRISM_OK, "snap after checkbox ON");
    CHECK_EQ_I32(snap.menu_auto_save_checked, 1, "menu_auto_save_checked == 1");
    CHECK([autoSaveItem state] == NSControlStateValueOn, "Toggle Auto-Save NSMenuItem state == On");
    CHECK_EQ_I32(snap.app_menu_command_count, 3, "command count == 3");

    [viewMenu performActionForItemAtIndex:0];
    CHECK_EQ_I32(prism_macos_host_query_workspace_snapshot(host, &snap), PRISM_OK, "snap after checkbox OFF");
    CHECK_EQ_I32(snap.menu_auto_save_checked, 0, "menu_auto_save_checked == 0");
    CHECK([autoSaveItem state] == NSControlStateValueOff, "Toggle Auto-Save NSMenuItem state == Off");
    CHECK_EQ_I32(snap.app_menu_command_count, 4, "command count == 4");

    /* 5. Nested Export -> Export CSV via Cmd+Shift+E */
    const uint16_t u16_e[1] = {'e'};
    const uint16_t u16_E[1] = {'E'};
    CHECK_EQ_I32(
        prism_macos_host_perform_menu_key_equivalent(
            host, 0x0E, u16_E, 1, u16_e, 1, PRISM_MODIFIER_META | PRISM_MODIFIER_SHIFT),
        1,
        "Cmd+Shift+E handled");
    CHECK_EQ_I32(prism_macos_host_query_workspace_snapshot(host, &snap), PRISM_OK, "snap after Export CSV");
    CHECK_EQ_I32(snap.app_menu_command_count, 5, "command count == 5");
    CHECK_EQ_I32(snap.last_app_menu_command_id, PRISM_WORKSPACE_CMD_EXPORT_CSV, "last cmd == EXPORT_CSV");

    /* 6. Modal FocusTrap synergy: open modal via Cmd+Shift+M -> controlled items disabled, Dismiss Modal active */
    const uint16_t u16_m[1] = {'m'};
    const uint16_t u16_M[1] = {'M'};
    const uint16_t u16_n[1] = {'n'};
    const uint16_t u16_d[1] = {'d'};
    const uint16_t u16_D[1] = {'D'};
    CHECK_EQ_I32(
        prism_macos_host_perform_menu_key_equivalent(
            host, 0x2E, u16_M, 1, u16_m, 1, PRISM_MODIFIER_META | PRISM_MODIFIER_SHIFT),
        1,
        "Cmd+Shift+M opens modal");
    CHECK_EQ_I32(prism_macos_host_query_workspace_snapshot(host, &snap), PRISM_OK, "snap modal open");
    CHECK_EQ_I32(prism_macos_host_query_interaction_state(host, &ist), PRISM_OK, "ist modal open");
    CHECK_EQ_I32(snap.modal_open, 1, "modal_open == 1");
    CHECK_EQ_I32(ist.trap_depth, 1, "FocusTrap depth == 1");
    CHECK(u16_equals_ascii(ist.focused_key_utf16, ist.focused_key_utf16_len, "modal-confirm"),
          "modal focused confirm");
    CHECK_EQ_I32(snap.app_menu_command_count, 6, "command count == 6");

    CHECK([newItem isEnabled] == NO, "New Item disabled during modal");
    CHECK([saveItem isEnabled] == NO, "Save Workspace disabled during modal");
    CHECK([exportTop isEnabled] == NO, "Export submenu disabled during modal");
    CHECK([exportCsvItem isEnabled] == NO, "Export CSV disabled during modal");
    CHECK([autoSaveItem isEnabled] == NO, "Toggle Auto-Save disabled during modal");
    CHECK([openModalItem isEnabled] == NO, "Open Confirm Dialog disabled during modal");
    CHECK([dismissModalItem isEnabled] == YES, "Dismiss Modal remains enabled during modal");

    /* Verify fresh root popup NSMenu built during modal reflects modal gating */
    NSMenu *popupDuringModal = prism_macos_host_create_native_popup_menu(host, 0);
    CHECK(popupDuringModal != nil && (int32_t)[[popupDuringModal itemArray] count] == 3,
          "root popup NSMenu during modal has 3 top menus");
    NSMenu *popupWinMenu = [[popupDuringModal itemAtIndex:2] submenu];
    CHECK(popupWinMenu != nil && ![[popupWinMenu itemAtIndex:0] isEnabled] &&
              [[popupWinMenu itemAtIndex:1] isEnabled],
          "popup NSMenu during modal disables Open Confirm Dialog and keeps Dismiss Modal enabled");
    popupDuringModal = nil;
    popupWinMenu = nil;

    /* Attempt modal-disabled accelerators & direct target calls -> 0 triggers! */
    (void)prism_macos_host_perform_menu_key_equivalent(host, 0x2D, u16_n, 1, u16_n, 1, PRISM_MODIFIER_META);
    (void)prism_macos_host_perform_menu_key_equivalent(host, 0x01, u16_s, 1, u16_s, 1, PRISM_MODIFIER_META);
    (void)prism_macos_host_perform_menu_key_equivalent(
        host, 0x0E, u16_E, 1, u16_e, 1, PRISM_MODIFIER_META | PRISM_MODIFIER_SHIFT);
#pragma clang diagnostic push
#pragma clang diagnostic ignored "-Warc-performSelector-leaks"
    [[newItem target] performSelector:[newItem action] withObject:newItem];
    [[exportCsvItem target] performSelector:[exportCsvItem action] withObject:exportCsvItem];
#pragma clang diagnostic pop
    CHECK_EQ_I32(prism_macos_host_query_workspace_snapshot(host, &snap), PRISM_OK, "snap after modal blocked cmds");
    CHECK_EQ_I32(snap.app_menu_command_count, 6, "0 triggers for modal-disabled menu items/accelerators");

    /* Exempt Dismiss Modal closes modal & restores menu enablement */
    CHECK_EQ_I32(
        prism_macos_host_perform_menu_key_equivalent(
            host, 0x02, u16_D, 1, u16_d, 1, PRISM_MODIFIER_META | PRISM_MODIFIER_SHIFT),
        1,
        "Cmd+Shift+D dismisses modal");
    CHECK_EQ_I32(prism_macos_host_query_workspace_snapshot(host, &snap), PRISM_OK, "snap after modal dismiss");
    CHECK_EQ_I32(prism_macos_host_query_interaction_state(host, &ist), PRISM_OK, "ist after modal dismiss");
    CHECK_EQ_I32(snap.modal_open, 0, "modal_open == 0");
    CHECK_EQ_I32(ist.trap_depth, 0, "FocusTrap depth == 0");
    CHECK_EQ_I32(snap.app_menu_command_count, 7, "Dismiss Modal incremented command count -> 7");
    CHECK([newItem isEnabled] == YES && [saveItem isEnabled] == YES &&
              [exportTop isEnabled] == YES && [exportCsvItem isEnabled] == YES,
          "menu enablement restored after modal close");

    /* Confirm nested Export CSV works again immediately after modal dismissal */
    CHECK_EQ_I32(
        prism_macos_host_perform_menu_key_equivalent(
            host, 0x0E, u16_E, 1, u16_e, 1, PRISM_MODIFIER_META | PRISM_MODIFIER_SHIFT),
        1,
        "Cmd+Shift+E works after modal close");
    CHECK_EQ_I32(prism_macos_host_query_workspace_snapshot(host, &snap), PRISM_OK, "snap after post-modal Export");
    CHECK_EQ_I32(snap.app_menu_command_count, 8, "command count == 8 after post-modal Export CSV");
    CHECK_EQ_I32(snap.last_app_menu_command_id, PRISM_WORKSPACE_CMD_EXPORT_CSV, "last cmd == EXPORT_CSV");

    /* 7. Repeated menu rebuilds (>= 6 times) + explicit full reset -> bounded live objects & live reactive bindings */
    popupFile = nil;
    popupSave = nil;
    popupExport = nil;
  }

  int32_t live_before_rebuilds = prism_macos_menu_live_object_count();
  CHECK(live_before_rebuilds > 0, "live menu objects positive before rebuild loop");
  for (int i = 0; i < 6; i++) {
    CHECK_EQ_I32(
        prism_macos_host_send_workspace_action(host, PRISM_WORKSPACE_ACTION_REBUILD_MENU, 0, 0),
        PRISM_OK,
        "rebuild menu iteration");
  }
  CHECK_EQ_I32(prism_macos_host_menu_request_full_reset(host), PRISM_OK, "request menu full reset");
  CHECK_EQ_I32(prism_macos_host_render_frame(host), PRISM_OK, "render after menu full reset");

  int32_t live_after_rebuilds = prism_macos_menu_live_object_count();
  CHECK_EQ_I32(live_after_rebuilds, live_before_rebuilds,
               "6 rebuilds + full reset leaked ZERO NSMenu/NSMenuItem/target objects");
  CHECK_EQ_I32(prism_macos_host_query_workspace_snapshot(host, &snap), PRISM_OK, "snap after rebuilds");
  CHECK_EQ_I32(snap.menu_rebuild_count, 6, "menu_rebuild_count == 6");

  /* Verify reactive checkbox binding still works on rebuilt NSMenuItem */
  @autoreleasepool {
    CHECK_EQ_I32(
        prism_macos_host_send_workspace_action(host, PRISM_WORKSPACE_ACTION_TOGGLE_MENU_AUTO_SAVE, 1, 0),
        PRISM_OK,
        "toggle auto-save ON after rebuild");
    NSMenuItem *rebuiltAuto = prism_macos_host_menu_item_for_command(host, PRISM_WORKSPACE_CMD_TOGGLE_AUTO_SAVE);
    CHECK(rebuiltAuto != nil && [rebuiltAuto state] == NSControlStateValueOn,
          "rebuilt Toggle Auto-Save NSMenuItem reflects reactive On state");
  }

  prism_session_diagnostics_t final_diag;
  prism_macos_host_stats_t final_stats;
  memset(&final_diag, 0, sizeof(final_diag));
  memset(&final_stats, 0, sizeof(final_stats));
  size_t leaked = prism_macos_host_destroy(host, &final_diag, &final_stats);
  CHECK_EQ_I32((int32_t)leaked, 0, "native menu test pool leaked 0");
  CHECK_EQ_I32(final_diag.shell_clean, 1, "shell_clean == 1");
  CHECK_EQ_I32(final_diag.is_strictly_clean, 1, "is_strictly_clean == 1");
  CHECK_EQ_I32(final_stats.menu_decode_errors, 0, "menu_decode_errors == 0");
  CHECK_EQ_I32(final_stats.menu_reentrancy_errors, 0, "menu_reentrancy_errors == 0");
  CHECK_EQ_I32(final_stats.menu_live_node_count, 0, "menu_live_node_count == 0");
  CHECK_EQ_I32(final_stats.menu_tracked_item_count, 0, "menu_tracked_item_count == 0");
  CHECK_EQ_I32(final_stats.menu_tracked_submenu_count, 0, "menu_tracked_submenu_count == 0");
  CHECK_EQ_I32(final_stats.menu_global_live_count, 0, "final_stats menu_global_live_count == 0");
  CHECK_EQ_I32(prism_macos_menu_live_object_count(), 0, "global menu_live == 0 after teardown");
  CHECK([NSApp mainMenu] == nil, "NSApp.mainMenu cleared to nil after sole window teardown");

  printf("  [ok] m02_1_macos_native_menu_sync_shortcuts_popup_modal_and_rebuilds "
         "(cmds=%d, rejected=%d, rebuilds=%d, live_pre=%d, menu_live=%d)\n",
         final_stats.menu_commands_dispatched,
         final_stats.menu_commands_rejected,
         final_stats.menu_full_rebuild_count,
         live_before_rebuilds,
         prism_macos_menu_live_object_count());
}

/* ---- Test 29 (Q-07 M-02.1): Multi-window NSApp.mainMenu isolation (N-04) & zero-leak teardown ---- */

static int32_t nsapp_main_menu_matches_host(const prism_macos_host_t *host) {
  @autoreleasepool {
    NSMenu *hm = prism_macos_host_get_main_menu(host);
    return (hm != nil && [NSApp mainMenu] == hm) ? 1 : 0;
  }
}

static int32_t nsapp_main_menu_is_nil(void) {
  @autoreleasepool {
    return ([NSApp mainMenu] == nil) ? 1 : 0;
  }
}

static void test_m02_1_macos_menu_multiwindow_isolation_n04(void) {
  g_tests_run += 1;

  CHECK_EQ_I32(prism_macos_menu_live_object_count(), 0, "menu_live == 0 before multi-window menu test");

  prism_macos_host_config_t cfg_ws = prism_macos_host_default_config(PRISM_APP_KIND_WORKSPACE);
  cfg_ws.logical_width = 1000.0;
  cfg_ws.logical_height = 600.0;
  cfg_ws.use_isolated_pasteboard = 1;

  prism_macos_host_config_t cfg_cnt = prism_macos_host_default_config(PRISM_APP_KIND_COUNTER);
  cfg_cnt.logical_width = 400.0;
  cfg_cnt.logical_height = 300.0;

  prism_macos_host_t *win_a = prism_macos_host_create(&cfg_ws);
  prism_macos_host_t *win_b = prism_macos_host_create(&cfg_ws);
  prism_macos_host_t *win_c = prism_macos_host_create(&cfg_cnt);
  CHECK(win_a != NULL && win_b != NULL && win_c != NULL, "created 3 concurrent windows");

  CHECK_EQ_I32(prism_macos_host_render_frame(win_a), PRISM_OK, "render win_a");
  CHECK_EQ_I32(nsapp_main_menu_matches_host(win_a), 1, "win_a attached to NSApp.mainMenu");

  CHECK_EQ_I32(prism_macos_host_render_frame(win_b), PRISM_OK, "render win_b");
  CHECK_EQ_I32(nsapp_main_menu_matches_host(win_b), 1, "win_b attached to NSApp.mainMenu");
  @autoreleasepool {
    CHECK(prism_macos_host_get_main_menu(win_a) != prism_macos_host_get_main_menu(win_b),
          "distinct NSMenu instances across windows");
  }

  /* Rendering an empty-menu window must NOT clobber win_b's active NSApp.mainMenu. */
  CHECK_EQ_I32(prism_macos_host_render_frame(win_c), PRISM_OK, "render win_c (empty menu)");
  CHECK_EQ_I32(nsapp_main_menu_matches_host(win_b), 1, "empty-menu win_c preserved win_b mainMenu");

  /* Background update on win_a updates ONLY win_a and does NOT steal NSApp.mainMenu from win_b. */
  CHECK_EQ_I32(
      prism_macos_host_send_workspace_action(win_a, PRISM_WORKSPACE_ACTION_TOGGLE_MENU_SAVE_ENABLED, -1, 0),
      PRISM_OK,
      "disable Save on win_a only");
  @autoreleasepool {
    NSMenuItem *save_a = prism_macos_host_menu_item_for_command(win_a, PRISM_WORKSPACE_CMD_SAVE);
    NSMenuItem *save_b = prism_macos_host_menu_item_for_command(win_b, PRISM_WORKSPACE_CMD_SAVE);
    CHECK(save_a != nil && ![save_a isEnabled], "win_a Save disabled");
    CHECK(save_b != nil && [save_b isEnabled], "win_b Save still enabled");
    CHECK([NSApp mainMenu] == prism_macos_host_get_main_menu(win_b), "NSApp.mainMenu stayed on win_b");
  }

  /* N-04: destroying win_a MUST NOT clear win_b's active NSApp.mainMenu! */
  prism_session_diagnostics_t diag_a, diag_b, diag_c;
  prism_macos_host_stats_t st_a, st_b, st_c;
  CHECK_EQ_I32((int32_t)prism_macos_host_destroy(win_a, &diag_a, &st_a), 0, "win_a pool leaked 0");
  CHECK_EQ_I32(diag_a.shell_clean, 1, "win_a shell_clean == 1");
  CHECK_EQ_I32(nsapp_main_menu_matches_host(win_b), 1,
               "N-04: destroying win_a preserved win_b NSApp.mainMenu");

  /* Verify win_b's menu and Cmd+S still function normally after win_a destroyed. */
  const uint16_t u16_s[1] = {'s'};
  CHECK_EQ_I32(
      prism_macos_host_perform_menu_key_equivalent(win_b, 0x01, u16_s, 1, u16_s, 1, PRISM_MODIFIER_META),
      1,
      "win_b Cmd+S still works after win_a teardown");
  prism_workspace_snapshot_t snap_b;
  CHECK_EQ_I32(prism_macos_host_query_workspace_snapshot(win_b, &snap_b), PRISM_OK, "query win_b snap");
  CHECK_EQ_I32(snap_b.app_menu_command_count, 1, "win_b executed Save command");

  /* Destroying win_c (no menu) also preserves win_b's NSApp.mainMenu. */
  CHECK_EQ_I32((int32_t)prism_macos_host_destroy(win_c, &diag_c, &st_c), 0, "win_c pool leaked 0");
  CHECK_EQ_I32(nsapp_main_menu_matches_host(win_b), 1, "destroying win_c preserved win_b mainMenu");

  /* Destroying final window win_b clears NSApp.mainMenu and drives menu_live to 0. */
  CHECK_EQ_I32((int32_t)prism_macos_host_destroy(win_b, &diag_b, &st_b), 0, "win_b pool leaked 0");
  CHECK_EQ_I32(diag_b.shell_clean, 1, "win_b shell_clean == 1");
  CHECK_EQ_I32(diag_b.is_strictly_clean, 1, "shared runtime strictly clean");
  CHECK_EQ_I32(nsapp_main_menu_is_nil(), 1, "NSApp.mainMenu cleared after final window destroyed");
  CHECK_EQ_I32(prism_macos_menu_live_object_count(), 0, "menu_live == 0 after multi-window teardown");

  /* Symmetric key-window activation check via genuine NSWindowDidBecomeKeyNotification */
  prism_macos_host_t *w1 = prism_macos_host_create(&cfg_ws);
  prism_macos_host_t *w2 = prism_macos_host_create(&cfg_ws);
  CHECK(w1 != NULL && w2 != NULL, "created symmetric pair w1/w2");
  CHECK_EQ_I32(prism_macos_host_render_frame(w1), PRISM_OK, "render w1");
  CHECK_EQ_I32(prism_macos_host_render_frame(w2), PRISM_OK, "render w2");
  CHECK_EQ_I32(nsapp_main_menu_matches_host(w2), 1, "w2 initially owns mainMenu");
  @autoreleasepool {
    [[NSNotificationCenter defaultCenter]
        postNotificationName:NSWindowDidBecomeKeyNotification
                      object:prism_macos_host_get_nswindow(w1)];
  }
  CHECK_EQ_I32(nsapp_main_menu_matches_host(w1), 1,
               "NSWindowDidBecomeKeyNotification switched NSApp.mainMenu to w1");
  CHECK_EQ_I32((int32_t)prism_macos_host_destroy(w2, &diag_b, &st_b), 0, "destroy w2");
  CHECK_EQ_I32(nsapp_main_menu_matches_host(w1), 1,
               "N-04 symmetric: destroying w2 preserved active w1 NSApp.mainMenu");
  /* Also verify HostEvent::Close immediately tears down menu & zeroes menu_live before destroy() */
  prism_host_event_t ev_close = prism_event_close();
  CHECK_EQ_I32(prism_macos_host_dispatch_event(w1, &ev_close), PRISM_OK, "dispatch Close to w1");
  CHECK_EQ_I32(nsapp_main_menu_is_nil(), 1, "NSApp.mainMenu == nil immediately after HostEvent::Close");
  CHECK_EQ_I32(prism_macos_menu_live_object_count(), 0, "menu_live == 0 immediately after HostEvent::Close");
  CHECK_EQ_I32((int32_t)prism_macos_host_destroy(w1, &diag_a, &st_a), 0, "destroy w1");
  CHECK_EQ_I32(diag_a.shell_clean, 1, "w1 shell_clean == 1 after Close+destroy");
  CHECK_EQ_I32(nsapp_main_menu_is_nil(), 1, "NSApp.mainMenu == nil after w1 destroyed");
  CHECK_EQ_I32(prism_macos_menu_live_object_count(), 0, "menu_live == 0 after symmetric teardown");

  printf("  [ok] m02_1_macos_menu_multiwindow_isolation_n04 (menu_live=%d, runtime_clean=%d)\n",
         prism_macos_menu_live_object_count(),
         prism_bridge_runtime_is_clean());
}

/* ---- Test 30 & 31 (Q-07 M-02.1): macOS NSDraggingDestination rounded/scroll clip, micro-damage pixels, Unicode/Emoji payloads & modal ---- */

static void test_m02_1_macos_dnd_rounded_clip_scroll_pixels_payloads_and_modal(
    prism_macos_backend_t requested_backend,
    const char *label) {
  g_tests_run += 1;

  prism_macos_host_config_t cfg = prism_macos_host_default_config(PRISM_APP_KIND_WORKSPACE);
  cfg.logical_width = 1000.0;
  cfg.logical_height = 600.0;
  cfg.scale_factor = 1.0;
  cfg.requested_backend = requested_backend;
  cfg.use_isolated_pasteboard = 1;

  prism_macos_host_t *host = prism_macos_host_create(&cfg);
  CHECK(host != NULL, "create workspace host for macOS NSDraggingDestination test");
  CHECK_EQ_I32(prism_macos_host_render_frame(host), PRISM_OK, "render frame 0");

  prism_macos_host_stats_t st = prism_macos_host_get_stats(host);
  CHECK_EQ_I32(st.nsview_conforms_dragging_destination, 1, "PrismHostView conforms to NSDraggingDestination");
  CHECK(st.nsview_registered_drag_types_count >= 2, "PrismHostView registered FileURL & String drag types");

  int32_t pw = 0, ph = 0;
  prism_macos_host_get_physical_size(host, &pw, &ph);
  CHECK_EQ_I32(pw, 1000, "phys_w == 1000");
  CHECK_EQ_I32(ph, 600, "phys_h == 600");
  size_t px_bytes = (size_t)pw * (size_t)ph * 4U;
  uint8_t *px_base = (uint8_t *)malloc(px_bytes);
  uint8_t *px_cur = (uint8_t *)malloc(px_bytes);
  CHECK(px_base != NULL && px_cur != NULL, "alloc offscreen pixel buffers");
  CHECK_EQ_I32(prism_macos_host_read_pixels(host, px_base, px_bytes), PRISM_OK, "read baseline pixels");

  /* Verify 0 highlight blue (59,130,246) pixels in drop-files & drop-text initially. */
  CHECK_EQ_I32(count_color_near_pixels(px_base, pw, ph, 40, 408, 180, 448, 59, 130, 246, 2), 0,
               "0 highlight pixels in drop-files baseline");
  CHECK_EQ_I32(count_color_near_pixels(px_base, pw, ph, 40, 500, 180, 544, 59, 130, 246, 2), 0,
               "0 highlight pixels in drop-text baseline");

  /* Real Unicode/Emoji file paths & text payloads matching VirtualHost cross-host test */
  /* "/tmp/测试目录/报告_😀.txt" */
  const uint16_t u16_path0[19] = {
      '/', 't', 'm', 'p', '/', 0x6D4BU, 0x8BD5U, 0x76EEU, 0x5F55U, '/',
      0x62A5U, 0x544AU, '_', 0xD83DU, 0xDE00U, '.', 't', 'x', 't'};
  /* "/tmp/文档/汇总_🎉.xlsx" */
  const uint16_t u16_path1[18] = {
      '/', 't', 'm', 'p', '/', 0x6587U, 0x6863U, '/',
      0x6C47U, 0x603BU, '_', 0xD83CU, 0xDF89U, '.', 'x', 'l', 's', 'x'};
  const prism_utf16_slice_t drag_paths[2] = {
      {u16_path0, 19},
      {u16_path1, 18},
  };
  /* "你好🚀Prism😀中文" */
  const uint16_t u16_emoji_text[13] = {
      0x4F60U, 0x597DU, 0xD83DU, 0xDE80U, 'P', 'r', 'i', 's', 'm',
      0xD83DU, 0xDE00U, 0x4E2DU, 0x6587U};

  prism_drag_feedback_t fb;
  prism_frame_stats_t fstats;
  prism_workspace_snapshot_t snap;
  uint64_t ns_op = 0;

  /* 1. RoundedRect (r=24px) corner clip negative controls: (6,390), (214,390), (6,562) */
  const double corner_pts[3][2] = {{6.0, 390.0}, {214.0, 390.0}, {6.0, 562.0}};
  for (int i = 0; i < 3; i++) {
    int32_t eff = prism_macos_host_drag_enter(
        host,
        corner_pts[i][0],
        corner_pts[i][1],
        PRISM_DROP_EFFECT_COPY | PRISM_DROP_EFFECT_MOVE,
        u16_emoji_text,
        13,
        drag_paths,
        2,
        &ns_op);
    CHECK_EQ_I32(eff, PRISM_DROP_EFFECT_NONE, "rounded corner clip negative returns NONE");
    CHECK(ns_op == (uint64_t)NSDragOperationNone, "NSDragOperationNone outside 24px rounded corner");
    CHECK_EQ_I32(prism_macos_host_query_drag_feedback(host, &fb), PRISM_OK, "query fb corner");
    CHECK_EQ_I32(fb.active_target_id, 0, "0 active target outside rounded corner");
  }
  CHECK_EQ_I32(prism_macos_host_drag_leave(host), PRISM_OK, "drag_leave after corner checks");
  CHECK_EQ_I32(prism_macos_host_read_pixels(host, px_cur, px_bytes), PRISM_OK, "read px after corners");
  CHECK_EQ_I32(count_differing_pixels(px_base, px_cur, pw, ph, 0, 0, pw, ph), 0,
               "0 backing pixel changes after rounded corner negative checks");

  /* 2. Enter visible drop-files (110,428) -> Copy + local micro-damage highlight (0 layout, 0 CoreText reshape) */
  int32_t ct_before = prism_macos_host_get_stats(host).ct_measure_calls;
  int32_t eff_files = prism_macos_host_drag_enter(
      host,
      110.0,
      428.0,
      PRISM_DROP_EFFECT_COPY | PRISM_DROP_EFFECT_MOVE,
      NULL,
      0,
      drag_paths,
      2,
      &ns_op);
  CHECK_EQ_I32(eff_files, PRISM_DROP_EFFECT_COPY, "drop-files enter returns COPY");
  CHECK(ns_op == (uint64_t)NSDragOperationCopy, "NSDragOperationCopy on drop-files");
  CHECK_EQ_I32(prism_macos_host_query_drag_feedback(host, &fb), PRISM_OK, "query fb drop-files");
  CHECK_EQ_I32(fb.drag_active, 1, "drag_active == 1");
  CHECK(fb.active_target_id > 0, "drop-files target id valid");
  int32_t files_target_id = fb.active_target_id;

  CHECK_EQ_I32(prism_macos_host_get_frame_stats(host, &fstats), PRISM_OK, "frame stats on highlight");
  st = prism_macos_host_get_stats(host);
  CHECK_EQ_I32(fstats.layout_patches, 0, "highlight triggered 0 layout patches");
  CHECK_EQ_I32(fstats.text_measure_calls, 0, "highlight triggered 0 text measures");
  CHECK_EQ_I32(st.ct_measure_calls, ct_before, "highlight triggered 0 CoreText reshapes");
  CHECK_EQ_I32(fstats.damage_rect_count, 1, "highlight emitted 1 local damage rect");
  CHECK(fstats.damage_area > 0.0 && fstats.damage_area < 25000.0,
        "highlight damage_area strictly local (< 25000 px^2 vs 600000 viewport)");
  if (st.active_backend == PRISM_MACOS_BACKEND_METAL) {
    CHECK(st.last_metal_upload_pixels > 0 && st.last_metal_upload_pixels < 25000,
          "Metal partial texture upload strictly local (< 25000 pixels)");
  }

  CHECK_EQ_I32(prism_macos_host_read_pixels(host, px_cur, px_bytes), PRISM_OK, "read px drop-files highlight");
  int32_t files_hl_blue = count_color_near_pixels(px_cur, pw, ph, 40, 408, 180, 448, 59, 130, 246, 2);
  CHECK(files_hl_blue >= 5000, "drop-files rendered vivid blue highlight in offscreen backing");
  CHECK_EQ_I32(count_differing_pixels(px_base, px_cur, pw, ph, 240, 40, 980, 560), 0,
               "right pane pixels untouched during local drop-files highlight");

  /* Mismatched data kind: text-only over drop-files yields NSDragOperationNone */
  int32_t eff_mismatch = prism_macos_host_drag_over(
      host,
      110.0,
      428.0,
      PRISM_DROP_EFFECT_COPY | PRISM_DROP_EFFECT_MOVE,
      u16_emoji_text,
      13,
      NULL,
      0,
      &ns_op);
  CHECK_EQ_I32(eff_mismatch, PRISM_DROP_EFFECT_NONE, "text-only over drop-files -> NONE");
  CHECK(ns_op == (uint64_t)NSDragOperationNone, "NSDragOperationNone on mismatched data kind");

  /* Move to drop-text (110,522) with text -> Move + highlight transfers cleanly from drop-files to drop-text */
  int32_t eff_text = prism_macos_host_drag_over(
      host,
      110.0,
      522.0,
      PRISM_DROP_EFFECT_COPY | PRISM_DROP_EFFECT_MOVE,
      u16_emoji_text,
      13,
      NULL,
      0,
      &ns_op);
  CHECK_EQ_I32(eff_text, PRISM_DROP_EFFECT_MOVE, "drop-text over returns MOVE");
  CHECK(ns_op == (uint64_t)NSDragOperationMove, "NSDragOperationMove on drop-text");
  CHECK_EQ_I32(prism_macos_host_query_drag_feedback(host, &fb), PRISM_OK, "query fb drop-text");
  CHECK(fb.active_target_id > 0 && fb.active_target_id != files_target_id, "switched to drop-text target");

  CHECK_EQ_I32(prism_macos_host_read_pixels(host, px_cur, px_bytes), PRISM_OK, "read px drop-text highlight");
  CHECK_EQ_I32(count_color_near_pixels(px_cur, pw, ph, 40, 408, 180, 448, 59, 130, 246, 2), 0,
               "drop-files highlight cleared when drag moved to drop-text");
  int32_t text_hl_blue = count_color_near_pixels(px_cur, pw, ph, 40, 500, 180, 544, 59, 130, 246, 2);
  CHECK(text_hl_blue >= 5000, "drop-text rendered vivid blue highlight in offscreen backing");

  /* draggingExited: clears highlight completely with byte-exact baseline recovery */
  CHECK_EQ_I32(prism_macos_host_drag_leave(host), PRISM_OK, "draggingExited:");
  CHECK_EQ_I32(prism_macos_host_query_drag_feedback(host, &fb), PRISM_OK, "query fb after leave");
  CHECK_EQ_I32(fb.drag_active, 0, "drag_active == 0 after leave");
  CHECK_EQ_I32(fb.active_target_id, 0, "active_target_id == 0 after leave");
  CHECK_EQ_I32(prism_macos_host_get_frame_stats(host, &fstats), PRISM_OK, "frame stats after leave");
  CHECK_EQ_I32(fstats.layout_patches, 0, "leave triggered 0 layout patches");
  CHECK(fstats.damage_area > 0.0 && fstats.damage_area < 25000.0, "leave erasure damage strictly local");
  CHECK_EQ_I32(prism_macos_host_read_pixels(host, px_cur, px_bytes), PRISM_OK, "read px after leave");
  CHECK_EQ_I32(count_differing_pixels(px_base, px_cur, pw, ph, 0, 0, pw, ph), 0,
               "backing pixels restored byte-for-byte to baseline after draggingExited: (zero afterimage)");

  /* 3. Scroll-clipped drop-hidden: negative at scroll_y=0, then scroll_y=160 -> drop-files clipped & drop-hidden hits! */
  int32_t eff_hidden0 = prism_macos_host_drag_enter(
      host, 110.0, 640.0, PRISM_DROP_EFFECT_COPY, NULL, 0, drag_paths, 2, &ns_op);
  CHECK_EQ_I32(eff_hidden0, PRISM_DROP_EFFECT_NONE, "unscrolled drop-hidden -> NONE");
  CHECK_EQ_I32(prism_macos_host_drag_leave(host), PRISM_OK, "leave after unscrolled hidden");

  CHECK_EQ_I32(
      prism_macos_host_send_workspace_action(host, PRISM_WORKSPACE_ACTION_SCROLL_DROP_DOCK, 160, 0),
      PRISM_OK,
      "scroll DropDock to 160");
  CHECK_EQ_I32(prism_macos_host_query_workspace_snapshot(host, &snap), PRISM_OK, "snap after dock scroll");
  CHECK(fabs(snap.drop_dock_scroll_y - 160.0) < 0.05, "drop_dock_scroll_y == 160.0");

  /* Top card drop-files is now scrolled out at world y=[228..308] -> ZERO hit! */
  int32_t eff_scrolled_out = prism_macos_host_drag_enter(
      host, 110.0, 268.0, PRISM_DROP_EFFECT_COPY, NULL, 0, drag_paths, 2, &ns_op);
  CHECK_EQ_I32(eff_scrolled_out, PRISM_DROP_EFFECT_NONE, "scrolled-out drop-files -> NONE");
  CHECK(ns_op == (uint64_t)NSDragOperationNone, "NSDragOperationNone on scrolled-out top card");

  /* Newly visible drop-hidden at (110,490) hits, highlights & accepts real NSPasteboard Chinese/Emoji file drop! */
  int32_t eff_hidden1 = prism_macos_host_drag_over(
      host, 110.0, 490.0, PRISM_DROP_EFFECT_COPY, NULL, 0, drag_paths, 2, &ns_op);
  CHECK_EQ_I32(eff_hidden1, PRISM_DROP_EFFECT_COPY, "scrolled-in drop-hidden -> COPY");
  CHECK(ns_op == (uint64_t)NSDragOperationCopy, "NSDragOperationCopy on drop-hidden");
  CHECK_EQ_I32(prism_macos_host_read_pixels(host, px_cur, px_bytes), PRISM_OK, "read px drop-hidden highlight");
  int32_t hidden_hl_blue = count_color_near_pixels(px_cur, pw, ph, 40, 468, 180, 512, 59, 130, 246, 2);
  CHECK(hidden_hl_blue >= 5000, "scrolled-in drop-hidden rendered blue highlight");

  int32_t accepted = 0;
  CHECK_EQ_I32(
      prism_macos_host_drag_drop(
          host, 110.0, 490.0, PRISM_DROP_EFFECT_COPY, NULL, 0, drag_paths, 2, &accepted),
      PRISM_OK,
      "performDragOperation: files on drop-hidden");
  CHECK_EQ_I32(accepted, 1, "performDragOperation: returned YES for Chinese/Emoji files");

  CHECK_EQ_I32(prism_macos_host_query_drag_feedback(host, &fb), PRISM_OK, "query fb after file drop");
  CHECK_EQ_I32(fb.drag_active, 0, "drag_active == 0 after drop");
  CHECK_EQ_I32(fb.last_drop_accepted, 1, "last_drop_accepted == 1");
  CHECK_EQ_I32(fb.last_drop_effect, PRISM_DROP_EFFECT_COPY, "last_drop_effect == COPY");
  CHECK_EQ_I32(fb.dropped_path_count, 2, "dropped_path_count == 2");

  uint16_t pbuf[64];
  int32_t plen = 0;
  CHECK_EQ_I32(prism_macos_host_read_dropped_path(0, pbuf, 64, &plen), PRISM_OK, "read dropped path 0");
  CHECK(u16_equals_units(pbuf, plen, u16_path0, 19), "path 0 matches /tmp/测试目录/报告_😀.txt UTF-16 exact");
  CHECK_EQ_I32(prism_macos_host_read_dropped_path(1, pbuf, 64, &plen), PRISM_OK, "read dropped path 1");
  CHECK(u16_equals_units(pbuf, plen, u16_path1, 18), "path 1 matches /tmp/文档/汇总_🎉.xlsx UTF-16 exact");

  CHECK_EQ_I32(prism_macos_host_query_workspace_snapshot(host, &snap), PRISM_OK, "snap after file drop");
  CHECK_EQ_I32(snap.drop_count, 1, "drop_count == 1");
  CHECK(u16_equals_ascii(snap.last_drop_zone_utf16, snap.last_drop_zone_utf16_len, "drop-hidden"),
        "last_drop_zone == drop-hidden");
  CHECK_EQ_I32(prism_macos_host_read_pixels(host, px_cur, px_bytes), PRISM_OK, "read px after file drop");
  CHECK_EQ_I32(count_color_near_pixels(px_cur, pw, ph, 40, 468, 180, 512, 59, 130, 246, 2), 0,
               "drop-hidden highlight cleared immediately after drop");

  /* 4. Scroll back to 0 and drop Emoji Unicode text onto drop-text */
  CHECK_EQ_I32(
      prism_macos_host_send_workspace_action(host, PRISM_WORKSPACE_ACTION_SCROLL_DROP_DOCK, 0, 0),
      PRISM_OK,
      "scroll DropDock back to 0");
  accepted = 0;
  CHECK_EQ_I32(
      prism_macos_host_drag_drop(
          host, 110.0, 522.0, PRISM_DROP_EFFECT_MOVE, u16_emoji_text, 13, NULL, 0, &accepted),
      PRISM_OK,
      "performDragOperation: Emoji text on drop-text");
  CHECK_EQ_I32(accepted, 1, "performDragOperation: returned YES for Emoji text");
  CHECK_EQ_I32(prism_macos_host_query_drag_feedback(host, &fb), PRISM_OK, "query fb after text drop");
  CHECK_EQ_I32(fb.last_drop_accepted, 1, "last_drop_accepted == 1");
  CHECK_EQ_I32(fb.last_drop_effect, PRISM_DROP_EFFECT_MOVE, "last_drop_effect == MOVE");
  CHECK(u16_equals_units(fb.dropped_text_utf16, fb.dropped_text_utf16_len, u16_emoji_text, 13),
        "dropped_text_utf16 matches 你好🚀Prism😀中文 exact");
  CHECK_EQ_I32(prism_macos_host_query_workspace_snapshot(host, &snap), PRISM_OK, "snap after text drop");
  CHECK_EQ_I32(snap.drop_count, 2, "drop_count == 2");
  CHECK(u16_equals_ascii(snap.last_drop_zone_utf16, snap.last_drop_zone_utf16_len, "drop-text"),
        "last_drop_zone == drop-text");

  /* 5. Modal occlusion: open modal -> background DropDock zero penetration! */
  CHECK_EQ_I32(
      prism_macos_host_send_workspace_action(host, PRISM_WORKSPACE_ACTION_OPEN_MODAL, 0, 0),
      PRISM_OK,
      "open modal for drag occlusion check");
  int32_t eff_modal = prism_macos_host_drag_enter(
      host, 110.0, 428.0, PRISM_DROP_EFFECT_COPY, NULL, 0, drag_paths, 2, &ns_op);
  CHECK_EQ_I32(eff_modal, PRISM_DROP_EFFECT_NONE, "modal blocks background drop-files dragEnter");
  CHECK(ns_op == (uint64_t)NSDragOperationNone, "NSDragOperationNone during modal");
  accepted = 1;
  CHECK_EQ_I32(
      prism_macos_host_drag_drop(
          host, 110.0, 428.0, PRISM_DROP_EFFECT_COPY, NULL, 0, drag_paths, 2, &accepted),
      PRISM_OK,
      "drop during modal");
  CHECK_EQ_I32(accepted, 0, "modal blocks background performDragOperation:");
  CHECK_EQ_I32(prism_macos_host_query_workspace_snapshot(host, &snap), PRISM_OK, "snap after modal drag");
  CHECK_EQ_I32(snap.drop_count, 2, "drop_count unchanged during modal");

  CHECK_EQ_I32(
      prism_macos_host_send_workspace_action(host, PRISM_WORKSPACE_ACTION_CLOSE_MODAL, 0, 0),
      PRISM_OK,
      "close modal");
  int32_t eff_restored = prism_macos_host_drag_enter(
      host, 110.0, 428.0, PRISM_DROP_EFFECT_COPY, NULL, 0, drag_paths, 2, &ns_op);
  CHECK_EQ_I32(eff_restored, PRISM_DROP_EFFECT_COPY, "drop-files restored after modal close");
  CHECK_EQ_I32(prism_macos_host_drag_leave(host), PRISM_OK, "final drag_leave");

  /* 6. Retina 2.0x DPI hot-switch: verify logical drag coords & 2x physical highlight pixels */
  CHECK_EQ_I32(prism_macos_host_trigger_backing_scale_change(host, 2.0), PRISM_OK, "DPI hot-switch 2.0x for DnD");
  int32_t pw2 = 0, ph2 = 0;
  prism_macos_host_get_physical_size(host, &pw2, &ph2);
  CHECK_EQ_I32(pw2, 2000, "2x phys_w == 2000");
  CHECK_EQ_I32(ph2, 1200, "2x phys_h == 1200");
  int32_t eff_2x_corner = prism_macos_host_drag_enter(
      host, 6.0, 390.0, PRISM_DROP_EFFECT_COPY, NULL, 0, drag_paths, 2, &ns_op);
  CHECK_EQ_I32(eff_2x_corner, PRISM_DROP_EFFECT_NONE, "2x rounded corner clip negative -> NONE");
  int32_t eff_2x_hit = prism_macos_host_drag_over(
      host, 110.0, 428.0, PRISM_DROP_EFFECT_COPY, NULL, 0, drag_paths, 2, &ns_op);
  CHECK_EQ_I32(eff_2x_hit, PRISM_DROP_EFFECT_COPY, "2x drop-files hit -> COPY");
  size_t px2_bytes = (size_t)pw2 * (size_t)ph2 * 4U;
  uint8_t *px_2x = (uint8_t *)malloc(px2_bytes);
  CHECK(px_2x != NULL, "alloc 2x pixel buffer");
  CHECK_EQ_I32(prism_macos_host_read_pixels(host, px_2x, px2_bytes), PRISM_OK, "read 2x pixels");
  int32_t hl_2x_blue = count_color_near_pixels(px_2x, pw2, ph2, 80, 816, 360, 896, 59, 130, 246, 2);
  CHECK(hl_2x_blue >= 20000, "2.0x Retina backing rendered scaled drop-files highlight (>= 20000 physical px)");
  CHECK_EQ_I32(prism_macos_host_drag_leave(host), PRISM_OK, "2x drag_leave");
  CHECK_EQ_I32(prism_macos_host_read_pixels(host, px_2x, px2_bytes), PRISM_OK, "read 2x pixels after leave");
  CHECK_EQ_I32(count_color_near_pixels(px_2x, pw2, ph2, 80, 816, 360, 896, 59, 130, 246, 2), 0,
               "2.0x Retina highlight cleanly erased after drag_leave");
  free(px_2x);

  free(px_base);
  free(px_cur);

  /* Strict zero-leak teardown */
  prism_session_diagnostics_t final_diag;
  prism_macos_host_stats_t final_stats;
  memset(&final_diag, 0, sizeof(final_diag));
  memset(&final_stats, 0, sizeof(final_stats));
  size_t leaked = prism_macos_host_destroy(host, &final_diag, &final_stats);
  CHECK_EQ_I32((int32_t)leaked, 0, "DnD test pool leaked 0");
  CHECK_EQ_I32(final_diag.shell_clean, 1, "DnD test shell_clean == 1");
  CHECK_EQ_I32(final_diag.is_strictly_clean, 1, "DnD test strictly clean");
  CHECK_EQ_I32(final_stats.ct_live_count, 0, "DnD test ct_live == 0");
  CHECK_EQ_I32(prism_macos_menu_live_object_count(), 0, "DnD test menu_live == 0");
  CHECK_EQ_I32(prism_macos_a11y_live_element_count(), 0, "DnD test a11y_live == 0");

  printf("  [ok] m02_1_macos_dnd_rounded_clip_scroll_pixels_payloads_and_modal [%s] "
         "(drag_evs=%d, hl_files=%d, hl_text=%d, hl_hidden=%d, menu_live=%d, ct_live=%d)\n",
         label,
         final_stats.ns_drag_events_handled,
         files_hl_blue,
         text_hl_blue,
         hidden_hl_blue,
         prism_macos_menu_live_object_count(),
         final_stats.ct_live_count);
}

static void test_custom_app_root_entry_macos(void) {
  g_tests_run += 1;
  prism_macos_host_config_t cfg = prism_macos_host_default_config(PRISM_APP_KIND_CUSTOM);
  cfg.logical_width = 1000.0;
  cfg.logical_height = 600.0;
  cfg.scale_factor = 1.0;
  cfg.requested_backend = PRISM_MACOS_BACKEND_AUTO;

  prism_macos_host_t *host = prism_macos_host_create(&cfg);
  CHECK(host != NULL, "macOS host created with PRISM_APP_KIND_CUSTOM (prism_window_create_app)");

  prism_workspace_snapshot_t snap;
  memset(&snap, 0, sizeof(snap));
  CHECK_EQ_I32(
      prism_macos_host_query_workspace_snapshot(host, &snap),
      PRISM_OK,
      "custom root snapshot readable on macOS host");
  CHECK_EQ_I32(snap.valid, 1, "default custom_app_root mounts workspace on macOS");
  CHECK_EQ_I32(snap.table_item_count, 100000, "custom root 100k table items on macOS");

  /* Verify non-empty offscreen backing pixels & interaction */
  int32_t pw = 0, ph = 0;
  prism_macos_host_get_physical_size(host, &pw, &ph);
  CHECK_EQ_I32(pw, 1000, "custom root pw == 1000");
  CHECK_EQ_I32(ph, 600, "custom root ph == 600");
  size_t px_bytes = (size_t)pw * (size_t)ph * 4U;
  uint8_t *px = (uint8_t *)malloc(px_bytes);
  CHECK(px != NULL, "alloc custom root pixels");
  CHECK_EQ_I32(prism_macos_host_read_pixels(host, px, px_bytes), PRISM_OK, "read custom root pixels");
  int32_t non_black = 0;
  for (size_t i = 0; i < px_bytes; i += 4U) {
    if (px[i] != 0 || px[i + 1] != 0 || px[i + 2] != 0) {
      non_black += 1;
    }
  }
  CHECK(non_black > 10000, "custom root rendered visible backing pixels");
  free(px);

  CHECK_EQ_I32(
      prism_macos_host_send_workspace_action(host, PRISM_WORKSPACE_ACTION_SCROLL_TABLE_TO_ROW, 20, 0),
      PRISM_OK,
      "custom root interactive scroll on macOS");

  prism_session_diagnostics_t final_diag;
  prism_macos_host_stats_t final_stats;
  memset(&final_diag, 0, sizeof(final_diag));
  memset(&final_stats, 0, sizeof(final_stats));
  size_t leaked = prism_macos_host_destroy(host, &final_diag, &final_stats);
  CHECK_EQ_I32((int32_t)leaked, 0, "custom root macOS pool leaked 0");
  CHECK_EQ_I32(final_diag.is_strictly_clean, 1, "custom root macOS strictly clean");
  CHECK_EQ_I32(final_stats.ct_live_count, 0, "custom root macOS ct_live == 0");
  CHECK_EQ_I32(prism_macos_menu_live_object_count(), 0, "custom root macOS menu_live == 0");
  CHECK_EQ_I32(prism_macos_a11y_live_element_count(), 0, "custom root macOS a11y_live == 0");
  printf("  [ok] custom_app_root_entry_macos (non_black_px=%d, ct_live=%d, menu_live=%d, a11y_live=%d)\n",
         non_black,
         final_stats.ct_live_count,
         prism_macos_menu_live_object_count(),
         prism_macos_a11y_live_element_count());
}

/* ---- Test 33 (Q-08 M-02.1): 200-round full-stack 8-stage macOS endurance, CFGetRetainCount & RSS ---- */

typedef struct macos_endurance_acc {
  int64_t layout_visited;
  int64_t layout_cache_hits;
  int64_t scene_recomputed;
  int32_t max_scene_recomputed;
  int64_t commit_bytes;
} macos_endurance_acc_t;

static void macos_endurance_record_stats(
    const prism_macos_host_t *host,
    macos_endurance_acc_t *acc) {
  prism_frame_stats_t st;
  memset(&st, 0, sizeof(st));
  if (prism_macos_host_get_frame_stats(host, &st) == PRISM_OK) {
    acc->layout_visited += (int64_t)st.layout_visited_nodes;
    acc->layout_cache_hits += (int64_t)st.layout_cache_hits;
    acc->scene_recomputed += (int64_t)st.scene_recomputed_nodes;
    if (st.scene_recomputed_nodes > acc->max_scene_recomputed) {
      acc->max_scene_recomputed = st.scene_recomputed_nodes;
    }
    acc->commit_bytes += (int64_t)st.commit_bytes;
  }
}

static void test_m02_macos_endurance_200_rounds_and_rss_steady_state(void) {
  g_tests_run += 1;

  const int32_t rounds = 200;
  macos_endurance_acc_t acc;
  memset(&acc, 0, sizeof(acc));
  int64_t total_ct_alloc = 0;
  int64_t total_ct_release = 0;
  int64_t total_grad_draws = 0;
  int64_t total_path_draws = 0;
  int64_t total_clip_paths = 0;
  int64_t total_shadow_draws = 0;
  int64_t total_image_draws = 0;
  int64_t total_cg_img_alloc = 0;
  int64_t total_cg_img_release = 0;
  int32_t total_overlay_text_checks = 0;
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
  const uint16_t u16_expected[7] = {'H', 'e', 'l', 'l', 'o', 0x4E2DU, 0x6587U};
  const uint16_t u16_end[1] = {0xF72BU};
  const uint16_t u16_tab[1] = {'\t'};
  const uint16_t u16_a[1] = {'a'};
  const uint16_t u16_c[1] = {'c'};
  const uint16_t u16_v[1] = {'v'};
  const uint16_t u16_z[1] = {'z'};
  const uint16_t u16_s[1] = {'s'};

  const uint16_t u16_path0[19] = {
      '/', 't', 'm', 'p', '/', 0x6D4BU, 0x8BD5U, 0x76EEU, 0x5F55U, '/',
      0x62A5U, 0x544AU, '_', 0xD83DU, 0xDE00U, '.', 't', 'x', 't'};
  const uint16_t u16_path1[18] = {
      '/', 't', 'm', 'p', '/', 0x6587U, 0x6863U, '/',
      0x6C47U, 0x603BU, '_', 0xD83CU, 0xDF89U, '.', 'x', 'l', 's', 'x'};
  const prism_utf16_slice_t drag_paths[2] = {
      {u16_path0, 19},
      {u16_path1, 18},
  };
  const uint16_t u16_emoji_text[13] = {
      0x4F60U, 0x597DU, 0xD83DU, 0xDE80U, 'P', 'r', 'i', 's', 'm',
      0xD83DU, 0xDE00U, 0x4E2DU, 0x6587U};

  uint64_t rss_r0 = macos_sample_process_rss_bytes();
  CHECK(rss_r0 > 0ULL, "macOS RSS sample before round 0 > 0");
  uint64_t rss_r25 = 0ULL;
  uint64_t rss_r50 = 0ULL;
  uint64_t rss_r100 = 0ULL;
  uint64_t rss_r150 = 0ULL;
  uint64_t rss_r200 = 0ULL;

  for (int32_t r = 0; r < rounds; r++) {
    /* N-03: wrap every round in an independent @autoreleasepool under -fobjc-arc. */
    @autoreleasepool {
      /* Stage 1: Multi-window concurrent creation (100k workspace + companion window). */
      prism_macos_host_config_t ws_cfg = prism_macos_host_default_config(PRISM_APP_KIND_WORKSPACE);
      ws_cfg.logical_width = 1000.0;
      ws_cfg.logical_height = 600.0;
      ws_cfg.scale_factor = 1.0;
      ws_cfg.requested_backend = PRISM_MACOS_BACKEND_AUTO;
      ws_cfg.use_isolated_pasteboard = 1;

      prism_macos_host_config_t aux_cfg = prism_macos_host_default_config(
          (r % 2 == 0) ? PRISM_APP_KIND_COUNTER : PRISM_APP_KIND_DPI_SEAM_TEST);
      aux_cfg.logical_width = 400.0;
      aux_cfg.logical_height = 300.0;
      aux_cfg.scale_factor = 2.0;
      aux_cfg.requested_backend = PRISM_MACOS_BACKEND_AUTO;
      aux_cfg.use_isolated_pasteboard = 1;

      prism_macos_host_t *ws = prism_macos_host_create(&ws_cfg);
      prism_macos_host_t *aux = prism_macos_host_create(&aux_cfg);
      CHECK(ws != NULL && aux != NULL, "macOS endurance created 2 concurrent windows");
      CHECK_EQ_I32(prism_bridge_window_active_count(), 2, "2 active windows");
      CHECK_EQ_I32(
          prism_macos_host_register_image_rgba8_with_id(ws, 1001, 16, 16, showcase_rgba, 16 * 4),
          PRISM_OK,
          "register WORKSPACE_SHOWCASE_IMAGE_ID=1001");
      CHECK_EQ_I32((int32_t)prism_macos_host_image_live_count(ws), 1, "ws image_live == 1 after register");
      CHECK_EQ_I32(prism_macos_host_render_frame(ws), PRISM_OK, "render ws frame 0");
      macos_endurance_record_stats(ws, &acc);
      prism_macos_host_stats_t st_f0 = prism_macos_host_get_stats(ws);
      CHECK(st_f0.gradient_draw_calls >= 2, "macOS frame 0 rasterized linear & radial gradients");
      CHECK(st_f0.path_draw_calls >= 2, "macOS frame 0 rasterized Bezier path fill & stroke");
      CHECK(st_f0.clip_path_calls >= 1, "macOS frame 0 executed PushClipPath");
      CHECK(st_f0.image_draw_calls >= 1 && st_f0.image_cg_alloc_count >= 1,
            "macOS frame 0 uploaded & rasterized CGImageRef for WORKSPACE_SHOWCASE_IMAGE_ID");
      CHECK_EQ_I32(prism_macos_host_render_frame(aux), PRISM_OK, "render aux frame 0");
      macos_endurance_record_stats(aux, &acc);

      /* Stage 2: 100,000-row virtual table scroll & same-key reorder. */
      CHECK_EQ_I32(
          prism_macos_host_send_workspace_action(ws, PRISM_WORKSPACE_ACTION_FOCUS_EDITOR, 0, 0),
          PRISM_OK,
          "focus editor");
      macos_endurance_record_stats(ws, &acc);
      CHECK_EQ_I32(
          prism_macos_host_send_workspace_action(ws, PRISM_WORKSPACE_ACTION_REORDER_ROWS, 0, 2),
          PRISM_OK,
          "reorder 0->2");
      macos_endurance_record_stats(ws, &acc);
      CHECK_EQ_I32(
          prism_macos_host_send_workspace_action(
              ws, PRISM_WORKSPACE_ACTION_SCROLL_TABLE_TO_ROW, 5000 + (r % 50) * 100, 0),
          PRISM_OK,
          "scroll offscreen");
      macos_endurance_record_stats(ws, &acc);
      prism_workspace_snapshot_t snap;
      CHECK_EQ_I32(prism_macos_host_query_workspace_snapshot(ws, &snap), PRISM_OK, "snap offscreen");
      CHECK_EQ_I32(snap.table_item_count, 100000, "100k table items");
      CHECK(snap.table_mounted_count > 0 && snap.table_mounted_count <= 25, "bounded mounted <= 25");
      CHECK_EQ_I32(snap.table_pinned_count, 1, "1 pinned row");
      CHECK_EQ_I32(snap.active_row_mount_count, 1, "pinned row zero unmount");
      CHECK_EQ_I32(snap.active_row_index, 2, "reordered index == 2");
      CHECK_EQ_I32(
          prism_macos_host_send_workspace_action(ws, PRISM_WORKSPACE_ACTION_SCROLL_TABLE_TO_ROW, 0, 0),
          PRISM_OK,
          "scroll back 0");
      macos_endurance_record_stats(ws, &acc);

      /* Stage 3: Live Resize + DPI hot-switch (1.0x -> 2.0x -> 1.25x -> 1.0x) + periodic 4K blink. */
      CHECK_EQ_I32(prism_macos_host_begin_live_resize(ws), PRISM_OK, "begin live resize");
      CHECK_EQ_I32(prism_macos_host_live_resize_to(ws, 1120.0, 660.0), PRISM_OK, "live resize 1120x660");
      macos_endurance_record_stats(ws, &acc);
      CHECK_EQ_I32(prism_macos_host_live_resize_to(ws, 1000.0, 600.0), PRISM_OK, "live resize 1000x600");
      macos_endurance_record_stats(ws, &acc);
      CHECK_EQ_I32(prism_macos_host_end_live_resize(ws), PRISM_OK, "end live resize");

      CHECK_EQ_I32(prism_macos_host_trigger_backing_scale_change(ws, 2.0), PRISM_OK, "DPI 2.0x");
      macos_endurance_record_stats(ws, &acc);
      CHECK_EQ_I32(prism_macos_host_trigger_backing_scale_change(ws, 1.25), PRISM_OK, "DPI 1.25x");
      macos_endurance_record_stats(ws, &acc);
      CHECK_EQ_I32(prism_macos_host_trigger_backing_scale_change(ws, 1.0), PRISM_OK, "DPI 1.0x");
      macos_endurance_record_stats(ws, &acc);

      /* Align 4K sampling with all steady-state memory checkpoints (r=0,24,49,99,149,199 -> rounds 1,25,50,100,150,200)
       * so r25 and r200 measure RSS in identical post-4K phase. */
      if (r == 0 || r == 24 || r == 49 || r == 99 || r == 149 || r == 199) {
        prism_host_event_t ev_4k = prism_event_resize(3840.0, 2160.0, 1.0);
        CHECK_EQ_I32(prism_macos_host_dispatch_event(ws, &ev_4k), PRISM_OK, "resize 4K");
        macos_endurance_record_stats(ws, &acc);
        prism_host_event_t ev_idle = prism_event_idle_tick();
        CHECK_EQ_I32(prism_macos_host_dispatch_event(ws, &ev_idle), PRISM_OK, "4K idle tick");
        prism_frame_stats_t st_4k;
        CHECK_EQ_I32(prism_macos_host_get_frame_stats(ws, &st_4k), PRISM_OK, "4K idle stats");
        CHECK_EQ_I32(st_4k.is_noop, 1, "4K idle noop");

        int32_t ct_measures_before = prism_macos_host_get_stats(ws).ct_measure_calls;
        for (int b = 0; b < 2; b++) {
          CHECK_EQ_I32(prism_macos_host_send_caret_blink_tick(ws), PRISM_OK, "4K blink tick");
          CHECK_EQ_I32(prism_macos_host_get_frame_stats(ws, &st_4k), PRISM_OK, "4K blink stats");
          macos_endurance_record_stats(ws, &acc);
          CHECK_EQ_I32(st_4k.layout_patches, 0, "4K blink 0 layout patches");
          CHECK_EQ_I32(st_4k.text_measure_calls, 0, "4K blink 0 text_measure_calls");
          CHECK_EQ_I32(prism_macos_host_get_stats(ws).ct_measure_calls, ct_measures_before,
                       "4K blink 0 CoreText reshapes");
          CHECK_EQ_I32(st_4k.damage_rect_count, 1, "4K blink 1 damage rect");
          CHECK(st_4k.damage_area > 0.0 && st_4k.damage_area < 1000.0,
                "4K blink damage_area < 1000 px^2");
          if (st_4k.damage_area > max_4k_blink_damage_area) {
            max_4k_blink_damage_area = st_4k.damage_area;
          }
          blink_4k_measure_calls += st_4k.text_measure_calls;
        }
        blink_4k_samples += 1;

        prism_host_event_t ev_back = prism_event_resize(1000.0, 600.0, 1.0);
        CHECK_EQ_I32(prism_macos_host_dispatch_event(ws, &ev_back), PRISM_OK, "resize back from 4K");
        macos_endurance_record_stats(ws, &acc);
      }

      /* Stage 4: Chinese IME (NSTextInputClient) + isolated NSPasteboard copy/paste + Cmd+Z undo. */
      CHECK_EQ_I32(prism_macos_host_send_ns_key_down(ws, 0x77, u16_end, 1, u16_end, 1, 0, 0), PRISM_OK, "End");
      CHECK_EQ_I32(
          prism_macos_host_ime_set_marked_text(ws, u16_marked, 4, 0, 2, PRISM_IME_NO_REPLACEMENT, 0),
          PRISM_OK,
          "setMarkedText");
      CHECK_EQ_I32(prism_macos_host_ime_has_marked_text(ws), 1, "hasMarkedText == 1");
      CHECK_EQ_I32(
          prism_macos_host_ime_insert_text(ws, u16_commit, 2, PRISM_IME_NO_REPLACEMENT, 0),
          PRISM_OK,
          "insertText 中文");
      CHECK_EQ_I32(prism_macos_host_send_ns_key_down(ws, 0x00, u16_a, 1, u16_a, 1, PRISM_MODIFIER_META, 0), PRISM_OK, "Cmd+A");
      CHECK_EQ_I32(prism_macos_host_send_ns_key_down(ws, 0x08, u16_c, 1, u16_c, 1, PRISM_MODIFIER_META, 0), PRISM_OK, "Cmd+C");
      CHECK_EQ_I32(prism_macos_host_send_ns_key_down(ws, 0x77, u16_end, 1, u16_end, 1, 0, 0), PRISM_OK, "End");
      CHECK_EQ_I32(prism_macos_host_send_ns_key_down(ws, 0x09, u16_v, 1, u16_v, 1, PRISM_MODIFIER_META, 0), PRISM_OK, "Cmd+V");
      CHECK_EQ_I32(prism_macos_host_send_ns_key_down(ws, 0x06, u16_z, 1, u16_z, 1, PRISM_MODIFIER_META, 0), PRISM_OK, "Cmd+Z");
      macos_endurance_record_stats(ws, &acc);
      CHECK_EQ_I32(prism_macos_host_query_workspace_snapshot(ws, &snap), PRISM_OK, "snap post undo");
      CHECK_EQ_I32(snap.editor_has_marked, 0, "marked cleared");
      CHECK(u16_equals_units(snap.editor_text_utf16, snap.editor_text_utf16_len, u16_expected, 7),
            "editor_text == Hello中文");

      /* Stage 5: Hover Tooltip + ContextMenu (blurred BoxShadow & visible text) + Modal FocusTrap. */
      int32_t shadows_before_tip = prism_macos_host_get_stats(ws).box_shadow_draw_calls;
      CHECK_EQ_I32(prism_macos_host_send_ns_mouse_move(ws, 276.0, 18.0, 0), PRISM_OK, "hover Modal tooltip");
      CHECK(prism_macos_host_get_stats(ws).box_shadow_draw_calls > shadows_before_tip,
            "Tooltip rasterized blurred BoxShadow");
      CHECK(prism_macos_host_find_drawn_text_id_ascii(ws, "Open confirm dialog (Cmd+Shift+M)") > 0,
            "Tooltip rasterized visible CoreText label");
      CHECK_EQ_I32(prism_macos_host_send_ns_mouse_move(ws, 10.0, 10.0, 0), PRISM_OK, "leave Modal tooltip");
      CHECK(prism_macos_host_find_drawn_text_id_ascii(ws, "Open confirm dialog (Cmd+Shift+M)") <= 0,
            "Tooltip label retired on hover leave");
      total_overlay_text_checks += 1;

      int32_t shadows_before_menu = prism_macos_host_get_stats(ws).box_shadow_draw_calls;
      CHECK_EQ_I32(
          prism_macos_host_send_workspace_action(ws, PRISM_WORKSPACE_ACTION_OPEN_CONTEXT_MENU, 420, 160),
          PRISM_OK,
          "open context menu");
      CHECK_EQ_I32(prism_macos_host_query_workspace_snapshot(ws, &snap), PRISM_OK, "snap ctx open");
      CHECK_EQ_I32(snap.context_menu_open, 1, "context_menu_open == 1");
      CHECK(prism_macos_host_get_stats(ws).box_shadow_draw_calls > shadows_before_menu,
            "ContextMenu rasterized blurred BoxShadow");
      CHECK(prism_macos_host_find_drawn_text_id_ascii(ws, "Pin Active Row") > 0,
            "ContextMenu rasterized Pin Active Row");
      CHECK(prism_macos_host_find_drawn_text_id_ascii(ws, "Open Confirm Dialog") > 0,
            "ContextMenu rasterized Open Confirm Dialog");
      CHECK_EQ_I32(prism_macos_host_send_ns_mouse_down(ws, 436.0, 176.0, PRISM_MOUSE_BUTTON_LEFT, 1, 0), PRISM_OK, "ctx down");
      CHECK_EQ_I32(prism_macos_host_send_ns_mouse_up(ws, 436.0, 176.0, PRISM_MOUSE_BUTTON_LEFT, 1, 0), PRISM_OK, "ctx up");
      CHECK_EQ_I32(prism_macos_host_query_workspace_snapshot(ws, &snap), PRISM_OK, "snap ctx close");
      CHECK_EQ_I32(snap.context_menu_open, 0, "context_menu_open == 0");
      CHECK(prism_macos_host_find_drawn_text_id_ascii(ws, "Pin Active Row") <= 0,
            "ContextMenu text retired on close");
      total_overlay_text_checks += 1;

      int32_t shadows_before_modal = prism_macos_host_get_stats(ws).box_shadow_draw_calls;
      CHECK_EQ_I32(prism_macos_host_send_workspace_action(ws, PRISM_WORKSPACE_ACTION_OPEN_MODAL, 0, 0), PRISM_OK, "open modal");
      CHECK(prism_macos_host_get_stats(ws).box_shadow_draw_calls > shadows_before_modal,
            "Modal rasterized blurred BoxShadow");
      CHECK(prism_macos_host_find_drawn_text_id_ascii(ws, "Confirm Dialog") > 0,
            "Modal rasterized Confirm Dialog title");
      total_overlay_text_checks += 1;
      prism_interaction_state_t ist;
      CHECK_EQ_I32(prism_macos_host_query_interaction_state(ws, &ist), PRISM_OK, "ist modal");
      CHECK_EQ_I32(ist.trap_depth, 1, "trap_depth == 1");
      CHECK_EQ_I32(prism_macos_host_send_ns_key_down(ws, 0x30, u16_tab, 1, u16_tab, 1, 0, 0), PRISM_OK, "Tab in modal");
      CHECK_EQ_I32(prism_macos_host_query_interaction_state(ws, &ist), PRISM_OK, "ist after Tab");
      CHECK_EQ_I32(ist.trap_depth, 1, "still trapped");
      CHECK_EQ_I32(prism_macos_host_send_workspace_action(ws, PRISM_WORKSPACE_ACTION_CLOSE_MODAL, 0, 0), PRISM_OK, "close modal");
      CHECK_EQ_I32(prism_macos_host_query_interaction_state(ws, &ist), PRISM_OK, "ist post modal");
      CHECK_EQ_I32(ist.trap_depth, 0, "trap_depth == 0");

      /* Stage 6: NSAccessibility query & action + NSMenu command/gate + NSDraggingDestination. */
      @autoreleasepool {
        NSView *view = prism_macos_host_get_nsview(ws);
        PrismA11yElement *archiveItem =
            find_a11y_element(view, NSAccessibilityRowRole, NSAccessibilityOutlineRowSubrole, @"Archive");
        CHECK(archiveItem != nil, "NSAccessibility Archive item found");
        [archiveItem setAccessibilityDisclosed:YES];
        CHECK([archiveItem isAccessibilityDisclosed], "Archive expanded via NSAccessibility");
      }
      CHECK_EQ_I32(prism_macos_host_query_workspace_snapshot(ws, &snap), PRISM_OK, "snap post a11y");
      CHECK_EQ_I32(snap.tree_visible_count, 24, "Archive expanded -> 24");

      prism_macos_host_activate_main_menu(ws);
      CHECK_EQ_I32(
          prism_macos_host_perform_menu_key_equivalent(ws, 0x01, u16_s, 1, u16_s, 1, PRISM_MODIFIER_META),
          1,
          "Cmd+S via NSMenu");
      CHECK_EQ_I32(prism_macos_host_query_workspace_snapshot(ws, &snap), PRISM_OK, "snap Save");
      CHECK_EQ_I32(snap.app_menu_command_count, 1, "Save executed");
      CHECK_EQ_I32(
          prism_macos_host_send_workspace_action(ws, PRISM_WORKSPACE_ACTION_TOGGLE_MENU_SAVE_ENABLED, -1, 0),
          PRISM_OK,
          "disable Save");
      @autoreleasepool {
        NSMenuItem *saveItem = prism_macos_host_menu_item_for_command(ws, PRISM_WORKSPACE_CMD_SAVE);
        CHECK(saveItem != nil && [saveItem isEnabled] == NO, "Save NSMenuItem disabled");
      }
      (void)prism_macos_host_perform_menu_key_equivalent(ws, 0x01, u16_s, 1, u16_s, 1, PRISM_MODIFIER_META);
      CHECK_EQ_I32(prism_macos_host_query_workspace_snapshot(ws, &snap), PRISM_OK, "snap after blocked Save");
      CHECK_EQ_I32(snap.app_menu_command_count, 1, "disabled Cmd+S executed 0 times");
      CHECK_EQ_I32(
          prism_macos_host_send_workspace_action(ws, PRISM_WORKSPACE_ACTION_TOGGLE_MENU_SAVE_ENABLED, 1, 0),
          PRISM_OK,
          "re-enable Save");

      uint64_t ns_op = 0;
      int32_t accepted = 0;
      CHECK_EQ_I32(
          prism_macos_host_drag_enter(
              ws, 110.0, 428.0, PRISM_DROP_EFFECT_COPY | PRISM_DROP_EFFECT_MOVE,
              NULL, 0, drag_paths, 2, &ns_op),
          PRISM_DROP_EFFECT_COPY,
          "drag enter drop-files");
      CHECK_EQ_I32(
          prism_macos_host_drag_drop(
              ws, 110.0, 428.0, PRISM_DROP_EFFECT_COPY,
              NULL, 0, drag_paths, 2, &accepted),
          PRISM_OK,
          "drag drop files");
      CHECK_EQ_I32(accepted, 1, "file drop accepted");
      accepted = 0;
      CHECK_EQ_I32(
          prism_macos_host_drag_drop(
              ws, 110.0, 522.0, PRISM_DROP_EFFECT_MOVE,
              u16_emoji_text, 13, NULL, 0, &accepted),
          PRISM_OK,
          "drag drop emoji text");
      CHECK_EQ_I32(accepted, 1, "text drop accepted");
      CHECK_EQ_I32(prism_macos_host_query_workspace_snapshot(ws, &snap), PRISM_OK, "snap post drops");
      CHECK_EQ_I32(snap.drop_count, 2, "drop_count == 2");

      /* Stage 7: Frame rejection recovery + companion window tick. */
      prism_macos_host_set_defer_commit(ws, 1);
      CHECK_EQ_I32(prism_macos_host_send_ns_mouse_move(ws, 420.0, 120.0, 0), PRISM_OK, "stage move");
      CHECK_EQ_I32(prism_macos_host_reject_pending_frame(ws), PRISM_OK, "reject pending frame");
      prism_macos_host_set_defer_commit(ws, 0);
      CHECK_EQ_I32(prism_macos_host_send_ns_mouse_move(ws, 400.0, 82.0, 0), PRISM_OK, "recovery move");
      macos_endurance_record_stats(ws, &acc);

      prism_host_event_t ev_aux_idle = prism_event_idle_tick();
      CHECK_EQ_I32(prism_macos_host_dispatch_event(aux, &ev_aux_idle), PRISM_OK, "aux idle tick");
      macos_endurance_record_stats(aux, &acc);

      /* Stage 8: No-next-frame direct window destroy & per-round strict zero-leak verification. */
      /* Alternate explicit image release (odd rounds) vs automatic teardown drain (even rounds). */
      if ((r % 2) == 1) {
        CHECK_EQ_I32(prism_macos_host_release_image(ws, 1001), PRISM_OK, "explicit release showcase image");
        CHECK_EQ_I32((int32_t)prism_macos_host_image_live_count(ws), 0, "ws image_live == 0 after explicit release");
      }
      prism_session_diagnostics_t d_ws, d_aux;
      prism_macos_host_stats_t s_ws, s_aux;
      memset(&d_ws, 0, sizeof(d_ws));
      memset(&d_aux, 0, sizeof(d_aux));
      memset(&s_ws, 0, sizeof(s_ws));
      memset(&s_aux, 0, sizeof(s_aux));
      CHECK_EQ_I32((int32_t)prism_macos_host_destroy(ws, &d_ws, &s_ws), 0, "ws pool leaked 0");
      CHECK_EQ_I32((int32_t)prism_macos_host_destroy(aux, &d_aux, &s_aux), 0, "aux pool leaked 0");

      CHECK_EQ_I32(d_ws.is_window_strictly_clean, 1, "ws strictly clean");
      CHECK_EQ_I32(d_aux.is_window_strictly_clean, 1, "aux strictly clean");
      CHECK_EQ_I32(s_ws.ct_live_count, 0, "ws ct_live == 0");
      CHECK_EQ_I32(s_aux.ct_live_count, 0, "aux ct_live == 0");
      CHECK_EQ_I32(s_ws.ct_alloc_count, s_ws.ct_release_count, "ws ct_alloc == ct_release");
      CHECK_EQ_I32(s_aux.ct_alloc_count, s_aux.ct_release_count, "aux ct_alloc == ct_release");
      CHECK_EQ_I32(s_ws.ct_retain_anomalies, 0, "ws CFGetRetainCount anomalies == 0");
      CHECK_EQ_I32(s_aux.ct_retain_anomalies, 0, "aux CFGetRetainCount anomalies == 0");
      CHECK_EQ_I32(s_ws.image_live_count, 0, "ws image_live == 0");
      CHECK(s_ws.image_cg_alloc_count >= 1 &&
                s_ws.image_cg_alloc_count == s_ws.image_cg_release_count,
            "ws CGImageRef alloc == release");
      CHECK_EQ_I32(s_ws.decode_errors + s_aux.decode_errors, 0, "0 decode errors");
      CHECK_EQ_I32(s_ws.raster_errors + s_aux.raster_errors, 0, "0 raster errors");
      CHECK_EQ_I32(s_ws.pool_violation_count + s_aux.pool_violation_count, 0, "0 pool violations");

      total_ct_alloc += (int64_t)s_ws.ct_alloc_count + (int64_t)s_aux.ct_alloc_count;
      total_ct_release += (int64_t)s_ws.ct_release_count + (int64_t)s_aux.ct_release_count;
      total_grad_draws += (int64_t)s_ws.gradient_draw_calls;
      total_path_draws += (int64_t)s_ws.path_draw_calls;
      total_clip_paths += (int64_t)s_ws.clip_path_calls;
      total_shadow_draws += (int64_t)s_ws.box_shadow_draw_calls;
      total_image_draws += (int64_t)s_ws.image_draw_calls;
      total_cg_img_alloc += (int64_t)s_ws.image_cg_alloc_count;
      total_cg_img_release += (int64_t)s_ws.image_cg_release_count;
    }

    [CATransaction flush];
    @autoreleasepool {
      NSEvent *drain_ev = nil;
      while ((drain_ev = [NSApp nextEventMatchingMask:NSEventMaskAny
                                            untilDate:[NSDate distantPast]
                                               inMode:NSDefaultRunLoopMode
                                              dequeue:YES]) != nil) {
        [NSApp sendEvent:drain_ev];
      }
      [[NSRunLoop currentRunLoop]
             runMode:NSDefaultRunLoopMode
          beforeDate:[NSDate dateWithTimeIntervalSinceNow:0.001]];
    }

    CHECK_EQ_I32(prism_bridge_window_active_count(), 0, "0 active windows after round");
    CHECK_EQ_I32(prism_bridge_runtime_is_clean(), 1, "runtime clean after round");
    CHECK_EQ_I32(prism_macos_text_global_live_count(), 0, "global ct_live == 0 after round");
    CHECK_EQ_I32(prism_macos_host_global_image_live_count(), 0, "global image_live == 0 after round");
    CHECK_EQ_I32(prism_macos_host_global_cg_image_live_count(), 0, "global cg_image_live == 0 after round");
    CHECK_EQ_I32(prism_macos_a11y_live_element_count(), 0, "global a11y_live == 0 after round");
    CHECK_EQ_I32(prism_macos_menu_live_object_count(), 0, "global menu_live == 0 after round");

    int32_t done = r + 1;
    if (done == 25) rss_r25 = macos_sample_process_rss_bytes();
    else if (done == 50) rss_r50 = macos_sample_process_rss_bytes();
    else if (done == 100) rss_r100 = macos_sample_process_rss_bytes();
    else if (done == 150) rss_r150 = macos_sample_process_rss_bytes();
    else if (done == 200) rss_r200 = macos_sample_process_rss_bytes();
  }

  CHECK(rss_r25 > 0ULL && rss_r50 > 0ULL && rss_r100 > 0ULL && rss_r150 > 0ULL && rss_r200 > 0ULL,
        "all macOS RSS checkpoints non-zero");
  double drift_mb = ((double)rss_r200 - (double)rss_r25) / (1024.0 * 1024.0);
  double slope_kb_r = ((double)rss_r200 - (double)rss_r25) / 1024.0 / 175.0;
  if (!(drift_mb < 48.0) || !(slope_kb_r < 128.0)) {
    fprintf(stderr, "  [rss-fail] macos_endurance rss_mb=[r0:%.2f,r25:%.2f,r50:%.2f,r100:%.2f,r150:%.2f,r200:%.2f] drift_mb=%.2f slope_kb_r=%.2f\n",
            (double)rss_r0 / (1024.0 * 1024.0),
            (double)rss_r25 / (1024.0 * 1024.0),
            (double)rss_r50 / (1024.0 * 1024.0),
            (double)rss_r100 / (1024.0 * 1024.0),
            (double)rss_r150 / (1024.0 * 1024.0),
            (double)rss_r200 / (1024.0 * 1024.0),
            drift_mb,
            slope_kb_r);
  }

  CHECK(acc.layout_visited > 0 && acc.layout_cache_hits > 0, "layout cache hits > 0");
  CHECK(acc.scene_recomputed > 0 && acc.max_scene_recomputed < 1200, "scene recomputed bounded");
  CHECK_EQ_I32(blink_4k_samples, 6, "6 periodic 4K blink samples (phase-aligned with r25..r200)");
  CHECK(max_4k_blink_damage_area > 0.0 && max_4k_blink_damage_area < 1000.0,
        "4K blink max damage_area < 1000 px^2");
  CHECK_EQ_I32(blink_4k_measure_calls, 0, "4K blink 0 text_measure_calls");
  CHECK(acc.commit_bytes > 0, "commit bytes recorded");
  CHECK(total_ct_alloc > 0 && total_ct_alloc == total_ct_release, "CoreText alloc == release");
  CHECK_EQ_I32(prism_macos_text_global_retain_anomalies(), 0, "global CFGetRetainCount anomalies == 0");
  CHECK(total_grad_draws >= (int64_t)(rounds * 2), "macOS gradients rasterized every round");
  CHECK(total_path_draws >= (int64_t)(rounds * 2), "macOS Bezier paths rasterized every round");
  CHECK(total_clip_paths >= (int64_t)rounds, "macOS PushClipPath executed every round");
  CHECK(total_shadow_draws >= (int64_t)(rounds * 3), "macOS blurred BoxShadows rasterized across overlays");
  CHECK(total_image_draws >= (int64_t)rounds, "macOS DrawImage rasterized every round");
  CHECK(total_cg_img_alloc >= (int64_t)rounds && total_cg_img_alloc == total_cg_img_release,
        "macOS CGImageRef alloc == release");
  CHECK_EQ_I32(total_overlay_text_checks, rounds * 3, "macOS overlay text checks == 3*rounds");
  CHECK_EQ_I32(prism_macos_host_global_image_live_count(), 0, "final global image_live == 0");
  CHECK_EQ_I32(prism_macos_host_global_cg_image_live_count(), 0, "final global cg_image_live == 0");
  CHECK(drift_mb < 48.0, "macOS steady-state RSS drift (r25..r200) < 48 MB");
  CHECK(slope_kb_r < 128.0, "macOS steady-state RSS slope (r25..r200) < 128 KB/round");

  int64_t hit_pct = (acc.layout_visited > 0)
                        ? (acc.layout_cache_hits * 100 / acc.layout_visited)
                        : 0;
  printf("ENDURANCE_200_MACOS_PASS rounds=%d layout_hits=%lld/%lld (%lld%%) scene_recomp=%lld max_scene=%d blink4k_max_area=%.1f commit_bytes=%lld ct_shaped=%lld/%lld ct_retain_anomalies=%d grad_draws=%lld path_draws=%lld clip_paths=%lld shadow_draws=%lld image_draws=%lld cg_images=%lld/%lld overlay_text_checks=%d rss_mb=[r0:%.2f,r25:%.2f,r50:%.2f,r100:%.2f,r150:%.2f,r200:%.2f] drift_mb=%.2f slope_kb_r=%.2f ct_live=0 image_live=0 cg_image_live=0 a11y_live=0 menu_live=0 runtime_clean=1\n",
         rounds,
         (long long)acc.layout_cache_hits,
         (long long)acc.layout_visited,
         (long long)hit_pct,
         (long long)acc.scene_recomputed,
         acc.max_scene_recomputed,
         max_4k_blink_damage_area,
         (long long)acc.commit_bytes,
         (long long)total_ct_alloc,
         (long long)total_ct_release,
         prism_macos_text_global_retain_anomalies(),
         (long long)total_grad_draws,
         (long long)total_path_draws,
         (long long)total_clip_paths,
         (long long)total_shadow_draws,
         (long long)total_image_draws,
         (long long)total_cg_img_alloc,
         (long long)total_cg_img_release,
         total_overlay_text_checks,
         (double)rss_r0 / (1024.0 * 1024.0),
         (double)rss_r25 / (1024.0 * 1024.0),
         (double)rss_r50 / (1024.0 * 1024.0),
         (double)rss_r100 / (1024.0 * 1024.0),
         (double)rss_r150 / (1024.0 * 1024.0),
         (double)rss_r200 / (1024.0 * 1024.0),
         drift_mb,
         slope_kb_r);
}

/* ---- M-02 Full 17-op @locus macOS Rasterizer, Image Pool & characterIndexForPoint: Suite ---- */

typedef struct mac_wire_buf {
  uint8_t data[16384];
  size_t len;
} mac_wire_buf_t;

static void mw_u32(mac_wire_buf_t *b, uint32_t v) {
  write_u32_le(b->data + b->len, v);
  b->len += 4;
}

static void mw_i32(mac_wire_buf_t *b, int32_t v) {
  write_i32_le(b->data + b->len, v);
  b->len += 4;
}

static void mw_f64(mac_wire_buf_t *b, double v) {
  write_f64_le(b->data + b->len, v);
  b->len += 8;
}

static void mw_patch_i32(mac_wire_buf_t *b, size_t off, int32_t v) {
  write_i32_le(b->data + off, v);
}

static void mw_rect(mac_wire_buf_t *b, double x, double y, double w, double h) {
  mw_f64(b, x);
  mw_f64(b, y);
  mw_f64(b, w);
  mw_f64(b, h);
}

static void mw_radii(
    mac_wire_buf_t *b,
    double tlx, double tly,
    double trx, double try_,
    double brx, double bry,
    double blx, double bly) {
  mw_f64(b, tlx); mw_f64(b, tly);
  mw_f64(b, trx); mw_f64(b, try_);
  mw_f64(b, brx); mw_f64(b, bry);
  mw_f64(b, blx); mw_f64(b, bly);
}

static void mw_rrect(mac_wire_buf_t *b, double x, double y, double w, double h, double r) {
  mw_rect(b, x, y, w, h);
  mw_radii(b, r, r, r, r, r, r, r, r);
}

static void mw_color(mac_wire_buf_t *b, double r, double g, double bl, double a) {
  mw_f64(b, r);
  mw_f64(b, g);
  mw_f64(b, bl);
  mw_f64(b, a);
}

static void mw_paint_solid(mac_wire_buf_t *b, double r, double g, double bl, double a) {
  mw_i32(b, PRISM_PAINT_SOLID);
  mw_i32(b, 0);
  mw_color(b, r, g, bl, a);
}

static void mw_stroke_hdr(
    mac_wire_buf_t *b,
    double width,
    double miter_limit,
    int32_t cap,
    int32_t join,
    int32_t align) {
  mw_f64(b, width);
  mw_f64(b, miter_limit);
  mw_i32(b, cap);
  mw_i32(b, join);
  mw_i32(b, align);
  mw_i32(b, 0);
}

static void mw_path_move(mac_wire_buf_t *b, double x, double y) {
  mw_i32(b, PRISM_PATH_CMD_MOVE_TO);
  mw_i32(b, 0);
  mw_f64(b, x);
  mw_f64(b, y);
}

static void mw_path_line(mac_wire_buf_t *b, double x, double y) {
  mw_i32(b, PRISM_PATH_CMD_LINE_TO);
  mw_i32(b, 0);
  mw_f64(b, x);
  mw_f64(b, y);
}

static void mw_path_quad(mac_wire_buf_t *b, double cx, double cy, double x, double y) {
  mw_i32(b, PRISM_PATH_CMD_QUAD_TO);
  mw_i32(b, 0);
  mw_f64(b, cx); mw_f64(b, cy);
  mw_f64(b, x); mw_f64(b, y);
}

static void mw_path_cubic(
    mac_wire_buf_t *b,
    double c1x, double c1y,
    double c2x, double c2y,
    double x, double y) {
  mw_i32(b, PRISM_PATH_CMD_CUBIC_TO);
  mw_i32(b, 0);
  mw_f64(b, c1x); mw_f64(b, c1y);
  mw_f64(b, c2x); mw_f64(b, c2y);
  mw_f64(b, x); mw_f64(b, y);
}

static void mw_path_close(mac_wire_buf_t *b) {
  mw_i32(b, PRISM_PATH_CMD_CLOSE);
  mw_i32(b, 0);
}

static void mw_begin_df_rect(
    mac_wire_buf_t *df,
    double dmg_x,
    double dmg_y,
    double dmg_w,
    double dmg_h) {
  memset(df, 0, sizeof(*df));
  mw_u32(df, PRISM_LOCUS_WIRE_MAGIC);
  mw_i32(df, PRISM_LOCUS_WIRE_VERSION);
  mw_i32(df, 1); /* damage_count = 1 */
  mw_i32(df, 0); /* command_count placeholder */
  mw_i32(df, 0); /* byte_len placeholder */
  mw_i32(df, 0); /* flags */
  mw_rect(df, dmg_x, dmg_y, dmg_w, dmg_h);
}

static void mw_begin_df(mac_wire_buf_t *df, double dmg_w, double dmg_h) {
  mw_begin_df_rect(df, 0.0, 0.0, dmg_w, dmg_h);
}

static void mw_push_transform(
    mac_wire_buf_t *df,
    double a, double b, double c, double d, double e, double f) {
  mw_i32(df, PRISM_LOCUS_OP_PUSH_TRANSFORM);
  mw_i32(df, 56);
  mw_f64(df, a); mw_f64(df, b);
  mw_f64(df, c); mw_f64(df, d);
  mw_f64(df, e); mw_f64(df, f);
}

static void mw_pop_transform(mac_wire_buf_t *df) {
  mw_i32(df, PRISM_LOCUS_OP_POP_TRANSFORM);
  mw_i32(df, 8);
}

static int32_t mw_rasterize_df(
    prism_macos_host_t *host,
    mac_wire_buf_t *df,
    int32_t op_count) {
  mw_patch_i32(df, 12, op_count);
  mw_patch_i32(df, 16, (int32_t)df->len);

  mac_wire_buf_t commit;
  memset(&commit, 0, sizeof(commit));
  mw_u32(&commit, PRISM_FRAME_COMMIT_MAGIC);
  mw_i32(&commit, PRISM_PROTOCOL_VERSION);
  mw_i32(&commit, 1);
  mw_i32(&commit, PRISM_FRAME_FLAG_HAS_DAMAGE | (op_count > 0 ? PRISM_FRAME_FLAG_HAS_OPS : 0));
  mw_i32(&commit, PRISM_CURSOR_ARROW);
  mw_i32(&commit, 0); /* acq */
  mw_i32(&commit, 0); /* ret */
  mw_i32(&commit, (int32_t)df->len);
  mw_i32(&commit, (int32_t)(PRISM_FRAME_COMMIT_HEADER_BYTES + df->len));
  mw_i32(&commit, 0);
  if (commit.len + df->len > sizeof(commit.data)) {
    return PRISM_ERR_BUFFER_TOO_SMALL;
  }
  memcpy(commit.data + commit.len, df->data, df->len);
  commit.len += df->len;

  prism_frame_commit_view_t view;
  int32_t err_off = 0;
  int32_t rc = prism_decode_frame_commit(commit.data, commit.len, &view, &err_off);
  if (rc != PRISM_OK) {
    return rc;
  }
  return prism_macos_host_rasterize_commit_for_test(host, &view);
}

/* ---- Test 34-35: Linear & Radial Gradients (Rect/RoundedRect/Path Fill & Stroke) ---- */

static void test_m02_gradients_linear_and_radial_fill_and_stroke(
    prism_macos_backend_t backend,
    const char *label) {
  g_tests_run += 1;

  prism_macos_host_config_t cfg = prism_macos_host_default_config(PRISM_APP_KIND_COUNTER);
  cfg.logical_width = 400.0;
  cfg.logical_height = 240.0;
  cfg.scale_factor = 1.0;
  cfg.requested_backend = backend;

  prism_macos_host_t *host = prism_macos_host_create(&cfg);
  CHECK(host != NULL, "gradient host created");

  mac_wire_buf_t df;
  mw_begin_df(&df, 400.0, 240.0);
  int32_t ops = 0;

  /* Op 1: LinearGradient RectFill (20..180, 20..80): Red (0.0) -> Green (0.5) -> Blue (1.0) */
  {
    size_t s = df.len;
    mw_i32(&df, PRISM_LOCUS_OP_DRAW_RECT_FILL);
    mw_i32(&df, 0);
    mw_rect(&df, 20.0, 20.0, 160.0, 60.0);
    mw_i32(&df, PRISM_PAINT_LINEAR_GRADIENT);
    mw_i32(&df, 3);
    mw_f64(&df, 20.0); mw_f64(&df, 50.0);
    mw_f64(&df, 180.0); mw_f64(&df, 50.0);
    mw_f64(&df, 0.0); mw_color(&df, 1.0, 0.0, 0.0, 1.0);
    mw_f64(&df, 0.5); mw_color(&df, 0.0, 1.0, 0.0, 1.0);
    mw_f64(&df, 1.0); mw_color(&df, 0.0, 0.0, 1.0, 1.0);
    mw_patch_i32(&df, s + 4, (int32_t)(df.len - s));
    ops += 1;
  }

  /* Op 2: RadialGradient RoundedRectFill (220..360, 20..120, r=20): center Red -> outer Blue */
  {
    size_t s = df.len;
    mw_i32(&df, PRISM_LOCUS_OP_DRAW_ROUNDED_RECT_FILL);
    mw_i32(&df, 0);
    mw_rrect(&df, 220.0, 20.0, 140.0, 100.0, 20.0);
    mw_i32(&df, PRISM_PAINT_RADIAL_GRADIENT);
    mw_i32(&df, 2);
    mw_f64(&df, 290.0); mw_f64(&df, 70.0);
    mw_f64(&df, 60.0);
    mw_f64(&df, 0.0); mw_color(&df, 1.0, 0.0, 0.0, 1.0);
    mw_f64(&df, 1.0); mw_color(&df, 0.0, 0.0, 1.0, 1.0);
    mw_patch_i32(&df, s + 4, (int32_t)(df.len - s));
    ops += 1;
  }

  /* Op 3: LinearGradient RectStroke (20..180, 110..170, sw=10): Red -> Blue */
  {
    size_t s = df.len;
    mw_i32(&df, PRISM_LOCUS_OP_DRAW_RECT_STROKE);
    mw_i32(&df, 0);
    mw_rect(&df, 20.0, 110.0, 160.0, 60.0);
    mw_stroke_hdr(&df, 10.0, 4.0, PRISM_STROKE_CAP_BUTT, PRISM_STROKE_JOIN_MITER, PRISM_STROKE_ALIGN_CENTER);
    mw_i32(&df, PRISM_PAINT_LINEAR_GRADIENT);
    mw_i32(&df, 2);
    mw_f64(&df, 20.0); mw_f64(&df, 110.0);
    mw_f64(&df, 180.0); mw_f64(&df, 110.0);
    mw_f64(&df, 0.0); mw_color(&df, 1.0, 0.0, 0.0, 1.0);
    mw_f64(&df, 1.0); mw_color(&df, 0.0, 0.0, 1.0, 1.0);
    mw_patch_i32(&df, s + 4, (int32_t)(df.len - s));
    ops += 1;
  }

  /* Op 4: RadialGradient PathFill (triangle 220..360, 140..220) */
  {
    size_t s = df.len;
    mw_i32(&df, PRISM_LOCUS_OP_DRAW_PATH_FILL);
    mw_i32(&df, 0);
    mw_i32(&df, PRISM_FILL_RULE_NON_ZERO);
    mw_i32(&df, 4);
    mw_path_move(&df, 290.0, 140.0);
    mw_path_line(&df, 360.0, 220.0);
    mw_path_line(&df, 220.0, 220.0);
    mw_path_close(&df);
    mw_i32(&df, PRISM_PAINT_RADIAL_GRADIENT);
    mw_i32(&df, 2);
    mw_f64(&df, 290.0); mw_f64(&df, 195.0);
    mw_f64(&df, 50.0);
    mw_f64(&df, 0.0); mw_color(&df, 0.0, 1.0, 0.0, 1.0);
    mw_f64(&df, 1.0); mw_color(&df, 1.0, 0.0, 1.0, 1.0);
    mw_patch_i32(&df, s + 4, (int32_t)(df.len - s));
    ops += 1;
  }

  /* Op 5: LinearGradient PathStroke (horizontal line 20..180 at y=205, sw=12): Green -> Red */
  {
    size_t s = df.len;
    mw_i32(&df, PRISM_LOCUS_OP_DRAW_PATH_STROKE);
    mw_i32(&df, 0);
    mw_i32(&df, PRISM_FILL_RULE_NON_ZERO);
    mw_i32(&df, 2);
    mw_path_move(&df, 20.0, 205.0);
    mw_path_line(&df, 180.0, 205.0);
    mw_stroke_hdr(&df, 12.0, 4.0, PRISM_STROKE_CAP_BUTT, PRISM_STROKE_JOIN_MITER, PRISM_STROKE_ALIGN_CENTER);
    mw_i32(&df, PRISM_PAINT_LINEAR_GRADIENT);
    mw_i32(&df, 2);
    mw_f64(&df, 20.0); mw_f64(&df, 205.0);
    mw_f64(&df, 180.0); mw_f64(&df, 205.0);
    mw_f64(&df, 0.0); mw_color(&df, 0.0, 1.0, 0.0, 1.0);
    mw_f64(&df, 1.0); mw_color(&df, 1.0, 0.0, 0.0, 1.0);
    mw_patch_i32(&df, s + 4, (int32_t)(df.len - s));
    ops += 1;
  }

  /* Op 6: LinearGradient RoundedRectStroke (20..180, 222..234 -> top edge at y=222, sw=6): Blue -> Yellow */
  {
    size_t s = df.len;
    mw_i32(&df, PRISM_LOCUS_OP_DRAW_ROUNDED_RECT_STROKE);
    mw_i32(&df, 0);
    mw_rrect(&df, 20.0, 222.0, 160.0, 14.0, 4.0);
    mw_stroke_hdr(&df, 6.0, 4.0, PRISM_STROKE_CAP_BUTT, PRISM_STROKE_JOIN_MITER, PRISM_STROKE_ALIGN_CENTER);
    mw_i32(&df, PRISM_PAINT_LINEAR_GRADIENT);
    mw_i32(&df, 2);
    mw_f64(&df, 20.0); mw_f64(&df, 222.0);
    mw_f64(&df, 180.0); mw_f64(&df, 222.0);
    mw_f64(&df, 0.0); mw_color(&df, 0.0, 0.0, 1.0, 1.0);
    mw_f64(&df, 1.0); mw_color(&df, 1.0, 1.0, 0.0, 1.0);
    mw_patch_i32(&df, s + 4, (int32_t)(df.len - s));
    ops += 1;
  }

  CHECK_EQ_I32(mw_rasterize_df(host, &df, ops), PRISM_OK, "gradient rasterize ok");

  int32_t pw = 0, ph = 0;
  prism_macos_host_get_physical_size(host, &pw, &ph);
  size_t fb_bytes = (size_t)pw * (size_t)ph * 4U;
  uint8_t *fb = (uint8_t *)malloc(fb_bytes);
  CHECK(fb != NULL, "alloc gradient fb");
  CHECK_EQ_I32(prism_macos_host_read_pixels(host, fb, fb_bytes), PRISM_OK, "read gradient fb");

  /* Verify Op 1 linear gradient monotonic progression: left red -> mid green -> right blue */
  uint8_t p_l[4], p_q1[4], p_m[4], p_q3[4], p_r[4];
  sample_pixel(fb, pw, ph, 22, 50, p_l);
  sample_pixel(fb, pw, ph, 60, 50, p_q1);
  sample_pixel(fb, pw, ph, 100, 50, p_m);
  sample_pixel(fb, pw, ph, 140, 50, p_q3);
  sample_pixel(fb, pw, ph, 178, 50, p_r);
  CHECK(p_l[0] > 235 && p_l[1] < 25 && p_l[2] < 20, "lin grad left is red");
  CHECK(p_q1[0] > 90 && p_q1[0] < 170 && p_q1[1] > 90 && p_q1[1] < 170, "lin grad 25% transitions R->G");
  CHECK(p_m[1] > 230 && p_m[0] < 25 && p_m[2] < 25, "lin grad center is green");
  CHECK(p_q3[1] > 90 && p_q3[1] < 170 && p_q3[2] > 90 && p_q3[2] < 170, "lin grad 75% transitions G->B");
  CHECK(p_r[2] > 235 && p_r[0] < 20 && p_r[1] < 25, "lin grad right is blue");
  CHECK(p_l[0] > p_q1[0] && p_q1[0] > p_m[0] && p_m[2] < p_q3[2] && p_q3[2] < p_r[2],
        "lin grad strictly monotonic across stops");

  /* Verify Op 2 radial gradient RoundedRectFill: center red -> mid purple -> edge blue, rounded corner white */
  uint8_t rc0[4], rcm[4], rce[4], rcorner[4];
  sample_pixel(fb, pw, ph, 290, 70, rc0);
  sample_pixel(fb, pw, ph, 320, 70, rcm);
  sample_pixel(fb, pw, ph, 355, 70, rce);
  sample_pixel(fb, pw, ph, 222, 22, rcorner);
  CHECK(rc0[0] > 235 && rc0[2] < 20, "radial center is red");
  CHECK(rcm[0] > 90 && rcm[0] < 175 && rcm[2] > 90 && rcm[2] < 175, "radial mid is purple blend");
  CHECK(rce[2] > 235 && rce[0] < 20, "radial outer is blue");
  CHECK(color_near(rcorner, 255, 255, 255, 2), "radial rounded rect corner clipped cleanly to white");

  /* Verify Op 3 linear gradient RectStroke: top stroke transitions red -> purple -> blue, interior white */
  uint8_t sl[4], sm[4], sr[4], sin_px[4];
  sample_pixel(fb, pw, ph, 25, 110, sl);
  sample_pixel(fb, pw, ph, 100, 110, sm);
  sample_pixel(fb, pw, ph, 175, 110, sr);
  sample_pixel(fb, pw, ph, 100, 140, sin_px);
  CHECK(sl[0] > 220 && sl[2] < 35, "rect stroke grad left red");
  CHECK(sm[0] > 90 && sm[0] < 175 && sm[2] > 90 && sm[2] < 175, "rect stroke grad mid purple");
  CHECK(sr[2] > 220 && sr[0] < 35, "rect stroke grad right blue");
  CHECK(color_near(sin_px, 255, 255, 255, 0), "rect stroke interior stays pure white");

  /* Verify Op 4 radial gradient PathFill, Op 5 linear gradient PathStroke & Op 6 RoundedRectStroke */
  uint8_t pf_c[4], pf_e[4], ps_l[4], ps_r[4], rrs_l[4], rrs_r[4];
  sample_pixel(fb, pw, ph, 290, 195, pf_c);
  sample_pixel(fb, pw, ph, 345, 215, pf_e);
  sample_pixel(fb, pw, ph, 25, 205, ps_l);
  sample_pixel(fb, pw, ph, 175, 205, ps_r);
  sample_pixel(fb, pw, ph, 30, 222, rrs_l);
  sample_pixel(fb, pw, ph, 170, 222, rrs_r);
  CHECK(pf_c[1] > 230 && pf_c[0] < 25, "path fill radial center green");
  CHECK(pf_e[0] > 220 && pf_e[2] > 220 && pf_e[1] < 35, "path fill radial edge magenta");
  CHECK(ps_l[1] > 220 && ps_l[0] < 35, "path stroke linear left green");
  CHECK(ps_r[0] > 220 && ps_r[1] < 35, "path stroke linear right red");
  CHECK(rrs_l[2] > 210 && rrs_l[0] < 45, "rrect stroke linear left blue");
  CHECK(rrs_r[0] > 210 && rrs_r[1] > 210 && rrs_r[2] < 45, "rrect stroke linear right yellow");

  free(fb);
  prism_session_diagnostics_t diag;
  prism_macos_host_stats_t st;
  CHECK_EQ_I32((int32_t)prism_macos_host_destroy(host, &diag, &st), 0, "gradient host clean");
  CHECK_EQ_I32(st.raster_errors, 0, "gradient 0 raster errors");
  printf("  [ok] m02_gradients (%s, lin=(%u,%u,%u)->(%u,%u,%u)->(%u,%u,%u), rad=(%u,%u,%u)->(%u,%u,%u))\n",
         label, p_l[0], p_l[1], p_l[2], p_m[0], p_m[1], p_m[2], p_r[0], p_r[1], p_r[2],
         rc0[0], rc0[1], rc0[2], rce[0], rce[1], rce[2]);
}

/* ---- Test 36-37: VectorPath NonZero vs EvenOdd, Quad/Cubic Bezier & PushClipPath ---- */

static void test_m02_vector_path_fill_rules_curves_and_clip_path(
    prism_macos_backend_t backend,
    const char *label) {
  g_tests_run += 1;

  prism_macos_host_config_t cfg = prism_macos_host_default_config(PRISM_APP_KIND_COUNTER);
  cfg.logical_width = 420.0;
  cfg.logical_height = 260.0;
  cfg.scale_factor = 1.0;
  cfg.requested_backend = backend;

  prism_macos_host_t *host = prism_macos_host_create(&cfg);
  CHECK(host != NULL, "vector path host created");

  mac_wire_buf_t df;
  mw_begin_df(&df, 420.0, 260.0);
  int32_t ops = 0;

  /* Op 1: Two concentric CW squares with NonZero -> center (60, 60) MUST be filled red */
  {
    size_t s = df.len;
    mw_i32(&df, PRISM_LOCUS_OP_DRAW_PATH_FILL);
    mw_i32(&df, 0);
    mw_i32(&df, PRISM_FILL_RULE_NON_ZERO);
    mw_i32(&df, 10);
    mw_path_move(&df, 20.0, 20.0);
    mw_path_line(&df, 100.0, 20.0);
    mw_path_line(&df, 100.0, 100.0);
    mw_path_line(&df, 20.0, 100.0);
    mw_path_close(&df);
    mw_path_move(&df, 40.0, 40.0);
    mw_path_line(&df, 80.0, 40.0);
    mw_path_line(&df, 80.0, 80.0);
    mw_path_line(&df, 40.0, 80.0);
    mw_path_close(&df);
    mw_paint_solid(&df, 0.9, 0.1, 0.1, 1.0);
    mw_patch_i32(&df, s + 4, (int32_t)(df.len - s));
    ops += 1;
  }

  /* Op 2: Same two concentric CW squares at x=120..200 with EvenOdd -> center (160, 60) MUST be white hole */
  {
    size_t s = df.len;
    mw_i32(&df, PRISM_LOCUS_OP_DRAW_PATH_FILL);
    mw_i32(&df, 0);
    mw_i32(&df, PRISM_FILL_RULE_EVEN_ODD);
    mw_i32(&df, 10);
    mw_path_move(&df, 120.0, 20.0);
    mw_path_line(&df, 200.0, 20.0);
    mw_path_line(&df, 200.0, 100.0);
    mw_path_line(&df, 120.0, 100.0);
    mw_path_close(&df);
    mw_path_move(&df, 140.0, 40.0);
    mw_path_line(&df, 180.0, 40.0);
    mw_path_line(&df, 180.0, 80.0);
    mw_path_line(&df, 140.0, 80.0);
    mw_path_close(&df);
    mw_paint_solid(&df, 0.1, 0.7, 0.2, 1.0);
    mw_patch_i32(&df, s + 4, (int32_t)(df.len - s));
    ops += 1;
  }

  /* Op 3: Quadratic + Cubic Bezier closed lens shape at x=220..380, y=20..100 */
  {
    size_t s = df.len;
    mw_i32(&df, PRISM_LOCUS_OP_DRAW_PATH_FILL);
    mw_i32(&df, 0);
    mw_i32(&df, PRISM_FILL_RULE_NON_ZERO);
    mw_i32(&df, 4);
    mw_path_move(&df, 230.0, 60.0);
    mw_path_quad(&df, 300.0, 10.0, 370.0, 60.0);
    mw_path_cubic(&df, 340.0, 110.0, 260.0, 110.0, 230.0, 60.0);
    mw_path_close(&df);
    mw_paint_solid(&df, 0.1, 0.2, 0.9, 1.0);
    mw_patch_i32(&df, s + 4, (int32_t)(df.len - s));
    ops += 1;
  }

  /* Op 4..6: PushClipPath (EvenOdd concentric diamond/square at 20..180, 130..240) + full red fill + PopClip */
  {
    size_t s = df.len;
    mw_i32(&df, PRISM_LOCUS_OP_PUSH_CLIP_PATH);
    mw_i32(&df, 0);
    mw_i32(&df, PRISM_FILL_RULE_EVEN_ODD);
    mw_i32(&df, 10);
    /* Outer diamond: (100,130)-(170,185)-(100,240)-(30,185) */
    mw_path_move(&df, 100.0, 130.0);
    mw_path_line(&df, 170.0, 185.0);
    mw_path_line(&df, 100.0, 240.0);
    mw_path_line(&df, 30.0, 185.0);
    mw_path_close(&df);
    /* Inner square hole: (85..115, 170..200) */
    mw_path_move(&df, 85.0, 170.0);
    mw_path_line(&df, 115.0, 170.0);
    mw_path_line(&df, 115.0, 200.0);
    mw_path_line(&df, 85.0, 200.0);
    mw_path_close(&df);
    mw_patch_i32(&df, s + 4, (int32_t)(df.len - s));
    ops += 1;

    s = df.len;
    mw_i32(&df, PRISM_LOCUS_OP_DRAW_RECT_FILL);
    mw_i32(&df, 0);
    mw_rect(&df, 0.0, 120.0, 200.0, 130.0);
    mw_paint_solid(&df, 1.0, 0.5, 0.0, 1.0);
    mw_patch_i32(&df, s + 4, (int32_t)(df.len - s));
    ops += 1;

    mw_i32(&df, PRISM_LOCUS_OP_POP_CLIP);
    mw_i32(&df, 8);
    ops += 1;
  }

  /* Op 7..9: Empty PushClipPath must clip out 100% of enclosed rect at (220..380, 130..240) */
  {
    size_t s = df.len;
    mw_i32(&df, PRISM_LOCUS_OP_PUSH_CLIP_PATH);
    mw_i32(&df, 0);
    mw_i32(&df, PRISM_FILL_RULE_NON_ZERO);
    mw_i32(&df, 0);
    mw_patch_i32(&df, s + 4, (int32_t)(df.len - s));
    ops += 1;

    s = df.len;
    mw_i32(&df, PRISM_LOCUS_OP_DRAW_RECT_FILL);
    mw_i32(&df, 0);
    mw_rect(&df, 220.0, 130.0, 160.0, 110.0);
    mw_paint_solid(&df, 0.0, 0.0, 0.0, 1.0);
    mw_patch_i32(&df, s + 4, (int32_t)(df.len - s));
    ops += 1;

    mw_i32(&df, PRISM_LOCUS_OP_POP_CLIP);
    mw_i32(&df, 8);
    ops += 1;
  }

  CHECK_EQ_I32(mw_rasterize_df(host, &df, ops), PRISM_OK, "vector path rasterize ok");

  int32_t pw = 0, ph = 0;
  prism_macos_host_get_physical_size(host, &pw, &ph);
  size_t fb_bytes = (size_t)pw * (size_t)ph * 4U;
  uint8_t *fb = (uint8_t *)malloc(fb_bytes);
  CHECK(fb != NULL, "alloc path fb");
  CHECK_EQ_I32(prism_macos_host_read_pixels(host, fb, fb_bytes), PRISM_OK, "read path fb");

  uint8_t nz_ring[4], nz_center[4], eo_ring[4], eo_center[4];
  sample_pixel(fb, pw, ph, 30, 60, nz_ring);
  sample_pixel(fb, pw, ph, 60, 60, nz_center);
  sample_pixel(fb, pw, ph, 130, 60, eo_ring);
  sample_pixel(fb, pw, ph, 160, 60, eo_center);
  CHECK(color_near(nz_ring, 230, 26, 26, 3), "NonZero ring filled red");
  CHECK(color_near(nz_center, 230, 26, 26, 3), "NonZero center filled solid red");
  CHECK(color_near(eo_ring, 26, 179, 51, 3), "EvenOdd ring filled green");
  CHECK(color_near(eo_center, 255, 255, 255, 0), "EvenOdd center is pure white hole");

  /* Quad + Cubic Bezier lens interior vs exterior corners */
  uint8_t bz_in[4], bz_out[4];
  sample_pixel(fb, pw, ph, 300, 60, bz_in);
  sample_pixel(fb, pw, ph, 235, 25, bz_out);
  CHECK(color_near(bz_in, 26, 51, 230, 3), "Quad/Cubic Bezier interior filled blue");
  CHECK(color_near(bz_out, 255, 255, 255, 0), "Quad/Cubic Bezier exterior untouched white");

  /* PushClipPath (EvenOdd diamond with center hole) */
  uint8_t cl_in[4], cl_hole[4], cl_out_tl[4], cl_out_br[4];
  sample_pixel(fb, pw, ph, 60, 185, cl_in);
  sample_pixel(fb, pw, ph, 100, 185, cl_hole);
  sample_pixel(fb, pw, ph, 35, 135, cl_out_tl);
  sample_pixel(fb, pw, ph, 165, 235, cl_out_br);
  CHECK(color_near(cl_in, 255, 128, 0, 3), "PushClipPath interior painted orange");
  CHECK(color_near(cl_hole, 255, 255, 255, 0), "PushClipPath EvenOdd center hole zero pollution");
  CHECK(color_near(cl_out_tl, 255, 255, 255, 0), "PushClipPath exterior top-left zero pollution");
  CHECK(color_near(cl_out_br, 255, 255, 255, 0), "PushClipPath exterior bottom-right zero pollution");

  /* Empty PushClipPath clipped out 100% of enclosed rect */
  CHECK_EQ_I32(count_non_bg_pixels(fb, pw, ph, 220, 130, 380, 240, 255, 255, 255), 0,
               "empty PushClipPath leaves 0 non-white pixels");

  free(fb);
  prism_session_diagnostics_t diag;
  prism_macos_host_stats_t st;
  CHECK_EQ_I32((int32_t)prism_macos_host_destroy(host, &diag, &st), 0, "path host clean");
  printf("  [ok] m02_vector_path_and_clip (%s, nz_ctr=(%u,%u,%u) eo_ctr=(%u,%u,%u) clip_out=(%u,%u,%u))\n",
         label, nz_center[0], nz_center[1], nz_center[2],
         eo_center[0], eo_center[1], eo_center[2],
         cl_out_tl[0], cl_out_tl[1], cl_out_tl[2]);
}

/* ---- Test 38-41: BoxShadow Outer (zero semi-transparent black artifact) + Inset @ 1x & Retina 2x (Retires R-04) ---- */

static void test_m02_box_shadow_outer_and_inset_1x_and_2x(
    prism_macos_backend_t backend,
    double scale_factor,
    const char *label) {
  g_tests_run += 1;

  prism_macos_host_config_t cfg = prism_macos_host_default_config(PRISM_APP_KIND_COUNTER);
  cfg.logical_width = 440.0;
  cfg.logical_height = 220.0;
  cfg.scale_factor = scale_factor;
  cfg.requested_backend = backend;

  prism_macos_host_t *host = prism_macos_host_create(&cfg);
  CHECK(host != NULL, "shadow host created");

  /* Frame A: Outer blurred shadow (spread=4, offset=(8,10), blur=8) + semi-transparent blue box (a=0.5),
   *          plus Inset blurred shadow (offset=(6,8), blur=8, spread=2) on right box. */
  mac_wire_buf_t df;
  mw_begin_df(&df, 440.0, 220.0);
  int32_t ops = 0;

  /* Op 1: Outer BoxShadow on (60, 50, 120, 80, r=10) */
  {
    size_t s = df.len;
    mw_i32(&df, PRISM_LOCUS_OP_DRAW_BOX_SHADOW);
    mw_i32(&df, 0);
    mw_rrect(&df, 60.0, 50.0, 120.0, 80.0, 10.0);
    mw_f64(&df, 8.0);  /* offset.x */
    mw_f64(&df, 10.0); /* offset.y */
    mw_f64(&df, 8.0);  /* blur_radius */
    mw_f64(&df, 4.0);  /* spread_radius */
    mw_color(&df, 0.0, 0.0, 0.0, 0.85);
    mw_i32(&df, 0);    /* inset = 0 */
    mw_i32(&df, 0);    /* pad */
    mw_patch_i32(&df, s + 4, (int32_t)(df.len - s));
    ops += 1;
  }

  /* Op 2: Semi-transparent blue RoundedRectFill on top of outer shadow (rgba = 0,0,1,0.5) */
  {
    size_t s = df.len;
    mw_i32(&df, PRISM_LOCUS_OP_DRAW_ROUNDED_RECT_FILL);
    mw_i32(&df, 0);
    mw_rrect(&df, 60.0, 50.0, 120.0, 80.0, 10.0);
    mw_paint_solid(&df, 0.0, 0.0, 1.0, 0.5);
    mw_patch_i32(&df, s + 4, (int32_t)(df.len - s));
    ops += 1;
  }

  /* Op 3: Inset BoxShadow on (250, 50, 130, 90, r=10) */
  {
    size_t s = df.len;
    mw_i32(&df, PRISM_LOCUS_OP_DRAW_BOX_SHADOW);
    mw_i32(&df, 0);
    mw_rrect(&df, 250.0, 50.0, 130.0, 90.0, 10.0);
    mw_f64(&df, 6.0);  /* offset.x */
    mw_f64(&df, 8.0);  /* offset.y */
    mw_f64(&df, 8.0);  /* blur_radius */
    mw_f64(&df, 2.0);  /* spread_radius */
    mw_color(&df, 0.0, 0.0, 0.0, 0.85);
    mw_i32(&df, 1);    /* inset = 1 */
    mw_i32(&df, 0);    /* pad */
    mw_patch_i32(&df, s + 4, (int32_t)(df.len - s));
    ops += 1;
  }

  CHECK_EQ_I32(mw_rasterize_df(host, &df, ops), PRISM_OK, "shadow rasterize ok");

  int32_t pw = 0, ph = 0;
  prism_macos_host_get_physical_size(host, &pw, &ph);
  size_t fb_bytes = (size_t)pw * (size_t)ph * 4U;
  uint8_t *fb = (uint8_t *)malloc(fb_bytes);
  CHECK(fb != NULL, "alloc shadow fb");
  CHECK_EQ_I32(prism_macos_host_read_pixels(host, fb, fb_bytes), PRISM_OK, "read shadow fb");

  int32_t sc = (int32_t)llround(scale_factor);
  /* 1. R-04 core invariant: semi-transparent box interior MUST have ZERO black solid artifact!
   *    Pure 50% blue (0,0,1,0.5) over white (255,255,255) == (128, 128, 255). */
  uint8_t box_c[4], box_tl[4], box_br[4];
  sample_pixel(fb, pw, ph, 120 * sc, 90 * sc, box_c);
  sample_pixel(fb, pw, ph, 80 * sc, 70 * sc, box_tl);
  sample_pixel(fb, pw, ph, 160 * sc, 115 * sc, box_br);
  CHECK(color_near(box_c, 128, 128, 255, 3), "semi-transparent box center has ZERO black shadow artifact");
  CHECK(color_near(box_tl, 128, 128, 255, 3), "semi-transparent box top-left has ZERO black shadow artifact");
  CHECK(color_near(box_br, 128, 128, 255, 3), "semi-transparent box bottom-right has ZERO black shadow artifact");

  /* 2. Outer shadow along +Y bottom side (x=120, y=132..165): peak dark near box + smooth Gaussian falloff */
  uint8_t sh_near[4], sh_mid[4], sh_far[4];
  sample_pixel(fb, pw, ph, 120 * sc, 134 * sc, sh_near);
  sample_pixel(fb, pw, ph, 120 * sc, 145 * sc, sh_mid);
  sample_pixel(fb, pw, ph, 120 * sc, 185 * sc, sh_far);
  CHECK(sh_near[0] < 160 && sh_near[1] < 160 && sh_near[2] < 160,
        "outer shadow peak near bottom edge is visibly dark");
  /* Smooth attenuation: find intermediate semi-transparent blurred pixels along y=131..165 */
  int32_t smooth_steps = 0;
  for (int32_t ly = 131; ly <= 165; ly++) {
    uint8_t p[4];
    sample_pixel(fb, pw, ph, 120 * sc, ly * sc, p);
    if (p[0] > (uint8_t)(sh_near[0] + 15) && p[0] < 245) {
      smooth_steps += 1;
    }
  }
  CHECK(smooth_steps >= 3, "outer shadow exhibits smooth Gaussian blur attenuation");
  CHECK(sh_mid[0] > sh_near[0], "outer shadow lightens smoothly with distance");
  CHECK(color_near(sh_far, 255, 255, 255, 1), "far outside outer shadow stays pure white");

  /* Also check right edge (+offset.x = +8, spread = 4 -> dark near x=184, lightens outward) */
  uint8_t sh_r_near[4], sh_r_far[4];
  sample_pixel(fb, pw, ph, 184 * sc, 95 * sc, sh_r_near);
  sample_pixel(fb, pw, ph, 225 * sc, 95 * sc, sh_r_far);
  CHECK(sh_r_near[0] < 180, "outer shadow casts to the right (+offset.x)");
  CHECK(color_near(sh_r_far, 255, 255, 255, 1), "space between outer & inset boxes stays clean white");

  /* 3. Inset shadow on (250, 50, 130, 90): ZERO non-white pixels outside box, darkened inside top-left */
  CHECK_EQ_I32(count_non_bg_pixels(fb, pw, ph, 240 * sc, 35 * sc, 395 * sc, 48 * sc, 255, 255, 255), 0,
               "inset shadow 0 exterior pollution above box");
  CHECK_EQ_I32(count_non_bg_pixels(fb, pw, ph, 240 * sc, 142 * sc, 395 * sc, 160 * sc, 255, 255, 255), 0,
               "inset shadow 0 exterior pollution below box");
  CHECK_EQ_I32(count_non_bg_pixels(fb, pw, ph, 232 * sc, 45 * sc, 248 * sc, 145 * sc, 255, 255, 255), 0,
               "inset shadow 0 exterior pollution left of box");
  CHECK_EQ_I32(count_non_bg_pixels(fb, pw, ph, 382 * sc, 45 * sc, 405 * sc, 145 * sc, 255, 255, 255), 0,
               "inset shadow 0 exterior pollution right of box");

  uint8_t in_top[4], in_left[4], in_center[4];
  sample_pixel(fb, pw, ph, 315 * sc, 54 * sc, in_top);
  sample_pixel(fb, pw, ph, 254 * sc, 95 * sc, in_left);
  sample_pixel(fb, pw, ph, 325 * sc, 108 * sc, in_center);
  CHECK(in_top[0] < 170, "inset shadow visibly darkens inside top edge");
  CHECK(in_left[0] < 185, "inset shadow visibly darkens inside left edge");
  CHECK(in_center[0] > 235, "inset shadow fades cleanly toward interior center");
  int32_t inset_smooth = 0;
  for (int32_t ly = 51; ly <= 85; ly++) {
    uint8_t p[4];
    sample_pixel(fb, pw, ph, 315 * sc, ly * sc, p);
    if (p[0] > (uint8_t)(in_top[0] + 15) && p[0] < 245) {
      inset_smooth += 1;
    }
  }
  CHECK(inset_smooth >= 3, "inset shadow exhibits smooth Gaussian blur attenuation");

  /* 4. Prove spread_radius expands outer shadow footprint: spread=0 vs spread=8 with blur=0 */
  mac_wire_buf_t df_s0, df_s8;
  mw_begin_df(&df_s0, 440.0, 220.0);
  {
    size_t s = df_s0.len;
    mw_i32(&df_s0, PRISM_LOCUS_OP_DRAW_BOX_SHADOW);
    mw_i32(&df_s0, 0);
    mw_rrect(&df_s0, 60.0, 50.0, 100.0, 60.0, 0.0);
    mw_f64(&df_s0, 0.0); mw_f64(&df_s0, 0.0);
    mw_f64(&df_s0, 0.0); mw_f64(&df_s0, 0.0); /* spread = 0 */
    mw_color(&df_s0, 0.0, 0.0, 0.0, 1.0);
    mw_i32(&df_s0, 0); mw_i32(&df_s0, 0);
    mw_patch_i32(&df_s0, s + 4, (int32_t)(df_s0.len - s));
  }
  CHECK_EQ_I32(mw_rasterize_df(host, &df_s0, 1), PRISM_OK, "spread=0 rasterize ok");
  CHECK_EQ_I32(prism_macos_host_read_pixels(host, fb, fb_bytes), PRISM_OK, "read spread=0");
  uint8_t sp0_px[4];
  sample_pixel(fb, pw, ph, 165 * sc, 80 * sc, sp0_px);
  CHECK(color_near(sp0_px, 255, 255, 255, 0), "spread=0 does not reach +5px outside box");

  mw_begin_df(&df_s8, 440.0, 220.0);
  {
    size_t s = df_s8.len;
    mw_i32(&df_s8, PRISM_LOCUS_OP_DRAW_BOX_SHADOW);
    mw_i32(&df_s8, 0);
    mw_rrect(&df_s8, 60.0, 50.0, 100.0, 60.0, 0.0);
    mw_f64(&df_s8, 0.0); mw_f64(&df_s8, 0.0);
    mw_f64(&df_s8, 0.0); mw_f64(&df_s8, 8.0); /* spread = 8 */
    mw_color(&df_s8, 0.0, 0.0, 0.0, 1.0);
    mw_i32(&df_s8, 0); mw_i32(&df_s8, 0);
    mw_patch_i32(&df_s8, s + 4, (int32_t)(df_s8.len - s));
  }
  CHECK_EQ_I32(mw_rasterize_df(host, &df_s8, 1), PRISM_OK, "spread=8 rasterize ok");
  CHECK_EQ_I32(prism_macos_host_read_pixels(host, fb, fb_bytes), PRISM_OK, "read spread=8");
  uint8_t sp8_px[4], sp8_in[4];
  sample_pixel(fb, pw, ph, 165 * sc, 80 * sc, sp8_px);
  sample_pixel(fb, pw, ph, 110 * sc, 80 * sc, sp8_in);
  CHECK(color_near(sp8_px, 0, 0, 0, 2), "spread=8 reaches +5px outside box");
  CHECK(color_near(sp8_in, 255, 255, 255, 0), "spread=8 leaves box interior 100% excluded");

  /* 5. Negative spread collapsing shadow rect completely must draw 0 pixels cleanly */
  mac_wire_buf_t df_neg;
  mw_begin_df(&df_neg, 440.0, 220.0);
  {
    size_t s = df_neg.len;
    mw_i32(&df_neg, PRISM_LOCUS_OP_DRAW_BOX_SHADOW);
    mw_i32(&df_neg, 0);
    mw_rrect(&df_neg, 60.0, 50.0, 60.0, 60.0, 4.0);
    mw_f64(&df_neg, 4.0); mw_f64(&df_neg, 4.0);
    mw_f64(&df_neg, 6.0); mw_f64(&df_neg, -40.0); /* collapses width/height <= 0 */
    mw_color(&df_neg, 0.0, 0.0, 0.0, 1.0);
    mw_i32(&df_neg, 0); mw_i32(&df_neg, 0);
    mw_patch_i32(&df_neg, s + 4, (int32_t)(df_neg.len - s));
  }
  CHECK_EQ_I32(mw_rasterize_df(host, &df_neg, 1), PRISM_OK, "collapsed negative spread ok");
  CHECK_EQ_I32(prism_macos_host_read_pixels(host, fb, fb_bytes), PRISM_OK, "read negative spread");
  CHECK_EQ_I32(count_non_bg_pixels(fb, pw, ph, 0, 0, pw, ph, 255, 255, 255), 0,
               "collapsed negative spread produces 0 non-white pixels");

  free(fb);
  prism_session_diagnostics_t diag;
  prism_macos_host_stats_t st;
  CHECK_EQ_I32((int32_t)prism_macos_host_destroy(host, &diag, &st), 0, "shadow host clean");
  printf("  [ok] m02_box_shadow (%s, box_in=(%u,%u,%u) sh_near=%u sh_mid=%u smooth=%d in_top=%u in_ctr=%u)\n",
         label, box_c[0], box_c[1], box_c[2], sh_near[0], sh_mid[0], smooth_steps, in_top[0], in_center[0]);
}

/* ---- Test 42-43: StrokeAlignment (Center / Inside / Outside) on Rect, RoundedRect & Path ---- */

static void test_m02_stroke_alignment_center_inside_outside(
    prism_macos_backend_t backend,
    const char *label) {
  g_tests_run += 1;

  prism_macos_host_config_t cfg = prism_macos_host_default_config(PRISM_APP_KIND_COUNTER);
  cfg.logical_width = 420.0;
  cfg.logical_height = 280.0;
  cfg.scale_factor = 1.0;
  cfg.requested_backend = backend;

  prism_macos_host_t *host = prism_macos_host_create(&cfg);
  CHECK(host != NULL, "stroke align host created");

  mac_wire_buf_t df;
  mw_begin_df(&df, 420.0, 280.0);
  int32_t ops = 0;

  /* Row 1: DrawRectStroke (sw=10) for Center (30..90), Inside (140..200), Outside (250..310) at y=20..80 */
  const int32_t aligns[3] = {
      PRISM_STROKE_ALIGN_CENTER,
      PRISM_STROKE_ALIGN_INSIDE,
      PRISM_STROKE_ALIGN_OUTSIDE,
  };
  const double xs[3] = {30.0, 140.0, 250.0};
  for (int i = 0; i < 3; i++) {
    size_t s = df.len;
    mw_i32(&df, PRISM_LOCUS_OP_DRAW_RECT_STROKE);
    mw_i32(&df, 0);
    mw_rect(&df, xs[i], 20.0, 60.0, 60.0);
    mw_stroke_hdr(&df, 10.0, 4.0, PRISM_STROKE_CAP_BUTT, PRISM_STROKE_JOIN_MITER, aligns[i]);
    mw_paint_solid(&df, 0.85, 0.1, 0.1, 1.0);
    mw_patch_i32(&df, s + 4, (int32_t)(df.len - s));
    ops += 1;
  }

  /* Row 2: DrawRoundedRectStroke (r=10, sw=10) for Center, Inside, Outside at y=110..170;
   *        plus oversized Inside stroke (sw=40 on 50x50 at x=340..390) verifying zero exterior bleed. */
  for (int i = 0; i < 3; i++) {
    size_t s = df.len;
    mw_i32(&df, PRISM_LOCUS_OP_DRAW_ROUNDED_RECT_STROKE);
    mw_i32(&df, 0);
    mw_rrect(&df, xs[i], 110.0, 60.0, 60.0, 10.0);
    mw_stroke_hdr(&df, 10.0, 4.0, PRISM_STROKE_CAP_BUTT, PRISM_STROKE_JOIN_MITER, aligns[i]);
    mw_paint_solid(&df, 0.1, 0.2, 0.85, 1.0);
    mw_patch_i32(&df, s + 4, (int32_t)(df.len - s));
    ops += 1;
  }
  {
    size_t s = df.len;
    mw_i32(&df, PRISM_LOCUS_OP_DRAW_ROUNDED_RECT_STROKE);
    mw_i32(&df, 0);
    mw_rrect(&df, 345.0, 115.0, 50.0, 50.0, 8.0);
    mw_stroke_hdr(&df, 40.0, 4.0, PRISM_STROKE_CAP_BUTT, PRISM_STROKE_JOIN_MITER, PRISM_STROKE_ALIGN_INSIDE);
    mw_paint_solid(&df, 0.1, 0.6, 0.1, 1.0);
    mw_patch_i32(&df, s + 4, (int32_t)(df.len - s));
    ops += 1;
  }

  /* Row 3: DrawPathStroke closed square (sw=10) for Inside (140..200) and Outside (250..310) at y=200..260,
   *        plus open horizontal line (30..90 at y=230, sw=10) with Inside alignment falling back to Center. */
  for (int i = 1; i < 3; i++) {
    size_t s = df.len;
    mw_i32(&df, PRISM_LOCUS_OP_DRAW_PATH_STROKE);
    mw_i32(&df, 0);
    mw_i32(&df, PRISM_FILL_RULE_NON_ZERO);
    mw_i32(&df, 5);
    mw_path_move(&df, xs[i], 200.0);
    mw_path_line(&df, xs[i] + 60.0, 200.0);
    mw_path_line(&df, xs[i] + 60.0, 260.0);
    mw_path_line(&df, xs[i], 260.0);
    mw_path_close(&df);
    mw_stroke_hdr(&df, 10.0, 4.0, PRISM_STROKE_CAP_BUTT, PRISM_STROKE_JOIN_MITER, aligns[i]);
    mw_paint_solid(&df, 0.6, 0.1, 0.7, 1.0);
    mw_patch_i32(&df, s + 4, (int32_t)(df.len - s));
    ops += 1;
  }
  {
    size_t s = df.len;
    mw_i32(&df, PRISM_LOCUS_OP_DRAW_PATH_STROKE);
    mw_i32(&df, 0);
    mw_i32(&df, PRISM_FILL_RULE_NON_ZERO);
    mw_i32(&df, 2);
    mw_path_move(&df, 30.0, 230.0);
    mw_path_line(&df, 90.0, 230.0);
    mw_stroke_hdr(&df, 10.0, 4.0, PRISM_STROKE_CAP_BUTT, PRISM_STROKE_JOIN_MITER, PRISM_STROKE_ALIGN_INSIDE);
    mw_paint_solid(&df, 0.6, 0.1, 0.7, 1.0);
    mw_patch_i32(&df, s + 4, (int32_t)(df.len - s));
    ops += 1;
  }

  CHECK_EQ_I32(mw_rasterize_df(host, &df, ops), PRISM_OK, "stroke align rasterize ok");

  int32_t pw = 0, ph = 0;
  prism_macos_host_get_physical_size(host, &pw, &ph);
  size_t fb_bytes = (size_t)pw * (size_t)ph * 4U;
  uint8_t *fb = (uint8_t *)malloc(fb_bytes);
  CHECK(fb != NULL, "alloc stroke fb");
  CHECK_EQ_I32(prism_macos_host_read_pixels(host, fb, fb_bytes), PRISM_OK, "read stroke fb");

  uint8_t px[4];
  /* Row 1 RectStroke: Center straddles x=30 (x=27 out AND x=33 in painted); Inside x=138 white, x=145 painted; Outside x=245 painted, x=253 white */
  sample_pixel(fb, pw, ph, 27, 50, px); CHECK(color_near(px, 217, 26, 26, 3), "Rect Center paints 3px outside");
  sample_pixel(fb, pw, ph, 33, 50, px); CHECK(color_near(px, 217, 26, 26, 3), "Rect Center paints 3px inside");
  sample_pixel(fb, pw, ph, 138, 50, px); CHECK(color_near(px, 255, 255, 255, 0), "Rect Inside zero exterior bleed");
  sample_pixel(fb, pw, ph, 145, 50, px); CHECK(color_near(px, 217, 26, 26, 3), "Rect Inside paints 5px inside");
  sample_pixel(fb, pw, ph, 170, 50, px); CHECK(color_near(px, 255, 255, 255, 0), "Rect Inside center white");
  sample_pixel(fb, pw, ph, 245, 50, px); CHECK(color_near(px, 217, 26, 26, 3), "Rect Outside paints 5px outside");
  sample_pixel(fb, pw, ph, 253, 50, px); CHECK(color_near(px, 255, 255, 255, 0), "Rect Outside zero interior bleed");

  /* Row 2 RoundedRectStroke */
  sample_pixel(fb, pw, ph, 27, 140, px); CHECK(color_near(px, 26, 51, 217, 3), "RRect Center paints outside");
  sample_pixel(fb, pw, ph, 33, 140, px); CHECK(color_near(px, 26, 51, 217, 3), "RRect Center paints inside");
  sample_pixel(fb, pw, ph, 138, 140, px); CHECK(color_near(px, 255, 255, 255, 0), "RRect Inside zero exterior bleed");
  sample_pixel(fb, pw, ph, 145, 140, px); CHECK(color_near(px, 26, 51, 217, 3), "RRect Inside paints inside");
  sample_pixel(fb, pw, ph, 245, 140, px); CHECK(color_near(px, 26, 51, 217, 3), "RRect Outside paints outside");
  sample_pixel(fb, pw, ph, 253, 140, px); CHECK(color_near(px, 255, 255, 255, 0), "RRect Outside zero interior bleed");
  /* Oversized Inside stroke fills center and never leaks outside x=343 or x=397 */
  sample_pixel(fb, pw, ph, 370, 140, px); CHECK(color_near(px, 26, 153, 26, 3), "Oversized Inside fills center");
  sample_pixel(fb, pw, ph, 343, 140, px); CHECK(color_near(px, 255, 255, 255, 0), "Oversized Inside zero left leak");
  sample_pixel(fb, pw, ph, 397, 140, px); CHECK(color_near(px, 255, 255, 255, 0), "Oversized Inside zero right leak");

  /* Row 3 PathStroke closed square + open path Inside->Center fallback */
  sample_pixel(fb, pw, ph, 138, 230, px); CHECK(color_near(px, 255, 255, 255, 0), "Path Inside zero exterior bleed");
  sample_pixel(fb, pw, ph, 145, 230, px); CHECK(color_near(px, 153, 26, 179, 3), "Path Inside paints inside");
  sample_pixel(fb, pw, ph, 245, 230, px); CHECK(color_near(px, 153, 26, 179, 3), "Path Outside paints outside");
  sample_pixel(fb, pw, ph, 253, 230, px); CHECK(color_near(px, 255, 255, 255, 0), "Path Outside zero interior bleed");
  sample_pixel(fb, pw, ph, 60, 227, px); CHECK(color_near(px, 153, 26, 179, 3), "Open path Inside falls back to Center (above)");
  sample_pixel(fb, pw, ph, 60, 233, px); CHECK(color_near(px, 153, 26, 179, 3), "Open path Inside falls back to Center (below)");

  free(fb);
  prism_session_diagnostics_t diag;
  prism_macos_host_stats_t st;
  CHECK_EQ_I32((int32_t)prism_macos_host_destroy(host, &diag, &st), 0, "stroke align host clean");
  printf("  [ok] m02_stroke_alignment (%s, Center/Inside/Outside Rect+RRect+Path verified)\n", label);
}

/* ---- Test 44-45: DrawImage (Orientation, ImageFit, source_rect, CornerRadii & Pool Lifecycle) ---- */

static void test_m02_draw_image_fits_crop_radii_and_pool_lifecycle(
    prism_macos_backend_t backend,
    const char *label) {
  g_tests_run += 1;

  prism_macos_host_config_t cfg = prism_macos_host_default_config(PRISM_APP_KIND_COUNTER);
  cfg.logical_width = 440.0;
  cfg.logical_height = 240.0;
  cfg.scale_factor = 1.0;
  cfg.requested_backend = backend;

  prism_macos_host_t *host = prism_macos_host_create(&cfg);
  CHECK(host != NULL, "image host created");

  /* 8x8 RGBA8 asymmetric 4-quadrant test image:
   * Top-Left (x<4, y<4): Red (255,0,0,255)
   * Top-Right (x>=4, y<4): Green (0,255,0,255)
   * Bottom-Left (x<4, y>=4): Blue (0,0,255,255)
   * Bottom-Right (x>=4, y>=4): Yellow (255,255,0,255)
   */
  uint8_t img_rgba[8 * 8 * 4];
  for (int y = 0; y < 8; y++) {
    for (int x = 0; x < 8; x++) {
      uint8_t *p = img_rgba + (size_t)(y * 8 + x) * 4U;
      if (y < 4 && x < 4) { p[0] = 255; p[1] = 0; p[2] = 0; p[3] = 255; }
      else if (y < 4 && x >= 4) { p[0] = 0; p[1] = 255; p[2] = 0; p[3] = 255; }
      else if (y >= 4 && x < 4) { p[0] = 0; p[1] = 0; p[2] = 255; p[3] = 255; }
      else { p[0] = 255; p[1] = 255; p[2] = 0; p[3] = 255; }
    }
  }
  int32_t img_id = 0;
  CHECK_EQ_I32(
      prism_macos_host_register_image_rgba8(host, 8, 8, img_rgba, 0, &img_id),
      PRISM_OK,
      "register 8x8 RGBA8 image");
  CHECK(img_id >= PRISM_IMAGE_ID_MIN, "valid positive ImageId");
  CHECK_EQ_I32((int32_t)prism_macos_host_image_live_count(host), 1, "image_live == 1");

  mac_wire_buf_t df;
  mw_begin_df(&df, 440.0, 240.0);
  int32_t ops = 0;

  /* Op 1: Fill (20..100, 20..100) -> verifies upright 4-quadrant orientation */
  {
    size_t s = df.len;
    mw_i32(&df, PRISM_LOCUS_OP_DRAW_IMAGE);
    mw_i32(&df, 0);
    mw_i32(&df, img_id);
    mw_i32(&df, PRISM_IMAGE_FIT_FILL);
    mw_i32(&df, 0); /* has_source_rect = 0 */
    mw_i32(&df, 0);
    mw_rect(&df, 20.0, 20.0, 80.0, 80.0);
    mw_rect(&df, 0.0, 0.0, 0.0, 0.0);
    mw_radii(&df, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0);
    mw_patch_i32(&df, s + 4, (int32_t)(df.len - s));
    ops += 1;
  }

  /* Op 2: source_rect crop (4, 0, 4, 4) -> pure Green top-right quadrant into (120..200, 20..100) */
  {
    size_t s = df.len;
    mw_i32(&df, PRISM_LOCUS_OP_DRAW_IMAGE);
    mw_i32(&df, 0);
    mw_i32(&df, img_id);
    mw_i32(&df, PRISM_IMAGE_FIT_FILL);
    mw_i32(&df, 1); /* has_source_rect = 1 */
    mw_i32(&df, 0);
    mw_rect(&df, 120.0, 20.0, 80.0, 80.0);
    mw_rect(&df, 4.0, 0.0, 4.0, 4.0);
    mw_radii(&df, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0);
    mw_patch_i32(&df, s + 4, (int32_t)(df.len - s));
    ops += 1;
  }

  /* Op 3: Contain in wide box (220..380, 20..80 -> 160x60) -> square 60x60 centered at x=270..330, white letterbox bars on sides */
  {
    size_t s = df.len;
    mw_i32(&df, PRISM_LOCUS_OP_DRAW_IMAGE);
    mw_i32(&df, 0);
    mw_i32(&df, img_id);
    mw_i32(&df, PRISM_IMAGE_FIT_CONTAIN);
    mw_i32(&df, 0);
    mw_i32(&df, 0);
    mw_rect(&df, 220.0, 20.0, 160.0, 60.0);
    mw_rect(&df, 0.0, 0.0, 0.0, 0.0);
    mw_radii(&df, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0);
    mw_patch_i32(&df, s + 4, (int32_t)(df.len - s));
    ops += 1;
  }

  /* Op 4: Rounded corners (r=24) on (20..100, 120..200) -> corner (22, 122) stays white, interior painted */
  {
    size_t s = df.len;
    mw_i32(&df, PRISM_LOCUS_OP_DRAW_IMAGE);
    mw_i32(&df, 0);
    mw_i32(&df, img_id);
    mw_i32(&df, PRISM_IMAGE_FIT_COVER);
    mw_i32(&df, 0);
    mw_i32(&df, 0);
    mw_rect(&df, 20.0, 120.0, 80.0, 80.0);
    mw_rect(&df, 0.0, 0.0, 0.0, 0.0);
    mw_radii(&df, 24.0, 24.0, 24.0, 24.0, 24.0, 24.0, 24.0, 24.0);
    mw_patch_i32(&df, s + 4, (int32_t)(df.len - s));
    ops += 1;
  }

  /* Op 5: ScaleDown/None in (140..220, 120..200 -> 80x80) -> native 8x8 centered at (176..184, 156..164), margins white */
  {
    size_t s = df.len;
    mw_i32(&df, PRISM_LOCUS_OP_DRAW_IMAGE);
    mw_i32(&df, 0);
    mw_i32(&df, img_id);
    mw_i32(&df, PRISM_IMAGE_FIT_SCALE_DOWN);
    mw_i32(&df, 0);
    mw_i32(&df, 0);
    mw_rect(&df, 140.0, 120.0, 80.0, 80.0);
    mw_rect(&df, 0.0, 0.0, 0.0, 0.0);
    mw_radii(&df, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0);
    mw_patch_i32(&df, s + 4, (int32_t)(df.len - s));
    ops += 1;
  }

  /* Op 6: Unregistered ImageId (99999) in (260..340, 120..200) -> safe skip, 0 pixel pollution */
  {
    size_t s = df.len;
    mw_i32(&df, PRISM_LOCUS_OP_DRAW_IMAGE);
    mw_i32(&df, 0);
    mw_i32(&df, 99999);
    mw_i32(&df, PRISM_IMAGE_FIT_FILL);
    mw_i32(&df, 0);
    mw_i32(&df, 0);
    mw_rect(&df, 260.0, 120.0, 80.0, 80.0);
    mw_rect(&df, 0.0, 0.0, 0.0, 0.0);
    mw_radii(&df, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0);
    mw_patch_i32(&df, s + 4, (int32_t)(df.len - s));
    ops += 1;
  }

  CHECK_EQ_I32(mw_rasterize_df(host, &df, ops), PRISM_OK, "draw image rasterize ok");

  int32_t pw = 0, ph = 0;
  prism_macos_host_get_physical_size(host, &pw, &ph);
  size_t fb_bytes = (size_t)pw * (size_t)ph * 4U;
  uint8_t *fb = (uint8_t *)malloc(fb_bytes);
  CHECK(fb != NULL, "alloc image fb");
  CHECK_EQ_I32(prism_macos_host_read_pixels(host, fb, fb_bytes), PRISM_OK, "read image fb");

  uint8_t q_tl[4], q_tr[4], q_bl[4], q_br[4];
  sample_pixel(fb, pw, ph, 35, 35, q_tl);
  sample_pixel(fb, pw, ph, 85, 35, q_tr);
  sample_pixel(fb, pw, ph, 35, 85, q_bl);
  sample_pixel(fb, pw, ph, 85, 85, q_br);
  CHECK(color_near(q_tl, 255, 0, 0, 3), "DrawImage upright TL red");
  CHECK(color_near(q_tr, 0, 255, 0, 3), "DrawImage upright TR green");
  CHECK(color_near(q_bl, 0, 0, 255, 3), "DrawImage upright BL blue");
  CHECK(color_near(q_br, 255, 255, 0, 3), "DrawImage upright BR yellow");

  /* Source rect crop -> entire (120..200, 20..100) is pure Green */
  uint8_t crop_px[4];
  sample_pixel(fb, pw, ph, 140, 40, crop_px);
  CHECK(color_near(crop_px, 0, 255, 0, 3), "source_rect crop top-left is green");
  sample_pixel(fb, pw, ph, 180, 80, crop_px);
  CHECK(color_near(crop_px, 0, 255, 0, 3), "source_rect crop bottom-right is green");

  /* Contain -> letterbox bars on left/right pure white, center painted */
  uint8_t c_bar[4], c_mid[4];
  sample_pixel(fb, pw, ph, 235, 50, c_bar);
  CHECK(color_near(c_bar, 255, 255, 255, 0), "Contain left letterbox bar is white");
  sample_pixel(fb, pw, ph, 365, 50, c_bar);
  CHECK(color_near(c_bar, 255, 255, 255, 0), "Contain right letterbox bar is white");
  sample_pixel(fb, pw, ph, 285, 35, c_mid);
  CHECK(color_near(c_mid, 255, 0, 0, 3), "Contain centered TL quadrant is red");

  /* Rounded corners clip */
  uint8_t r_corner[4], r_in[4];
  sample_pixel(fb, pw, ph, 22, 122, r_corner);
  sample_pixel(fb, pw, ph, 45, 145, r_in);
  CHECK(color_near(r_corner, 255, 255, 255, 0), "DrawImage CornerRadii clips sharp corner to white");
  CHECK(color_near(r_in, 255, 0, 0, 3), "DrawImage CornerRadii interior drawn");

  /* ScaleDown -> margins white, center 8x8 painted */
  uint8_t sd_out[4], sd_in[4];
  sample_pixel(fb, pw, ph, 150, 130, sd_out);
  sample_pixel(fb, pw, ph, 178, 158, sd_in);
  CHECK(color_near(sd_out, 255, 255, 255, 0), "ScaleDown outer margin white");
  CHECK(color_near(sd_in, 255, 0, 0, 3), "ScaleDown native centered pixel red");

  /* Unregistered ImageId -> 0 pixel pollution */
  CHECK_EQ_I32(count_non_bg_pixels(fb, pw, ph, 260, 120, 340, 200, 255, 255, 255), 0,
               "unregistered ImageId skipped with 0 pixel pollution");

  /* Verify cached CGImageRef created once and released on explicit release + auto-teardown on destroy */
  prism_macos_host_stats_t mid_st = prism_macos_host_get_stats(host);
  CHECK_EQ_I32(mid_st.image_cg_alloc_count, 1, "CGImageRef lazily cached once across 5 draws");
  CHECK_EQ_I32(mid_st.image_draw_calls, 5, "5 valid image draws counted");
  CHECK_EQ_I32(prism_macos_host_release_image(host, img_id), PRISM_OK, "explicit image release ok");
  CHECK_EQ_I32((int32_t)prism_macos_host_image_live_count(host), 0, "image_live == 0 after release");
  CHECK_EQ_I32(prism_macos_host_global_cg_image_live_count(), 0, "global CGImageRef live == 0 after release");

  /* Register second image and test non-square Cover overflow clipping + destroy teardown to 0 */
  CHECK_EQ_I32(
      prism_macos_host_register_image_rgba8_with_id(host, 77, 8, 8, img_rgba, 0),
      PRISM_OK,
      "register explicit id 77");
  mac_wire_buf_t df2;
  mw_begin_df(&df2, 440.0, 240.0);
  {
    size_t s = df2.len;
    mw_i32(&df2, PRISM_LOCUS_OP_DRAW_IMAGE);
    mw_i32(&df2, 0);
    mw_i32(&df2, 77);
    mw_i32(&df2, PRISM_IMAGE_FIT_COVER);
    mw_i32(&df2, 0);
    mw_i32(&df2, 0);
    mw_rect(&df2, 60.0, 20.0, 40.0, 80.0); /* square 8x8 -> scaled 80x80 overflows x=40..120; must clip to 60..100 */
    mw_rect(&df2, 0.0, 0.0, 0.0, 0.0);
    mw_radii(&df2, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0);
    mw_patch_i32(&df2, s + 4, (int32_t)(df2.len - s));
  }
  CHECK_EQ_I32(mw_rasterize_df(host, &df2, 1), PRISM_OK, "draw Cover overflow clip id 77 ok");
  CHECK_EQ_I32(prism_macos_host_read_pixels(host, fb, fb_bytes), PRISM_OK, "read Cover clip fb");
  CHECK_EQ_I32(count_non_bg_pixels(fb, pw, ph, 30, 15, 59, 105, 255, 255, 255), 0,
               "Cover fit clips overflow cleanly on left exterior");
  CHECK_EQ_I32(count_non_bg_pixels(fb, pw, ph, 101, 15, 130, 105, 255, 255, 255), 0,
               "Cover fit clips overflow cleanly on right exterior");

  free(fb);
  prism_session_diagnostics_t diag;
  prism_macos_host_stats_t final_st;
  CHECK_EQ_I32((int32_t)prism_macos_host_destroy(host, &diag, &final_st), 0, "image host clean");
  CHECK_EQ_I32(final_st.image_live_count, 0, "final image_live_count == 0");
  CHECK_EQ_I32(final_st.image_cg_alloc_count, final_st.image_cg_release_count, "CGImageRef alloc == release");
  CHECK_EQ_I32(prism_macos_host_global_image_live_count(), 0, "global image_live == 0");
  CHECK_EQ_I32(prism_macos_host_global_cg_image_live_count(), 0, "global cg_image_live == 0");
  printf("  [ok] m02_draw_image_and_pool (%s, cg_alloc=%d cg_rel=%d image_live=0)\n",
         label, final_st.image_cg_alloc_count, final_st.image_cg_release_count);
}

/* ---- Test 46-47: BlendMode Compositing via PushOpacityLayer ---- */

static void test_m02_blend_modes_opacity_layer(
    prism_macos_backend_t backend,
    const char *label) {
  g_tests_run += 1;

  prism_macos_host_config_t cfg = prism_macos_host_default_config(PRISM_APP_KIND_COUNTER);
  cfg.logical_width = 360.0;
  cfg.logical_height = 120.0;
  cfg.scale_factor = 1.0;
  cfg.requested_backend = backend;

  prism_macos_host_t *host = prism_macos_host_create(&cfg);
  CHECK(host != NULL, "blend host created");

  mac_wire_buf_t df;
  mw_begin_df(&df, 360.0, 120.0);
  int32_t ops = 0;

  /* 4 tiles at x=20, 100, 180, 260 (size 60x60 at y=30):
   * Tile 0: Cyan backdrop + Normal(a=1.0) Magenta -> Magenta (255, 0, 255)
   * Tile 1: Cyan backdrop + Multiply(a=1.0) Magenta -> Blue (0, 0, 255)
   * Tile 2: Red(0.6,0,0) backdrop + Screen(a=1.0) Blue(0,0,0.6) -> (153, 0, 153)
   * Tile 3: DarkGreen(0,0.4,0) backdrop + PlusLighter(a=1.0) DarkRed(0.4,0,0) -> (102, 102, 0)
   */
  const struct {
    double x;
    double bg_r, bg_g, bg_b;
    int32_t blend_mode;
    double fg_r, fg_g, fg_b;
  } cases[4] = {
      {20.0, 0.0, 1.0, 1.0, PRISM_BLEND_MODE_NORMAL, 1.0, 0.0, 1.0},
      {100.0, 0.0, 1.0, 1.0, PRISM_BLEND_MODE_MULTIPLY, 1.0, 0.0, 1.0},
      {180.0, 0.6, 0.0, 0.0, PRISM_BLEND_MODE_SCREEN, 0.0, 0.0, 0.6},
      {260.0, 0.0, 0.4, 0.0, PRISM_BLEND_MODE_PLUS_LIGHTER, 0.4, 0.0, 0.0},
  };

  for (int i = 0; i < 4; i++) {
    size_t s = df.len;
    mw_i32(&df, PRISM_LOCUS_OP_DRAW_RECT_FILL);
    mw_i32(&df, 0);
    mw_rect(&df, cases[i].x, 30.0, 60.0, 60.0);
    mw_paint_solid(&df, cases[i].bg_r, cases[i].bg_g, cases[i].bg_b, 1.0);
    mw_patch_i32(&df, s + 4, (int32_t)(df.len - s));
    ops += 1;

    s = df.len;
    mw_i32(&df, PRISM_LOCUS_OP_PUSH_OPACITY_LAYER);
    mw_i32(&df, 0);
    mw_f64(&df, 1.0);
    mw_rect(&df, cases[i].x, 30.0, 60.0, 60.0);
    mw_i32(&df, cases[i].blend_mode);
    mw_i32(&df, 0);
    mw_patch_i32(&df, s + 4, (int32_t)(df.len - s));
    ops += 1;

    s = df.len;
    mw_i32(&df, PRISM_LOCUS_OP_DRAW_RECT_FILL);
    mw_i32(&df, 0);
    mw_rect(&df, cases[i].x, 30.0, 60.0, 60.0);
    mw_paint_solid(&df, cases[i].fg_r, cases[i].fg_g, cases[i].fg_b, 1.0);
    mw_patch_i32(&df, s + 4, (int32_t)(df.len - s));
    ops += 1;

    mw_i32(&df, PRISM_LOCUS_OP_POP_OPACITY_LAYER);
    mw_i32(&df, 8);
    ops += 1;
  }

  CHECK_EQ_I32(mw_rasterize_df(host, &df, ops), PRISM_OK, "blend rasterize ok");

  int32_t pw = 0, ph = 0;
  prism_macos_host_get_physical_size(host, &pw, &ph);
  size_t fb_bytes = (size_t)pw * (size_t)ph * 4U;
  uint8_t *fb = (uint8_t *)malloc(fb_bytes);
  CHECK(fb != NULL, "alloc blend fb");
  CHECK_EQ_I32(prism_macos_host_read_pixels(host, fb, fb_bytes), PRISM_OK, "read blend fb");

  uint8_t p_norm[4], p_mult[4], p_scr[4], p_add[4];
  sample_pixel(fb, pw, ph, 50, 60, p_norm);
  sample_pixel(fb, pw, ph, 130, 60, p_mult);
  sample_pixel(fb, pw, ph, 210, 60, p_scr);
  sample_pixel(fb, pw, ph, 290, 60, p_add);

  CHECK(color_near(p_norm, 255, 0, 255, 3), "Normal layer magenta");
  CHECK(color_near(p_mult, 0, 0, 255, 3), "Multiply(cyan, magenta) == pure blue (distinct from Normal)");
  CHECK(color_near(p_scr, 153, 0, 153, 4), "Screen(red 0.6, blue 0.6) == (153, 0, 153)");
  CHECK(color_near(p_add, 102, 102, 0, 4), "PlusLighter(green 0.4, red 0.4) == (102, 102, 0)");

  free(fb);
  prism_session_diagnostics_t diag;
  prism_macos_host_stats_t st;
  CHECK_EQ_I32((int32_t)prism_macos_host_destroy(host, &diag, &st), 0, "blend host clean");
  printf("  [ok] m02_blend_modes (%s, norm=(%u,%u,%u) mult=(%u,%u,%u) scr=(%u,%u,%u) add=(%u,%u,%u))\n",
         label, p_norm[0], p_norm[1], p_norm[2],
         p_mult[0], p_mult[1], p_mult[2],
         p_scr[0], p_scr[1], p_scr[2],
         p_add[0], p_add[1], p_add[2]);
}

/* ---- Test 48: characterIndexForPoint: Real CoreText Glyph Hit, Surrogate Protection & Scroll ---- */

static void test_m02_character_index_for_point_coretext_hit_and_surrogates(void) {
  g_tests_run += 1;

  prism_macos_host_config_t cfg = prism_macos_host_default_config(PRISM_APP_KIND_WORKSPACE);
  cfg.logical_width = 960.0;
  cfg.logical_height = 700.0;
  cfg.scale_factor = 1.0;
  cfg.use_isolated_pasteboard = 1;

  prism_macos_host_t *host = prism_macos_host_create(&cfg);
  CHECK(host != NULL, "charIndex host created");
  CHECK_EQ_I32(prism_macos_host_render_frame(host), PRISM_OK, "frame 0 ok");
  CHECK_EQ_I32(prism_macos_host_set_window_origin(host, 120.0, 90.0), PRISM_OK, "set origin");

  /* 1. Unfocused editor -> characterIndexForPoint: MUST return NSNotFound */
  prism_rect_t win_content;
  CHECK_EQ_I32(prism_macos_host_get_window_content_screen_rect(host, &win_content), PRISM_OK, "win rect");
  int32_t idx = -1;
  CHECK_EQ_I32(
      prism_macos_host_ime_character_index_for_screen_point(
          host, win_content.x + 300.0, win_content.y + 300.0, &idx),
      PRISM_ERR_NOT_AVAILABLE,
      "unfocused editor returns NSNotFound");

  /* 2. Focus editor-row-0 and replace text with "Hi你好😀Z" (UTF-16 offsets: 0:H, 1:i, 2:你, 3:好, 4..5:😀, 6:Z, 7:end) */
  CHECK_EQ_I32(
      prism_macos_host_send_workspace_action(host, PRISM_WORKSPACE_ACTION_FOCUS_EDITOR, 0, 0),
      PRISM_OK,
      "focus editor-row-0");
  const uint16_t u16_mixed[7] = {'H', 'i', 0x4F60U, 0x597DU, 0xD83DU, 0xDE00U, 'Z'};
  CHECK_EQ_I32(
      prism_macos_host_ime_insert_text(host, u16_mixed, 7, 0, 5),
      PRISM_OK,
      "replace 'Hello' with 'Hi你好😀Z'");

  prism_workspace_snapshot_t snap;
  CHECK_EQ_I32(prism_macos_host_query_workspace_snapshot(host, &snap), PRISM_OK, "snap mixed");
  CHECK_EQ_I32(snap.editor_text_utf16_len, 7, "mixed text UTF-16 len == 7");

  /* Query exact screen rects of each cluster via firstRectForCharacterRange: */
  const int32_t starts[6] = {0, 1, 2, 3, 4, 6};
  const int32_t lens[6] = {1, 1, 1, 1, 2, 1};
  prism_rect_t char_rects[6];
  int32_t hit_indices[6];
  for (int i = 0; i < 6; i++) {
    int32_t as = -1, al = -1;
    CHECK_EQ_I32(
        prism_macos_host_ime_first_rect_for_range(host, starts[i], lens[i], &as, &al, &char_rects[i]),
        PRISM_OK,
        "firstRect for cluster");
    CHECK_EQ_I32(as, starts[i], "cluster actual_start matches");
    CHECK(char_rects[i].width > 1.0 && char_rects[i].height > 1.0, "cluster rect positive");

    /* Click near leading edge (x + 0.15 * w, mid_y) -> hits cluster start index */
    double sx = char_rects[i].x + char_rects[i].width * 0.15;
    double sy = char_rects[i].y + char_rects[i].height * 0.5;
    CHECK_EQ_I32(
        prism_macos_host_ime_character_index_for_screen_point(host, sx, sy, &hit_indices[i]),
        PRISM_OK,
        "characterIndexForPoint cluster hit ok");
    CHECK_EQ_I32(hit_indices[i], starts[i], "leading edge hit matches exact UTF-16 cluster start");
  }
  /* Click past trailing edge of 'Z' -> returns end offset 7 */
  int32_t end_idx = -1;
  CHECK_EQ_I32(
      prism_macos_host_ime_character_index_for_screen_point(
          host,
          char_rects[5].x + char_rects[5].width + 4.0,
          char_rects[5].y + char_rects[5].height * 0.5,
          &end_idx),
      PRISM_OK,
      "trailing edge hit ok");
  CHECK_EQ_I32(end_idx, 7, "trailing edge hits end offset 7");

  /* 3. Sweep 9 points across Emoji '😀' (UTF-16 units 4..5): MUST NEVER return 5 (no surrogate split!) */
  int saw_4 = 0, saw_6 = 0;
  for (int k = 0; k <= 8; k++) {
    double t = (double)k / 8.0;
    double sx = char_rects[4].x + char_rects[4].width * t;
    double sy = char_rects[4].y + char_rects[4].height * 0.5;
    int32_t eidx = -1;
    CHECK_EQ_I32(
        prism_macos_host_ime_character_index_for_screen_point(host, sx, sy, &eidx),
        PRISM_OK,
        "emoji sweep hit ok");
    CHECK(eidx != 5, "characterIndexForPoint NEVER splits UTF-16 surrogate pair (offset != 5)");
    CHECK(eidx == 4 || eidx == 6, "emoji sweep snaps strictly to 4 or 6");
    if (eidx == 4) saw_4 = 1;
    if (eidx == 6) saw_6 = 1;
  }
  CHECK(saw_4 && saw_6, "emoji sweep covers both leading (4) and trailing (6) boundaries");

  /* 4. After vertical scroll by 18px, shifted screen rect for '你' (offset 2) still hits offset 2 */
  CHECK_EQ_I32(
      prism_macos_host_send_ns_scroll_wheel(host, 400.0, 200.0, 0.0, 18.0, 1, 0),
      PRISM_OK,
      "scroll down 18px");
  int32_t as = -1, al = -1;
  prism_rect_t cjk_scrolled;
  CHECK_EQ_I32(
      prism_macos_host_ime_first_rect_for_range(host, 2, 1, &as, &al, &cjk_scrolled),
      PRISM_OK,
      "firstRect after scroll");
  CHECK(fabs((cjk_scrolled.y - char_rects[2].y) - 18.0) < 0.05, "screen Y shifted +18px");
  int32_t scrolled_idx = -1;
  CHECK_EQ_I32(
      prism_macos_host_ime_character_index_for_screen_point(
          host,
          cjk_scrolled.x + cjk_scrolled.width * 0.15,
          cjk_scrolled.y + cjk_scrolled.height * 0.5,
          &scrolled_idx),
      PRISM_OK,
      "characterIndexForPoint after scroll ok");
  CHECK_EQ_I32(scrolled_idx, 2, "scrolled CJK glyph hit still returns exact offset 2");

  /* 5. Empty focused editor ("") returns index 0 safely */
  CHECK_EQ_I32(
      prism_macos_host_ime_insert_text(host, NULL, 0, 0, 7),
      PRISM_OK,
      "clear focused editor to empty");
  int32_t empty_idx = -1;
  CHECK_EQ_I32(
      prism_macos_host_ime_character_index_for_screen_point(
          host,
          cjk_scrolled.x + 4.0,
          cjk_scrolled.y + cjk_scrolled.height * 0.5,
          &empty_idx),
      PRISM_OK,
      "empty focused editor hit ok");
  CHECK_EQ_I32(empty_idx, 0, "empty focused editor returns offset 0");

  /* 6. Point outside view returns NSNotFound */
  CHECK_EQ_I32(
      prism_macos_host_ime_character_index_for_screen_point(
          host, win_content.x - 10.0, win_content.y + 100.0, &idx),
      PRISM_ERR_NOT_AVAILABLE,
      "point outside view returns NSNotFound");

  prism_session_diagnostics_t diag;
  prism_macos_host_stats_t st;
  CHECK_EQ_I32((int32_t)prism_macos_host_destroy(host, &diag, &st), 0, "charIndex host clean");
  CHECK_EQ_I32(st.ct_live_count, 0, "charIndex ct_live == 0");
  printf("  [ok] m02_character_index_for_point (hits=[%d,%d,%d,%d,%d,%d,end=%d], emoji_surrogate_safe=1, scrolled=%d)\n",
         hit_indices[0], hit_indices[1], hit_indices[2], hit_indices[3],
         hit_indices[4], hit_indices[5], end_idx, scrolled_idx);
}

/* ---- Test 49-52 (DEF-01 Regression): Partial Damage, Wide/4K Distant & Transformed Shadows ---- */

static void test_m02_def01_partial_damage_distant_and_transformed_shadows(
    prism_macos_backend_t backend,
    double scale_factor,
    const char *label) {
  g_tests_run += 1;

  prism_macos_host_config_t cfg = prism_macos_host_default_config(PRISM_APP_KIND_COUNTER);
  cfg.logical_width = 1600.0;
  cfg.logical_height = 220.0;
  cfg.scale_factor = scale_factor;
  cfg.requested_backend = backend;

  prism_macos_host_t *host = prism_macos_host_create(&cfg);
  CHECK(host != NULL, "DEF-01 wide host created");

  int32_t pw = 0, ph = 0;
  prism_macos_host_get_physical_size(host, &pw, &ph);
  size_t fb_bytes = (size_t)pw * (size_t)ph * 4U;
  uint8_t *fb = (uint8_t *)malloc(fb_bytes);
  CHECK(fb != NULL, "alloc DEF-01 fb");
  int32_t sc = (int32_t)llround(scale_factor);

  /* Case 1: Exact DEF-01 reproducer — partial left damage (0,0,120,120) with distant world-space outer shadow
   * at (1280,20,120,80), blur=8, spread=4, offset=(0,4) + negative offset + inset shadow -> MUST leave 0 non-white pixels. */
  {
    mac_wire_buf_t df;
    mw_begin_df_rect(&df, 0.0, 0.0, 120.0, 120.0);
    int32_t ops = 0;
    /* Distant outer shadow (+offset) */
    {
      size_t s = df.len;
      mw_i32(&df, PRISM_LOCUS_OP_DRAW_BOX_SHADOW);
      mw_i32(&df, 0);
      mw_rrect(&df, 1280.0, 20.0, 120.0, 80.0, 8.0);
      mw_f64(&df, 0.0); mw_f64(&df, 4.0);
      mw_f64(&df, 8.0); mw_f64(&df, 4.0);
      mw_color(&df, 0.0, 0.0, 0.0, 0.85);
      mw_i32(&df, 0); mw_i32(&df, 0);
      mw_patch_i32(&df, s + 4, (int32_t)(df.len - s));
      ops += 1;
    }
    /* Distant outer shadow (-offset.x) */
    {
      size_t s = df.len;
      mw_i32(&df, PRISM_LOCUS_OP_DRAW_BOX_SHADOW);
      mw_i32(&df, 0);
      mw_rrect(&df, 1340.0, 20.0, 120.0, 80.0, 8.0);
      mw_f64(&df, -12.0); mw_f64(&df, 4.0);
      mw_f64(&df, 10.0); mw_f64(&df, 2.0);
      mw_color(&df, 0.0, 0.0, 0.0, 0.85);
      mw_i32(&df, 0); mw_i32(&df, 0);
      mw_patch_i32(&df, s + 4, (int32_t)(df.len - s));
      ops += 1;
    }
    /* Distant inset shadow */
    {
      size_t s = df.len;
      mw_i32(&df, PRISM_LOCUS_OP_DRAW_BOX_SHADOW);
      mw_i32(&df, 0);
      mw_rrect(&df, 1280.0, 110.0, 120.0, 80.0, 8.0);
      mw_f64(&df, 4.0); mw_f64(&df, 6.0);
      mw_f64(&df, 8.0); mw_f64(&df, 2.0);
      mw_color(&df, 0.0, 0.0, 0.0, 0.85);
      mw_i32(&df, 1); mw_i32(&df, 0);
      mw_patch_i32(&df, s + 4, (int32_t)(df.len - s));
      ops += 1;
    }
    CHECK_EQ_I32(mw_rasterize_df(host, &df, ops), PRISM_OK, "DEF-01 case1 rasterize ok");
    CHECK_EQ_I32(prism_macos_host_read_pixels(host, fb, fb_bytes), PRISM_OK, "DEF-01 case1 read");
    int32_t polluted = count_non_bg_pixels(fb, pw, ph, 0, 0, 120 * sc, 120 * sc, 255, 255, 255);
    CHECK_EQ_I32(polluted, 0, "DEF-01 distant world-space shadows leave 0 non-white pixels in unrelated left damage");
  }

  /* Case 2: PushTransform(translate(1280, 0)) local-origin outer shadow + unrelated left partial damage */
  {
    mac_wire_buf_t df;
    mw_begin_df_rect(&df, 0.0, 0.0, 120.0, 120.0);
    int32_t ops = 0;
    mw_push_transform(&df, 1.0, 0.0, 0.0, 1.0, 1280.0, 0.0);
    ops += 1;
    {
      size_t s = df.len;
      mw_i32(&df, PRISM_LOCUS_OP_DRAW_BOX_SHADOW);
      mw_i32(&df, 0);
      mw_rrect(&df, 0.0, 20.0, 120.0, 80.0, 8.0);
      mw_f64(&df, 0.0); mw_f64(&df, 4.0);
      mw_f64(&df, 8.0); mw_f64(&df, 4.0);
      mw_color(&df, 0.0, 0.0, 0.0, 0.85);
      mw_i32(&df, 0); mw_i32(&df, 0);
      mw_patch_i32(&df, s + 4, (int32_t)(df.len - s));
      ops += 1;
    }
    mw_pop_transform(&df);
    ops += 1;
    CHECK_EQ_I32(mw_rasterize_df(host, &df, ops), PRISM_OK, "DEF-01 case2 transform rasterize ok");
    CHECK_EQ_I32(prism_macos_host_read_pixels(host, fb, fb_bytes), PRISM_OK, "DEF-01 case2 read");
    int32_t polluted = count_non_bg_pixels(fb, pw, ph, 0, 0, 120 * sc, 120 * sc, 255, 255, 255);
    CHECK_EQ_I32(polluted, 0, "DEF-01 PushTransform(translate) distant shadow leaves 0 non-white pixels in left damage");
  }

  /* Case 3: Partial damage intersects ONLY the shadow's bottom blur trail (not the box itself!):
   * Box at (1280, 40, 120, 80), offset=(0, 10), blur=8, spread=4 -> bottom box edge is y=120;
   * damage_rect = (1280, 122, 120, 45) hits ONLY the blurred shadow trail below the box. */
  {
    mac_wire_buf_t df;
    mw_begin_df_rect(&df, 1280.0, 122.0, 120.0, 45.0);
    int32_t ops = 0;
    {
      size_t s = df.len;
      mw_i32(&df, PRISM_LOCUS_OP_DRAW_BOX_SHADOW);
      mw_i32(&df, 0);
      mw_rrect(&df, 1280.0, 40.0, 120.0, 80.0, 8.0);
      mw_f64(&df, 0.0); mw_f64(&df, 10.0);
      mw_f64(&df, 8.0); mw_f64(&df, 4.0);
      mw_color(&df, 0.0, 0.0, 0.0, 0.85);
      mw_i32(&df, 0); mw_i32(&df, 0);
      mw_patch_i32(&df, s + 4, (int32_t)(df.len - s));
      ops += 1;
    }
    CHECK_EQ_I32(mw_rasterize_df(host, &df, ops), PRISM_OK, "DEF-01 case3 trail-only damage rasterize ok");
    CHECK_EQ_I32(prism_macos_host_read_pixels(host, fb, fb_bytes), PRISM_OK, "DEF-01 case3 read");
    /* Verify smooth blurred shadow pixels in trail AND zero opaque black (0,0,0,255) caster artifact */
    uint8_t trail_near[4], trail_mid[4];
    sample_pixel(fb, pw, ph, 1340 * sc, 125 * sc, trail_near);
    sample_pixel(fb, pw, ph, 1340 * sc, 136 * sc, trail_mid);
    CHECK(trail_near[0] > 20 && trail_near[0] < 160, "trail-only damage has real semi-transparent shadow peak (not solid black caster)");
    CHECK(trail_mid[0] > trail_near[0] + 15 && trail_mid[0] < 248, "trail-only damage attenuates smoothly with distance");
    int32_t pure_black = count_color_near_pixels(fb, pw, ph, 1280 * sc, 122 * sc, 1400 * sc, 167 * sc, 0, 0, 0, 2);
    CHECK_EQ_I32(pure_black, 0, "trail-only damage contains 0 opaque solid-black caster pixels");
    /* Left unrelated area & box interior above damage_rect stay pure white */
    CHECK_EQ_I32(count_non_bg_pixels(fb, pw, ph, 0, 0, 200 * sc, 200 * sc, 255, 255, 255), 0,
                 "trail-only damage leaves left region untouched white");
    CHECK_EQ_I32(count_non_bg_pixels(fb, pw, ph, 1280 * sc, 40 * sc, 1400 * sc, 120 * sc, 255, 255, 255), 0,
                 "trail-only damage leaves box interior untouched white");
  }

  /* Case 4: Partial damage COMPLETELY INSIDE a semi-transparent shadowed box + PushTransform(translate+scale) */
  {
    mac_wire_buf_t df;
    mw_begin_df_rect(&df, 1300.0, 60.0, 60.0, 40.0);
    int32_t ops = 0;
    mw_push_transform(&df, 1.0, 0.0, 0.0, 1.0, 1280.0, 40.0);
    ops += 1;
    {
      size_t s = df.len;
      mw_i32(&df, PRISM_LOCUS_OP_DRAW_BOX_SHADOW);
      mw_i32(&df, 0);
      mw_rrect(&df, 0.0, 0.0, 120.0, 80.0, 8.0);
      mw_f64(&df, 6.0); mw_f64(&df, 8.0);
      mw_f64(&df, 8.0); mw_f64(&df, 4.0);
      mw_color(&df, 0.0, 0.0, 0.0, 0.85);
      mw_i32(&df, 0); mw_i32(&df, 0);
      mw_patch_i32(&df, s + 4, (int32_t)(df.len - s));
      ops += 1;
    }
    {
      size_t s = df.len;
      mw_i32(&df, PRISM_LOCUS_OP_DRAW_ROUNDED_RECT_FILL);
      mw_i32(&df, 0);
      mw_rrect(&df, 0.0, 0.0, 120.0, 80.0, 8.0);
      mw_paint_solid(&df, 0.0, 0.0, 1.0, 0.5);
      mw_patch_i32(&df, s + 4, (int32_t)(df.len - s));
      ops += 1;
    }
    mw_pop_transform(&df);
    ops += 1;
    CHECK_EQ_I32(mw_rasterize_df(host, &df, ops), PRISM_OK, "DEF-01 case4 inside-box damage ok");
    CHECK_EQ_I32(prism_macos_host_read_pixels(host, fb, fb_bytes), PRISM_OK, "DEF-01 case4 read");
    uint8_t in_px[4];
    sample_pixel(fb, pw, ph, 1330 * sc, 80 * sc, in_px);
    CHECK(color_near(in_px, 128, 128, 255, 3),
          "partial damage inside semi-transparent transformed box has ZERO black shadow artifact");
  }

  free(fb);
  prism_session_diagnostics_t diag;
  prism_macos_host_stats_t st;
  CHECK_EQ_I32((int32_t)prism_macos_host_destroy(host, &diag, &st), 0, "DEF-01 wide host clean");

  /* Case 5: 4K width (3840x240) @ 1x — distant outer & inset shadows at x=2800 with left damage (0,0,120,120) */
  if (scale_factor < 1.5) {
    prism_macos_host_config_t cfg4k = prism_macos_host_default_config(PRISM_APP_KIND_COUNTER);
    cfg4k.logical_width = 3840.0;
    cfg4k.logical_height = 240.0;
    cfg4k.scale_factor = 1.0;
    cfg4k.requested_backend = backend;
    prism_macos_host_t *h4k = prism_macos_host_create(&cfg4k);
    CHECK(h4k != NULL, "DEF-01 4K host created");
    int32_t pw4 = 0, ph4 = 0;
    prism_macos_host_get_physical_size(h4k, &pw4, &ph4);
    size_t fb4_bytes = (size_t)pw4 * (size_t)ph4 * 4U;
    uint8_t *fb4 = (uint8_t *)malloc(fb4_bytes);
    CHECK(fb4 != NULL, "alloc 4K fb");

    mac_wire_buf_t df4;
    mw_begin_df_rect(&df4, 0.0, 0.0, 120.0, 120.0);
    int32_t ops4 = 0;
    /* Distant outer shadow at x=2800 & scaled transform at x=2400 */
    {
      size_t s = df4.len;
      mw_i32(&df4, PRISM_LOCUS_OP_DRAW_BOX_SHADOW);
      mw_i32(&df4, 0);
      mw_rrect(&df4, 2800.0, 30.0, 200.0, 100.0, 10.0);
      mw_f64(&df4, -8.0); mw_f64(&df4, 6.0);
      mw_f64(&df4, 12.0); mw_f64(&df4, 4.0);
      mw_color(&df4, 0.0, 0.0, 0.0, 0.85);
      mw_i32(&df4, 0); mw_i32(&df4, 0);
      mw_patch_i32(&df4, s + 4, (int32_t)(df4.len - s));
      ops4 += 1;
    }
    mw_push_transform(&df4, 1.5, 0.0, 0.0, 1.5, 2000.0, 10.0);
    ops4 += 1;
    {
      size_t s = df4.len;
      mw_i32(&df4, PRISM_LOCUS_OP_DRAW_BOX_SHADOW);
      mw_i32(&df4, 0);
      mw_rrect(&df4, 20.0, 20.0, 120.0, 80.0, 8.0);
      mw_f64(&df4, 4.0); mw_f64(&df4, 4.0);
      mw_f64(&df4, 10.0); mw_f64(&df4, 2.0);
      mw_color(&df4, 0.0, 0.0, 0.0, 0.85);
      mw_i32(&df4, 0); mw_i32(&df4, 0);
      mw_patch_i32(&df4, s + 4, (int32_t)(df4.len - s));
      ops4 += 1;
    }
    mw_pop_transform(&df4);
    ops4 += 1;
    CHECK_EQ_I32(mw_rasterize_df(h4k, &df4, ops4), PRISM_OK, "DEF-01 4K rasterize ok");
    CHECK_EQ_I32(prism_macos_host_read_pixels(h4k, fb4, fb4_bytes), PRISM_OK, "DEF-01 4K read");
    CHECK_EQ_I32(count_non_bg_pixels(fb4, pw4, ph4, 0, 0, 120, 120, 255, 255, 255), 0,
                 "DEF-01 4K distant/scaled shadows leave 0 non-white pixels in unrelated left damage");

    free(fb4);
    prism_session_diagnostics_t d4;
    prism_macos_host_stats_t s4;
    CHECK_EQ_I32((int32_t)prism_macos_host_destroy(h4k, &d4, &s4), 0, "DEF-01 4K host clean");
  }

  printf("  [ok] m02_def01_partial_damage_shadows (%s, distant+transform+trail_only+inside_box+4K zero_artifact=1)\n",
         label);
}

/* ---- M-01.1 Dual-mode Onscreen Shell, CAMetalLayer/CG Fallback, VSync 100-Move Coalescing & NSTimer ---- */

static void test_m01_macos_onscreen_window_shell_constraints_and_appearance(void) {
  g_tests_run += 1;
  prism_macos_host_config_t cfg = prism_macos_host_onscreen_config(PRISM_APP_KIND_COUNTER);
  cfg.logical_width = 420.0;
  cfg.logical_height = 320.0;
  cfg.scale_factor = 1.0;
  cfg.title_utf8 = "Prism Onscreen Shell";
  cfg.min_logical_width = 260.0;
  cfg.min_logical_height = 180.0;
  cfg.max_logical_width = 640.0;
  cfg.max_logical_height = 480.0;
  cfg.appearance = PRISM_MACOS_APPEARANCE_DARK;
  cfg.caret_blink_interval_ms = 0;

  prism_macos_host_t *host = prism_macos_host_create(&cfg);
  CHECK(host != NULL, "onscreen host created");
  if (host == NULL) return;

  prism_macos_host_stats_t st = prism_macos_host_get_stats(host);
  CHECK_EQ_I32((int32_t)st.window_mode, (int32_t)PRISM_MACOS_WINDOW_MODE_ONSCREEN, "window_mode == ONSCREEN");
  CHECK_EQ_I32(st.nsapp_activation_policy, (int32_t)NSApplicationActivationPolicyRegular, "NSApp Regular policy");
  CHECK_EQ_I32(st.nswindow_created, 1, "NSWindow created");
  CHECK_EQ_I32(st.nswindow_released_when_closed, 0, "releasedWhenClosed == NO");
  CHECK_EQ_I32(st.nswindow_style_has_miniaturizable, 1, "styleMask has Miniaturizable");
  CHECK_EQ_I32(st.nswindow_allows_fullscreen, 1, "collectionBehavior has FullScreenPrimary");
  CHECK_EQ_I32(st.nswindow_is_visible, 1, "onscreen NSWindow is visible");
  CHECK_EQ_I32((int32_t)st.active_appearance, (int32_t)PRISM_MACOS_APPEARANCE_DARK, "initial appearance DARK");

  NSWindow *win = prism_macos_host_get_nswindow(host);
  NSView *view = prism_macos_host_get_nsview(host);
  CHECK(win != nil && view != nil, "NSWindow and NSView non-nil");
  if (win != nil) {
    NSWindowStyleMask sm = [win styleMask];
    CHECK((sm & NSWindowStyleMaskTitled) != 0 &&
              (sm & NSWindowStyleMaskClosable) != 0 &&
              (sm & NSWindowStyleMaskMiniaturizable) != 0 &&
              (sm & NSWindowStyleMaskResizable) != 0,
          "NSWindow styleMask has Titled|Closable|Miniaturizable|Resizable");
    CHECK(([win collectionBehavior] & NSWindowCollectionBehaviorFullScreenPrimary) != 0,
          "NSWindow supports fullscreen primary");
    CHECK([[win appearance].name isEqualToString:NSAppearanceNameDarkAqua],
          "NSWindow dark appearance applied");
  }

  /* Title get/set */
  char title_buf[128];
  CHECK_EQ_I32(prism_macos_host_get_title(host, title_buf, sizeof(title_buf)), PRISM_OK, "get initial title");
  CHECK(strcmp(title_buf, "Prism Onscreen Shell") == 0, "initial title matches");
  CHECK_EQ_I32(prism_macos_host_set_title(host, "Prism Updated Title"), PRISM_OK, "set updated title");
  CHECK_EQ_I32(prism_macos_host_get_title(host, title_buf, sizeof(title_buf)), PRISM_OK, "get updated title");
  CHECK(strcmp(title_buf, "Prism Updated Title") == 0, "updated title matches");

  /* Appearance switching (LIGHT -> SYSTEM -> invalid rejected) */
  CHECK_EQ_I32(prism_macos_host_set_appearance(host, PRISM_MACOS_APPEARANCE_LIGHT), PRISM_OK, "set LIGHT");
  CHECK(win != nil && [[win appearance].name isEqualToString:NSAppearanceNameAqua], "NSWindow Aqua applied");
  CHECK_EQ_I32(prism_macos_host_set_appearance(host, PRISM_MACOS_APPEARANCE_SYSTEM), PRISM_OK, "set SYSTEM");
  CHECK(win != nil && [win appearance] == nil, "NSWindow system appearance nil");
  CHECK_EQ_I32(
      prism_macos_host_set_appearance(host, (prism_macos_appearance_t)99),
      PRISM_ERR_INVALID_ARG,
      "invalid appearance rejected");

  /* Initial render & CAMetalLayer check */
  CHECK_EQ_I32(prism_macos_host_render_frame(host), PRISM_OK, "onscreen initial render");
  st = prism_macos_host_get_stats(host);
  if (st.active_backend == PRISM_MACOS_BACKEND_METAL) {
    CHECK_EQ_I32(st.metal_layer_attached, 1, "CAMetalLayer attached in Onscreen+Metal mode");
    CHECK(view != nil && [[view layer] isKindOfClass:[CAMetalLayer class]],
          "PrismHostView backing layer is CAMetalLayer");
    CHECK(st.metal_present_frames >= 1, "at least 1 Metal drawable frame presented");
  }

  /* Size constraints: query, negative invalid rejection, and clamping via Live Resize + delegate */
  double min_w = 0.0, min_h = 0.0, max_w = 0.0, max_h = 0.0;
  CHECK_EQ_I32(
      prism_macos_host_get_size_constraints(host, &min_w, &min_h, &max_w, &max_h),
      PRISM_OK,
      "get size constraints");
  CHECK(fabs(min_w - 260.0) < 1e-6 && fabs(min_h - 180.0) < 1e-6 &&
            fabs(max_w - 640.0) < 1e-6 && fabs(max_h - 480.0) < 1e-6,
        "size constraints match configured values");
  CHECK_EQ_I32(
      prism_macos_host_set_size_constraints(host, -10.0, 100.0, 500.0, 500.0),
      PRISM_ERR_INVALID_ARG,
      "negative size constraint rejected");

  /* Clamp below minimum -> (260, 180), and verify Live Resize sync presentation */
  CHECK_EQ_I32(prism_macos_host_begin_live_resize(host), PRISM_OK, "begin live resize");
  CHECK_EQ_I32(prism_macos_host_live_resize_to(host, 100.0, 80.0), PRISM_OK, "resize below min");
  int32_t pw = 0, ph = 0;
  prism_macos_host_get_physical_size(host, &pw, &ph);
  CHECK_EQ_I32(pw, 260, "below-min width clamped to 260");
  CHECK_EQ_I32(ph, 180, "below-min height clamped to 180");

  /* Clamp above maximum -> (640, 480) */
  CHECK_EQ_I32(prism_macos_host_live_resize_to(host, 1200.0, 900.0), PRISM_OK, "resize above max");
  prism_macos_host_get_physical_size(host, &pw, &ph);
  CHECK_EQ_I32(pw, 640, "above-max width clamped to 640");
  CHECK_EQ_I32(ph, 480, "above-max height clamped to 480");
  CHECK_EQ_I32(prism_macos_host_end_live_resize(host), PRISM_OK, "end live resize");

  /* Verify NSWindowDelegate windowWillResize:toSize: clamps out-of-range proposed frames */
  if (win != nil && [win delegate] != nil &&
      [[win delegate] respondsToSelector:@selector(windowWillResize:toSize:)]) {
    NSSize tiny_frame = [[win delegate] windowWillResize:win toSize:NSMakeSize(50.0, 50.0)];
    NSRect tiny_content = [win contentRectForFrameRect:NSMakeRect(0.0, 0.0, tiny_frame.width, tiny_frame.height)];
    CHECK(fabs((double)tiny_content.size.width - 260.0) < 1.5 &&
              fabs((double)tiny_content.size.height - 180.0) < 1.5,
          "windowWillResize clamps tiny size to min");
    NSSize huge_frame = [[win delegate] windowWillResize:win toSize:NSMakeSize(2000.0, 2000.0)];
    NSRect huge_content = [win contentRectForFrameRect:NSMakeRect(0.0, 0.0, huge_frame.width, huge_frame.height)];
    CHECK(fabs((double)huge_content.size.width - 640.0) < 1.5 &&
              fabs((double)huge_content.size.height - 480.0) < 1.5,
          "windowWillResize clamps huge size to max");
  }

  st = prism_macos_host_get_stats(host);
  CHECK(st.live_resize_sync_frames >= 2, "live resize synchronously rendered >= 2 frames");
  if (st.active_backend == PRISM_MACOS_BACKEND_METAL) {
    CHECK(st.metal_present_sync_tx_frames >= 2,
          "live resize presented with presentsWithTransaction = YES");
  }

  prism_session_diagnostics_t final_diag;
  prism_macos_host_stats_t final_stats;
  size_t leaked = prism_macos_host_destroy(host, &final_diag, &final_stats);
  CHECK_EQ_I32((int32_t)leaked, 0, "onscreen shell test leaked 0");
  CHECK_EQ_I32(final_diag.is_strictly_clean, 1, "onscreen shell strictly clean");
  CHECK_EQ_I32(final_stats.ct_live_count, 0, "ct_live == 0");
  CHECK_EQ_I32(final_stats.ct_retain_anomalies, 0, "ct_retain_anomalies == 0");
  printf("  [ok] m01_macos_onscreen_window_shell (backend=%d metal_layer=%d presents=%d sync_tx=%d)\n",
         (int)final_stats.active_backend,
         final_stats.metal_layer_attached,
         final_stats.metal_present_frames,
         final_stats.metal_present_sync_tx_frames);
}

static void test_m01_macos_onscreen_cg_fallback_draw_rect_orientation(void) {
  g_tests_run += 1;
  prism_macos_host_config_t cfg = prism_macos_host_onscreen_config(PRISM_APP_KIND_COUNTER);
  cfg.logical_width = 400.0;
  cfg.logical_height = 300.0;
  cfg.scale_factor = 1.0;
  cfg.requested_backend = PRISM_MACOS_BACKEND_CG;
  cfg.title_utf8 = "Prism CG Fallback";
  cfg.caret_blink_interval_ms = 0;

  prism_macos_host_t *host = prism_macos_host_create(&cfg);
  CHECK(host != NULL, "onscreen CG fallback host created");
  if (host == NULL) return;

  prism_macos_host_stats_t st = prism_macos_host_get_stats(host);
  CHECK_EQ_I32((int32_t)st.active_backend, (int32_t)PRISM_MACOS_BACKEND_CG, "active backend is CG");
  CHECK_EQ_I32(st.metal_layer_attached, 0, "no CAMetalLayer in CG fallback mode");

  CHECK_EQ_I32(prism_macos_host_render_frame(host), PRISM_OK, "CG fallback render frame 0");

  int32_t pw = 0, ph = 0;
  prism_macos_host_get_physical_size(host, &pw, &ph);
  CHECK_EQ_I32(pw, 400, "CG fallback width == 400");
  CHECK_EQ_I32(ph, 300, "CG fallback height == 300");

  size_t bytes = (size_t)pw * (size_t)ph * 4U;
  uint8_t *backing = (uint8_t *)malloc(bytes);
  uint8_t *drawn = (uint8_t *)malloc(bytes);
  CHECK(backing != NULL && drawn != NULL, "allocated readback buffers");
  if (backing != NULL && drawn != NULL) {
    CHECK_EQ_I32(prism_macos_host_read_pixels(host, backing, bytes), PRISM_OK, "read backing pixels");
    CHECK_EQ_I32(
        prism_macos_host_capture_cg_fallback_draw_rect(host, drawn, bytes),
        PRISM_OK,
        "capture CG fallback drawRect:");

    st = prism_macos_host_get_stats(host);
    CHECK(st.cg_draw_rect_frames >= 1, "drawRect: executed at least once");

    /* Counter UI lives in top rows (y < 100); bottom rows (y >= 220) are pure white.
     * Verify exact top-down orientation parity (not vertically flipped!). */
    int32_t top_non_white = 0;
    int32_t bottom_non_white = 0;
    int32_t mismatched_pixels = 0;
    for (int32_t y = 0; y < ph; y++) {
      for (int32_t x = 0; x < pw; x++) {
        size_t off = ((size_t)y * (size_t)pw + (size_t)x) * 4U;
        int is_white = (drawn[off] == 255 && drawn[off + 1] == 255 &&
                        drawn[off + 2] == 255 && drawn[off + 3] == 255);
        if (y < 100 && !is_white) top_non_white += 1;
        if (y >= 220 && !is_white) bottom_non_white += 1;
        if (abs((int)drawn[off] - (int)backing[off]) > 1 ||
            abs((int)drawn[off + 1] - (int)backing[off + 1]) > 1 ||
            abs((int)drawn[off + 2] - (int)backing[off + 2]) > 1 ||
            abs((int)drawn[off + 3] - (int)backing[off + 3]) > 1) {
          mismatched_pixels += 1;
        }
      }
    }
    CHECK(top_non_white > 100, "top band contains non-white UI pixels (right-side up)");
    CHECK_EQ_I32(bottom_non_white, 0, "bottom band is pure white (not inverted)");
    CHECK_EQ_I32(mismatched_pixels, 0, "drawRect: CG fallback matches backing pixels 1:1");
  }
  free(backing);
  free(drawn);

  /* Live Resize under CG fallback triggers synchronous redraw */
  int32_t draw_rect_before = prism_macos_host_get_stats(host).cg_draw_rect_frames;
  CHECK_EQ_I32(prism_macos_host_begin_live_resize(host), PRISM_OK, "CG begin live resize");
  CHECK_EQ_I32(prism_macos_host_live_resize_to(host, 460.0, 340.0), PRISM_OK, "CG live resize");
  CHECK_EQ_I32(prism_macos_host_end_live_resize(host), PRISM_OK, "CG end live resize");
  st = prism_macos_host_get_stats(host);
  CHECK(st.live_resize_sync_frames >= 1, "CG live resize rendered synchronously");
  CHECK(st.cg_draw_rect_frames >= draw_rect_before, "CG drawRect counter valid after live resize");

  prism_session_diagnostics_t final_diag;
  prism_macos_host_stats_t final_stats;
  size_t leaked = prism_macos_host_destroy(host, &final_diag, &final_stats);
  CHECK_EQ_I32((int32_t)leaked, 0, "CG fallback test leaked 0");
  CHECK_EQ_I32(final_diag.is_strictly_clean, 1, "CG fallback strictly clean");
  CHECK_EQ_I32(final_stats.ct_live_count, 0, "CG fallback ct_live == 0");
  printf("  [ok] m01_macos_onscreen_cg_fallback (draw_rect_frames=%d upright_parity=1)\n",
         final_stats.cg_draw_rect_frames);
}

static void test_m01_macos_vsync_100_mouse_move_coalescing_and_live_resize(void) {
  g_tests_run += 1;
  prism_macos_host_config_t cfg = prism_macos_host_onscreen_config(PRISM_APP_KIND_COUNTER);
  cfg.logical_width = 400.0;
  cfg.logical_height = 300.0;
  cfg.scale_factor = 1.0;
  cfg.vsync_coalescing = 1;
  cfg.caret_blink_interval_ms = 0;

  prism_macos_host_t *host = prism_macos_host_create(&cfg);
  CHECK(host != NULL, "vsync coalescing host created");
  if (host == NULL) return;

  CHECK_EQ_I32(prism_macos_host_render_frame(host), PRISM_OK, "render initial frame 0");
  prism_macos_host_stats_t st0 = prism_macos_host_get_stats(host);
  prism_frame_stats_t fst0;
  CHECK_EQ_I32(prism_macos_host_get_frame_stats(host, &fst0), PRISM_OK, "frame stats 0");
  CHECK_EQ_I32(st0.vsync_coalescing_enabled, 1, "vsync_coalescing enabled");
  CHECK_EQ_I32(st0.commit_calls, 1, "initial commit_calls == 1");
  CHECK_EQ_I32(st0.backing_draw_count, 1, "initial backing_draw_count == 1");
  int32_t metal_presents0 = st0.metal_present_frames;

  /* Inject 100 consecutive high-frequency NSEvent MouseMoves ending INSIDE Increment button (16..176, 56..96). */
  for (int32_t i = 0; i < 100; i++) {
    double x = ((i % 2) == 0) ? 350.0 : (80.0 + (double)(i % 10));
    double y = ((i % 2) == 0) ? 250.0 : 76.0;
    CHECK_EQ_I32(
        prism_macos_host_send_ns_mouse_move(host, x, y, 0),
        PRISM_OK,
        "coalesced NS mouseMoved ok");
  }

  prism_macos_host_stats_t st_mid = prism_macos_host_get_stats(host);
  prism_frame_stats_t fst_mid;
  CHECK_EQ_I32(prism_macos_host_get_frame_stats(host, &fst_mid), PRISM_OK, "frame stats mid");
  CHECK_EQ_I32(st_mid.ns_mouse_events_handled, 100, "100 NS mouse events handled");
  CHECK_EQ_I32(st_mid.coalesced_input_events, 100, "100 coalesced input events");
  CHECK_EQ_I32(st_mid.commit_calls, st0.commit_calls, "0 frame commits during 100 coalesced moves");
  CHECK_EQ_I32(st_mid.backing_draw_count, st0.backing_draw_count, "0 backing renders during 100 moves");
  CHECK_EQ_I32(fst_mid.frame_seq, fst0.frame_seq, "frame_seq unchanged during 100 moves");
  if (st_mid.active_backend == PRISM_MACOS_BACKEND_METAL) {
    CHECK_EQ_I32(st_mid.metal_present_frames, metal_presents0, "0 Metal presents during 100 moves");
  }

  /* Single VSync tick commits & presents ALL 100 moves in exactly 1 frame. */
  int32_t rendered = 0;
  CHECK_EQ_I32(prism_macos_host_tick_vsync(host, &rendered), PRISM_OK, "tick_vsync ok");
  CHECK_EQ_I32(rendered, 1, "tick_vsync rendered 1 frame");

  prism_macos_host_stats_t st1 = prism_macos_host_get_stats(host);
  prism_frame_stats_t fst1;
  CHECK_EQ_I32(prism_macos_host_get_frame_stats(host, &fst1), PRISM_OK, "frame stats 1");
  CHECK_EQ_I32(st1.commit_calls, st0.commit_calls + 1, "exactly 1 commit for 100 coalesced MouseMoves");
  CHECK_EQ_I32(st1.backing_draw_count, st0.backing_draw_count + 1, "exactly 1 backing draw for 100 moves");
  CHECK_EQ_I32(st1.vsync_frames_rendered, 1, "vsync_frames_rendered == 1");
  CHECK_EQ_I32(fst1.frame_seq, fst0.frame_seq + 1, "frame_seq incremented by 1");
  CHECK_EQ_I32(st1.current_cursor_kind, PRISM_CURSOR_POINTING_HAND, "final hover cursor is PointingHand");
  if (st1.active_backend == PRISM_MACOS_BACKEND_METAL) {
    CHECK_EQ_I32(st1.metal_present_frames, metal_presents0 + 1, "exactly 1 Metal present for 100 moves");
  }

  /* Second idle VSync tick does not re-render. */
  rendered = 1;
  CHECK_EQ_I32(prism_macos_host_tick_vsync(host, &rendered), PRISM_OK, "idle tick_vsync ok");
  CHECK_EQ_I32(rendered, 0, "idle tick_vsync skipped rendering");
  CHECK_EQ_I32(prism_macos_host_get_stats(host).commit_calls, st1.commit_calls, "idle tick 0 commits");

  /* Live Resize while vsync_coalescing == 1 MUST still redraw & present synchronously. */
  int32_t commits_before_lr = prism_macos_host_get_stats(host).commit_calls;
  int32_t sync_tx_before = prism_macos_host_get_stats(host).metal_present_sync_tx_frames;
  CHECK_EQ_I32(prism_macos_host_begin_live_resize(host), PRISM_OK, "begin live resize under vsync");
  CHECK_EQ_I32(prism_macos_host_live_resize_to(host, 520.0, 360.0), PRISM_OK, "live resize under vsync");
  CHECK_EQ_I32(prism_macos_host_end_live_resize(host), PRISM_OK, "end live resize under vsync");
  prism_macos_host_stats_t st_lr = prism_macos_host_get_stats(host);
  CHECK(st_lr.live_resize_sync_frames >= 1, "live resize synchronously rendered despite vsync_coalescing=1");
  CHECK(st_lr.commit_calls > commits_before_lr, "live resize committed immediately");
  if (st_lr.active_backend == PRISM_MACOS_BACKEND_METAL) {
    CHECK(st_lr.metal_present_sync_tx_frames > sync_tx_before,
          "live resize used presentsWithTransaction = YES");
  }

  /* Negative control: disabling vsync_coalescing restores per-event immediate commits. */
  CHECK_EQ_I32(prism_macos_host_set_vsync_coalescing(host, 0), PRISM_OK, "disable vsync coalescing");
  int32_t sync_commits_before = prism_macos_host_get_stats(host).commit_calls;
  for (int32_t i = 0; i < 10; i++) {
    double x = ((i % 2) == 0) ? 350.0 : 40.0;
    CHECK_EQ_I32(prism_macos_host_send_ns_mouse_move(host, x, 20.0, 0), PRISM_OK, "sync mouseMoved ok");
  }
  CHECK_EQ_I32(
      prism_macos_host_get_stats(host).commit_calls,
      sync_commits_before + 10,
      "negative control: vsync_coalescing=0 commits every event (10/10)");

  prism_session_diagnostics_t final_diag;
  prism_macos_host_stats_t final_stats;
  size_t leaked = prism_macos_host_destroy(host, &final_diag, &final_stats);
  CHECK_EQ_I32((int32_t)leaked, 0, "vsync coalescing test leaked 0");
  CHECK_EQ_I32(final_diag.is_strictly_clean, 1, "vsync coalescing strictly clean");
  CHECK_EQ_I32(final_stats.ct_live_count, 0, "vsync ct_live == 0");
  printf("  [ok] m01_macos_vsync_100_mouse_move_coalescing (100 moves -> 1 commit, live_resize_sync=%d)\n",
         final_stats.live_resize_sync_frames);
}

static void test_m01_macos_run_loop_vsync_and_caret_blink_nstimer(void) {
  g_tests_run += 1;
  prism_macos_host_config_t cfg = prism_macos_host_onscreen_config(PRISM_APP_KIND_WORKSPACE);
  cfg.logical_width = 900.0;
  cfg.logical_height = 600.0;
  cfg.scale_factor = 1.0;
  cfg.vsync_coalescing = 1;
  cfg.caret_blink_interval_ms = 50;
  cfg.use_isolated_pasteboard = 1;

  prism_macos_host_t *host = prism_macos_host_create(&cfg);
  CHECK(host != NULL, "run_loop workspace host created");
  if (host == NULL) return;

  CHECK_EQ_I32(prism_macos_host_render_frame(host), PRISM_OK, "workspace initial render");
  /* Focus editor so CaretBlinkTick produces real non-noop micro-damage frames (N-04). */
  CHECK_EQ_I32(
      prism_macos_host_send_workspace_action(host, PRISM_WORKSPACE_ACTION_FOCUS_EDITOR, 0, 0),
      PRISM_OK,
      "focus workspace editor");

  prism_macos_host_stats_t st_before = prism_macos_host_get_stats(host);
  CHECK_EQ_I32(st_before.caret_blink_timer_active, 1, "caret blink NSTimer active");
  CHECK_EQ_I32(st_before.caret_blink_interval_ms, 50, "caret blink interval == 50ms");

  int32_t rc = prism_macos_host_run_loop(host, 3, 5000);
  prism_macos_host_stats_t st_after = prism_macos_host_get_stats(host);

  prism_session_diagnostics_t final_diag;
  prism_macos_host_stats_t final_stats;
  size_t leaked = prism_macos_host_destroy(host, &final_diag, &final_stats);

  CHECK_EQ_I32(rc, PRISM_OK, "prism_macos_host_run_loop completed cleanly");
  CHECK_EQ_I32(st_after.run_loop_timed_out, 0, "run_loop did not time out");
  CHECK(st_after.caret_blink_ticks >= 1, "NSTimer fired >= 1 CaretBlinkTick");
  CHECK(st_after.vsync_ticks_fired >= 1, "VSync driver fired >= 1 tick");
  if (st_after.display_link_available == 1) {
    CHECK(st_after.display_link_ticks >= 1, "CADisplayLink fired >= 1 tick when available");
    CHECK_EQ_I32(st_after.fallback_timer_ticks, 0, "CADisplayLink ready -> 0 fallback timer ticks");
  }
  CHECK(st_after.vsync_frames_rendered >= 3, "VSync RunLoop rendered >= 3 coalesced frames");
  CHECK(st_after.commit_calls - st_before.commit_calls >= 3, "at least 3 commits during run_loop");
  CHECK(st_after.backing_draw_count - st_before.backing_draw_count >= 1,
        "focused editor blink produced >= 1 real non-noop micro-damage redraw");
  CHECK_EQ_I32((int32_t)leaked, 0, "run_loop test leaked 0");
  CHECK_EQ_I32(final_stats.caret_blink_timer_active, 0, "caret blink timer invalidated on destroy");
  CHECK_EQ_I32(final_diag.is_strictly_clean, 1, "run_loop workspace strictly clean");
  CHECK_EQ_I32(final_stats.ct_live_count, 0, "run_loop ct_live == 0");
  CHECK_EQ_I32(final_stats.a11y_element_live_count, 0, "run_loop a11y_live == 0");
  CHECK_EQ_I32(final_stats.menu_live_node_count, 0, "run_loop menu_live == 0");
  printf("  [ok] m01_macos_run_loop_vsync_and_blink (dl_api=%d dl_ticks=%d fb_ticks=%d blink_ticks=%d frames=%d draws=%d)\n",
         final_stats.display_link_available,
         final_stats.display_link_ticks,
         final_stats.fallback_timer_ticks,
         final_stats.caret_blink_ticks,
         final_stats.vsync_frames_rendered,
         st_after.backing_draw_count - st_before.backing_draw_count);
}

static void test_m01_macos_post_onscreen_headless_compatibility(void) {
  g_tests_run += 1;
  prism_macos_host_config_t cfg = prism_macos_host_default_config(PRISM_APP_KIND_COUNTER);
  prism_macos_host_t *host = prism_macos_host_create(&cfg);
  CHECK(host != NULL, "headless host after onscreen tests created");
  if (host == NULL) return;

  prism_macos_host_stats_t st = prism_macos_host_get_stats(host);
  CHECK_EQ_I32((int32_t)st.window_mode, (int32_t)PRISM_MACOS_WINDOW_MODE_HEADLESS, "default config HEADLESS");
  CHECK_EQ_I32(st.nswindow_is_visible, 0, "headless NSWindow stays invisible");
  CHECK_EQ_I32(st.metal_layer_attached, 0, "headless has no CAMetalLayer");
  CHECK_EQ_I32(st.vsync_coalescing_enabled, 0, "headless vsync_coalescing == 0");
  CHECK_EQ_I32(st.caret_blink_timer_active, 0, "headless blink timer inactive");

  CHECK_EQ_I32(prism_macos_host_render_frame(host), PRISM_OK, "headless render 0");
  CHECK_EQ_I32(prism_macos_host_send_ns_mouse_move(host, 40.0, 20.0, 0), PRISM_OK, "headless sync move");
  CHECK_EQ_I32(prism_macos_host_get_stats(host).commit_calls, 2, "headless commits immediately");

  prism_session_diagnostics_t final_diag;
  prism_macos_host_stats_t final_stats;
  size_t leaked = prism_macos_host_destroy(host, &final_diag, &final_stats);
  CHECK_EQ_I32((int32_t)leaked, 0, "post-onscreen headless leaked 0");
  CHECK_EQ_I32(final_diag.is_strictly_clean, 1, "post-onscreen headless strictly clean");
  printf("  [ok] m01_macos_post_onscreen_headless_compatibility (visible=0 sync=1 clean=1)\n");
}

static double avg_region_luminance(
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
  double sum = 0.0;
  int64_t count = 0;
  for (int32_t y = y0; y < y1; y++) {
    for (int32_t x = x0; x < x1; x++) {
      uint8_t px[4];
      sample_pixel(rgba, width, height, x, y, px);
      sum += (double)px[0] * 0.299 + (double)px[1] * 0.587 + (double)px[2] * 0.114;
      count++;
    }
  }
  return count > 0 ? (sum / (double)count) : 0.0;
}

static void test_m01_macos_workspace_phase2_showcase_pixels_and_interactions(
    prism_macos_backend_t backend,
    const char *label) {
  g_tests_run += 1;
  prism_macos_host_config_t cfg = prism_macos_host_default_config(PRISM_APP_KIND_WORKSPACE);
  cfg.logical_width = 1000.0;
  cfg.logical_height = 600.0;
  cfg.scale_factor = 1.0;
  cfg.requested_backend = backend;

  prism_macos_host_t *host = prism_macos_host_create(&cfg);
  CHECK(host != NULL, "workspace showcase host create");

  /* Register WORKSPACE_SHOWCASE_IMAGE_ID (1001) with vivid magenta 16x16 RGBA8 texture. */
  uint8_t img_rgba[16 * 16 * 4];
  for (int i = 0; i < 16 * 16; i++) {
    img_rgba[i * 4 + 0] = 236;
    img_rgba[i * 4 + 1] = 36;
    img_rgba[i * 4 + 2] = 164;
    img_rgba[i * 4 + 3] = 255;
  }
  CHECK_EQ_I32(
      prism_macos_host_register_image_rgba8_with_id(host, 1001, 16, 16, img_rgba, 16 * 4),
      PRISM_OK,
      "register WORKSPACE_SHOWCASE_IMAGE_ID=1001");
  CHECK_EQ_I32((int32_t)prism_macos_host_image_live_count(host), 1, "image_live == 1 after register");

  CHECK_EQ_I32(prism_macos_host_render_frame(host), PRISM_OK, "workspace showcase frame 0");
  int32_t pw = 0, ph = 0;
  prism_macos_host_get_physical_size(host, &pw, &ph);
  CHECK_EQ_I32(pw, 1000, "workspace physical width 1000");
  CHECK_EQ_I32(ph, 600, "workspace physical height 600");
  size_t fb_bytes = (size_t)pw * (size_t)ph * 4U;
  uint8_t *fb_base = (uint8_t *)malloc(fb_bytes);
  uint8_t *fb_overlay = (uint8_t *)malloc(fb_bytes);
  CHECK(fb_base != NULL && fb_overlay != NULL, "alloc showcase pixel buffers");
  CHECK_EQ_I32(prism_macos_host_read_pixels(host, fb_base, fb_bytes), PRISM_OK, "read frame 0 pixels");

  /* 1. Linear gradient toolbar: left gap (324, 18) cool sky-blue vs right open (940, 18) warm peach. */
  uint8_t grad_l[4], grad_r[4];
  sample_pixel(fb_base, pw, ph, 324, 18, grad_l);
  sample_pixel(fb_base, pw, ph, 940, 18, grad_r);
  CHECK((int)grad_l[2] - (int)grad_l[0] >= 12, "toolbar linear gradient left is cool blue");
  CHECK((int)grad_r[0] - (int)grad_r[2] >= 18, "toolbar linear gradient right is warm peach");

  /* 2. Radial gradient badge (520..548, 4..32): bright gold center (534, 18) vs amber rim (545, 18). */
  uint8_t rad_c[4], rad_o[4];
  sample_pixel(fb_base, pw, ph, 534, 18, rad_c);
  sample_pixel(fb_base, pw, ph, 545, 18, rad_o);
  CHECK(rad_c[0] >= 225 && rad_c[1] >= 200 && rad_c[2] >= 90, "radial badge center is bright gold");
  CHECK((int)rad_o[0] - (int)rad_o[2] >= 70 && (int)rad_c[1] - (int)rad_o[1] >= 55,
        "radial badge outer ring transitions to darker amber");

  /* 3. Bezier vector icon (556..584, 4..32): Prism blue center (570, 18), outside corner (557, 5) uncolored. */
  uint8_t icon_c[4], icon_out[4];
  sample_pixel(fb_base, pw, ph, 570, 18, icon_c);
  sample_pixel(fb_base, pw, ph, 557, 5, icon_out);
  CHECK(icon_c[2] >= 180 && (int)icon_c[2] - (int)icon_c[0] >= 100, "bezier icon center is Prism blue");
  CHECK(icon_out[0] >= 200 && icon_out[1] >= 200, "bezier icon outer corner preserves toolbar gradient");

  /* 4. PushClipPath chart card (592..680, 4..32): emerald inside arch, zero bleed at corners outside arch. */
  uint8_t chart_in[4], chart_tl[4], chart_tr[4];
  sample_pixel(fb_base, pw, ph, 636, 29, chart_in);
  sample_pixel(fb_base, pw, ph, 595, 7, chart_tl);
  sample_pixel(fb_base, pw, ph, 677, 7, chart_tr);
  CHECK(chart_in[1] >= 140 && (int)chart_in[1] - (int)chart_in[0] >= 80,
        "PushClipPath chart interior draws emerald area fill");
  CHECK(chart_tl[0] >= 225 && chart_tl[1] >= 225 && chart_tl[2] >= 225,
        "PushClipPath top-left outside arch has zero emerald bleed");
  CHECK(chart_tr[0] >= 225 && chart_tr[1] >= 225 && chart_tr[2] >= 225,
        "PushClipPath top-right outside arch has zero emerald bleed");
  int32_t sparkline_px = 0;
  for (int32_t y = 8; y < 30; y++) {
    for (int32_t x = 602; x < 672; x++) {
      uint8_t p[4];
      sample_pixel(fb_base, pw, ph, x, y, p);
      if (p[2] >= 100 && p[1] <= 110 && p[0] <= 80) {
        sparkline_px++;
      }
    }
  }
  CHECK(sparkline_px >= 12, "PushClipPath chart renders indigo Bezier sparkline stroke");

  /* 5. Registered ImageVisual slot (688..716, 4..32): vivid magenta center (702, 18). */
  uint8_t img_px[4];
  sample_pixel(fb_base, pw, ph, 702, 18, img_px);
  CHECK(img_px[0] >= 200 && img_px[1] <= 70 && img_px[2] >= 130,
        "registered WORKSPACE_SHOWCASE_IMAGE_ID rendered into toolbar image slot");
  prism_macos_host_stats_t st0 = prism_macos_host_get_stats(host);
  CHECK(st0.image_draw_calls >= 1, "image_draw_calls >= 1");

  /* 6. Hover Tooltip on Modal button (276, 18): visible @layout text + blurred drop shadow + close cleanup. */
  CHECK_EQ_I32(prism_macos_host_send_ns_mouse_move(host, 276.0, 18.0, 0), PRISM_OK, "hover Modal button");
  CHECK(prism_macos_host_find_drawn_text_id_ascii(host, "Open confirm dialog (Cmd+Shift+M)") > 0,
        "Tooltip visible text drawn on hover");
  CHECK_EQ_I32(prism_macos_host_read_pixels(host, fb_overlay, fb_bytes), PRISM_OK, "read tooltip pixels");
  uint8_t tip_body[4];
  sample_pixel(fb_overlay, pw, ph, 450, 52, tip_body);
  CHECK(tip_body[0] <= 75 && tip_body[1] <= 80 && tip_body[2] <= 90,
        "Tooltip dark panel rasterized below Modal button");
  double tip_sh_before = avg_region_luminance(fb_base, pw, ph, 244, 68, 456, 75);
  double tip_sh_after = avg_region_luminance(fb_overlay, pw, ph, 244, 68, 456, 75);
  CHECK(tip_sh_after < tip_sh_before - 3.0, "Tooltip soft blurred BoxShadow darkens pixels below panel");

  /* Move away -> Tooltip closes and shaped text is retired. */
  CHECK_EQ_I32(prism_macos_host_send_ns_mouse_move(host, 10.0, 10.0, 0), PRISM_OK, "leave Modal button");
  CHECK(prism_macos_host_find_drawn_text_id_ascii(host, "Open confirm dialog (Cmd+Shift+M)") <= 0,
        "Tooltip text retired after hover leave");

  /* 7. Visible-text ContextMenu with soft blurred BoxShadow & close cleanup. */
  CHECK_EQ_I32(
      prism_macos_host_send_ns_mouse_down(host, 400.0, 140.0, PRISM_MOUSE_BUTTON_RIGHT, 1, 0),
      PRISM_OK,
      "right-click open ContextMenu");
  prism_workspace_snapshot_t snap;
  memset(&snap, 0, sizeof(snap));
  CHECK_EQ_I32(prism_macos_host_query_workspace_snapshot(host, &snap), PRISM_OK, "snap ctx open");
  CHECK_EQ_I32(snap.context_menu_open, 1, "context_menu_open == 1");
  int32_t pin_text_id = prism_macos_host_find_drawn_text_id_ascii(host, "Pin Active Row");
  CHECK(pin_text_id > 0, "menu drew Pin Active Row");
  CHECK(prism_macos_host_find_drawn_text_id_ascii(host, "Cmd+P") > 0, "menu drew Cmd+P");
  CHECK(prism_macos_host_find_drawn_text_id_ascii(host, "Open Confirm Dialog") > 0, "menu drew Open Confirm Dialog");
  CHECK(prism_macos_host_find_drawn_text_id_ascii(host, "Reset Split Pane") > 0, "menu drew Reset Split Pane");
  CHECK_EQ_I32(
      prism_macos_host_send_ns_mouse_up(host, 400.0, 140.0, PRISM_MOUSE_BUTTON_RIGHT, 1, 0),
      PRISM_OK,
      "right-click up ContextMenu");
  CHECK_EQ_I32(prism_macos_host_read_pixels(host, fb_overlay, fb_bytes), PRISM_OK, "read menu pixels");
  double menu_sh_before = avg_region_luminance(fb_base, pw, ph, 412, 244, 570, 253);
  double menu_sh_after = avg_region_luminance(fb_overlay, pw, ph, 412, 244, 570, 253);
  CHECK(menu_sh_after < menu_sh_before - 3.0, "ContextMenu soft blurred BoxShadow darkens pixels below panel");

  /* Click first item to close ContextMenu and verify text retirement. */
  CHECK_EQ_I32(
      prism_macos_host_send_ns_mouse_down(host, 420.0, 156.0, PRISM_MOUSE_BUTTON_LEFT, 1, 0),
      PRISM_OK,
      "click Pin Active Row down");
  CHECK(prism_macos_host_last_retired_contains(host, pin_text_id),
        "ContextMenu Pin Active Row shaped text retired on close");
  CHECK_EQ_I32(
      prism_macos_host_send_ns_mouse_up(host, 420.0, 156.0, PRISM_MOUSE_BUTTON_LEFT, 1, 0),
      PRISM_OK,
      "click Pin Active Row up");
  CHECK_EQ_I32(prism_macos_host_query_workspace_snapshot(host, &snap), PRISM_OK, "snap ctx closed");
  CHECK_EQ_I32(snap.context_menu_open, 0, "context_menu_open == 0");
  CHECK(prism_macos_host_find_drawn_text_id_ascii(host, "Pin Active Row") <= 0,
        "ContextMenu text retired after close");

  /* 8. Modal Confirm Dialog blurred shadow & visible text. */
  CHECK_EQ_I32(
      prism_macos_host_send_workspace_action(host, PRISM_WORKSPACE_ACTION_OPEN_MODAL, 0, 0),
      PRISM_OK,
      "open modal dialog");
  CHECK(prism_macos_host_find_drawn_text_id_ascii(host, "Confirm Dialog") > 0, "modal drew Confirm Dialog");
  CHECK(prism_macos_host_find_drawn_text_id_ascii(host, "Confirm") > 0, "modal drew Confirm");
  CHECK(prism_macos_host_find_drawn_text_id_ascii(host, "Cancel") > 0, "modal drew Cancel");
  CHECK_EQ_I32(prism_macos_host_read_pixels(host, fb_overlay, fb_bytes), PRISM_OK, "read modal pixels");
  double modal_scrim_lum = avg_region_luminance(fb_overlay, pw, ph, 70, 378, 170, 386);
  double modal_sh_lum = avg_region_luminance(fb_overlay, pw, ph, 360, 378, 640, 386);
  CHECK(modal_sh_lum < modal_scrim_lum - 3.0, "Modal soft blurred BoxShadow darkens scrim below dialog");
  CHECK_EQ_I32(
      prism_macos_host_send_workspace_action(host, PRISM_WORKSPACE_ACTION_CLOSE_MODAL, 0, 0),
      PRISM_OK,
      "close modal dialog");

  /* 9. Editor horizontal internal scroll, double-click word selection, and multi-line vertical scroll. */
  CHECK_EQ_I32(
      prism_macos_host_send_workspace_action(host, PRISM_WORKSPACE_ACTION_FOCUS_EDITOR, 0, 0),
      PRISM_OK,
      "focus editor row 0");
  const uint16_t u16_end[1] = {0xF72B};
  const uint16_t u16_home[1] = {0xF729};
  const uint16_t u16_ret[1] = {0x000D};
  CHECK_EQ_I32(prism_macos_host_send_ns_key_down(host, 0x77, u16_end, 1, u16_end, 1, 0, 0), PRISM_OK, "End row 0");
  const char *long_tail = " alpha_word 0123456789abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ";
  uint16_t u16_tail[96];
  int32_t tail_len = (int32_t)strlen(long_tail);
  for (int32_t i = 0; i < tail_len; i++) {
    u16_tail[i] = (uint16_t)(unsigned char)long_tail[i];
  }
  CHECK_EQ_I32(
      prism_macos_host_ime_insert_text(host, u16_tail, tail_len, PRISM_IME_NO_REPLACEMENT, 0),
      PRISM_OK,
      "insert long text for horizontal internal scroll");
  CHECK_EQ_I32(prism_macos_host_query_workspace_snapshot(host, &snap), PRISM_OK, "snap row 0 hscroll");
  prism_ime_rect_result_t ime_r;
  memset(&ime_r, 0, sizeof(ime_r));
  CHECK_EQ_I32(
      prism_macos_host_query_ime_rect_for_range(host, snap.editor_sel_end, 0, &ime_r),
      PRISM_OK,
      "query ime rect hscroll");
  CHECK(ime_r.valid == 1 && ime_r.world_rect.x >= 318.0 &&
            ime_r.world_rect.x + ime_r.world_rect.width <= 670.0,
        "row 0 horizontal internal scroll keeps caret inside editor box [318, 670]");

  /* Home + double-click "Hello" selects [0, 5]. */
  CHECK_EQ_I32(prism_macos_host_send_ns_key_down(host, 0x73, u16_home, 1, u16_home, 1, 0, 0), PRISM_OK, "Home row 0");
  CHECK_EQ_I32(prism_macos_host_query_ime_rect_for_range(host, 2, 0, &ime_r), PRISM_OK, "query Hello offset 2");
  double dbl_x = ime_r.world_rect.x + 2.0;
  double dbl_y = ime_r.world_rect.y + 6.0;
  CHECK_EQ_I32(
      prism_macos_host_send_ns_mouse_down(host, dbl_x, dbl_y, PRISM_MOUSE_BUTTON_LEFT, 2, 0),
      PRISM_OK,
      "double-click down Hello");
  CHECK_EQ_I32(
      prism_macos_host_send_ns_mouse_up(host, dbl_x, dbl_y, PRISM_MOUSE_BUTTON_LEFT, 2, 0),
      PRISM_OK,
      "double-click up Hello");
  CHECK_EQ_I32(prism_macos_host_query_workspace_snapshot(host, &snap), PRISM_OK, "snap post dbl-click");
  CHECK_EQ_I32(snap.editor_sel_start, 0, "double-click sel_start == 0");
  CHECK_EQ_I32(snap.editor_sel_end, 5, "double-click sel_end == 5");

  /* Multi-line editor row 2: Return inserts newline + vertical internal scroll keeps caret inside [136, 172]. */
  CHECK_EQ_I32(
      prism_macos_host_send_workspace_action(host, PRISM_WORKSPACE_ACTION_FOCUS_EDITOR, 2, 0),
      PRISM_OK,
      "focus multi-line editor row 2");
  CHECK_EQ_I32(prism_macos_host_query_workspace_snapshot(host, &snap), PRISM_OK, "snap row 2");
  CHECK_EQ_I32(snap.active_row_key, 2, "active_row_key == 2");
  int32_t row2_len_before = snap.editor_text_utf16_len;
  CHECK_EQ_I32(prism_macos_host_send_ns_key_down(host, 0x24, u16_ret, 1, u16_ret, 1, 0, 0), PRISM_OK, "Return row 2");
  const uint16_t u16_line4[5] = {'L', 'i', 'n', 'e', '4'};
  CHECK_EQ_I32(
      prism_macos_host_ime_insert_text(host, u16_line4, 5, PRISM_IME_NO_REPLACEMENT, 0),
      PRISM_OK,
      "insert Line4 in multi-line row 2");
  CHECK_EQ_I32(prism_macos_host_query_workspace_snapshot(host, &snap), PRISM_OK, "snap row 2 after newline");
  CHECK(snap.editor_text_utf16_len >= row2_len_before + 6, "multi-line row 2 inserted newline + Line4");
  CHECK_EQ_I32(
      prism_macos_host_query_ime_rect_for_range(host, snap.editor_sel_end, 0, &ime_r),
      PRISM_OK,
      "query ime rect vscroll");
  CHECK(ime_r.valid == 1 && ime_r.world_rect.y >= 136.0 &&
            ime_r.world_rect.y + ime_r.world_rect.height <= 172.0,
        "row 2 vertical internal scroll keeps caret inside editor box [136, 172]");

  /* 10. Destroy and verify 100% resource zeroing. */
  free(fb_base);
  free(fb_overlay);
  prism_session_diagnostics_t final_diag;
  prism_macos_host_stats_t final_stats;
  memset(&final_diag, 0, sizeof(final_diag));
  memset(&final_stats, 0, sizeof(final_stats));
  size_t leaked = prism_macos_host_destroy(host, &final_diag, &final_stats);
  CHECK_EQ_I32((int32_t)leaked, 0, "workspace showcase leaked == 0");
  CHECK_EQ_I32(final_diag.is_window_strictly_clean, 1, "workspace showcase window strictly clean");
  CHECK_EQ_I32(final_stats.ct_live_count, 0, "workspace showcase ct_live == 0");
  CHECK_EQ_I32(final_stats.ct_retain_anomalies, 0, "workspace showcase ct_retain_anomalies == 0");
  CHECK_EQ_I32(final_stats.image_live_count, 0, "workspace showcase image_live == 0");
  CHECK_EQ_I32(prism_macos_host_global_image_live_count(), 0, "global image_live == 0");
  CHECK_EQ_I32(prism_macos_host_global_cg_image_live_count(), 0, "global cg_image_live == 0");
  CHECK_EQ_I32(final_stats.a11y_global_element_live_count, 0, "a11y_live == 0");
  CHECK_EQ_I32(final_stats.menu_global_live_count, 0, "menu_live == 0");
  CHECK_EQ_I32(prism_bridge_runtime_is_clean(), 1, "runtime_clean == 1");
  printf("  [ok] m01_macos_workspace_phase2_showcase_pixels_and_interactions[%s] (grad+radial+bezier+clippath+image+shadows+tooltip+menu+editor_hv_dblclick clean=1)\n",
         label);
}

static void test_p2_1_macos_other_mouse_side_buttons_back_forward_middle(void) {
  g_tests_run += 1;
  prism_macos_host_config_t cfg = prism_macos_host_default_config(PRISM_APP_KIND_WORKSPACE);
  cfg.logical_width = 640.0;
  cfg.logical_height = 420.0;
  cfg.scale_factor = 1.0;

  prism_macos_host_t *host = prism_macos_host_create(&cfg);
  CHECK(host != NULL, "p2_1 side buttons host create");
  CHECK_EQ_I32(prism_macos_host_render_frame(host), PRISM_OK, "p2_1 initial render");

  /* 1. Side button BACK (buttonNumber == 3): down -> drag -> up */
  int32_t back_mods = PRISM_MODIFIER_SHIFT | PRISM_MODIFIER_META;
  CHECK_EQ_I32(
      prism_macos_host_send_ns_mouse_down(host, 123.0, 77.0, PRISM_MOUSE_BUTTON_BACK, 2, back_mods),
      PRISM_OK,
      "send BACK down");
  prism_macos_host_stats_t st = prism_macos_host_get_stats(host);
  CHECK_EQ_I32(st.last_mouse_button, PRISM_MOUSE_BUTTON_BACK, "BACK down mapped to BACK");
  CHECK_EQ_I32(st.ns_back_button_events_handled, 1, "BACK events == 1 after down");
  CHECK_EQ_I32(st.ns_forward_button_events_handled, 0, "FORWARD events still 0");
  CHECK_EQ_I32(st.ns_middle_button_events_handled, 0, "MIDDLE events still 0");
  CHECK_EQ_I32(st.last_mouse_click_count, 2, "BACK down clickCount == 2");
  CHECK_EQ_I32(st.last_mouse_modifiers, back_mods, "BACK down modifiers preserved");
  CHECK(fabs(st.last_mouse_logical_x - 123.0) < 1.0 && fabs(st.last_mouse_logical_y - 77.0) < 1.0,
        "BACK down flipped view coords match (123, 77)");

  CHECK_EQ_I32(
      prism_macos_host_send_ns_mouse_drag(host, 145.0, 91.0, PRISM_MOUSE_BUTTON_BACK, back_mods),
      PRISM_OK,
      "send BACK drag");
  st = prism_macos_host_get_stats(host);
  CHECK_EQ_I32(st.last_mouse_button, PRISM_MOUSE_BUTTON_BACK, "BACK drag button == BACK");
  CHECK_EQ_I32(st.ns_other_mouse_drag_events_handled, 1, "otherMouseDragged count == 1");
  CHECK(fabs(st.last_mouse_logical_x - 145.0) < 1.0 && fabs(st.last_mouse_logical_y - 91.0) < 1.0,
        "BACK drag flipped view coords match (145, 91)");

  CHECK_EQ_I32(
      prism_macos_host_send_ns_mouse_up(host, 145.0, 91.0, PRISM_MOUSE_BUTTON_BACK, 2, back_mods),
      PRISM_OK,
      "send BACK up");
  st = prism_macos_host_get_stats(host);
  CHECK_EQ_I32(st.last_mouse_button, PRISM_MOUSE_BUTTON_BACK, "BACK up mapped to BACK");
  CHECK_EQ_I32(st.ns_back_button_events_handled, 2, "BACK events == 2 after up");
  CHECK_EQ_I32(st.last_mouse_click_count, 2, "BACK up clickCount == 2");

  /* 2. Side button FORWARD (buttonNumber == 4): down -> drag -> up */
  int32_t fwd_mods = PRISM_MODIFIER_ALT;
  CHECK_EQ_I32(
      prism_macos_host_send_ns_mouse_down(
          host, 260.0, 150.0, PRISM_MOUSE_BUTTON_FORWARD, 1, fwd_mods),
      PRISM_OK,
      "send FORWARD down");
  st = prism_macos_host_get_stats(host);
  CHECK_EQ_I32(st.last_mouse_button, PRISM_MOUSE_BUTTON_FORWARD, "FORWARD down mapped to FORWARD");
  CHECK_EQ_I32(st.ns_forward_button_events_handled, 1, "FORWARD events == 1 after down");
  CHECK_EQ_I32(st.last_mouse_modifiers, fwd_mods, "FORWARD down modifiers preserved");
  CHECK(fabs(st.last_mouse_logical_x - 260.0) < 1.0 && fabs(st.last_mouse_logical_y - 150.0) < 1.0,
        "FORWARD down flipped view coords match (260, 150)");

  CHECK_EQ_I32(
      prism_macos_host_send_ns_mouse_drag(host, 275.0, 165.0, PRISM_MOUSE_BUTTON_FORWARD, fwd_mods),
      PRISM_OK,
      "send FORWARD drag");
  st = prism_macos_host_get_stats(host);
  CHECK_EQ_I32(st.last_mouse_button, PRISM_MOUSE_BUTTON_FORWARD, "FORWARD drag button == FORWARD");
  CHECK_EQ_I32(st.ns_other_mouse_drag_events_handled, 2, "otherMouseDragged count == 2");

  CHECK_EQ_I32(
      prism_macos_host_send_ns_mouse_up(
          host, 275.0, 165.0, PRISM_MOUSE_BUTTON_FORWARD, 1, fwd_mods),
      PRISM_OK,
      "send FORWARD up");
  st = prism_macos_host_get_stats(host);
  CHECK_EQ_I32(st.last_mouse_button, PRISM_MOUSE_BUTTON_FORWARD, "FORWARD up mapped to FORWARD");
  CHECK_EQ_I32(st.ns_forward_button_events_handled, 2, "FORWARD events == 2 after up");

  /* 3. Middle button (buttonNumber == 2): down -> up */
  CHECK_EQ_I32(
      prism_macos_host_send_ns_mouse_down(host, 310.0, 200.0, PRISM_MOUSE_BUTTON_MIDDLE, 1, 0),
      PRISM_OK,
      "send MIDDLE down");
  CHECK_EQ_I32(
      prism_macos_host_send_ns_mouse_up(host, 310.0, 200.0, PRISM_MOUSE_BUTTON_MIDDLE, 1, 0),
      PRISM_OK,
      "send MIDDLE up");
  st = prism_macos_host_get_stats(host);
  CHECK_EQ_I32(st.last_mouse_button, PRISM_MOUSE_BUTTON_MIDDLE, "MIDDLE mapped to MIDDLE");
  CHECK_EQ_I32(st.ns_middle_button_events_handled, 2, "MIDDLE events == 2");

  /* 4. Unmapped auxiliary button (buttonNumber == 5) via genuine CGEvent -> fallback to MIDDLE */
  @autoreleasepool {
    NSView *view = prism_macos_host_get_nsview(host);
    CHECK(view != nil, "p2_1 host NSView non-nil");
    CGEventRef cg_down =
        CGEventCreateMouseEvent(NULL, kCGEventOtherMouseDown, CGPointMake(100.0, 100.0), (CGMouseButton)5);
    CHECK(cg_down != NULL, "create CGEvent buttonNumber=5 down");
    CGEventSetIntegerValueField(cg_down, kCGMouseEventButtonNumber, 5);
    NSEvent *ev_down = [NSEvent eventWithCGEvent:cg_down];
    CFRelease(cg_down);
    CHECK(ev_down != nil && [ev_down buttonNumber] == 5, "NSEvent buttonNumber == 5 down");
    [view otherMouseDown:ev_down];

    CGEventRef cg_up =
        CGEventCreateMouseEvent(NULL, kCGEventOtherMouseUp, CGPointMake(100.0, 100.0), (CGMouseButton)5);
    CHECK(cg_up != NULL, "create CGEvent buttonNumber=5 up");
    CGEventSetIntegerValueField(cg_up, kCGMouseEventButtonNumber, 5);
    NSEvent *ev_up = [NSEvent eventWithCGEvent:cg_up];
    CFRelease(cg_up);
    CHECK(ev_up != nil && [ev_up buttonNumber] == 5, "NSEvent buttonNumber == 5 up");
    [view otherMouseUp:ev_up];
  }
  st = prism_macos_host_get_stats(host);
  CHECK_EQ_I32(st.last_mouse_button, PRISM_MOUSE_BUTTON_MIDDLE, "buttonNumber 5 falls back to MIDDLE");
  CHECK_EQ_I32(st.ns_middle_button_events_handled, 4, "MIDDLE events == 4 after buttonNumber 5");
  CHECK_EQ_I32(st.ns_back_button_events_handled, 2, "BACK events unchanged at 2");
  CHECK_EQ_I32(st.ns_forward_button_events_handled, 2, "FORWARD events unchanged at 2");

  prism_session_diagnostics_t diag;
  prism_macos_host_stats_t final_stats;
  size_t leaked = prism_macos_host_destroy(host, &diag, &final_stats);
  CHECK_EQ_I32((int32_t)leaked, 0, "p2_1 pool leaked == 0");
  CHECK_EQ_I32(diag.is_window_strictly_clean, 1, "p2_1 window strictly clean");
  CHECK_EQ_I32(final_stats.ct_live_count, 0, "p2_1 ct_live == 0");
  CHECK_EQ_I32(final_stats.a11y_global_element_live_count, 0, "p2_1 a11y_live == 0");
  CHECK_EQ_I32(final_stats.menu_global_live_count, 0, "p2_1 menu_live == 0");
  CHECK_EQ_I32(prism_bridge_runtime_is_clean(), 1, "p2_1 runtime_clean == 1");
  printf("  [ok] p2_1_macos_other_mouse_side_buttons_back_forward_middle (back=2 forward=2 middle=4 drags=2 clean=1)\n");
}

/* ---- Test 61 (M-01.2 REQ-01): macOS keyDown: -> NSTextInputContext & Option+<key> chars ---- */

static void test_m01_2_macos_keydown_ime_input_context_and_option_chars(void) {
  g_tests_run += 1;

  prism_macos_host_config_t cfg = prism_macos_host_default_config(PRISM_APP_KIND_WORKSPACE);
  cfg.logical_width = 960.0;
  cfg.logical_height = 700.0;
  cfg.scale_factor = 1.0;
  cfg.use_isolated_pasteboard = 1;

  prism_macos_host_t *host = prism_macos_host_create(&cfg);
  CHECK(host != NULL, "m01_2 keydown ime host created");
  if (host == NULL) return;
  CHECK_EQ_I32(prism_macos_host_render_frame(host), PRISM_OK, "m01_2 frame 0 ok");

  /* 0. No focused editor: keyDown: bypasses inputContext; Option+p carries printable UTF-16 text while Cmd/Ctrl+p suppress text (N-01) */
  const uint16_t k_pi[1] = {0x03C0U};
  const uint16_t k_p[1] = {'p'};
  CHECK_EQ_I32(
      prism_macos_host_send_ns_key_down(host, 0x23, k_pi, 1, k_p, 1, PRISM_MODIFIER_ALT, 0),
      PRISM_OK,
      "m01_2 unfocused Option+p ok");
  prism_macos_host_stats_t st_unfoc = prism_macos_host_get_stats(host);
  CHECK_EQ_I32(st_unfoc.ns_ime_keydown_routed_count, 0,
               "m01_2 unfocused Option+p bypassed NSTextInputContext");
  CHECK_EQ_I32(st_unfoc.ns_key_events_handled, 1, "m01_2 unfocused Option+p dispatched key event");
  CHECK_EQ_I32(st_unfoc.last_key_event_tag, PRISM_KEY_CODE_CHAR, "m01_2 unfocused Option+p tag == CHAR");
  CHECK_EQ_I32(st_unfoc.last_key_event_mods, PRISM_MODIFIER_ALT, "m01_2 unfocused Option+p mods == ALT");
  CHECK_EQ_I32(st_unfoc.last_key_event_text_len, 1,
               "m01_2 macos_dispatch_ns_key_event allows Option+<key> printable text payload");
  CHECK_EQ_I32((int32_t)st_unfoc.last_key_event_first_utf16, 0x03C0,
               "m01_2 unfocused Option+p text payload == U+03C0 ('π')");

  CHECK_EQ_I32(
      prism_macos_host_send_ns_key_down(host, 0x23, k_p, 1, k_p, 1, PRISM_MODIFIER_META, 0),
      PRISM_OK,
      "m01_2 unfocused Cmd+p ok");
  CHECK_EQ_I32(prism_macos_host_get_stats(host).last_key_event_text_len, 0,
               "m01_2 Cmd+p suppresses text payload");
  CHECK_EQ_I32(
      prism_macos_host_send_ns_key_down(host, 0x23, k_p, 1, k_p, 1, PRISM_MODIFIER_CTRL, 0),
      PRISM_OK,
      "m01_2 unfocused Ctrl+p ok");
  CHECK_EQ_I32(prism_macos_host_get_stats(host).last_key_event_text_len, 0,
               "m01_2 Ctrl+p suppresses text payload");

  /* Focus row 0 editor ("Hello") */
  CHECK_EQ_I32(
      prism_macos_host_send_workspace_action(host, PRISM_WORKSPACE_ACTION_FOCUS_EDITOR, 0, 0),
      PRISM_OK,
      "m01_2 focus editor-row-0");

  prism_macos_host_stats_t st0 = prism_macos_host_get_stats(host);
  prism_workspace_snapshot_t snap;
  CHECK_EQ_I32(prism_macos_host_query_workspace_snapshot(host, &snap), PRISM_OK, "m01_2 initial snap");
  CHECK(u16_equals_ascii(snap.editor_text_utf16, snap.editor_text_utf16_len, "Hello"),
        "m01_2 initial text == 'Hello'");

  /* 1. Real NSEvent keyDown: for 'x' on focused editor must route via inputContext -> insertText: without double insert */
  const uint16_t k_x[1] = {'x'};
  CHECK_EQ_I32(
      prism_macos_host_send_ns_key_down(host, 0x07, k_x, 1, k_x, 1, 0, 0),
      PRISM_OK,
      "m01_2 keyDown 'x' ok");
  prism_macos_host_stats_t st1 = prism_macos_host_get_stats(host);
  CHECK_EQ_I32(st1.ns_ime_keydown_routed_count, st0.ns_ime_keydown_routed_count + 1,
               "m01_2 keyDown 'x' routed to NSTextInputContext");
  CHECK_EQ_I32(st1.ns_ime_events_handled, st0.ns_ime_events_handled + 1,
               "m01_2 keyDown 'x' routed through NSTextInputContext -> insertText:");
  CHECK_EQ_I32(st1.ns_key_events_handled, st0.ns_key_events_handled,
               "m01_2 keyDown 'x' did NOT double-dispatch macos_dispatch_ns_key_event");
  CHECK_EQ_I32(prism_macos_host_query_workspace_snapshot(host, &snap), PRISM_OK, "m01_2 snap after 'x'");
  CHECK(u16_equals_ascii(snap.editor_text_utf16, snap.editor_text_utf16_len, "Hellox"),
        "m01_2 editor text == 'Hellox' (no duplicate insertion)");

  /* 2. Option+<key> printable character ('π' U+03C0) via keyDown: -> inputContext -> insertText: */
  CHECK_EQ_I32(
      prism_macos_host_send_ns_key_down(host, 0x23, k_pi, 1, k_p, 1, PRISM_MODIFIER_ALT, 0),
      PRISM_OK,
      "m01_2 keyDown Option+p ('π') ok");
  prism_macos_host_stats_t st2 = prism_macos_host_get_stats(host);
  CHECK_EQ_I32(st2.ns_ime_keydown_routed_count, st1.ns_ime_keydown_routed_count + 1,
               "m01_2 Option+p routed to NSTextInputContext");
  CHECK_EQ_I32(st2.ns_ime_events_handled, st1.ns_ime_events_handled + 1,
               "m01_2 Option+p routed through NSTextInputContext -> insertText:");
  CHECK_EQ_I32(st2.ns_key_events_handled, st1.ns_key_events_handled,
               "m01_2 Option+p did NOT double-dispatch key event");
  CHECK_EQ_I32(prism_macos_host_query_workspace_snapshot(host, &snap), PRISM_OK, "m01_2 snap after Option+p");
  const uint16_t expected_hellox_pi[7] = {'H', 'e', 'l', 'l', 'o', 'x', 0x03C0U};
  CHECK(u16_equals_units(snap.editor_text_utf16, snap.editor_text_utf16_len, expected_hellox_pi, 7),
        "m01_2 editor text == 'Helloxπ' after Option+p");

  /* 3. Non-composition keys (ArrowLeft, Shift+ArrowLeft, Option+ArrowLeft, Backspace repeat, Cmd+A) */
  const uint16_t k_left[1] = {NSLeftArrowFunctionKey};
  CHECK_EQ_I32(
      prism_macos_host_send_ns_key_down(host, 0x7B, k_left, 1, k_left, 1, 0, 0),
      PRISM_OK,
      "m01_2 ArrowLeft ok");
  prism_macos_host_stats_t st3 = prism_macos_host_get_stats(host);
  CHECK_EQ_I32(st3.ns_key_events_handled, st2.ns_key_events_handled + 1,
               "m01_2 ArrowLeft fell back to macos_dispatch_ns_key_event exactly once");
  CHECK_EQ_I32(st3.last_key_event_tag, PRISM_KEY_CODE_ARROW_LEFT, "m01_2 ArrowLeft tag");
  CHECK_EQ_I32(st3.last_key_event_mods, 0, "m01_2 ArrowLeft mods == 0");
  CHECK_EQ_I32(st3.last_key_event_kind, PRISM_KEY_KIND_DOWN, "m01_2 ArrowLeft kind == DOWN");
  int32_t s_loc = -1, s_len = -1;
  CHECK_EQ_I32(prism_macos_host_ime_selected_range(host, &s_loc, &s_len), 1, "m01_2 selectedRange after ArrowLeft");
  CHECK_EQ_I32(s_loc, 6, "m01_2 caret moved left to 6");
  CHECK_EQ_I32(s_len, 0, "m01_2 selection collapsed");

  CHECK_EQ_I32(
      prism_macos_host_send_ns_key_down(host, 0x7B, k_left, 1, k_left, 1, PRISM_MODIFIER_SHIFT, 0),
      PRISM_OK,
      "m01_2 Shift+ArrowLeft ok");
  CHECK_EQ_I32(prism_macos_host_get_stats(host).last_key_event_mods, PRISM_MODIFIER_SHIFT,
               "m01_2 Shift+ArrowLeft preserved PRISM_MODIFIER_SHIFT");
  CHECK_EQ_I32(prism_macos_host_ime_selected_range(host, &s_loc, &s_len), 1, "m01_2 selectedRange after Shift+Left");
  CHECK_EQ_I32(s_loc, 5, "m01_2 Shift+Left extended selection start to 5");
  CHECK_EQ_I32(s_len, 1, "m01_2 Shift+Left preserved PRISM_MODIFIER_SHIFT (len == 1)");

  const uint16_t k_bs[1] = {0x007FU};
  CHECK_EQ_I32(
      prism_macos_host_send_ns_key_down(host, 0x33, k_bs, 1, k_bs, 1, 0, 1),
      PRISM_OK,
      "m01_2 Backspace repeat ok");
  prism_macos_host_stats_t st_bs = prism_macos_host_get_stats(host);
  CHECK_EQ_I32(st_bs.last_key_event_kind, PRISM_KEY_KIND_REPEAT,
               "m01_2 Backspace preserved isARepeat == PRISM_KEY_KIND_REPEAT");
  CHECK_EQ_I32(st_bs.last_key_event_tag, PRISM_KEY_CODE_BACKSPACE, "m01_2 Backspace tag");
  CHECK_EQ_I32(prism_macos_host_query_workspace_snapshot(host, &snap), PRISM_OK, "m01_2 snap after Backspace");
  const uint16_t expected_hello_pi[6] = {'H', 'e', 'l', 'l', 'o', 0x03C0U};
  CHECK(u16_equals_units(snap.editor_text_utf16, snap.editor_text_utf16_len, expected_hello_pi, 6),
        "m01_2 Backspace deleted selected 'x' once -> 'Helloπ'");

  /* Option+ArrowLeft preserves PRISM_MODIFIER_ALT through doCommandBySelector: fallback */
  CHECK_EQ_I32(
      prism_macos_host_send_ns_key_down(host, 0x7B, k_left, 1, k_left, 1, PRISM_MODIFIER_ALT, 0),
      PRISM_OK,
      "m01_2 Option+ArrowLeft ok");
  prism_macos_host_stats_t st_opt_left = prism_macos_host_get_stats(host);
  CHECK_EQ_I32(st_opt_left.last_key_event_tag, PRISM_KEY_CODE_ARROW_LEFT, "m01_2 Option+Left tag");
  CHECK_EQ_I32(st_opt_left.last_key_event_mods, PRISM_MODIFIER_ALT,
               "m01_2 Option+Left preserved PRISM_MODIFIER_ALT");

  /* Cmd+A when not composing bypasses inputContext and selects all */
  const uint16_t k_a[1] = {'a'};
  int32_t routed_before_cmd_a = st_opt_left.ns_ime_keydown_routed_count;
  CHECK_EQ_I32(
      prism_macos_host_send_ns_key_down(host, 0x00, k_a, 1, k_a, 1, PRISM_MODIFIER_META, 0),
      PRISM_OK,
      "m01_2 Cmd+A ok");
  CHECK_EQ_I32(prism_macos_host_get_stats(host).ns_ime_keydown_routed_count, routed_before_cmd_a,
               "m01_2 Cmd+A bypassed inputContext when has_marked_text == 0");
  CHECK_EQ_I32(prism_macos_host_ime_selected_range(host, &s_loc, &s_len), 1, "m01_2 Cmd+A selectedRange");
  CHECK_EQ_I32(s_loc, 0, "m01_2 Cmd+A start == 0");
  CHECK_EQ_I32(s_len, 6, "m01_2 Cmd+A len == 6");

  /* 4. Genuine CGEvent Option+e dead-key composition through real keyDown: -> NSTextInputContext (R-03) */
  const uint16_t k_end[1] = {NSEndFunctionKey};
  CHECK_EQ_I32(prism_macos_host_send_ns_key_down(host, 0x77, k_end, 1, k_end, 1, 0, 0), PRISM_OK, "m01_2 End key");
  int32_t dead_marked = 0;
  @autoreleasepool {
    NSView *view = prism_macos_host_get_nsview(host);
    CHECK(view != nil, "m01_2 host NSView non-nil for dead-key test");
    [[view window] makeFirstResponder:view];
    NSTextInputContext *ctx = [view inputContext];
    CHECK(ctx != nil, "m01_2 view inputContext non-nil");
    [ctx activate];
    NSString *prev_src = [ctx selectedKeyboardInputSource];
    NSArray<NSTextInputSourceIdentifier> *sources = [ctx keyboardInputSources];
    NSString *latin_src = nil;
    if ([sources containsObject:@"com.apple.keylayout.ABC"]) {
      latin_src = @"com.apple.keylayout.ABC";
    } else if ([sources containsObject:@"com.apple.keylayout.US"]) {
      latin_src = @"com.apple.keylayout.US";
    }
    if (latin_src != nil) {
      [ctx setSelectedKeyboardInputSource:latin_src];
    }

    int32_t routed_before_dead = prism_macos_host_get_stats(host).ns_ime_keydown_routed_count;
    CGEventRef cg_opt_e = CGEventCreateKeyboardEvent(NULL, (CGKeyCode)0x0E, true);
    CHECK(cg_opt_e != NULL, "m01_2 CGEvent Option+e created");
    CGEventSetFlags(cg_opt_e, kCGEventFlagMaskAlternate);
    NSEvent *ev_opt_e = [NSEvent eventWithCGEvent:cg_opt_e];
    CFRelease(cg_opt_e);
    CHECK(ev_opt_e != nil, "m01_2 NSEvent Option+e created");
    [view keyDown:ev_opt_e];

    dead_marked = prism_macos_host_ime_has_marked_text(host);
    CHECK_EQ_I32(prism_macos_host_get_stats(host).ns_ime_keydown_routed_count, routed_before_dead + 1,
                 "m01_2 CGEvent Option+e routed through NSTextInputContext");
    if (latin_src != nil) {
      CHECK_EQ_I32(dead_marked, 1, "m01_2 Option+e on ABC/US layout triggered setMarkedText: ('´')");
    }

    CGEventRef cg_e = CGEventCreateKeyboardEvent(NULL, (CGKeyCode)0x0E, true);
    CHECK(cg_e != NULL, "m01_2 CGEvent 'e' created");
    CGEventSetFlags(cg_e, 0);
    NSEvent *ev_e = [NSEvent eventWithCGEvent:cg_e];
    CFRelease(cg_e);
    CHECK(ev_e != nil, "m01_2 NSEvent 'e' created");
    [view keyDown:ev_e];

    if (prev_src != nil) {
      [ctx setSelectedKeyboardInputSource:prev_src];
    }
  }
  CHECK_EQ_I32(prism_macos_host_ime_has_marked_text(host), 0, "m01_2 marked text cleared after follow-up 'e'");
  CHECK_EQ_I32(prism_macos_host_query_workspace_snapshot(host, &snap), PRISM_OK, "m01_2 snap after dead key");
  if (dead_marked) {
    /* On ABC/US macOS layout, Option+e sets marked '´' and follow-up 'e' commits 'é' (U+00E9). */
    CHECK_EQ_I32(snap.editor_text_utf16_len, 7, "m01_2 dead key Option+e + e committed 1 accented char");
    CHECK_EQ_I32((int32_t)snap.editor_text_utf16[6], 0x00E9, "m01_2 dead key produced 'é' (U+00E9)");
  } else {
    CHECK_EQ_I32(snap.editor_text_utf16_len, 7, "m01_2 follow-up 'e' committed cleanly");
  }

  /* Deterministic IME composition cycle: setMarkedText -> keyDown while has_marked_text==1 routes to inputContext -> insertText & unmarkText */
  const uint16_t u16_ni[2] = {'n', 'i'};
  CHECK_EQ_I32(
      prism_macos_host_ime_set_marked_text(host, u16_ni, 2, 2, 0, PRISM_IME_NO_REPLACEMENT, 0),
      PRISM_OK,
      "m01_2 setMarkedText('ni') ok");
  CHECK_EQ_I32(prism_macos_host_ime_has_marked_text(host), 1, "m01_2 hasMarkedText == 1");
  int32_t routed_before_marked_key = prism_macos_host_get_stats(host).ns_ime_keydown_routed_count;
  /* Use unbound Ctrl+Q (`Ctrl+A` is bound to macOS Cocoa `move_line_start` per REQ-01/D-07). */
  const uint16_t k_q[1] = {'q'};
  CHECK_EQ_I32(
      prism_macos_host_send_ns_key_down(host, 0x0C, k_q, 1, k_q, 1, PRISM_MODIFIER_CTRL, 0),
      PRISM_OK,
      "m01_2 keyDown while has_marked_text==1 ok");
  CHECK_EQ_I32(prism_macos_host_get_stats(host).ns_ime_keydown_routed_count, routed_before_marked_key + 1,
               "m01_2 keyDown with active marked text routed through NSTextInputContext even with Ctrl");
  const uint16_t u16_ni_hanzi[1] = {0x4F60U};
  CHECK_EQ_I32(
      prism_macos_host_ime_insert_text(host, u16_ni_hanzi, 1, PRISM_IME_NO_REPLACEMENT, 0),
      PRISM_OK,
      "m01_2 commit '你' ok");
  CHECK_EQ_I32(prism_macos_host_ime_has_marked_text(host), 0, "m01_2 marked text cleared after commit");
  CHECK_EQ_I32(prism_macos_host_query_workspace_snapshot(host, &snap), PRISM_OK, "m01_2 snap after commit");
  CHECK_EQ_I32(snap.editor_text_utf16_len, 8, "m01_2 editor len == 8 after committing '你'");
  CHECK_EQ_I32((int32_t)snap.editor_text_utf16[7], 0x4F60, "m01_2 committed char == '你'");

  /* Cancel marked composition via unmarkText */
  CHECK_EQ_I32(
      prism_macos_host_ime_set_marked_text(host, u16_ni, 2, 2, 0, PRISM_IME_NO_REPLACEMENT, 0),
      PRISM_OK,
      "m01_2 setMarkedText for unmark ok");
  CHECK_EQ_I32(prism_macos_host_ime_unmark_text(host), PRISM_OK, "m01_2 unmarkText ok");
  CHECK_EQ_I32(prism_macos_host_ime_has_marked_text(host), 0, "m01_2 unmarkText cleared marked text");

  prism_session_diagnostics_t diag;
  prism_macos_host_stats_t final_stats;
  size_t leaked = prism_macos_host_destroy(host, &diag, &final_stats);
  CHECK_EQ_I32((int32_t)leaked, 0, "m01_2 keydown ime pool leaked 0");
  CHECK_EQ_I32(diag.is_strictly_clean, 1, "m01_2 keydown ime strictly clean");
  CHECK_EQ_I32(final_stats.ct_live_count, 0, "m01_2 keydown ime ct_live == 0");
  printf("  [ok] m01_2_macos_keydown_ime_input_context_and_option_chars (routed=%d, dead_marked=%d, ime=%d, keys=%d, ct_live=%d)\n",
         final_stats.ns_ime_keydown_routed_count,
         dead_marked,
         final_stats.ns_ime_events_handled,
         final_stats.ns_key_events_handled,
         final_stats.ct_live_count);
}

/* ---- Test 62 (M-01.2 REQ-03): CoreText trailing '\n' / '\r\n' empty line parity with DirectWrite ---- */

static void test_m01_2_coretext_trailing_newline_empty_line_parity(void) {
  g_tests_run += 1;

  prism_text_pool_t pool;
  prism_macos_text_engine_t engine;
  CHECK_EQ_I32(
      prism_text_pool_init(&pool, 1, prism_macos_text_destroy_callback, &engine),
      PRISM_OK,
      "m01_2 trailing nl init pool");
  prism_macos_text_engine_init(&engine, &pool);

  prism_text_measure_params_t params;
  memset(&params, 0, sizeof(params));
  params.font_weight = 400;
  params.font_style_tag = PRISM_FONT_STYLE_NORMAL;
  params.wrap_mode_tag = PRISM_TEXT_WRAP_WRAP;
  params.line_height_kind = PRISM_LINE_HEIGHT_NORMAL;
  params.max_lines = 0;
  params.avail_width_kind = PRISM_AVAIL_DEFINITE;
  params.avail_width_value = 400.0;
  params.avail_height_kind = PRISM_AVAIL_MAX_CONTENT;
  params.font_size = 16.0;

  /* Baseline single line: "hello" */
  const uint16_t u16_hello[5] = {'h', 'e', 'l', 'l', 'o'};
  prism_text_measure_result_t res_base;
  memset(&res_base, 0, sizeof(res_base));
  CHECK_EQ_I32(prism_macos_text_measure(&engine, u16_hello, 5, NULL, 0, &params, &res_base),
               PRISM_OK, "measure 'hello'");
  CHECK_EQ_I32(res_base.line_count, 1, "'hello' line_count == 1");

  /* 1. "hello\n" (LF trailing newline) */
  const uint16_t u16_lf[6] = {'h', 'e', 'l', 'l', 'o', '\n'};
  prism_text_measure_result_t res_lf;
  memset(&res_lf, 0, sizeof(res_lf));
  CHECK_EQ_I32(prism_macos_text_measure(&engine, u16_lf, 6, NULL, 0, &params, &res_lf),
               PRISM_OK, "measure 'hello\\n'");
  CHECK_EQ_I32(res_lf.line_count, 2, "'hello\\n' line_count == 2");
  CHECK(res_lf.height > res_base.height + 4.0, "'hello\\n' measured_height includes trailing empty line");

  int32_t valid = 0;
  prism_rect_t lf_c0, lf_c5, lf_c6;
  CHECK_EQ_I32(prism_macos_text_caret_rect(&engine, res_lf.shaped_text_id, 0, &valid, &lf_c0), PRISM_OK, "lf c0");
  CHECK_EQ_I32(valid, 1, "lf c0 valid");
  CHECK_EQ_I32(prism_macos_text_caret_rect(&engine, res_lf.shaped_text_id, 5, &valid, &lf_c5), PRISM_OK, "lf c5");
  CHECK_EQ_I32(valid, 1, "lf c5 valid");
  CHECK_EQ_I32(prism_macos_text_caret_rect(&engine, res_lf.shaped_text_id, 6, &valid, &lf_c6), PRISM_OK, "lf c6");
  CHECK_EQ_I32(valid, 1, "lf c6 valid");
  CHECK(lf_c5.x > 5.0 && fabs(lf_c5.y - lf_c0.y) < 1e-6, "'hello\\n' offset 5 stays on line 0");
  CHECK(fabs(lf_c6.x) < 1e-6 && lf_c6.y > lf_c0.y + 4.0 && lf_c6.height > 4.0,
        "'hello\\n' caret_rect(6) lands at trailing empty line start (x=0, y>line0)");

  prism_text_hit_result_t hit;
  CHECK_EQ_I32(
      prism_macos_text_hit_test_point(
          &engine, res_lf.shaped_text_id, 24.0, lf_c6.y + lf_c6.height * 0.5, &valid, &hit),
      PRISM_OK, "hit trailing empty line in 'hello\\n'");
  CHECK_EQ_I32(valid, 1, "hit lf line 1 valid");
  CHECK_EQ_I32(hit.utf16_offset, 6, "hit lf line 1 returns utf16_len (6)");
  CHECK_EQ_I32(hit.line_index, 1, "hit lf line 1 returns line_index 1");

  /* 2. "hello\r\n" (CRLF trailing newline) */
  const uint16_t u16_crlf[7] = {'h', 'e', 'l', 'l', 'o', '\r', '\n'};
  prism_text_measure_result_t res_crlf;
  memset(&res_crlf, 0, sizeof(res_crlf));
  CHECK_EQ_I32(prism_macos_text_measure(&engine, u16_crlf, 7, NULL, 0, &params, &res_crlf),
               PRISM_OK, "measure 'hello\\r\\n'");
  CHECK_EQ_I32(res_crlf.line_count, 2, "'hello\\r\\n' line_count == 2");
  CHECK(res_crlf.height > res_base.height + 4.0, "'hello\\r\\n' measured_height includes trailing empty line");

  prism_rect_t crlf_c0, crlf_c7;
  CHECK_EQ_I32(prism_macos_text_caret_rect(&engine, res_crlf.shaped_text_id, 0, &valid, &crlf_c0), PRISM_OK, "crlf c0");
  CHECK_EQ_I32(prism_macos_text_caret_rect(&engine, res_crlf.shaped_text_id, 7, &valid, &crlf_c7), PRISM_OK, "crlf c7");
  CHECK(fabs(crlf_c7.x) < 1e-6 && crlf_c7.y > crlf_c0.y + 4.0 && crlf_c7.height > 4.0,
        "'hello\\r\\n' caret_rect(7) lands at trailing empty line start (x=0, y>line0)");
  CHECK_EQ_I32(
      prism_macos_text_hit_test_point(
          &engine, res_crlf.shaped_text_id, 10.0, crlf_c7.y + crlf_c7.height * 0.5, &valid, &hit),
      PRISM_OK, "hit trailing empty line in 'hello\\r\\n'");
  CHECK_EQ_I32(valid, 1, "hit crlf line 1 valid");
  CHECK_EQ_I32(hit.utf16_offset, 7, "hit crlf line 1 returns utf16_len (7)");
  CHECK_EQ_I32(hit.line_index, 1, "hit crlf line 1 returns line_index 1");

  /* 3. Single "\n" */
  const uint16_t u16_only_nl[1] = {'\n'};
  prism_text_measure_result_t res_nl;
  memset(&res_nl, 0, sizeof(res_nl));
  CHECK_EQ_I32(prism_macos_text_measure(&engine, u16_only_nl, 1, NULL, 0, &params, &res_nl),
               PRISM_OK, "measure '\\n'");
  CHECK_EQ_I32(res_nl.line_count, 2, "'\\n' line_count == 2");
  CHECK(res_nl.height > res_base.height + 4.0, "'\\n' measured_height includes 2 lines");
  prism_rect_t nl_c0, nl_c1;
  CHECK_EQ_I32(prism_macos_text_caret_rect(&engine, res_nl.shaped_text_id, 0, &valid, &nl_c0), PRISM_OK, "nl c0");
  CHECK_EQ_I32(prism_macos_text_caret_rect(&engine, res_nl.shaped_text_id, 1, &valid, &nl_c1), PRISM_OK, "nl c1");
  CHECK(fabs(nl_c1.x) < 1e-6 && nl_c1.y > nl_c0.y + 4.0, "'\\n' caret_rect(1) on line 1");

  /* 4. Multi-line "a\nb\n" + selection_rects + max_lines truncation + draw safety */
  const uint16_t u16_abn[4] = {'a', '\n', 'b', '\n'};
  prism_text_measure_result_t res_abn;
  memset(&res_abn, 0, sizeof(res_abn));
  CHECK_EQ_I32(prism_macos_text_measure(&engine, u16_abn, 4, NULL, 0, &params, &res_abn),
               PRISM_OK, "measure 'a\\nb\\n'");
  CHECK_EQ_I32(res_abn.line_count, 3, "'a\\nb\\n' line_count == 3");
  prism_rect_t abn_c0, abn_c2, abn_c4;
  CHECK_EQ_I32(prism_macos_text_caret_rect(&engine, res_abn.shaped_text_id, 0, &valid, &abn_c0), PRISM_OK, "abn c0");
  CHECK_EQ_I32(prism_macos_text_caret_rect(&engine, res_abn.shaped_text_id, 2, &valid, &abn_c2), PRISM_OK, "abn c2");
  CHECK_EQ_I32(prism_macos_text_caret_rect(&engine, res_abn.shaped_text_id, 4, &valid, &abn_c4), PRISM_OK, "abn c4");
  CHECK(abn_c0.y < abn_c2.y && abn_c2.y < abn_c4.y && fabs(abn_c4.x) < 1e-6,
        "'a\\nb\\n' carets strictly descend across lines 0 < 1 < 2");
  CHECK_EQ_I32(
      prism_macos_text_hit_test_point(
          &engine, res_abn.shaped_text_id, 8.0, abn_c4.y + abn_c4.height * 0.5, &valid, &hit),
      PRISM_OK, "hit 'a\\nb\\n' line 2");
  CHECK_EQ_I32(hit.utf16_offset, 4, "hit 'a\\nb\\n' line 2 offset == 4");
  CHECK_EQ_I32(hit.line_index, 2, "hit 'a\\nb\\n' line 2 index == 2");

  prism_rect_t sel_buf[8];
  int32_t sel_count = -1;
  CHECK_EQ_I32(
      prism_macos_text_selection_rects(&engine, res_abn.shaped_text_id, 0, 4, sel_buf, 8, &sel_count),
      PRISM_OK, "selection_rects [0,4] on 'a\\nb\\n' ok without OOB");
  CHECK_EQ_I32(sel_count, 2, "selection_rects [0,4] on 'a\\nb\\n' yields 2 real line rects");

  /* max_lines truncation must prevent synthetic line past max_lines */
  prism_text_measure_params_t p_max1 = params;
  p_max1.max_lines = 1;
  prism_text_measure_result_t res_lf_max1;
  memset(&res_lf_max1, 0, sizeof(res_lf_max1));
  CHECK_EQ_I32(prism_macos_text_measure(&engine, u16_lf, 6, NULL, 0, &p_max1, &res_lf_max1),
               PRISM_OK, "measure 'hello\\n' max_lines=1");
  CHECK_EQ_I32(res_lf_max1.line_count, 1, "'hello\\n' with max_lines=1 clamped to 1 line");

  prism_text_measure_params_t p_max2 = params;
  p_max2.max_lines = 2;
  prism_text_measure_result_t res_abn_max2;
  memset(&res_abn_max2, 0, sizeof(res_abn_max2));
  CHECK_EQ_I32(prism_macos_text_measure(&engine, u16_abn, 4, NULL, 0, &p_max2, &res_abn_max2),
               PRISM_OK, "measure 'a\\nb\\n' max_lines=2");
  CHECK_EQ_I32(res_abn_max2.line_count, 2, "'a\\nb\\n' with max_lines=2 clamped to 2 lines");

  /* Draw with underline into offscreen CGContext to prove zero OOB on synthetic line */
  CGColorSpaceRef cs = CGColorSpaceCreateDeviceRGB();
  CGContextRef cg = CGBitmapContextCreate(
      NULL, 128, 128, 8, 128 * 4, cs,
      kCGImageAlphaPremultipliedLast | kCGBitmapByteOrder32Big);
  CHECK(cg != NULL, "offscreen CGContext created for trailing nl draw test");
  if (cg != NULL) {
    CGContextTranslateCTM(cg, 0.0, 128.0);
    CGContextScaleCTM(cg, 1.0, -1.0);
    prism_locus_op_t op;
    memset(&op, 0, sizeof(op));
    op.opcode = PRISM_LOCUS_OP_DRAW_TEXT_RUN;
    op.rect.x = 4.0;
    op.rect.y = 4.0;
    op.rect.width = 120.0;
    op.rect.height = 120.0;
    op.color.r = 0.0;
    op.color.g = 0.0;
    op.color.b = 0.0;
    op.color.a = 1.0;
    op.text_decoration = 1;
    op.decoration_thickness = 1.0;
    op.shaped_text_id = res_lf.shaped_text_id;
    CHECK_EQ_I32(prism_macos_text_draw(&engine, cg, &op), PRISM_OK, "draw 'hello\\n' ok");
    op.shaped_text_id = res_crlf.shaped_text_id;
    CHECK_EQ_I32(prism_macos_text_draw(&engine, cg, &op), PRISM_OK, "draw 'hello\\r\\n' ok");
    op.shaped_text_id = res_abn.shaped_text_id;
    CHECK_EQ_I32(prism_macos_text_draw(&engine, cg, &op), PRISM_OK, "draw 'a\\nb\\n' ok");
    CGContextRelease(cg);
  }
  if (cs != NULL) {
    CGColorSpaceRelease(cs);
  }

  CHECK_EQ_I32(prism_text_pool_release_layout(&pool, res_base.shaped_text_id), PRISM_OK, "release base");
  CHECK_EQ_I32(prism_text_pool_release_layout(&pool, res_lf.shaped_text_id), PRISM_OK, "release lf");
  CHECK_EQ_I32(prism_text_pool_release_layout(&pool, res_crlf.shaped_text_id), PRISM_OK, "release crlf");
  CHECK_EQ_I32(prism_text_pool_release_layout(&pool, res_nl.shaped_text_id), PRISM_OK, "release nl");
  CHECK_EQ_I32(prism_text_pool_release_layout(&pool, res_abn.shaped_text_id), PRISM_OK, "release abn");
  CHECK_EQ_I32(prism_text_pool_release_layout(&pool, res_lf_max1.shaped_text_id), PRISM_OK, "release lf_max1");
  CHECK_EQ_I32(prism_text_pool_release_layout(&pool, res_abn_max2.shaped_text_id), PRISM_OK, "release abn_max2");

  size_t leaked = prism_text_pool_deinit(&pool);
  CHECK_EQ_I32((int32_t)leaked, 0, "m01_2 trailing nl pool leaked 0");
  CHECK_EQ_I32(engine.stats.ct_live_count, 0, "m01_2 trailing nl ct_live == 0");
  CHECK_EQ_I32(engine.stats.ct_retain_anomalies, 0, "m01_2 trailing nl ct_retain_anomalies == 0");
  CHECK_EQ_I32(engine.stats.ct_alloc_count, engine.stats.ct_release_count, "m01_2 trailing nl alloc == release");
  printf("  [ok] m01_2_coretext_trailing_newline_empty_line_parity (lf_h=%.1f base_h=%.1f ct_live=%d)\n",
         res_lf.height, res_base.height, engine.stats.ct_live_count);
}

/* ---- Test 63 (M-01.2 REQ-04 macOS): vsync_coalescing=1 firstRectForCharacterRange: zero lag ---- */

static void test_m01_2_macos_vsync_coalescing_ime_first_rect_zero_lag(void) {
  g_tests_run += 1;

  prism_macos_host_config_t cfg = prism_macos_host_onscreen_config(PRISM_APP_KIND_WORKSPACE);
  cfg.logical_width = 960.0;
  cfg.logical_height = 700.0;
  cfg.scale_factor = 1.0;
  cfg.vsync_coalescing = 1;
  cfg.caret_blink_interval_ms = 0;

  prism_macos_host_t *host = prism_macos_host_create(&cfg);
  CHECK(host != NULL, "m01_2 vsync ime host created");
  if (host == NULL) return;

  CHECK_EQ_I32(prism_macos_host_set_window_origin(host, 120.0, 240.0), PRISM_OK, "m01_2 set origin");
  CHECK_EQ_I32(prism_macos_host_render_frame(host), PRISM_OK, "m01_2 render initial frame 0");

  CHECK_EQ_I32(
      prism_macos_host_send_workspace_action(host, PRISM_WORKSPACE_ACTION_FOCUS_EDITOR, 0, 0),
      PRISM_OK,
      "m01_2 focus editor-row-0");
  int32_t rendered = 0;
  CHECK_EQ_I32(prism_macos_host_tick_vsync(host, &rendered), PRISM_OK, "m01_2 tick after focus");

  /* Set marked text "ni" under vsync_coalescing=1 (no VSync tick yet -> needs_frame=1) */
  prism_macos_host_stats_t st_before_mark = prism_macos_host_get_stats(host);
  const uint16_t u16_ni[2] = {'n', 'i'};
  CHECK_EQ_I32(
      prism_macos_host_ime_set_marked_text(host, u16_ni, 2, 2, 0, PRISM_IME_NO_REPLACEMENT, 0),
      PRISM_OK,
      "m01_2 setMarkedText('ni') coalesced ok");
  prism_macos_host_stats_t st_after_mark = prism_macos_host_get_stats(host);
  CHECK_EQ_I32(st_after_mark.commit_calls, st_before_mark.commit_calls,
               "m01_2 setMarkedText stayed coalesced before firstRect query");

  int32_t a_start = -1, a_len = -1;
  prism_rect_t sr1;
  CHECK_EQ_I32(
      prism_macos_host_ime_first_rect_for_range(host, 5, 2, &a_start, &a_len, &sr1),
      PRISM_OK,
      "m01_2 firstRectForCharacterRange(5,2) synced immediately");
  CHECK_EQ_I32(a_start, 5, "m01_2 sr1 actual_start == 5");
  CHECK_EQ_I32(a_len, 2, "m01_2 sr1 actual_len == 2");
  CHECK(sr1.width > 0.0 && sr1.height > 0.0, "m01_2 sr1 positive rect");
  CHECK_EQ_I32(prism_macos_host_get_stats(host).commit_calls, st_before_mark.commit_calls + 1,
               "m01_2 firstRectForCharacterRange triggered immediate sync refresh");
  CHECK_EQ_I32(prism_macos_host_get_stats(host).ime_first_rect_sync_flushes, 1,
               "m01_2 ime_first_rect_sync_flushes == 1");

  /* Scroll table down by 24px under vsync_coalescing=1 without VSync tick -> firstRect MUST reflect +24px screen Y immediately */
  CHECK_EQ_I32(
      prism_macos_host_send_ns_scroll_wheel(host, 400.0, 200.0, 0.0, 24.0, 1, 0),
      PRISM_OK,
      "m01_2 coalesced scrollWheel +24px ok");
  prism_rect_t sr2;
  CHECK_EQ_I32(
      prism_macos_host_ime_first_rect_for_range(host, 5, 2, &a_start, &a_len, &sr2),
      PRISM_OK,
      "m01_2 firstRectForCharacterRange after scroll ok");
  CHECK(fabs((sr2.y - sr1.y) - 24.0) < 0.05,
        "m01_2 firstRectForCharacterRange zero-lag screen Y shifted +24px without waiting for VSync");

  /* Extend marked text to "nihao" without VSync tick -> firstRect width increases immediately */
  const uint16_t u16_nihao[5] = {'n', 'i', 'h', 'a', 'o'};
  CHECK_EQ_I32(
      prism_macos_host_ime_set_marked_text(host, u16_nihao, 5, 5, 0, PRISM_IME_NO_REPLACEMENT, 0),
      PRISM_OK,
      "m01_2 setMarkedText('nihao') coalesced ok");
  prism_rect_t sr3;
  CHECK_EQ_I32(
      prism_macos_host_ime_first_rect_for_range(host, 5, 5, &a_start, &a_len, &sr3),
      PRISM_OK,
      "m01_2 firstRectForCharacterRange(5,5) ok");
  CHECK_EQ_I32(a_len, 5, "m01_2 sr3 actual_len == 5");
  CHECK(sr3.width > sr2.width + 4.0, "m01_2 sr3 width grew immediately for 'nihao'");

  /* Verify 100 -> 1 mouse move coalescing remains intact */
  int32_t commits_before_moves = prism_macos_host_get_stats(host).commit_calls;
  for (int32_t i = 0; i < 100; i++) {
    CHECK_EQ_I32(prism_macos_host_send_ns_mouse_move(host, 300.0 + (double)(i % 10), 150.0, 0),
                 PRISM_OK, "m01_2 coalesced mouseMove");
  }
  CHECK_EQ_I32(prism_macos_host_get_stats(host).commit_calls, commits_before_moves,
               "m01_2 100 mouseMoves still coalesced to 0 commits before tick_vsync");
  rendered = 0;
  CHECK_EQ_I32(prism_macos_host_tick_vsync(host, &rendered), PRISM_OK, "m01_2 tick after 100 moves");
  CHECK_EQ_I32(rendered, 1, "m01_2 single tick rendered coalesced moves");
  CHECK_EQ_I32(prism_macos_host_get_stats(host).commit_calls, commits_before_moves + 1,
               "m01_2 100 mouseMoves committed in exactly 1 frame");

  prism_session_diagnostics_t diag;
  prism_macos_host_stats_t final_stats;
  size_t leaked = prism_macos_host_destroy(host, &diag, &final_stats);
  CHECK_EQ_I32((int32_t)leaked, 0, "m01_2 vsync ime pool leaked 0");
  CHECK_EQ_I32(diag.is_strictly_clean, 1, "m01_2 vsync ime strictly clean");
  CHECK_EQ_I32(final_stats.ct_live_count, 0, "m01_2 vsync ime ct_live == 0");
  printf("  [ok] m01_2_macos_vsync_coalescing_ime_first_rect_zero_lag (flushes=%d dy=%.1f w1=%.1f w3=%.1f)\n",
         final_stats.ime_first_rect_sync_flushes, sr2.y - sr1.y, sr1.width, sr3.width);
}

/* ---- Q-02 M-02.1 (REQ-06): Wire MenuUpdate builder & macOS menu slot-0 / keyWindow / source / F13..F24 / focus-priority edit shortcuts ---- */

typedef struct test_menu_action_spec {
  int32_t item_id;
  int32_t command_id;
  const char *title;
  int32_t key_tag;
  int32_t key_arg;
  int32_t modifiers;
} test_menu_action_spec_t;

static void write_u16_le_ascii(uint8_t *dst, const char *ascii) {
  size_t n = strlen(ascii);
  for (size_t i = 0; i < n; i++) {
    dst[i * 2] = (uint8_t)ascii[i];
    dst[i * 2 + 1] = 0;
  }
}

static size_t build_single_root_menu_update_for_test(
    uint8_t *buf,
    size_t cap,
    int32_t seq,
    int32_t root_id,
    const char *root_title,
    const test_menu_action_spec_t *actions,
    int32_t action_count) {
  int32_t root_title_len = (int32_t)strlen(root_title);
  int32_t upserts_off = prism_menu_update_upserts_offset(1, 0);
  int32_t root_rec_bytes = prism_menu_node_record_aligned_bytes(action_count, root_title_len, 0);
  if (upserts_off < 0 || root_rec_bytes < 0) {
    return 0;
  }
  int64_t total = (int64_t)upserts_off + (int64_t)root_rec_bytes;
  for (int32_t i = 0; i < action_count; i++) {
    int32_t tlen = (int32_t)strlen(actions[i].title);
    int32_t rbytes = prism_menu_node_record_aligned_bytes(0, tlen, 0);
    if (rbytes < 0) {
      return 0;
    }
    total += (int64_t)rbytes;
  }
  if ((size_t)total > cap) {
    return 0;
  }
  memset(buf, 0, (size_t)total);

  /* Header (32B) */
  write_u32_le(buf + 0, PRISM_MENU_UPDATE_MAGIC);
  write_i32_le(buf + 4, PRISM_PROTOCOL_VERSION);
  write_i32_le(buf + 8, (int32_t)total);
  write_i32_le(buf + 12, seq);
  write_i32_le(buf + 16, PRISM_MENU_UPDATE_FLAG_FULL_RESET);
  write_i32_le(buf + 20, 1); /* root_count = 1 */
  write_i32_le(buf + 24, 0); /* remove_count = 0 */
  write_i32_le(buf + 28, 1 + action_count); /* upsert_count */
  write_i32_le(buf + 32, root_id);

  /* Root submenu record */
  uint8_t *p = buf + upserts_off;
  write_i32_le(p + 0, root_id);
  write_i32_le(p + 4, 0);
  write_i32_le(p + 8, PRISM_MENU_ITEM_KIND_SUBMENU);
  write_i32_le(p + 12, 0);
  write_i32_le(p + 16, PRISM_MENU_STATE_ENABLED | PRISM_MENU_STATE_EFFECTIVE_ENABLED);
  write_i32_le(p + 20, PRISM_MENU_SHORTCUT_KEY_NONE);
  write_i32_le(p + 24, 0);
  write_i32_le(p + 28, 0);
  write_i32_le(p + 32, action_count);
  write_i32_le(p + 36, root_title_len);
  write_i32_le(p + 40, 0);
  write_i32_le(p + 44, 0);
  uint8_t *rp = p + PRISM_MENU_NODE_HEADER_BYTES;
  for (int32_t i = 0; i < action_count; i++) {
    write_i32_le(rp + (size_t)i * 4U, actions[i].item_id);
  }
  write_u16_le_ascii(rp + (size_t)action_count * 4U, root_title);
  p += root_rec_bytes;

  /* Child action records */
  for (int32_t i = 0; i < action_count; i++) {
    int32_t tlen = (int32_t)strlen(actions[i].title);
    int32_t rbytes = prism_menu_node_record_aligned_bytes(0, tlen, 0);
    write_i32_le(p + 0, actions[i].item_id);
    write_i32_le(p + 4, root_id);
    write_i32_le(p + 8, PRISM_MENU_ITEM_KIND_ACTION);
    write_i32_le(p + 12, actions[i].command_id);
    write_i32_le(p + 16, PRISM_MENU_STATE_ENABLED | PRISM_MENU_STATE_EFFECTIVE_ENABLED);
    write_i32_le(p + 20, actions[i].key_tag);
    write_i32_le(p + 24, actions[i].key_arg);
    write_i32_le(p + 28, actions[i].modifiers);
    write_i32_le(p + 32, 0);
    write_i32_le(p + 36, tlen);
    write_i32_le(p + 40, 0);
    write_i32_le(p + 44, 0);
    write_u16_le_ascii(p + PRISM_MENU_NODE_HEADER_BYTES, actions[i].title);
    p += rbytes;
  }
  return (size_t)total;
}

static NSEvent *make_test_key_down_event(
    NSWindow *win,
    uint16_t key_code,
    NSString *chars,
    NSString *chars_ign,
    NSEventModifierFlags flags) {
  return [NSEvent keyEventWithType:NSEventTypeKeyDown
                          location:NSMakePoint(0.0, 0.0)
                     modifierFlags:flags
                         timestamp:0.0
                      windowNumber:(win != nil ? [win windowNumber] : 0)
                           context:nil
                        characters:(chars != nil ? chars : @"")
       charactersIgnoringModifiers:(chars_ign != nil ? chars_ign : @"")
                         isARepeat:NO
                           keyCode:key_code];
}

#define REQ06_EXPECT(cond, msg)                                                \
  do {                                                                         \
    if (!(cond)) {                                                             \
      fprintf(stderr, "FAIL [%s:%d]: %s\n", __FILE__, __LINE__, (msg));        \
      g_failures += 1;                                                         \
    }                                                                          \
  } while (0)

#define REQ06_EXPECT_EQ_I32(actual, expected, msg)                             \
  do {                                                                         \
    int32_t _a = (actual);                                                     \
    int32_t _e = (expected);                                                   \
    if (_a != _e) {                                                            \
      fprintf(stderr, "FAIL [%s:%d]: %s (actual=%d expected=%d)\n", __FILE__,  \
              __LINE__, (msg), _a, _e);                                        \
      g_failures += 1;                                                         \
    }                                                                          \
  } while (0)

static void test_m02_1_req06_macos_app_menu_slot0_and_key_window_gating(void) {
  g_tests_run += 1;

  REQ06_EXPECT_EQ_I32(prism_macos_menu_live_object_count(), 0,
                      "req06 slot0: menu_live == 0 before test");

  prism_macos_host_config_t cfg = prism_macos_host_default_config(PRISM_APP_KIND_WORKSPACE);
  cfg.logical_width = 1000.0;
  cfg.logical_height = 600.0;
  cfg.use_isolated_pasteboard = 1;

  prism_macos_host_t *w1 = prism_macos_host_create(&cfg);
  CHECK(w1 != NULL, "req06 slot0: create w1");
  CHECK_EQ_I32(prism_macos_host_render_frame(w1), PRISM_OK, "req06 slot0: render w1");

  @autoreleasepool {
    NSMenu *mm1 = prism_macos_host_get_main_menu(w1);
    REQ06_EXPECT(mm1 != nil && [NSApp mainMenu] == mm1, "req06 slot0: w1 attached to NSApp.mainMenu");
    int32_t top_count = (int32_t)[[mm1 itemArray] count];
    REQ06_EXPECT_EQ_I32(top_count, 4,
                        "req06 slot0: mainMenu has 4 top items (AppMenu + File + View + Window)");

    /* Inspect slot 0 standard macOS Application Menu */
    NSMenuItem *appTop = (top_count > 0) ? [mm1 itemAtIndex:0] : nil;
    NSMenu *appSub = [appTop submenu];
    REQ06_EXPECT(appTop != nil && [[appTop title] length] > 0, "req06 slot0: slot 0 title non-empty");
    REQ06_EXPECT(appSub != nil, "req06 slot0: slot 0 has Application Menu submenu");
    int32_t app_sub_count = (appSub != nil) ? (int32_t)[[appSub itemArray] count] : 0;
    REQ06_EXPECT_EQ_I32(app_sub_count, 5,
                        "req06 slot0: Application Menu has 5 items");
    if (app_sub_count >= 5) {
      NSMenuItem *hideItem = [appSub itemAtIndex:0];
      NSMenuItem *hideOthersItem = [appSub itemAtIndex:1];
      NSMenuItem *showAllItem = [appSub itemAtIndex:2];
      NSMenuItem *sepItem = [appSub itemAtIndex:3];
      NSMenuItem *quitItem = [appSub itemAtIndex:4];
      REQ06_EXPECT([hideItem action] == @selector(hide:) && [hideItem target] == NSApp &&
                       [[hideItem keyEquivalent] isEqualToString:@"h"] &&
                       [hideItem keyEquivalentModifierMask] == NSEventModifierFlagCommand,
                   "req06 slot0: Hide item wired to NSApp hide: Cmd+H");
      REQ06_EXPECT([hideOthersItem action] == @selector(hideOtherApplications:) &&
                       [hideOthersItem target] == NSApp &&
                       [[hideOthersItem keyEquivalent] isEqualToString:@"h"] &&
                       [hideOthersItem keyEquivalentModifierMask] ==
                           (NSEventModifierFlagCommand | NSEventModifierFlagOption),
                   "req06 slot0: Hide Others item wired to NSApp hideOtherApplications: Cmd+Opt+H");
      REQ06_EXPECT([showAllItem action] == @selector(unhideAllApplications:) &&
                       [showAllItem target] == NSApp,
                   "req06 slot0: Show All item wired to NSApp unhideAllApplications:");
      REQ06_EXPECT([sepItem isSeparatorItem], "req06 slot0: index 3 is separator");
      REQ06_EXPECT([quitItem action] == @selector(terminate:) && [quitItem target] == NSApp &&
                       [[quitItem keyEquivalent] isEqualToString:@"q"] &&
                       [quitItem keyEquivalentModifierMask] == NSEventModifierFlagCommand,
                   "req06 slot0: Quit item wired to NSApp terminate: Cmd+Q");
    }

    if (top_count >= 4) {
      REQ06_EXPECT([[[mm1 itemAtIndex:1] title] isEqualToString:@"File"], "req06 slot0: slot 1 == File");
      REQ06_EXPECT([[[mm1 itemAtIndex:2] title] isEqualToString:@"View"], "req06 slot0: slot 2 == View");
      REQ06_EXPECT([[[mm1 itemAtIndex:3] title] isEqualToString:@"Window"], "req06 slot0: slot 3 == Window");
    }

    /* Popup menu (root_item_id == 0) must NOT include slot 0 Application Menu */
    NSMenu *popupRoot = prism_macos_host_create_native_popup_menu(w1, 0);
    REQ06_EXPECT(popupRoot != nil, "req06 slot0: root popup created");
    REQ06_EXPECT_EQ_I32((int32_t)[[popupRoot itemArray] count], 3,
                        "req06 slot0: root popup has only 3 business menus (no Application Menu)");
    REQ06_EXPECT([[[popupRoot itemAtIndex:0] title] isEqualToString:@"File"],
                 "req06 slot0: root popup index 0 == File");
    popupRoot = nil;

    /* Incremental update, menu rebuild, and full reset must all preserve slot 0 without duplication */
    REQ06_EXPECT_EQ_I32(
        prism_macos_host_send_workspace_action(w1, PRISM_WORKSPACE_ACTION_TOGGLE_MENU_SAVE_ENABLED, -1, 0),
        PRISM_OK, "req06 slot0: incremental update");
    REQ06_EXPECT_EQ_I32((int32_t)[[mm1 itemArray] count], 4, "req06 slot0: count == 4 after incremental update");
    REQ06_EXPECT([mm1 itemAtIndex:0] == appTop, "req06 slot0: slot 0 preserved on incremental update");

    REQ06_EXPECT_EQ_I32(
        prism_macos_host_send_workspace_action(w1, PRISM_WORKSPACE_ACTION_REBUILD_MENU, 0, 0),
        PRISM_OK, "req06 slot0: rebuild menu");
    REQ06_EXPECT_EQ_I32(prism_macos_host_menu_request_full_reset(w1), PRISM_OK, "req06 slot0: full reset");
    REQ06_EXPECT_EQ_I32(prism_macos_host_render_frame(w1), PRISM_OK, "req06 slot0: render after full reset");
    int32_t post_reset_count = (int32_t)[[mm1 itemArray] count];
    REQ06_EXPECT_EQ_I32(post_reset_count, 4, "req06 slot0: count == 4 after full reset");
    if (post_reset_count >= 2 && [[[mm1 itemAtIndex:0] submenu] numberOfItems] >= 5) {
      REQ06_EXPECT([[[[mm1 itemAtIndex:0] submenu] itemAtIndex:4] action] == @selector(terminate:),
                   "req06 slot0: slot 0 Application Menu intact after full reset");
      REQ06_EXPECT([[[mm1 itemAtIndex:1] title] isEqualToString:@"File"],
                   "req06 slot0: slot 1 == File after full reset");
    }
  }

  /* Key-window gating: once w1 is active key window, creating/flushing background w2 must NOT steal mainMenu */
  @autoreleasepool {
    [[NSNotificationCenter defaultCenter]
        postNotificationName:NSWindowDidBecomeKeyNotification
                      object:prism_macos_host_get_nswindow(w1)];
  }
  REQ06_EXPECT_EQ_I32(nsapp_main_menu_matches_host(w1), 1, "req06 keyWin: w1 owns mainMenu as key window");

  prism_macos_host_t *w2 = prism_macos_host_create(&cfg);
  CHECK(w2 != NULL, "req06 keyWin: create background w2");
  REQ06_EXPECT_EQ_I32(prism_macos_host_render_frame(w2), PRISM_OK, "req06 keyWin: initial render background w2");
  REQ06_EXPECT_EQ_I32(nsapp_main_menu_matches_host(w1), 1,
                      "req06 keyWin: background w2 initial flush must NOT steal NSApp.mainMenu from key w1");

  REQ06_EXPECT_EQ_I32(
      prism_macos_host_send_workspace_action(w2, PRISM_WORKSPACE_ACTION_TOGGLE_MENU_SAVE_ENABLED, -1, 0),
      PRISM_OK, "req06 keyWin: background w2 incremental update");
  REQ06_EXPECT_EQ_I32(nsapp_main_menu_matches_host(w1), 1,
                      "req06 keyWin: background w2 update preserves key w1 mainMenu");

  /* When w2 becomes key window, NSApp.mainMenu switches to w2 */
  @autoreleasepool {
    [[NSNotificationCenter defaultCenter]
        postNotificationName:NSWindowDidBecomeKeyNotification
                      object:prism_macos_host_get_nswindow(w2)];
  }
  REQ06_EXPECT_EQ_I32(nsapp_main_menu_matches_host(w2), 1,
                      "req06 keyWin: w2 becoming key switches NSApp.mainMenu to w2");

  /* Background update on w1 while w2 is key must NOT steal mainMenu */
  REQ06_EXPECT_EQ_I32(
      prism_macos_host_send_workspace_action(w1, PRISM_WORKSPACE_ACTION_REBUILD_MENU, 0, 0),
      PRISM_OK, "req06 keyWin: background w1 rebuild while w2 is key");
  REQ06_EXPECT_EQ_I32(nsapp_main_menu_matches_host(w2), 1,
                      "req06 keyWin: background w1 rebuild preserves key w2 mainMenu");

  /* Switching key back to w1 restores w1 mainMenu */
  @autoreleasepool {
    [[NSNotificationCenter defaultCenter]
        postNotificationName:NSWindowDidBecomeKeyNotification
                      object:prism_macos_host_get_nswindow(w1)];
  }
  REQ06_EXPECT_EQ_I32(nsapp_main_menu_matches_host(w1), 1,
                      "req06 keyWin: w1 becoming key restores w1 mainMenu");

  prism_session_diagnostics_t d1, d2;
  prism_macos_host_stats_t s1, s2;
  REQ06_EXPECT_EQ_I32((int32_t)prism_macos_host_destroy(w2, &d2, &s2), 0, "req06 keyWin: destroy w2 clean");
  REQ06_EXPECT_EQ_I32(nsapp_main_menu_matches_host(w1), 1, "req06 keyWin: destroying w2 preserves key w1 mainMenu");
  REQ06_EXPECT_EQ_I32((int32_t)prism_macos_host_destroy(w1, &d1, &s1), 0, "req06 keyWin: destroy w1 clean");
  REQ06_EXPECT_EQ_I32(d1.is_strictly_clean, 1, "req06 slot0/keyWin: runtime strictly clean");
  @autoreleasepool {
    REQ06_EXPECT(![[NSApp mainMenu] isKindOfClass:[PrismMacosMenu class]],
                 "req06 slot0/keyWin: PrismMacosMenu detached from NSApp.mainMenu after teardown");
  }
  REQ06_EXPECT_EQ_I32(prism_macos_menu_live_object_count(), 0,
                      "req06 slot0/keyWin: menu_live == 0 after teardown");

  printf("  [ok] m02_1_req06_macos_app_menu_slot0_and_key_window_gating (menu_live=%d, runtime_clean=%d)\n",
         prism_macos_menu_live_object_count(),
         prism_bridge_runtime_is_clean());
}

static void test_m02_1_req06_macos_menu_command_source_and_f13_f24(void) {
  g_tests_run += 1;

  REQ06_EXPECT_EQ_I32(prism_macos_menu_live_object_count(), 0,
                      "req06 source/F24: menu_live == 0 before test");

  prism_macos_host_config_t cfg = prism_macos_host_default_config(PRISM_APP_KIND_WORKSPACE);
  cfg.logical_width = 1000.0;
  cfg.logical_height = 600.0;
  cfg.use_isolated_pasteboard = 1;

  prism_macos_host_t *host = prism_macos_host_create(&cfg);
  CHECK(host != NULL, "req06 source/F24: create host");
  CHECK_EQ_I32(prism_macos_host_render_frame(host), PRISM_OK, "req06 source/F24: render initial");

  prism_macos_host_stats_t st;
  prism_workspace_snapshot_t snap;

  @autoreleasepool {
    NSMenu *mainMenu = prism_macos_host_get_main_menu(host);
    NSWindow *win = prism_macos_host_get_nswindow(host);
    REQ06_EXPECT(mainMenu != nil && win != nil, "req06 source/F24: mainMenu & win valid");
    NSMenuItem *saveItem = prism_macos_host_menu_item_for_command(host, PRISM_WORKSPACE_CMD_SAVE);
    NSMenu *fileMenu = [saveItem menu];
    REQ06_EXPECT(fileMenu != nil, "req06 source/F24: File submenu owns Save item");

    /* 1. Direct menu click -> PRISM_MENU_COMMAND_SOURCE_MENU */
    if (fileMenu != nil) {
      NSInteger saveIdx = [fileMenu indexOfItem:saveItem];
      if (saveIdx >= 0) {
        [fileMenu performActionForItemAtIndex:saveIdx];
      }
    }
    st = prism_macos_host_get_stats(host);
    REQ06_EXPECT_EQ_I32(st.menu_last_command_source, PRISM_MENU_COMMAND_SOURCE_MENU,
                        "req06 source: direct menu click reports PRISM_MENU_COMMAND_SOURCE_MENU");
    REQ06_EXPECT_EQ_I32(st.menu_commands_via_menu, 1, "req06 source: via_menu == 1");
    REQ06_EXPECT_EQ_I32(st.menu_commands_via_accelerator, 0, "req06 source: via_accel == 0");

    /* 2. Direct AppKit [mainMenu performKeyEquivalent:] (NOT wrapper) -> PRISM_MENU_COMMAND_SOURCE_ACCELERATOR */
    NSEvent *cmdS = make_test_key_down_event(win, 0x01, @"s", @"s", NSEventModifierFlagCommand);
    REQ06_EXPECT([mainMenu performKeyEquivalent:cmdS] == YES,
                 "req06 source: direct [mainMenu performKeyEquivalent:Cmd+S] handled");
    st = prism_macos_host_get_stats(host);
    REQ06_EXPECT_EQ_I32(st.menu_last_command_source, PRISM_MENU_COMMAND_SOURCE_ACCELERATOR,
                        "req06 source: direct [mainMenu performKeyEquivalent:] reports ACCELERATOR");
    REQ06_EXPECT_EQ_I32(st.menu_commands_via_accelerator, 1, "req06 source: via_accel == 1");
    REQ06_EXPECT_EQ_I32(st.menu_commands_via_menu, 1, "req06 source: via_menu unchanged == 1");

    /* 3. Wrapper prism_macos_host_perform_menu_key_equivalent -> ACCELERATOR */
    const uint16_t u16_s[1] = {'s'};
    REQ06_EXPECT_EQ_I32(
        prism_macos_host_perform_menu_key_equivalent(host, 0x01, u16_s, 1, u16_s, 1, PRISM_MODIFIER_META),
        1, "req06 source: wrapper Cmd+S handled");
    st = prism_macos_host_get_stats(host);
    REQ06_EXPECT_EQ_I32(st.menu_last_command_source, PRISM_MENU_COMMAND_SOURCE_ACCELERATOR,
                        "req06 source: wrapper performKeyEquivalent reports ACCELERATOR");
    REQ06_EXPECT_EQ_I32(st.menu_commands_via_accelerator, 2, "req06 source: via_accel == 2");

    /* 4. Inject MenuUpdate covering F1..F24 (unique command_ids) + verify F0/F25 rejected by wire */
    test_menu_action_spec_t specs[24];
    char titles[24][16];
    for (int32_t f = 1; f <= 24; f++) {
      snprintf(titles[f - 1], sizeof(titles[f - 1]), "Action F%d", f);
      specs[f - 1].item_id = 500 + f;
      specs[f - 1].command_id = (f == 13) ? PRISM_WORKSPACE_CMD_NEW_ITEM
                                          : ((f == 24) ? PRISM_WORKSPACE_CMD_SAVE : (2000 + f));
      specs[f - 1].title = titles[f - 1];
      specs[f - 1].key_tag = PRISM_KEY_CODE_F;
      specs[f - 1].key_arg = f;
      specs[f - 1].modifiers = (f == 13 || f == 24) ? PRISM_MODIFIER_META : 0;
    }

    uint8_t wire_buf[8192];
    size_t wire_len = build_single_root_menu_update_for_test(
        wire_buf, sizeof(wire_buf), 900, 400, "Tools", specs, 24);
    REQ06_EXPECT(wire_len > 0, "req06 F1..F24: wire menu update built");
    REQ06_EXPECT_EQ_I32(
        prism_macos_host_apply_menu_update_for_test(host, wire_buf, (int32_t)wire_len),
        PRISM_OK, "req06 F1..F24: applied test menu update");
    st = prism_macos_host_get_stats(host);
    REQ06_EXPECT_EQ_I32(st.menu_decode_errors, 0, "req06 F1..F24: 0 decode errors");

    REQ06_EXPECT_EQ_I32((int32_t)[[mainMenu itemArray] count], 2,
                        "req06 F1..F24: mainMenu has slot 0 AppMenu + slot 1 Tools");
    if ([[mainMenu itemArray] count] >= 2) {
      REQ06_EXPECT([[[mainMenu itemAtIndex:1] title] isEqualToString:@"Tools"],
                   "req06 F1..F24: slot 1 == Tools");
    }

    int32_t fn_mismatches = 0;
    for (int32_t f = 1; f <= 24; f++) {
      NSMenuItem *it = prism_macos_host_menu_item_for_id(host, 500 + f);
      NSString *ke = (it != nil) ? [it keyEquivalent] : @"";
      unichar expected_u = (unichar)(NSF1FunctionKey + (f - 1));
      if (it == nil || [ke length] != 1 || [ke characterAtIndex:0] != expected_u) {
        fn_mismatches += 1;
      }
    }
    REQ06_EXPECT_EQ_I32(fn_mismatches, 0,
                        "req06 F1..F24: all 24 function keys map to NSF1FunctionKey..NSF24FunctionKey");

    /* Out-of-range F0 and F25 must be rejected cleanly by wire validation */
    test_menu_action_spec_t bad_f0_spec = {590, 2090, "Invalid F0", PRISM_KEY_CODE_F, 0, PRISM_MODIFIER_META};
    test_menu_action_spec_t bad_f25_spec = {591, 2091, "Invalid F25", PRISM_KEY_CODE_F, 25, PRISM_MODIFIER_META};
    uint8_t bad_buf[1024];
    prism_menu_update_view_t bad_view;
    int32_t bad_err = 0;
    size_t bad_len0 = build_single_root_menu_update_for_test(bad_buf, sizeof(bad_buf), 901, 401, "Bad0", &bad_f0_spec, 1);
    REQ06_EXPECT(bad_len0 > 0 && prism_decode_menu_update(bad_buf, bad_len0, &bad_view, &bad_err) != PRISM_OK,
                 "req06 F0 negative control rejected by wire validation");
    size_t bad_len25 = build_single_root_menu_update_for_test(bad_buf, sizeof(bad_buf), 902, 402, "Bad25", &bad_f25_spec, 1);
    REQ06_EXPECT(bad_len25 > 0 && prism_decode_menu_update(bad_buf, bad_len25, &bad_view, &bad_err) != PRISM_OK,
                 "req06 F25 negative control rejected by wire validation");

    REQ06_EXPECT_EQ_I32(prism_macos_host_query_workspace_snapshot(host, &snap), PRISM_OK, "snap before F13");
    int32_t cmds_before_fn = snap.app_menu_command_count;

    unichar u_f13 = (unichar)NSF13FunctionKey;
    NSString *s_f13 = [[NSString alloc] initWithCharacters:&u_f13 length:1];
    NSEvent *ev_f13 = make_test_key_down_event(win, 0x69, s_f13, s_f13, NSEventModifierFlagCommand);
    REQ06_EXPECT([mainMenu performKeyEquivalent:ev_f13] == YES,
                 "req06 F13: direct [mainMenu performKeyEquivalent:Cmd+F13] handled");
    st = prism_macos_host_get_stats(host);
    REQ06_EXPECT_EQ_I32(st.menu_last_command_source, PRISM_MENU_COMMAND_SOURCE_ACCELERATOR,
                        "req06 F13: direct [mainMenu performKeyEquivalent:] reports ACCELERATOR");
    REQ06_EXPECT_EQ_I32(prism_macos_host_query_workspace_snapshot(host, &snap), PRISM_OK, "snap after F13");
    REQ06_EXPECT_EQ_I32(snap.app_menu_command_count, cmds_before_fn + 1, "req06 F13 fired NEW_ITEM");
    REQ06_EXPECT_EQ_I32(snap.last_app_menu_command_id, PRISM_WORKSPACE_CMD_NEW_ITEM, "req06 F13 cmd == NEW_ITEM");

    const uint16_t u16_f24[1] = {(uint16_t)NSF24FunctionKey};
    REQ06_EXPECT_EQ_I32(
        prism_macos_host_perform_menu_key_equivalent(
            host, 0, u16_f24, 1, u16_f24, 1, PRISM_MODIFIER_META),
        1, "req06 F24: wrapper performKeyEquivalent Cmd+F24 handled");
    st = prism_macos_host_get_stats(host);
    REQ06_EXPECT_EQ_I32(st.menu_last_command_source, PRISM_MENU_COMMAND_SOURCE_ACCELERATOR,
                        "req06 F24: wrapper reports ACCELERATOR");
    REQ06_EXPECT_EQ_I32(prism_macos_host_query_workspace_snapshot(host, &snap), PRISM_OK, "snap after F24");
    REQ06_EXPECT_EQ_I32(snap.app_menu_command_count, cmds_before_fn + 2, "req06 F24 fired SAVE");
    REQ06_EXPECT_EQ_I32(snap.last_app_menu_command_id, PRISM_WORKSPACE_CMD_SAVE, "req06 F24 cmd == SAVE");
  }

  prism_session_diagnostics_t diag;
  prism_macos_host_stats_t final_st;
  REQ06_EXPECT_EQ_I32((int32_t)prism_macos_host_destroy(host, &diag, &final_st), 0,
                      "req06 source/F24: destroy clean");
  REQ06_EXPECT_EQ_I32(diag.is_strictly_clean, 1, "req06 source/F24: runtime strictly clean");
  REQ06_EXPECT_EQ_I32(prism_macos_menu_live_object_count(), 0, "req06 source/F24: menu_live == 0");

  printf("  [ok] m02_1_req06_macos_menu_command_source_and_f13_f24 (via_menu=%d, via_accel=%d, menu_live=%d)\n",
         final_st.menu_commands_via_menu,
         final_st.menu_commands_via_accelerator,
         prism_macos_menu_live_object_count());
}

static void test_m02_1_req06_macos_focus_priority_standard_edit_shortcuts(void) {
  g_tests_run += 1;

  REQ06_EXPECT_EQ_I32(prism_macos_menu_live_object_count(), 0,
                      "req06 edit-prio: menu_live == 0 before test");

  prism_macos_host_config_t cfg = prism_macos_host_default_config(PRISM_APP_KIND_WORKSPACE);
  cfg.logical_width = 1000.0;
  cfg.logical_height = 600.0;
  cfg.use_isolated_pasteboard = 1;

  prism_macos_host_t *host = prism_macos_host_create(&cfg);
  CHECK(host != NULL, "req06 edit-prio: create host");
  CHECK_EQ_I32(prism_macos_host_render_frame(host), PRISM_OK, "req06 edit-prio: render initial");

  const test_menu_action_spec_t specs[11] = {
      {601, PRISM_WORKSPACE_CMD_NEW_ITEM, "Global Copy", PRISM_KEY_CODE_CHAR, 'c', PRISM_MODIFIER_META},
      {602, PRISM_WORKSPACE_CMD_SAVE, "Global Paste", PRISM_KEY_CODE_CHAR, 'v', PRISM_MODIFIER_META},
      {603, PRISM_WORKSPACE_CMD_EXPORT_CSV, "Global Cut", PRISM_KEY_CODE_CHAR, 'x', PRISM_MODIFIER_META},
      {604, PRISM_WORKSPACE_CMD_RESET_SPLIT, "Global Undo", PRISM_KEY_CODE_CHAR, 'z', PRISM_MODIFIER_META},
      {605, 3001, "Global Redo Shift+Z", PRISM_KEY_CODE_CHAR, 'z',
       PRISM_MODIFIER_META | PRISM_MODIFIER_SHIFT},
      {606, 3002, "Global Redo Y", PRISM_KEY_CODE_CHAR, 'y', PRISM_MODIFIER_META},
      {607, 3003, "Global Select All", PRISM_KEY_CODE_CHAR, 'a', PRISM_MODIFIER_META},
      {608, 3004, "Global Save S", PRISM_KEY_CODE_CHAR, 's', PRISM_MODIFIER_META},
      {609, 3005, "Global Shift+C", PRISM_KEY_CODE_CHAR, 'c',
       PRISM_MODIFIER_META | PRISM_MODIFIER_SHIFT},
      {610, 3006, "Global Opt+C", PRISM_KEY_CODE_CHAR, 'c',
       PRISM_MODIFIER_META | PRISM_MODIFIER_ALT},
      {611, 3007, "Global F13", PRISM_KEY_CODE_F, 13, PRISM_MODIFIER_META},
  };
  uint8_t wire_buf[8192];
  size_t wire_len = build_single_root_menu_update_for_test(
      wire_buf, sizeof(wire_buf), 950, 450, "Edit", specs, 11);
  prism_interaction_state_t ist;
  prism_workspace_snapshot_t snap;
  prism_macos_host_stats_t st;

  REQ06_EXPECT(wire_len > 0, "req06 edit-prio: wire menu built");
  REQ06_EXPECT_EQ_I32(
      prism_macos_host_apply_menu_update_for_test(host, wire_buf, (int32_t)wire_len),
      PRISM_OK, "req06 edit-prio: applied conflicting Edit menu");
  st = prism_macos_host_get_stats(host);
  REQ06_EXPECT_EQ_I32(st.menu_decode_errors, 0, "req06 edit-prio: 0 decode errors");

  REQ06_EXPECT_EQ_I32(
      prism_macos_host_send_workspace_action(host, PRISM_WORKSPACE_ACTION_FOCUS_EDITOR, 0, 0),
      PRISM_OK, "req06 edit-prio: focus editor");
  REQ06_EXPECT_EQ_I32(prism_macos_host_query_interaction_state(host, &ist), PRISM_OK, "query ist focused");
  REQ06_EXPECT_EQ_I32(ist.has_focused_editor, 1, "req06 edit-prio: has_focused_editor == 1");

  const uint16_t u16_a[1] = {'a'};
  const uint16_t u16_c[1] = {'c'};
  const uint16_t u16_v[1] = {'v'};
  const uint16_t u16_x[1] = {'x'};
  const uint16_t u16_z[1] = {'z'};
  const uint16_t u16_Z[1] = {'Z'};
  const uint16_t u16_y[1] = {'y'};
  const uint16_t u16_s[1] = {'s'};
  const uint16_t u16_C[1] = {'C'};
  const uint16_t u16_hello[10] = {'H', 'e', 'l', 'l', 'o', 'P', 'r', 'i', 's', 'm'};

  REQ06_EXPECT_EQ_I32(
      prism_macos_host_send_ns_key_down(host, 0x00, u16_a, 1, u16_a, 1, PRISM_MODIFIER_META, 0),
      PRISM_OK, "seed select all");
  REQ06_EXPECT_EQ_I32(
      prism_macos_host_ime_insert_text(host, u16_hello, 10, -1, 0),
      PRISM_OK, "seed insert HelloPrism");
  const uint16_t u16_sentinel[3] = {'O', 'L', 'D'};
  REQ06_EXPECT_EQ_I32(prism_macos_host_pasteboard_write_utf16(host, u16_sentinel, 3), PRISM_OK, "seed pasteboard");

  @autoreleasepool {
    NSWindow *win = prism_macos_host_get_nswindow(host);
    NSView *view = prism_macos_host_get_nsview(host);
    NSMenu *mainMenu = prism_macos_host_get_main_menu(host);

    NSEvent *evA = make_test_key_down_event(win, 0x00, @"a", @"a", NSEventModifierFlagCommand);
    REQ06_EXPECT([win performKeyEquivalent:evA] == YES, "req06 edit-prio: [win performKeyEquivalent:Cmd+A] YES");
    int32_t sel_loc = -1, sel_len = -1;
    REQ06_EXPECT_EQ_I32(prism_macos_host_ime_selected_range(host, &sel_loc, &sel_len), 1, "sel after Cmd+A");
    REQ06_EXPECT_EQ_I32(sel_loc, 0, "req06 edit-prio: Cmd+A selected from 0");
    REQ06_EXPECT_EQ_I32(sel_len, 10, "req06 edit-prio: Cmd+A selected all 10 UTF-16 units");

    REQ06_EXPECT_EQ_I32(
        prism_macos_host_perform_menu_key_equivalent(host, 0x08, u16_c, 1, u16_c, 1, PRISM_MODIFIER_META),
        1, "req06 edit-prio: Cmd+C handled by editor");
    uint16_t pb_buf[32];
    int32_t pb_len = 0;
    REQ06_EXPECT_EQ_I32(prism_macos_host_pasteboard_read_utf16(host, pb_buf, 32, &pb_len), PRISM_OK, "read pb after Cmd+C");
    REQ06_EXPECT(u16_equals_ascii(pb_buf, pb_len, "HelloPrism"),
                 "req06 edit-prio: Cmd+C copied 'HelloPrism' to pasteboard");

    NSEvent *evX = make_test_key_down_event(win, 0x07, @"x", @"x", NSEventModifierFlagCommand);
    REQ06_EXPECT([win performKeyEquivalent:evX] == YES, "req06 edit-prio: [win performKeyEquivalent:Cmd+X] YES");
    uint16_t sub_buf[32];
    int32_t act_start = 0, act_len = 0, sub_len = 0;
    REQ06_EXPECT_EQ_I32(
        prism_macos_host_ime_attributed_substring(host, 0, 32, &act_start, &act_len, sub_buf, 32, &sub_len),
        PRISM_OK, "read editor after Cmd+X");
    REQ06_EXPECT_EQ_I32(sub_len, 0, "req06 edit-prio: Cmd+X emptied editor text");

    NSEvent *evZ = make_test_key_down_event(win, 0x06, @"z", @"z", NSEventModifierFlagCommand);
    REQ06_EXPECT([view performKeyEquivalent:evZ] == YES, "req06 edit-prio: [view performKeyEquivalent:Cmd+Z] YES");
    REQ06_EXPECT_EQ_I32(
        prism_macos_host_ime_attributed_substring(host, 0, 32, &act_start, &act_len, sub_buf, 32, &sub_len),
        PRISM_OK, "read editor after Cmd+Z");
    REQ06_EXPECT(u16_equals_ascii(sub_buf, sub_len, "HelloPrism"),
                 "req06 edit-prio: Cmd+Z restored 'HelloPrism'");

    REQ06_EXPECT_EQ_I32(
        prism_macos_host_perform_menu_key_equivalent(
            host, 0x06, u16_Z, 1, u16_z, 1, PRISM_MODIFIER_META | PRISM_MODIFIER_SHIFT),
        1, "req06 edit-prio: Cmd+Shift+Z handled by editor");
    REQ06_EXPECT_EQ_I32(
        prism_macos_host_ime_attributed_substring(host, 0, 32, &act_start, &act_len, sub_buf, 32, &sub_len),
        PRISM_OK, "read editor after Cmd+Shift+Z");
    REQ06_EXPECT_EQ_I32(sub_len, 0, "req06 edit-prio: Cmd+Shift+Z redid cut");

    REQ06_EXPECT_EQ_I32(
        prism_macos_host_perform_menu_key_equivalent(host, 0x06, u16_z, 1, u16_z, 1, PRISM_MODIFIER_META),
        1, "req06 edit-prio: second Cmd+Z handled by editor");
    NSEvent *evY = make_test_key_down_event(win, 0x10, @"y", @"y", NSEventModifierFlagCommand);
    REQ06_EXPECT([win performKeyEquivalent:evY] == YES, "req06 edit-prio: [win performKeyEquivalent:Cmd+Y] YES");
    REQ06_EXPECT_EQ_I32(
        prism_macos_host_ime_attributed_substring(host, 0, 32, &act_start, &act_len, sub_buf, 32, &sub_len),
        PRISM_OK, "read editor after Cmd+Y");
    REQ06_EXPECT_EQ_I32(sub_len, 0, "req06 edit-prio: Cmd+Y redid cut");

    REQ06_EXPECT_EQ_I32(
        prism_macos_host_perform_menu_key_equivalent(host, 0x09, u16_v, 1, u16_v, 1, PRISM_MODIFIER_META),
        1, "req06 edit-prio: Cmd+V handled by editor");
    REQ06_EXPECT_EQ_I32(
        prism_macos_host_ime_attributed_substring(host, 0, 32, &act_start, &act_len, sub_buf, 32, &sub_len),
        PRISM_OK, "read editor after Cmd+V");
    REQ06_EXPECT(u16_equals_ascii(sub_buf, sub_len, "HelloPrism"),
                 "req06 edit-prio: Cmd+V pasted 'HelloPrism' from pasteboard");

    /* The 6 unconditional edit shortcuts are always refused by mainMenu while editor focused;
     * Cmd+Y is refused when can_redo == 1 and passed through to mainMenu when can_redo == 0 (REQ-02). */
    NSEvent *direct_edit_events[6] = {
        make_test_key_down_event(win, 0x08, @"c", @"c", NSEventModifierFlagCommand),
        make_test_key_down_event(win, 0x09, @"v", @"v", NSEventModifierFlagCommand),
        make_test_key_down_event(win, 0x07, @"x", @"x", NSEventModifierFlagCommand),
        make_test_key_down_event(win, 0x06, @"z", @"z", NSEventModifierFlagCommand),
        make_test_key_down_event(win, 0x06, @"Z", @"z", NSEventModifierFlagCommand | NSEventModifierFlagShift),
        make_test_key_down_event(win, 0x00, @"a", @"a", NSEventModifierFlagCommand),
    };
    int32_t direct_hijacks = 0;
    for (int i = 0; i < 6; i++) {
      if ([mainMenu performKeyEquivalent:direct_edit_events[i]] != NO) {
        direct_hijacks += 1;
      }
    }
    REQ06_EXPECT_EQ_I32(direct_hijacks, 0,
                        "req06 edit-prio: [mainMenu performKeyEquivalent:] refuses 6 unconditional edit shortcuts while editor focused");
    /* Undo once so can_redo == 1 -> [mainMenu performKeyEquivalent:Cmd+Y] must also refuse! */
    REQ06_EXPECT_EQ_I32(
        prism_macos_host_perform_menu_key_equivalent(host, 0x06, u16_z, 1, u16_z, 1, PRISM_MODIFIER_META),
        1, "req06 edit-prio: Cmd+Z before Cmd+Y mainMenu refusal check");
    REQ06_EXPECT([mainMenu performKeyEquivalent:evY] == NO,
                 "req06 edit-prio: [mainMenu performKeyEquivalent:Cmd+Y] refuses when can_redo == 1");
    REQ06_EXPECT([win performKeyEquivalent:evY] == YES,
                 "req06 edit-prio: restore state via Cmd+Y redo");

    st = prism_macos_host_get_stats(host);
    REQ06_EXPECT_EQ_I32(prism_macos_host_query_workspace_snapshot(host, &snap), PRISM_OK, "snap after 7 edit shortcuts");
    REQ06_EXPECT_EQ_I32(st.menu_commands_dispatched, 0,
                        "req06 edit-prio: ZERO global menu commands hijacked during focused editor shortcuts");
    REQ06_EXPECT_EQ_I32(snap.app_menu_command_count, 0,
                        "req06 edit-prio: workspace app_menu_command_count == 0 during focused editor shortcuts");
    REQ06_EXPECT(st.editor_priority_shortcuts_handled >= 8,
                 "req06 edit-prio: editor_priority_shortcuts_handled recorded");

    REQ06_EXPECT_EQ_I32(
        prism_macos_host_perform_menu_key_equivalent(host, 0x01, u16_s, 1, u16_s, 1, PRISM_MODIFIER_META),
        1, "req06 edit-prio: Cmd+S still triggers global menu while editor focused");
    REQ06_EXPECT_EQ_I32(
        prism_macos_host_perform_menu_key_equivalent(
            host, 0x08, u16_C, 1, u16_c, 1, PRISM_MODIFIER_META | PRISM_MODIFIER_SHIFT),
        1, "req06 edit-prio: Cmd+Shift+C (non-edit) still triggers global menu while editor focused");
    REQ06_EXPECT_EQ_I32(
        prism_macos_host_perform_menu_key_equivalent(
            host, 0x08, u16_c, 1, u16_c, 1, PRISM_MODIFIER_META | PRISM_MODIFIER_ALT),
        1, "req06 edit-prio: Cmd+Opt+C (non-edit) still triggers global menu while editor focused");
    const uint16_t u16_f13[1] = {(uint16_t)NSF13FunctionKey};
    REQ06_EXPECT_EQ_I32(
        prism_macos_host_perform_menu_key_equivalent(
            host, 0x69, u16_f13, 1, u16_f13, 1, PRISM_MODIFIER_META),
        1, "req06 edit-prio: Cmd+F13 still triggers global menu while editor focused");
    st = prism_macos_host_get_stats(host);
    REQ06_EXPECT_EQ_I32(st.menu_commands_dispatched, 4,
                        "req06 edit-prio: 4 non-edit global shortcuts dispatched while editor focused");
    REQ06_EXPECT_EQ_I32(st.menu_commands_via_accelerator, 4,
                        "req06 edit-prio: all 4 reported PRISM_MENU_COMMAND_SOURCE_ACCELERATOR");

    const uint16_t u16_tab[1] = {'\t'};
    REQ06_EXPECT_EQ_I32(
        prism_macos_host_send_ns_key_down(host, 0x30, u16_tab, 1, u16_tab, 1, 0, 0),
        PRISM_OK, "req06 edit-prio: Tab moves focus off editor");
    REQ06_EXPECT_EQ_I32(prism_macos_host_query_interaction_state(host, &ist), PRISM_OK, "query ist blurred");
    REQ06_EXPECT_EQ_I32(ist.has_focused_editor, 0, "req06 edit-prio: has_focused_editor == 0 after Tab");

    REQ06_EXPECT_EQ_I32(
        prism_macos_host_perform_menu_key_equivalent(host, 0x08, u16_c, 1, u16_c, 1, PRISM_MODIFIER_META),
        1, "req06 blurred: Cmd+C triggers global menu");
    REQ06_EXPECT_EQ_I32(
        prism_macos_host_perform_menu_key_equivalent(host, 0x09, u16_v, 1, u16_v, 1, PRISM_MODIFIER_META),
        1, "req06 blurred: Cmd+V triggers global menu");
    REQ06_EXPECT_EQ_I32(
        prism_macos_host_perform_menu_key_equivalent(host, 0x07, u16_x, 1, u16_x, 1, PRISM_MODIFIER_META),
        1, "req06 blurred: Cmd+X triggers global menu");
    REQ06_EXPECT_EQ_I32(
        prism_macos_host_perform_menu_key_equivalent(host, 0x06, u16_z, 1, u16_z, 1, PRISM_MODIFIER_META),
        1, "req06 blurred: Cmd+Z triggers global menu");
    REQ06_EXPECT_EQ_I32(
        prism_macos_host_perform_menu_key_equivalent(
            host, 0x06, u16_Z, 1, u16_z, 1, PRISM_MODIFIER_META | PRISM_MODIFIER_SHIFT),
        1, "req06 blurred: Cmd+Shift+Z triggers global menu");
    REQ06_EXPECT_EQ_I32(
        prism_macos_host_perform_menu_key_equivalent(host, 0x10, u16_y, 1, u16_y, 1, PRISM_MODIFIER_META),
        1, "req06 blurred: Cmd+Y triggers global menu");
    REQ06_EXPECT_EQ_I32(
        prism_macos_host_perform_menu_key_equivalent(host, 0x00, u16_a, 1, u16_a, 1, PRISM_MODIFIER_META),
        1, "req06 blurred: Cmd+A triggers global menu");
    st = prism_macos_host_get_stats(host);
    REQ06_EXPECT_EQ_I32(st.menu_commands_dispatched, 11,
                        "req06 blurred: all 7 edit shortcuts fired global menu when no editor focused");
    REQ06_EXPECT_EQ_I32(st.menu_commands_via_accelerator, 11,
                        "req06 blurred: all 11 global shortcuts reported ACCELERATOR");
  }

  prism_session_diagnostics_t diag;
  prism_macos_host_stats_t final_st;
  REQ06_EXPECT_EQ_I32((int32_t)prism_macos_host_destroy(host, &diag, &final_st), 0,
                      "req06 edit-prio: destroy clean");
  REQ06_EXPECT_EQ_I32(diag.is_strictly_clean, 1, "req06 edit-prio: runtime strictly clean");
  REQ06_EXPECT_EQ_I32(final_st.ct_live_count, 0, "req06 edit-prio: ct_live == 0");
  REQ06_EXPECT_EQ_I32(prism_macos_menu_live_object_count(), 0, "req06 edit-prio: menu_live == 0");

  printf("  [ok] m02_1_req06_macos_focus_priority_standard_edit_shortcuts (editor_prio=%d, menu_accel=%d, menu_live=%d)\n",
         final_st.editor_priority_shortcuts_handled,
         final_st.menu_commands_via_accelerator,
         prism_macos_menu_live_object_count());
}

/* ---- Q-02 M-02.2 (REQ-05 & REQ-07): macOS RunLoop SURFACE_LOST auto-recovery, CADisplayLink no-fallback & focus/idle caret blink ---- */

#define M022_EXPECT(cond, msg)                                                                  \
  do {                                                                                          \
    if (!(cond)) {                                                                              \
      fprintf(stderr, "FAIL [%s:%d]: %s\n", __FILE__, __LINE__, (msg));                         \
      g_failures += 1;                                                                          \
    }                                                                                           \
  } while (0)

#define M022_EXPECT_EQ_I32(actual, expected, msg)                                               \
  do {                                                                                          \
    int32_t _a = (actual);                                                                      \
    int32_t _e = (expected);                                                                    \
    if (_a != _e) {                                                                             \
      fprintf(stderr, "FAIL [%s:%d]: %s (actual=%d expected=%d)\n", __FILE__, __LINE__, (msg),  \
              _a, _e);                                                                          \
      g_failures += 1;                                                                          \
    }                                                                                           \
  } while (0)

@interface PrismTestM022TimerHelper : NSObject
@property(nonatomic, assign) prism_macos_host_t *host;
@property(nonatomic, assign) int32_t mode; /* 0=mid-loop transient loss, 1=persistent failure cap, 2=fail-then-succeed */
@property(nonatomic, assign) int32_t step;
- (void)onTick:(NSTimer *)timer;
@end

@implementation PrismTestM022TimerHelper
- (void)onTick:(NSTimer *)timer {
  prism_macos_host_t *h = self.host;
  if (h == NULL) {
    [timer invalidate];
    return;
  }
  self.step += 1;
  if (self.mode == 0) {
    if (self.step == 1) {
      /* Inject surface loss live inside the active RunLoop and enqueue Click 2 via dispatch_event_only. */
      (void)prism_macos_host_inject_surface_loss(h);
      prism_host_event_t ev_down = prism_event_pointer_down(0, 96.0, 128.0, PRISM_MOUSE_BUTTON_LEFT, 1, 0);
      prism_host_event_t ev_up = prism_event_pointer_up(0, 96.0, 128.0, PRISM_MOUSE_BUTTON_LEFT, 1, 0);
      prism_host_event_t ev_leave = prism_event_pointer_leave_viewport(0);
      (void)prism_macos_host_dispatch_event_only(h, &ev_down);
      (void)prism_macos_host_dispatch_event_only(h, &ev_up);
      (void)prism_macos_host_dispatch_event_only(h, &ev_leave);
    } else if (self.step >= 4) {
      [timer invalidate];
      (void)prism_macos_host_request_close(h);
    }
  } else if (self.mode == 1) {
    if (self.step <= 5) {
      prism_host_event_t ev_vis = prism_event_visual_only_update();
      (void)prism_macos_host_dispatch_event_only(h, &ev_vis);
    } else {
      [timer invalidate];
      (void)prism_macos_host_request_close(h);
    }
  } else if (self.mode == 2) {
    /* Transient failure on step 1 -> fault clears before step 2 -> auto-recovery succeeds on step 2. */
    if (self.step == 1) {
      prism_host_event_t ev_vis = prism_event_visual_only_update();
      (void)prism_macos_host_dispatch_event_only(h, &ev_vis);
    } else if (self.step == 2) {
      (void)prism_macos_host_set_fail_surface_recovery_for_test(h, 0);
      prism_host_event_t ev_vis = prism_event_visual_only_update();
      (void)prism_macos_host_dispatch_event_only(h, &ev_vis);
    } else if (self.step >= 4) {
      [timer invalidate];
      (void)prism_macos_host_request_close(h);
    }
  }
}
@end

static void test_m02_2_req05_macos_run_loop_surface_loss_auto_recovery_and_retry_cap(
    prism_macos_backend_t requested_backend,
    const char *label) {
  g_tests_run += 1;
  prism_macos_host_config_t cfg = prism_macos_host_onscreen_config(PRISM_APP_KIND_DPI_SEAM_TEST);
  cfg.logical_width = 420.0;
  cfg.logical_height = 300.0;
  cfg.scale_factor = 1.25;
  cfg.requested_backend = requested_backend;
  cfg.vsync_coalescing = 1;
  cfg.caret_blink_interval_ms = 0;
  cfg.use_isolated_pasteboard = 1;

  /* Build cold-rendered reference window (Click 1 + visual update + Click 2 + exit). */
  prism_macos_host_config_t cold_cfg = prism_macos_host_default_config(PRISM_APP_KIND_DPI_SEAM_TEST);
  cold_cfg.logical_width = 420.0;
  cold_cfg.logical_height = 300.0;
  cold_cfg.scale_factor = 1.25;
  cold_cfg.requested_backend = requested_backend;
  cold_cfg.use_isolated_pasteboard = 1;
  prism_macos_host_t *win_cold = prism_macos_host_create(&cold_cfg);
  CHECK(win_cold != NULL, "req05 cold ref host created");
  if (win_cold == NULL) return;
  M022_EXPECT_EQ_I32(prism_macos_host_render_frame(win_cold), PRISM_OK, "req05 cold frame 0");
  M022_EXPECT_EQ_I32(prism_macos_host_send_ns_mouse_move(win_cold, 96.0, 128.0, 0), PRISM_OK, "req05 cold move");
  M022_EXPECT_EQ_I32(prism_macos_host_send_ns_mouse_down(win_cold, 96.0, 128.0, PRISM_MOUSE_BUTTON_LEFT, 1, 0), PRISM_OK, "req05 cold down 1");
  M022_EXPECT_EQ_I32(prism_macos_host_send_ns_mouse_up(win_cold, 96.0, 128.0, PRISM_MOUSE_BUTTON_LEFT, 1, 0), PRISM_OK, "req05 cold up 1");
  prism_host_event_t ev_vis = prism_event_visual_only_update();
  M022_EXPECT_EQ_I32(prism_macos_host_dispatch_event(win_cold, &ev_vis), PRISM_OK, "req05 cold vis");
  M022_EXPECT_EQ_I32(prism_macos_host_send_ns_mouse_down(win_cold, 96.0, 128.0, PRISM_MOUSE_BUTTON_LEFT, 1, 0), PRISM_OK, "req05 cold down 2");
  M022_EXPECT_EQ_I32(prism_macos_host_send_ns_mouse_up(win_cold, 96.0, 128.0, PRISM_MOUSE_BUTTON_LEFT, 1, 0), PRISM_OK, "req05 cold up 2");
  M022_EXPECT_EQ_I32(prism_macos_host_send_ns_mouse_exit(win_cold), PRISM_OK, "req05 cold exit");

  int32_t pw = 0, ph = 0;
  prism_macos_host_get_physical_size(win_cold, &pw, &ph);
  size_t fb_bytes = (size_t)pw * (size_t)ph * 4U;
  uint8_t *fb_cold = (uint8_t *)malloc(fb_bytes);
  uint8_t *fb_entry = (uint8_t *)malloc(fb_bytes);
  uint8_t *fb_mid = (uint8_t *)malloc(fb_bytes);
  CHECK(fb_cold != NULL && fb_entry != NULL && fb_mid != NULL, "req05 alloc pixel bufs");
  M022_EXPECT_EQ_I32(prism_macos_host_read_pixels(win_cold, fb_cold, fb_bytes), PRISM_OK, "req05 read cold pixels");

  /* Subtest A: Surface lost right before entering prism_macos_host_run_loop (entry auto-recovery). */
  prism_macos_host_t *win_entry = prism_macos_host_create(&cfg);
  M022_EXPECT(win_entry != NULL, "req05 win_entry created");
  if (win_entry != NULL) {
    M022_EXPECT_EQ_I32(prism_macos_host_render_frame(win_entry), PRISM_OK, "req05 win_entry frame 0");
    M022_EXPECT_EQ_I32(prism_macos_host_send_ns_mouse_move(win_entry, 96.0, 128.0, 0), PRISM_OK, "req05 entry move");
    M022_EXPECT_EQ_I32(prism_macos_host_send_ns_mouse_down(win_entry, 96.0, 128.0, PRISM_MOUSE_BUTTON_LEFT, 1, 0), PRISM_OK, "req05 entry down 1");
    M022_EXPECT_EQ_I32(prism_macos_host_send_ns_mouse_up(win_entry, 96.0, 128.0, PRISM_MOUSE_BUTTON_LEFT, 1, 0), PRISM_OK, "req05 entry up 1");
    M022_EXPECT_EQ_I32(prism_macos_host_dispatch_event_only(win_entry, &ev_vis), PRISM_OK, "req05 entry vis");
    int32_t rendered = 0;
    M022_EXPECT_EQ_I32(prism_macos_host_tick_vsync(win_entry, &rendered), PRISM_OK, "req05 entry tick 1");
    M022_EXPECT_EQ_I32(prism_macos_host_inject_surface_loss(win_entry), PRISM_OK, "req05 entry inject surface loss");
    M022_EXPECT_EQ_I32(prism_macos_host_send_ns_mouse_down(win_entry, 96.0, 128.0, PRISM_MOUSE_BUTTON_LEFT, 1, 0), PRISM_OK, "req05 entry coalesced down 2");
    M022_EXPECT_EQ_I32(prism_macos_host_send_ns_mouse_up(win_entry, 96.0, 128.0, PRISM_MOUSE_BUTTON_LEFT, 1, 0), PRISM_OK, "req05 entry coalesced up 2");
    M022_EXPECT_EQ_I32(prism_macos_host_send_ns_mouse_exit(win_entry), PRISM_OK, "req05 entry coalesced exit");
    M022_EXPECT_EQ_I32(prism_macos_host_run_loop(win_entry, 1, 1500), PRISM_OK, "req05 entry run_loop auto-recovered");
    prism_macos_host_stats_t st_entry = prism_macos_host_get_stats(win_entry);
    M022_EXPECT_EQ_I32(st_entry.run_loop_timed_out, 0, "req05 entry run_loop no timeout");
    M022_EXPECT_EQ_I32(st_entry.surface_loss_count, 1, "req05 entry surface_loss_count == 1");
    M022_EXPECT_EQ_I32(st_entry.surface_loss_rejects, 1, "req05 entry surface_loss_rejects == 1");
    M022_EXPECT_EQ_I32(st_entry.surface_auto_recovery_attempts, 1, "req05 entry auto_recovery_attempts == 1");
    M022_EXPECT_EQ_I32(st_entry.surface_auto_recovery_failures, 0, "req05 entry auto_recovery_failures == 0");
    M022_EXPECT_EQ_I32(st_entry.surface_recovery_count, 1, "req05 entry surface_recovery_count == 1");
    M022_EXPECT_EQ_I32(st_entry.surface_recovery_halted, 0, "req05 entry recovery not halted");
    int32_t read_rc = prism_macos_host_read_pixels(win_entry, fb_entry, fb_bytes);
    M022_EXPECT_EQ_I32(read_rc, PRISM_OK, "req05 read entry recovered pixels");
    if (read_rc == PRISM_OK) {
      M022_EXPECT(memcmp(fb_entry, fb_cold, fb_bytes) == 0,
                  "req05 entry auto-recovered pixels byte-exact with cold render");
    }
  }

  /* Subtest B: Live mid-RunLoop surface loss recovered inside macos_run_loop_vsync_step. */
  prism_macos_host_t *win_mid = prism_macos_host_create(&cfg);
  M022_EXPECT(win_mid != NULL, "req05 win_mid created");
  if (win_mid != NULL) {
    M022_EXPECT_EQ_I32(prism_macos_host_render_frame(win_mid), PRISM_OK, "req05 win_mid frame 0");
    M022_EXPECT_EQ_I32(prism_macos_host_send_ns_mouse_move(win_mid, 96.0, 128.0, 0), PRISM_OK, "req05 mid move");
    M022_EXPECT_EQ_I32(prism_macos_host_send_ns_mouse_down(win_mid, 96.0, 128.0, PRISM_MOUSE_BUTTON_LEFT, 1, 0), PRISM_OK, "req05 mid down 1");
    M022_EXPECT_EQ_I32(prism_macos_host_send_ns_mouse_up(win_mid, 96.0, 128.0, PRISM_MOUSE_BUTTON_LEFT, 1, 0), PRISM_OK, "req05 mid up 1");
    M022_EXPECT_EQ_I32(prism_macos_host_dispatch_event_only(win_mid, &ev_vis), PRISM_OK, "req05 mid vis");
    int32_t rendered = 0;
    M022_EXPECT_EQ_I32(prism_macos_host_tick_vsync(win_mid, &rendered), PRISM_OK, "req05 mid tick 1");
    {
      PrismTestM022TimerHelper *helper = [[PrismTestM022TimerHelper alloc] init];
      helper.host = win_mid;
      helper.mode = 0;
      NSTimer *t = [NSTimer timerWithTimeInterval:0.030
                                           target:helper
                                         selector:@selector(onTick:)
                                         userInfo:nil
                                          repeats:YES];
      [[NSRunLoop mainRunLoop] addTimer:t forMode:NSRunLoopCommonModes];
      M022_EXPECT_EQ_I32(prism_macos_host_run_loop(win_mid, 0, 1500), PRISM_OK, "req05 mid run_loop ok");
      [t invalidate];
      helper.host = NULL;
    }
    prism_macos_host_stats_t st_mid = prism_macos_host_get_stats(win_mid);
    M022_EXPECT_EQ_I32(st_mid.run_loop_timed_out, 0, "req05 mid run_loop no timeout");
    M022_EXPECT_EQ_I32(st_mid.surface_loss_count, 1, "req05 mid surface_loss_count == 1");
    M022_EXPECT_EQ_I32(st_mid.surface_loss_rejects, 1, "req05 mid surface_loss_rejects == 1");
    M022_EXPECT_EQ_I32(st_mid.surface_auto_recovery_attempts, 1, "req05 mid auto_recovery_attempts == 1");
    M022_EXPECT_EQ_I32(st_mid.surface_auto_recovery_failures, 0, "req05 mid auto_recovery_failures == 0");
    M022_EXPECT_EQ_I32(st_mid.surface_recovery_count, 1, "req05 mid surface_recovery_count == 1");
    M022_EXPECT_EQ_I32(st_mid.surface_recovery_halted, 0, "req05 mid recovery not halted");
    M022_EXPECT(st_mid.vsync_frames_rendered >= 2, "req05 mid recovery counted in vsync_frames_rendered");
    int32_t read_rc = prism_macos_host_read_pixels(win_mid, fb_mid, fb_bytes);
    M022_EXPECT_EQ_I32(read_rc, PRISM_OK, "req05 read mid recovered pixels");
    if (read_rc == PRISM_OK) {
      M022_EXPECT(memcmp(fb_mid, fb_cold, fb_bytes) == 0,
                  "req05 mid-RunLoop auto-recovered pixels byte-exact with cold render");
    }
  }

  /* Subtest C: Persistent surface recovery failure hits anti-infinite-loop cap of 3 and stops retrying. */
  prism_macos_host_t *win_cap = prism_macos_host_create(&cfg);
  prism_macos_host_stats_t st_cap;
  memset(&st_cap, 0, sizeof(st_cap));
  M022_EXPECT(win_cap != NULL, "req05 win_cap created");
  if (win_cap != NULL) {
    M022_EXPECT_EQ_I32(prism_macos_host_render_frame(win_cap), PRISM_OK, "req05 win_cap frame 0");
    M022_EXPECT_EQ_I32(prism_macos_host_set_fail_surface_recovery_for_test(win_cap, 1), PRISM_OK, "req05 enable fail recovery");
    M022_EXPECT_EQ_I32(prism_macos_host_inject_surface_loss(win_cap), PRISM_OK, "req05 cap inject surface loss");
    {
      PrismTestM022TimerHelper *helper = [[PrismTestM022TimerHelper alloc] init];
      helper.host = win_cap;
      helper.mode = 1;
      NSTimer *t = [NSTimer timerWithTimeInterval:0.030
                                           target:helper
                                         selector:@selector(onTick:)
                                         userInfo:nil
                                          repeats:YES];
      [[NSRunLoop mainRunLoop] addTimer:t forMode:NSRunLoopCommonModes];
      M022_EXPECT_EQ_I32(prism_macos_host_run_loop(win_cap, 0, 2000), PRISM_OK, "req05 cap run_loop ok");
      [t invalidate];
      helper.host = NULL;
    }
    st_cap = prism_macos_host_get_stats(win_cap);
    M022_EXPECT_EQ_I32(st_cap.run_loop_timed_out, 0, "req05 cap run_loop did not spin/timeout");
    M022_EXPECT_EQ_I32(st_cap.surface_auto_recovery_attempts, 3, "req05 cap attempts strictly capped at 3");
    M022_EXPECT_EQ_I32(st_cap.surface_auto_recovery_failures, 3, "req05 cap failures == 3");
    M022_EXPECT_EQ_I32(st_cap.surface_recovery_count, 0, "req05 cap recovery_count == 0");
    M022_EXPECT_EQ_I32(st_cap.surface_recovery_halted, 1, "req05 cap recovery_halted == 1");
    M022_EXPECT_EQ_I32(st_cap.last_surface_recovery_error, PRISM_ERR_MACOS_SURFACE_LOST, "req05 cap recorded error");
    M022_EXPECT_EQ_I32(st_cap.surface_loss_rejects, 3, "req05 cap halted before wasting extra rejects");

    /* Once fault clears, manual recovery succeeds and clears halted flag. */
    M022_EXPECT_EQ_I32(prism_macos_host_set_fail_surface_recovery_for_test(win_cap, 0), PRISM_OK, "req05 clear fail recovery");
    M022_EXPECT_EQ_I32(prism_macos_host_recover_surface(win_cap), PRISM_OK, "req05 manual recovery after halt ok");
    prism_macos_host_stats_t st_cap_after = prism_macos_host_get_stats(win_cap);
    M022_EXPECT_EQ_I32(st_cap_after.surface_recovery_halted, 0, "req05 halted cleared after recovery");
    M022_EXPECT_EQ_I32(st_cap_after.last_surface_recovery_error, PRISM_OK, "req05 last error cleared");
    M022_EXPECT_EQ_I32(st_cap_after.surface_recovery_count, 1, "req05 manual recovery_count == 1");
  }

  /* Subtest D: Single failed recovery followed by successful recovery resets consecutive failure counter. */
  prism_macos_host_t *win_reset = prism_macos_host_create(&cfg);
  prism_macos_host_stats_t st_reset;
  memset(&st_reset, 0, sizeof(st_reset));
  M022_EXPECT(win_reset != NULL, "req05 win_reset created");
  if (win_reset != NULL) {
    M022_EXPECT_EQ_I32(prism_macos_host_render_frame(win_reset), PRISM_OK, "req05 win_reset frame 0");
    M022_EXPECT_EQ_I32(prism_macos_host_set_fail_surface_recovery_for_test(win_reset, 1), PRISM_OK, "req05 reset enable 1st fail");
    M022_EXPECT_EQ_I32(prism_macos_host_inject_surface_loss(win_reset), PRISM_OK, "req05 reset inject surface loss");
    {
      PrismTestM022TimerHelper *helper = [[PrismTestM022TimerHelper alloc] init];
      helper.host = win_reset;
      helper.mode = 2;
      NSTimer *t = [NSTimer timerWithTimeInterval:0.035
                                           target:helper
                                         selector:@selector(onTick:)
                                         userInfo:nil
                                          repeats:YES];
      [[NSRunLoop mainRunLoop] addTimer:t forMode:NSRunLoopCommonModes];
      M022_EXPECT_EQ_I32(prism_macos_host_run_loop(win_reset, 0, 2000), PRISM_OK, "req05 reset run_loop ok");
      [t invalidate];
      helper.host = NULL;
    }
    st_reset = prism_macos_host_get_stats(win_reset);
    M022_EXPECT_EQ_I32(st_reset.run_loop_timed_out, 0, "req05 reset run_loop no timeout");
    M022_EXPECT_EQ_I32(st_reset.surface_auto_recovery_attempts, 2, "req05 reset attempts == 2 (1 fail + 1 succeed)");
    M022_EXPECT_EQ_I32(st_reset.surface_auto_recovery_failures, 1, "req05 reset failures == 1");
    M022_EXPECT_EQ_I32(st_reset.surface_recovery_count, 1, "req05 reset recovery_count == 1");
    M022_EXPECT_EQ_I32(st_reset.surface_recovery_halted, 0, "req05 reset halted == 0");
    M022_EXPECT_EQ_I32(st_reset.last_surface_recovery_error, PRISM_OK, "req05 reset last_error cleared");
  }

  prism_session_diagnostics_t d1, d2, d3, d4, d5;
  prism_macos_host_stats_t f1, f2, f3, f4, f5;
  if (win_entry != NULL) M022_EXPECT_EQ_I32((int32_t)prism_macos_host_destroy(win_entry, &d1, &f1), 0, "req05 win_entry leaked 0");
  if (win_mid != NULL) M022_EXPECT_EQ_I32((int32_t)prism_macos_host_destroy(win_mid, &d2, &f2), 0, "req05 win_mid leaked 0");
  if (win_cap != NULL) M022_EXPECT_EQ_I32((int32_t)prism_macos_host_destroy(win_cap, &d3, &f3), 0, "req05 win_cap leaked 0");
  if (win_reset != NULL) M022_EXPECT_EQ_I32((int32_t)prism_macos_host_destroy(win_reset, &d4, &f4), 0, "req05 win_reset leaked 0");
  M022_EXPECT_EQ_I32((int32_t)prism_macos_host_destroy(win_cold, &d5, &f5), 0, "req05 win_cold leaked 0");
  free(fb_cold);
  free(fb_entry);
  free(fb_mid);
  M022_EXPECT_EQ_I32(d5.is_strictly_clean, 1, "req05 runtime strictly clean");
  M022_EXPECT_EQ_I32(prism_macos_text_global_live_count(), 0, "req05 ct_live == 0");
  M022_EXPECT_EQ_I32(prism_macos_menu_live_object_count(), 0, "req05 menu_live == 0");
  M022_EXPECT_EQ_I32(prism_macos_a11y_live_element_count(), 0, "req05 a11y_live == 0");

  printf("  [ok] m02_2_req05_macos_run_loop_surface_loss_auto_recovery (%s, entry=1 mid=1 cap=%d/3 reset=%d/2)\n",
         label,
         st_cap.surface_auto_recovery_failures,
         st_reset.surface_recovery_count);
}

static void test_m02_2_req07_macos_display_link_no_fallback_timer_and_fallback_path(void) {
  g_tests_run += 1;

  /* Subtest A: Default macOS 14+ CADisplayLink path -> fb_ticks == 0, dl_ticks >= 1. */
  prism_macos_host_config_t cfg = prism_macos_host_onscreen_config(PRISM_APP_KIND_WORKSPACE);
  cfg.logical_width = 900.0;
  cfg.logical_height = 600.0;
  cfg.scale_factor = 1.0;
  cfg.vsync_coalescing = 1;
  cfg.caret_blink_interval_ms = 40;
  cfg.use_isolated_pasteboard = 1;

  prism_macos_host_t *host_dl = prism_macos_host_create(&cfg);
  CHECK(host_dl != NULL, "req07 dl host created");
  if (host_dl == NULL) return;
  M022_EXPECT_EQ_I32(prism_macos_host_render_frame(host_dl), PRISM_OK, "req07 dl initial render");
  M022_EXPECT_EQ_I32(prism_macos_host_send_workspace_action(host_dl, PRISM_WORKSPACE_ACTION_FOCUS_EDITOR, 0, 0),
                     PRISM_OK, "req07 dl focus editor");
  M022_EXPECT_EQ_I32(prism_macos_host_run_loop(host_dl, 3, 5000), PRISM_OK, "req07 dl run_loop ok");
  prism_macos_host_stats_t st_dl = prism_macos_host_get_stats(host_dl);
  M022_EXPECT_EQ_I32(st_dl.run_loop_timed_out, 0, "req07 dl no timeout");
  M022_EXPECT_EQ_I32(st_dl.display_link_active, 0, "req07 dl invalidated after run_loop");
  M022_EXPECT_EQ_I32(st_dl.vsync_fallback_timer_active, 0, "req07 dl fallback inactive after run_loop");
  if (st_dl.display_link_available == 1) {
    M022_EXPECT(st_dl.display_link_ticks >= 1, "req07 dl_api==1 -> dl_ticks >= 1");
    M022_EXPECT_EQ_I32(st_dl.fallback_timer_ticks, 0, "req07 dl_api==1 -> fb_ticks == 0 (no 62.5Hz fallback)");
  }

  prism_session_diagnostics_t d_dl;
  prism_macos_host_stats_t f_dl;
  M022_EXPECT_EQ_I32((int32_t)prism_macos_host_destroy(host_dl, &d_dl, &f_dl), 0, "req07 dl leaked 0");
  M022_EXPECT_EQ_I32(f_dl.caret_blink_timer_active, 0, "req07 dl blink timer 0 on destroy");
  M022_EXPECT_EQ_I32(f_dl.display_link_active, 0, "req07 dl active 0 on destroy");
  M022_EXPECT_EQ_I32(f_dl.vsync_fallback_timer_active, 0, "req07 dl fallback 0 on destroy");
  M022_EXPECT_EQ_I32(d_dl.is_strictly_clean, 1, "req07 dl strictly clean");

  /* Subtest B: Fallback path when CADisplayLink unavailable -> fb_ticks >= 1, dl_ticks == 0. */
  prism_macos_host_t *host_fb = prism_macos_host_create(&cfg);
  CHECK(host_fb != NULL, "req07 fb host created");
  if (host_fb == NULL) return;
  M022_EXPECT_EQ_I32(prism_macos_host_set_disable_display_link_for_test(host_fb, 1), PRISM_OK, "req07 disable dl");
  M022_EXPECT_EQ_I32(prism_macos_host_render_frame(host_fb), PRISM_OK, "req07 fb initial render");
  M022_EXPECT_EQ_I32(prism_macos_host_send_workspace_action(host_fb, PRISM_WORKSPACE_ACTION_FOCUS_EDITOR, 0, 0),
                     PRISM_OK, "req07 fb focus editor");
  M022_EXPECT_EQ_I32(prism_macos_host_run_loop(host_fb, 3, 5000), PRISM_OK, "req07 fb run_loop ok");
  prism_macos_host_stats_t st_fb = prism_macos_host_get_stats(host_fb);
  M022_EXPECT_EQ_I32(st_fb.run_loop_timed_out, 0, "req07 fb no timeout");
  M022_EXPECT_EQ_I32(st_fb.display_link_available, 0, "req07 fb dl_api == 0");
  M022_EXPECT_EQ_I32(st_fb.display_link_ticks, 0, "req07 fb dl_ticks == 0");
  M022_EXPECT(st_fb.fallback_timer_ticks >= 1, "req07 fb dl_api==0 -> fb_ticks >= 1");
  M022_EXPECT(st_fb.vsync_frames_rendered >= 3, "req07 fb rendered >= 3 frames");
  M022_EXPECT(st_fb.caret_blink_ticks >= 1, "req07 fb blink_ticks >= 1");

  prism_session_diagnostics_t d_fb;
  prism_macos_host_stats_t f_fb;
  M022_EXPECT_EQ_I32((int32_t)prism_macos_host_destroy(host_fb, &d_fb, &f_fb), 0, "req07 fb leaked 0");
  M022_EXPECT_EQ_I32(f_fb.caret_blink_timer_active, 0, "req07 fb blink timer 0 on destroy");
  M022_EXPECT_EQ_I32(f_fb.vsync_fallback_timer_active, 0, "req07 fb fallback 0 on destroy");
  M022_EXPECT_EQ_I32(d_fb.is_strictly_clean, 1, "req07 fb strictly clean");

  printf("  [ok] m02_2_req07_macos_display_link_no_fallback (dl_api=%d dl_ticks=%d fb_ticks=%d | fallback_fb_ticks=%d)\n",
         st_dl.display_link_available,
         st_dl.display_link_ticks,
         st_dl.fallback_timer_ticks,
         st_fb.fallback_timer_ticks);
}

static void test_m02_2_req07_macos_caret_blink_idle_focus_transitions_and_resign_become_key(void) {
  g_tests_run += 1;
  prism_macos_host_config_t cfg = prism_macos_host_onscreen_config(PRISM_APP_KIND_WORKSPACE);
  cfg.logical_width = 900.0;
  cfg.logical_height = 600.0;
  cfg.scale_factor = 1.0;
  cfg.vsync_coalescing = 1;
  cfg.caret_blink_interval_ms = 35;
  cfg.use_isolated_pasteboard = 1;

  prism_macos_host_t *host = prism_macos_host_create(&cfg);
  CHECK(host != NULL, "req07 blink host created");
  if (host == NULL) return;

  /* 1. Immediately after create & render (no focused editor): timer MUST stay inactive. */
  prism_macos_host_stats_t st = prism_macos_host_get_stats(host);
  M022_EXPECT_EQ_I32(st.window_has_focus, 1, "req07 initial window_has_focus == 1");
  M022_EXPECT_EQ_I32(st.has_focused_editor, 0, "req07 initial has_focused_editor == 0");
  M022_EXPECT_EQ_I32(st.caret_blink_timer_active, 0, "req07 no focused editor -> blink timer inactive after create");

  M022_EXPECT_EQ_I32(prism_macos_host_render_frame(host), PRISM_OK, "req07 initial render");
  st = prism_macos_host_get_stats(host);
  M022_EXPECT_EQ_I32(st.caret_blink_timer_active, 0, "req07 no focused editor -> blink timer inactive after render");

  /* Run idle RunLoop for 150ms (>4 blink intervals) without focused editor -> 0 blink ticks, 0 commits, 0 draws. */
  int32_t commits_idle0 = st.commit_calls;
  int32_t draws_idle0 = st.backing_draw_count;
  int32_t vsync_idle0 = st.vsync_frames_rendered;
  M022_EXPECT_EQ_I32(prism_macos_host_run_loop(host, 0, 150), PRISM_OK, "req07 idle no-editor run_loop");
  st = prism_macos_host_get_stats(host);
  M022_EXPECT_EQ_I32(st.caret_blink_timer_active, 0, "req07 idle no-editor blink timer still 0");
  M022_EXPECT_EQ_I32(st.caret_blink_ticks, 0, "req07 idle no-editor 0 blink ticks");
  M022_EXPECT_EQ_I32(st.commit_calls, commits_idle0, "req07 idle no-editor 0 redundant commits");
  M022_EXPECT_EQ_I32(st.backing_draw_count, draws_idle0, "req07 idle no-editor 0 redundant draws");
  M022_EXPECT_EQ_I32(st.vsync_frames_rendered, vsync_idle0, "req07 idle no-editor 0 redundant vsync frames");
  if (st.display_link_available == 1) {
    M022_EXPECT_EQ_I32(st.fallback_timer_ticks, 0, "req07 idle no-editor fb_ticks == 0");
  }

  /* 2. FOCUS_EDITOR transitions 0 -> 1 immediately BEFORE run_loop. */
  M022_EXPECT_EQ_I32(prism_macos_host_send_workspace_action(host, PRISM_WORKSPACE_ACTION_FOCUS_EDITOR, 0, 0),
                     PRISM_OK, "req07 FOCUS_EDITOR");
  st = prism_macos_host_get_stats(host);
  M022_EXPECT_EQ_I32(st.has_focused_editor, 1, "req07 FOCUS_EDITOR -> has_focused_editor == 1");
  M022_EXPECT_EQ_I32(st.caret_blink_timer_active, 1, "req07 FOCUS_EDITOR -> blink timer immediately active before run_loop");

  /* 3. Tab away (in vsync_coalescing=1 -> dispatch_event_only) transitions 1 -> 0 immediately. */
  const uint16_t u16_tab[1] = {0x0009};
  M022_EXPECT_EQ_I32(prism_macos_host_send_ns_key_down(host, 0x30, u16_tab, 1, u16_tab, 1, 0, 0),
                     PRISM_OK, "req07 Tab away from editor");
  prism_interaction_state_t istate;
  M022_EXPECT_EQ_I32(prism_macos_host_query_interaction_state(host, &istate), PRISM_OK, "req07 query istate after Tab");
  M022_EXPECT_EQ_I32(istate.has_focused_editor, 0, "req07 Tab moved focus off editor");
  st = prism_macos_host_get_stats(host);
  M022_EXPECT_EQ_I32(st.has_focused_editor, 0, "req07 host cached has_focused_editor == 0");
  M022_EXPECT_EQ_I32(st.caret_blink_timer_active, 0, "req07 Tab off editor -> blink timer immediately inactive");
  int32_t rendered = 0;
  M022_EXPECT_EQ_I32(prism_macos_host_tick_vsync(host, &rendered), PRISM_OK, "req07 flush Tab frame");

  /* 4. Re-focus editor, then windowDidResignKey: pauses blink timer with 0 redundant frames while resigned. */
  M022_EXPECT_EQ_I32(prism_macos_host_send_workspace_action(host, PRISM_WORKSPACE_ACTION_FOCUS_EDITOR, 0, 0),
                     PRISM_OK, "req07 re-focus editor");
  st = prism_macos_host_get_stats(host);
  M022_EXPECT_EQ_I32(st.caret_blink_timer_active, 1, "req07 re-focused -> blink timer active");

  M022_EXPECT_EQ_I32(prism_macos_host_trigger_resign_key(host), PRISM_OK, "req07 trigger resignKey");
  st = prism_macos_host_get_stats(host);
  M022_EXPECT_EQ_I32(st.window_has_focus, 0, "req07 resignKey -> window_has_focus == 0");
  M022_EXPECT_EQ_I32(st.has_focused_editor, 1, "req07 resignKey preserves editor focus state");
  M022_EXPECT_EQ_I32(st.caret_blink_timer_active, 0, "req07 resignKey -> blink timer immediately paused");

  int32_t commits_resign = st.commit_calls;
  int32_t draws_resign = st.backing_draw_count;
  int32_t blinks_resign = st.caret_blink_ticks;
  M022_EXPECT_EQ_I32(prism_macos_host_run_loop(host, 0, 150), PRISM_OK, "req07 resigned run_loop");
  st = prism_macos_host_get_stats(host);
  M022_EXPECT_EQ_I32(st.caret_blink_timer_active, 0, "req07 resigned -> blink timer stays 0");
  M022_EXPECT_EQ_I32(st.caret_blink_ticks, blinks_resign, "req07 resigned -> 0 blink ticks");
  M022_EXPECT_EQ_I32(st.commit_calls, commits_resign, "req07 resigned -> 0 redundant commits");
  M022_EXPECT_EQ_I32(st.backing_draw_count, draws_resign, "req07 resigned -> 0 redundant draws");

  /* 5. windowDidBecomeKey: resumes blink timer automatically and drives real blink micro-damage draws. */
  M022_EXPECT_EQ_I32(prism_macos_host_trigger_become_key(host), PRISM_OK, "req07 trigger becomeKey");
  st = prism_macos_host_get_stats(host);
  M022_EXPECT_EQ_I32(st.window_has_focus, 1, "req07 becomeKey -> window_has_focus == 1");
  M022_EXPECT_EQ_I32(st.caret_blink_timer_active, 1, "req07 becomeKey -> blink timer immediately resumed");

  int32_t commits_resume = st.commit_calls;
  int32_t draws_resume = st.backing_draw_count;
  int32_t blinks_resume = st.caret_blink_ticks;
  M022_EXPECT_EQ_I32(prism_macos_host_run_loop(host, 2, 3000), PRISM_OK, "req07 resumed run_loop");
  st = prism_macos_host_get_stats(host);
  M022_EXPECT_EQ_I32(st.run_loop_timed_out, 0, "req07 resumed run_loop no timeout");
  M022_EXPECT(st.caret_blink_ticks - blinks_resume >= 1, "req07 resumed -> >= 1 blink tick");
  M022_EXPECT(st.commit_calls - commits_resume >= 2, "req07 resumed -> >= 2 commits");
  M022_EXPECT(st.backing_draw_count - draws_resume >= 1, "req07 resumed -> >= 1 real micro-damage draw");

  /* 6. becomeKey when NO editor focused does NOT activate blink timer; interval 0 disables timer. */
  M022_EXPECT_EQ_I32(prism_macos_host_send_ns_key_down(host, 0x30, u16_tab, 1, u16_tab, 1, 0, 0),
                     PRISM_OK, "req07 Tab off editor before becomeKey negative check");
  M022_EXPECT_EQ_I32(prism_macos_host_tick_vsync(host, &rendered), PRISM_OK, "req07 flush 2nd Tab");
  M022_EXPECT_EQ_I32(prism_macos_host_trigger_resign_key(host), PRISM_OK, "req07 resignKey no-editor");
  M022_EXPECT_EQ_I32(prism_macos_host_trigger_become_key(host), PRISM_OK, "req07 becomeKey no-editor");
  st = prism_macos_host_get_stats(host);
  M022_EXPECT_EQ_I32(st.window_has_focus, 1, "req07 becomeKey no-editor window_has_focus == 1");
  M022_EXPECT_EQ_I32(st.has_focused_editor, 0, "req07 becomeKey no-editor has_focused_editor == 0");
  M022_EXPECT_EQ_I32(st.caret_blink_timer_active, 0, "req07 becomeKey no-editor -> blink timer stays 0");

  M022_EXPECT_EQ_I32(prism_macos_host_send_workspace_action(host, PRISM_WORKSPACE_ACTION_FOCUS_EDITOR, 0, 0),
                     PRISM_OK, "req07 focus editor before interval=0 check");
  M022_EXPECT_EQ_I32(prism_macos_host_get_stats(host).caret_blink_timer_active, 1, "req07 active before interval=0");
  M022_EXPECT_EQ_I32(prism_macos_host_set_caret_blink_interval_ms(host, 0), PRISM_OK, "req07 set interval=0");
  M022_EXPECT_EQ_I32(prism_macos_host_get_stats(host).caret_blink_timer_active, 0, "req07 interval=0 stops timer");

  prism_session_diagnostics_t final_diag;
  prism_macos_host_stats_t final_stats;
  M022_EXPECT_EQ_I32((int32_t)prism_macos_host_destroy(host, &final_diag, &final_stats), 0, "req07 blink host leaked 0");
  M022_EXPECT_EQ_I32(final_stats.caret_blink_timer_active, 0, "req07 blink timer 0 on destroy");
  M022_EXPECT_EQ_I32(final_diag.is_strictly_clean, 1, "req07 blink host strictly clean");
  M022_EXPECT_EQ_I32(prism_macos_text_global_live_count(), 0, "req07 blink ct_live == 0");
  M022_EXPECT_EQ_I32(prism_macos_menu_live_object_count(), 0, "req07 blink menu_live == 0");
  M022_EXPECT_EQ_I32(prism_macos_a11y_live_element_count(), 0, "req07 blink a11y_live == 0");

  printf("  [ok] m02_2_req07_macos_caret_blink_idle_focus_and_resign_become_key (resumed_blinks=%d, resumed_draws=%d)\n",
         st.caret_blink_ticks - blinks_resume,
         st.backing_draw_count - draws_resume);
}

/* 4x4 RGBA8 PNG: top 2 rows opaque cyan (20, 200, 230, 255), bottom 2 rows semi-transparent orange (200, 100, 50, 128). */
static const uint8_t kM012TestPng4x4[82] = {
    0x89U, 0x50U, 0x4EU, 0x47U, 0x0DU, 0x0AU, 0x1AU, 0x0AU, 0x00U, 0x00U, 0x00U, 0x0DU, 0x49U, 0x48U, 0x44U, 0x52U,
    0x00U, 0x00U, 0x00U, 0x04U, 0x00U, 0x00U, 0x00U, 0x04U, 0x08U, 0x06U, 0x00U, 0x00U, 0x00U, 0xA9U, 0xF1U, 0x9EU,
    0x7EU, 0x00U, 0x00U, 0x00U, 0x19U, 0x49U, 0x44U, 0x41U, 0x54U, 0x78U, 0xDAU, 0x63U, 0x10U, 0x39U, 0xF1U, 0xECU,
    0x3FU, 0x32U, 0x66U, 0xC0U, 0x10U, 0x38U, 0x91U, 0x62U, 0xD4U, 0x80U, 0x8CU, 0x31U, 0x04U, 0x00U, 0x5AU, 0xC3U,
    0x24U, 0xF9U, 0xBCU, 0x27U, 0xCEU, 0xB5U, 0x00U, 0x00U, 0x00U, 0x00U, 0x49U, 0x45U, 0x4EU, 0x44U, 0xAEU, 0x42U,
    0x60U, 0x82U,
};

/* 8x8 baseline JPEG: vivid blue (20, 110, 240). */
static const uint8_t kM012TestJpeg8x8[777] = {
    0xFFU, 0xD8U, 0xFFU, 0xE0U, 0x00U, 0x10U, 0x4AU, 0x46U, 0x49U, 0x46U, 0x00U, 0x01U, 0x01U, 0x00U, 0x00U, 0x48U,
    0x00U, 0x48U, 0x00U, 0x00U, 0xFFU, 0xE1U, 0x00U, 0x4CU, 0x45U, 0x78U, 0x69U, 0x66U, 0x00U, 0x00U, 0x4DU, 0x4DU,
    0x00U, 0x2AU, 0x00U, 0x00U, 0x00U, 0x08U, 0x00U, 0x01U, 0x87U, 0x69U, 0x00U, 0x04U, 0x00U, 0x00U, 0x00U, 0x01U,
    0x00U, 0x00U, 0x00U, 0x1AU, 0x00U, 0x00U, 0x00U, 0x00U, 0x00U, 0x03U, 0xA0U, 0x01U, 0x00U, 0x03U, 0x00U, 0x00U,
    0x00U, 0x01U, 0x00U, 0x01U, 0x00U, 0x00U, 0xA0U, 0x02U, 0x00U, 0x04U, 0x00U, 0x00U, 0x00U, 0x01U, 0x00U, 0x00U,
    0x00U, 0x08U, 0xA0U, 0x03U, 0x00U, 0x04U, 0x00U, 0x00U, 0x00U, 0x01U, 0x00U, 0x00U, 0x00U, 0x08U, 0x00U, 0x00U,
    0x00U, 0x00U, 0xFFU, 0xEDU, 0x00U, 0x38U, 0x50U, 0x68U, 0x6FU, 0x74U, 0x6FU, 0x73U, 0x68U, 0x6FU, 0x70U, 0x20U,
    0x33U, 0x2EU, 0x30U, 0x00U, 0x38U, 0x42U, 0x49U, 0x4DU, 0x04U, 0x04U, 0x00U, 0x00U, 0x00U, 0x00U, 0x00U, 0x00U,
    0x38U, 0x42U, 0x49U, 0x4DU, 0x04U, 0x25U, 0x00U, 0x00U, 0x00U, 0x00U, 0x00U, 0x10U, 0xD4U, 0x1DU, 0x8CU, 0xD9U,
    0x8FU, 0x00U, 0xB2U, 0x04U, 0xE9U, 0x80U, 0x09U, 0x98U, 0xECU, 0xF8U, 0x42U, 0x7EU, 0xFFU, 0xC0U, 0x00U, 0x11U,
    0x08U, 0x00U, 0x08U, 0x00U, 0x08U, 0x03U, 0x01U, 0x22U, 0x00U, 0x02U, 0x11U, 0x01U, 0x03U, 0x11U, 0x01U, 0xFFU,
    0xC4U, 0x00U, 0x1FU, 0x00U, 0x00U, 0x01U, 0x05U, 0x01U, 0x01U, 0x01U, 0x01U, 0x01U, 0x01U, 0x00U, 0x00U, 0x00U,
    0x00U, 0x00U, 0x00U, 0x00U, 0x00U, 0x01U, 0x02U, 0x03U, 0x04U, 0x05U, 0x06U, 0x07U, 0x08U, 0x09U, 0x0AU, 0x0BU,
    0xFFU, 0xC4U, 0x00U, 0xB5U, 0x10U, 0x00U, 0x02U, 0x01U, 0x03U, 0x03U, 0x02U, 0x04U, 0x03U, 0x05U, 0x05U, 0x04U,
    0x04U, 0x00U, 0x00U, 0x01U, 0x7DU, 0x01U, 0x02U, 0x03U, 0x00U, 0x04U, 0x11U, 0x05U, 0x12U, 0x21U, 0x31U, 0x41U,
    0x06U, 0x13U, 0x51U, 0x61U, 0x07U, 0x22U, 0x71U, 0x14U, 0x32U, 0x81U, 0x91U, 0xA1U, 0x08U, 0x23U, 0x42U, 0xB1U,
    0xC1U, 0x15U, 0x52U, 0xD1U, 0xF0U, 0x24U, 0x33U, 0x62U, 0x72U, 0x82U, 0x09U, 0x0AU, 0x16U, 0x17U, 0x18U, 0x19U,
    0x1AU, 0x25U, 0x26U, 0x27U, 0x28U, 0x29U, 0x2AU, 0x34U, 0x35U, 0x36U, 0x37U, 0x38U, 0x39U, 0x3AU, 0x43U, 0x44U,
    0x45U, 0x46U, 0x47U, 0x48U, 0x49U, 0x4AU, 0x53U, 0x54U, 0x55U, 0x56U, 0x57U, 0x58U, 0x59U, 0x5AU, 0x63U, 0x64U,
    0x65U, 0x66U, 0x67U, 0x68U, 0x69U, 0x6AU, 0x73U, 0x74U, 0x75U, 0x76U, 0x77U, 0x78U, 0x79U, 0x7AU, 0x83U, 0x84U,
    0x85U, 0x86U, 0x87U, 0x88U, 0x89U, 0x8AU, 0x92U, 0x93U, 0x94U, 0x95U, 0x96U, 0x97U, 0x98U, 0x99U, 0x9AU, 0xA2U,
    0xA3U, 0xA4U, 0xA5U, 0xA6U, 0xA7U, 0xA8U, 0xA9U, 0xAAU, 0xB2U, 0xB3U, 0xB4U, 0xB5U, 0xB6U, 0xB7U, 0xB8U, 0xB9U,
    0xBAU, 0xC2U, 0xC3U, 0xC4U, 0xC5U, 0xC6U, 0xC7U, 0xC8U, 0xC9U, 0xCAU, 0xD2U, 0xD3U, 0xD4U, 0xD5U, 0xD6U, 0xD7U,
    0xD8U, 0xD9U, 0xDAU, 0xE1U, 0xE2U, 0xE3U, 0xE4U, 0xE5U, 0xE6U, 0xE7U, 0xE8U, 0xE9U, 0xEAU, 0xF1U, 0xF2U, 0xF3U,
    0xF4U, 0xF5U, 0xF6U, 0xF7U, 0xF8U, 0xF9U, 0xFAU, 0xFFU, 0xC4U, 0x00U, 0x1FU, 0x01U, 0x00U, 0x03U, 0x01U, 0x01U,
    0x01U, 0x01U, 0x01U, 0x01U, 0x01U, 0x01U, 0x01U, 0x00U, 0x00U, 0x00U, 0x00U, 0x00U, 0x00U, 0x01U, 0x02U, 0x03U,
    0x04U, 0x05U, 0x06U, 0x07U, 0x08U, 0x09U, 0x0AU, 0x0BU, 0xFFU, 0xC4U, 0x00U, 0xB5U, 0x11U, 0x00U, 0x02U, 0x01U,
    0x02U, 0x04U, 0x04U, 0x03U, 0x04U, 0x07U, 0x05U, 0x04U, 0x04U, 0x00U, 0x01U, 0x02U, 0x77U, 0x00U, 0x01U, 0x02U,
    0x03U, 0x11U, 0x04U, 0x05U, 0x21U, 0x31U, 0x06U, 0x12U, 0x41U, 0x51U, 0x07U, 0x61U, 0x71U, 0x13U, 0x22U, 0x32U,
    0x81U, 0x08U, 0x14U, 0x42U, 0x91U, 0xA1U, 0xB1U, 0xC1U, 0x09U, 0x23U, 0x33U, 0x52U, 0xF0U, 0x15U, 0x62U, 0x72U,
    0xD1U, 0x0AU, 0x16U, 0x24U, 0x34U, 0xE1U, 0x25U, 0xF1U, 0x17U, 0x18U, 0x19U, 0x1AU, 0x26U, 0x27U, 0x28U, 0x29U,
    0x2AU, 0x35U, 0x36U, 0x37U, 0x38U, 0x39U, 0x3AU, 0x43U, 0x44U, 0x45U, 0x46U, 0x47U, 0x48U, 0x49U, 0x4AU, 0x53U,
    0x54U, 0x55U, 0x56U, 0x57U, 0x58U, 0x59U, 0x5AU, 0x63U, 0x64U, 0x65U, 0x66U, 0x67U, 0x68U, 0x69U, 0x6AU, 0x73U,
    0x74U, 0x75U, 0x76U, 0x77U, 0x78U, 0x79U, 0x7AU, 0x82U, 0x83U, 0x84U, 0x85U, 0x86U, 0x87U, 0x88U, 0x89U, 0x8AU,
    0x92U, 0x93U, 0x94U, 0x95U, 0x96U, 0x97U, 0x98U, 0x99U, 0x9AU, 0xA2U, 0xA3U, 0xA4U, 0xA5U, 0xA6U, 0xA7U, 0xA8U,
    0xA9U, 0xAAU, 0xB2U, 0xB3U, 0xB4U, 0xB5U, 0xB6U, 0xB7U, 0xB8U, 0xB9U, 0xBAU, 0xC2U, 0xC3U, 0xC4U, 0xC5U, 0xC6U,
    0xC7U, 0xC8U, 0xC9U, 0xCAU, 0xD2U, 0xD3U, 0xD4U, 0xD5U, 0xD6U, 0xD7U, 0xD8U, 0xD9U, 0xDAU, 0xE2U, 0xE3U, 0xE4U,
    0xE5U, 0xE6U, 0xE7U, 0xE8U, 0xE9U, 0xEAU, 0xF2U, 0xF3U, 0xF4U, 0xF5U, 0xF6U, 0xF7U, 0xF8U, 0xF9U, 0xFAU, 0xFFU,
    0xDBU, 0x00U, 0x43U, 0x00U, 0x01U, 0x01U, 0x01U, 0x01U, 0x01U, 0x01U, 0x02U, 0x01U, 0x01U, 0x02U, 0x02U, 0x02U,
    0x02U, 0x02U, 0x02U, 0x03U, 0x02U, 0x02U, 0x02U, 0x02U, 0x03U, 0x04U, 0x03U, 0x03U, 0x03U, 0x03U, 0x03U, 0x04U,
    0x05U, 0x04U, 0x04U, 0x04U, 0x04U, 0x04U, 0x04U, 0x05U, 0x05U, 0x05U, 0x05U, 0x05U, 0x05U, 0x05U, 0x05U, 0x06U,
    0x06U, 0x06U, 0x06U, 0x06U, 0x06U, 0x07U, 0x07U, 0x07U, 0x07U, 0x07U, 0x08U, 0x08U, 0x08U, 0x08U, 0x08U, 0x08U,
    0x08U, 0x08U, 0x08U, 0x08U, 0xFFU, 0xDBU, 0x00U, 0x43U, 0x01U, 0x01U, 0x01U, 0x01U, 0x02U, 0x02U, 0x02U, 0x03U,
    0x02U, 0x02U, 0x03U, 0x08U, 0x05U, 0x05U, 0x05U, 0x08U, 0x08U, 0x08U, 0x08U, 0x08U, 0x08U, 0x08U, 0x08U, 0x08U,
    0x08U, 0x08U, 0x08U, 0x08U, 0x08U, 0x08U, 0x08U, 0x08U, 0x08U, 0x08U, 0x08U, 0x08U, 0x08U, 0x08U, 0x08U, 0x08U,
    0x08U, 0x08U, 0x08U, 0x08U, 0x08U, 0x08U, 0x08U, 0x08U, 0x08U, 0x08U, 0x08U, 0x08U, 0x08U, 0x08U, 0x08U, 0x08U,
    0x08U, 0x08U, 0x08U, 0x08U, 0x08U, 0x08U, 0x08U, 0x08U, 0x08U, 0xFFU, 0xDDU, 0x00U, 0x04U, 0x00U, 0x01U, 0xFFU,
    0xDAU, 0x00U, 0x0CU, 0x03U, 0x01U, 0x00U, 0x02U, 0x11U, 0x03U, 0x11U, 0x00U, 0x3FU, 0x00U, 0xF8U, 0x3EU, 0x8AU,
    0x28U, 0xAFU, 0xFAU, 0x80U, 0x3FU, 0xC3U, 0xF3U, 0xFFU, 0xD9U,
};

static void test_m01_2_macos_imageio_prmi_decode_update_scope_and_errors(
    prism_macos_backend_t backend,
    const char *label) {
  g_tests_run += 1;
  prism_macos_host_config_t cfg = prism_macos_host_default_config(PRISM_APP_KIND_COUNTER);
  cfg.use_image_probe = 1;
  cfg.logical_width = 320.0;
  cfg.logical_height = 180.0;
  cfg.scale_factor = 1.0;
  cfg.requested_backend = backend;

  prism_macos_host_t *host = prism_macos_host_create(&cfg);
  CHECK(host != NULL, "m01_2 image probe host created");
  uint64_t wh = prism_macos_host_get_window_handle(host);

  /* Frame 0: MoonBit PRMI delivers padded-stride RGBA8 (1001 red) & scoped (2002 green). */
  CHECK_EQ_I32(prism_macos_host_render_frame(host), PRISM_OK, "image probe frame 0");
  int32_t pw = 0, ph = 0;
  prism_macos_host_get_physical_size(host, &pw, &ph);
  size_t fb_bytes = (size_t)pw * (size_t)ph * 4U;
  uint8_t *fb = (uint8_t *)malloc(fb_bytes);
  CHECK(fb != NULL, "alloc image probe fb");
  CHECK_EQ_I32(prism_macos_host_read_pixels(host, fb, fb_bytes), PRISM_OK, "read f0 pixels");

  uint8_t px[4];
  sample_pixel(fb, pw, ph, 40, 40, px);
  CHECK(px[0] >= 225 && px[1] <= 35 && px[2] <= 55, "slot 1 (1001 padded RGBA8) rendered red");
  sample_pixel(fb, pw, ph, 120, 40, px);
  CHECK(px[0] <= 35 && px[1] >= 195 && px[2] <= 75, "slot 2 (2002 scoped RGBA8) rendered green");
  sample_pixel(fb, pw, ph, 200, 40, px);
  CHECK(px[0] >= 245 && px[1] >= 245 && px[2] >= 245, "slot 3 (3003 unregistered) stays white");

  /* Register real PNG (opaque cyan top + semi-transparent orange bottom) via MoonBit -> PRMI -> ImageIO. */
  CHECK_EQ_I32(
      prism_bridge_window_register_image_encoded(wh, 3003, kM012TestPng4x4, sizeof(kM012TestPng4x4)),
      3003,
      "register real PNG on 3003");
  CHECK_EQ_I32(prism_macos_host_render_frame(host), PRISM_OK, "render PNG frame");
  uint8_t straight_top[4] = {0}, straight_bot[4] = {0};
  CHECK_EQ_I32(prism_macos_host_get_image_pixel_for_test(host, 3003, 1, 0, straight_top), PRISM_OK,
               "read decoded straight RGBA8 top pixel");
  CHECK_EQ_I32(prism_macos_host_get_image_pixel_for_test(host, 3003, 1, 3, straight_bot), PRISM_OK,
               "read decoded straight RGBA8 semi-transparent bottom pixel");
  CHECK(abs((int)straight_top[0] - 20) <= 2 && abs((int)straight_top[1] - 200) <= 2 &&
            abs((int)straight_top[2] - 230) <= 2 && straight_top[3] == 255,
        "ImageIO PNG top pixel decoded to exact straight RGBA8");
  CHECK(abs((int)straight_bot[0] - 200) <= 3 && abs((int)straight_bot[1] - 100) <= 3 &&
            abs((int)straight_bot[2] - 50) <= 3 && abs((int)straight_bot[3] - 128) <= 2,
        "ImageIO PNG semi-transparent pixel unpremultiplied accurately to straight RGBA8");
  CHECK_EQ_I32(prism_macos_host_read_pixels(host, fb, fb_bytes), PRISM_OK, "read PNG rendered pixels");
  sample_pixel(fb, pw, ph, 200, 20, px);
  CHECK(px[0] <= 40 && px[1] >= 180 && px[2] >= 210, "PNG top half rendered cyan");
  sample_pixel(fb, pw, ph, 200, 56, px);
  CHECK(px[0] >= 210 && px[1] >= 160 && px[1] <= 195 && px[2] >= 135 && px[2] <= 170,
        "PNG semi-transparent orange bottom half blended over white without dark-fringe");

  /* Atomic cross-source update 3003 -> real JPEG (vivid blue): old CGImageRef must be released. */
  prism_macos_host_stats_t st_before_jpg = prism_macos_host_get_stats(host);
  CHECK_EQ_I32(
      prism_bridge_window_update_image_encoded(wh, 3003, kM012TestJpeg8x8, sizeof(kM012TestJpeg8x8)),
      PRISM_OK,
      "update 3003 to real JPEG");
  CHECK_EQ_I32(prism_macos_host_render_frame(host), PRISM_OK, "render JPEG frame");
  prism_macos_host_stats_t st_after_jpg = prism_macos_host_get_stats(host);
  CHECK(st_after_jpg.image_cg_release_count > st_before_jpg.image_cg_release_count,
        "atomic update released previous CGImageRef");
  CHECK_EQ_I32(prism_macos_host_read_pixels(host, fb, fb_bytes), PRISM_OK, "read JPEG rendered pixels");
  sample_pixel(fb, pw, ph, 200, 40, px);
  CHECK(px[0] <= 45 && px[1] >= 90 && px[1] <= 135 && px[2] >= 215,
        "ImageIO JPEG rendered vivid blue");

  /* Write real PNG to non-ASCII UTF-16 temp file and update 3003 via FilePath. */
  NSString *tmp_dir = NSTemporaryDirectory();
  NSString *tmp_file = [tmp_dir stringByAppendingPathComponent:
      [NSString stringWithFormat:@"prism_图标_%u_%d.png", (unsigned)getpid(), (int)backend]];
  NSData *png_data = [NSData dataWithBytes:kM012TestPng4x4 length:sizeof(kM012TestPng4x4)];
  CHECK([png_data writeToFile:tmp_file atomically:YES], "write non-ASCII PNG temp file");
  NSUInteger u16_len = tmp_file.length;
  uint16_t *u16_buf = (uint16_t *)malloc(u16_len * sizeof(uint16_t));
  CHECK(u16_buf != NULL, "alloc u16 path buf");
  [tmp_file getCharacters:u16_buf range:NSMakeRange(0, u16_len)];
  CHECK_EQ_I32(
      prism_bridge_window_update_image_file_utf16(wh, 3003, u16_buf, (int32_t)u16_len),
      PRISM_OK,
      "update 3003 to non-ASCII FilePath");
  free(u16_buf);
  CHECK_EQ_I32(prism_macos_host_render_frame(host), PRISM_OK, "render FilePath PNG frame");
  CHECK_EQ_I32(prism_macos_host_read_pixels(host, fb, fb_bytes), PRISM_OK, "read FilePath pixels");
  sample_pixel(fb, pw, ph, 200, 20, px);
  CHECK(px[0] <= 40 && px[1] >= 180 && px[2] >= 210, "ImageIO FilePath PNG rendered cyan");
  (void)[[NSFileManager defaultManager] removeItemAtPath:tmp_file error:nil];

  /* Negative / error paths: corrupt PNG, corrupt JPEG, missing file, malformed PRMI packet. */
  prism_macos_host_stats_t st_err0 = prism_macos_host_get_stats(host);
  static const uint8_t kCorruptPng[16] = {
      0x89U, 0x50U, 0x4EU, 0x47U, 0x0DU, 0x0AU, 0x1AU, 0x0AU,
      0xDEU, 0xADU, 0xBEU, 0xEFU, 0x01U, 0x02U, 0x03U, 0x04U};
  static const uint8_t kCorruptJpg[12] = {
      0xFFU, 0xD8U, 0xFFU, 0xE0U, 0x00U, 0x02U, 0xBAU, 0xADU, 0xF0U, 0x0DU, 0x00U, 0x00U};
  CHECK_EQ_I32(prism_bridge_window_update_image_encoded(wh, 3003, kCorruptPng, sizeof(kCorruptPng)),
               PRISM_OK,
               "enqueue corrupt PNG update");
  CHECK_EQ_I32(prism_macos_host_render_frame(host), PRISM_OK, "render after corrupt PNG survives");
  CHECK_EQ_I32(prism_bridge_window_register_image_encoded(wh, 4004, kCorruptJpg, sizeof(kCorruptJpg)),
               4004,
               "enqueue corrupt JPEG on 4004");
  uint16_t missing_path[22] = {
      '/', 'n', 'o', 'n', 'e', 'x', 'i', 's', 't', '_', 'p', 'r', 'i', 's', 'm', '_', 0x56FEU, '.', 'p', 'n', 'g', 'x'};
  CHECK_EQ_I32(prism_bridge_window_register_image_file_utf16(wh, 4005, missing_path, 22),
               4005,
               "enqueue missing file on 4005");
  CHECK_EQ_I32(prism_macos_host_render_frame(host), PRISM_OK, "render after corrupt JPEG + missing file survives");
  uint8_t bad_prmi[16] = {0x50U, 0x52U, 0x4DU, 0x49U, 0};
  CHECK(prism_macos_host_apply_image_update_for_test(host, bad_prmi, sizeof(bad_prmi)) < 0,
        "truncated PRMI rejected cleanly");
  prism_macos_host_stats_t st_err1 = prism_macos_host_get_stats(host);
  CHECK(st_err1.image_decode_errors >= st_err0.image_decode_errors + 4,
        "corrupt PNG + corrupt JPEG + missing file + malformed PRMI all incremented image_decode_errors");
  /* Idempotent removal of failed-to-decode IDs 4004 & 4005 (N-03). */
  CHECK_EQ_I32(prism_bridge_window_release_image(wh, 4004), 1, "release failed 4004");
  CHECK_EQ_I32(prism_bridge_window_release_image(wh, 4005), 1, "release failed 4005");
  CHECK_EQ_I32(prism_macos_host_render_frame(host), PRISM_OK, "idempotent removal of undecoded IDs succeeds");

  /* Click toggle button at (80, 104) to unmount dynamic OwnerScope -> 2002 removed & erased. */
  CHECK_EQ_I32(prism_macos_host_send_ns_mouse_down(host, 80.0, 104.0, PRISM_MOUSE_BUTTON_LEFT, 1, 0),
               PRISM_OK, "click down toggle scoped image");
  CHECK_EQ_I32(prism_macos_host_send_ns_mouse_up(host, 80.0, 104.0, PRISM_MOUSE_BUTTON_LEFT, 1, 0),
               PRISM_OK, "click up toggle scoped image");
  CHECK_EQ_I32((int32_t)prism_macos_host_image_live_count(host), 2,
               "only 1001 and 3003 remain live after scope unmount of 2002");
  CHECK_EQ_I32(prism_macos_host_read_pixels(host, fb, fb_bytes), PRISM_OK, "read post-unmount pixels");
  sample_pixel(fb, pw, ph, 120, 40, px);
  CHECK(px[0] >= 245 && px[1] >= 245 && px[2] >= 245, "unmounted scoped image slot 2 erased back to white");

  free(fb);
  prism_session_diagnostics_t final_diag;
  prism_macos_host_stats_t final_stats;
  CHECK_EQ_I32((int32_t)prism_macos_host_destroy(host, &final_diag, &final_stats), 0, "destroy image probe leaked 0");
  CHECK_EQ_I32(final_diag.is_strictly_clean, 1, "image probe strictly clean");
  CHECK_EQ_I32(final_stats.image_live_count, 0, "image_live_count == 0 after destroy");
  CHECK_EQ_I32(prism_macos_host_global_image_live_count(), 0, "global image_live == 0");
  CHECK_EQ_I32(prism_macos_host_global_cg_image_live_count(), 0, "global cg_image_live == 0");
  printf("  [ok] m01_2_macos_imageio_prmi_decode_update_scope_and_errors (%s, upserts=%d, errors=%d, cg_rel=%d)\n",
         label,
         final_stats.image_wire_upserts_applied,
         final_stats.image_decode_errors,
         final_stats.image_cg_release_count);
}

static void test_m01_2_macos_workspace_zero_manual_preregister_icon(
    prism_macos_backend_t backend,
    const char *label) {
  g_tests_run += 1;
  prism_macos_host_config_t cfg = prism_macos_host_default_config(PRISM_APP_KIND_WORKSPACE);
  cfg.logical_width = 1000.0;
  cfg.logical_height = 600.0;
  cfg.scale_factor = 1.0;
  cfg.requested_backend = backend;

  prism_macos_host_t *host = prism_macos_host_create(&cfg);
  CHECK(host != NULL, "zero-prereg workspace host created");
  /* Deliberately DO NOT call prism_macos_host_register_image_rgba8_with_id(..., 1001, ...)! */
  CHECK_EQ_I32((int32_t)prism_macos_host_image_live_count(host), 0, "image_live == 0 before Frame 0");
  CHECK_EQ_I32(prism_macos_host_render_frame(host), PRISM_OK, "workspace Frame 0 with MoonBit PRMI");
  CHECK_EQ_I32((int32_t)prism_macos_host_image_live_count(host), 1, "MoonBit auto-registered image 1001");

  prism_macos_host_stats_t st0 = prism_macos_host_get_stats(host);
  CHECK(st0.image_wire_upserts_applied >= 1, "PRMI upsert applied on Frame 0");
  CHECK(st0.image_draw_calls >= 1 && st0.image_cg_alloc_count >= 1,
        "workspace toolbar icon uploaded & rasterized without manual C registration");

  int32_t pw = 0, ph = 0;
  prism_macos_host_get_physical_size(host, &pw, &ph);
  size_t fb_bytes = (size_t)pw * (size_t)ph * 4U;
  uint8_t *fb = (uint8_t *)malloc(fb_bytes);
  CHECK(fb != NULL, "alloc zero-prereg workspace fb");
  CHECK_EQ_I32(prism_macos_host_read_pixels(host, fb, fb_bytes), PRISM_OK, "read workspace f0 pixels");

  /* Center (702, 18) must be vivid magenta jewel core; outer facet (693, 9) must be violet/indigo! */
  uint8_t center_px[4], outer_px[4];
  sample_pixel(fb, pw, ph, 702, 18, center_px);
  sample_pixel(fb, pw, ph, 693, 9, outer_px);
  CHECK(center_px[0] >= 200 && center_px[1] <= 70 && center_px[2] >= 130,
        "zero-prereg workspace icon center is vivid magenta");
  CHECK(outer_px[2] >= 150 && (int)outer_px[2] > (int)outer_px[0] + 20,
        "zero-prereg workspace icon outer facet is indigo/violet (true MoonBit emblem)");
  free(fb);

  prism_session_diagnostics_t final_diag;
  prism_macos_host_stats_t final_stats;
  CHECK_EQ_I32((int32_t)prism_macos_host_destroy(host, &final_diag, &final_stats), 0, "destroy zero-prereg ws");
  CHECK_EQ_I32(final_diag.is_strictly_clean, 1, "zero-prereg ws strictly clean");
  CHECK_EQ_I32(final_stats.image_live_count, 0, "zero-prereg ws image_live == 0");
  CHECK_EQ_I32(prism_macos_host_global_image_live_count(), 0, "global image_live == 0");
  CHECK_EQ_I32(prism_macos_host_global_cg_image_live_count(), 0, "global cg_image_live == 0");
  printf("  [ok] m01_2_macos_workspace_zero_manual_preregister_icon (%s, center=(%u,%u,%u) outer=(%u,%u,%u))\n",
         label,
         (unsigned)center_px[0], (unsigned)center_px[1], (unsigned)center_px[2],
         (unsigned)outer_px[0], (unsigned)outer_px[1], (unsigned)outer_px[2]);
}

/* ---- Q-03 M-02.2 (REQ-03 & REQ-04): macOS monotonic clock VSync, 0Hz idle, ScrollView & external WindowConfig ---- */

static void test_m02_2_macos_monotonic_clock_tooltip_smooth_scroll_and_idle_convergence(void) {
  g_tests_run += 1;

  prism_macos_host_config_t cfg = prism_macos_host_onscreen_config(PRISM_APP_KIND_CUSTOM);
  cfg.use_clock_probe = 1;
  cfg.logical_width = 360.0;
  cfg.logical_height = 280.0;
  cfg.scale_factor = 1.0;
  cfg.vsync_coalescing = 1;
  cfg.caret_blink_interval_ms = 0;
  cfg.use_isolated_pasteboard = 1;

  prism_macos_host_t *host = prism_macos_host_create(&cfg);
  CHECK(host != NULL, "m02_2 macos clock_probe host created");
  if (host == NULL) return;

  CHECK_EQ_I32(prism_macos_host_set_clock_override_ms(host, 1, -1), PRISM_ERR_INVALID_ARG,
               "m02_2 negative clock override rejected");
  CHECK_EQ_I32(prism_macos_host_set_clock_override_ms(host, 1, 0), PRISM_OK, "m02_2 clock = 0");
  CHECK_EQ_I32(prism_macos_host_render_frame(host), PRISM_OK, "m02_2 render frame 0");
  CHECK_EQ_I32(prism_macos_host_find_drawn_text_id_ascii(host, "CLOCK_PROBE_TOOLTIP_500MS"), 0,
               "m02_2 tooltip absent at frame 0");
  CHECK_EQ_I32(prism_macos_host_get_stats(host).has_active_timers, 0, "m02_2 initial timers == 0");

  /* REQ-04 Rule 1: 10s idle wakeup -> sync clock BEFORE PointerMove prevents 16ms instant popup. */
  CHECK_EQ_I32(prism_macos_host_set_clock_override_ms(host, 1, 10000), PRISM_OK, "m02_2 clock = 10000");
  CHECK_EQ_I32(prism_macos_host_send_ns_mouse_move(host, 60.0, 30.0, 0), PRISM_OK,
               "m02_2 hover tooltip trigger after 10s idle");
  prism_macos_host_stats_t st_hover = prism_macos_host_get_stats(host);
  CHECK(st_hover.last_synced_clock_ms == 10000, "m02_2 clock synced to 10000ms before hover dispatch");
  CHECK_EQ_I32(st_hover.has_active_timers, 1, "m02_2 500ms tooltip timer armed");

  int32_t rendered = 0;
  CHECK_EQ_I32(prism_macos_host_set_clock_override_ms(host, 1, 10016), PRISM_OK, "m02_2 clock = 10016");
  CHECK_EQ_I32(prism_macos_host_tick_vsync(host, &rendered), PRISM_OK, "m02_2 flush hover frame at 10016ms");
  CHECK_EQ_I32(rendered, 1, "m02_2 hover frame rendered");
  CHECK_EQ_I32(prism_macos_host_find_drawn_text_id_ascii(host, "CLOCK_PROBE_TOOLTIP_500MS"), 0,
               "m02_2 tooltip did NOT pop prematurely at 16ms after 10s idle");
  CHECK_EQ_I32(prism_macos_host_get_stats(host).has_active_timers, 1, "m02_2 timer still active at 10016ms");

  /* 500ms waiting window: advance_clock returns 0 -> tick_vsync MUST skip render_frame_wire (0 commits). */
  prism_macos_host_stats_t st_wait0 = prism_macos_host_get_stats(host);
  int32_t wait_ticks = 0;
  for (int64_t t = 10032; t < 10500; t += 16) {
    CHECK_EQ_I32(prism_macos_host_set_clock_override_ms(host, 1, t), PRISM_OK, "m02_2 set wait clock");
    rendered = -1;
    CHECK_EQ_I32(prism_macos_host_tick_vsync(host, &rendered), PRISM_OK, "m02_2 wait tick ok");
    CHECK_EQ_I32(rendered, 0, "m02_2 wait tick skipped render_frame_wire");
    wait_ticks += 1;
  }
  CHECK_EQ_I32(prism_macos_host_set_clock_override_ms(host, 1, 10499), PRISM_OK, "m02_2 clock = 10499");
  CHECK_EQ_I32(prism_macos_host_tick_vsync(host, &rendered), PRISM_OK, "m02_2 10499ms tick ok");
  CHECK_EQ_I32(rendered, 0, "m02_2 10499ms still skipped render");
  wait_ticks += 1;

  prism_macos_host_stats_t st_wait1 = prism_macos_host_get_stats(host);
  CHECK_EQ_I32(st_wait1.commit_calls, st_wait0.commit_calls,
               "m02_2 ZERO empty render_frame_wire commits during 500ms tooltip wait");
  CHECK(st_wait1.vsync_skipped_idle_ticks >= st_wait0.vsync_skipped_idle_ticks + wait_ticks,
        "m02_2 all wait ticks accounted in vsync_skipped_idle_ticks");
  CHECK_EQ_I32(prism_macos_host_find_drawn_text_id_ascii(host, "CLOCK_PROBE_TOOLTIP_500MS"), 0,
               "m02_2 tooltip still absent at 499ms");

  /* Exact 500ms deadline (10500ms): advance_clock returns 1 -> tooltip renders and timers converge to 0. */
  CHECK_EQ_I32(prism_macos_host_set_clock_override_ms(host, 1, 10500), PRISM_OK, "m02_2 clock = 10500");
  CHECK_EQ_I32(prism_macos_host_tick_vsync(host, &rendered), PRISM_OK, "m02_2 10500ms deadline tick ok");
  CHECK_EQ_I32(rendered, 1, "m02_2 10500ms deadline rendered tooltip frame");
  CHECK(prism_macos_host_find_drawn_text_id_ascii(host, "CLOCK_PROBE_TOOLTIP_500MS") > 0,
        "m02_2 CLOCK_PROBE_TOOLTIP_500MS rendered at exact 500ms");
  prism_macos_host_stats_t st_open = prism_macos_host_get_stats(host);
  CHECK_EQ_I32(st_open.commit_calls, st_wait0.commit_calls + 1, "m02_2 exactly 1 commit on deadline");
  CHECK(st_open.clock_advance_changes >= 1, "m02_2 clock_advance_changes >= 1");
  CHECK_EQ_I32(st_open.has_active_timers, 0, "m02_2 timers converged to 0 after tooltip open");

  /* Leave trigger closes tooltip cleanly. */
  CHECK_EQ_I32(prism_macos_host_set_clock_override_ms(host, 1, 10520), PRISM_OK, "m02_2 clock = 10520");
  CHECK_EQ_I32(prism_macos_host_send_ns_mouse_move(host, 320.0, 20.0, 0), PRISM_OK, "m02_2 leave trigger");
  CHECK_EQ_I32(prism_macos_host_tick_vsync(host, &rendered), PRISM_OK, "m02_2 flush leave");
  CHECK_EQ_I32(prism_macos_host_find_drawn_text_id_ascii(host, "CLOCK_PROBE_TOOLTIP_500MS"), 0,
               "m02_2 tooltip closed after pointer leave");

  /* REQ-04 Rule 3 + smooth scroll convergence: click Grow Scroll Rows -> wheel -> smooth scroll -> 0Hz idle. */
  CHECK_EQ_I32(prism_macos_host_set_clock_override_ms(host, 1, 11000), PRISM_OK, "m02_2 clock = 11000");
  CHECK_EQ_I32(prism_macos_host_send_ns_mouse_down(host, 80.0, 214.0, PRISM_MOUSE_BUTTON_LEFT, 1, 0),
               PRISM_OK, "m02_2 click grow down");
  CHECK_EQ_I32(prism_macos_host_send_ns_mouse_up(host, 80.0, 214.0, PRISM_MOUSE_BUTTON_LEFT, 1, 0),
               PRISM_OK, "m02_2 click grow up");
  CHECK_EQ_I32(prism_macos_host_tick_vsync(host, &rendered), PRISM_OK, "m02_2 flush grow click");
  CHECK(prism_macos_host_find_drawn_text_id_ascii(host, "Shrink Scroll Rows") > 0,
        "m02_2 Grow Scroll Rows toggled & synced ScrollView content size");

  CHECK_EQ_I32(prism_macos_host_set_clock_override_ms(host, 1, 11016), PRISM_OK, "m02_2 clock = 11016");
  CHECK_EQ_I32(prism_macos_host_send_ns_scroll_wheel(host, 80.0, 140.0, 0.0, 2.0, 0, 0),
               PRISM_OK, "m02_2 wheel scroll over ScrollView");
  CHECK_EQ_I32(prism_macos_host_tick_vsync(host, &rendered), PRISM_OK, "m02_2 flush wheel frame");
  CHECK_EQ_I32(prism_macos_host_get_stats(host).has_active_timers, 1,
               "m02_2 smooth_scroll animation active after auto-size sync");

  int32_t smooth_frames = 0;
  int64_t smooth_t = 11032;
  while (prism_macos_host_get_stats(host).has_active_timers == 1 && smooth_frames < 64) {
    CHECK_EQ_I32(prism_macos_host_set_clock_override_ms(host, 1, smooth_t), PRISM_OK, "m02_2 smooth clock");
    rendered = 0;
    CHECK_EQ_I32(prism_macos_host_tick_vsync(host, &rendered), PRISM_OK, "m02_2 smooth tick");
    CHECK_EQ_I32(rendered, 1, "m02_2 smooth step rendered frame");
    smooth_t += 16;
    smooth_frames += 1;
  }
  CHECK(smooth_frames > 0 && smooth_frames < 64, "m02_2 smooth scroll converged in bounded steps");
  CHECK_EQ_I32(prism_macos_host_get_stats(host).has_active_timers, 0, "m02_2 smooth scroll converged to 0");
  CHECK_EQ_I32(prism_macos_host_set_clock_override_ms(host, 1, smooth_t + 16), PRISM_OK, "m02_2 post-scroll clock");
  CHECK_EQ_I32(prism_macos_host_tick_vsync(host, &rendered), PRISM_OK, "m02_2 post-scroll idle tick");
  CHECK_EQ_I32(rendered, 0, "m02_2 post-scroll idle tick skipped render");

  prism_session_diagnostics_t d1;
  prism_macos_host_stats_t f1;
  CHECK_EQ_I32((int32_t)prism_macos_host_destroy(host, &d1, &f1), 0, "m02_2 destroy deterministic clock host");
  CHECK_EQ_I32(d1.is_strictly_clean, 1, "m02_2 deterministic clock host strictly clean");

  /* Part B: Real AppKit run_loop + real OS monotonic clock -> 500ms tooltip opens & converges to 0Hz idle! */
  prism_macos_host_t *live_host = prism_macos_host_create(&cfg);
  CHECK(live_host != NULL, "m02_2 live clock_probe host created");
  if (live_host != NULL) {
    CHECK_EQ_I32(prism_macos_host_render_frame(live_host), PRISM_OK, "m02_2 live frame 0");
    CHECK_EQ_I32(prism_macos_host_send_ns_mouse_move(live_host, 60.0, 30.0, 0), PRISM_OK,
                 "m02_2 live hover trigger");
    CHECK_EQ_I32(prism_macos_host_get_stats(live_host).has_active_timers, 1,
                 "m02_2 live hover armed active timer");
    CHECK_EQ_I32(prism_macos_host_run_loop(live_host, 0, 750), PRISM_OK,
                 "m02_2 live 750ms run_loop for real 500ms tooltip");
    prism_macos_host_stats_t st_live = prism_macos_host_get_stats(live_host);
    CHECK(prism_macos_host_find_drawn_text_id_ascii(live_host, "CLOCK_PROBE_TOOLTIP_500MS") > 0,
          "m02_2 live real-clock tooltip opened in run_loop");
    CHECK_EQ_I32(st_live.has_active_timers, 0, "m02_2 live timers converged to 0 after tooltip open");
    CHECK(st_live.vsync_skipped_idle_ticks >= 1,
          "m02_2 live VSync loop skipped empty renders during 500ms wait");

    /* Leave trigger, flush, then run idle 150ms run_loop -> 0 VSync ticks, 0 commits (0Hz idle)! */
    CHECK_EQ_I32(prism_macos_host_send_ns_mouse_move(live_host, 320.0, 20.0, 0), PRISM_OK,
                 "m02_2 live leave trigger");
    CHECK_EQ_I32(prism_macos_host_tick_vsync(live_host, &rendered), PRISM_OK, "m02_2 live flush leave");
    prism_macos_host_stats_t st_idle0 = prism_macos_host_get_stats(live_host);
    CHECK_EQ_I32(st_idle0.has_active_timers, 0, "m02_2 live timers == 0 before idle run_loop");
    CHECK_EQ_I32(prism_macos_host_run_loop(live_host, 0, 150), PRISM_OK, "m02_2 live 150ms idle run_loop");
    prism_macos_host_stats_t st_idle1 = prism_macos_host_get_stats(live_host);
    CHECK_EQ_I32(st_idle1.vsync_ticks_fired, st_idle0.vsync_ticks_fired,
                 "m02_2 0Hz idle after convergence: 0 vsync_ticks_fired");
    CHECK_EQ_I32(st_idle1.display_link_ticks, st_idle0.display_link_ticks,
                 "m02_2 0Hz idle: 0 display_link_ticks");
    CHECK_EQ_I32(st_idle1.fallback_timer_ticks, st_idle0.fallback_timer_ticks,
                 "m02_2 0Hz idle: 0 fallback_timer_ticks");
    CHECK_EQ_I32(st_idle1.commit_calls, st_idle0.commit_calls, "m02_2 0Hz idle: 0 commits");

    prism_session_diagnostics_t d2;
    prism_macos_host_stats_t f2;
    CHECK_EQ_I32((int32_t)prism_macos_host_destroy(live_host, &d2, &f2), 0, "m02_2 destroy live clock host");
    CHECK_EQ_I32(d2.is_strictly_clean, 1, "m02_2 live clock host strictly clean");
  }

  CHECK_EQ_I32(prism_macos_text_global_live_count(), 0, "m02_2 clock ct_live == 0");
  CHECK_EQ_I32(prism_macos_host_global_image_live_count(), 0, "m02_2 clock image_live == 0");
  CHECK_EQ_I32(prism_bridge_runtime_is_clean(), 1, "m02_2 clock runtime_clean == 1");
  printf("  [ok] m02_2_macos_monotonic_clock_tooltip_smooth_scroll_and_idle_convergence "
         "(wait_skipped=%d, smooth_frames=%d, idle_vsync=0)\n",
         wait_ticks,
         smooth_frames);
}

/* ---- M-02.1 (REQ-03, D-03, R-04): macOS ViewCtx user timers, Debouncer, scope unmount & 0Hz idle pump ---- */

static void test_m02_1_f03_macos_user_timers_debouncer_scope_unmount_and_idle_pump(void) {
  g_tests_run += 1;

  /* Part A: Deterministic clock_probe (HEADLESS, vsync_coalescing=1) covering timeout, cancel, interval,
   * debouncer reset/cancel, dynamic OwnerScope unmount cleanup, and armed teardown zero-leak. */
  prism_macos_host_config_t cfg = prism_macos_host_default_config(PRISM_APP_KIND_CUSTOM);
  cfg.use_clock_probe = 1;
  cfg.logical_width = 360.0;
  cfg.logical_height = 340.0;
  cfg.scale_factor = 1.0;
  cfg.vsync_coalescing = 1;
  cfg.caret_blink_interval_ms = 0;
  cfg.use_isolated_pasteboard = 1;

  prism_macos_host_t *host = prism_macos_host_create(&cfg);
  CHECK(host != NULL, "m02_1 f03 macos deterministic host created");
  if (host == NULL) return;

  CHECK_EQ_I32(prism_macos_host_set_clock_override_ms(host, 1, 0), PRISM_OK, "m02_1 f03 clock = 0");
  CHECK_EQ_I32(prism_macos_host_render_frame(host), PRISM_OK, "m02_1 f03 frame 0");
  CHECK_EQ_I32(prism_macos_host_get_stats(host).has_active_timers, 0, "m02_1 f03 initial timers == 0");

  int32_t rendered = 0;
  /* 1. Arm 200ms user timeout at t=10000 via event callback -> immediately wakes timer flag. */
  CHECK_EQ_I32(prism_macos_host_set_clock_override_ms(host, 1, 10000), PRISM_OK, "m02_1 f03 clock = 10000");
  prism_host_event_t ev_to_arm = prism_event_menu_command(920, PRISM_MENU_COMMAND_SOURCE_PROGRAMMATIC);
  CHECK_EQ_I32(prism_macos_host_dispatch_event_only(host, &ev_to_arm), PRISM_OK, "m02_1 f03 dispatch arm timeout");
  CHECK_EQ_I32(prism_macos_host_get_stats(host).has_active_timers, 1, "m02_1 f03 timeout armed immediately after event");
  CHECK_EQ_I32(prism_macos_host_tick_vsync(host, &rendered), PRISM_OK, "m02_1 f03 flush arm timeout");
  CHECK_EQ_I32(rendered, 1, "m02_1 f03 status row mounted");
  CHECK(prism_macos_host_find_drawn_text_id_ascii(host, "F03_TO=0 IV=0 DB=0 CHILD=0") > 0,
        "m02_1 f03 initial status text rendered");

  /* Waiting window (10016..10199): 0 commits, skipped ticks accounted. */
  prism_macos_host_stats_t st_wait0 = prism_macos_host_get_stats(host);
  int32_t f03_wait_skipped = 0;
  for (int64_t t = 10016; t < 10200; t += 16) {
    CHECK_EQ_I32(prism_macos_host_set_clock_override_ms(host, 1, t), PRISM_OK, "m02_1 f03 wait clock");
    rendered = -1;
    CHECK_EQ_I32(prism_macos_host_tick_vsync(host, &rendered), PRISM_OK, "m02_1 f03 wait tick");
    CHECK_EQ_I32(rendered, 0, "m02_1 f03 wait tick skipped render");
    f03_wait_skipped += 1;
  }
  CHECK_EQ_I32(prism_macos_host_set_clock_override_ms(host, 1, 10199), PRISM_OK, "m02_1 f03 clock = 10199");
  CHECK_EQ_I32(prism_macos_host_tick_vsync(host, &rendered), PRISM_OK, "m02_1 f03 10199ms tick");
  CHECK_EQ_I32(rendered, 0, "m02_1 f03 10199ms skipped render");
  f03_wait_skipped += 1;
  CHECK_EQ_I32(prism_macos_host_get_stats(host).commit_calls, st_wait0.commit_calls,
               "m02_1 f03 zero commits during timeout wait");

  /* Exact 200ms deadline (10200): fires once & stops pump (has_active_timers == 0). */
  CHECK_EQ_I32(prism_macos_host_set_clock_override_ms(host, 1, 10200), PRISM_OK, "m02_1 f03 clock = 10200");
  CHECK_EQ_I32(prism_macos_host_tick_vsync(host, &rendered), PRISM_OK, "m02_1 f03 deadline tick");
  CHECK_EQ_I32(rendered, 1, "m02_1 f03 deadline rendered");
  CHECK(prism_macos_host_find_drawn_text_id_ascii(host, "F03_TO=1 IV=0 DB=0 CHILD=0") > 0,
        "m02_1 f03 timeout incremented F03_TO=1");
  CHECK_EQ_I32(prism_macos_host_get_stats(host).has_active_timers, 0, "m02_1 f03 timers == 0 after timeout");

  /* 2. Cancel timeout before deadline -> immediately has_active_timers == 0, never fires. */
  CHECK_EQ_I32(prism_macos_host_set_clock_override_ms(host, 1, 10300), PRISM_OK, "m02_1 f03 clock = 10300");
  CHECK_EQ_I32(prism_macos_host_dispatch_event_only(host, &ev_to_arm), PRISM_OK, "m02_1 f03 arm cancelable timeout");
  CHECK_EQ_I32(prism_macos_host_get_stats(host).has_active_timers, 1, "m02_1 f03 cancelable timeout armed");
  prism_host_event_t ev_to_cancel = prism_event_menu_command(921, PRISM_MENU_COMMAND_SOURCE_PROGRAMMATIC);
  CHECK_EQ_I32(prism_macos_host_dispatch_event_only(host, &ev_to_cancel), PRISM_OK, "m02_1 f03 cancel timeout");
  CHECK_EQ_I32(prism_macos_host_get_stats(host).has_active_timers, 0, "m02_1 f03 cancel cleared active timers");
  CHECK_EQ_I32(prism_macos_host_tick_vsync(host, &rendered), PRISM_OK, "m02_1 f03 flush cancel");
  CHECK_EQ_I32(prism_macos_host_set_clock_override_ms(host, 1, 10600), PRISM_OK, "m02_1 f03 clock = 10600");
  CHECK_EQ_I32(prism_macos_host_tick_vsync(host, &rendered), PRISM_OK, "m02_1 f03 past cancelled deadline");
  CHECK_EQ_I32(rendered, 0, "m02_1 f03 cancelled timeout skipped render");

  /* 3. Interval (100ms): fires twice at 10700 and 10800, then cancel stops pump. */
  prism_host_event_t ev_iv_arm = prism_event_menu_command(922, PRISM_MENU_COMMAND_SOURCE_PROGRAMMATIC);
  prism_host_event_t ev_iv_cancel = prism_event_menu_command(923, PRISM_MENU_COMMAND_SOURCE_PROGRAMMATIC);
  CHECK_EQ_I32(prism_macos_host_dispatch_event_only(host, &ev_iv_arm), PRISM_OK, "m02_1 f03 arm interval");
  CHECK_EQ_I32(prism_macos_host_get_stats(host).has_active_timers, 1, "m02_1 f03 interval armed");
  CHECK_EQ_I32(prism_macos_host_tick_vsync(host, &rendered), PRISM_OK, "m02_1 f03 flush interval arm");
  CHECK_EQ_I32(prism_macos_host_set_clock_override_ms(host, 1, 10700), PRISM_OK, "m02_1 f03 clock = 10700");
  CHECK_EQ_I32(prism_macos_host_tick_vsync(host, &rendered), PRISM_OK, "m02_1 f03 interval tick 1");
  CHECK_EQ_I32(rendered, 1, "m02_1 f03 interval tick 1 rendered");
  CHECK(prism_macos_host_find_drawn_text_id_ascii(host, "F03_TO=1 IV=1 DB=0 CHILD=0") > 0, "m02_1 f03 IV=1");
  CHECK_EQ_I32(prism_macos_host_get_stats(host).has_active_timers, 1, "m02_1 f03 interval stays active");
  CHECK_EQ_I32(prism_macos_host_set_clock_override_ms(host, 1, 10800), PRISM_OK, "m02_1 f03 clock = 10800");
  CHECK_EQ_I32(prism_macos_host_tick_vsync(host, &rendered), PRISM_OK, "m02_1 f03 interval tick 2");
  CHECK_EQ_I32(rendered, 1, "m02_1 f03 interval tick 2 rendered");
  CHECK(prism_macos_host_find_drawn_text_id_ascii(host, "F03_TO=1 IV=2 DB=0 CHILD=0") > 0, "m02_1 f03 IV=2");
  CHECK_EQ_I32(prism_macos_host_dispatch_event_only(host, &ev_iv_cancel), PRISM_OK, "m02_1 f03 cancel interval");
  CHECK_EQ_I32(prism_macos_host_get_stats(host).has_active_timers, 0, "m02_1 f03 interval cancel stopped pump");
  CHECK_EQ_I32(prism_macos_host_tick_vsync(host, &rendered), PRISM_OK, "m02_1 f03 flush interval cancel");
  CHECK_EQ_I32(prism_macos_host_set_clock_override_ms(host, 1, 11000), PRISM_OK, "m02_1 f03 clock = 11000");
  CHECK_EQ_I32(prism_macos_host_tick_vsync(host, &rendered), PRISM_OK, "m02_1 f03 post-cancel interval tick");
  CHECK_EQ_I32(rendered, 0, "m02_1 f03 cancelled interval skipped render");

  /* 4. Debouncer (150ms): trigger at 11000, re-trigger at 11100 resets deadline to 11250; then cancel test. */
  prism_host_event_t ev_db_trig = prism_event_menu_command(924, PRISM_MENU_COMMAND_SOURCE_PROGRAMMATIC);
  prism_host_event_t ev_db_cancel = prism_event_menu_command(925, PRISM_MENU_COMMAND_SOURCE_PROGRAMMATIC);
  CHECK_EQ_I32(prism_macos_host_dispatch_event_only(host, &ev_db_trig), PRISM_OK, "m02_1 f03 trigger debouncer 1");
  CHECK_EQ_I32(prism_macos_host_get_stats(host).has_active_timers, 1, "m02_1 f03 debouncer armed");
  CHECK_EQ_I32(prism_macos_host_tick_vsync(host, &rendered), PRISM_OK, "m02_1 f03 flush debouncer 1");
  CHECK_EQ_I32(prism_macos_host_set_clock_override_ms(host, 1, 11100), PRISM_OK, "m02_1 f03 clock = 11100");
  CHECK_EQ_I32(prism_macos_host_dispatch_event_only(host, &ev_db_trig), PRISM_OK, "m02_1 f03 retrigger debouncer");
  CHECK_EQ_I32(prism_macos_host_tick_vsync(host, &rendered), PRISM_OK, "m02_1 f03 flush retrigger");
  CHECK_EQ_I32(prism_macos_host_set_clock_override_ms(host, 1, 11150), PRISM_OK, "m02_1 f03 old deadline 11150");
  CHECK_EQ_I32(prism_macos_host_tick_vsync(host, &rendered), PRISM_OK, "m02_1 f03 tick old deadline");
  CHECK_EQ_I32(rendered, 0, "m02_1 f03 debouncer did not fire at old deadline");
  CHECK_EQ_I32(prism_macos_host_set_clock_override_ms(host, 1, 11250), PRISM_OK, "m02_1 f03 reset deadline 11250");
  CHECK_EQ_I32(prism_macos_host_tick_vsync(host, &rendered), PRISM_OK, "m02_1 f03 tick reset deadline");
  CHECK_EQ_I32(rendered, 1, "m02_1 f03 debouncer fired at reset deadline");
  CHECK(prism_macos_host_find_drawn_text_id_ascii(host, "F03_TO=1 IV=2 DB=1 CHILD=0") > 0, "m02_1 f03 DB=1");
  CHECK_EQ_I32(prism_macos_host_get_stats(host).has_active_timers, 0, "m02_1 f03 debouncer converged to 0");
  CHECK_EQ_I32(prism_macos_host_dispatch_event_only(host, &ev_db_trig), PRISM_OK, "m02_1 f03 trigger debouncer 2");
  CHECK_EQ_I32(prism_macos_host_get_stats(host).has_active_timers, 1, "m02_1 f03 debouncer 2 armed");
  CHECK_EQ_I32(prism_macos_host_dispatch_event_only(host, &ev_db_cancel), PRISM_OK, "m02_1 f03 cancel debouncer 2");
  CHECK_EQ_I32(prism_macos_host_get_stats(host).has_active_timers, 0, "m02_1 f03 debouncer cancel stopped pump");
  CHECK_EQ_I32(prism_macos_host_tick_vsync(host, &rendered), PRISM_OK, "m02_1 f03 flush debouncer cancel");

  /* 5. Dynamic child OwnerScope mount/unmount automatically cleans up child timeout/interval/debouncer. */
  prism_host_event_t ev_child_mount = prism_event_menu_command(926, PRISM_MENU_COMMAND_SOURCE_PROGRAMMATIC);
  prism_host_event_t ev_child_unmount = prism_event_menu_command(927, PRISM_MENU_COMMAND_SOURCE_PROGRAMMATIC);
  CHECK_EQ_I32(prism_macos_host_dispatch_event_only(host, &ev_child_mount), PRISM_OK, "m02_1 f03 mount child timers");
  CHECK_EQ_I32(prism_macos_host_tick_vsync(host, &rendered), PRISM_OK, "m02_1 f03 render mount child timers");
  CHECK_EQ_I32(prism_macos_host_get_stats(host).has_active_timers, 1, "m02_1 f03 child timers active after mount");
  CHECK_EQ_I32(prism_macos_host_dispatch_event_only(host, &ev_child_unmount), PRISM_OK, "m02_1 f03 unmount child timers");
  CHECK_EQ_I32(prism_macos_host_tick_vsync(host, &rendered), PRISM_OK, "m02_1 f03 render unmount child timers");
  CHECK_EQ_I32(prism_macos_host_get_stats(host).has_active_timers, 0, "m02_1 f03 child unmount cleared timers");
  CHECK_EQ_I32(prism_macos_host_set_clock_override_ms(host, 1, 12500), PRISM_OK, "m02_1 f03 clock = 12500");
  CHECK_EQ_I32(prism_macos_host_tick_vsync(host, &rendered), PRISM_OK, "m02_1 f03 tick after child unmount");
  CHECK_EQ_I32(rendered, 0, "m02_1 f03 unmounted child timers never fired");

  /* Trigger a fresh 120ms timeout to redraw the status line and verify CHILD remained 0. */
  prism_host_event_t ev_verify_child = prism_event_menu_command(928, PRISM_MENU_COMMAND_SOURCE_PROGRAMMATIC);
  CHECK_EQ_I32(prism_macos_host_dispatch_event_only(host, &ev_verify_child), PRISM_OK,
               "m02_1 f03 arm post-unmount verify timeout");
  CHECK_EQ_I32(prism_macos_host_tick_vsync(host, &rendered), PRISM_OK, "m02_1 f03 flush post-unmount arm");
  CHECK_EQ_I32(prism_macos_host_set_clock_override_ms(host, 1, 12620), PRISM_OK, "m02_1 f03 clock = 12620");
  CHECK_EQ_I32(prism_macos_host_tick_vsync(host, &rendered), PRISM_OK, "m02_1 f03 fire post-unmount verify");
  CHECK_EQ_I32(rendered, 1, "m02_1 f03 post-unmount verify rendered");
  CHECK(prism_macos_host_find_drawn_text_id_ascii(host, "F03_TO=2 IV=2 DB=1 CHILD=0") > 0,
        "m02_1 f03 CHILD remained 0 after unmount and F03_TO=2");
  CHECK_EQ_I32(prism_macos_host_get_stats(host).has_active_timers, 0,
               "m02_1 f03 timers converged to 0 after post-unmount verify");

  /* 6. Destroy host while a fresh user timer is still armed -> strictly clean teardown. */
  CHECK_EQ_I32(prism_macos_host_dispatch_event_only(host, &ev_to_arm), PRISM_OK, "m02_1 f03 arm timer before destroy");
  CHECK_EQ_I32(prism_macos_host_get_stats(host).has_active_timers, 1, "m02_1 f03 timer armed before destroy");
  prism_session_diagnostics_t d1;
  prism_macos_host_stats_t f1;
  CHECK_EQ_I32((int32_t)prism_macos_host_destroy(host, &d1, &f1), 0, "m02_1 f03 destroy armed host");
  CHECK_EQ_I32(d1.is_strictly_clean, 1, "m02_1 f03 armed host strictly clean");

  /* Part B: Real AppKit run_loop (ONSCREEN, CADisplayLink or fallback timer) -> 120ms user timeout wakes,
   * fires, renders, and converges to 0Hz idle stop-pump! */
  prism_macos_host_config_t live_cfg = prism_macos_host_onscreen_config(PRISM_APP_KIND_CUSTOM);
  live_cfg.use_clock_probe = 1;
  live_cfg.logical_width = 360.0;
  live_cfg.logical_height = 340.0;
  live_cfg.scale_factor = 1.0;
  live_cfg.vsync_coalescing = 1;
  live_cfg.caret_blink_interval_ms = 0;
  live_cfg.use_isolated_pasteboard = 1;

  prism_macos_host_t *live_host = prism_macos_host_create(&live_cfg);
  CHECK(live_host != NULL, "m02_1 f03 live host created");
  if (live_host != NULL) {
    CHECK_EQ_I32(prism_macos_host_render_frame(live_host), PRISM_OK, "m02_1 f03 live frame 0");
    prism_host_event_t ev_live_to = prism_event_menu_command(928, PRISM_MENU_COMMAND_SOURCE_PROGRAMMATIC);
    CHECK_EQ_I32(prism_macos_host_dispatch_event_only(live_host, &ev_live_to), PRISM_OK,
                 "m02_1 f03 live arm 120ms timeout");
    CHECK_EQ_I32(prism_macos_host_get_stats(live_host).has_active_timers, 1,
                 "m02_1 f03 live timeout armed");
    CHECK_EQ_I32(prism_macos_host_run_loop(live_host, 0, 450), PRISM_OK,
                 "m02_1 f03 live 450ms run_loop for 120ms user timeout");
    prism_macos_host_stats_t st_live = prism_macos_host_get_stats(live_host);
    CHECK(prism_macos_host_find_drawn_text_id_ascii(live_host, "F03_TO=1 IV=0 DB=0 CHILD=0") > 0,
          "m02_1 f03 live user timeout fired and rendered in run_loop");
    CHECK_EQ_I32(st_live.has_active_timers, 0, "m02_1 f03 live timers converged to 0");
    CHECK(st_live.vsync_skipped_idle_ticks >= 1,
          "m02_1 f03 live loop skipped empty renders while waiting");

    /* Subsequent 150ms idle run_loop must execute 0 VSync ticks and 0 commits (0Hz idle). */
    prism_macos_host_stats_t st_idle0 = prism_macos_host_get_stats(live_host);
    CHECK_EQ_I32(prism_macos_host_run_loop(live_host, 0, 150), PRISM_OK, "m02_1 f03 live 150ms idle run_loop");
    prism_macos_host_stats_t st_idle1 = prism_macos_host_get_stats(live_host);
    CHECK_EQ_I32(st_idle1.vsync_ticks_fired, st_idle0.vsync_ticks_fired,
                 "m02_1 f03 0Hz idle: 0 vsync_ticks_fired");
    CHECK_EQ_I32(st_idle1.display_link_ticks, st_idle0.display_link_ticks,
                 "m02_1 f03 0Hz idle: 0 display_link_ticks");
    CHECK_EQ_I32(st_idle1.fallback_timer_ticks, st_idle0.fallback_timer_ticks,
                 "m02_1 f03 0Hz idle: 0 fallback_timer_ticks");
    CHECK_EQ_I32(st_idle1.commit_calls, st_idle0.commit_calls, "m02_1 f03 0Hz idle: 0 commits");

    prism_session_diagnostics_t d2;
    prism_macos_host_stats_t f2;
    CHECK_EQ_I32((int32_t)prism_macos_host_destroy(live_host, &d2, &f2), 0, "m02_1 f03 destroy live host");
    CHECK_EQ_I32(d2.is_strictly_clean, 1, "m02_1 f03 live host strictly clean");
  }

  CHECK_EQ_I32(prism_macos_text_global_live_count(), 0, "m02_1 f03 ct_live == 0");
  CHECK_EQ_I32(prism_macos_host_global_image_live_count(), 0, "m02_1 f03 image_live == 0");
  CHECK_EQ_I32(prism_bridge_runtime_is_clean(), 1, "m02_1 f03 runtime_clean == 1");
  printf("  [ok] m02_1_f03_macos_user_timers_debouncer_scope_unmount_and_idle_pump "
         "(wait_skipped=%d, idle_vsync=0)\n",
         f03_wait_skipped);
}

static void test_m02_2_macos_external_root_and_initial_window_config_passthrough(void) {
  g_tests_run += 1;

  CHECK_EQ_I32(prism_bridge_probe_configure_external_app(1), PRISM_OK,
               "m02_2 configure external probe mode 1");
  prism_initial_window_config_t init_cfg;
  memset(&init_cfg, 0, sizeof(init_cfg));
  CHECK_EQ_I32(prism_bridge_query_initial_window_config(&init_cfg), PRISM_OK,
               "m02_2 query initial window config");
  CHECK_EQ_I32(init_cfg.has_config, 1, "m02_2 has_config == 1");

  prism_macos_host_config_t cfg = prism_macos_host_onscreen_config(PRISM_APP_KIND_CUSTOM);
  cfg.use_isolated_pasteboard = 1;
  prism_macos_host_apply_initial_window_config(&cfg, &init_cfg);

  prism_macos_host_t *host = prism_macos_host_create(&cfg);
  CHECK(host != NULL, "m02_2 external probe host created");
  if (host != NULL) {
    CHECK_EQ_I32(prism_macos_host_render_frame(host), PRISM_OK, "m02_2 external probe frame 0");
    CHECK(prism_macos_host_find_drawn_text_id_ascii(host, "EXTERNAL_PROBE_V1") > 0,
          "m02_2 external registered root rendered EXTERNAL_PROBE_V1");

    char title_buf[256];
    memset(title_buf, 0, sizeof(title_buf));
    CHECK_EQ_I32(prism_macos_host_get_title(host, title_buf, sizeof(title_buf)), PRISM_OK,
                 "m02_2 read applied title");
    CHECK(strcmp(title_buf, "Prism External Probe \xF0\x9F\x9A\x80") == 0,
          "m02_2 Unicode UTF-8 title applied from WindowConfig");

    double mnw = 0.0, mnh = 0.0, mxw = 0.0, mxh = 0.0;
    CHECK_EQ_I32(prism_macos_host_get_size_constraints(host, &mnw, &mnh, &mxw, &mxh), PRISM_OK,
                 "m02_2 read applied constraints");
    CHECK(mnw == 400.0 && mnh == 300.0 && mxw == 2560.0 && mxh == 1440.0,
          "m02_2 min/max size constraints applied from WindowConfig");

    prism_macos_host_stats_t st = prism_macos_host_get_stats(host);
    CHECK_EQ_I32((int32_t)st.active_appearance, (int32_t)PRISM_MACOS_APPEARANCE_DARK,
                 "m02_2 dark appearance applied from WindowConfig");
    CHECK_EQ_I32(st.vsync_coalescing_enabled, 1, "m02_2 vsync_coalescing applied");
    CHECK_EQ_I32(st.caret_blink_interval_ms, 420, "m02_2 caret_blink_ms == 420 applied");

    prism_workspace_snapshot_t ws_snap;
    memset(&ws_snap, 0, sizeof(ws_snap));
    CHECK_EQ_I32(prism_macos_host_query_workspace_snapshot(host, &ws_snap), PRISM_ERR_NOT_AVAILABLE,
                 "m02_2 non-workspace external root has no workspace snapshot");

    /* N-04: Non-workspace external root smoke run_loop completes cleanly without FOCUS_EDITOR. */
    CHECK_EQ_I32(prism_macos_host_run_loop(host, 2, 3000), PRISM_OK,
                 "m02_2 external root smoke run_loop ok");
    prism_macos_host_stats_t st_after = prism_macos_host_get_stats(host);
    CHECK_EQ_I32(st_after.run_loop_timed_out, 0, "m02_2 external root smoke did not time out");
    CHECK(st_after.commit_calls - st.commit_calls >= 2, "m02_2 external root rendered >= 2 smoke frames");

    prism_session_diagnostics_t d1;
    prism_macos_host_stats_t f1;
    CHECK_EQ_I32((int32_t)prism_macos_host_destroy(host, &d1, &f1), 0, "m02_2 destroy external host");
    CHECK_EQ_I32(d1.is_strictly_clean, 1, "m02_2 external host strictly clean");
  }

  /* CLI override precedence check: explicit overrides win over registered WindowConfig. */
  prism_macos_host_config_t cli_cfg = prism_macos_host_onscreen_config(PRISM_APP_KIND_CUSTOM);
  cli_cfg.use_isolated_pasteboard = 1;
  prism_macos_host_apply_initial_window_config(&cli_cfg, &init_cfg);
  cli_cfg.logical_width = 720.0;
  cli_cfg.logical_height = 480.0;
  cli_cfg.appearance = PRISM_MACOS_APPEARANCE_LIGHT;
  cli_cfg.title_utf8 = "CLI Override Title";
  cli_cfg.caret_blink_interval_ms = 0;

  prism_macos_host_t *cli_host = prism_macos_host_create(&cli_cfg);
  CHECK(cli_host != NULL, "m02_2 CLI override host created");
  if (cli_host != NULL) {
    char title_buf[128];
    memset(title_buf, 0, sizeof(title_buf));
    CHECK_EQ_I32(prism_macos_host_get_title(cli_host, title_buf, sizeof(title_buf)), PRISM_OK,
                 "m02_2 read CLI override title");
    CHECK(strcmp(title_buf, "CLI Override Title") == 0, "m02_2 CLI title overrides WindowConfig");
    prism_macos_host_stats_t st_cli = prism_macos_host_get_stats(cli_host);
    CHECK_EQ_I32((int32_t)st_cli.active_appearance, (int32_t)PRISM_MACOS_APPEARANCE_LIGHT,
                 "m02_2 CLI appearance overrides WindowConfig");
    CHECK_EQ_I32(st_cli.caret_blink_interval_ms, 0, "m02_2 CLI blink_ms overrides WindowConfig");

    prism_session_diagnostics_t d2;
    prism_macos_host_stats_t f2;
    CHECK_EQ_I32((int32_t)prism_macos_host_destroy(cli_host, &d2, &f2), 0, "m02_2 destroy CLI host");
    CHECK_EQ_I32(d2.is_strictly_clean, 1, "m02_2 CLI host strictly clean");
  }

  CHECK_EQ_I32(prism_bridge_probe_configure_external_app(0), PRISM_OK,
               "m02_2 restore default external app fixture");
  CHECK_EQ_I32(prism_macos_text_global_live_count(), 0, "m02_2 external ct_live == 0");
  CHECK_EQ_I32(prism_macos_host_global_image_live_count(), 0, "m02_2 external image_live == 0");
  CHECK_EQ_I32(prism_bridge_runtime_is_clean(), 1, "m02_2 external runtime_clean == 1");
  printf("  [ok] m02_2_macos_external_root_and_initial_window_config_passthrough (title/dark/constraints/CLI-override/smoke=OK)\n");
}

/* ---- Test 77 (M-04 / D-05): macOS PrismA11yElement accessibilityIdentifier roundtrip, Unicode update & teardown ---- */

static void macos_test_wr_i32_le(uint8_t *p, int32_t v) {
  uint32_t u = (uint32_t)v;
  p[0] = (uint8_t)(u & 0xFFU);
  p[1] = (uint8_t)((u >> 8) & 0xFFU);
  p[2] = (uint8_t)((u >> 16) & 0xFFU);
  p[3] = (uint8_t)((u >> 24) & 0xFFU);
}

static void macos_test_wr_f64_le(uint8_t *p, double d) {
  uint64_t u = 0ULL;
  memcpy(&u, &d, sizeof(u));
  for (int i = 0; i < 8; i++) {
    p[i] = (uint8_t)((u >> (i * 8)) & 0xFFULL);
  }
}

static size_t macos_build_prma_two_node_pkt(
    uint8_t *buf,
    size_t cap,
    int32_t seq,
    int32_t flags,
    int32_t child_state_flags,
    const uint16_t *child_id_u16,
    int32_t child_id_len) {
  int32_t root_aligned = prism_a11y_node_record_aligned_bytes_ex(1, 3, 0, 0);
  int32_t child_aligned = prism_a11y_node_record_aligned_bytes_ex(0, 3, 0, child_id_len);
  size_t total = (size_t)PRISM_A11Y_UPDATE_HEADER_BYTES + (size_t)root_aligned + (size_t)child_aligned;
  if (root_aligned < PRISM_A11Y_NODE_HEADER_BYTES ||
      child_aligned < PRISM_A11Y_NODE_HEADER_BYTES ||
      total > cap) {
    return 0U;
  }
  memset(buf, 0, total);
  macos_test_wr_i32_le(buf + 0, (int32_t)PRISM_A11Y_UPDATE_MAGIC);
  macos_test_wr_i32_le(buf + 4, PRISM_PROTOCOL_VERSION);
  macos_test_wr_i32_le(buf + 8, (int32_t)total);
  macos_test_wr_i32_le(buf + 12, seq);
  macos_test_wr_i32_le(buf + 16, 1); /* root_id */
  macos_test_wr_i32_le(buf + 20, 0);
  macos_test_wr_i32_le(buf + 24, 0);
  macos_test_wr_i32_le(buf + 28, flags);
  macos_test_wr_i32_le(buf + 32, 2); /* upsert_count */
  macos_test_wr_i32_le(buf + 36, 0);

  /* Record 0: root Window (id=1, child=[2], name="Win", identifier="") */
  uint8_t *r0 = buf + PRISM_A11Y_UPDATE_HEADER_BYTES;
  macos_test_wr_i32_le(r0 + 0, 1);
  macos_test_wr_i32_le(r0 + 4, 0);
  macos_test_wr_i32_le(r0 + 8, PRISM_A11Y_ROLE_WINDOW);
  macos_test_wr_i32_le(r0 + 32, -1);
  macos_test_wr_i32_le(r0 + 40, -1);
  macos_test_wr_i32_le(r0 + 44, -1);
  macos_test_wr_i32_le(r0 + 48, 1); /* child_count */
  macos_test_wr_i32_le(r0 + 52, 3); /* name_len */
  macos_test_wr_i32_le(r0 + 56, 0);
  macos_test_wr_i32_le(r0 + 60, 0);
  macos_test_wr_f64_le(r0 + 64, 0.0);
  macos_test_wr_f64_le(r0 + 72, 0.0);
  macos_test_wr_f64_le(r0 + 80, 420.0);
  macos_test_wr_f64_le(r0 + 88, 320.0);
  uint8_t *p0 = r0 + PRISM_A11Y_NODE_HEADER_BYTES;
  macos_test_wr_i32_le(p0, 2);
  p0 += 4;
  const uint16_t win_name[3] = { 'W', 'i', 'n' };
  for (int i = 0; i < 3; i++) {
    p0[0] = (uint8_t)(win_name[i] & 0xFFU);
    p0[1] = (uint8_t)((win_name[i] >> 8) & 0xFFU);
    p0 += 2;
  }

  /* Record 1: Button (id=2, parent=1, name="Btn", identifier=child_id_u16) */
  uint8_t *r1 = r0 + root_aligned;
  macos_test_wr_i32_le(r1 + 0, 2);
  macos_test_wr_i32_le(r1 + 4, 1);
  macos_test_wr_i32_le(r1 + 8, PRISM_A11Y_ROLE_BUTTON);
  macos_test_wr_i32_le(r1 + 12, child_state_flags);
  macos_test_wr_i32_le(r1 + 16, PRISM_A11Y_ACTION_MASK_PRESS);
  macos_test_wr_i32_le(r1 + 32, -1);
  macos_test_wr_i32_le(r1 + 40, -1);
  macos_test_wr_i32_le(r1 + 44, -1);
  macos_test_wr_i32_le(r1 + 48, 0);
  macos_test_wr_i32_le(r1 + 52, 3); /* name_len */
  macos_test_wr_i32_le(r1 + 56, 0);
  macos_test_wr_i32_le(r1 + 60, child_id_len);
  macos_test_wr_f64_le(r1 + 64, 16.0);
  macos_test_wr_f64_le(r1 + 72, 16.0);
  macos_test_wr_f64_le(r1 + 80, 120.0);
  macos_test_wr_f64_le(r1 + 88, 36.0);
  uint8_t *p1 = r1 + PRISM_A11Y_NODE_HEADER_BYTES;
  const uint16_t btn_name[3] = { 'B', 't', 'n' };
  for (int i = 0; i < 3; i++) {
    p1[0] = (uint8_t)(btn_name[i] & 0xFFU);
    p1[1] = (uint8_t)((btn_name[i] >> 8) & 0xFFU);
    p1 += 2;
  }
  for (int32_t i = 0; i < child_id_len; i++) {
    p1[0] = (uint8_t)(child_id_u16[i] & 0xFFU);
    p1[1] = (uint8_t)((child_id_u16[i] >> 8) & 0xFFU);
    p1 += 2;
  }
  return total;
}

static void test_m04_macos_a11y_identifier_roundtrip_unicode_update_and_teardown(void) {
  g_tests_run += 1;

  CHECK_EQ_I32(prism_macos_a11y_live_element_count(), 0, "m04 a11y live == 0 before test");

  prism_macos_host_config_t cfg = prism_macos_host_default_config(PRISM_APP_KIND_COUNTER);
  cfg.logical_width = 420.0;
  cfg.logical_height = 320.0;
  cfg.scale_factor = 1.0;

  prism_macos_host_t *host = prism_macos_host_create(&cfg);
  CHECK(host != NULL, "m04 macOS Counter host created");
  if (host == NULL) {
    return;
  }
  CHECK_EQ_I32(prism_macos_host_render_frame(host), PRISM_OK, "m04 render frame 0");

  @autoreleasepool {
    NSView *view = prism_macos_host_get_nsview(host);
    CHECK(view != nil, "m04 NSView non-nil");

    /* 1. Verify MoonBit-emitted a11y_id values on real AppKit PrismA11yElement tree */
    PrismA11yElement *winElem = find_a11y_element(view, NSAccessibilityWindowRole, nil, @"Window");
    PrismA11yElement *rootGrp = find_a11y_element(view, NSAccessibilityGroupRole, nil, @"Counter App");
    PrismA11yElement *cntGrp = find_a11y_element(view, NSAccessibilityGroupRole, nil, @"Counter");
    PrismA11yElement *incBtn = find_a11y_element(view, NSAccessibilityButtonRole, nil, @"Increment");
    PrismA11yElement *themeBtn = find_a11y_element(view, NSAccessibilityButtonRole, nil, @"Theme");

    CHECK(winElem != nil && rootGrp != nil && cntGrp != nil && incBtn != nil && themeBtn != nil,
          "m04 found all Counter PrismA11yElement nodes");
    CHECK([winElem isAccessibilitySelectorAllowed:@selector(accessibilityIdentifier)],
          "m04 accessibilityIdentifier selector allowed");
    NSString *winId = [winElem accessibilityIdentifier];
    NSString *rootId = [rootGrp accessibilityIdentifier];
    NSString *cntId = [cntGrp accessibilityIdentifier];
    NSString *incId = [incBtn accessibilityIdentifier];
    NSString *themeId = [themeBtn accessibilityIdentifier];
    CHECK(winId != nil && [winId isEqualToString:@""], "m04 Window accessibilityIdentifier == \"\"");
    CHECK(rootId != nil && [rootId isEqualToString:@"counter.root"],
          "m04 Counter App accessibilityIdentifier == \"counter.root\"");
    CHECK(cntId != nil && [cntId isEqualToString:@"counter.value"],
          "m04 Counter text accessibilityIdentifier == \"counter.value\"");
    CHECK(incId != nil && [incId isEqualToString:@"counter.increment"],
          "m04 Increment accessibilityIdentifier == \"counter.increment\"");
    CHECK(themeId != nil && [themeId isEqualToString:@""],
          "m04 untagged Theme accessibilityIdentifier == \"\"");

    /* 2. Dynamic incremental PRMA updates (ASCII -> CJK+Emoji+NUL -> empty -> hidden -> nil) */
    prism_macos_a11y_t *probe = prism_macos_a11y_create(host);
    CHECK(probe != NULL, "m04 standalone prism_macos_a11y_t created");
    if (probe != NULL) {
      uint64_t wh = prism_macos_host_get_window_handle(host);
      uint8_t pkt[512];

      const uint16_t id_ascii[8] = { 'b', 't', 'n', '.', 'i', 'n', 'i', 't' };
      size_t len1 = macos_build_prma_two_node_pkt(
          pkt, sizeof(pkt), 1, PRISM_A11Y_UPDATE_FLAG_FULL_RESET, 0, id_ascii, 8);
      CHECK(len1 > 0U, "m04 built initial PRMA");
      prism_macos_a11y_on_update(probe, wh, pkt, (int32_t)len1);
      PrismA11yElement *dynElem = prism_macos_a11y_element_for_node_id(probe, 2);
      CHECK(dynElem != nil, "m04 lookup dynamic element");
      CHECK([[dynElem accessibilityIdentifier] isEqualToString:@"btn.init"],
            "m04 initial accessibilityIdentifier == \"btn.init\"");

      const uint16_t id_uni[9] = {
          'i', 'd', '-', 0x4E2DU, 0x6587U, 0xD83DU, 0xDE80U, 0x0000U, '!'
      };
      size_t len2 = macos_build_prma_two_node_pkt(pkt, sizeof(pkt), 2, 0, 0, id_uni, 9);
      CHECK(len2 > 0U, "m04 built unicode update PRMA");
      prism_macos_a11y_on_update(probe, wh, pkt, (int32_t)len2);
      NSString *gotUni = [dynElem accessibilityIdentifier];
      NSString *expUni = [[NSString alloc] initWithCharacters:(const unichar *)id_uni length:9];
      CHECK(gotUni != nil && [gotUni length] == 9 && [gotUni isEqualToString:expUni],
            "m04 dynamic CJK + Emoji surrogate + embedded NUL accessibilityIdentifier exact");

      size_t len3 = macos_build_prma_two_node_pkt(pkt, sizeof(pkt), 3, 0, 0, NULL, 0);
      CHECK(len3 > 0U, "m04 built empty clear PRMA");
      prism_macos_a11y_on_update(probe, wh, pkt, (int32_t)len3);
      NSString *gotEmpty = [dynElem accessibilityIdentifier];
      CHECK(gotEmpty != nil && [gotEmpty isEqualToString:@""],
            "m04 cleared accessibilityIdentifier == \"\"");

      size_t len4 = macos_build_prma_two_node_pkt(
          pkt, sizeof(pkt), 4, 0, PRISM_A11Y_STATE_HIDDEN, id_ascii, 8);
      CHECK(len4 > 0U, "m04 built hidden node PRMA");
      prism_macos_a11y_on_update(probe, wh, pkt, (int32_t)len4);
      CHECK([dynElem accessibilityIdentifier] == nil,
            "m04 hidden element accessibilityIdentifier returns nil");

      prism_macos_a11y_destroy(probe);
      CHECK([dynElem accessibilityIdentifier] == nil,
            "m04 destroyed element accessibilityIdentifier returns nil");
    }

    /* 3. Unmounting dynamic subtree via ClearLastNode invalidates stale Increment element -> nil */
    prism_host_event_t ev_clear = prism_event_clear_last_node();
    CHECK_EQ_I32(prism_macos_host_dispatch_event(host, &ev_clear), PRISM_OK, "m04 clear_last_node");
    CHECK([incBtn accessibilityIdentifier] == nil,
          "m04 removed Increment element returns nil for accessibilityIdentifier");
  }

  prism_session_diagnostics_t diag;
  prism_macos_host_stats_t fstats;
  CHECK_EQ_I32((int32_t)prism_macos_host_destroy(host, &diag, &fstats), 0, "m04 destroy Counter host");
  CHECK_EQ_I32(diag.is_strictly_clean, 1, "m04 Counter host strictly clean");
  CHECK_EQ_I32(prism_macos_a11y_live_element_count(), 0, "m04 a11y live elements == 0 after destroy");
  printf("  [ok] m04_macos_a11y_identifier_roundtrip_unicode_update_and_teardown (counter/unicode/clear/hidden/teardown=OK)\n");
}

static size_t macos_build_prma_role_state_pkt(
    uint8_t *buf,
    size_t cap,
    int32_t seq,
    int32_t flags,
    int32_t child_role,
    int32_t child_state_flags) {
  size_t root_aligned = (size_t)PRISM_A11Y_NODE_HEADER_BYTES + 16U; /* 1 child (4B) + 3 u16 (6B) -> align8 = 16 */
  size_t child_aligned = (size_t)PRISM_A11Y_NODE_HEADER_BYTES + 16U; /* 3 u16 name (6B) + 4 u16 value (8B) -> 14 -> align8 = 16 */
  size_t total = (size_t)PRISM_A11Y_UPDATE_HEADER_BYTES + root_aligned + child_aligned;
  if (total > cap) {
    return 0U;
  }
  memset(buf, 0, total);
  macos_test_wr_i32_le(buf + 0, (int32_t)PRISM_A11Y_UPDATE_MAGIC);
  macos_test_wr_i32_le(buf + 4, PRISM_PROTOCOL_VERSION);
  macos_test_wr_i32_le(buf + 8, (int32_t)total);
  macos_test_wr_i32_le(buf + 12, seq);
  macos_test_wr_i32_le(buf + 16, 1);
  macos_test_wr_i32_le(buf + 28, flags);
  macos_test_wr_i32_le(buf + 32, 2);

  uint8_t *r0 = buf + PRISM_A11Y_UPDATE_HEADER_BYTES;
  macos_test_wr_i32_le(r0 + 0, 1);
  macos_test_wr_i32_le(r0 + 4, 0);
  macos_test_wr_i32_le(r0 + 8, PRISM_A11Y_ROLE_WINDOW);
  macos_test_wr_i32_le(r0 + 32, -1);
  macos_test_wr_i32_le(r0 + 40, -1);
  macos_test_wr_i32_le(r0 + 44, -1);
  macos_test_wr_i32_le(r0 + 48, 1);
  macos_test_wr_i32_le(r0 + 52, 3);
  macos_test_wr_f64_le(r0 + 80, 420.0);
  macos_test_wr_f64_le(r0 + 88, 320.0);
  uint8_t *p0 = r0 + PRISM_A11Y_NODE_HEADER_BYTES;
  macos_test_wr_i32_le(p0, 2);
  p0 += 4;
  const uint16_t win_name[3] = { 'W', 'i', 'n' };
  for (int i = 0; i < 3; i++) {
    p0[0] = (uint8_t)(win_name[i] & 0xFFU);
    p0[1] = (uint8_t)((win_name[i] >> 8) & 0xFFU);
    p0 += 2;
  }

  uint8_t *r1 = r0 + root_aligned;
  macos_test_wr_i32_le(r1 + 0, 2);
  macos_test_wr_i32_le(r1 + 4, 1);
  macos_test_wr_i32_le(r1 + 8, child_role);
  macos_test_wr_i32_le(r1 + 12, child_state_flags);
  macos_test_wr_i32_le(r1 + 16, PRISM_A11Y_ACTION_MASK_FOCUS | PRISM_A11Y_ACTION_MASK_SET_VALUE);
  macos_test_wr_i32_le(r1 + 32, -1);
  macos_test_wr_i32_le(r1 + 40, -1);
  macos_test_wr_i32_le(r1 + 44, -1);
  macos_test_wr_i32_le(r1 + 48, 0);
  macos_test_wr_i32_le(r1 + 52, 3); /* name_len */
  macos_test_wr_i32_le(r1 + 56, 4); /* value_len */
  macos_test_wr_i32_le(r1 + 60, 0);
  macos_test_wr_f64_le(r1 + 64, 16.0);
  macos_test_wr_f64_le(r1 + 72, 16.0);
  macos_test_wr_f64_le(r1 + 80, 180.0);
  macos_test_wr_f64_le(r1 + 88, 32.0);
  uint8_t *p1 = r1 + PRISM_A11Y_NODE_HEADER_BYTES;
  const uint16_t fld_name[3] = { 'P', 'w', 'd' };
  const uint16_t fld_val[4] = { 0x2022U, 0x2022U, 0x2022U, 0x2022U };
  for (int i = 0; i < 3; i++) {
    p1[0] = (uint8_t)(fld_name[i] & 0xFFU);
    p1[1] = (uint8_t)((fld_name[i] >> 8) & 0xFFU);
    p1 += 2;
  }
  for (int i = 0; i < 4; i++) {
    p1[0] = (uint8_t)(fld_val[i] & 0xFFU);
    p1[1] = (uint8_t)((fld_val[i] >> 8) & 0xFFU);
    p1 += 2;
  }
  return total;
}

static void test_m02_macos_a11y_secure_text_field_subrole(void) {
  g_tests_run += 1;

  CHECK_EQ_I32(prism_macos_a11y_live_element_count(), 0, "m02_sec a11y live == 0 before test");
  CHECK(prism_macos_a11y_subrole_for_tag(PRISM_A11Y_ROLE_TEXT_FIELD) == nil,
        "m02_sec prism_macos_a11y_subrole_for_tag signature/behavior unchanged");

  prism_macos_host_config_t cfg = prism_macos_host_default_config(PRISM_APP_KIND_COUNTER);
  cfg.logical_width = 420.0;
  cfg.logical_height = 320.0;
  cfg.scale_factor = 1.0;

  prism_macos_host_t *host = prism_macos_host_create(&cfg);
  CHECK(host != NULL, "m02_sec macOS host created");
  if (host == NULL) {
    return;
  }
  CHECK_EQ_I32(prism_macos_host_render_frame(host), PRISM_OK, "m02_sec render frame 0");

  @autoreleasepool {
    prism_macos_a11y_t *probe = prism_macos_a11y_create(host);
    CHECK(probe != NULL, "m02_sec standalone prism_macos_a11y_t created");
    if (probe != NULL) {
      uint64_t wh = prism_macos_host_get_window_handle(host);
      uint8_t pkt[512];

      /* 1. TEXT_FIELD with PRISM_A11Y_STATE_SECURE -> NSAccessibilitySecureTextFieldSubrole */
      size_t len1 = macos_build_prma_role_state_pkt(
          pkt, sizeof(pkt), 1, PRISM_A11Y_UPDATE_FLAG_FULL_RESET,
          PRISM_A11Y_ROLE_TEXT_FIELD, PRISM_A11Y_STATE_SECURE);
      CHECK(len1 > 0U, "m02_sec built secure text field PRMA");
      prism_macos_a11y_on_update(probe, wh, pkt, (int32_t)len1);
      PrismA11yElement *elem = prism_macos_a11y_element_for_node_id(probe, 2);
      CHECK(elem != nil, "m02_sec found element 2");
      CHECK([[elem accessibilityRole] isEqualToString:NSAccessibilityTextFieldRole],
            "m02_sec role == NSAccessibilityTextFieldRole");
      CHECK([[elem accessibilitySubrole] isEqualToString:NSAccessibilitySecureTextFieldSubrole],
            "m02_sec secure TEXT_FIELD subrole == NSAccessibilitySecureTextFieldSubrole");
      NSString *val = [elem accessibilityValue];
      const unichar bullets[4] = { 0x2022, 0x2022, 0x2022, 0x2022 };
      NSString *expBullets = [NSString stringWithCharacters:bullets length:4];
      CHECK(val != nil && [val isEqualToString:expBullets],
            "m02_sec secure TEXT_FIELD value == masked bullets");

      /* 2. Clearing PRISM_A11Y_STATE_SECURE -> subrole == nil */
      size_t len2 = macos_build_prma_role_state_pkt(
          pkt, sizeof(pkt), 2, 0, PRISM_A11Y_ROLE_TEXT_FIELD, 0);
      CHECK(len2 > 0U, "m02_sec built plain text field PRMA");
      prism_macos_a11y_on_update(probe, wh, pkt, (int32_t)len2);
      CHECK([elem accessibilitySubrole] == nil,
            "m02_sec non-secure TEXT_FIELD subrole == nil");

      /* 3. Non-TEXT_FIELD (BUTTON) with PRISM_A11Y_STATE_SECURE -> subrole == nil */
      size_t len3 = macos_build_prma_role_state_pkt(
          pkt, sizeof(pkt), 3, PRISM_A11Y_UPDATE_FLAG_FULL_RESET,
          PRISM_A11Y_ROLE_BUTTON, PRISM_A11Y_STATE_SECURE);
      CHECK(len3 > 0U, "m02_sec built secure button PRMA");
      prism_macos_a11y_on_update(probe, wh, pkt, (int32_t)len3);
      PrismA11yElement *btnElem = prism_macos_a11y_element_for_node_id(probe, 2);
      CHECK(btnElem != nil && [btnElem accessibilitySubrole] == nil,
            "m02_sec BUTTON with SECURE flag does not expose SecureTextFieldSubrole");

      prism_macos_a11y_destroy(probe);
    }
  }

  prism_session_diagnostics_t diag;
  prism_macos_host_stats_t fstats;
  CHECK_EQ_I32((int32_t)prism_macos_host_destroy(host, &diag, &fstats), 0, "m02_sec destroy host");
  CHECK_EQ_I32(diag.is_strictly_clean, 1, "m02_sec host strictly clean");
  CHECK_EQ_I32(prism_macos_a11y_live_element_count(), 0, "m02_sec a11y live == 0 after destroy");
  printf("  [ok] m02_macos_a11y_secure_text_field_subrole (secure_subrole/toggle/role_guard/teardown=OK)\n");
}

/* ---- Q-02 M-01.1: Three-layer flipped NSView sandwich, PRMS slots, overlay hitTest & KVO focus ---- */

@interface PrismTestClickCountView : NSView
@property(nonatomic, assign) int32_t mouseDownCount;
@property(nonatomic, assign) int32_t mouseUpCount;
@property(nonatomic, assign) NSPoint lastLocalPoint;
@property(nonatomic, assign) BOOL focusOnMouseDown;
@property(nonatomic, assign) CGFloat fillR;
@property(nonatomic, assign) CGFloat fillG;
@property(nonatomic, assign) CGFloat fillB;
@end

@implementation PrismTestClickCountView

- (instancetype)initWithFrame:(NSRect)frameRect {
  self = [super initWithFrame:frameRect];
  if (self != nil) {
    _mouseDownCount = 0;
    _mouseUpCount = 0;
    _lastLocalPoint = NSZeroPoint;
    _focusOnMouseDown = YES;
    _fillR = 0.0;
    _fillG = 0.0;
    _fillB = 211.0 / 255.0;
  }
  return self;
}

- (BOOL)isFlipped {
  return YES;
}

- (BOOL)acceptsFirstResponder {
  return YES;
}

- (void)drawRect:(NSRect)dirtyRect {
  (void)dirtyRect;
  NSColor *c = [NSColor colorWithSRGBRed:self.fillR green:self.fillG blue:self.fillB alpha:1.0];
  [c setFill];
  NSRectFill([self bounds]);
}

- (void)mouseDown:(NSEvent *)event {
  self.mouseDownCount += 1;
  self.lastLocalPoint = [self convertPoint:[event locationInWindow] fromView:nil];
  if (self.focusOnMouseDown && [self window] != nil) {
    [[self window] makeFirstResponder:self];
  }
}

- (void)mouseUp:(NSEvent *)event {
  (void)event;
  self.mouseUpCount += 1;
}

@end

@interface PrismTestDescendantResponderView : NSView
@end

@implementation PrismTestDescendantResponderView

- (BOOL)isFlipped {
  return YES;
}

- (BOOL)acceptsFirstResponder {
  return YES;
}

@end

typedef struct m01_slot_observer_log {
  int32_t event_count;
  int32_t query_ok_count;
  int32_t reentrancy_failures;
  int32_t saw_slot1;
  int32_t saw_slot2;
  int32_t removed_count;
  prism_macos_slot_change_t last_slot1;
  prism_macos_slot_change_t last_slot2;
} m01_slot_observer_log_t;

static void m01_test_slot_observer(
    void *user_data,
    prism_macos_host_t *host,
    const prism_macos_slot_change_t *change) {
  m01_slot_observer_log_t *log = (m01_slot_observer_log_t *)user_data;
  if (log == NULL || change == NULL) {
    return;
  }
  log->event_count += 1;
  if (change->removed) {
    log->removed_count += 1;
  }
  if (change->slot_id == 1 && !change->removed) {
    log->saw_slot1 += 1;
    log->last_slot1 = *change;
  } else if (change->slot_id == 2 && !change->removed) {
    log->saw_slot2 += 1;
    log->last_slot2 = *change;
  }
  /* Prove observer executes strictly AFTER frame ack (in_host_callback == 0): query succeeds. */
  prism_interaction_state_t istate;
  int32_t qrc = prism_macos_host_query_interaction_state(host, &istate);
  if (qrc == PRISM_OK) {
    log->query_ok_count += 1;
  } else if (qrc == PRISM_ERR_REENTRANCY) {
    log->reentrancy_failures += 1;
  }
}

static void test_m01_macos_sandwich_pixels_hittest_passthrough_and_clip_containers(
    prism_macos_backend_t backend,
    const char *label) {
  g_tests_run += 1;
  @autoreleasepool {
    prism_macos_host_config_t cfg = prism_macos_host_default_config(PRISM_APP_KIND_COUNTER);
    cfg.use_sandwich_probe = 1;
    cfg.enable_split_overlay_plane = 1;
    cfg.enable_native_slots = 1;
    cfg.logical_width = 480.0;
    cfg.logical_height = 360.0;
    cfg.scale_factor = 1.0;
    cfg.requested_backend = backend;

    prism_macos_host_t *host = prism_macos_host_create(&cfg);
    CHECK(host != NULL, "m01 sandwich host create");

    m01_slot_observer_log_t obs_log;
    memset(&obs_log, 0, sizeof(obs_log));
    prism_macos_host_set_slot_observer(host, m01_test_slot_observer, &obs_log);

    /* Render Frame 0 and verify 3-layer flipped NSView hierarchy & PRMS post-frame sync. */
    CHECK_EQ_I32(prism_macos_host_render_frame(host), PRISM_OK, "m01 frame 0");
    prism_macos_host_stats_t st0 = prism_macos_host_get_stats(host);
    CHECK_EQ_I32(st0.split_overlay_plane_enabled, 1, "m01 split_overlay enabled");
    CHECK_EQ_I32(st0.native_slots_enabled, 1, "m01 native_slots enabled");
    CHECK_EQ_I32(st0.reentrancy_errors, 0, "m01 zero reentrancy errors");
    CHECK_EQ_I32(st0.native_slot_live_count, 2, "m01 2 initial PRMS slots");
    CHECK(st0.native_slot_sync_calls >= 1, "m01 post-frame slot sync executed");
    CHECK_EQ_I32(obs_log.reentrancy_failures, 0, "m01 slot observer zero reentrancy");
    CHECK(obs_log.query_ok_count == obs_log.event_count && obs_log.saw_slot1 >= 1 && obs_log.saw_slot2 >= 1,
          "m01 slot observer received slot 1 & 2 post-frame with live queries");
    CHECK(fabs(obs_log.last_slot1.bounds.x - 20.0) < 0.5 &&
          fabs(obs_log.last_slot1.bounds.y - 70.0) < 0.5 &&
          fabs(obs_log.last_slot1.bounds.width - 200.0) < 0.5 &&
          fabs(obs_log.last_slot1.bounds.height - 100.0) < 0.5,
          "m01 slot 1 geometry exact (20,70,200,100)");
    CHECK_EQ_I32(obs_log.last_slot1.has_clip, 0, "m01 slot 1 unclipped");
    CHECK_EQ_I32(obs_log.last_slot2.has_clip, 1, "m01 slot 2 clipped inside ScrollView");
    CHECK(fabs(obs_log.last_slot2.clip_rect.height - 60.0) < 0.5,
          "m01 slot 2 partial clip height == 60");

    NSView *base_view = prism_macos_host_get_nsview(host);
    NSView *slot_container = prism_macos_host_get_slot_container_view(host);
    NSView *overlay_view = prism_macos_host_get_overlay_view(host);
    CHECK(base_view != nil && slot_container != nil && overlay_view != nil,
          "m01 layer 0/1/2 views exist");
    CHECK([base_view isFlipped] && [slot_container isFlipped] && [overlay_view isFlipped],
          "m01 all 3 layers are flipped");
    CHECK(![overlay_view isOpaque] && [overlay_view layer] != nil && ![overlay_view layer].opaque,
          "m01 Layer 2 overlay view & layer are non-opaque");
    NSArray<NSView *> *base_subs = [base_view subviews];
    NSUInteger idx_slots = [base_subs indexOfObject:slot_container];
    NSUInteger idx_overlay = [base_subs indexOfObject:overlay_view];
    CHECK(idx_slots != NSNotFound && idx_overlay != NSNotFound && idx_overlay > idx_slots,
          "m01 Layer 2 PrismOverlayHostView strictly NSWindowAbove Layer 1 PrismNativeSlotContainerView");

    NSView *clip1 = prism_macos_host_get_slot_clip_view(host, 1);
    NSView *clip2 = prism_macos_host_get_slot_clip_view(host, 2);
    CHECK(clip1 != nil && clip2 != nil, "m01 slot clip views 1 & 2 created");
    CHECK([clip1 isFlipped] && [clip1 wantsLayer] && [clip1 layer].masksToBounds,
          "m01 slot 1 clip view flipped & masksToBounds");
    CHECK(fabs((double)[clip1 layer].cornerRadius - 8.0) < 0.1,
          "m01 slot 1 clip view cornerRadius == 8.0");
    CHECK(fabs((double)[clip2 frame].size.height - 60.0) < 0.5 &&
          fabs((double)[clip2 layer].cornerRadius - 12.0) < 0.1,
          "m01 slot 2 clip view partial height 60 & cornerRadius 12");

    /* Attach custom click-counting blue NSView to slot 1 and verify its layer is NOT mutated. */
    PrismTestClickCountView *ext1 =
        [[PrismTestClickCountView alloc] initWithFrame:NSMakeRect(0, 0, 10, 10)];
    CHECK_EQ_I32(prism_macos_host_attach_external_view(host, 1, ext1), PRISM_OK,
                 "m01 attach ext1 to slot 1");
    CHECK(fabs((double)[ext1 frame].origin.x) < 0.5 &&
          fabs((double)[ext1 frame].origin.y) < 0.5 &&
          fabs((double)[ext1 frame].size.width - 200.0) < 0.5 &&
          fabs((double)[ext1 frame].size.height - 100.0) < 0.5,
          "m01 ext1 fills clip1 local (0,0,200,100)");
    CHECK(![ext1 wantsLayer] || [ext1 layer] == nil || [ext1 layer].cornerRadius == 0.0,
          "m01 ext1.layer never mutated by host");

    PrismTestClickCountView *ext2 =
        [[PrismTestClickCountView alloc] initWithFrame:NSMakeRect(0, 0, 10, 10)];
    ext2.fillR = 0.0;
    ext2.fillG = 180.0 / 255.0;
    ext2.fillB = 220.0 / 255.0;
    CHECK_EQ_I32(prism_macos_host_attach_external_view(host, 2, ext2), PRISM_OK,
                 "m01 attach ext2 to slot 2");
    CHECK(fabs((double)[ext2 frame].origin.x) < 0.5 &&
          fabs((double)[ext2 frame].origin.y) < 0.5 &&
          fabs((double)[ext2 frame].size.width - 160.0) < 0.5 &&
          fabs((double)[ext2 frame].size.height - 100.0) < 0.5,
          "m01 ext2 keeps full 160x100 inside clipped 160x60 clip2");

    /* 0Hz idle check on Layer 2 when overlay is closed. */
    int32_t ov_draws_before_idle = st0.overlay_backing_draw_count;
    int32_t ov_noops_before_idle = st0.overlay_skipped_noop_frames;
    CHECK_EQ_I32(prism_macos_host_render_frame(host), PRISM_OK, "m01 idle frame");
    prism_macos_host_stats_t st_idle = prism_macos_host_get_stats(host);
    CHECK_EQ_I32(st_idle.overlay_backing_draw_count, ov_draws_before_idle,
                 "m01 overlay 0Hz idle draw count unchanged");
    CHECK_EQ_I32(st_idle.overlay_skipped_noop_frames, ov_noops_before_idle + 1,
                 "m01 overlay skipped noop incremented");

    /* Overlay CLOSED: hitTest reaches ext1 inside slot 1, and baseView in blank area. */
    CHECK(prism_macos_host_hit_test_logical(host, 70.0, 120.0) == ext1,
          "m01 closed overlay: (70,120) hits ext1");
    CHECK(prism_macos_host_hit_test_logical(host, 170.0, 120.0) == ext1,
          "m01 closed overlay: (170,120) hits ext1");
    CHECK(prism_macos_host_hit_test_logical(host, 300.0, 300.0) == base_view,
          "m01 closed overlay: blank (300,300) penetrates Layer 1 to base_view");

    int32_t pw = 0, ph = 0;
    prism_macos_host_get_physical_size(host, &pw, &ph);
    size_t pbytes = (size_t)pw * (size_t)ph * 4U;
    uint8_t *comp = (uint8_t *)malloc(pbytes);
    uint8_t *ov_px = (uint8_t *)malloc(pbytes);
    CHECK(comp != NULL && ov_px != NULL, "m01 alloc pixel buffers");

    CHECK_EQ_I32(prism_macos_host_capture_composited_sandwich_pixels(host, comp, pbytes),
                 PRISM_OK, "m01 capture closed sandwich");
    uint8_t px_left[4], px_right[4], px_base[4];
    sample_pixel(comp, pw, ph, 70, 120, px_left);
    sample_pixel(comp, pw, ph, 170, 120, px_right);
    sample_pixel(comp, pw, ph, 300, 300, px_base);
    CHECK(color_near(px_left, 0, 0, 211, 20), "m01 closed sandwich (70,120) is Layer 1 blue");
    CHECK(color_near(px_right, 0, 0, 211, 20), "m01 closed sandwich (170,120) is Layer 1 blue");
    CHECK(color_near(px_base, 25, 194, 4, 20), "m01 closed sandwich (300,300) is Layer 0 green");
    prism_macos_host_stats_t st_cap = prism_macos_host_get_stats(host);
    CHECK_EQ_I32(st_cap.cg_draw_rect_frames, 0, "m01 headless capture preserves cg_draw_rect_frames==0");
    CHECK_EQ_I32(st_cap.overlay_cg_draw_rect_frames, 0,
                 "m01 headless capture preserves overlay_cg_draw_rect_frames==0");

    /* Open Layer 2 red overlay (menu cmd 970) covering left half (20..120, 70..170) of slot 1. */
    prism_host_event_t ev_toggle_ov = prism_event_menu_command(970, PRISM_MENU_COMMAND_SOURCE_MENU);
    CHECK_EQ_I32(prism_macos_host_dispatch_event(host, &ev_toggle_ov), PRISM_OK, "m01 open overlay");

    /* Verify Layer 2 transparent backing directly via read_overlay_pixels. */
    CHECK_EQ_I32(prism_macos_host_read_overlay_pixels(host, ov_px, pbytes), PRISM_OK,
                 "m01 read overlay pixels");
    sample_pixel(ov_px, pw, ph, 70, 120, px_left);
    sample_pixel(ov_px, pw, ph, 170, 120, px_right);
    sample_pixel(ov_px, pw, ph, 300, 300, px_base);
    CHECK(color_near(px_left, 209, 0, 5, 6), "m01 overlay backing (70,120) is opaque red");
    CHECK(px_right[0] == 0 && px_right[1] == 0 && px_right[2] == 0 && px_right[3] == 0,
          "m01 overlay backing (170,120) is fully transparent (0,0,0,0)");
    CHECK(px_base[0] == 0 && px_base[1] == 0 && px_base[2] == 0 && px_base[3] == 0,
          "m01 overlay backing (300,300) is fully transparent (0,0,0,0)");
    CHECK(prism_macos_host_find_drawn_text_id_ascii(host, "Ov") > 0,
          "m01 shared text_pool drew 'Ov' on Layer 2");

    /* Verify real AppKit 3-layer composited pixels: Red over Blue, Blue outside Red, Green outside Slot. */
    CHECK_EQ_I32(prism_macos_host_capture_composited_sandwich_pixels(host, comp, pbytes),
                 PRISM_OK, "m01 capture open sandwich");
    sample_pixel(comp, pw, ph, 70, 120, px_left);
    sample_pixel(comp, pw, ph, 170, 120, px_right);
    sample_pixel(comp, pw, ph, 300, 300, px_base);
    CHECK(color_near(px_left, 209, 0, 5, 22),
          "m01 open sandwich overlap (70,120) displays Layer 2 RED over Layer 1 blue");
    CHECK(color_near(px_right, 0, 0, 211, 22),
          "m01 open sandwich uncovered slot (170,120) displays Layer 1 BLUE");
    CHECK(color_near(px_base, 25, 194, 4, 22),
          "m01 open sandwich blank (300,300) displays Layer 0 GREEN");

    /* Hit-test & click routing: overlap hits overlay_view, transparent slot hits ext1, blank hits baseView. */
    CHECK(prism_macos_host_hit_test_logical(host, 70.0, 120.0) == overlay_view,
          "m01 open overlay: (70,120) hits Layer 2 overlay_view");
    CHECK(prism_macos_host_hit_test_logical(host, 170.0, 120.0) == ext1,
          "m01 open overlay: transparent (170,120) penetrates Layer 2 to Layer 1 ext1");
    CHECK(prism_macos_host_hit_test_logical(host, 300.0, 300.0) == base_view,
          "m01 open overlay: transparent (300,300) penetrates Layer 2 & 1 to Layer 0 base_view");

    /* Click inside red overlay -> intercepted by overlay, forwarded to MoonBit, ext1 untouched! */
    CHECK_EQ_I32(prism_macos_host_send_window_mouse_down(host, 70.0, 120.0, PRISM_MOUSE_BUTTON_LEFT, 1, 0),
                 PRISM_OK, "m01 click on overlay down");
    CHECK_EQ_I32(ext1.mouseDownCount, 0, "m01 overlay click did NOT leak to ext1");
    CHECK(prism_macos_host_find_drawn_text_id_ascii(host, "Base=0 Ov=1 Cl=0") > 0,
          "m01 overlay click forwarded to MoonBit (Ov=1)");
    CHECK_EQ_I32(prism_macos_host_send_window_mouse_up(host, 70.0, 120.0, PRISM_MOUSE_BUTTON_LEFT, 1, 0),
                 PRISM_OK, "m01 click on overlay up");

    /* Editor starts focused; clicking transparent right half of slot 1 hits ext1 & blurs editor via KVO! */
    prism_interaction_state_t istate;
    CHECK_EQ_I32(prism_macos_host_query_interaction_state(host, &istate), PRISM_OK, "m01 query istate before ext click");
    CHECK_EQ_I32(istate.has_focused_editor, 1, "m01 editor initially focused");

    CHECK_EQ_I32(prism_macos_host_send_window_mouse_down(host, 170.0, 120.0, PRISM_MOUSE_BUTTON_LEFT, 1, 0),
                 PRISM_OK, "m01 click on ext1 down");
    CHECK_EQ_I32(prism_macos_host_send_window_mouse_up(host, 170.0, 120.0, PRISM_MOUSE_BUTTON_LEFT, 1, 0),
                 PRISM_OK, "m01 click on ext1 up");
    CHECK_EQ_I32(ext1.mouseDownCount, 1, "m01 transparent area click reached ext1 (mouseDownCount==1)");
    CHECK_EQ_I32(prism_macos_host_query_interaction_state(host, &istate), PRISM_OK, "m01 query istate after ext click");
    CHECK_EQ_I32(istate.has_focused_editor, 0, "m01 ExternalFocusChanged blurred internal editor");
    prism_macos_host_stats_t st_ext_focus = prism_macos_host_get_stats(host);
    CHECK_EQ_I32(st_ext_focus.active_external_slot_id, 1, "m01 active_external_slot_id == 1");
    CHECK_EQ_I32(st_ext_focus.external_focus_enter_count, 1, "m01 external_focus_enter_count == 1");

    /* CaretBlinkTick while blurred produces a noop frame (caret stopped blinking). */
    int32_t draws_before_blink = st_ext_focus.backing_draw_count;
    CHECK_EQ_I32(prism_macos_host_send_caret_blink_tick(host), PRISM_OK, "m01 blink tick while blurred");
    prism_macos_host_stats_t st_after_blink = prism_macos_host_get_stats(host);
    CHECK_EQ_I32(st_after_blink.backing_draw_count, draws_before_blink,
                 "m01 blurred editor caret blink stopped (0 backing draws)");

    /* Click Layer 0 base button at (350, 30) -> pulls firstResponder back to baseView & increments Base! */
    CHECK_EQ_I32(prism_macos_host_send_window_mouse_down(host, 350.0, 30.0, PRISM_MOUSE_BUTTON_LEFT, 1, 0),
                 PRISM_OK, "m01 click base button down");
    CHECK_EQ_I32(prism_macos_host_send_window_mouse_up(host, 350.0, 30.0, PRISM_MOUSE_BUTTON_LEFT, 1, 0),
                 PRISM_OK, "m01 click base button up");
    CHECK([prism_macos_host_get_nswindow(host) firstResponder] == base_view,
          "m01 Layer 0 click pulled firstResponder back to baseView");
    prism_macos_host_stats_t st_pull = prism_macos_host_get_stats(host);
    CHECK_EQ_I32(st_pull.active_external_slot_id, 0, "m01 active_external_slot_id reset to 0");
    CHECK(st_pull.focus_pullback_count >= 1, "m01 focus_pullback_count >= 1");
    CHECK(prism_macos_host_find_drawn_text_id_ascii(host, "Base=1 Ov=1 Cl=0") > 0,
          "m01 base button click registered (Base=1)");

    /* ScrollView slot 2 full / out / partial clipping & slot 1 shift / visibility toggle. */
    prism_host_event_t ev_s2_full = prism_event_menu_command(975, PRISM_MENU_COMMAND_SOURCE_MENU);
    CHECK_EQ_I32(prism_macos_host_dispatch_event(host, &ev_s2_full), PRISM_OK, "m01 scroll slot 2 full");
    CHECK(![clip2 isHidden] && fabs((double)[clip2 frame].size.height - 100.0) < 0.5,
          "m01 slot 2 fully visible (height 100)");

    prism_host_event_t ev_s2_out = prism_event_menu_command(976, PRISM_MENU_COMMAND_SOURCE_MENU);
    CHECK_EQ_I32(prism_macos_host_dispatch_event(host, &ev_s2_out), PRISM_OK, "m01 scroll slot 2 out");
    CHECK([clip2 isHidden], "m01 slot 2 hidden when scrolled completely out of ScrollView");

    prism_host_event_t ev_s2_part = prism_event_menu_command(974, PRISM_MENU_COMMAND_SOURCE_MENU);
    CHECK_EQ_I32(prism_macos_host_dispatch_event(host, &ev_s2_part), PRISM_OK, "m01 scroll slot 2 partial");
    CHECK(![clip2 isHidden] && fabs((double)[clip2 frame].size.height - 60.0) < 0.5,
          "m01 slot 2 restored partial clip (height 60)");

    prism_host_event_t ev_shift1 = prism_event_menu_command(973, PRISM_MENU_COMMAND_SOURCE_MENU);
    CHECK_EQ_I32(prism_macos_host_dispatch_event(host, &ev_shift1), PRISM_OK, "m01 shift slot 1");
    CHECK(fabs((double)[clip1 frame].origin.x - 30.0) < 0.5 &&
          fabs((double)[clip1 frame].size.width - 210.0) < 0.5 &&
          fabs((double)[ext1 frame].size.width - 210.0) < 0.5,
          "m01 shifted slot 1 clip & ext1 frames updated post-frame");

    prism_host_event_t ev_vis1 = prism_event_menu_command(972, PRISM_MENU_COMMAND_SOURCE_MENU);
    CHECK_EQ_I32(prism_macos_host_dispatch_event(host, &ev_vis1), PRISM_OK, "m01 hide slot 1");
    CHECK([clip1 isHidden], "m01 slot 1 hidden on visible=false");
    CHECK(prism_macos_host_hit_test_logical(host, 170.0, 120.0) == base_view,
          "m01 hidden slot 1 penetrates to base_view");
    CHECK_EQ_I32(prism_macos_host_dispatch_event(host, &ev_vis1), PRISM_OK, "m01 show slot 1");
    CHECK(![clip1 isHidden], "m01 slot 1 visible again");

    /* Close Layer 2 overlay -> overlay backing clears to (0,0,0,0) and composited pixel returns to blue. */
    CHECK_EQ_I32(prism_macos_host_dispatch_event(host, &ev_toggle_ov), PRISM_OK, "m01 close overlay");
    CHECK_EQ_I32(prism_macos_host_read_overlay_pixels(host, ov_px, pbytes), PRISM_OK,
                 "m01 read cleared overlay pixels");
    sample_pixel(ov_px, pw, ph, 70, 120, px_left);
    CHECK(px_left[0] == 0 && px_left[1] == 0 && px_left[2] == 0 && px_left[3] == 0,
          "m01 closed overlay backing cleared to (0,0,0,0)");
    CHECK_EQ_I32(prism_macos_host_capture_composited_sandwich_pixels(host, comp, pbytes),
                 PRISM_OK, "m01 capture re-closed sandwich");
    sample_pixel(comp, pw, ph, 70, 120, px_left);
    CHECK(color_near(px_left, 0, 0, 211, 22), "m01 re-closed sandwich (70,120) back to Layer 1 blue");

    free(comp);
    free(ov_px);

    CHECK_EQ_I32(prism_macos_host_detach_external_view(host, 1), PRISM_OK, "m01 detach ext1");
    CHECK_EQ_I32(prism_macos_host_detach_external_view(host, 2), PRISM_OK, "m01 detach ext2");

    prism_session_diagnostics_t diag;
    prism_macos_host_stats_t fstats;
    size_t leaked = prism_macos_host_destroy(host, &diag, &fstats);
    CHECK_EQ_I32((int32_t)leaked, 0, "m01 destroy zero text pool leaks");
    CHECK_EQ_I32(diag.is_strictly_clean, 1, "m01 strictly clean");
    CHECK_EQ_I32(fstats.reentrancy_errors, 0, "m01 zero reentrancy errors on exit");
    CHECK_EQ_I32(fstats.ct_live_count, 0, "m01 ct_live==0");
    CHECK_EQ_I32(fstats.image_live_count, 0, "m01 image_live==0");
  }
  CHECK_EQ_I32(prism_macos_host_global_slot_clip_view_live_count(), 0,
               "m01 global slot clip views == 0 after autoreleasepool drain");
  printf("  [ok] m01_macos_sandwich_pixels_hittest_passthrough_and_clip_containers [%s] (overlap=red, uncovered=blue, base=green, clips=OK, clip_live=0)\n",
         label);
}

static void test_m01_macos_focus_kvo_descendant_pullback_and_no_oscillation(void) {
  g_tests_run += 1;
  @autoreleasepool {
    prism_macos_host_config_t cfg = prism_macos_host_default_config(PRISM_APP_KIND_COUNTER);
    cfg.use_sandwich_probe = 1;
    cfg.enable_split_overlay_plane = 1;
    cfg.enable_native_slots = 1;
    cfg.logical_width = 480.0;
    cfg.logical_height = 360.0;
    cfg.scale_factor = 1.0;

    prism_macos_host_t *host = prism_macos_host_create(&cfg);
    CHECK(host != NULL, "m01 focus host create");
    CHECK_EQ_I32(prism_macos_host_render_frame(host), PRISM_OK, "m01 focus frame 0");

    NSWindow *win = prism_macos_host_get_nswindow(host);
    NSView *base_view = prism_macos_host_get_nsview(host);
    PrismTestClickCountView *ext =
        [[PrismTestClickCountView alloc] initWithFrame:NSMakeRect(0, 0, 200, 100)];
    PrismTestDescendantResponderView *desc =
        [[PrismTestDescendantResponderView alloc] initWithFrame:NSMakeRect(10, 10, 80, 40)];
    [ext addSubview:desc];
    CHECK_EQ_I32(prism_macos_host_attach_external_view(host, 1, ext), PRISM_OK, "m01 focus attach ext");

    /* Start active IME marked text in internal editor before focusing descendant external NSView. */
    uint16_t marked_u16[5] = {'n', 'i', 'h', 'a', 'o'};
    CHECK_EQ_I32(prism_macos_host_ime_set_marked_text(host, marked_u16, 5, 5, 0, -1, 0),
                 PRISM_OK, "m01 set marked text");
    prism_interaction_state_t istate;
    CHECK_EQ_I32(prism_macos_host_query_interaction_state(host, &istate), PRISM_OK, "m01 query before desc focus");
    CHECK_EQ_I32(istate.has_focused_editor, 1, "m01 editor focused before desc");
    CHECK_EQ_I32(istate.has_marked_text, 1, "m01 editor has marked text before desc");

    /* Focus descendant subview inside Layer 1 external view -> KVO detects slot 1 & cancels IME! */
    CHECK([win makeFirstResponder:desc], "m01 makeFirstResponder descendant");
    CHECK_EQ_I32(prism_macos_host_query_interaction_state(host, &istate), PRISM_OK, "m01 query after desc focus");
    CHECK_EQ_I32(istate.has_focused_editor, 0, "m01 descendant focus blurred internal editor");
    CHECK_EQ_I32(istate.has_marked_text, 0, "m01 descendant focus cancelled uncommitted marked text");
    prism_macos_host_stats_t st1 = prism_macos_host_get_stats(host);
    CHECK_EQ_I32(st1.active_external_slot_id, 1, "m01 desc focus active_external_slot_id==1");
    CHECK_EQ_I32(st1.external_focus_enter_count, 1, "m01 desc focus enter==1");

    /* Path 2: MoonBit programmatically focuses internal editor (cmd 971) -> auto pullback, zero KVO ping-pong! */
    prism_host_event_t ev_focus_ed = prism_event_menu_command(971, PRISM_MENU_COMMAND_SOURCE_MENU);
    CHECK_EQ_I32(prism_macos_host_dispatch_event(host, &ev_focus_ed), PRISM_OK, "m01 cmd FocusEditor");
    CHECK([win firstResponder] == base_view, "m01 MoonBit FocusEditor auto-pulled firstResponder to baseView");
    prism_macos_host_stats_t st2 = prism_macos_host_get_stats(host);
    CHECK_EQ_I32(st2.active_external_slot_id, 0, "m01 pullback cleared active_external_slot_id");
    CHECK_EQ_I32(st2.focus_pullback_count, 1, "m01 pullback count == 1");
    CHECK_EQ_I32(st2.external_focus_enter_count, 1, "m01 no KVO enter oscillation after pullback");
    CHECK_EQ_I32(prism_macos_host_query_interaction_state(host, &istate), PRISM_OK, "m01 query after pullback");
    CHECK_EQ_I32(istate.has_focused_editor, 1, "m01 editor stays focused after pullback");

    /* Path 3: Focus ext again, then explicit prism_macos_host_focus_base_view -> zero oscillation. */
    CHECK([win makeFirstResponder:ext], "m01 makeFirstResponder ext");
    prism_macos_host_stats_t st3 = prism_macos_host_get_stats(host);
    CHECK_EQ_I32(st3.active_external_slot_id, 1, "m01 ext focus active_external_slot_id==1");
    CHECK_EQ_I32(st3.external_focus_enter_count, 2, "m01 ext focus enter==2");

    CHECK_EQ_I32(prism_macos_host_focus_base_view(host), PRISM_OK, "m01 explicit focus_base_view");
    CHECK([win firstResponder] == base_view, "m01 explicit focus_base_view restored baseView");
    prism_macos_host_stats_t st4 = prism_macos_host_get_stats(host);
    CHECK_EQ_I32(st4.active_external_slot_id, 0, "m01 explicit pullback cleared active slot");
    CHECK_EQ_I32(st4.focus_pullback_count, 2, "m01 explicit pullback count == 2");
    CHECK_EQ_I32(st4.external_focus_enter_count, 2, "m01 zero oscillation on explicit pullback");

    /* Detaching focused external view also pulls focus safely back to baseView. */
    CHECK([win makeFirstResponder:ext], "m01 makeFirstResponder ext before detach");
    CHECK_EQ_I32(prism_macos_host_detach_external_view(host, 1), PRISM_OK, "m01 detach focused ext");
    CHECK([win firstResponder] == base_view, "m01 detach pulled firstResponder back to baseView");

    prism_session_diagnostics_t diag;
    prism_macos_host_stats_t fstats;
    CHECK_EQ_I32((int32_t)prism_macos_host_destroy(host, &diag, &fstats), 0, "m01 focus destroy");
    CHECK_EQ_I32(diag.is_strictly_clean, 1, "m01 focus strictly clean");
    CHECK_EQ_I32(fstats.reentrancy_errors, 0, "m01 focus zero reentrancy");
  }
  CHECK_EQ_I32(prism_macos_host_global_slot_clip_view_live_count(), 0,
               "m01 focus clip views == 0");
  printf("  [ok] m01_macos_focus_kvo_descendant_pullback_and_no_oscillation (desc=OK, ime_cancel=OK, pullbacks=3, osc=0)\n");
}

static void test_m01_macos_dual_plane_defer_reject_resize_dpi_surface_loss_and_teardown(void) {
  g_tests_run += 1;
  @autoreleasepool {
    /* Start in default single-plane mode (enable_split_overlay_plane == 0) then upgrade mid-session. */
    prism_macos_host_config_t cfg = prism_macos_host_default_config(PRISM_APP_KIND_COUNTER);
    cfg.use_sandwich_probe = 1;
    cfg.logical_width = 480.0;
    cfg.logical_height = 360.0;
    cfg.scale_factor = 1.0;

    prism_macos_host_t *host = prism_macos_host_create(&cfg);
    CHECK(host != NULL, "m01 lifecycle host create");
    CHECK_EQ_I32(prism_macos_host_render_frame(host), PRISM_OK, "m01 single-plane frame 0");
    prism_macos_host_stats_t st0 = prism_macos_host_get_stats(host);
    CHECK_EQ_I32(st0.split_overlay_plane_enabled, 0, "m01 default split_overlay_plane == 0");
    CHECK_EQ_I32(st0.overlay_commit_calls, 0, "m01 single-plane 0 overlay commits");

    /* Dynamically enable dual-plane via ensure_slot_view (verifies D-02 §1 auto-sandwich activation). */
    NSView *clip1 = prism_macos_host_ensure_slot_view(host, 1);
    CHECK(clip1 != nil, "m01 ensure_slot_view(1) returned clip view");
    prism_macos_host_stats_t st_en = prism_macos_host_get_stats(host);
    CHECK_EQ_I32(st_en.split_overlay_plane_enabled, 1, "m01 ensure_slot_view enabled split overlay");
    CHECK_EQ_I32(st_en.native_slots_enabled, 1, "m01 ensure_slot_view enabled native slots");

    /* Open red overlay and render frame. */
    prism_host_event_t ev_toggle_ov = prism_event_menu_command(970, PRISM_MENU_COMMAND_SOURCE_MENU);
    CHECK_EQ_I32(prism_macos_host_dispatch_event(host, &ev_toggle_ov), PRISM_OK, "m01 open overlay");

    /* 1. defer_frame_commit + reject_pending_frame lockstep on both planes. */
    prism_macos_host_set_defer_commit(host, 1);
    CHECK_EQ_I32(prism_macos_host_dispatch_event(host, &ev_toggle_ov), PRISM_OK, "m01 deferred close overlay");
    prism_macos_host_stats_t st_def = prism_macos_host_get_stats(host);
    CHECK_EQ_I32(st_def.has_staged_commit, 1, "m01 deferred base staged");
    CHECK_EQ_I32(st_def.has_staged_overlay_commit, 1, "m01 deferred overlay staged");

    CHECK_EQ_I32(prism_macos_host_reject_pending_frame(host), PRISM_OK, "m01 reject dual-plane pending");
    prism_macos_host_stats_t st_rej = prism_macos_host_get_stats(host);
    CHECK_EQ_I32(st_rej.has_staged_commit, 0, "m01 rejected base cleared");
    CHECK_EQ_I32(st_rej.has_staged_overlay_commit, 0, "m01 rejected overlay cleared");
    CHECK(st_rej.overlay_rejected_frames >= 1, "m01 overlay_rejected_frames incremented");

    /* Overlay pixel is still red before resync; resync now clears it. */
    int32_t pw = 0, ph = 0;
    prism_macos_host_get_physical_size(host, &pw, &ph);
    size_t pbytes = (size_t)pw * (size_t)ph * 4U;
    uint8_t *ov_px = (uint8_t *)malloc(pbytes);
    CHECK(ov_px != NULL, "m01 alloc ov_px");
    CHECK_EQ_I32(prism_macos_host_read_overlay_pixels(host, ov_px, pbytes), PRISM_OK, "m01 read pre-resync");
    uint8_t px[4];
    sample_pixel(ov_px, pw, ph, 70, 120, px);
    CHECK(color_near(px, 209, 0, 5, 6), "m01 rejected overlay preserved prior red pixels");

    prism_macos_host_set_defer_commit(host, 0);
    CHECK_EQ_I32(prism_macos_host_render_frame(host), PRISM_OK, "m01 resync frame after reject");
    CHECK_EQ_I32(prism_macos_host_read_overlay_pixels(host, ov_px, pbytes), PRISM_OK, "m01 read post-resync");
    sample_pixel(ov_px, pw, ph, 70, 120, px);
    CHECK(px[3] == 0, "m01 resync cleared overlay after reject");
    free(ov_px);

    /* 2. async_gpu_flight_mode with overlay text ('Ov'). */
    prism_macos_host_set_async_gpu_flight(host, 1);
    CHECK_EQ_I32(prism_macos_host_dispatch_event(host, &ev_toggle_ov), PRISM_OK, "m01 reopen overlay async gpu");
    prism_macos_host_stats_t st_gpu = prism_macos_host_get_stats(host);
    CHECK(st_gpu.active_gpu_flights > 0, "m01 async_gpu_flight tracked active flights");
    CHECK_EQ_I32(prism_macos_host_finish_gpu_flights(host), PRISM_OK, "m01 finish gpu flights");
    prism_macos_host_set_async_gpu_flight(host, 0);

    /* 3. Live resize + Retina 2x DPI hot-switch updates BOTH base & overlay backings. */
    CHECK_EQ_I32(prism_macos_host_live_resize_to(host, 500.0, 380.0), PRISM_OK, "m01 live resize dual-plane");
    CHECK_EQ_I32(prism_macos_host_trigger_backing_scale_change(host, 2.0), PRISM_OK, "m01 2x DPI dual-plane");
    prism_macos_host_get_physical_size(host, &pw, &ph);
    CHECK_EQ_I32(pw, 1000, "m01 2x phys width == 1000");
    CHECK_EQ_I32(ph, 760, "m01 2x phys height == 760");
    size_t pbytes2 = (size_t)pw * (size_t)ph * 4U;
    uint8_t *ov_px2 = (uint8_t *)malloc(pbytes2);
    CHECK(ov_px2 != NULL, "m01 alloc 2x ov_px");
    CHECK_EQ_I32(prism_macos_host_read_overlay_pixels(host, ov_px2, pbytes2), PRISM_OK, "m01 read 2x overlay");
    sample_pixel(ov_px2, pw, ph, 140, 240, px);
    CHECK(color_near(px, 209, 0, 5, 6), "m01 2x overlay backing red at (140,240)");

    /* 4. Surface loss + recovery rebuilds BOTH backings and restores red overlay. */
    CHECK_EQ_I32(prism_macos_host_inject_surface_loss(host), PRISM_OK, "m01 inject surface loss");
    CHECK_EQ_I32(prism_macos_host_render_frame(host), PRISM_ERR_MACOS_SURFACE_LOST,
                 "m01 render during surface loss fails cleanly");
    CHECK_EQ_I32(prism_macos_host_recover_surface(host), PRISM_OK, "m01 recover dual-plane surface");
    CHECK_EQ_I32(prism_macos_host_read_overlay_pixels(host, ov_px2, pbytes2), PRISM_OK,
                 "m01 read recovered 2x overlay");
    sample_pixel(ov_px2, pw, ph, 140, 240, px);
    CHECK(color_near(px, 209, 0, 5, 6), "m01 recovered 2x overlay backing red at (140,240)");
    free(ov_px2);

    /* 5. Dynamic slot churn (50 mount/unmount cycles) keeps clip views bounded with zero leaks. */
    prism_host_event_t ev_stress = prism_event_menu_command(977, PRISM_MENU_COMMAND_SOURCE_MENU);
    for (int i = 0; i < 50; i++) {
      CHECK_EQ_I32(prism_macos_host_dispatch_event(host, &ev_stress), PRISM_OK, "m01 mount dyn slot");
      prism_macos_host_stats_t st_m = prism_macos_host_get_stats(host);
      CHECK(st_m.slot_clip_views_live <= 3, "m01 dyn slot clip views bounded <= 3");
      CHECK_EQ_I32(prism_macos_host_dispatch_event(host, &ev_stress), PRISM_OK, "m01 unmount dyn slot");
    }
    prism_macos_host_stats_t st_after_churn = prism_macos_host_get_stats(host);
    CHECK_EQ_I32(st_after_churn.slot_clip_views_live, 2, "m01 clip views back to 2 after churn");

    prism_session_diagnostics_t diag;
    prism_macos_host_stats_t fstats;
    size_t leaked = prism_macos_host_destroy(host, &diag, &fstats);
    CHECK_EQ_I32((int32_t)leaked, 0, "m01 lifecycle destroy zero leaks");
    CHECK_EQ_I32(diag.is_strictly_clean, 1, "m01 lifecycle strictly clean");
    CHECK_EQ_I32(fstats.pool_violation_count, 0, "m01 zero text pool violations");
    CHECK_EQ_I32(fstats.reentrancy_errors, 0, "m01 zero reentrancy errors");
    CHECK_EQ_I32(fstats.ct_live_count, 0, "m01 ct_live==0");
  }
  CHECK_EQ_I32(prism_macos_host_global_slot_clip_view_live_count(), 0,
               "m01 lifecycle global slot clip views == 0");
  printf("  [ok] m01_macos_dual_plane_defer_reject_resize_dpi_surface_loss_and_teardown (defer/reject/async_gpu/2x/surface_loss/churn50=OK, clip_live=0)\n");
}

static void test_m01_def01_macos_split_overlay_toggle_resize_dpi_and_stale_clear(
    prism_macos_backend_t backend,
    const char *label) {
  g_tests_run += 1;
  @autoreleasepool {
    prism_macos_host_config_t cfg = prism_macos_host_default_config(PRISM_APP_KIND_COUNTER);
    cfg.use_sandwich_probe = 1;
    cfg.enable_split_overlay_plane = 1;
    cfg.enable_native_slots = 1;
    cfg.logical_width = 480.0;
    cfg.logical_height = 360.0;
    cfg.scale_factor = 1.0;
    cfg.requested_backend = backend;

    prism_macos_host_t *host = prism_macos_host_create(&cfg);
    CHECK(host != NULL, "def01 host create");
    CHECK_EQ_I32(prism_macos_host_render_frame(host), PRISM_OK, "def01 frame 0");

    /* Open Layer 2 red overlay (menu cmd 970) and verify initial 1x red pixels. */
    prism_host_event_t ev_toggle_ov = prism_event_menu_command(970, PRISM_MENU_COMMAND_SOURCE_MENU);
    CHECK_EQ_I32(prism_macos_host_dispatch_event(host, &ev_toggle_ov), PRISM_OK, "def01 open overlay");

    int32_t pw = 0, ph = 0;
    prism_macos_host_get_physical_size(host, &pw, &ph);
    CHECK_EQ_I32(pw, 480, "def01 init pw == 480");
    CHECK_EQ_I32(ph, 360, "def01 init ph == 360");
    size_t bytes1 = (size_t)pw * (size_t)ph * 4U;
    uint8_t *ov1 = (uint8_t *)malloc(bytes1);
    CHECK(ov1 != NULL, "def01 alloc ov1");
    CHECK_EQ_I32(prism_macos_host_read_overlay_pixels(host, ov1, bytes1), PRISM_OK,
                 "def01 read init overlay");
    uint8_t px[4];
    sample_pixel(ov1, pw, ph, 70, 120, px);
    CHECK(color_near(px, 209, 0, 5, 6), "def01 init overlay red at (70,120)");
    free(ov1);

    /* Path A: disable split overlay -> live resize (600x420) + 2x DPI -> re-enable split overlay. */
    CHECK_EQ_I32(prism_macos_host_set_split_overlay_plane(host, 0), PRISM_OK,
                 "def01 disable split overlay");
    uint8_t dummy_px[16];
    CHECK_EQ_I32(prism_macos_host_read_overlay_pixels(host, dummy_px, sizeof(dummy_px)),
                 PRISM_ERR_INVALID_ARG,
                 "def01 read_overlay_pixels rejected while split_overlay_plane == 0");

    CHECK_EQ_I32(prism_macos_host_live_resize_to(host, 600.0, 420.0), PRISM_OK,
                 "def01 live resize while split disabled");
    CHECK_EQ_I32(prism_macos_host_trigger_backing_scale_change(host, 2.0), PRISM_OK,
                 "def01 2x DPI while split disabled");

    prism_macos_host_get_physical_size(host, &pw, &ph);
    CHECK_EQ_I32(pw, 1200, "def01 2x pw == 1200");
    CHECK_EQ_I32(ph, 840, "def01 2x ph == 840");

    CHECK_EQ_I32(prism_macos_host_set_split_overlay_plane(host, 1), PRISM_OK,
                 "def01 re-enable split overlay after resize+2x");
    CHECK_EQ_I32(prism_macos_host_render_frame(host), PRISM_OK,
                 "def01 render after re-enable 1200x840");

    size_t bytes2 = (size_t)pw * (size_t)ph * 4U;
    uint8_t *ov2 = (uint8_t *)malloc(bytes2);
    CHECK(ov2 != NULL, "def01 alloc ov2");
    memset(ov2, 0xAB, bytes2);
    CHECK_EQ_I32(prism_macos_host_read_overlay_pixels(host, ov2, bytes2), PRISM_OK,
                 "def01 read 1200x840 overlay pixels");
    sample_pixel(ov2, pw, ph, 140, 240, px);
    CHECK(color_near(px, 209, 0, 5, 6),
          "def01 re-enabled 1200x840 overlay backing red at (140,240)");
    sample_pixel(ov2, pw, ph, 340, 240, px);
    CHECK(px[0] == 0 && px[1] == 0 && px[2] == 0 && px[3] == 0,
          "def01 re-enabled 1200x840 transparent at (340,240)");
    free(ov2);

    /* Path B: disable split overlay -> close overlay -> PRISM_EVENT_TAG_RESIZE -> re-enable: ZERO stale pixels. */
    CHECK_EQ_I32(prism_macos_host_set_split_overlay_plane(host, 0), PRISM_OK,
                 "def01 disable before resize+close");
    CHECK_EQ_I32(prism_macos_host_dispatch_event(host, &ev_toggle_ov), PRISM_OK,
                 "def01 close overlay while disabled");
    prism_host_event_t ev_res = prism_event_resize(520.0, 380.0, 1.0);
    CHECK_EQ_I32(prism_macos_host_dispatch_event(host, &ev_res), PRISM_OK,
                 "def01 PRISM_EVENT_TAG_RESIZE 520x380@1x while disabled");
    prism_macos_host_get_physical_size(host, &pw, &ph);
    CHECK_EQ_I32(pw, 520, "def01 resized pw == 520");
    CHECK_EQ_I32(ph, 380, "def01 resized ph == 380");

    CHECK_EQ_I32(prism_macos_host_set_split_overlay_plane(host, 1), PRISM_OK,
                 "def01 re-enable after PRISM_EVENT_TAG_RESIZE");
    CHECK_EQ_I32(prism_macos_host_render_frame(host), PRISM_OK,
                 "def01 render closed overlay after re-enable");
    size_t bytes3 = (size_t)pw * (size_t)ph * 4U;
    uint8_t *ov3 = (uint8_t *)malloc(bytes3);
    CHECK(ov3 != NULL, "def01 alloc ov3");
    memset(ov3, 0xCD, bytes3);
    CHECK_EQ_I32(prism_macos_host_read_overlay_pixels(host, ov3, bytes3), PRISM_OK,
                 "def01 read 520x380 closed overlay");
    sample_pixel(ov3, pw, ph, 70, 120, px);
    CHECK(px[0] == 0 && px[1] == 0 && px[2] == 0 && px[3] == 0,
          "def01 zero stale red pixels after disable+close+resize+re-enable");

    /* Path C: open overlay -> disable -> surface_loss -> re-enable -> recover_surface. */
    CHECK_EQ_I32(prism_macos_host_dispatch_event(host, &ev_toggle_ov), PRISM_OK,
                 "def01 reopen overlay before surface loss");
    CHECK_EQ_I32(prism_macos_host_set_split_overlay_plane(host, 0), PRISM_OK,
                 "def01 disable before surface loss");
    CHECK_EQ_I32(prism_macos_host_inject_surface_loss(host), PRISM_OK,
                 "def01 inject surface loss while disabled");
    CHECK_EQ_I32(prism_macos_host_set_split_overlay_plane(host, 1), PRISM_OK,
                 "def01 re-enable while surface lost");
    CHECK_EQ_I32(prism_macos_host_read_overlay_pixels(host, ov3, bytes3), PRISM_ERR_INVALID_ARG,
                 "def01 read_overlay_pixels rejected while surface lost");
    CHECK_EQ_I32(prism_macos_host_render_frame(host), PRISM_ERR_MACOS_SURFACE_LOST,
                 "def01 render fails cleanly while surface lost");
    CHECK_EQ_I32(prism_macos_host_recover_surface(host), PRISM_OK,
                 "def01 recover_surface rebuilds base+overlay");
    CHECK_EQ_I32(prism_macos_host_read_overlay_pixels(host, ov3, bytes3), PRISM_OK,
                 "def01 read recovered 520x380 overlay");
    sample_pixel(ov3, pw, ph, 70, 120, px);
    CHECK(color_near(px, 209, 0, 5, 6), "def01 recovered overlay red at (70,120)");
    sample_pixel(ov3, pw, ph, 170, 120, px);
    CHECK(px[0] == 0 && px[1] == 0 && px[2] == 0 && px[3] == 0,
          "def01 recovered overlay transparent at (170,120)");
    free(ov3);

    prism_session_diagnostics_t diag;
    prism_macos_host_stats_t fstats;
    size_t leaked = prism_macos_host_destroy(host, &diag, &fstats);
    CHECK_EQ_I32((int32_t)leaked, 0, "def01 destroy zero leaks");
    CHECK_EQ_I32(diag.is_strictly_clean, 1, "def01 strictly clean");
    CHECK_EQ_I32(fstats.pool_violation_count, 0, "def01 zero pool violations");
    CHECK_EQ_I32(fstats.reentrancy_errors, 0, "def01 zero reentrancy errors");
    CHECK_EQ_I32(fstats.ct_live_count, 0, "def01 ct_live==0");
  }
  CHECK_EQ_I32(prism_macos_host_global_slot_clip_view_live_count(), 0,
               "def01 global slot clip views == 0");
  printf("  [ok] m01_def01_macos_split_overlay_toggle_resize_dpi_and_stale_clear [%s] (1->0->resize/2x/loss->1=OK, stale=0, clip_live=0)\n",
         label);
}

static void test_m01_def02_macos_overlay_only_failure_atomic_scene_held_and_async_gpu_resync(void) {
  g_tests_run += 1;
  @autoreleasepool {
    prism_macos_host_config_t cfg = prism_macos_host_default_config(PRISM_APP_KIND_COUNTER);
    cfg.use_sandwich_probe = 1;
    cfg.enable_split_overlay_plane = 1;
    cfg.enable_native_slots = 1;
    cfg.logical_width = 480.0;
    cfg.logical_height = 360.0;
    cfg.scale_factor = 1.0;

    prism_macos_host_t *host = prism_macos_host_create(&cfg);
    CHECK(host != NULL, "def02 host create");
    CHECK_EQ_I32(prism_macos_host_render_frame(host), PRISM_OK, "def02 frame 0");
    CHECK(prism_macos_host_find_drawn_text_id_ascii(host, "Base=0 Ov=0 Cl=0") > 0,
          "def02 initial base text confirmed");

    /* Open red overlay so both Layer 0 ("Base=0 Ov=0 Cl=0") and Layer 2 ("Ov") are live. */
    prism_host_event_t ev_toggle_ov = prism_event_menu_command(970, PRISM_MENU_COMMAND_SOURCE_MENU);
    CHECK_EQ_I32(prism_macos_host_dispatch_event(host, &ev_toggle_ov), PRISM_OK, "def02 open overlay");
    CHECK(prism_macos_host_find_drawn_text_id_ascii(host, "Ov") > 0,
          "def02 initial overlay text confirmed");

    /* Subcase 1: async_gpu_flight_mode == 1, base has scene_retired, ONLY overlay raster fails. */
    prism_macos_host_set_async_gpu_flight(host, 1);
    CHECK_EQ_I32(prism_macos_host_set_fail_next_overlay_raster_for_test(host, 1), PRISM_OK,
                 "def02 arm overlay-only failure (async)");
    int32_t fail_rc = prism_macos_host_send_window_mouse_down(
        host, 70.0, 120.0, PRISM_MOUSE_BUTTON_LEFT, 1, 0);
    CHECK_EQ_I32(fail_rc, PRISM_ERR_MACOS_SURFACE_LOST,
                 "def02 async overlay-only failure returns SURFACE_LOST");

    prism_macos_host_stats_t st_fail = prism_macos_host_get_stats(host);
    CHECK_EQ_I32(st_fail.has_staged_commit, 0, "def02 async base staged cleared on overlay fail");
    CHECK_EQ_I32(st_fail.has_staged_overlay_commit, 0, "def02 async overlay staged cleared");
    CHECK_EQ_I32(st_fail.active_gpu_flights, 0,
                 "def02 async zero leaked base gpu_flights on overlay fail");
    CHECK(st_fail.overlay_rejected_frames >= 1, "def02 async overlay_rejected_frames >= 1");
    CHECK_EQ_I32(st_fail.pool_violation_count, 0, "def02 async zero pool violations on fail");

    /* Resync frame re-emits scene_retired: MUST succeed with ZERO PRISM_ERR_POOL_VIOLATION! */
    CHECK_EQ_I32(prism_macos_host_render_frame(host), PRISM_OK,
                 "def02 async resync frame succeeds");
    prism_macos_host_stats_t st_resync = prism_macos_host_get_stats(host);
    CHECK_EQ_I32(st_resync.pool_violation_count, 0,
                 "def02 async zero pool violations after resync");
    CHECK(st_resync.active_gpu_flights > 0, "def02 async resync queued gpu flights");
    CHECK(prism_macos_host_find_drawn_text_id_ascii(host, "Base=0 Ov=1 Cl=0") > 0,
          "def02 async resync committed Base=0 Ov=1 Cl=0");
    CHECK_EQ_I32(prism_macos_host_finish_gpu_flights(host), PRISM_OK,
                 "def02 async finish gpu flights");
    CHECK_EQ_I32(prism_macos_host_send_window_mouse_up(
        host, 70.0, 120.0, PRISM_MOUSE_BUTTON_LEFT, 1, 0), PRISM_OK, "def02 async mouse up");
    CHECK_EQ_I32(prism_macos_host_finish_gpu_flights(host), PRISM_OK,
                 "def02 async finish mouse-up gpu flights");

    /* Subcase 2: async_gpu_flight_mode == 0 (sync), base has scene_retired, ONLY overlay fails. */
    prism_macos_host_set_async_gpu_flight(host, 0);
    CHECK_EQ_I32(prism_macos_host_set_fail_next_overlay_raster_for_test(host, 1), PRISM_OK,
                 "def02 arm overlay-only failure (sync)");
    fail_rc = prism_macos_host_send_window_mouse_down(
        host, 70.0, 120.0, PRISM_MOUSE_BUTTON_LEFT, 1, 0);
    CHECK_EQ_I32(fail_rc, PRISM_ERR_MACOS_SURFACE_LOST,
                 "def02 sync overlay-only failure returns SURFACE_LOST");
    prism_macos_host_stats_t st_sync_fail = prism_macos_host_get_stats(host);
    CHECK_EQ_I32(st_sync_fail.has_staged_commit, 0, "def02 sync base staged cleared");
    CHECK_EQ_I32(st_sync_fail.has_staged_overlay_commit, 0, "def02 sync overlay staged cleared");
    CHECK_EQ_I32(st_sync_fail.pool_violation_count, 0, "def02 sync zero pool violations on fail");

    CHECK_EQ_I32(prism_macos_host_render_frame(host), PRISM_OK,
                 "def02 sync resync frame succeeds");
    prism_macos_host_stats_t st_sync_resync = prism_macos_host_get_stats(host);
    CHECK_EQ_I32(st_sync_resync.pool_violation_count, 0,
                 "def02 sync zero pool violations after resync");
    CHECK(prism_macos_host_find_drawn_text_id_ascii(host, "Base=0 Ov=2 Cl=0") > 0,
          "def02 sync resync committed Base=0 Ov=2 Cl=0");
    CHECK_EQ_I32(prism_macos_host_send_window_mouse_up(
        host, 70.0, 120.0, PRISM_MOUSE_BUTTON_LEFT, 1, 0), PRISM_OK, "def02 sync mouse up");

    /* Verify overlay pixels intact after both resyncs. */
    int32_t pw = 0, ph = 0;
    prism_macos_host_get_physical_size(host, &pw, &ph);
    size_t pbytes = (size_t)pw * (size_t)ph * 4U;
    uint8_t *ov_px = (uint8_t *)malloc(pbytes);
    CHECK(ov_px != NULL, "def02 alloc ov_px");
    CHECK_EQ_I32(prism_macos_host_read_overlay_pixels(host, ov_px, pbytes), PRISM_OK,
                 "def02 read overlay pixels after resync");
    uint8_t px[4];
    sample_pixel(ov_px, pw, ph, 70, 120, px);
    CHECK(color_near(px, 209, 0, 5, 6), "def02 overlay red at (70,120) after resync");
    free(ov_px);

    prism_session_diagnostics_t diag;
    prism_macos_host_stats_t fstats;
    size_t leaked = prism_macos_host_destroy(host, &diag, &fstats);
    CHECK_EQ_I32((int32_t)leaked, 0, "def02 destroy zero text pool leaks");
    CHECK_EQ_I32(diag.is_strictly_clean, 1, "def02 strictly clean");
    CHECK_EQ_I32(fstats.pool_violation_count, 0, "def02 final zero pool violations");
    CHECK_EQ_I32(fstats.reentrancy_errors, 0, "def02 final zero reentrancy errors");
    CHECK_EQ_I32(fstats.ct_live_count, 0, "def02 ct_live==0");
  }
  CHECK_EQ_I32(prism_macos_host_global_slot_clip_view_live_count(), 0,
               "def02 global slot clip views == 0");
  printf("  [ok] m01_def02_macos_overlay_only_failure_atomic_scene_held_and_async_gpu_resync (async/sync overlay-fail->resync->destroy: violations=0, leaked=0)\n");
}

static void test_m01_def03_macos_deferred_split_overlay_toggle_lockstep_and_resync(
    int32_t async_gpu,
    const char *label) {
  g_tests_run += 1;
  @autoreleasepool {
    prism_macos_host_config_t cfg = prism_macos_host_default_config(PRISM_APP_KIND_COUNTER);
    cfg.use_sandwich_probe = 1;
    cfg.enable_split_overlay_plane = 1;
    cfg.enable_native_slots = 1;
    cfg.logical_width = 480.0;
    cfg.logical_height = 360.0;
    cfg.scale_factor = 1.0;

    prism_macos_host_t *host = prism_macos_host_create(&cfg);
    CHECK(host != NULL, "def03 host create");
    prism_macos_host_set_async_gpu_flight(host, async_gpu);
    CHECK_EQ_I32(prism_macos_host_render_frame(host), PRISM_OK, "def03 frame 0");
    CHECK(prism_macos_host_find_drawn_text_id_ascii(host, "Base=0 Ov=0 Cl=0") > 0,
          "def03 initial base text confirmed");

    /* Open red overlay so both Layer 0 ("Base=0 Ov=0 Cl=0") and Layer 2 ("Ov") are active. */
    prism_host_event_t ev_toggle_ov = prism_event_menu_command(970, PRISM_MENU_COMMAND_SOURCE_MENU);
    CHECK_EQ_I32(prism_macos_host_dispatch_event(host, &ev_toggle_ov), PRISM_OK,
                 "def03 open overlay");

    /*
     * Combo A (exact DEF-03): defer_frame_commit == 1, dual-plane staged candidate with
     * scene_retired (has_staged_commit == 1 && has_staged_overlay_commit == 1) ->
     * set_split_overlay_plane(0) -> commit_pending_frame -> next render_frame.
     */
    prism_macos_host_set_defer_commit(host, 1);
    CHECK_EQ_I32(prism_macos_host_send_window_mouse_down(
                     host, 70.0, 120.0, PRISM_MOUSE_BUTTON_LEFT, 1, 0),
                 PRISM_OK, "def03 combo A deferred overlay click");
    prism_macos_host_stats_t st_a0 = prism_macos_host_get_stats(host);
    CHECK_EQ_I32(st_a0.has_staged_commit, 1, "def03 combo A base staged");
    CHECK_EQ_I32(st_a0.has_staged_overlay_commit, 1, "def03 combo A overlay staged");

    CHECK_EQ_I32(prism_macos_host_set_split_overlay_plane(host, 0), PRISM_OK,
                 "def03 combo A disable split overlay while dual-plane staged");
    prism_macos_host_stats_t st_a1 = prism_macos_host_get_stats(host);
    CHECK_EQ_I32(st_a1.has_staged_commit, 0,
                 "def03 combo A paired-rejected base staged commit");
    CHECK_EQ_I32(st_a1.has_staged_overlay_commit, 0,
                 "def03 combo A paired-rejected overlay staged commit");
    CHECK_EQ_I32(prism_macos_host_commit_pending_frame(host), PRISM_ERR_NO_PENDING_COMMIT,
                 "def03 combo A commit_pending_frame returns NO_PENDING_COMMIT");

    prism_macos_host_set_defer_commit(host, 0);
    CHECK_EQ_I32(prism_macos_host_render_frame(host), PRISM_OK,
                 "def03 combo A resync render_frame succeeds with 0 pool violations");
    prism_macos_host_stats_t st_a2 = prism_macos_host_get_stats(host);
    CHECK_EQ_I32(st_a2.pool_violation_count, 0, "def03 combo A pool_violation_count == 0");
    CHECK(prism_macos_host_find_drawn_text_id_ascii(host, "Base=0 Ov=1 Cl=0") > 0,
          "def03 combo A resync committed Base=0 Ov=1 Cl=0");
    CHECK_EQ_I32(prism_macos_host_send_window_mouse_up(
                     host, 70.0, 120.0, PRISM_MOUSE_BUTTON_LEFT, 1, 0),
                 PRISM_OK, "def03 combo A mouse up");

    /*
     * Combo B: single-plane deferred candidate (has_staged_commit == 1 &&
     * has_staged_overlay_commit == 0, with scene_retired) -> set_split_overlay_plane(0).
     */
    prism_macos_host_set_defer_commit(host, 1);
    CHECK_EQ_I32(prism_macos_host_send_window_mouse_down(
                     host, 70.0, 120.0, PRISM_MOUSE_BUTTON_LEFT, 1, 0),
                 PRISM_OK, "def03 combo B deferred single-plane click");
    prism_macos_host_stats_t st_b0 = prism_macos_host_get_stats(host);
    CHECK_EQ_I32(st_b0.has_staged_commit, 1, "def03 combo B base staged");
    CHECK_EQ_I32(st_b0.has_staged_overlay_commit, 0, "def03 combo B overlay not staged");

    CHECK_EQ_I32(prism_macos_host_set_split_overlay_plane(host, 0), PRISM_OK,
                 "def03 combo B idempotent disable split overlay");
    prism_macos_host_stats_t st_b1 = prism_macos_host_get_stats(host);
    CHECK_EQ_I32(st_b1.has_staged_commit, 0, "def03 combo B base staged cleared");
    CHECK_EQ_I32(prism_macos_host_commit_pending_frame(host), PRISM_ERR_NO_PENDING_COMMIT,
                 "def03 combo B commit_pending_frame returns NO_PENDING_COMMIT");

    prism_macos_host_set_defer_commit(host, 0);
    CHECK_EQ_I32(prism_macos_host_render_frame(host), PRISM_OK,
                 "def03 combo B resync render_frame succeeds");
    CHECK_EQ_I32(prism_macos_host_get_stats(host).pool_violation_count, 0,
                 "def03 combo B pool_violation_count == 0");
    CHECK(prism_macos_host_find_drawn_text_id_ascii(host, "Base=0 Ov=2 Cl=0") > 0,
          "def03 combo B resync committed Base=0 Ov=2 Cl=0");
    CHECK_EQ_I32(prism_macos_host_send_window_mouse_up(
                     host, 70.0, 120.0, PRISM_MOUSE_BUTTON_LEFT, 1, 0),
                 PRISM_OK, "def03 combo B mouse up");

    /*
     * Combo C: single-plane deferred candidate (has_staged_commit == 1 &&
     * has_staged_overlay_commit == 0, with scene_retired) -> set_split_overlay_plane(1).
     */
    prism_macos_host_set_defer_commit(host, 1);
    CHECK_EQ_I32(prism_macos_host_send_window_mouse_down(
                     host, 70.0, 120.0, PRISM_MOUSE_BUTTON_LEFT, 1, 0),
                 PRISM_OK, "def03 combo C deferred single-plane click");
    prism_macos_host_stats_t st_c0 = prism_macos_host_get_stats(host);
    CHECK_EQ_I32(st_c0.has_staged_commit, 1, "def03 combo C base staged");
    CHECK_EQ_I32(st_c0.has_staged_overlay_commit, 0, "def03 combo C overlay not staged");

    CHECK_EQ_I32(prism_macos_host_set_split_overlay_plane(host, 1), PRISM_OK,
                 "def03 combo C enable split overlay while single-plane staged");
    prism_macos_host_stats_t st_c1 = prism_macos_host_get_stats(host);
    CHECK_EQ_I32(st_c1.has_staged_commit, 0, "def03 combo C base staged cleared");
    CHECK_EQ_I32(st_c1.has_staged_overlay_commit, 0, "def03 combo C overlay staged cleared");
    CHECK_EQ_I32(prism_macos_host_commit_pending_frame(host), PRISM_ERR_NO_PENDING_COMMIT,
                 "def03 combo C commit_pending_frame returns NO_PENDING_COMMIT");

    prism_macos_host_set_defer_commit(host, 0);
    CHECK_EQ_I32(prism_macos_host_render_frame(host), PRISM_OK,
                 "def03 combo C resync dual-plane render_frame succeeds");
    CHECK_EQ_I32(prism_macos_host_get_stats(host).pool_violation_count, 0,
                 "def03 combo C pool_violation_count == 0");
    CHECK(prism_macos_host_find_drawn_text_id_ascii(host, "Base=0 Ov=3 Cl=0") > 0,
          "def03 combo C resync committed Base=0 Ov=3 Cl=0");

    int32_t pw = 0, ph = 0;
    prism_macos_host_get_physical_size(host, &pw, &ph);
    size_t pbytes = (size_t)pw * (size_t)ph * 4U;
    uint8_t *ov_px = (uint8_t *)malloc(pbytes);
    CHECK(ov_px != NULL, "def03 alloc ov_px");
    CHECK_EQ_I32(prism_macos_host_read_overlay_pixels(host, ov_px, pbytes), PRISM_OK,
                 "def03 combo C read overlay pixels");
    uint8_t px[4];
    sample_pixel(ov_px, pw, ph, 70, 120, px);
    CHECK(color_near(px, 209, 0, 5, 6), "def03 combo C overlay red at (70,120)");
    CHECK_EQ_I32(prism_macos_host_send_window_mouse_up(
                     host, 70.0, 120.0, PRISM_MOUSE_BUTTON_LEFT, 1, 0),
                 PRISM_OK, "def03 combo C mouse up");

    /*
     * Combo D: single-plane deferred candidate -> implicit enable via ensure_slot_view(host, 1).
     */
    CHECK_EQ_I32(prism_macos_host_set_split_overlay_plane(host, 0), PRISM_OK,
                 "def03 combo D switch to single-plane");
    CHECK_EQ_I32(prism_macos_host_render_frame(host), PRISM_OK,
                 "def03 combo D render single-plane baseline");

    prism_macos_host_set_defer_commit(host, 1);
    CHECK_EQ_I32(prism_macos_host_send_window_mouse_down(
                     host, 70.0, 120.0, PRISM_MOUSE_BUTTON_LEFT, 1, 0),
                 PRISM_OK, "def03 combo D deferred click");
    CHECK_EQ_I32(prism_macos_host_get_stats(host).has_staged_commit, 1,
                 "def03 combo D base staged");
    NSView *clip1 = prism_macos_host_ensure_slot_view(host, 1);
    CHECK(clip1 != nil, "def03 combo D ensure_slot_view(1) succeeded");
    prism_macos_host_stats_t st_d1 = prism_macos_host_get_stats(host);
    CHECK_EQ_I32(st_d1.split_overlay_plane_enabled, 1,
                 "def03 combo D ensure_slot_view enabled split overlay");
    CHECK_EQ_I32(st_d1.has_staged_commit, 0,
                 "def03 combo D ensure_slot_view paired-rejected base staged commit");
    CHECK_EQ_I32(prism_macos_host_commit_pending_frame(host), PRISM_ERR_NO_PENDING_COMMIT,
                 "def03 combo D commit_pending_frame returns NO_PENDING_COMMIT");

    prism_macos_host_set_defer_commit(host, 0);
    CHECK_EQ_I32(prism_macos_host_render_frame(host), PRISM_OK,
                 "def03 combo D resync render_frame succeeds");
    CHECK_EQ_I32(prism_macos_host_get_stats(host).pool_violation_count, 0,
                 "def03 combo D pool_violation_count == 0");
    CHECK(prism_macos_host_find_drawn_text_id_ascii(host, "Base=0 Ov=4 Cl=0") > 0,
          "def03 combo D resync committed Base=0 Ov=4 Cl=0");
    CHECK_EQ_I32(prism_macos_host_read_overlay_pixels(host, ov_px, pbytes), PRISM_OK,
                 "def03 combo D read overlay pixels");
    sample_pixel(ov_px, pw, ph, 70, 120, px);
    CHECK(color_near(px, 209, 0, 5, 6), "def03 combo D overlay red at (70,120)");
    CHECK_EQ_I32(prism_macos_host_send_window_mouse_up(
                     host, 70.0, 120.0, PRISM_MOUSE_BUTTON_LEFT, 1, 0),
                 PRISM_OK, "def03 combo D mouse up");

    /*
     * Combo E: dual-plane deferred candidate (1 -> 1 idempotent set_split_overlay_plane(1)).
     */
    prism_macos_host_set_defer_commit(host, 1);
    CHECK_EQ_I32(prism_macos_host_send_window_mouse_down(
                     host, 70.0, 120.0, PRISM_MOUSE_BUTTON_LEFT, 1, 0),
                 PRISM_OK, "def03 combo E deferred dual-plane click");
    prism_macos_host_stats_t st_e0 = prism_macos_host_get_stats(host);
    CHECK_EQ_I32(st_e0.has_staged_commit, 1, "def03 combo E base staged");
    CHECK_EQ_I32(st_e0.has_staged_overlay_commit, 1, "def03 combo E overlay staged");
    CHECK_EQ_I32(prism_macos_host_set_split_overlay_plane(host, 1), PRISM_OK,
                 "def03 combo E idempotent enable split overlay");
    prism_macos_host_stats_t st_e1 = prism_macos_host_get_stats(host);
    CHECK_EQ_I32(st_e1.has_staged_commit, 0, "def03 combo E base staged cleared");
    CHECK_EQ_I32(st_e1.has_staged_overlay_commit, 0, "def03 combo E overlay staged cleared");
    CHECK_EQ_I32(prism_macos_host_commit_pending_frame(host), PRISM_ERR_NO_PENDING_COMMIT,
                 "def03 combo E commit_pending_frame returns NO_PENDING_COMMIT");
    prism_macos_host_set_defer_commit(host, 0);
    CHECK_EQ_I32(prism_macos_host_render_frame(host), PRISM_OK,
                 "def03 combo E resync render_frame succeeds");
    CHECK_EQ_I32(prism_macos_host_get_stats(host).pool_violation_count, 0,
                 "def03 combo E pool_violation_count == 0");
    CHECK(prism_macos_host_find_drawn_text_id_ascii(host, "Base=0 Ov=5 Cl=0") > 0,
          "def03 combo E resync committed Base=0 Ov=5 Cl=0");
    CHECK_EQ_I32(prism_macos_host_read_overlay_pixels(host, ov_px, pbytes), PRISM_OK,
                 "def03 combo E read overlay pixels");
    sample_pixel(ov_px, pw, ph, 70, 120, px);
    CHECK(color_near(px, 209, 0, 5, 6), "def03 combo E overlay red at (70,120)");
    free(ov_px);
    CHECK_EQ_I32(prism_macos_host_send_window_mouse_up(
                     host, 70.0, 120.0, PRISM_MOUSE_BUTTON_LEFT, 1, 0),
                 PRISM_OK, "def03 combo E mouse up");

    if (async_gpu) {
      CHECK_EQ_I32(prism_macos_host_finish_gpu_flights(host), PRISM_OK,
                   "def03 finish all async gpu flights");
      CHECK_EQ_I32(prism_macos_host_get_stats(host).active_gpu_flights, 0,
                   "def03 active_gpu_flights == 0");
    }

    prism_session_diagnostics_t diag;
    prism_macos_host_stats_t fstats;
    size_t leaked = prism_macos_host_destroy(host, &diag, &fstats);
    CHECK_EQ_I32((int32_t)leaked, 0, "def03 destroy zero text pool leaks");
    CHECK_EQ_I32(diag.is_strictly_clean, 1, "def03 strictly clean");
    CHECK_EQ_I32(fstats.pool_violation_count, 0, "def03 final zero pool violations");
    CHECK_EQ_I32(fstats.reentrancy_errors, 0, "def03 final zero reentrancy errors");
    CHECK_EQ_I32(fstats.ct_live_count, 0, "def03 ct_live==0");
    CHECK_EQ_I32(fstats.image_live_count, 0, "def03 image_live==0");
  }
  CHECK_EQ_I32(prism_macos_host_global_slot_clip_view_live_count(), 0,
               "def03 global slot clip views == 0");
  printf("  [ok] m01_def03_macos_deferred_split_overlay_toggle_lockstep_and_resync [%s] (1->0/0->0/0->1/ensure_slot_view: violations=0, leaked=0)\n",
         label);
}

/* ---- Q-02 M-02.1: Non-activating child NSPanel, IME preservation, outside-click & deferred lifecycle ---- */

typedef struct m02_dismiss_obs_rec {
  int32_t count;
  int32_t ids[16];
} m02_dismiss_obs_rec_t;

static void m02_test_dismiss_observer(
    void *user_data,
    prism_macos_host_t *host,
    int32_t popup_id) {
  (void)host;
  m02_dismiss_obs_rec_t *r = (m02_dismiss_obs_rec_t *)user_data;
  if (r->count < 16) {
    r->ids[r->count] = popup_id;
  }
  r->count += 1;
}

typedef struct m02_delegate_rec {
  int32_t open_calls;
  int32_t open_app_kind;
  double open_w;
  double open_h;
  uint32_t open_flags;
  char open_title[128];
  int32_t open_is_alive_rc;
  int32_t close_calls;
  int32_t close_force;
  int32_t close_is_alive_rc;
  int32_t close_window_on_callback;
} m02_delegate_rec_t;

static int32_t m02_delegate_on_open_window(
    void *user_data,
    prism_macos_host_t *parent_host,
    int32_t app_kind,
    double width,
    double height,
    const char *title_utf8,
    uint32_t flags) {
  m02_delegate_rec_t *r = (m02_delegate_rec_t *)user_data;
  r->open_calls += 1;
  r->open_app_kind = app_kind;
  r->open_w = width;
  r->open_h = height;
  r->open_flags = flags;
  if (title_utf8 != NULL) {
    snprintf(r->open_title, sizeof(r->open_title), "%s", title_utf8);
  }
  r->open_is_alive_rc =
      prism_bridge_window_is_alive(prism_macos_host_get_window_handle(parent_host));
  return PRISM_OK;
}

static int32_t m02_delegate_on_close_window(
    void *user_data,
    prism_macos_host_t *host,
    int32_t force) {
  m02_delegate_rec_t *r = (m02_delegate_rec_t *)user_data;
  r->close_calls += 1;
  r->close_force = force;
  r->close_is_alive_rc =
      prism_bridge_window_is_alive(prism_macos_host_get_window_handle(host));
  if (r->close_window_on_callback) {
    (void)prism_macos_host_close_window(host, NULL);
  }
  return PRISM_OK;
}

static void test_m02_macos_child_nspanel_coords_ime_preservation_and_headless_guarantee(void) {
  g_tests_run += 1;
  @autoreleasepool {
    prism_macos_host_config_t cfg = prism_macos_host_default_config(PRISM_APP_KIND_COUNTER);
    cfg.use_sandwich_probe = 1;
    cfg.enable_split_overlay_plane = 1;
    cfg.enable_native_slots = 1;
    cfg.logical_width = 480.0;
    cfg.logical_height = 360.0;
    cfg.scale_factor = 1.0;

    prism_macos_host_t *host = prism_macos_host_create(&cfg);
    CHECK(host != NULL, "m02_1 create host");
    CHECK_EQ_I32(prism_macos_host_set_window_origin(host, 200.0, 300.0), PRISM_OK, "m02_1 set origin");
    CHECK_EQ_I32(prism_macos_host_render_frame(host), PRISM_OK, "m02_1 render frame 0");

    NSWindow *parent_win = prism_macos_host_get_nswindow(host);
    NSView *base_view = prism_macos_host_get_nsview(host);
    CHECK(parent_win != nil && base_view != nil, "m02_1 parent window and base view live");
    [parent_win makeFirstResponder:base_view];
    CHECK([parent_win firstResponder] == base_view, "m02_1 baseView is initial firstResponder");

    /* Start CJK IME markedText composition in parent editor ("你好"). */
    const uint16_t cjk_marked[2] = { 0x4F60, 0x597D };
    CHECK_EQ_I32(prism_macos_host_ime_set_marked_text(host, cjk_marked, 2, 2, 0, -1, 0), PRISM_OK,
                 "m02_1 set CJK markedText");
    CHECK_EQ_I32(prism_macos_host_ime_has_marked_text(host), 1, "m02_1 hasMarkedText == 1 before popup");
    int32_t mloc = -1, mlen = -1;
    CHECK_EQ_I32(prism_macos_host_ime_marked_range(host, &mloc, &mlen), 1, "m02_1 markedRange before");
    CHECK_EQ_I32(mlen, 2, "m02_1 markedRange length == 2");

    /* Open child popup 1 via MenuCommand 979 (x=20, y=300, w=200, h=120 => extends 60pt below 360pt parent!). */
    NSApplicationActivationPolicy policy_before = [NSApp activationPolicy];
    prism_host_event_t ev_open1 = prism_event_menu_command(979, PRISM_MENU_COMMAND_SOURCE_MENU);
    CHECK_EQ_I32(prism_macos_host_dispatch_event(host, &ev_open1), PRISM_OK, "m02_1 dispatch OpenChildPopup(1)");

    CHECK_EQ_I32(prism_macos_host_child_popup_is_visible(host, 1), 1, "m02_1 popup 1 visible");
    NSPanel *panel = prism_macos_host_get_child_popup_panel(host, 1);
    NSView *pcontent = prism_macos_host_get_child_popup_content_view(host, 1);
    CHECK(panel != nil && pcontent != nil, "m02_1 panel and contentView created");
    CHECK(([panel styleMask] & (NSWindowStyleMaskTitled | NSWindowStyleMaskClosable |
                                NSWindowStyleMaskMiniaturizable | NSWindowStyleMaskResizable)) == 0,
          "m02_1 panel borderless (no title/chrome bits)");
    CHECK(([panel styleMask] & NSWindowStyleMaskNonactivatingPanel) != 0, "m02_1 panel nonactivating");
    CHECK([panel becomesKeyOnlyIfNeeded] == YES, "m02_1 becomesKeyOnlyIfNeeded == YES");
    CHECK([panel isOpaque] == NO, "m02_1 panel opaque == NO");
    CHECK([[panel backgroundColor] isEqual:[NSColor clearColor]], "m02_1 panel clearColor bg");
    CHECK([panel hasShadow] == YES, "m02_1 panel hasShadow == YES");
    CHECK([panel isReleasedWhenClosed] == NO, "m02_1 panel releasedWhenClosed == NO");
    CHECK([panel canBecomeKeyWindow] == NO, "m02_1 panel cannot steal keyWindow");
    CHECK([panel isKeyWindow] == NO, "m02_1 panel is not keyWindow");
    CHECK([pcontent isFlipped] == YES, "m02_1 contentView isFlipped == YES");
    CHECK([pcontent isOpaque] == NO, "m02_1 contentView isOpaque == NO");
    CHECK([[parent_win childWindows] containsObject:panel], "m02_1 panel attached as child window");

    /* HEADLESS zero-onscreen & zero-activation guarantee. */
    CHECK([parent_win isVisible] == NO, "m02_1 headless parent stays offscreen");
    CHECK([panel isVisible] == NO, "m02_1 headless panel stays offscreen");
    CHECK([NSApp activationPolicy] == policy_before,
          "m02_1 headless popup did not mutate app activation policy");

    /* Mount an arbitrary content subview inside child popup transparent contentView. */
    PrismTestClickCountView *popup_inner =
        [[PrismTestClickCountView alloc] initWithFrame:NSMakeRect(0.0, 0.0, 200.0, 120.0)];
    [pcontent addSubview:popup_inner];
    CHECK([popup_inner superview] == pcontent, "m02_1 custom view mounted in child popup contentView");

    /* Exact screen coordinate conversion & extending below parent window bottom edge. */
    prism_rect_t parent_screen, popup_screen;
    CHECK_EQ_I32(prism_macos_host_get_window_content_screen_rect(host, &parent_screen), PRISM_OK,
                 "m02_1 parent content screen rect");
    CHECK_EQ_I32(prism_macos_host_get_child_popup_screen_rect(host, 1, &popup_screen), PRISM_OK,
                 "m02_1 popup 1 screen rect");
    CHECK(fabs(popup_screen.x - (parent_screen.x + 20.0)) < 1e-3, "m02_1 popup x == parent.x + 20");
    CHECK(fabs(popup_screen.y - (parent_screen.y - 60.0)) < 1e-3, "m02_1 popup y == parent.y - 60 (below bottom)");
    CHECK(popup_screen.y < parent_screen.y, "m02_1 popup extends below parent bottom edge");
    CHECK(fabs(popup_screen.width - 200.0) < 1e-3 && fabs(popup_screen.height - 120.0) < 1e-3,
          "m02_1 popup size 200x120");

    /* Parent editor firstResponder & CJK IME markedText MUST be completely preserved! */
    CHECK([parent_win firstResponder] == base_view, "m02_1 firstResponder still baseView after popup open");
    CHECK_EQ_I32(prism_macos_host_ime_has_marked_text(host), 1, "m02_1 IME markedText preserved after popup open");
    int32_t mloc2 = -1, mlen2 = -1;
    CHECK_EQ_I32(prism_macos_host_ime_marked_range(host, &mloc2, &mlen2), 1, "m02_1 markedRange after open");
    CHECK_EQ_I32(mloc2, mloc, "m02_1 markedRange location unchanged");
    CHECK_EQ_I32(mlen2, 2, "m02_1 markedRange length still 2");

    /* Update child popup 1 frame (MenuCommand 983: x=40, y=320, w=220, h=130, visible=true) while IME active. */
    prism_host_event_t ev_upd1 = prism_event_menu_command(983, PRISM_MENU_COMMAND_SOURCE_MENU);
    CHECK_EQ_I32(prism_macos_host_dispatch_event(host, &ev_upd1), PRISM_OK, "m02_1 dispatch UpdateChildPopup1");
    CHECK_EQ_I32(prism_macos_host_get_child_popup_screen_rect(host, 1, &popup_screen), PRISM_OK,
                 "m02_1 updated popup 1 screen rect");
    CHECK(fabs(popup_screen.x - (parent_screen.x + 40.0)) < 1e-3, "m02_1 updated x == parent.x + 40");
    CHECK(fabs(popup_screen.y - (parent_screen.y - 90.0)) < 1e-3, "m02_1 updated y == parent.y - 90");
    CHECK(fabs(popup_screen.width - 220.0) < 1e-3 && fabs(popup_screen.height - 130.0) < 1e-3,
          "m02_1 updated size 220x130");
    CHECK_EQ_I32(prism_macos_host_ime_has_marked_text(host), 1, "m02_1 IME markedText preserved after update");
    CHECK([parent_win firstResponder] == base_view, "m02_1 firstResponder preserved after update");

    /* Commit CJK IME composition while popup is open. */
    const uint16_t cjk_commit[4] = { 0x4F60, 0x597D, 0x4E16, 0x754C };
    CHECK_EQ_I32(prism_macos_host_ime_insert_text(host, cjk_commit, 4, -1, 0), PRISM_OK,
                 "m02_1 commit CJK IME while popup open");
    CHECK_EQ_I32(prism_macos_host_ime_has_marked_text(host), 0, "m02_1 IME committed cleanly");
    CHECK_EQ_I32(prism_macos_host_child_popup_is_visible(host, 1), 1, "m02_1 popup still visible after IME commit");

    /* Hide via 980, re-show via 983, repeat open via 979: panel reused with child_popups_live == 1. */
    prism_host_event_t ev_close1 = prism_event_menu_command(980, PRISM_MENU_COMMAND_SOURCE_MENU);
    CHECK_EQ_I32(prism_macos_host_dispatch_event(host, &ev_close1), PRISM_OK, "m02_1 hide popup 1");
    CHECK_EQ_I32(prism_macos_host_child_popup_is_visible(host, 1), 0, "m02_1 popup 1 hidden");
    CHECK(![[parent_win childWindows] containsObject:panel], "m02_1 hidden panel detached from childWindows");
    prism_macos_host_stats_t st_hidden = prism_macos_host_get_stats(host);
    CHECK_EQ_I32(st_hidden.child_popups_visible, 0, "m02_1 visible == 0 when hidden");
    CHECK_EQ_I32(st_hidden.child_popup_outside_monitor_active, 0, "m02_1 monitor removed when 0 visible");

    CHECK_EQ_I32(prism_macos_host_dispatch_event(host, &ev_open1), PRISM_OK, "m02_1 repeat open popup 1");
    CHECK_EQ_I32(prism_macos_host_child_popup_is_visible(host, 1), 1, "m02_1 popup 1 re-opened");
    CHECK(prism_macos_host_get_child_popup_panel(host, 1) == panel, "m02_1 panel reused without leak");
    prism_macos_host_stats_t st_reopen = prism_macos_host_get_stats(host);
    CHECK_EQ_I32(st_reopen.child_popups_live, 1, "m02_1 child_popups_live == 1 after repeat open");
    CHECK_EQ_I32(st_reopen.child_popup_outside_monitor_active, 1, "m02_1 monitor active when reopened");

    panel = nil;
    pcontent = nil;
    popup_inner = nil;
    prism_session_diagnostics_t diag;
    prism_macos_host_stats_t fstats;
    size_t leaked = prism_macos_host_destroy(host, &diag, &fstats);
    CHECK_EQ_I32((int32_t)leaked, 0, "m02_1 zero text pool leaks");
    CHECK_EQ_I32(diag.is_strictly_clean, 1, "m02_1 strictly clean");
    CHECK_EQ_I32(fstats.reentrancy_errors, 0, "m02_1 zero reentrancy errors");
    CHECK_EQ_I32(fstats.child_popups_live, 0, "m02_1 child_popups_live == 0");
    CHECK_EQ_I32(fstats.child_popups_visible, 0, "m02_1 child_popups_visible == 0");
    CHECK_EQ_I32(fstats.child_popup_outside_monitor_active, 0, "m02_1 monitor inactive at teardown");
    CHECK_EQ_I32(fstats.ct_live_count, 0, "m02_1 ct_live == 0");
  }
  CHECK_EQ_I32(prism_macos_host_global_child_popup_live_count(), 0, "m02_1 global child_popups == 0");
  CHECK_EQ_I32(prism_macos_host_global_slot_clip_view_live_count(), 0, "m02_1 global clip views == 0");
  printf("  [ok] m02_macos_child_nspanel_coords_ime_preservation_and_headless_guarantee (below_bottom=1, ime_preserved=1, headless_vis=0, popups_live=0)\n");
}

static void test_m02_macos_child_nspanel_outside_click_anchor_layer1_and_outside_parent(void) {
  g_tests_run += 1;
  @autoreleasepool {
    prism_macos_host_config_t cfg = prism_macos_host_default_config(PRISM_APP_KIND_COUNTER);
    cfg.use_sandwich_probe = 1;
    cfg.enable_split_overlay_plane = 1;
    cfg.enable_native_slots = 1;
    cfg.logical_width = 480.0;
    cfg.logical_height = 360.0;
    cfg.scale_factor = 1.0;

    prism_macos_host_t *host = prism_macos_host_create(&cfg);
    CHECK(host != NULL, "m02_2 create host");
    CHECK_EQ_I32(prism_macos_host_set_window_origin(host, 240.0, 320.0), PRISM_OK, "m02_2 set origin");
    CHECK_EQ_I32(prism_macos_host_render_frame(host), PRISM_OK, "m02_2 render frame 0");
    int32_t pop0_id = prism_macos_host_find_drawn_text_id_ascii(host, "PopD=0 Last=0");
    CHECK(pop0_id > 0, "m02_2 initial PopD=0 Last=0");
    int32_t base0_id = prism_macos_host_find_drawn_text_id_ascii(host, "Base=0 Ov=0 Cl=0");
    CHECK(base0_id > 0, "m02_2 initial Base=0 Ov=0 Cl=0");

    /* Attach Layer 1 external click-counting NSView to slot 1 (20, 70, 200, 100). */
    PrismTestClickCountView *ext_view = [[PrismTestClickCountView alloc] initWithFrame:NSZeroRect];
    CHECK_EQ_I32(prism_macos_host_attach_external_view(host, 1, ext_view), PRISM_OK,
                 "m02_2 attach Layer 1 external view");

    m02_dismiss_obs_rec_t obs;
    memset(&obs, 0, sizeof(obs));
    prism_macos_host_set_child_popup_dismiss_observer(host, m02_test_dismiss_observer, &obs);

    /* Register anchor rect covering editor/address bar (12, 12, 240, 36) BEFORE opening popup 1. */
    CHECK_EQ_I32(prism_macos_host_set_child_popup_anchor_rect(host, 1, 12.0, 12.0, 240.0, 36.0),
                 PRISM_OK, "m02_2 set anchor rect for popup 1");
    CHECK_EQ_I32(prism_macos_host_set_child_popup_anchor_rect(host, 0, 0.0, 0.0, 10.0, 10.0),
                 PRISM_ERR_INVALID_ARG, "m02_2 reject popup_id=0 anchor");

    prism_host_event_t ev_open1 = prism_event_menu_command(979, PRISM_MENU_COMMAND_SOURCE_MENU);
    prism_host_event_t ev_open2 = prism_event_menu_command(982, PRISM_MENU_COMMAND_SOURCE_MENU);
    CHECK_EQ_I32(prism_macos_host_dispatch_event(host, &ev_open1), PRISM_OK, "m02_2 open popup 1");
    CHECK_EQ_I32(prism_macos_host_child_popup_is_visible(host, 1), 1, "m02_2 popup 1 visible");

    prism_rect_t parent_screen, popup1_screen;
    CHECK_EQ_I32(prism_macos_host_get_window_content_screen_rect(host, &parent_screen), PRISM_OK,
                 "m02_2 parent screen rect");
    CHECK_EQ_I32(prism_macos_host_get_child_popup_screen_rect(host, 1, &popup1_screen), PRISM_OK,
                 "m02_2 popup 1 screen rect");

    /* 1. Click INSIDE child NSPanel -> exempt (NOT dismissed). */
    CHECK_EQ_I32(prism_macos_host_send_screen_mouse_down(
                     host, popup1_screen.x + 50.0, popup1_screen.y + 40.0,
                     PRISM_MOUSE_BUTTON_LEFT, 1, 0),
                 PRISM_OK, "m02_2 click inside popup 1");
    CHECK_EQ_I32(prism_macos_host_child_popup_is_visible(host, 1), 1, "m02_2 inside popup click exempt");
    CHECK_EQ_I32(obs.count, 0, "m02_2 observer count == 0 after inside-popup click");

    /* 2. Click INSIDE registered anchor rect (logical 60, 24) -> exempt (NOT dismissed). */
    CHECK_EQ_I32(prism_macos_host_send_window_mouse_down(host, 60.0, 24.0, PRISM_MOUSE_BUTTON_LEFT, 1, 0),
                 PRISM_OK, "m02_2 click inside anchor rect");
    CHECK_EQ_I32(prism_macos_host_child_popup_is_visible(host, 1), 1, "m02_2 anchor rect click exempt");
    CHECK_EQ_I32(obs.count, 0, "m02_2 observer count == 0 after anchor click");

    /* 3. Click on Layer 1 external NSView (logical 150, 120) -> dismisses popup 1 via ChildPopupDismissRequested(1)
     *    WITHOUT faking PointerDown to Layer 0, while Layer 1 external NSView still receives its real click! */
    CHECK_EQ_I32(prism_macos_host_send_window_mouse_down(host, 150.0, 120.0, PRISM_MOUSE_BUTTON_LEFT, 1, 0),
                 PRISM_OK, "m02_2 click on Layer 1 external view");
    CHECK_EQ_I32(prism_macos_host_child_popup_is_visible(host, 1), 0, "m02_2 Layer 1 click dismissed popup 1");
    CHECK_EQ_I32(obs.count, 1, "m02_2 observer fired once on Layer 1 click");
    CHECK_EQ_I32(obs.ids[0], 1, "m02_2 observer popup_id == 1");
    CHECK_EQ_I32(ext_view.mouseDownCount, 1, "m02_2 Layer 1 external NSView received its real click");
    /* Clicking ext_view also focused it (triggering ExternalFocusChanged frame), so verify PopD=0 was retired
     * and Base=0 Ov=0 Cl=0 stayed intact (zero fake PointerDown to Layer 0). */
    prism_text_holder_counts_t ph;
    CHECK(prism_macos_host_get_text_holders(host, pop0_id, &ph) == 0,
          "m02_2 PopD=0 Last=0 retired (updated to PopD=1 Last=1)");
    prism_text_holder_counts_t bh;
    CHECK(prism_macos_host_get_text_holders(host, base0_id, &bh) == 1 && bh.scene_held == 1,
          "m02_2 Base=0 Ov=0 Cl=0 still live (zero fake PointerDown to Layer 0)");
    /* Second Layer 1 click while ext_view already focused (no KVO focus change): PopD=2 Last=1 is in last_drawn. */
    CHECK_EQ_I32(prism_macos_host_dispatch_event(host, &ev_open1), PRISM_OK, "m02_2 reopen popup 1 for 2nd Layer 1 click");
    CHECK_EQ_I32(prism_macos_host_send_window_mouse_down(host, 150.0, 120.0, PRISM_MOUSE_BUTTON_LEFT, 1, 0),
                 PRISM_OK, "m02_2 2nd click on Layer 1 external view");
    CHECK_EQ_I32(prism_macos_host_child_popup_is_visible(host, 1), 0, "m02_2 2nd Layer 1 click dismissed popup 1");
    CHECK_EQ_I32(ext_view.mouseDownCount, 2, "m02_2 Layer 1 external NSView click count == 2");
    CHECK(prism_macos_host_find_drawn_text_id_ascii(host, "PopD=2 Last=1") > 0, "m02_2 MoonBit rendered PopD=2 Last=1");

    /* 4. Re-open popup 1, CLEAR anchor rect (w<=0), click former anchor (60, 24) -> NOW dismissed! */
    CHECK_EQ_I32(prism_macos_host_dispatch_event(host, &ev_open1), PRISM_OK, "m02_2 reopen popup 1");
    CHECK_EQ_I32(prism_macos_host_set_child_popup_anchor_rect(host, 1, 0.0, 0.0, 0.0, 0.0), PRISM_OK,
                 "m02_2 clear anchor rect");
    CHECK_EQ_I32(prism_macos_host_send_window_mouse_down(host, 60.0, 24.0, PRISM_MOUSE_BUTTON_LEFT, 1, 0),
                 PRISM_OK, "m02_2 click former anchor after clear");
    CHECK_EQ_I32(prism_macos_host_child_popup_is_visible(host, 1), 0, "m02_2 cleared anchor click dismissed popup 1");
    CHECK_EQ_I32(obs.count, 3, "m02_2 observer count == 3 after cleared-anchor click");

    /* 5. Multi-popup (1 & 2) + click OUTSIDE parent window -> BOTH dismissed in ascending order (1, 2),
     *    ZERO PointerDown sent to Layer 0! */
    CHECK_EQ_I32(prism_macos_host_dispatch_event(host, &ev_open1), PRISM_OK, "m02_2 open popup 1 (multi)");
    CHECK_EQ_I32(prism_macos_host_dispatch_event(host, &ev_open2), PRISM_OK, "m02_2 open popup 2 (multi)");
    CHECK_EQ_I32(prism_macos_host_child_popup_is_visible(host, 1), 1, "m02_2 multi popup 1 visible");
    CHECK_EQ_I32(prism_macos_host_child_popup_is_visible(host, 2), 1, "m02_2 multi popup 2 visible");
    CHECK_EQ_I32(prism_macos_host_send_screen_mouse_down(
                     host, parent_screen.x - 100.0, parent_screen.y - 100.0,
                     PRISM_MOUSE_BUTTON_LEFT, 1, 0),
                 PRISM_OK, "m02_2 click outside parent window");
    CHECK_EQ_I32(prism_macos_host_child_popup_is_visible(host, 1), 0, "m02_2 outside-parent dismissed popup 1");
    CHECK_EQ_I32(prism_macos_host_child_popup_is_visible(host, 2), 0, "m02_2 outside-parent dismissed popup 2");
    CHECK_EQ_I32(obs.count, 5, "m02_2 observer fired for both popups");
    CHECK_EQ_I32(obs.ids[3], 1, "m02_2 multi dismiss order[0] == 1");
    CHECK_EQ_I32(obs.ids[4], 2, "m02_2 multi dismiss order[1] == 2");
    CHECK(prism_macos_host_find_drawn_text_id_ascii(host, "PopD=5 Last=2") > 0, "m02_2 PopD=5 Last=2");
    CHECK(prism_macos_host_get_text_holders(host, base0_id, &bh) == 1 && bh.scene_held == 1,
          "m02_2 outside-parent click sent zero PointerDown to Layer 0");
    prism_macos_host_stats_t st_after_multi = prism_macos_host_get_stats(host);
    CHECK_EQ_I32(st_after_multi.child_popup_outside_monitor_active, 0,
                 "m02_2 monitor removed when all popups dismissed");

    /* 6. Selective anchor exemption with 2 popups + right-click outside dismiss. */
    CHECK_EQ_I32(prism_macos_host_set_child_popup_anchor_rect(host, 1, 12.0, 12.0, 240.0, 36.0), PRISM_OK,
                 "m02_2 set anchor only for popup 1");
    CHECK_EQ_I32(prism_macos_host_dispatch_event(host, &ev_open1), PRISM_OK, "m02_2 reopen popup 1 selective");
    CHECK_EQ_I32(prism_macos_host_dispatch_event(host, &ev_open2), PRISM_OK, "m02_2 reopen popup 2 selective");
    CHECK_EQ_I32(prism_macos_host_send_window_mouse_down(host, 60.0, 24.0, PRISM_MOUSE_BUTTON_LEFT, 1, 0),
                 PRISM_OK, "m02_2 click inside popup 1 anchor only");
    CHECK_EQ_I32(prism_macos_host_child_popup_is_visible(host, 1), 1, "m02_2 popup 1 kept via its anchor");
    CHECK_EQ_I32(prism_macos_host_child_popup_is_visible(host, 2), 0, "m02_2 popup 2 dismissed (no anchor)");
    CHECK_EQ_I32(prism_macos_host_send_screen_mouse_down(
                     host, parent_screen.x - 50.0, parent_screen.y + 10.0,
                     PRISM_MOUSE_BUTTON_RIGHT, 1, 0),
                 PRISM_OK, "m02_2 right-click outside parent window");
    CHECK_EQ_I32(prism_macos_host_child_popup_is_visible(host, 1), 0, "m02_2 right-click outside dismissed popup 1");

    prism_session_diagnostics_t diag;
    prism_macos_host_stats_t fstats;
    size_t leaked = prism_macos_host_destroy(host, &diag, &fstats);
    CHECK_EQ_I32((int32_t)leaked, 0, "m02_2 zero text pool leaks");
    CHECK_EQ_I32(diag.is_strictly_clean, 1, "m02_2 strictly clean");
    CHECK_EQ_I32(fstats.reentrancy_errors, 0, "m02_2 zero reentrancy errors");
    CHECK_EQ_I32(fstats.child_popups_live, 0, "m02_2 child_popups_live == 0");
    CHECK_EQ_I32(fstats.child_popups_global_live, 0, "m02_2 child_popups_global_live == 0");
    CHECK_EQ_I32(fstats.ct_live_count, 0, "m02_2 ct_live == 0");
  }
  CHECK_EQ_I32(prism_macos_host_global_child_popup_live_count(), 0, "m02_2 global child_popups == 0");
  CHECK_EQ_I32(prism_macos_host_global_slot_clip_view_live_count(), 0, "m02_2 global clip views == 0");
  printf("  [ok] m02_macos_child_nspanel_outside_click_anchor_layer1_and_outside_parent (anchor=exempt, clear=dismiss, layer1=dismiss+ext_click, outside_parent=dismiss_both, base_clicks=0)\n");
}

static void test_m02_macos_child_nspanel_parent_move_resize_2x_dpi_and_destroy_sync(void) {
  g_tests_run += 1;
  @autoreleasepool {
    prism_macos_host_config_t cfg = prism_macos_host_default_config(PRISM_APP_KIND_COUNTER);
    cfg.use_sandwich_probe = 1;
    cfg.enable_split_overlay_plane = 1;
    cfg.enable_native_slots = 1;
    cfg.logical_width = 480.0;
    cfg.logical_height = 360.0;
    cfg.scale_factor = 1.0;

    prism_macos_host_t *host = prism_macos_host_create(&cfg);
    CHECK(host != NULL, "m02_3 create host");
    CHECK_EQ_I32(prism_macos_host_set_window_origin(host, 200.0, 300.0), PRISM_OK, "m02_3 initial origin");
    CHECK_EQ_I32(prism_macos_host_render_frame(host), PRISM_OK, "m02_3 render frame 0");

    prism_host_event_t ev_open1 = prism_event_menu_command(979, PRISM_MENU_COMMAND_SOURCE_MENU);
    prism_host_event_t ev_open2 = prism_event_menu_command(982, PRISM_MENU_COMMAND_SOURCE_MENU);
    CHECK_EQ_I32(prism_macos_host_dispatch_event(host, &ev_open1), PRISM_OK, "m02_3 open popup 1");

    prism_rect_t p0, pop0;
    CHECK_EQ_I32(prism_macos_host_get_window_content_screen_rect(host, &p0), PRISM_OK, "m02_3 parent rect 0");
    CHECK_EQ_I32(prism_macos_host_get_child_popup_screen_rect(host, 1, &pop0), PRISM_OK, "m02_3 popup rect 0");
    CHECK(fabs(pop0.x - (p0.x + 20.0)) < 1e-3 && fabs(pop0.y - (p0.y - 60.0)) < 1e-3, "m02_3 initial popup coords");

    /* 1. Move parent window -> child popup follows accurately. */
    CHECK_EQ_I32(prism_macos_host_set_window_origin(host, 350.0, 420.0), PRISM_OK, "m02_3 move parent");
    prism_rect_t p1, pop1;
    CHECK_EQ_I32(prism_macos_host_get_window_content_screen_rect(host, &p1), PRISM_OK, "m02_3 parent rect 1");
    CHECK_EQ_I32(prism_macos_host_get_child_popup_screen_rect(host, 1, &pop1), PRISM_OK, "m02_3 popup rect 1");
    CHECK(fabs(pop1.x - (p1.x + 20.0)) < 1e-3 && fabs(pop1.y - (p1.y - 60.0)) < 1e-3,
          "m02_3 popup followed parent move exactly");
    CHECK(prism_macos_host_get_stats(host).child_popup_parent_sync_count >= 1,
          "m02_3 parent_sync_count incremented on move");

    /* 2. Live resize parent to 600x500 -> flipped Y recomputed: 500 - 300 - 120 = +80. */
    CHECK_EQ_I32(prism_macos_host_begin_live_resize(host), PRISM_OK, "m02_3 begin live resize");
    CHECK_EQ_I32(prism_macos_host_live_resize_to(host, 600.0, 500.0), PRISM_OK, "m02_3 live resize 600x500");
    CHECK_EQ_I32(prism_macos_host_end_live_resize(host), PRISM_OK, "m02_3 end live resize");
    prism_rect_t p2, pop2;
    CHECK_EQ_I32(prism_macos_host_get_window_content_screen_rect(host, &p2), PRISM_OK, "m02_3 parent rect 2");
    CHECK_EQ_I32(prism_macos_host_get_child_popup_screen_rect(host, 1, &pop2), PRISM_OK, "m02_3 popup rect 2");
    CHECK(fabs(pop2.x - (p2.x + 20.0)) < 1e-3 && fabs(pop2.y - (p2.y + 80.0)) < 1e-3,
          "m02_3 popup recomputed flipped Y on live resize 600x500");

    /* 3. Programmatic PRISM_EVENT_TAG_RESIZE to 520x340@1x -> flipped Y: 340 - 300 - 120 = -80. */
    prism_host_event_t ev_res = prism_event_resize(520.0, 340.0, 1.0);
    CHECK_EQ_I32(prism_macos_host_dispatch_event(host, &ev_res), PRISM_OK, "m02_3 programmatic resize 520x340");
    prism_rect_t p3, pop3;
    CHECK_EQ_I32(prism_macos_host_get_window_content_screen_rect(host, &p3), PRISM_OK, "m02_3 parent rect 3");
    CHECK_EQ_I32(prism_macos_host_get_child_popup_screen_rect(host, 1, &pop3), PRISM_OK, "m02_3 popup rect 3");
    CHECK(fabs(pop3.x - (p3.x + 20.0)) < 1e-3 && fabs(pop3.y - (p3.y - 80.0)) < 1e-3,
          "m02_3 popup recomputed flipped Y on programmatic resize 520x340");

    /* 4. 2x Retina backing scale hot switch -> panel scale updates to 2.0 while logical screen rect stays exact! */
    CHECK_EQ_I32(prism_macos_host_trigger_backing_scale_change(host, 2.0), PRISM_OK, "m02_3 trigger 2x Retina");
    NSPanel *panel1 = prism_macos_host_get_child_popup_panel(host, 1);
    NSView *cv1 = prism_macos_host_get_child_popup_content_view(host, 1);
    CHECK(panel1 != nil && cv1 != nil, "m02_3 panel1 live at 2x");
    CHECK(fabs((double)[panel1 backingScaleFactor] - 2.0) < 1e-3, "m02_3 panel backingScaleFactor == 2.0");
    CHECK(cv1.layer != nil && fabs((double)cv1.layer.contentsScale - 2.0) < 1e-3,
          "m02_3 contentView layer contentsScale == 2.0");
    prism_rect_t p4, pop4;
    CHECK_EQ_I32(prism_macos_host_get_window_content_screen_rect(host, &p4), PRISM_OK, "m02_3 parent rect 4");
    CHECK_EQ_I32(prism_macos_host_get_child_popup_screen_rect(host, 1, &pop4), PRISM_OK, "m02_3 popup rect 4");
    CHECK(fabs(pop4.x - (p4.x + 20.0)) < 1e-3 && fabs(pop4.y - (p4.y - 80.0)) < 1e-3 &&
              fabs(pop4.width - 200.0) < 1e-3 && fabs(pop4.height - 120.0) < 1e-3,
          "m02_3 popup logical screen rect invariant at 2x Retina");
    panel1 = nil;
    cv1 = nil;

    /* 5. Explicit single popup destroy clears live & global counts immediately. */
    CHECK_EQ_I32(prism_macos_host_destroy_child_popup(host, 1), PRISM_OK, "m02_3 destroy popup 1");
    CHECK_EQ_I32(prism_macos_host_destroy_child_popup(host, 1), PRISM_ERR_NOT_AVAILABLE,
                 "m02_3 second destroy returns NOT_AVAILABLE");
    CHECK_EQ_I32(prism_macos_host_get_stats(host).child_popups_live, 0, "m02_3 child_popups_live == 0");
    CHECK_EQ_I32(prism_macos_host_global_child_popup_live_count(), 0, "m02_3 global live == 0 after single destroy");

    /* 6. Open 2 popups and dispatch PRISM_EVENT_TAG_CLOSE -> immediate teardown of both popups & monitor. */
    CHECK_EQ_I32(prism_macos_host_dispatch_event(host, &ev_open1), PRISM_OK, "m02_3 reopen popup 1 before close");
    CHECK_EQ_I32(prism_macos_host_dispatch_event(host, &ev_open2), PRISM_OK, "m02_3 open popup 2 before close");
    CHECK_EQ_I32(prism_macos_host_get_stats(host).child_popups_live, 2, "m02_3 2 popups live before CLOSE");
    prism_host_event_t ev_close = prism_event_close();
    CHECK_EQ_I32(prism_macos_host_dispatch_event(host, &ev_close), PRISM_OK, "m02_3 dispatch CLOSE");
    prism_macos_host_stats_t st_closed = prism_macos_host_get_stats(host);
    CHECK_EQ_I32(st_closed.child_popups_live, 0, "m02_3 CLOSE tore down all popups");
    CHECK_EQ_I32(st_closed.child_popup_outside_monitor_active, 0, "m02_3 CLOSE removed local monitor");
    CHECK_EQ_I32(prism_macos_host_global_child_popup_live_count(), 0, "m02_3 global live == 0 on CLOSE");

    prism_session_diagnostics_t diag;
    prism_macos_host_stats_t fstats;
    size_t leaked = prism_macos_host_destroy(host, &diag, &fstats);
    CHECK_EQ_I32((int32_t)leaked, 0, "m02_3 zero text pool leaks");
    CHECK_EQ_I32(diag.is_strictly_clean, 1, "m02_3 strictly clean");
    CHECK_EQ_I32(fstats.reentrancy_errors, 0, "m02_3 zero reentrancy errors");
    CHECK_EQ_I32(fstats.ct_live_count, 0, "m02_3 ct_live == 0");
  }
  CHECK_EQ_I32(prism_macos_host_global_child_popup_live_count(), 0, "m02_3 final global child_popups == 0");
  printf("  [ok] m02_macos_child_nspanel_parent_move_resize_2x_dpi_and_destroy_sync (move+live_resize+prog_resize+2x_dpi+CLOSE=OK, popups_live=0)\n");
}

static void test_m02_macos_deferred_lifecycle_delegate_queue_and_teardown_discard(void) {
  g_tests_run += 1;
  @autoreleasepool {
    /* Part A: Normal deferred drain + host->app delegate + fallback + mid-drain close discard. */
    prism_macos_host_config_t cfg = prism_macos_host_default_config(PRISM_APP_KIND_COUNTER);
    cfg.use_sandwich_probe = 1;
    cfg.logical_width = 480.0;
    cfg.logical_height = 360.0;
    cfg.scale_factor = 1.0;

    prism_macos_host_t *host = prism_macos_host_create(&cfg);
    CHECK(host != NULL, "m02_4A create host");
    CHECK_EQ_I32(prism_macos_host_render_frame(host), PRISM_OK, "m02_4A frame 0");

    m02_delegate_rec_t drec;
    memset(&drec, 0, sizeof(drec));
    prism_macos_host_lifecycle_delegate_t del;
    del.user_data = &drec;
    del.on_open_window = m02_delegate_on_open_window;
    del.on_close_window = m02_delegate_on_close_window;
    prism_macos_host_set_lifecycle_delegate(host, &del);

    prism_host_event_t ev_title = prism_event_menu_command(984, PRISM_MENU_COMMAND_SOURCE_MENU);
    prism_host_event_t ev_openw = prism_event_menu_command(985, PRISM_MENU_COMMAND_SOURCE_MENU);
    prism_host_event_t ev_closew = prism_event_menu_command(986, PRISM_MENU_COMMAND_SOURCE_MENU);
    CHECK_EQ_I32(prism_macos_host_dispatch_event(host, &ev_title), PRISM_OK, "m02_4A SetTitleProbe");
    char title_buf[128];
    CHECK_EQ_I32(prism_macos_host_get_title(host, title_buf, sizeof(title_buf)), PRISM_OK, "m02_4A get title");
    CHECK(strcmp(title_buf, "SandwichTitle \xE7\xAA\x97\xE5\x8F\xA3") == 0, "m02_4A UTF-16 title drained to NSWindow");

    CHECK_EQ_I32(prism_macos_host_dispatch_event(host, &ev_openw), PRISM_OK, "m02_4A OpenWindowProbe");
    CHECK_EQ_I32(drec.open_calls, 1, "m02_4A delegate on_open_window called");
    CHECK_EQ_I32(drec.open_app_kind, PRISM_APP_KIND_COUNTER, "m02_4A open_window app_kind");
    CHECK(fabs(drec.open_w - 500.0) < 1e-3 && fabs(drec.open_h - 320.0) < 1e-3, "m02_4A open_window dims 500x320");
    CHECK(drec.open_flags == 2U, "m02_4A open_window flags == 2");
    CHECK(strcmp(drec.open_title, "ChildWin \xF0\x9F\x9A\x80") == 0, "m02_4A open_window emoji title");
    CHECK_EQ_I32(drec.open_is_alive_rc, 1, "m02_4A delegate ran strictly outside in_host_callback");

    CHECK_EQ_I32(prism_macos_host_dispatch_event(host, &ev_closew), PRISM_OK, "m02_4A CloseWindowProbe via delegate");
    CHECK_EQ_I32(drec.close_calls, 1, "m02_4A delegate on_close_window called");
    CHECK_EQ_I32(drec.close_force, 0, "m02_4A close_window force == 0");
    CHECK_EQ_I32(drec.close_is_alive_rc, 1, "m02_4A close delegate ran outside in_host_callback");

    /* Clear delegate -> default fallback triggers prism_macos_host_request_close. */
    prism_macos_host_set_lifecycle_delegate(host, NULL);
    CHECK_EQ_I32(prism_macos_host_dispatch_event(host, &ev_closew), PRISM_OK, "m02_4A fallback close_window");
    CHECK_EQ_I32(prism_macos_host_get_stats(host).window_close_requested, 1,
                 "m02_4A fallback set window_close_requested == 1");

    /* Mid-drain close discards remaining queued items (BatchCloseAndOpenPopup: close + open_popup(3) + set_title). */
    drec.close_window_on_callback = 1;
    prism_macos_host_set_lifecycle_delegate(host, &del);
    prism_host_event_t ev_batch = prism_event_menu_command(987, PRISM_MENU_COMMAND_SOURCE_MENU);
    CHECK_EQ_I32(prism_macos_host_dispatch_event(host, &ev_batch), PRISM_OK, "m02_4A BatchCloseAndOpenPopup");
    prism_session_diagnostics_t diagA;
    prism_macos_host_stats_t fstatsA;
    size_t leakedA = prism_macos_host_destroy(host, &diagA, &fstatsA);
    CHECK_EQ_I32((int32_t)leakedA, 0, "m02_4A zero text pool leaks");
    CHECK_EQ_I32(diagA.is_strictly_clean, 1, "m02_4A strictly clean");
    CHECK(fstatsA.lifecycle_discarded_on_teardown >= 2, "m02_4A trailing queued items discarded on mid-drain close");
    CHECK_EQ_I32(fstatsA.child_popups_live, 0, "m02_4A discarded popup 3 never created");
    CHECK_EQ_I32(fstatsA.reentrancy_errors, 0, "m02_4A zero reentrancy errors");

    /* Part B (N-05): Items enqueued under defer_frame_commit==1 and host destroyed BEFORE drain/commit. */
    prism_macos_host_t *hostB = prism_macos_host_create(&cfg);
    CHECK(hostB != NULL, "m02_4B create hostB");
    CHECK_EQ_I32(prism_macos_host_render_frame(hostB), PRISM_OK, "m02_4B frame 0");
    prism_macos_host_set_defer_commit(hostB, 1);
    prism_host_event_t ev_open1 = prism_event_menu_command(979, PRISM_MENU_COMMAND_SOURCE_MENU);
    CHECK_EQ_I32(prism_macos_host_dispatch_event_only(hostB, &ev_open1), PRISM_OK, "m02_4B enqueue popup 1");
    CHECK_EQ_I32(prism_macos_host_dispatch_event_only(hostB, &ev_title), PRISM_OK, "m02_4B enqueue set_title");
    prism_macos_host_stats_t stB_pend = prism_macos_host_get_stats(hostB);
    CHECK_EQ_I32(stB_pend.lifecycle_pending_count, 2, "m02_4B 2 deferred items pending before drain");
    CHECK_EQ_I32(stB_pend.child_popups_live, 0, "m02_4B popup not created before drain");

    prism_session_diagnostics_t diagB;
    prism_macos_host_stats_t fstatsB;
    size_t leakedB = prism_macos_host_destroy(hostB, &diagB, &fstatsB);
    CHECK_EQ_I32((int32_t)leakedB, 0, "m02_4B zero text pool leaks");
    CHECK_EQ_I32(diagB.is_strictly_clean, 1, "m02_4B strictly clean");
    CHECK_EQ_I32(fstatsB.lifecycle_pending_count, 0, "m02_4B pending queue emptied");
    CHECK_EQ_I32(fstatsB.lifecycle_discarded_on_teardown, 2, "m02_4B discarded == 2 on undrained teardown");
    CHECK_EQ_I32(fstatsB.child_popups_live, 0, "m02_4B child_popups_live == 0");
    CHECK_EQ_I32(fstatsB.reentrancy_errors, 0, "m02_4B zero reentrancy errors");

    /* Part C (N-05): VSync coalescing (dispatch_event_only) with defer_frame_commit==0 drains & dismisses cleanly. */
    prism_macos_host_config_t cfgC = cfg;
    cfgC.vsync_coalescing = 1;
    prism_macos_host_t *hostC = prism_macos_host_create(&cfgC);
    CHECK(hostC != NULL, "m02_4C create hostC");
    CHECK_EQ_I32(prism_macos_host_render_frame(hostC), PRISM_OK, "m02_4C frame 0");
    CHECK_EQ_I32(prism_macos_host_dispatch_event_only(hostC, &ev_open1), PRISM_OK,
                 "m02_4C dispatch_event_only OpenChildPopup");
    CHECK_EQ_I32(prism_macos_host_child_popup_is_visible(hostC, 1), 1,
                 "m02_4C popup 1 drained & visible in VSync coalescing mode");
    prism_rect_t pC;
    CHECK_EQ_I32(prism_macos_host_get_window_content_screen_rect(hostC, &pC), PRISM_OK, "m02_4C parent screen rect");
    CHECK_EQ_I32(prism_macos_host_send_screen_mouse_down(
                     hostC, pC.x - 80.0, pC.y - 80.0, PRISM_MOUSE_BUTTON_LEFT, 1, 0),
                 PRISM_OK, "m02_4C outside click in VSync coalescing mode");
    CHECK_EQ_I32(prism_macos_host_child_popup_is_visible(hostC, 1), 0,
                 "m02_4C popup 1 dismissed in VSync coalescing mode");
    prism_session_diagnostics_t diagC;
    prism_macos_host_stats_t fstatsC;
    size_t leakedC = prism_macos_host_destroy(hostC, &diagC, &fstatsC);
    CHECK_EQ_I32((int32_t)leakedC, 0, "m02_4C zero text pool leaks");
    CHECK_EQ_I32(diagC.is_strictly_clean, 1, "m02_4C strictly clean");
    CHECK_EQ_I32(fstatsC.reentrancy_errors, 0, "m02_4C zero reentrancy errors");
    CHECK_EQ_I32(fstatsC.child_popups_live, 0, "m02_4C child_popups_live == 0");

    /* Part D (N-05): Multi-popup outside click while defer_frame_commit==1 + approved CloseRequested teardown. */
    prism_macos_host_t *hostD = prism_macos_host_create(&cfg);
    CHECK(hostD != NULL, "m02_4D create hostD");
    CHECK_EQ_I32(prism_macos_host_render_frame(hostD), PRISM_OK, "m02_4D frame 0");
    prism_host_event_t ev_open2 = prism_event_menu_command(982, PRISM_MENU_COMMAND_SOURCE_MENU);
    CHECK_EQ_I32(prism_macos_host_dispatch_event(hostD, &ev_open1), PRISM_OK, "m02_4D open popup 1");
    CHECK_EQ_I32(prism_macos_host_dispatch_event(hostD, &ev_open2), PRISM_OK, "m02_4D open popup 2");
    prism_macos_host_set_defer_commit(hostD, 1);
    /* Stage a pending frame first (has_staged_commit == 1), then fire multi-popup outside click! */
    CHECK_EQ_I32(prism_macos_host_render_frame(hostD), PRISM_OK, "m02_4D stage pending frame");
    CHECK_EQ_I32(prism_macos_host_get_stats(hostD).has_staged_commit, 1, "m02_4D has_staged_commit == 1");
    prism_rect_t pD;
    CHECK_EQ_I32(prism_macos_host_get_window_content_screen_rect(hostD, &pD), PRISM_OK, "m02_4D parent rect");
    CHECK_EQ_I32(prism_macos_host_send_screen_mouse_down(
                     hostD, pD.x - 100.0, pD.y - 100.0, PRISM_MOUSE_BUTTON_LEFT, 1, 0),
                 PRISM_OK, "m02_4D outside click with 2 popups while defer_commit+staged");
    /* Commit staged frame -> drains both queued dismiss updates with ZERO pool violations! */
    CHECK_EQ_I32(prism_macos_host_commit_pending_frame(hostD), PRISM_OK, "m02_4D commit staged frame");
    CHECK_EQ_I32(prism_macos_host_child_popup_is_visible(hostD, 1), 0, "m02_4D popup 1 dismissed after commit");
    CHECK_EQ_I32(prism_macos_host_child_popup_is_visible(hostD, 2), 0, "m02_4D popup 2 dismissed after commit");
    CHECK_EQ_I32(prism_macos_host_get_stats(hostD).pool_violation_count, 0, "m02_4D zero pool violations");
    /* Re-open both popups, enable allow_close (978), dispatch CloseRequested -> tears down popups cleanly. */
    prism_macos_host_set_defer_commit(hostD, 0);
    CHECK_EQ_I32(prism_macos_host_dispatch_event(hostD, &ev_open1), PRISM_OK, "m02_4D reopen popup 1");
    CHECK_EQ_I32(prism_macos_host_dispatch_event(hostD, &ev_open2), PRISM_OK, "m02_4D reopen popup 2");
    prism_host_event_t ev_allow = prism_event_menu_command(978, PRISM_MENU_COMMAND_SOURCE_MENU);
    CHECK_EQ_I32(prism_macos_host_dispatch_event(hostD, &ev_allow), PRISM_OK, "m02_4D allow_close=true");
    prism_host_event_t ev_cr = prism_event_close_requested();
    CHECK_EQ_I32(prism_macos_host_dispatch_event(hostD, &ev_cr), PRISM_OK, "m02_4D approved CloseRequested");
    CHECK_EQ_I32(prism_macos_host_get_stats(hostD).child_popups_live, 0, "m02_4D CloseRequested tore down popups");
    CHECK_EQ_I32(prism_macos_host_global_child_popup_live_count(), 0, "m02_4D global popups == 0 on CloseRequested");
    prism_session_diagnostics_t diagD;
    prism_macos_host_stats_t fstatsD;
    size_t leakedD = prism_macos_host_destroy(hostD, &diagD, &fstatsD);
    CHECK_EQ_I32((int32_t)leakedD, 0, "m02_4D zero text pool leaks");
    CHECK_EQ_I32(diagD.is_strictly_clean, 1, "m02_4D strictly clean");
    CHECK_EQ_I32(fstatsD.pool_violation_count, 0, "m02_4D final zero pool violations");
    CHECK_EQ_I32(fstatsD.reentrancy_errors, 0, "m02_4D final zero reentrancy errors");
  }
  CHECK_EQ_I32(prism_macos_host_global_child_popup_live_count(), 0, "m02_4 final global child_popups == 0");
  printf("  [ok] m02_macos_deferred_lifecycle_delegate_queue_and_teardown_discard (delegate=OK, fallback=OK, mid_drain_discard=OK, undrained_destroy=OK, vsync_coalesce=OK, defer_multi_dismiss+close_req=OK)\n");
}

/* ---- Q-02 M-03.1 (REQ-03, D-04, R-03): Hardware VideoSurface slot tests ---- */

static void m03_fill_nv12_solid_padded(
    uint8_t *y_buf,
    int32_t y_stride,
    uint8_t *uv_buf,
    int32_t uv_stride,
    int32_t width,
    int32_t height,
    uint8_t y_val,
    uint8_t u_val,
    uint8_t v_val) {
  memset(y_buf, 0xEE, (size_t)y_stride * (size_t)height);
  memset(uv_buf, 0xEE, (size_t)uv_stride * (size_t)(height / 2));
  for (int32_t r = 0; r < height; r++) {
    memset(y_buf + (size_t)r * (size_t)y_stride, y_val, (size_t)width);
  }
  for (int32_t r = 0; r < height / 2; r++) {
    uint8_t *row = uv_buf + (size_t)r * (size_t)uv_stride;
    for (int32_t c = 0; c < width; c += 2) {
      row[c] = u_val;
      row[c + 1] = v_val;
    }
  }
}

static void m03_rgb_to_nv12_bt709(
    uint8_t r,
    uint8_t g,
    uint8_t b,
    int32_t full_range,
    uint8_t *out_y,
    uint8_t *out_u,
    uint8_t *out_v) {
  double rf = (double)r / 255.0;
  double gf = (double)g / 255.0;
  double bf = (double)b / 255.0;
  double yf = 0.2126 * rf + 0.7152 * gf + 0.0722 * bf;
  double cb = (bf - yf) / 1.8556;
  double cr = (rf - yf) / 1.5748;
  double y_enc = full_range ? (yf * 255.0) : (16.0 + yf * 219.0);
  double u_enc = full_range ? (128.0 + cb * 255.0) : (128.0 + cb * 224.0);
  double v_enc = full_range ? (128.0 + cr * 255.0) : (128.0 + cr * 224.0);
  if (y_enc < 0.0) y_enc = 0.0;
  if (y_enc > 255.0) y_enc = 255.0;
  if (u_enc < 0.0) u_enc = 0.0;
  if (u_enc > 255.0) u_enc = 255.0;
  if (v_enc < 0.0) v_enc = 0.0;
  if (v_enc > 255.0) v_enc = 255.0;
  *out_y = (uint8_t)llround(y_enc);
  *out_u = (uint8_t)llround(u_enc);
  *out_v = (uint8_t)llround(v_enc);
}

static CVPixelBufferRef m03_create_iosurface_bgra_pixel_buffer(
    int32_t width,
    int32_t height,
    uint8_t r,
    uint8_t g,
    uint8_t b,
    uint8_t a,
    int with_iosurface) {
  NSMutableDictionary *attrs = [NSMutableDictionary dictionary];
  if (with_iosurface) {
    attrs[(id)kCVPixelBufferIOSurfacePropertiesKey] = @{};
    attrs[(id)kCVPixelBufferMetalCompatibilityKey] = @YES;
  }
  CVPixelBufferRef pb = NULL;
  CVReturn cvr = CVPixelBufferCreate(
      kCFAllocatorDefault,
      (size_t)width,
      (size_t)height,
      kCVPixelFormatType_32BGRA,
      (__bridge CFDictionaryRef)attrs,
      &pb);
  if (cvr != kCVReturnSuccess || pb == NULL) {
    return NULL;
  }
  if (CVPixelBufferLockBaseAddress(pb, 0) == kCVReturnSuccess) {
    uint8_t *base = (uint8_t *)CVPixelBufferGetBaseAddress(pb);
    size_t bpr = CVPixelBufferGetBytesPerRow(pb);
    for (int32_t y = 0; y < height; y++) {
      uint8_t *row = base + (size_t)y * bpr;
      for (int32_t x = 0; x < width; x++) {
        row[(size_t)x * 4u + 0u] = b;
        row[(size_t)x * 4u + 1u] = g;
        row[(size_t)x * 4u + 2u] = r;
        row[(size_t)x * 4u + 3u] = a;
      }
    }
    CVPixelBufferUnlockBaseAddress(pb, 0);
  }
  return pb;
}

static CVPixelBufferRef m03_create_iosurface_nv12_pixel_buffer(
    int32_t width,
    int32_t height,
    int32_t full_range,
    uint8_t y_val,
    uint8_t u_val,
    uint8_t v_val) {
  OSType fmt = full_range
                   ? kCVPixelFormatType_420YpCbCr8BiPlanarFullRange
                   : kCVPixelFormatType_420YpCbCr8BiPlanarVideoRange;
  NSDictionary *attrs = @{
    (id)kCVPixelBufferIOSurfacePropertiesKey: @{},
    (id)kCVPixelBufferMetalCompatibilityKey: @YES,
  };
  CVPixelBufferRef pb = NULL;
  CVReturn cvr = CVPixelBufferCreate(
      kCFAllocatorDefault,
      (size_t)width,
      (size_t)height,
      fmt,
      (__bridge CFDictionaryRef)attrs,
      &pb);
  if (cvr != kCVReturnSuccess || pb == NULL) {
    return NULL;
  }
  if (CVPixelBufferLockBaseAddress(pb, 0) == kCVReturnSuccess) {
    uint8_t *yp = (uint8_t *)CVPixelBufferGetBaseAddressOfPlane(pb, 0);
    size_t ys = CVPixelBufferGetBytesPerRowOfPlane(pb, 0);
    uint8_t *uvp = (uint8_t *)CVPixelBufferGetBaseAddressOfPlane(pb, 1);
    size_t uvs = CVPixelBufferGetBytesPerRowOfPlane(pb, 1);
    for (int32_t r = 0; r < height; r++) {
      memset(yp + (size_t)r * ys, y_val, (size_t)width);
    }
    for (int32_t r = 0; r < height / 2; r++) {
      uint8_t *row = uvp + (size_t)r * uvs;
      for (int32_t c = 0; c < width; c += 2) {
        row[c] = u_val;
        row[c + 1] = v_val;
      }
    }
    CVPixelBufferUnlockBaseAddress(pb, 0);
  }
  return pb;
}

static void test_m03_macos_video_nv12_colors_420v_vs_420f_checkerboard_and_stride_padding(void) {
  g_tests_run += 1;
  prism_macos_host_config_t cfg = prism_macos_host_default_config(PRISM_APP_KIND_COUNTER);
  cfg.use_sandwich_probe = 1;
  cfg.enable_split_overlay_plane = 1;
  cfg.enable_native_slots = 1;
  cfg.logical_width = 480.0;
  cfg.logical_height = 240.0;
  cfg.scale_factor = 1.0;
  cfg.requested_backend = PRISM_MACOS_BACKEND_AUTO;

  prism_macos_host_t *host = prism_macos_host_create(&cfg);
  CHECK(host != NULL, "m03_colors: create sandwich host");
  CHECK_EQ_I32(prism_macos_host_render_frame(host), PRISM_OK, "m03_colors: initial render");
  prism_macos_host_stats_t st0 = prism_macos_host_get_stats(host);
  CHECK_EQ_I32(st0.nswindow_is_visible, 0, "m03_colors: HEADLESS window must stay invisible");
  CHECK_EQ_I32(st0.image_cg_alloc_count, 0, "m03_colors: initial cg_image allocs == 0");

  /* 1. Pure Red ('420f') with padded strides + sentinel 0xEE in padding columns. */
  const int32_t fw = 160;
  const int32_t fh = 100;
  const int32_t y_stride = fw + 32;
  const int32_t uv_stride = fw + 48;
  uint8_t *y_buf = (uint8_t *)malloc((size_t)y_stride * (size_t)fh);
  uint8_t *uv_buf = (uint8_t *)malloc((size_t)uv_stride * (size_t)(fh / 2));
  CHECK(y_buf != NULL && uv_buf != NULL, "m03_colors: alloc nv12 planes");

  uint8_t ry = 0, ru = 0, rv = 0;
  m03_rgb_to_nv12_bt709(255, 0, 0, 1, &ry, &ru, &rv);
  m03_fill_nv12_solid_padded(y_buf, y_stride, uv_buf, uv_stride, fw, fh, ry, ru, rv);
  CHECK_EQ_I32(
      prism_macos_host_submit_video_nv12(host, 2, fw, fh, y_buf, y_stride, uv_buf, uv_stride, 1),
      PRISM_OK,
      "m03_colors: submit pure red 420f");

  prism_macos_video_slot_info_t info;
  CHECK_EQ_I32(prism_macos_host_get_video_slot_info(host, 2, &info), PRISM_OK, "m03_colors: info red");
  CHECK_EQ_I32(info.active, 1, "m03_colors: slot 2 active");
  CHECK_EQ_I32(info.full_range, 1, "m03_colors: full_range == 1");
  CHECK(info.pixel_format == kCVPixelFormatType_420YpCbCr8BiPlanarFullRange, "m03_colors: pixel format 420f");
  CHECK_EQ_I32(info.has_iosurface, 1, "m03_colors: IOSurface-backed");
  CHECK_EQ_I32(info.using_metal, 1, "m03_colors: Metal active on AUTO");
  CHECK_EQ_I32(info.render_width, 160, "m03_colors: slot 2 render_width == 160");
  CHECK_EQ_I32(info.render_height, 100, "m03_colors: slot 2 render_height == 100");
  CHECK_EQ_I32(info.pool_recreates, 1, "m03_colors: first pool created");

  uint8_t *rgba = (uint8_t *)calloc(1, (size_t)160 * (size_t)100 * 4u);
  CHECK(rgba != NULL, "m03_colors: alloc readback");
  int32_t rw = 0, rh = 0;
  CHECK_EQ_I32(
      prism_macos_host_read_video_slot_pixels(host, 2, rgba, 160u * 100u * 4u, &rw, &rh),
      PRISM_OK,
      "m03_colors: read red pixels");
  CHECK_EQ_I32(rw, 160, "m03_colors: read rw == 160");
  CHECK_EQ_I32(rh, 100, "m03_colors: read rh == 100");
  const uint8_t *px_center = &rgba[(50 * rw + 80) * 4];
  const uint8_t *px_right_edge = &rgba[(50 * rw + 158) * 4];
  CHECK(px_center[0] >= 245 && px_center[1] <= 10 && px_center[2] <= 10 && px_center[3] == 255,
        "m03_colors: pure red center pixel accurate");
  CHECK(px_right_edge[0] >= 245 && px_right_edge[1] <= 10 && px_right_edge[2] <= 10,
        "m03_colors: padded stride did not bleed sentinel 0xEE into right edge");

  /* 2. Pure Green ('420v') — switches pool from 420f to 420v cleanly. */
  uint8_t gy = 0, gu = 0, gv = 0;
  m03_rgb_to_nv12_bt709(0, 255, 0, 0, &gy, &gu, &gv);
  m03_fill_nv12_solid_padded(y_buf, y_stride, uv_buf, uv_stride, fw, fh, gy, gu, gv);
  CHECK_EQ_I32(
      prism_macos_host_submit_video_nv12(host, 2, fw, fh, y_buf, y_stride, uv_buf, uv_stride, 0),
      PRISM_OK,
      "m03_colors: submit pure green 420v");
  CHECK_EQ_I32(prism_macos_host_get_video_slot_info(host, 2, &info), PRISM_OK, "m03_colors: info green");
  CHECK_EQ_I32(info.full_range, 0, "m03_colors: full_range == 0");
  CHECK(info.pixel_format == kCVPixelFormatType_420YpCbCr8BiPlanarVideoRange, "m03_colors: pixel format 420v");
  CHECK_EQ_I32(info.pool_recreates, 2, "m03_colors: pool recreated on 420f -> 420v switch");
  CHECK_EQ_I32(prism_macos_video_global_pool_live_count(), 1, "m03_colors: old pool released on switch");

  CHECK_EQ_I32(
      prism_macos_host_read_video_slot_pixels(host, 2, rgba, 160u * 100u * 4u, &rw, &rh),
      PRISM_OK,
      "m03_colors: read green pixels");
  px_center = &rgba[(50 * rw + 80) * 4];
  CHECK(px_center[0] <= 10 && px_center[1] >= 245 && px_center[2] <= 10 && px_center[3] == 255,
        "m03_colors: pure green 420v pixel accurate");

  /* 3. Asymmetric 4-quadrant checkerboard (TL=Red, TR=Green, BL=Blue, BR=White) verifies upright orientation. */
  uint8_t qy[4], qu[4], qv[4];
  m03_rgb_to_nv12_bt709(255, 0, 0, 0, &qy[0], &qu[0], &qv[0]);
  m03_rgb_to_nv12_bt709(0, 255, 0, 0, &qy[1], &qu[1], &qv[1]);
  m03_rgb_to_nv12_bt709(0, 0, 255, 0, &qy[2], &qu[2], &qv[2]);
  m03_rgb_to_nv12_bt709(255, 255, 255, 0, &qy[3], &qu[3], &qv[3]);
  for (int32_t r = 0; r < fh; r++) {
    uint8_t *row = y_buf + (size_t)r * (size_t)y_stride;
    int bot = (r >= fh / 2) ? 2 : 0;
    for (int32_t c = 0; c < fw; c++) {
      int right = (c >= fw / 2) ? 1 : 0;
      row[c] = qy[bot + right];
    }
  }
  for (int32_t r = 0; r < fh / 2; r++) {
    uint8_t *row = uv_buf + (size_t)r * (size_t)uv_stride;
    int bot = (r >= fh / 4) ? 2 : 0;
    for (int32_t c = 0; c < fw; c += 2) {
      int right = (c >= fw / 2) ? 1 : 0;
      row[c] = qu[bot + right];
      row[c + 1] = qv[bot + right];
    }
  }
  CHECK_EQ_I32(
      prism_macos_host_submit_video_nv12(host, 2, fw, fh, y_buf, y_stride, uv_buf, uv_stride, 0),
      PRISM_OK,
      "m03_colors: submit checkerboard 420v");
  CHECK_EQ_I32(
      prism_macos_host_read_video_slot_pixels(host, 2, rgba, 160u * 100u * 4u, &rw, &rh),
      PRISM_OK,
      "m03_colors: read checkerboard pixels");
  const uint8_t *px_tl = &rgba[(20 * rw + 30) * 4];
  const uint8_t *px_tr = &rgba[(20 * rw + 120) * 4];
  const uint8_t *px_bl = &rgba[(75 * rw + 30) * 4];
  const uint8_t *px_br = &rgba[(75 * rw + 120) * 4];
  CHECK(px_tl[0] >= 245 && px_tl[1] <= 10 && px_tl[2] <= 10, "m03_colors: checkerboard TL red");
  CHECK(px_tr[0] <= 10 && px_tr[1] >= 245 && px_tr[2] <= 10, "m03_colors: checkerboard TR green");
  CHECK(px_bl[0] <= 10 && px_bl[1] <= 10 && px_bl[2] >= 245, "m03_colors: checkerboard BL blue");
  CHECK(px_br[0] >= 245 && px_br[1] >= 245 && px_br[2] >= 245, "m03_colors: checkerboard BR white");

  /* 4. Exact '420v' vs '420f' luminance difference proof (N-02) on identical input bytes. */
  /* Black level Y=16, U=128, V=128 -> '420v' produces ~0, '420f' produces ~16. */
  m03_fill_nv12_solid_padded(y_buf, y_stride, uv_buf, uv_stride, fw, fh, 16, 128, 128);
  CHECK_EQ_I32(
      prism_macos_host_submit_video_nv12(host, 2, fw, fh, y_buf, y_stride, uv_buf, uv_stride, 0),
      PRISM_OK,
      "m03_colors: submit Y=16 420v");
  CHECK_EQ_I32(
      prism_macos_host_read_video_slot_pixels(host, 2, rgba, 160u * 100u * 4u, &rw, &rh),
      PRISM_OK,
      "m03_colors: read Y=16 420v");
  int32_t y16_video_r = rgba[(50 * rw + 80) * 4 + 0];

  CHECK_EQ_I32(
      prism_macos_host_submit_video_nv12(host, 2, fw, fh, y_buf, y_stride, uv_buf, uv_stride, 1),
      PRISM_OK,
      "m03_colors: submit Y=16 420f");
  CHECK_EQ_I32(
      prism_macos_host_read_video_slot_pixels(host, 2, rgba, 160u * 100u * 4u, &rw, &rh),
      PRISM_OK,
      "m03_colors: read Y=16 420f");
  int32_t y16_full_r = rgba[(50 * rw + 80) * 4 + 0];
  CHECK(y16_video_r <= 2, "m03_colors: Y=16 under 420v maps to video black (<=2)");
  CHECK(y16_full_r >= 14 && y16_full_r <= 18, "m03_colors: Y=16 under 420f maps to full-range ~16");
  CHECK(y16_full_r - y16_video_r >= 12, "m03_colors: 420f vs 420v Y=16 separation >= 12");

  /* White level Y=235, U=128, V=128 -> '420v' produces ~255, '420f' produces ~235. */
  m03_fill_nv12_solid_padded(y_buf, y_stride, uv_buf, uv_stride, fw, fh, 235, 128, 128);
  CHECK_EQ_I32(
      prism_macos_host_submit_video_nv12(host, 2, fw, fh, y_buf, y_stride, uv_buf, uv_stride, 0),
      PRISM_OK,
      "m03_colors: submit Y=235 420v");
  CHECK_EQ_I32(
      prism_macos_host_read_video_slot_pixels(host, 2, rgba, 160u * 100u * 4u, &rw, &rh),
      PRISM_OK,
      "m03_colors: read Y=235 420v");
  int32_t y235_video_r = rgba[(50 * rw + 80) * 4 + 0];

  CHECK_EQ_I32(
      prism_macos_host_submit_video_nv12(host, 2, fw, fh, y_buf, y_stride, uv_buf, uv_stride, 1),
      PRISM_OK,
      "m03_colors: submit Y=235 420f");
  CHECK_EQ_I32(
      prism_macos_host_read_video_slot_pixels(host, 2, rgba, 160u * 100u * 4u, &rw, &rh),
      PRISM_OK,
      "m03_colors: read Y=235 420f");
  int32_t y235_full_r = rgba[(50 * rw + 80) * 4 + 0];
  CHECK(y235_video_r >= 253, "m03_colors: Y=235 under 420v maps to video white (>=253)");
  CHECK(y235_full_r >= 233 && y235_full_r <= 237, "m03_colors: Y=235 under 420f maps to full-range ~235");
  CHECK(y235_video_r - y235_full_r >= 16, "m03_colors: 420v vs 420f Y=235 separation >= 16");

  /* Zero CPU CoreGraphics bitmap copy guarantee throughout all video submissions. */
  prism_macos_host_stats_t st1 = prism_macos_host_get_stats(host);
  CHECK_EQ_I32(st1.image_cg_alloc_count, 0, "m03_colors: zero CGImage allocations during video submits");
  CHECK_EQ_I32(prism_macos_host_global_cg_image_live_count(), 0, "m03_colors: global cg_image_live == 0");
  CHECK_EQ_I32(st1.reentrancy_errors, 0, "m03_colors: zero reentrancy errors");
  CHECK_EQ_I32(st1.nswindow_is_visible, 0, "m03_colors: HEADLESS remained invisible");

  free(rgba);
  free(y_buf);
  free(uv_buf);

  prism_session_diagnostics_t diag;
  size_t leaked = prism_macos_host_destroy(host, &diag, NULL);
  CHECK_EQ_I32((int32_t)leaked, 0, "m03_colors: text pool leaked == 0");
  CHECK_EQ_I32(diag.is_strictly_clean, 1, "m03_colors: is_strictly_clean == 1");
  CHECK_EQ_I32(prism_bridge_runtime_is_clean(), 1, "m03_colors: runtime_is_clean == 1");
  CHECK_EQ_I32(prism_macos_video_global_slot_live_count(), 0, "m03_colors: video_slots_live == 0");
  CHECK_EQ_I32(prism_macos_video_global_pool_live_count(), 0, "m03_colors: video_pools_live == 0");
  CHECK_EQ_I32(prism_macos_video_global_buffer_live_count(), 0, "m03_colors: video_buffers_live == 0");
  CHECK_EQ_I32(prism_macos_video_global_layer_live_count(), 0, "m03_colors: video_layers_live == 0");
  CHECK_EQ_I32(prism_macos_video_global_metal_tex_cache_live_count(), 0, "m03_colors: metal_tex_cache_live == 0");
  printf("  [ok] m03_macos_video_nv12_colors_420v_vs_420f_checkerboard_and_stride_padding (y16=%d/%d y235=%d/%d cg_alloc=0 live=0)\n",
         y16_video_r, y16_full_r, y235_video_r, y235_full_r);
}

static void test_m03_macos_video_contents_gravity_clip_overlay_and_cvpixelbuffer_bgra(void) {
  g_tests_run += 1;
  @autoreleasepool {
  prism_macos_host_config_t cfg = prism_macos_host_default_config(PRISM_APP_KIND_COUNTER);
  cfg.use_sandwich_probe = 1;
  cfg.enable_split_overlay_plane = 1;
  cfg.enable_native_slots = 1;
  cfg.logical_width = 480.0;
  cfg.logical_height = 240.0;
  cfg.scale_factor = 1.0;
  cfg.requested_backend = PRISM_MACOS_BACKEND_AUTO;

  prism_macos_host_t *host = prism_macos_host_create(&cfg);
  CHECK(host != NULL, "m03_grav: create host");
  CHECK_EQ_I32(prism_macos_host_render_frame(host), PRISM_OK, "m03_grav: render frame 0");

  /* Default gravity must be RESIZE_ASPECT (kCAGravityResizeAspect). */
  prism_macos_video_gravity_t grav = PRISM_MACOS_VIDEO_GRAVITY_RESIZE;
  CHECK_EQ_I32(prism_macos_host_get_video_contents_gravity(host, 2, &grav), PRISM_OK, "m03_grav: query default");
  CHECK_EQ_I32((int32_t)grav, (int32_t)PRISM_MACOS_VIDEO_GRAVITY_RESIZE_ASPECT, "m03_grav: default RESIZE_ASPECT");

  /* Submit wide 160x40 (aspect 4.0) NV12 tri-stripe [Blue | Green | Red] into 160x100 (aspect 1.6) slot 2. */
  const int32_t fw = 160;
  const int32_t fh = 40;
  uint8_t *y_buf = (uint8_t *)malloc((size_t)fw * (size_t)fh);
  uint8_t *uv_buf = (uint8_t *)malloc((size_t)fw * (size_t)(fh / 2));
  CHECK(y_buf != NULL && uv_buf != NULL, "m03_grav: alloc stripe planes");
  uint8_t by = 0, bu = 0, bv = 0, gy = 0, gu = 0, gv = 0, ry = 0, ru = 0, rv = 0;
  m03_rgb_to_nv12_bt709(0, 0, 255, 1, &by, &bu, &bv);
  m03_rgb_to_nv12_bt709(0, 255, 0, 1, &gy, &gu, &gv);
  m03_rgb_to_nv12_bt709(255, 0, 0, 1, &ry, &ru, &rv);
  for (int32_t r = 0; r < fh; r++) {
    uint8_t *row = y_buf + (size_t)r * (size_t)fw;
    for (int32_t c = 0; c < fw; c++) {
      row[c] = (c < 40) ? by : ((c < 120) ? gy : ry);
    }
  }
  for (int32_t r = 0; r < fh / 2; r++) {
    uint8_t *row = uv_buf + (size_t)r * (size_t)fw;
    for (int32_t c = 0; c < fw; c += 2) {
      if (c < 40) {
        row[c] = bu; row[c + 1] = bv;
      } else if (c < 120) {
        row[c] = gu; row[c + 1] = gv;
      } else {
        row[c] = ru; row[c + 1] = rv;
      }
    }
  }
  CHECK_EQ_I32(
      prism_macos_host_submit_video_nv12(host, 2, fw, fh, y_buf, fw, uv_buf, fw, 1),
      PRISM_OK,
      "m03_grav: submit 160x40 tri-stripe");

  CALayer *vlayer = prism_macos_host_get_video_slot_layer(host, 2);
  CHECK(vlayer != nil, "m03_grav: video layer attached");
  CHECK([vlayer.contentsGravity isEqualToString:kCAGravityResizeAspect],
        "m03_grav: default CALayer contentsGravity == kCAGravityResizeAspect");

  uint8_t *rgba = (uint8_t *)calloc(1, 160u * 100u * 4u);
  CHECK(rgba != NULL, "m03_grav: alloc readback");
  int32_t rw = 0, rh = 0;

  /* Mode 1: RESIZE_ASPECT -> letterbox bars at top (y=5) & bottom (y=94) are transparent (0,0,0,0),
   * while center band (y=50) preserves full left Blue / mid Green / right Red stripes. */
  CHECK_EQ_I32(prism_macos_host_read_video_slot_pixels(host, 2, rgba, 160u * 100u * 4u, &rw, &rh),
               PRISM_OK, "m03_grav: read RESIZE_ASPECT");
  CHECK_EQ_I32(rw, 160, "m03_grav: rw == 160");
  CHECK_EQ_I32(rh, 100, "m03_grav: rh == 100");
  CHECK_EQ_I32(rgba[(5 * rw + 80) * 4 + 3], 0, "m03_grav: RESIZE_ASPECT top letterbox transparent");
  CHECK_EQ_I32(rgba[(94 * rw + 80) * 4 + 3], 0, "m03_grav: RESIZE_ASPECT bottom letterbox transparent");
  CHECK(rgba[(50 * rw + 10) * 4 + 2] >= 240 && rgba[(50 * rw + 10) * 4 + 3] == 255,
        "m03_grav: RESIZE_ASPECT left stripe blue");
  CHECK(rgba[(50 * rw + 80) * 4 + 1] >= 240 && rgba[(50 * rw + 80) * 4 + 3] == 255,
        "m03_grav: RESIZE_ASPECT center stripe green");
  CHECK(rgba[(50 * rw + 150) * 4 + 0] >= 240 && rgba[(50 * rw + 150) * 4 + 3] == 255,
        "m03_grav: RESIZE_ASPECT right stripe red");

  /* Mode 2: RESIZE_ASPECT_FILL -> fills top/bottom (opaque) & center-crops left/right into Green stripe! */
  CHECK_EQ_I32(
      prism_macos_host_set_video_contents_gravity(host, 2, PRISM_MACOS_VIDEO_GRAVITY_RESIZE_ASPECT_FILL),
      PRISM_OK,
      "m03_grav: set RESIZE_ASPECT_FILL");
  CHECK([vlayer.contentsGravity isEqualToString:kCAGravityResizeAspectFill],
        "m03_grav: CALayer contentsGravity == kCAGravityResizeAspectFill");
  CHECK_EQ_I32(prism_macos_host_read_video_slot_pixels(host, 2, rgba, 160u * 100u * 4u, &rw, &rh),
               PRISM_OK, "m03_grav: read RESIZE_ASPECT_FILL");
  CHECK(rgba[(5 * rw + 80) * 4 + 1] >= 240 && rgba[(5 * rw + 80) * 4 + 3] == 255,
        "m03_grav: RESIZE_ASPECT_FILL top edge filled green");
  CHECK(rgba[(50 * rw + 10) * 4 + 1] >= 240 && rgba[(50 * rw + 10) * 4 + 2] <= 15,
        "m03_grav: RESIZE_ASPECT_FILL cropped left blue stripe away -> green");
  CHECK(rgba[(50 * rw + 150) * 4 + 1] >= 240 && rgba[(50 * rw + 150) * 4 + 0] <= 15,
        "m03_grav: RESIZE_ASPECT_FILL cropped right red stripe away -> green");

  /* Mode 3: RESIZE -> fills top/bottom AND preserves uncropped left Blue / mid Green / right Red! */
  CHECK_EQ_I32(
      prism_macos_host_set_video_contents_gravity(host, 2, PRISM_MACOS_VIDEO_GRAVITY_RESIZE),
      PRISM_OK,
      "m03_grav: set RESIZE");
  CHECK([vlayer.contentsGravity isEqualToString:kCAGravityResize],
        "m03_grav: CALayer contentsGravity == kCAGravityResize");
  CHECK_EQ_I32(prism_macos_host_read_video_slot_pixels(host, 2, rgba, 160u * 100u * 4u, &rw, &rh),
               PRISM_OK, "m03_grav: read RESIZE");
  CHECK(rgba[(5 * rw + 10) * 4 + 2] >= 240 && rgba[(5 * rw + 10) * 4 + 3] == 255,
        "m03_grav: RESIZE top-left stretched blue");
  CHECK(rgba[(94 * rw + 150) * 4 + 0] >= 240 && rgba[(94 * rw + 150) * 4 + 3] == 255,
        "m03_grav: RESIZE bottom-right stretched red");

  /* Direct CVPixelBufferRef submission: BGRA ('BGRA') and NV12 ('420v'). */
  CVPixelBufferRef bgra_pb = m03_create_iosurface_bgra_pixel_buffer(80, 50, 24, 96, 220, 255, 1);
  CHECK(bgra_pb != NULL, "m03_grav: create BGRA IOSurface CVPixelBuffer");
  CHECK_EQ_I32(prism_macos_host_submit_video_cvpixelbuffer(host, 2, bgra_pb),
               PRISM_OK, "m03_grav: submit BGRA CVPixelBufferRef");
  CVPixelBufferRelease(bgra_pb);
  prism_macos_video_slot_info_t info;
  CHECK_EQ_I32(prism_macos_host_get_video_slot_info(host, 2, &info), PRISM_OK, "m03_grav: info BGRA");
  CHECK(info.pixel_format == kCVPixelFormatType_32BGRA, "m03_grav: pixel_format == BGRA");
  CHECK_EQ_I32(prism_macos_video_global_pool_live_count(), 0,
               "m03_grav: unused NV12 pool released on BGRA CVPixelBuffer switch");
  CHECK_EQ_I32(prism_macos_host_read_video_slot_pixels(host, 2, rgba, 160u * 100u * 4u, &rw, &rh),
               PRISM_OK, "m03_grav: read BGRA pixels");
  CHECK(abs((int)rgba[(50 * rw + 80) * 4 + 0] - 24) <= 2 &&
            abs((int)rgba[(50 * rw + 80) * 4 + 1] - 96) <= 2 &&
            abs((int)rgba[(50 * rw + 80) * 4 + 2] - 220) <= 2,
        "m03_grav: BGRA CVPixelBufferRef RGB accurate (no R/B channel swap)");

  CVPixelBufferRef nv12_pb = m03_create_iosurface_nv12_pixel_buffer(80, 50, 0, gy, gu, gv);
  CHECK(nv12_pb != NULL, "m03_grav: create NV12 420v CVPixelBuffer");
  CHECK_EQ_I32(prism_macos_host_submit_video_cvpixelbuffer(host, 2, nv12_pb),
               PRISM_OK, "m03_grav: submit NV12 420v CVPixelBufferRef");
  CVPixelBufferRelease(nv12_pb);

  /* Verify Layer 1 ScrollView clip container & cornerRadius=12.0 + scroll out/in visibility. */
  NSView *clip2 = prism_macos_host_get_slot_clip_view(host, 2);
  NSView *vview2 = prism_macos_host_get_video_slot_view(host, 2);
  CHECK(clip2 != nil && vview2 != nil && [vview2 superview] == clip2,
        "m03_grav: video view mounted inside Layer 1 PrismSlotClipView");
  CHECK([clip2 layer].masksToBounds == YES && fabs([clip2 layer].cornerRadius - 12.0) < 0.01,
        "m03_grav: inherits clip container masksToBounds & cornerRadius=12.0");
  /* ScrollSlot2Out (cmd 976) hides slot 2; ScrollSlot2Full (cmd 975) restores it. */
  prism_host_event_t ev_out = prism_event_menu_command(976, PRISM_MENU_COMMAND_SOURCE_MENU);
  CHECK_EQ_I32(prism_macos_host_dispatch_event(host, &ev_out), PRISM_OK, "m03_grav: scroll slot 2 out");
  CHECK([clip2 isHidden] == YES, "m03_grav: slot 2 clip container hidden when scrolled out");
  prism_host_event_t ev_in = prism_event_menu_command(975, PRISM_MENU_COMMAND_SOURCE_MENU);
  CHECK_EQ_I32(prism_macos_host_dispatch_event(host, &ev_in), PRISM_OK, "m03_grav: scroll slot 2 full");
  CHECK([clip2 isHidden] == NO, "m03_grav: slot 2 clip container restored on scroll in");

  /* Verify Layer 2 transparent overlay composites ABOVE Layer 1 VideoSurface (slot 1 overlaps Popover). */
  uint8_t g_y = 0, g_u = 0, g_v = 0;
  m03_rgb_to_nv12_bt709(0, 255, 0, 1, &g_y, &g_u, &g_v);
  m03_fill_nv12_solid_padded(y_buf, fw, uv_buf, fw, fw, fh, g_y, g_u, g_v);
  CHECK_EQ_I32(
      prism_macos_host_set_video_contents_gravity(host, 1, PRISM_MACOS_VIDEO_GRAVITY_RESIZE),
      PRISM_OK,
      "m03_grav: set slot 1 gravity RESIZE");
  CHECK_EQ_I32(
      prism_macos_host_submit_video_nv12(host, 1, fw, fh, y_buf, fw, uv_buf, fw, 1),
      PRISM_OK,
      "m03_grav: submit pure green video to slot 1");
  /* Open Layer 2 red Popover (20,70,100,100) over left half of slot 1 (20,70,200,100). */
  prism_host_event_t ev_ov = prism_event_menu_command(970, PRISM_MENU_COMMAND_SOURCE_MENU);
  CHECK_EQ_I32(prism_macos_host_dispatch_event(host, &ev_ov), PRISM_OK, "m03_grav: open Layer 2 overlay");

  NSView *base_view = prism_macos_host_get_nsview(host);
  NSView *slot_cont = prism_macos_host_get_slot_container_view(host);
  NSView *ov_view = prism_macos_host_get_overlay_view(host);
  NSUInteger idx_slots = [[base_view subviews] indexOfObject:slot_cont];
  NSUInteger idx_ov = [[base_view subviews] indexOfObject:ov_view];
  CHECK(idx_slots != NSNotFound && idx_ov != NSNotFound && idx_ov > idx_slots,
        "m03_grav: Layer 2 overlay strictly above Layer 1 VideoSurface container");
  /* Passive video view passes hitTest through to Layer 0 when outside Layer 2 overlay. */
  CHECK(prism_macos_host_hit_test_logical(host, 60.0, 120.0) == ov_view,
        "m03_grav: overlap point hits Layer 2 overlay");
  CHECK(prism_macos_host_hit_test_logical(host, 160.0, 120.0) == base_view,
        "m03_grav: uncovered passive VideoSurface passes hitTest through to Layer 0");

  uint8_t *comp = (uint8_t *)calloc(1, 480u * 240u * 4u);
  CHECK(comp != NULL, "m03_grav: alloc composite buffer");
  CHECK_EQ_I32(
      prism_macos_host_capture_composited_sandwich_pixels(host, comp, 480u * 240u * 4u),
      PRISM_OK,
      "m03_grav: capture composited sandwich pixels");
  const uint8_t *px_ov = &comp[(120 * 480 + 60) * 4];
  const uint8_t *px_vid = &comp[(120 * 480 + 160) * 4];
  const uint8_t *px_base = &comp[(120 * 480 + 5) * 4];
  CHECK(abs((int)px_ov[0] - 209) <= 8 && px_ov[1] <= 12 && abs((int)px_ov[2] - 5) <= 8,
        "m03_grav: Layer 2 red overlay covers Layer 1 VideoSurface");
  CHECK(px_vid[0] <= 10 && px_vid[1] >= 245 && px_vid[2] <= 10,
        "m03_grav: uncovered right half of Layer 1 VideoSurface shows GPU green video");
  CHECK(abs((int)px_base[0] - 25) <= 8 && abs((int)px_base[1] - 194) <= 8 &&
            abs((int)px_base[2] - 4) <= 8,
        "m03_grav: outside slot shows Layer 0 base color");

  free(comp);
  free(rgba);
  free(y_buf);
  free(uv_buf);
  vlayer = nil;
  clip2 = nil;
  vview2 = nil;
  base_view = nil;
  slot_cont = nil;
  ov_view = nil;

  prism_session_diagnostics_t diag;
  size_t leaked = prism_macos_host_destroy(host, &diag, NULL);
  CHECK_EQ_I32((int32_t)leaked, 0, "m03_grav: leaked == 0");
  CHECK_EQ_I32(diag.is_strictly_clean, 1, "m03_grav: is_strictly_clean == 1");
  CHECK_EQ_I32(prism_bridge_runtime_is_clean(), 1, "m03_grav: runtime_is_clean == 1");
  CHECK_EQ_I32(prism_macos_video_global_slot_live_count(), 0, "m03_grav: video_slots_live == 0");
  CHECK_EQ_I32(prism_macos_video_global_pool_live_count(), 0, "m03_grav: video_pools_live == 0");
  CHECK_EQ_I32(prism_macos_video_global_buffer_live_count(), 0, "m03_grav: video_buffers_live == 0");
  CHECK_EQ_I32(prism_macos_video_global_layer_live_count(), 0, "m03_grav: video_layers_live == 0");
  printf("  [ok] m03_macos_video_contents_gravity_clip_overlay_and_cvpixelbuffer_bgra (aspect/fill/resize=OK, bgra+420v=OK, clip12+layer2_overlay=OK, live=0)\n");
  }
}

static void test_m03_macos_video_iosurface_fallback_dpi_resize_defer_and_invalid_args(void) {
  g_tests_run += 1;
  @autoreleasepool {
  uint8_t y_small[64 * 48];
  uint8_t uv_small[64 * 24];
  uint8_t gy = 0, gu = 0, gv = 0;
  m03_rgb_to_nv12_bt709(0, 255, 0, 0, &gy, &gu, &gv);
  m03_fill_nv12_solid_padded(y_small, 64, uv_small, 64, 64, 48, gy, gu, gv);

  /* 1. CG backend -> automatic Metal-unavailable IOSurface CALayer.contents fallback path. */
  prism_macos_host_config_t cg_cfg = prism_macos_host_default_config(PRISM_APP_KIND_COUNTER);
  cg_cfg.use_sandwich_probe = 1;
  cg_cfg.enable_split_overlay_plane = 1;
  cg_cfg.enable_native_slots = 1;
  cg_cfg.logical_width = 480.0;
  cg_cfg.logical_height = 240.0;
  cg_cfg.requested_backend = PRISM_MACOS_BACKEND_CG;
  prism_macos_host_t *cg_host = prism_macos_host_create(&cg_cfg);
  CHECK(cg_host != NULL, "m03_mat: create CG host");
  CHECK_EQ_I32(prism_macos_host_render_frame(cg_host), PRISM_OK, "m03_mat: CG render 0");
  CHECK_EQ_I32(
      prism_macos_host_submit_video_nv12(cg_host, 2, 64, 48, y_small, 64, uv_small, 64, 0),
      PRISM_OK,
      "m03_mat: CG host NV12 submit via IOSurface fallback");
  prism_macos_video_slot_info_t info;
  CHECK_EQ_I32(prism_macos_host_get_video_slot_info(cg_host, 2, &info), PRISM_OK, "m03_mat: CG info");
  CHECK_EQ_I32(info.using_metal, 0, "m03_mat: CG host uses IOSurface fallback (using_metal == 0)");
  CHECK_EQ_I32(info.has_iosurface, 1, "m03_mat: CG host has_iosurface == 1");
  CALayer *cg_layer = prism_macos_host_get_video_slot_layer(cg_host, 2);
  CHECK(cg_layer != nil && cg_layer.contents != nil, "m03_mat: CG fallback CALayer.contents populated");
  CHECK(CFGetTypeID((__bridge CFTypeRef)cg_layer.contents) == IOSurfaceGetTypeID(),
        "m03_mat: CG fallback CALayer.contents is a real IOSurfaceRef");
  CHECK([cg_layer.contentsGravity isEqualToString:kCAGravityResizeAspect],
        "m03_mat: CG fallback default contentsGravity == kCAGravityResizeAspect");
  CHECK_EQ_I32(
      prism_macos_host_set_video_contents_gravity(cg_host, 2, PRISM_MACOS_VIDEO_GRAVITY_RESIZE_ASPECT_FILL),
      PRISM_OK,
      "m03_mat: CG fallback update contentsGravity");
  CHECK([cg_layer.contentsGravity isEqualToString:kCAGravityResizeAspectFill],
        "m03_mat: CG fallback updated contentsGravity == kCAGravityResizeAspectFill");
  prism_macos_host_stats_t cg_st = prism_macos_host_get_stats(cg_host);
  CHECK(cg_st.video_iosurface_fallback_frames >= 1, "m03_mat: fallback frame counter incremented");
  CHECK_EQ_I32(cg_st.image_cg_alloc_count, 0, "m03_mat: zero CGImage allocs on fallback path");
  cg_layer = nil;
  CHECK_EQ_I32((int32_t)prism_macos_host_destroy(cg_host, NULL, NULL), 0, "m03_mat: CG destroy clean");
  CHECK_EQ_I32(prism_macos_video_global_slot_live_count(), 0, "m03_mat: CG post-destroy slots == 0");
  CHECK_EQ_I32(prism_macos_video_global_buffer_live_count(), 0, "m03_mat: CG post-destroy buffers == 0");

  /* 2. AUTO host: forced IOSurface fallback toggle 0 -> 1 -> 0, 1x -> 2x -> 1x DPI & surface loss recovery. */
  prism_macos_host_config_t cfg = prism_macos_host_default_config(PRISM_APP_KIND_COUNTER);
  cfg.use_sandwich_probe = 1;
  cfg.enable_split_overlay_plane = 1;
  cfg.enable_native_slots = 1;
  cfg.logical_width = 480.0;
  cfg.logical_height = 240.0;
  cfg.scale_factor = 1.0;
  prism_macos_host_t *host = prism_macos_host_create(&cfg);
  CHECK(host != NULL, "m03_mat: create AUTO host");
  CHECK_EQ_I32(prism_macos_host_render_frame(host), PRISM_OK, "m03_mat: AUTO render 0");
  CHECK_EQ_I32(
      prism_macos_host_submit_video_nv12(host, 2, 64, 48, y_small, 64, uv_small, 64, 0),
      PRISM_OK,
      "m03_mat: AUTO initial Metal submit");
  CHECK_EQ_I32(prism_macos_host_get_video_slot_info(host, 2, &info), PRISM_OK, "m03_mat: AUTO info 1");
  CHECK_EQ_I32(info.using_metal, 1, "m03_mat: initially Metal");

  CHECK_EQ_I32(prism_macos_host_set_video_force_iosurface_fallback_for_test(host, 1),
               PRISM_OK, "m03_mat: force fallback = 1");
  CHECK_EQ_I32(
      prism_macos_host_submit_video_nv12(host, 2, 64, 48, y_small, 64, uv_small, 64, 1),
      PRISM_OK,
      "m03_mat: submit under forced fallback");
  CHECK_EQ_I32(prism_macos_host_get_video_slot_info(host, 2, &info), PRISM_OK, "m03_mat: forced fallback info");
  CHECK_EQ_I32(info.using_metal, 0, "m03_mat: forced fallback using_metal == 0");
  CHECK_EQ_I32(prism_macos_video_global_layer_live_count(), 1, "m03_mat: Metal->fallback layer swap no leak");

  CHECK_EQ_I32(prism_macos_host_set_video_force_iosurface_fallback_for_test(host, 0),
               PRISM_OK, "m03_mat: force fallback = 0");
  CHECK_EQ_I32(
      prism_macos_host_submit_video_nv12(host, 2, 64, 48, y_small, 64, uv_small, 64, 0),
      PRISM_OK,
      "m03_mat: submit back to Metal");
  CHECK_EQ_I32(prism_macos_host_get_video_slot_info(host, 2, &info), PRISM_OK, "m03_mat: back to Metal info");
  CHECK_EQ_I32(info.using_metal, 1, "m03_mat: restored using_metal == 1");
  CHECK_EQ_I32(prism_macos_video_global_layer_live_count(), 1, "m03_mat: fallback->Metal layer swap no leak");

  /* 1x -> 2x -> 1x DPI hot switch rescales render dimensions & CAMetalLayer contentsScale/drawableSize. */
  CHECK_EQ_I32(prism_macos_host_trigger_backing_scale_change(host, 2.0), PRISM_OK, "m03_mat: DPI -> 2x");
  CHECK_EQ_I32(prism_macos_host_get_video_slot_info(host, 2, &info), PRISM_OK, "m03_mat: info @ 2x");
  CHECK_EQ_I32(info.render_width, 320, "m03_mat: 2x DPI render_width == 320");
  CHECK_EQ_I32(info.render_height, 200, "m03_mat: 2x DPI render_height == 200");
  CALayer *ml = prism_macos_host_get_video_slot_layer(host, 2);
  CHECK(ml != nil && fabs(ml.contentsScale - 2.0) < 0.01, "m03_mat: layer contentsScale == 2.0");
  uint8_t *rgba2x = (uint8_t *)calloc(1, 320u * 200u * 4u);
  CHECK(rgba2x != NULL, "m03_mat: alloc 2x readback");
  int32_t rw = 0, rh = 0;
  CHECK_EQ_I32(prism_macos_host_read_video_slot_pixels(host, 2, rgba2x, 320u * 200u * 4u, &rw, &rh),
               PRISM_OK, "m03_mat: read pixels @ 2x");
  CHECK_EQ_I32(rw, 320, "m03_mat: 2x rw == 320");
  CHECK_EQ_I32(rh, 200, "m03_mat: 2x rh == 200");
  CHECK(rgba2x[(100 * rw + 160) * 4 + 1] >= 245 && rgba2x[(100 * rw + 160) * 4 + 0] <= 10,
        "m03_mat: 2x pixel green accurate");
  free(rgba2x);

  /* Surface loss + recovery + split_overlay_plane toggle keeps video slot alive and functional. */
  ml = nil;
  CHECK_EQ_I32(prism_macos_host_inject_surface_loss(host), PRISM_OK, "m03_mat: inject surface loss");
  CHECK_EQ_I32(prism_macos_host_recover_surface(host), PRISM_OK, "m03_mat: recover surface");
  CHECK_EQ_I32(prism_macos_host_set_split_overlay_plane(host, 0), PRISM_OK, "m03_mat: split overlay 1->0");
  CHECK_EQ_I32(prism_macos_host_set_split_overlay_plane(host, 1), PRISM_OK, "m03_mat: split overlay 0->1");
  CHECK_EQ_I32(prism_macos_host_render_frame(host), PRISM_OK, "m03_mat: render after split toggle");
  CHECK_EQ_I32(prism_macos_host_trigger_backing_scale_change(host, 1.0), PRISM_OK, "m03_mat: DPI -> 1x");
  CHECK_EQ_I32(prism_macos_host_get_video_slot_info(host, 2, &info), PRISM_OK, "m03_mat: info @ 1x");
  CHECK_EQ_I32(info.render_width, 160, "m03_mat: restored 1x render_width == 160");

  /* Invalid arguments & boundary rejection matrix. */
  CHECK_EQ_I32(prism_macos_host_submit_video_nv12(NULL, 2, 64, 48, y_small, 64, uv_small, 64, 0),
               PRISM_ERR_INVALID_ARG, "m03_mat: reject NULL host");
  CHECK_EQ_I32(prism_macos_host_submit_video_nv12(host, 0, 64, 48, y_small, 64, uv_small, 64, 0),
               PRISM_ERR_INVALID_ARG, "m03_mat: reject slot_id == 0");
  CHECK_EQ_I32(prism_macos_host_submit_video_nv12(host, -3, 64, 48, y_small, 64, uv_small, 64, 0),
               PRISM_ERR_INVALID_ARG, "m03_mat: reject negative slot_id");
  CHECK_EQ_I32(prism_macos_host_submit_video_nv12(host, 2, 63, 48, y_small, 64, uv_small, 64, 0),
               PRISM_ERR_INVALID_ARG, "m03_mat: reject odd width");
  CHECK_EQ_I32(prism_macos_host_submit_video_nv12(host, 2, 64, 47, y_small, 64, uv_small, 64, 0),
               PRISM_ERR_INVALID_ARG, "m03_mat: reject odd height");
  CHECK_EQ_I32(prism_macos_host_submit_video_nv12(host, 2, 0, 48, y_small, 64, uv_small, 64, 0),
               PRISM_ERR_INVALID_ARG, "m03_mat: reject zero width");
  CHECK_EQ_I32(prism_macos_host_submit_video_nv12(host, 2, 64, 48, NULL, 64, uv_small, 64, 0),
               PRISM_ERR_INVALID_ARG, "m03_mat: reject NULL y_plane");
  CHECK_EQ_I32(prism_macos_host_submit_video_nv12(host, 2, 64, 48, y_small, 64, NULL, 64, 0),
               PRISM_ERR_INVALID_ARG, "m03_mat: reject NULL uv_plane");
  CHECK_EQ_I32(prism_macos_host_submit_video_nv12(host, 2, 64, 48, y_small, 32, uv_small, 64, 0),
               PRISM_ERR_INVALID_ARG, "m03_mat: reject y_stride < width");
  CHECK_EQ_I32(prism_macos_host_submit_video_nv12(host, 2, 64, 48, y_small, 64, uv_small, 32, 0),
               PRISM_ERR_INVALID_ARG, "m03_mat: reject uv_stride < width");
  CHECK_EQ_I32(prism_macos_host_submit_video_cvpixelbuffer(host, 2, NULL),
               PRISM_ERR_INVALID_ARG, "m03_mat: reject NULL CVPixelBufferRef");
  CHECK_EQ_I32(prism_macos_host_set_video_contents_gravity(host, 2, (prism_macos_video_gravity_t)99),
               PRISM_ERR_INVALID_ARG, "m03_mat: reject invalid gravity enum");
  CHECK_EQ_I32(prism_macos_host_get_video_contents_gravity(host, 2, NULL),
               PRISM_ERR_INVALID_ARG, "m03_mat: reject NULL out_gravity");
  uint8_t tiny[16];
  CHECK_EQ_I32(prism_macos_host_read_video_slot_pixels(host, 2, tiny, sizeof(tiny), &rw, &rh),
               PRISM_ERR_BUFFER_TOO_SMALL, "m03_mat: reject too-small pixel buffer");
  CHECK_EQ_I32(prism_macos_host_read_video_slot_pixels(host, 777, tiny, sizeof(tiny), &rw, &rh),
               PRISM_ERR_NOT_AVAILABLE, "m03_mat: reject empty slot readback");

  /* Reject non-IOSurface CVPixelBufferRef and unsupported pixel format (24RGB). */
  CVPixelBufferRef non_io_pb = m03_create_iosurface_bgra_pixel_buffer(32, 32, 10, 20, 30, 255, 0);
  if (non_io_pb != NULL) {
    if (CVPixelBufferGetIOSurface(non_io_pb) == NULL) {
      CHECK_EQ_I32(prism_macos_host_submit_video_cvpixelbuffer(host, 2, non_io_pb),
                   PRISM_ERR_INVALID_ARG, "m03_mat: reject non-IOSurface CVPixelBufferRef");
    }
    CVPixelBufferRelease(non_io_pb);
  }
  CVPixelBufferRef rgb24_pb = NULL;
  NSDictionary *io_attrs = @{(id)kCVPixelBufferIOSurfacePropertiesKey: @{}};
  if (CVPixelBufferCreate(kCFAllocatorDefault, 32, 32, kCVPixelFormatType_24RGB,
                          (__bridge CFDictionaryRef)io_attrs, &rgb24_pb) == kCVReturnSuccess &&
      rgb24_pb != NULL) {
    CHECK_EQ_I32(prism_macos_host_submit_video_cvpixelbuffer(host, 2, rgb24_pb),
                 PRISM_ERR_INVALID_ARG, "m03_mat: reject unsupported 24RGB pixel format");
    CVPixelBufferRelease(rgb24_pb);
  }

  /* Post-CLOSE immediate teardown & subsequent submit rejection. */
  prism_host_event_t ev_close = prism_event_close();
  CHECK_EQ_I32(prism_macos_host_dispatch_event(host, &ev_close), PRISM_OK, "m03_mat: dispatch CLOSE");
  CHECK_EQ_I32(prism_macos_video_global_slot_live_count(), 0, "m03_mat: CLOSE immediately clears video slots");
  CHECK_EQ_I32(prism_macos_video_global_pool_live_count(), 0, "m03_mat: CLOSE immediately clears video pools");
  CHECK_EQ_I32(prism_macos_video_global_buffer_live_count(), 0, "m03_mat: CLOSE immediately clears video buffers");
  CHECK_EQ_I32(
      prism_macos_host_submit_video_nv12(host, 2, 64, 48, y_small, 64, uv_small, 64, 0),
      PRISM_ERR_STALE_WINDOW,
      "m03_mat: post-CLOSE submit returns PRISM_ERR_STALE_WINDOW");
  CHECK_EQ_I32((int32_t)prism_macos_host_destroy(host, NULL, NULL), 0, "m03_mat: AUTO destroy clean");

  /* 3. Unrendered direct destroy (submit before render_frame) & deferred staged destroy. */
  prism_macos_host_t *unrendered = prism_macos_host_create(&cfg);
  CHECK(unrendered != NULL, "m03_mat: create unrendered host");
  CHECK_EQ_I32(
      prism_macos_host_set_video_contents_gravity(unrendered, 2, PRISM_MACOS_VIDEO_GRAVITY_RESIZE),
      PRISM_OK, "m03_mat: set gravity before submit");
  CHECK_EQ_I32(
      prism_macos_host_submit_video_nv12(unrendered, 2, 64, 48, y_small, 64, uv_small, 64, 0),
      PRISM_OK, "m03_mat: submit before any render_frame");
  CHECK_EQ_I32((int32_t)prism_macos_host_destroy(unrendered, NULL, NULL), 0, "m03_mat: unrendered destroy clean");

  prism_macos_host_t *deferred = prism_macos_host_create(&cfg);
  CHECK(deferred != NULL, "m03_mat: create deferred host");
  prism_macos_host_set_defer_commit(deferred, 1);
  CHECK_EQ_I32(prism_macos_host_render_frame(deferred), PRISM_OK, "m03_mat: deferred staged frame");
  CHECK_EQ_I32(
      prism_macos_host_submit_video_nv12(deferred, 2, 64, 48, y_small, 64, uv_small, 64, 1),
      PRISM_OK, "m03_mat: submit during deferred staged frame");
  CHECK_EQ_I32((int32_t)prism_macos_host_destroy(deferred, NULL, NULL), 0, "m03_mat: deferred destroy clean");

  CHECK_EQ_I32(prism_macos_video_global_slot_live_count(), 0, "m03_mat: all video_slots_live == 0");
  CHECK_EQ_I32(prism_macos_video_global_pool_live_count(), 0, "m03_mat: all video_pools_live == 0");
  CHECK_EQ_I32(prism_macos_video_global_buffer_live_count(), 0, "m03_mat: all video_buffers_live == 0");
  CHECK_EQ_I32(prism_macos_video_global_layer_live_count(), 0, "m03_mat: all video_layers_live == 0");
  CHECK_EQ_I32(prism_macos_video_global_metal_tex_cache_live_count(), 0, "m03_mat: all metal_tex_cache_live == 0");
  CHECK_EQ_I32(prism_macos_host_global_slot_clip_view_live_count(), 0, "m03_mat: all clip views == 0");
  printf("  [ok] m03_macos_video_iosurface_fallback_dpi_resize_defer_and_invalid_args (cg_fallback+toggle+2x_dpi+loss+split_toggle+unrendered+deferred+CLOSE+invalid=OK)\n");
  }
}

static void test_m03_macos_video_endurance_200_rounds_dynamic_slots_and_zero_leak(void) {
  g_tests_run += 1;
  prism_macos_host_config_t cfg = prism_macos_host_default_config(PRISM_APP_KIND_COUNTER);
  cfg.use_sandwich_probe = 1;
  cfg.enable_split_overlay_plane = 1;
  cfg.enable_native_slots = 1;
  cfg.logical_width = 480.0;
  cfg.logical_height = 240.0;
  cfg.scale_factor = 1.0;
  cfg.requested_backend = PRISM_MACOS_BACKEND_AUTO;

  prism_macos_host_t *host = prism_macos_host_create(&cfg);
  CHECK(host != NULL, "m03_endur: create host");
  CHECK_EQ_I32(prism_macos_host_render_frame(host), PRISM_OK, "m03_endur: render frame 0");

  const int32_t max_w = 160;
  const int32_t max_h = 100;
  uint8_t *y_buf = (uint8_t *)malloc((size_t)max_w * (size_t)max_h);
  uint8_t *uv_buf = (uint8_t *)malloc((size_t)max_w * (size_t)(max_h / 2));
  uint8_t *read_buf = (uint8_t *)calloc(1, (size_t)max_w * (size_t)max_h * 4u);
  CHECK(y_buf != NULL && uv_buf != NULL && read_buf != NULL, "m03_endur: alloc buffers");

  uint64_t rss_warmup = 0;
  uint64_t rss_final = 0;
  int32_t total_frames = 0;

  for (int32_t round = 1; round <= 200; round++) {
    @autoreleasepool {
      /* Alternate resolutions & 420v/420f on persistent VideoSurface slot 2. */
      int32_t full_range = (round & 1);
      int32_t w2 = ((round % 3) == 0) ? 160 : (((round % 3) == 1) ? 128 : 64);
      int32_t h2 = ((round % 3) == 0) ? 100 : (((round % 3) == 1) ? 64 : 48);
      uint8_t yv = 0, uv = 0, vv = 0;
      if ((round % 2) == 0) {
        m03_rgb_to_nv12_bt709(255, 0, 0, full_range, &yv, &uv, &vv);
      } else {
        m03_rgb_to_nv12_bt709(0, 255, 0, full_range, &yv, &uv, &vv);
      }
      m03_fill_nv12_solid_padded(y_buf, w2, uv_buf, w2, w2, h2, yv, uv, vv);
      CHECK_EQ_I32(
          prism_macos_host_submit_video_nv12(host, 2, w2, h2, y_buf, w2, uv_buf, w2, full_range),
          PRISM_OK,
          "m03_endur: submit slot 2 NV12");
      total_frames += 1;

      /* Dynamically mount slot_id = 100 + round via StepStressSlot (cmd 977). */
      prism_host_event_t ev_step = prism_event_menu_command(977, PRISM_MENU_COMMAND_SOURCE_MENU);
      CHECK_EQ_I32(prism_macos_host_dispatch_event(host, &ev_step), PRISM_OK, "m03_endur: mount dynamic slot");
      int32_t dyn_slot_id = 100 + round;
      if ((round % 4) == 0) {
        CVPixelBufferRef pb = m03_create_iosurface_bgra_pixel_buffer(80, 30, 12, 180, 240, 255, 1);
        CHECK(pb != NULL, "m03_endur: create dynamic BGRA CVPixelBuffer");
        CHECK_EQ_I32(prism_macos_host_submit_video_cvpixelbuffer(host, dyn_slot_id, pb),
                     PRISM_OK, "m03_endur: submit dynamic BGRA");
        CVPixelBufferRelease(pb);
      } else {
        m03_fill_nv12_solid_padded(y_buf, 80, uv_buf, 80, 80, 30, yv, uv, vv);
        CHECK_EQ_I32(
            prism_macos_host_submit_video_nv12(host, dyn_slot_id, 80, 30, y_buf, 80, uv_buf, 80, full_range),
            PRISM_OK,
            "m03_endur: submit dynamic NV12");
      }
      total_frames += 1;

      if ((round % 50) == 0) {
        int32_t rw = 0, rh = 0;
        CHECK_EQ_I32(
            prism_macos_host_read_video_slot_pixels(host, 2, read_buf, (size_t)max_w * (size_t)max_h * 4u, &rw, &rh),
            PRISM_OK,
            "m03_endur: periodic slot 2 readback");
        CHECK(read_buf[(50 * rw + 80) * 4 + 0] >= 245 && read_buf[(50 * rw + 80) * 4 + 1] <= 10,
              "m03_endur: periodic even-round red pixel accurate");
      }

      /* Dynamically unmount slot_id = 100 + round -> must immediately release video slot, pool, buffer & clip view. */
      CHECK_EQ_I32(prism_macos_host_dispatch_event(host, &ev_step), PRISM_OK, "m03_endur: unmount dynamic slot");
      CHECK_EQ_I32(prism_macos_video_global_slot_live_count(), 1,
                   "m03_endur: unmounted dynamic video slot immediately freed");
      CHECK_EQ_I32(prism_macos_video_global_buffer_live_count(), 1,
                   "m03_endur: unmounted dynamic video buffer immediately freed");
      CHECK_EQ_I32(prism_macos_video_global_pool_live_count(), 1,
                   "m03_endur: unmounted dynamic video pool immediately freed");
      CHECK_EQ_I32(prism_macos_video_global_layer_live_count(), 1,
                   "m03_endur: unmounted dynamic video layer immediately freed");

      if (round == 20) {
        rss_warmup = macos_sample_process_rss_bytes();
      }
    }
  }
  rss_final = macos_sample_process_rss_bytes();

  prism_macos_host_stats_t pre_st = prism_macos_host_get_stats(host);
  CHECK_EQ_I32(pre_st.image_cg_alloc_count, 0, "m03_endur: zero CGImage allocations across 200 rounds");
  CHECK_EQ_I32(pre_st.reentrancy_errors, 0, "m03_endur: zero reentrancy errors across 200 rounds");
  CHECK_EQ_I32(pre_st.nswindow_is_visible, 0, "m03_endur: HEADLESS stayed invisible across 200 rounds");
  int32_t pool_recreates = pre_st.video_pool_recreates;

  free(read_buf);
  free(y_buf);
  free(uv_buf);

  prism_session_diagnostics_t diag;
  prism_macos_host_stats_t final_st;
  size_t leaked = prism_macos_host_destroy(host, &diag, &final_st);
  CHECK_EQ_I32((int32_t)leaked, 0, "m03_endur: text pool leaked == 0");
  CHECK_EQ_I32(diag.is_strictly_clean, 1, "m03_endur: is_strictly_clean == 1");
  CHECK_EQ_I32(prism_bridge_runtime_is_clean(), 1, "m03_endur: runtime_is_clean == 1");
  CHECK_EQ_I32(prism_macos_video_global_slot_live_count(), 0, "m03_endur: video_slots_live == 0");
  CHECK_EQ_I32(prism_macos_video_global_pool_live_count(), 0, "m03_endur: video_pools_live == 0");
  CHECK_EQ_I32(prism_macos_video_global_buffer_live_count(), 0, "m03_endur: video_buffers_live == 0");
  CHECK_EQ_I32(prism_macos_video_global_layer_live_count(), 0, "m03_endur: video_layers_live == 0");
  CHECK_EQ_I32(prism_macos_video_global_metal_tex_cache_live_count(), 0, "m03_endur: metal_tex_cache_live == 0");
  CHECK_EQ_I32(prism_macos_host_global_slot_clip_view_live_count(), 0, "m03_endur: slot_clip_views_global_live == 0");
  CHECK_EQ_I32(prism_macos_host_global_child_popup_live_count(), 0, "m03_endur: child_popups_global_live == 0");
  CHECK_EQ_I32(prism_macos_text_global_live_count(), 0, "m03_endur: ct_live == 0");
  CHECK_EQ_I32(prism_macos_text_global_retain_anomalies(), 0, "m03_endur: ct_retain_anomalies == 0");
  CHECK_EQ_I32(prism_macos_host_global_image_live_count(), 0, "m03_endur: image_live == 0");
  CHECK_EQ_I32(prism_macos_host_global_cg_image_live_count(), 0, "m03_endur: cg_image_live == 0");
  CHECK_EQ_I32(prism_macos_a11y_live_element_count(), 0, "m03_endur: a11y_live == 0");
  CHECK_EQ_I32(prism_macos_menu_live_object_count(), 0, "m03_endur: menu_live == 0");

  long long rss_delta_kb =
      (rss_final >= rss_warmup) ? (long long)((rss_final - rss_warmup) / 1024ULL)
                                : -(long long)((rss_warmup - rss_final) / 1024ULL);
  /* Bounded RSS steady state (< 64 MiB growth over 180 post-warmup rounds of GPU video frames). */
  CHECK(rss_delta_kb < 65536LL, "m03_endur: RSS growth bounded (< 64 MiB)");
  printf("VIDEO_ENDURANCE_200_PASS rounds=200 frames=%d pool_recreates=%d video_slots_live=0 video_pools_live=0 video_buffers_live=0 video_layers_live=0 cg_image_live=0 runtime_clean=1 rss_delta_kb=%lld\n",
         total_frames,
         pool_recreates,
         rss_delta_kb);
}

/* ---- Q-02 M-04.1 (DEF-04): Dual overlapping top-level windows outside-click ownership ---- */

static void test_m04_def04_macos_overlapping_windows_outside_click_ownership(void) {
  g_tests_run += 1;
  @autoreleasepool {
    prism_macos_host_config_t cfg = prism_macos_host_default_config(PRISM_APP_KIND_COUNTER);
    cfg.use_sandwich_probe = 1;
    cfg.enable_split_overlay_plane = 1;
    cfg.enable_native_slots = 1;
    cfg.logical_width = 480.0;
    cfg.logical_height = 360.0;
    cfg.scale_factor = 1.0;

    prism_macos_host_t *hostA = prism_macos_host_create(&cfg);
    prism_macos_host_t *hostB = prism_macos_host_create(&cfg);
    CHECK(hostA != NULL && hostB != NULL, "def04: create hostA and hostB");

    /* Place hostA and hostB at the SAME screen origin so their frames and anchor/popup rects overlap. */
    CHECK_EQ_I32(prism_macos_host_set_window_origin(hostA, 200.0, 260.0), PRISM_OK, "def04: origin hostA");
    CHECK_EQ_I32(prism_macos_host_set_window_origin(hostB, 200.0, 200.0), PRISM_OK, "def04: origin hostB");
    CHECK_EQ_I32(prism_macos_host_render_frame(hostA), PRISM_OK, "def04: render hostA");
    CHECK_EQ_I32(prism_macos_host_render_frame(hostB), PRISM_OK, "def04: render hostB");

    m02_dismiss_obs_rec_t obsA;
    memset(&obsA, 0, sizeof(obsA));
    prism_macos_host_set_child_popup_dismiss_observer(hostA, m02_test_dismiss_observer, &obsA);

    /* Register anchor rect on hostA covering logical (12, 12, 240, 36) and open child popup 1 (20, 300, 200, 120). */
    CHECK_EQ_I32(prism_macos_host_set_child_popup_anchor_rect(hostA, 1, 12.0, 12.0, 240.0, 36.0),
                 PRISM_OK, "def04: set hostA anchor rect");
    prism_host_event_t ev_open1 = prism_event_menu_command(979, PRISM_MENU_COMMAND_SOURCE_MENU);
    CHECK_EQ_I32(prism_macos_host_dispatch_event(hostA, &ev_open1), PRISM_OK, "def04: open hostA popup 1");
    CHECK_EQ_I32(prism_macos_host_child_popup_is_visible(hostA, 1), 1, "def04: hostA popup 1 visible");

    prism_rect_t screenA, screenB, popupA_screen;
    CHECK_EQ_I32(prism_macos_host_get_window_content_screen_rect(hostA, &screenA), PRISM_OK, "def04: rect A");
    CHECK_EQ_I32(prism_macos_host_get_window_content_screen_rect(hostB, &screenB), PRISM_OK, "def04: rect B");
    CHECK_EQ_I32(prism_macos_host_get_child_popup_screen_rect(hostA, 1, &popupA_screen), PRISM_OK,
                 "def04: popup A screen rect");

    /* 1. Sanity: clicking hostA's own anchor rect (ev_win == hostA->window) MUST stay exempt. */
    CHECK_EQ_I32(prism_macos_host_send_window_mouse_down(hostA, 60.0, 24.0, PRISM_MOUSE_BUTTON_LEFT, 1, 0),
                 PRISM_OK, "def04: click hostA own anchor");
    CHECK_EQ_I32(prism_macos_host_child_popup_is_visible(hostA, 1), 1,
                 "def04: hostA own anchor click remains exempt");
    CHECK_EQ_I32(obsA.count, 0, "def04: observer count == 0 after own anchor click");

    /* 2. Sanity: clicking hostA's own child NSPanel (ev_win == rec.panel) MUST stay exempt. */
    CHECK_EQ_I32(prism_macos_host_send_screen_mouse_down(
                     hostA, popupA_screen.x + 50.0, popupA_screen.y + 40.0,
                     PRISM_MOUSE_BUTTON_LEFT, 1, 0),
                 PRISM_OK, "def04: click hostA own popup");
    CHECK_EQ_I32(prism_macos_host_child_popup_is_visible(hostA, 1), 1,
                 "def04: hostA own popup click remains exempt");
    CHECK_EQ_I32(obsA.count, 0, "def04: observer count == 0 after own popup click");

    /*
     * 3. Click on hostB (ev_win == hostB->window) at a screen coordinate that overlaps
     *    hostA's registered anchor rect!
     *    hostA anchor logical (60, 24) => screen (screenA.x + 60, screenA.y + 360 - 24).
     *    Convert that screen point into hostB logical coordinates so [event window] == hostB->window.
     */
    double anchor_sx = screenA.x + 60.0;
    double anchor_sy = screenA.y + (360.0 - 24.0);
    /* Position hostB so (anchor_sx, anchor_sy) is strictly inside hostB's content area. */
    CHECK_EQ_I32(prism_macos_host_set_window_origin(hostB, 200.0, 260.0), PRISM_OK,
                 "def04: align hostB over hostA anchor");
    CHECK_EQ_I32(prism_macos_host_get_window_content_screen_rect(hostB, &screenB), PRISM_OK,
                 "def04: updated rect B over anchor");
    double b_lx_anchor = anchor_sx - screenB.x;
    double b_ly_anchor = 360.0 - (anchor_sy - screenB.y);
    CHECK(b_lx_anchor >= 0.0 && b_lx_anchor <= 480.0 && b_ly_anchor >= 0.0 && b_ly_anchor <= 360.0,
          "def04: anchor overlap point inside hostB");

    CHECK_EQ_I32(prism_macos_host_send_window_mouse_down(
                     hostB, b_lx_anchor, b_ly_anchor, PRISM_MOUSE_BUTTON_LEFT, 1, 0),
                 PRISM_OK, "def04: click hostB overlapping hostA anchor");
    CHECK_EQ_I32(prism_macos_host_child_popup_is_visible(hostA, 1), 0,
                 "def04: clicking hostB over hostA anchor MUST dismiss hostA popup 1");
    CHECK_EQ_I32(obsA.count, 1, "def04: observer fired once on hostB click over anchor");

    /*
     * 4. Re-open hostA popup 1, position hostB so its content overlaps hostA's child NSPanel
     *    screen rect, and click hostB (ev_win == hostB->window) at a point inside popupA_screen!
     */
    CHECK_EQ_I32(prism_macos_host_dispatch_event(hostA, &ev_open1), PRISM_OK, "def04: reopen hostA popup 1");
    CHECK_EQ_I32(prism_macos_host_child_popup_is_visible(hostA, 1), 1, "def04: hostA popup 1 reopened");
    CHECK_EQ_I32(prism_macos_host_get_child_popup_screen_rect(hostA, 1, &popupA_screen), PRISM_OK,
                 "def04: popup A screen rect 2");
    CHECK_EQ_I32(prism_macos_host_set_window_origin(hostB, popupA_screen.x - 10.0, popupA_screen.y - 10.0),
                 PRISM_OK, "def04: align hostB over hostA popup");
    CHECK_EQ_I32(prism_macos_host_get_window_content_screen_rect(hostB, &screenB), PRISM_OK,
                 "def04: updated rect B over popup");
    double pop_sx = popupA_screen.x + 50.0;
    double pop_sy = popupA_screen.y + 40.0;
    double b_lx_pop = pop_sx - screenB.x;
    double b_ly_pop = 360.0 - (pop_sy - screenB.y);
    CHECK(b_lx_pop >= 0.0 && b_lx_pop <= 480.0 && b_ly_pop >= 0.0 && b_ly_pop <= 360.0,
          "def04: popup overlap point inside hostB");

    CHECK_EQ_I32(prism_macos_host_send_window_mouse_down(
                     hostB, b_lx_pop, b_ly_pop, PRISM_MOUSE_BUTTON_LEFT, 1, 0),
                 PRISM_OK, "def04: click hostB overlapping hostA popup");
    CHECK_EQ_I32(prism_macos_host_child_popup_is_visible(hostA, 1), 0,
                 "def04: clicking hostB over hostA popup MUST dismiss hostA popup 1");
    CHECK_EQ_I32(obsA.count, 2, "def04: observer fired twice after hostB click over popup");

    prism_session_diagnostics_t diagA, diagB;
    prism_macos_host_stats_t fstatsA, fstatsB;
    CHECK_EQ_I32((int32_t)prism_macos_host_destroy(hostB, &diagB, &fstatsB), 0, "def04: destroy hostB clean");
    CHECK_EQ_I32((int32_t)prism_macos_host_destroy(hostA, &diagA, &fstatsA), 0, "def04: destroy hostA clean");
    CHECK_EQ_I32(diagA.is_strictly_clean, 1, "def04: runtime strictly clean after both windows destroyed");
    CHECK_EQ_I32(prism_bridge_runtime_is_clean(), 1, "def04: bridge runtime clean");
  }
  CHECK_EQ_I32(prism_macos_host_global_child_popup_live_count(), 0, "def04: global child_popups == 0");
  printf("  [ok] m04_def04_macos_overlapping_windows_outside_click_ownership (anchor_overlap_dismiss=1, popup_overlap_dismiss=1)\n");
}

/* ---- Q-02 M-04.1 (REQ-04, D-05): prism_macos_app_t multi-window, pthread wake, CloseRequested & hooks ---- */

typedef struct m04_wake_burst_ctx {
  uint64_t target_handle;
  int32_t delay_ms;
  int32_t burst_count;
  _Atomic int32_t calls_completed;
} m04_wake_burst_ctx_t;

static void *m04_wake_burst_thread(void *arg) {
  m04_wake_burst_ctx_t *ctx = (m04_wake_burst_ctx_t *)arg;
  if (ctx->delay_ms > 0) {
    usleep((useconds_t)(ctx->delay_ms * 1000));
  }
  for (int32_t i = 0; i < ctx->burst_count; i++) {
    (void)prism_bridge_request_frame(ctx->target_handle);
    atomic_fetch_add(&ctx->calls_completed, 1);
  }
  return NULL;
}

typedef struct m04_wake_hammer_ctx {
  uint64_t target_handle;
  _Atomic int32_t *stop_flag;
  _Atomic int32_t calls_completed;
} m04_wake_hammer_ctx_t;

static void *m04_wake_hammer_thread(void *arg) {
  m04_wake_hammer_ctx_t *ctx = (m04_wake_hammer_ctx_t *)arg;
  while (atomic_load_explicit(ctx->stop_flag, memory_order_acquire) == 0) {
    (void)prism_bridge_request_frame(ctx->target_handle);
    atomic_fetch_add(&ctx->calls_completed, 1);
  }
  return NULL;
}

typedef struct m04_tick_obs {
  int32_t pre_count;
  int32_t post_count;
  int32_t order_errors;
  int32_t in_bracket;
  prism_macos_host_t *stop_when_host_commits_gt;
  int32_t stop_commit_threshold;
} m04_tick_obs_t;

static void m04_pre_tick_cb(void *ud, prism_macos_app_t *app) {
  (void)app;
  m04_tick_obs_t *o = (m04_tick_obs_t *)ud;
  if (o->in_bracket != 0) {
    o->order_errors += 1;
  }
  o->in_bracket = 1;
  o->pre_count += 1;
}

static void m04_post_tick_cb(void *ud, prism_macos_app_t *app) {
  m04_tick_obs_t *o = (m04_tick_obs_t *)ud;
  if (o->in_bracket != 1) {
    o->order_errors += 1;
  }
  o->in_bracket = 0;
  o->post_count += 1;
  if (o->stop_when_host_commits_gt != NULL &&
      !prism_macos_host_is_closed_or_destroyed(o->stop_when_host_commits_gt)) {
    prism_macos_host_stats_t st = prism_macos_host_get_stats(o->stop_when_host_commits_gt);
    if (st.commit_calls > o->stop_commit_threshold) {
      (void)prism_macos_app_stop(app);
    }
  }
}

typedef struct m04_terminate_obs {
  prism_macos_terminate_reply_t next_reply;
  int32_t calls;
} m04_terminate_obs_t;

static prism_macos_terminate_reply_t m04_terminate_cb(void *ud, prism_macos_app_t *app) {
  (void)app;
  m04_terminate_obs_t *o = (m04_terminate_obs_t *)ud;
  o->calls += 1;
  return o->next_reply;
}

static void test_m04_macos_app_pthread_wake_0hz_idle_targeted_and_close_race(void) {
  g_tests_run += 1;
  @autoreleasepool {
    prism_macos_app_config_t acfg = prism_macos_app_default_config();
    CHECK_EQ_I32(acfg.window_mode, PRISM_MACOS_WINDOW_MODE_HEADLESS, "m04_wake: default HEADLESS");
    prism_macos_app_t *app = prism_macos_app_create(&acfg);
    CHECK(app != NULL, "m04_wake: create app");
    CHECK_EQ_I32(prism_macos_app_global_live_count(), 1, "m04_wake: app global live == 1");

    prism_macos_host_config_t wcfg = prism_macos_host_default_config(PRISM_APP_KIND_COUNTER);
    wcfg.logical_width = 400.0;
    wcfg.logical_height = 300.0;
    prism_macos_host_t *winA = prism_macos_app_create_window(app, &wcfg);
    prism_macos_host_t *winB = prism_macos_app_create_window(app, &wcfg);
    CHECK(winA != NULL && winB != NULL, "m04_wake: created winA & winB");
    CHECK_EQ_I32(prism_macos_app_window_count(app), 2, "m04_wake: window_count == 2");
    CHECK_EQ_I32(prism_macos_host_render_frame(winA), PRISM_OK, "m04_wake: winA frame 0");
    CHECK_EQ_I32(prism_macos_host_render_frame(winB), PRISM_OK, "m04_wake: winB frame 0");

    /* Confirm both windows are at 0Hz idle and strictly invisible (HEADLESS). */
    prism_macos_host_stats_t stA0 = prism_macos_host_get_stats(winA);
    prism_macos_host_stats_t stB0 = prism_macos_host_get_stats(winB);
    CHECK_EQ_I32(stA0.nswindow_is_visible, 0, "m04_wake: winA HEADLESS invisible");
    CHECK_EQ_I32(stB0.nswindow_is_visible, 0, "m04_wake: winB HEADLESS invisible");
    CHECK_EQ_I32(stA0.has_active_timers, 0, "m04_wake: winA 0Hz idle");
    CHECK_EQ_I32(stB0.has_active_timers, 0, "m04_wake: winB 0Hz idle");

    m04_tick_obs_t tobs;
    memset(&tobs, 0, sizeof(tobs));
    tobs.stop_when_host_commits_gt = winA;
    tobs.stop_commit_threshold = stA0.commit_calls;
    prism_macos_app_set_pump_hooks(app, m04_pre_tick_cb, m04_post_tick_cb, &tobs);

    /* 1. Background pthread bursts prism_request_frame(handleA) while RunLoop sleeps at 0Hz. */
    m04_wake_burst_ctx_t burstA;
    memset(&burstA, 0, sizeof(burstA));
    burstA.target_handle = prism_macos_host_get_window_handle(winA);
    burstA.delay_ms = 20;
    burstA.burst_count = 12;
    atomic_init(&burstA.calls_completed, 0);

    pthread_t thA;
    CHECK_EQ_I32(pthread_create(&thA, NULL, m04_wake_burst_thread, &burstA), 0,
                 "m04_wake: spawn background pthread A");
    CHECK_EQ_I32(prism_macos_app_run(app, 2000), PRISM_OK, "m04_wake: app_run returned cleanly");
    CHECK_EQ_I32(pthread_join(thA, NULL), 0, "m04_wake: join pthread A");

    prism_macos_host_stats_t stA1 = prism_macos_host_get_stats(winA);
    prism_macos_host_stats_t stB1 = prism_macos_host_get_stats(winB);
    prism_macos_app_stats_t ast1 = prism_macos_app_get_stats(app);
    CHECK_EQ_I32(ast1.run_loop_timed_out, 0, "m04_wake: exited via wake, not timeout");
    CHECK(stA1.commit_calls > stA0.commit_calls, "m04_wake: winA rendered woken frame from 0Hz idle");
    CHECK_EQ_I32(stB1.commit_calls, stB0.commit_calls, "m04_wake: winB stayed untouched (targeted wake)");
    CHECK(ast1.wake_signals_received >= 12, "m04_wake: received all 12 pthread wake signals");
    CHECK(ast1.wake_source_fires >= 1, "m04_wake: CFRunLoopSource fired >= 1");
    CHECK(ast1.wake_frames_rendered >= 1, "m04_wake: wake_frames_rendered >= 1");
    CHECK_EQ_I32(stA1.nswindow_is_visible, 0, "m04_wake: winA stayed invisible");
    CHECK_EQ_I32(stB1.nswindow_is_visible, 0, "m04_wake: winB stayed invisible");
    CHECK(tobs.pre_count >= 1 && tobs.pre_count == tobs.post_count, "m04_wake: RunLoop pre/post strictly paired");
    CHECK_EQ_I32(tobs.order_errors, 0, "m04_wake: RunLoop pre/post order clean");
    CHECK_EQ_I32(ast1.pre_tick_calls, ast1.post_tick_calls, "m04_wake: stats pre/post equal");

    /* 2. Broadcast wake (handle == 0ULL) from background pthread via pump_once wakes BOTH windows. */
    tobs.stop_when_host_commits_gt = NULL;
    m04_wake_burst_ctx_t burstAll;
    memset(&burstAll, 0, sizeof(burstAll));
    burstAll.target_handle = 0ULL;
    burstAll.delay_ms = 10;
    burstAll.burst_count = 3;
    atomic_init(&burstAll.calls_completed, 0);
    pthread_t thAll;
    CHECK_EQ_I32(pthread_create(&thAll, NULL, m04_wake_burst_thread, &burstAll), 0,
                 "m04_wake: spawn broadcast pthread");
    int32_t broadcast_rendered = 0;
    for (int attempt = 0; attempt < 20 && broadcast_rendered < 2; attempt++) {
      int32_t r = 0;
      CHECK_EQ_I32(prism_macos_app_pump_once(app, 50, &r), PRISM_OK, "m04_wake: pump_once broadcast");
      broadcast_rendered += r;
    }
    CHECK_EQ_I32(pthread_join(thAll, NULL), 0, "m04_wake: join broadcast pthread");
    CHECK(broadcast_rendered >= 2, "m04_wake: broadcast wake rendered both windows");
    CHECK(prism_macos_host_get_stats(winA).commit_calls > stA1.commit_calls, "m04_wake: winA got broadcast");
    CHECK(prism_macos_host_get_stats(winB).commit_calls > stB1.commit_calls, "m04_wake: winB got broadcast");

    /* 3. Concurrent wake-during-close race: 2 pthreads hammer prism_request_frame(handleA) while winA closes & app destroys. */
    _Atomic int32_t stop_hammer = 0;
    m04_wake_hammer_ctx_t h1 = { prism_macos_host_get_window_handle(winA), &stop_hammer, 0 };
    m04_wake_hammer_ctx_t h2 = { prism_macos_host_get_window_handle(winB), &stop_hammer, 0 };
    pthread_t thH1, thH2;
    CHECK_EQ_I32(pthread_create(&thH1, NULL, m04_wake_hammer_thread, &h1), 0, "m04_wake: spawn hammer 1");
    CHECK_EQ_I32(pthread_create(&thH2, NULL, m04_wake_hammer_thread, &h2), 0, "m04_wake: spawn hammer 2");
    usleep(5000);
    /* Close winA while thH1 is actively hammering handleA (must unregister_wake & drain before free!). */
    CHECK_EQ_I32(prism_macos_app_close_window(app, winA, 1), 1, "m04_wake: close winA under concurrent wake");
    CHECK_EQ_I32(prism_macos_app_window_count(app), 1, "m04_wake: window_count == 1 after closing winA");
    int32_t r_race = 0;
    CHECK_EQ_I32(prism_macos_app_pump_once(app, 10, &r_race), PRISM_OK, "m04_wake: pump_once under hammer 2");
    /* Destroy entire app while thH2 is still hammering handleB! */
    size_t leaked = prism_macos_app_destroy(app);
    atomic_store_explicit(&stop_hammer, 1, memory_order_release);
    CHECK_EQ_I32(pthread_join(thH1, NULL), 0, "m04_wake: join hammer 1");
    CHECK_EQ_I32(pthread_join(thH2, NULL), 0, "m04_wake: join hammer 2");
    CHECK_EQ_I32((int32_t)leaked, 0, "m04_wake: app destroy leaked == 0");
    CHECK(atomic_load(&h1.calls_completed) > 0 && atomic_load(&h2.calls_completed) > 0,
          "m04_wake: hammer threads executed concurrent wake calls");
    CHECK_EQ_I32(tobs.pre_count, tobs.post_count, "m04_wake: final pre == post");
    CHECK_EQ_I32(tobs.order_errors, 0, "m04_wake: final order_errors == 0");
  }
  CHECK_EQ_I32(prism_macos_app_global_live_count(), 0, "m04_wake: app global live == 0");
  CHECK_EQ_I32(prism_bridge_window_active_count(), 0, "m04_wake: active windows == 0");
  CHECK_EQ_I32(prism_bridge_runtime_is_clean(), 1, "m04_wake: runtime clean");
  printf("  [ok] m04_macos_app_pthread_wake_0hz_idle_targeted_and_close_race (targeted=OK, broadcast=OK, close_race=OK, headless_vis=0)\n");
}

static void test_m04_macos_app_close_requested_veto_approve_and_non_last_window(void) {
  g_tests_run += 1;
  @autoreleasepool {
    prism_macos_app_config_t acfg = prism_macos_app_default_config();
    acfg.enable_close_interception = 1;
    acfg.exit_on_last_window_closed = 1;
    prism_macos_app_t *app = prism_macos_app_create(&acfg);
    CHECK(app != NULL, "m04_close: create app");

    prism_macos_host_config_t cfg = prism_macos_host_default_config(PRISM_APP_KIND_COUNTER);
    cfg.use_sandwich_probe = 1;
    cfg.enable_split_overlay_plane = 1;
    cfg.enable_native_slots = 1;
    cfg.logical_width = 480.0;
    cfg.logical_height = 360.0;

    prism_macos_host_t *winA = prism_macos_app_create_window(app, &cfg);
    prism_macos_host_t *winB = prism_macos_app_create_window(app, &cfg);
    CHECK(winA != NULL && winB != NULL, "m04_close: created winA & winB");
    CHECK_EQ_I32(prism_macos_host_render_frame(winA), PRISM_OK, "m04_close: render winA");
    CHECK_EQ_I32(prism_macos_host_render_frame(winB), PRISM_OK, "m04_close: render winB");

    /* Exercise keyWindow menu bar switching between winA and winB. */
    CHECK_EQ_I32(prism_macos_host_trigger_become_key(winA), PRISM_OK, "m04_close: winA become key");
    NSMenu *menuA = prism_macos_host_get_main_menu(winA);
    NSMenu *menuB = prism_macos_host_get_main_menu(winB);
    CHECK(menuA != nil && menuB != nil && menuA != menuB, "m04_close: distinct per-window menus");
    CHECK([NSApp mainMenu] == menuA, "m04_close: NSApp.mainMenu switched to winA");
    CHECK_EQ_I32(prism_macos_host_trigger_resign_key(winA), PRISM_OK, "m04_close: winA resign key");
    CHECK_EQ_I32(prism_macos_host_trigger_become_key(winB), PRISM_OK, "m04_close: winB become key");
    CHECK([NSApp mainMenu] == menuB, "m04_close: NSApp.mainMenu switched to winB");
    menuA = nil;
    menuB = nil;

    /* Populate BOTH windows with active Layer 1 external view, VideoSurface NV12, Layer 2 overlay, and child NSPanel. */
    PrismTestClickCountView *extA = [[PrismTestClickCountView alloc] initWithFrame:NSZeroRect];
    PrismTestClickCountView *extB = [[PrismTestClickCountView alloc] initWithFrame:NSZeroRect];
    CHECK_EQ_I32(prism_macos_host_attach_external_view(winA, 1, extA), PRISM_OK, "m04_close: extA");
    CHECK_EQ_I32(prism_macos_host_attach_external_view(winB, 1, extB), PRISM_OK, "m04_close: extB");

    uint8_t y_buf[64 * 48];
    uint8_t uv_buf[64 * 24];
    m03_fill_nv12_solid_padded(y_buf, 64, uv_buf, 64, 64, 48, 81, 90, 240);
    CHECK_EQ_I32(prism_macos_host_submit_video_nv12(winA, 2, 64, 48, y_buf, 64, uv_buf, 64, 0),
                 PRISM_OK, "m04_close: video winA");
    CHECK_EQ_I32(prism_macos_host_submit_video_nv12(winB, 2, 64, 48, y_buf, 64, uv_buf, 64, 1),
                 PRISM_OK, "m04_close: video winB");

    prism_host_event_t ev_ov = prism_event_menu_command(970, PRISM_MENU_COMMAND_SOURCE_MENU);
    prism_host_event_t ev_pop = prism_event_menu_command(979, PRISM_MENU_COMMAND_SOURCE_MENU);
    CHECK_EQ_I32(prism_macos_host_dispatch_event(winA, &ev_ov), PRISM_OK, "m04_close: overlay winA");
    CHECK_EQ_I32(prism_macos_host_dispatch_event(winA, &ev_pop), PRISM_OK, "m04_close: popup winA");
    CHECK_EQ_I32(prism_macos_host_dispatch_event(winB, &ev_ov), PRISM_OK, "m04_close: overlay winB");
    CHECK_EQ_I32(prism_macos_host_dispatch_event(winB, &ev_pop), PRISM_OK, "m04_close: popup winB");
    CHECK_EQ_I32(prism_macos_host_child_popup_is_visible(winA, 1), 1, "m04_close: winA popup visible");
    CHECK_EQ_I32(prism_macos_host_child_popup_is_visible(winB, 1), 1, "m04_close: winB popup visible");

    /* 1. First close attempt on winA via windowShouldClose: -> MoonBit vetoes (returns NO / 0)! */
    CHECK_EQ_I32(prism_macos_host_trigger_window_should_close(winA), 0,
                 "m04_close: 1st windowShouldClose: vetoed (NO)");
    CHECK_EQ_I32(prism_macos_app_close_window(app, winA, 0), 0,
                 "m04_close: 2nd app_close_window(force=0) vetoed (0)");
    CHECK_EQ_I32(prism_macos_app_window_count(app), 2, "m04_close: window_count still 2 after vetoes");
    CHECK_EQ_I32(prism_macos_host_is_closed_or_destroyed(winA), 0, "m04_close: winA still alive");
    CHECK(prism_macos_host_find_drawn_text_id_ascii(winA, "Base=0 Ov=0 Cl=2") > 0,
          "m04_close: winA MoonBit recorded Cl=2 veto attempts");
    prism_macos_app_stats_t ast = prism_macos_app_get_stats(app);
    CHECK_EQ_I32(ast.close_vetoed_count, 2, "m04_close: app stats close_vetoed_count == 2");

    /* 2. Approve winA close (978) and close via real AppKit [winA performClose:nil] INSIDE app_run!
     *    Because winB is still open, app_run MUST NOT exit early (must keep running until timer stops it). */
    prism_host_event_t ev_allow = prism_event_menu_command(978, PRISM_MENU_COMMAND_SOURCE_MENU);
    CHECK_EQ_I32(prism_macos_host_dispatch_event(winA, &ev_allow), PRISM_OK, "m04_close: allow_close winA");

    __block int32_t saw_still_running_after_winA_closed = 0;
    NSWindow *nsWinA = prism_macos_host_get_nswindow(winA);
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(15 * NSEC_PER_MSEC)),
                   dispatch_get_main_queue(), ^{
      [nsWinA performClose:nil];
    });
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(60 * NSEC_PER_MSEC)),
                   dispatch_get_main_queue(), ^{
      if (prism_macos_app_window_count(app) == 1) {
        saw_still_running_after_winA_closed = 1;
      }
      (void)prism_macos_app_stop(app);
    });

    CHECK_EQ_I32(prism_macos_app_run(app, 1500), PRISM_OK, "m04_close: app_run with non-last close");
    nsWinA = nil;
    extA = nil;
    CHECK_EQ_I32(saw_still_running_after_winA_closed, 1,
                 "m04_close: closing non-last window did NOT terminate RunLoop prematurely");
    CHECK_EQ_I32(prism_macos_app_window_count(app), 1, "m04_close: window_count == 1 (only winB)");
    CHECK(prism_macos_app_window_at(app, 0) == winB, "m04_close: remaining window is winB");
    ast = prism_macos_app_get_stats(app);
    CHECK_EQ_I32(ast.run_loop_exited_on_last_window, 0, "m04_close: did not exit on last window yet");
    CHECK_EQ_I32(ast.run_loop_timed_out, 0, "m04_close: did not time out");
    CHECK_EQ_I32(prism_macos_host_global_child_popup_live_count(), 1, "m04_close: winA popup torn down");
    CHECK_EQ_I32(prism_macos_video_global_slot_live_count(), 1, "m04_close: winA video slot torn down");

    /* 3. Now put winB in defer_frame_commit=1 with staged dual-plane overlay commit, approve close,
     *    and close winB via real [winB performClose:nil] inside app_run -> exits cleanly on last window! */
    CHECK_EQ_I32(prism_macos_host_dispatch_event(winB, &ev_allow), PRISM_OK, "m04_close: allow_close winB");
    prism_macos_host_set_defer_commit(winB, 1);
    prism_host_event_t ev_shift = prism_event_menu_command(973, PRISM_MENU_COMMAND_SOURCE_MENU);
    CHECK_EQ_I32(prism_macos_host_dispatch_event(winB, &ev_shift), PRISM_OK, "m04_close: stage dual-plane winB");
    CHECK_EQ_I32(prism_macos_host_get_stats(winB).has_staged_commit, 1, "m04_close: winB has staged base");

    NSWindow *nsWinB = prism_macos_host_get_nswindow(winB);
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(15 * NSEC_PER_MSEC)),
                   dispatch_get_main_queue(), ^{
      [nsWinB performClose:nil];
    });
    CHECK_EQ_I32(prism_macos_app_run(app, 2000), PRISM_OK, "m04_close: app_run exits on last window");
    nsWinB = nil;
    extB = nil;

    ast = prism_macos_app_get_stats(app);
    CHECK_EQ_I32(ast.window_count, 0, "m04_close: window_count == 0");
    CHECK_EQ_I32(ast.run_loop_exited_on_last_window, 1, "m04_close: exited cleanly on last window");
    CHECK_EQ_I32(ast.run_loop_timed_out, 0, "m04_close: did not time out on last window");
    CHECK_EQ_I32(ast.total_windows_closed, 2, "m04_close: total_windows_closed == 2");
    CHECK_EQ_I32(ast.close_approved_count, 2, "m04_close: close_approved_count == 2");
    CHECK_EQ_I32(ast.pre_tick_calls, ast.post_tick_calls, "m04_close: pre_tick == post_tick");
    CHECK_EQ_I32(prism_macos_host_global_child_popup_live_count(), 0, "m04_close: global popups == 0");
    CHECK_EQ_I32(prism_macos_host_global_slot_clip_view_live_count(), 0, "m04_close: global clips == 0");
    CHECK_EQ_I32(prism_macos_video_global_slot_live_count(), 0, "m04_close: global video slots == 0");
    CHECK_EQ_I32(prism_macos_video_global_pool_live_count(), 0, "m04_close: global video pools == 0");
    CHECK_EQ_I32(prism_macos_video_global_buffer_live_count(), 0, "m04_close: global video buffers == 0");

    size_t leaked = prism_macos_app_destroy(app);
    CHECK_EQ_I32((int32_t)leaked, 0, "m04_close: zero leaked text pool entries");
  }
  CHECK_EQ_I32(prism_macos_app_global_live_count(), 0, "m04_close: app live == 0");
  CHECK_EQ_I32(prism_macos_text_global_live_count(), 0, "m04_close: ct_live == 0");
  CHECK_EQ_I32(prism_macos_menu_live_object_count(), 0, "m04_close: menu_live == 0");
  CHECK_EQ_I32(prism_macos_a11y_live_element_count(), 0, "m04_close: a11y_live == 0");
  CHECK_EQ_I32(prism_bridge_window_active_count(), 0, "m04_close: active windows == 0");
  CHECK_EQ_I32(prism_bridge_runtime_is_clean(), 1, "m04_close: runtime strictly clean");
  printf("  [ok] m04_macos_app_close_requested_veto_approve_and_non_last_window (veto=2, non_last_keep_run=1, defer_last_exit=1, menu_switch=1, live=0)\n");
}

static void test_m04_macos_app_deferred_lifecycle_mixed_open_popup_close_and_hooks(void) {
  g_tests_run += 1;
  @autoreleasepool {
    prism_macos_app_config_t acfg = prism_macos_app_default_config();
    acfg.enable_close_interception = 1;
    prism_macos_app_t *app = prism_macos_app_create(&acfg);
    CHECK(app != NULL, "m04_life: create app");

    prism_macos_host_config_t cfg = prism_macos_host_default_config(PRISM_APP_KIND_COUNTER);
    cfg.use_sandwich_probe = 1;
    cfg.enable_split_overlay_plane = 1;
    cfg.enable_native_slots = 1;
    cfg.logical_width = 480.0;
    cfg.logical_height = 360.0;

    prism_macos_host_t *parent = prism_macos_app_create_window(app, &cfg);
    CHECK(parent != NULL, "m04_life: create parent");
    CHECK_EQ_I32(prism_macos_host_render_frame(parent), PRISM_OK, "m04_life: render parent");

    /* 1. Mixed MoonBit deferred lifecycle: open_window (985) + open_child_popup (979) + set_title (984).
     *    Proves app delegates open_window/close_window WITHOUT clobbering host's child NSPanel/title queue! */
    prism_host_event_t ev_open_win = prism_event_menu_command(985, PRISM_MENU_COMMAND_SOURCE_MENU);
    prism_host_event_t ev_open_pop = prism_event_menu_command(979, PRISM_MENU_COMMAND_SOURCE_MENU);
    prism_host_event_t ev_title = prism_event_menu_command(984, PRISM_MENU_COMMAND_SOURCE_MENU);
    CHECK_EQ_I32(prism_macos_host_dispatch_event(parent, &ev_open_win), PRISM_OK, "m04_life: cmd 985 OpenWindow");
    CHECK_EQ_I32(prism_macos_app_window_count(app), 2, "m04_life: child window opened via delegate");
    prism_macos_host_t *child = prism_macos_app_window_at(app, 1);
    CHECK(child != NULL && child != parent, "m04_life: child window retrievable");
    char child_title[128] = {0};
    CHECK_EQ_I32(prism_macos_host_get_title(child, child_title, sizeof(child_title)), PRISM_OK,
                 "m04_life: read child title");
    CHECK(strcmp(child_title, "ChildWin 🚀") == 0, "m04_life: child title == ChildWin 🚀");
    CHECK_EQ_I32(prism_macos_host_get_stats(child).nswindow_is_visible, 0,
                 "m04_life: opened child window stays HEADLESS invisible");

    CHECK_EQ_I32(prism_macos_host_dispatch_event(parent, &ev_open_pop), PRISM_OK, "m04_life: cmd 979 OpenPopup");
    CHECK_EQ_I32(prism_macos_host_child_popup_is_visible(parent, 1), 1,
                 "m04_life: child NSPanel still works alongside app delegate");

    CHECK_EQ_I32(prism_macos_host_dispatch_event(parent, &ev_title), PRISM_OK, "m04_life: cmd 984 SetTitle");
    char parent_title[128] = {0};
    CHECK_EQ_I32(prism_macos_host_get_title(parent, parent_title, sizeof(parent_title)), PRISM_OK,
                 "m04_life: read parent title");
    CHECK(strcmp(parent_title, "SandwichTitle 窗口") == 0, "m04_life: parent renamed via deferred queue");

    /* 2. MoonBit request_close_window(force=false) (cmd 986) -> vetoed by CloseRequested interceptor! */
    prism_host_event_t ev_close_soft = prism_event_menu_command(986, PRISM_MENU_COMMAND_SOURCE_MENU);
    CHECK_EQ_I32(prism_macos_host_dispatch_event(parent, &ev_close_soft), PRISM_OK,
                 "m04_life: cmd 986 CloseWindow(force=false)");
    CHECK_EQ_I32(prism_macos_app_window_count(app), 2, "m04_life: soft close vetoed, still 2 windows");
    CHECK_EQ_I32(prism_macos_app_get_stats(app).close_vetoed_count, 1, "m04_life: close_vetoed_count == 1");

    /* 3. MoonBit BatchCloseAndOpenPopup (cmd 987): force=true close + queued popup 3 + title!
     *    Must NOT UAF host inside macos_drain_deferred_lifecycle, must discard popup 3 & title,
     *    decrement live window_count to 1, and reap parent cleanly on pump_once. */
    prism_host_event_t ev_batch = prism_event_menu_command(987, PRISM_MENU_COMMAND_SOURCE_MENU);
    CHECK_EQ_I32(prism_macos_host_dispatch_event(parent, &ev_batch), PRISM_OK,
                 "m04_life: cmd 987 BatchCloseAndOpenPopup");
    CHECK_EQ_I32(prism_macos_app_window_count(app), 1, "m04_life: parent closed, child remains");
    CHECK(prism_macos_app_window_at(app, 0) == child, "m04_life: remaining window is child");

    m04_tick_obs_t tobs;
    memset(&tobs, 0, sizeof(tobs));
    prism_macos_app_set_pump_hooks(app, m04_pre_tick_cb, m04_post_tick_cb, &tobs);
    int32_t rendered = 0;
    CHECK_EQ_I32(prism_macos_app_pump_once(app, 0, &rendered), PRISM_OK, "m04_life: pump_once reap parent");
    CHECK_EQ_I32(tobs.pre_count, 1, "m04_life: pump_once fired pre_tick once");
    CHECK_EQ_I32(tobs.post_count, 1, "m04_life: pump_once fired post_tick once");
    CHECK_EQ_I32(tobs.order_errors, 0, "m04_life: pump_once pre->post order exact");
    CHECK_EQ_I32(prism_macos_host_global_child_popup_live_count(), 0,
                 "m04_life: parent popup 1 torn down & popup 3 discarded");

    /* 4. applicationShouldTerminate: hook (CANCEL -> LATER -> NOW stopping active RunLoop). */
    m04_terminate_obs_t term_obs = { PRISM_MACOS_TERMINATE_CANCEL, 0 };
    prism_macos_app_set_terminate_hook(app, m04_terminate_cb, &term_obs);
    CHECK_EQ_I32((int32_t)prism_macos_app_trigger_should_terminate(app),
                 (int32_t)PRISM_MACOS_TERMINATE_CANCEL,
                 "m04_life: terminate hook CANCEL");
    term_obs.next_reply = PRISM_MACOS_TERMINATE_LATER;
    CHECK_EQ_I32((int32_t)prism_macos_app_trigger_should_terminate(app),
                 (int32_t)PRISM_MACOS_TERMINATE_LATER,
                 "m04_life: terminate hook LATER");
    term_obs.next_reply = PRISM_MACOS_TERMINATE_NOW;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(15 * NSEC_PER_MSEC)),
                   dispatch_get_main_queue(), ^{
      (void)prism_macos_app_trigger_should_terminate(app);
    });
    CHECK_EQ_I32(prism_macos_app_run(app, 1500), PRISM_OK, "m04_life: terminate NOW stops app_run");
    prism_macos_app_stats_t ast = prism_macos_app_get_stats(app);
    CHECK_EQ_I32(ast.run_loop_timed_out, 0, "m04_life: terminate NOW exited before timeout");
    CHECK_EQ_I32(ast.terminate_hook_calls, 3, "m04_life: terminate hook called 3 times");
    CHECK_EQ_I32(ast.terminate_cancelled_count, 1, "m04_life: terminate cancelled == 1");
    CHECK_EQ_I32(ast.terminate_allowed_count, 1, "m04_life: terminate allowed == 1");
    CHECK_EQ_I32(ast.lifecycle_open_window_calls, 1, "m04_life: lifecycle_open_window_calls == 1");
    CHECK_EQ_I32(ast.lifecycle_close_window_calls, 2, "m04_life: lifecycle_close_window_calls == 2");
    CHECK_EQ_I32(tobs.pre_count, tobs.post_count, "m04_life: pre == post across pump_once & run");

    /* 5. Non-owning attach_window + direct-destroy without manual detach (zero UAF) + detach_window + single-window run_loop. */
    prism_macos_host_config_t ext_cfg = prism_macos_host_default_config(PRISM_APP_KIND_COUNTER);
    prism_macos_host_t *ext_direct = prism_macos_host_create(&ext_cfg);
    CHECK(ext_direct != NULL, "m04_life: create non-owning direct-destroy host");
    CHECK_EQ_I32(prism_macos_app_attach_window(app, ext_direct, 0), PRISM_OK, "m04_life: attach direct-destroy");
    CHECK_EQ_I32(prism_macos_app_window_count(app), 2, "m04_life: window_count == 2 with direct-destroy");
    /* Caller directly destroys non-owning host without detaching first: app must clean up entry without UAF! */
    CHECK_EQ_I32((int32_t)prism_macos_host_destroy(ext_direct, NULL, NULL), 0, "m04_life: direct destroy non-owning");
    CHECK_EQ_I32(prism_macos_app_window_count(app), 1, "m04_life: app automatically detached destroyed non-owning host");

    prism_macos_host_t *ext_host = prism_macos_host_create(&ext_cfg);
    CHECK(ext_host != NULL, "m04_life: create external host");
    CHECK_EQ_I32(prism_macos_app_attach_window(app, ext_host, 0), PRISM_OK, "m04_life: attach non-owning");
    CHECK_EQ_I32(prism_macos_app_attach_window(app, ext_host, 0),
                 PRISM_ERR_WINDOW_ALREADY_REGISTERED, "m04_life: duplicate attach rejected");
    CHECK_EQ_I32(prism_macos_app_window_count(app), 2, "m04_life: window_count == 2 with attached");
    CHECK_EQ_I32(prism_macos_app_detach_window(app, ext_host), PRISM_OK, "m04_life: detach non-owning");
    CHECK_EQ_I32(prism_macos_app_window_count(app), 1, "m04_life: window_count == 1 after detach");

    /* Destroy app (must destroy owned child, NOT detached ext_host). */
    CHECK_EQ_I32((int32_t)prism_macos_app_destroy(app), 0, "m04_life: destroy app zero leaks");

    /* Verify single-window prism_macos_host_run_loop remains 100% compatible after app teardown. */
    CHECK_EQ_I32(prism_macos_host_run_loop(ext_host, 1, 500), PRISM_OK,
                 "m04_life: single-window run_loop 100% compatible");
    prism_session_diagnostics_t diag;
    CHECK_EQ_I32((int32_t)prism_macos_host_destroy(ext_host, &diag, NULL), 0, "m04_life: destroy ext_host");
    CHECK_EQ_I32(diag.is_strictly_clean, 1, "m04_life: ext_host strictly clean");
  }
  CHECK_EQ_I32(prism_macos_app_global_live_count(), 0, "m04_life: app live == 0");
  CHECK_EQ_I32(prism_bridge_window_active_count(), 0, "m04_life: active windows == 0");
  CHECK_EQ_I32(prism_bridge_runtime_is_clean(), 1, "m04_life: runtime strictly clean");
  printf("  [ok] m04_macos_app_deferred_lifecycle_mixed_open_popup_close_and_hooks (open+popup+title+veto+batch_close+terminate+single_run_loop=OK)\n");
}

static void test_m04_macos_app_dual_window_video_popup_sandwich_headless_matrix(void) {
  g_tests_run += 1;
  @autoreleasepool {
    prism_macos_app_config_t acfg = prism_macos_app_default_config();
    acfg.enable_split_overlay_plane = 1;
    acfg.enable_native_slots = 1;
    prism_macos_app_t *app = prism_macos_app_create(&acfg);
    CHECK(app != NULL, "m04_mat: create app");

    prism_macos_host_config_t cfg = prism_macos_host_default_config(PRISM_APP_KIND_COUNTER);
    cfg.use_sandwich_probe = 1;
    cfg.enable_split_overlay_plane = 1;
    cfg.enable_native_slots = 1;
    cfg.logical_width = 480.0;
    cfg.logical_height = 360.0;

    prism_macos_host_t *winA = prism_macos_app_create_window(app, &cfg);
    prism_macos_host_t *winB = prism_macos_app_create_window(app, &cfg);
    CHECK(winA != NULL && winB != NULL, "m04_mat: created winA & winB");
    CHECK_EQ_I32(prism_macos_host_set_window_origin(winA, 220.0, 260.0), PRISM_OK, "m04_mat: origin A");
    CHECK_EQ_I32(prism_macos_host_set_window_origin(winB, 220.0, 260.0), PRISM_OK, "m04_mat: origin B");
    CHECK_EQ_I32(prism_macos_host_render_frame(winA), PRISM_OK, "m04_mat: render A");
    CHECK_EQ_I32(prism_macos_host_render_frame(winB), PRISM_OK, "m04_mat: render B");

    /* Mount external view, video NV12 (420v on A, 420f on B), overlay & child popup on both windows. */
    PrismTestClickCountView *extA = [[PrismTestClickCountView alloc] initWithFrame:NSZeroRect];
    PrismTestClickCountView *extB = [[PrismTestClickCountView alloc] initWithFrame:NSZeroRect];
    CHECK_EQ_I32(prism_macos_host_attach_external_view(winA, 1, extA), PRISM_OK, "m04_mat: extA");
    CHECK_EQ_I32(prism_macos_host_attach_external_view(winB, 1, extB), PRISM_OK, "m04_mat: extB");

    uint8_t y_buf[64 * 48];
    uint8_t uv_buf[64 * 24];
    m03_fill_nv12_solid_padded(y_buf, 64, uv_buf, 64, 64, 48, 149, 43, 21);
    CHECK_EQ_I32(prism_macos_host_submit_video_nv12(winA, 2, 64, 48, y_buf, 64, uv_buf, 64, 0),
                 PRISM_OK, "m04_mat: video A 420v");
    CHECK_EQ_I32(prism_macos_host_submit_video_nv12(winB, 2, 64, 48, y_buf, 64, uv_buf, 64, 1),
                 PRISM_OK, "m04_mat: video B 420f");

    prism_host_event_t ev_pop = prism_event_menu_command(979, PRISM_MENU_COMMAND_SOURCE_MENU);
    CHECK_EQ_I32(prism_macos_host_set_child_popup_anchor_rect(winA, 1, 12.0, 12.0, 240.0, 36.0),
                 PRISM_OK, "m04_mat: anchor A");
    CHECK_EQ_I32(prism_macos_host_dispatch_event(winA, &ev_pop), PRISM_OK, "m04_mat: open popup A");
    CHECK_EQ_I32(prism_macos_host_dispatch_event(winB, &ev_pop), PRISM_OK, "m04_mat: open popup B");

    /* DEF-04 inside prism_macos_app_t: clicking winB over winA's anchor dismisses winA's popup! */
    CHECK_EQ_I32(prism_macos_host_send_window_mouse_down(winB, 60.0, 24.0, PRISM_MOUSE_BUTTON_LEFT, 1, 0),
                 PRISM_OK, "m04_mat: click winB over winA anchor");
    CHECK_EQ_I32(prism_macos_host_child_popup_is_visible(winA, 1), 0,
                 "m04_mat: winA popup dismissed by winB overlap click");

    /* Background pthread wakes winB while winA closes via approved CloseRequested. */
    prism_host_event_t ev_allow = prism_event_menu_command(978, PRISM_MENU_COMMAND_SOURCE_MENU);
    CHECK_EQ_I32(prism_macos_host_dispatch_event(winA, &ev_allow), PRISM_OK, "m04_mat: allow close A");
    int32_t b_commits_before = prism_macos_host_get_stats(winB).commit_calls;

    m04_wake_burst_ctx_t wakeB = { prism_macos_host_get_window_handle(winB), 5, 5, 0 };
    pthread_t thB;
    CHECK_EQ_I32(pthread_create(&thB, NULL, m04_wake_burst_thread, &wakeB), 0, "m04_mat: spawn wakeB");
    CHECK_EQ_I32(prism_macos_app_close_window(app, winA, 0), 1, "m04_mat: approved close A");
    int32_t rendered = 0;
    for (int i = 0; i < 10 && prism_macos_host_get_stats(winB).commit_calls == b_commits_before; i++) {
      int32_t r = 0;
      CHECK_EQ_I32(prism_macos_app_pump_once(app, 30, &r), PRISM_OK, "m04_mat: pump_once for winB");
      rendered += r;
    }
    CHECK_EQ_I32(pthread_join(thB, NULL), 0, "m04_mat: join wakeB");
    CHECK(rendered >= 1, "m04_mat: pump_once rendered >= 1 frame for winB");
    CHECK(prism_macos_host_get_stats(winB).commit_calls > b_commits_before,
          "m04_mat: winB received pthread wake while winA closed");
    CHECK_EQ_I32(prism_macos_host_get_stats(winB).nswindow_is_visible, 0,
                 "m04_mat: winB stayed HEADLESS invisible");

    extA = nil;
    extB = nil;
    /* Destroy app with winB still open (and active video/popup/slot/menu/a11y) -> strict zero leaks. */
    CHECK_EQ_I32((int32_t)prism_macos_app_destroy(app), 0, "m04_mat: app destroy with live winB zero leaks");
  }
  CHECK_EQ_I32(prism_macos_app_global_live_count(), 0, "m04_mat: app live == 0");
  CHECK_EQ_I32(prism_macos_host_global_child_popup_live_count(), 0, "m04_mat: popups == 0");
  CHECK_EQ_I32(prism_macos_host_global_slot_clip_view_live_count(), 0, "m04_mat: clips == 0");
  CHECK_EQ_I32(prism_macos_video_global_slot_live_count(), 0, "m04_mat: video slots == 0");
  CHECK_EQ_I32(prism_macos_video_global_pool_live_count(), 0, "m04_mat: video pools == 0");
  CHECK_EQ_I32(prism_macos_video_global_buffer_live_count(), 0, "m04_mat: video buffers == 0");
  CHECK_EQ_I32(prism_macos_video_global_layer_live_count(), 0, "m04_mat: video layers == 0");
  CHECK_EQ_I32(prism_macos_text_global_live_count(), 0, "m04_mat: ct_live == 0");
  CHECK_EQ_I32(prism_macos_menu_live_object_count(), 0, "m04_mat: menu_live == 0");
  CHECK_EQ_I32(prism_macos_a11y_live_element_count(), 0, "m04_mat: a11y_live == 0");
  CHECK_EQ_I32(prism_bridge_window_active_count(), 0, "m04_mat: active windows == 0");
  CHECK_EQ_I32(prism_bridge_runtime_is_clean(), 1, "m04_mat: runtime strictly clean");
  printf("  [ok] m04_macos_app_dual_window_video_popup_sandwich_headless_matrix (overlap_dismiss+video+wake+close+destroy=OK, live=0)\n");
}

static void run_f02_shortcut_suite_for_mode(int32_t vsync_coalescing, const char *label) {
  CHECK_EQ_I32(prism_bridge_probe_configure_external_app(4), PRISM_OK, "f02: configure shortcut probe mode 4");

  prism_macos_host_config_t cfg = prism_macos_host_default_config(PRISM_APP_KIND_CUSTOM);
  cfg.logical_width = 480.0;
  cfg.logical_height = 240.0;
  cfg.scale_factor = 1.0;
  cfg.use_isolated_pasteboard = 1;
  cfg.vsync_coalescing = vsync_coalescing;

  prism_macos_host_t *host = prism_macos_host_create(&cfg);
  CHECK(host != NULL, "f02: create shortcut probe host");
  if (host == NULL) {
    (void)prism_bridge_probe_configure_external_app(0);
    return;
  }
  CHECK_EQ_I32(prism_macos_host_render_frame(host), PRISM_OK, "f02: initial render");

  @autoreleasepool {
    NSWindow *win = prism_macos_host_get_nswindow(host);
    NSView *view = prism_macos_host_get_nsview(host);
    int32_t dummy_rendered = 0;

    /* Helper macro to flush frame when vsync_coalescing == 1 so drawn text reflects updated atoms. */
    #define F02_SYNC_FRAME()                                                              \
      do {                                                                                \
        if (vsync_coalescing) {                                                           \
          CHECK_EQ_I32(prism_macos_host_tick_vsync(host, &dummy_rendered), PRISM_OK,      \
                       "f02: tick_vsync flush");                                          \
        }                                                                                 \
      } while (0)

    /* 1. Focus-priority standard edit shortcuts: Cmd+A + Cmd+C must go to editor, NOT Edit->Copy menu! */
    NSEvent *evCmdA = [NSEvent keyEventWithType:NSEventTypeKeyDown
                                       location:NSMakePoint(0.0, 0.0)
                                  modifierFlags:NSEventModifierFlagCommand
                                      timestamp:10.0
                                   windowNumber:[win windowNumber]
                                        context:nil
                                     characters:@"a"
                    charactersIgnoringModifiers:@"a"
                                      isARepeat:NO
                                        keyCode:0x00];
    CHECK([win performKeyEquivalent:evCmdA] == YES, "f02: Cmd+A handled by focused editor");
    NSEvent *evCmdC = [NSEvent keyEventWithType:NSEventTypeKeyDown
                                       location:NSMakePoint(0.0, 0.0)
                                  modifierFlags:NSEventModifierFlagCommand
                                      timestamp:11.0
                                   windowNumber:[win windowNumber]
                                        context:nil
                                     characters:@"c"
                    charactersIgnoringModifiers:@"c"
                                      isARepeat:NO
                                        keyCode:0x08];
    CHECK([win performKeyEquivalent:evCmdC] == YES, "f02: Cmd+C handled by focused editor");
    F02_SYNC_FRAME();
    prism_macos_host_stats_t st = prism_macos_host_get_stats(host);
    CHECK_EQ_I32(st.menu_commands_dispatched, 0, "f02: Cmd+C did NOT trigger Edit->Copy menu while editor focused");
    CHECK(st.editor_priority_shortcuts_handled >= 2, "f02: editor_priority_shortcuts_handled >= 2");
    uint16_t pb_buf[64];
    int32_t pb_len = 0;
    CHECK_EQ_I32(prism_macos_host_pasteboard_read_utf16(host, pb_buf, 64, &pb_len), PRISM_OK, "f02: read pasteboard");
    CHECK(u16_equals_ascii(pb_buf, pb_len, "hello world\nsecond line"), "f02: Cmd+C copied editor text");

    /* 2. App-declared NSMenu priority: Cmd+S triggers File->Save via ACCELERATOR and returns YES. */
    int32_t keys_before_menu = st.ns_key_events_handled;
    NSEvent *evCmdS = [NSEvent keyEventWithType:NSEventTypeKeyDown
                                       location:NSMakePoint(0.0, 0.0)
                                  modifierFlags:NSEventModifierFlagCommand
                                      timestamp:12.0
                                   windowNumber:[win windowNumber]
                                        context:nil
                                     characters:@"s"
                    charactersIgnoringModifiers:@"s"
                                      isARepeat:NO
                                        keyCode:0x01];
    CHECK([win performKeyEquivalent:evCmdS] == YES, "f02: Cmd+S handled by NSMenu");
    F02_SYNC_FRAME();
    st = prism_macos_host_get_stats(host);
    CHECK_EQ_I32(st.menu_commands_dispatched, 1, "f02: Cmd+S dispatched via NSMenu");
    CHECK_EQ_I32(st.menu_commands_via_accelerator, 1, "f02: Cmd+S reported ACCELERATOR");
    CHECK_EQ_I32(st.ns_key_events_handled, keys_before_menu, "f02: Cmd+S did not fall through to KeyEvent");
    CHECK(prism_macos_host_find_drawn_text_id_ascii(host, "SHORTCUT_HITS=0 MENU_HITS=1 LAST=menu-save") > 0,
          "f02: MoonBit received menu-save");

    /* 3. Non-menu Cmd+1..9 shortcuts via [win performKeyEquivalent:] / [view performKeyEquivalent:] return YES. */
    const uint16_t digit_vk[9] = {0x12, 0x13, 0x14, 0x15, 0x17, 0x16, 0x1A, 0x1C, 0x19};
    int32_t expected_hits = 0;
    for (int d = 0; d < 9; d++) {
      NSString *ds = [NSString stringWithFormat:@"%d", d + 1];
      NSEvent *evD = [NSEvent keyEventWithType:NSEventTypeKeyDown
                                      location:NSMakePoint(0.0, 0.0)
                                 modifierFlags:NSEventModifierFlagCommand
                                     timestamp:(20.0 + (double)d)
                                  windowNumber:[win windowNumber]
                                       context:nil
                                    characters:ds
                   charactersIgnoringModifiers:ds
                                     isARepeat:NO
                                       keyCode:digit_vk[d]];
      BOOL ok = (d % 2 == 0) ? [win performKeyEquivalent:evD] : [view performKeyEquivalent:evD];
      CHECK(ok == YES, "f02: non-menu Cmd+1..9 performKeyEquivalent: returns YES");
      expected_hits += 1;
      F02_SYNC_FRAME();
      char expect_txt[64];
      snprintf(expect_txt, sizeof(expect_txt), "SHORTCUT_HITS=%d MENU_HITS=1 LAST=cmd-%d",
               expected_hits, d + 1);
      CHECK(prism_macos_host_find_drawn_text_id_ascii(host, expect_txt) > 0,
            "f02: MoonBit FocusManager handled Cmd+1..9");
    }

    /* 4. Shift-punctuation base-key normalization: BOTH live Carbon UCKeyTranslate (pass=0) and ANSI fallback (pass=1). */
    const struct {
      uint16_t vk;
      const char *shifted_str;
      int32_t expected_base;
      NSEventModifierFlags ns_mods;
      int32_t expected_prism_mods;
      const char *label_name;
    } punct_cases[7] = {
        {0x21, "{", '[', NSEventModifierFlagCommand | NSEventModifierFlagShift,
         PRISM_MODIFIER_META | PRISM_MODIFIER_SHIFT, "cmd-shift-["},
        {0x1E, "}", ']', NSEventModifierFlagCommand | NSEventModifierFlagShift,
         PRISM_MODIFIER_META | PRISM_MODIFIER_SHIFT, "cmd-shift-]"},
        {0x18, "+", '=', NSEventModifierFlagCommand | NSEventModifierFlagShift,
         PRISM_MODIFIER_META | PRISM_MODIFIER_SHIFT, "cmd-shift-="},
        {0x1B, "_", '-', NSEventModifierFlagCommand | NSEventModifierFlagShift,
         PRISM_MODIFIER_META | PRISM_MODIFIER_SHIFT, "cmd-shift--"},
        {0x29, ":", ';', NSEventModifierFlagCommand | NSEventModifierFlagShift,
         PRISM_MODIFIER_META | PRISM_MODIFIER_SHIFT, "cmd-shift-;"},
        {0x2C, "?", '/', NSEventModifierFlagCommand | NSEventModifierFlagShift,
         PRISM_MODIFIER_META | PRISM_MODIFIER_SHIFT, "cmd-shift-/"},
        {0x21, "{", '[', NSEventModifierFlagControl | NSEventModifierFlagShift,
         PRISM_MODIFIER_CTRL | PRISM_MODIFIER_SHIFT, "ctrl-shift-["},
    };
    for (int pass = 0; pass < 2; pass++) {
      CHECK_EQ_I32(prism_macos_host_set_disable_keyboard_layout_for_test(host, pass), PRISM_OK,
                   "f02: toggle keyboard layout fallback");
      for (int i = 0; i < 7; i++) {
        NSString *s = [NSString stringWithUTF8String:punct_cases[i].shifted_str];
        NSEvent *evP = [NSEvent keyEventWithType:NSEventTypeKeyDown
                                        location:NSMakePoint(0.0, 0.0)
                                   modifierFlags:punct_cases[i].ns_mods
                                       timestamp:(40.0 + (double)(pass * 10 + i))
                                    windowNumber:[win windowNumber]
                                         context:nil
                                      characters:s
                     charactersIgnoringModifiers:s
                                       isARepeat:NO
                                         keyCode:punct_cases[i].vk];
        CHECK([win performKeyEquivalent:evP] == YES,
              "f02: Shift-punctuation shortcut performKeyEquivalent: returns YES");
        expected_hits += 1;
        F02_SYNC_FRAME();
        st = prism_macos_host_get_stats(host);
        CHECK_EQ_I32(st.last_key_event_tag, PRISM_KEY_CODE_CHAR, "f02: normalized tag == CHAR");
        CHECK_EQ_I32(st.last_key_event_arg, punct_cases[i].expected_base,
                     "f02: normalized arg == unshifted base scalar");
        CHECK_EQ_I32(st.last_key_event_mods, punct_cases[i].expected_prism_mods,
                     "f02: mods preserved PRISM_MODIFIER_SHIFT");
        CHECK_EQ_I32(st.last_key_event_text_len, 0, "f02: shortcut has empty text payload");
        char expect_txt[96];
        snprintf(expect_txt, sizeof(expect_txt), "SHORTCUT_HITS=%d MENU_HITS=1 LAST=%s",
                 expected_hits, punct_cases[i].label_name);
        CHECK(prism_macos_host_find_drawn_text_id_ascii(host, expect_txt) > 0,
              "f02: MoonBit matched normalized Shift-punctuation shortcut");
      }
    }
    CHECK_EQ_I32(prism_macos_host_set_disable_keyboard_layout_for_test(host, 0), PRISM_OK,
                 "f02: restore live keyboard layout");

    /* 5. Unconsumed Cmd+H returns NO, does NOT double-dispatch in NSWindow super OR follow-up keyDown:. */
    st = prism_macos_host_get_stats(host);
    int32_t keys_before_h = st.ns_key_events_handled;
    int32_t dedup_before_h = st.key_equiv_dedup_suppressed_count;
    NSEvent *evCmdH = [NSEvent keyEventWithType:NSEventTypeKeyDown
                                       location:NSMakePoint(0.0, 0.0)
                                  modifierFlags:NSEventModifierFlagCommand
                                      timestamp:100.0
                                   windowNumber:[win windowNumber]
                                        context:nil
                                     characters:@"h"
                    charactersIgnoringModifiers:@"h"
                                      isARepeat:NO
                                        keyCode:0x04];
    CHECK([win performKeyEquivalent:evCmdH] == NO,
          "f02: unconsumed Cmd+H performKeyEquivalent: returns NO (does not swallow system Cmd+H)");
    st = prism_macos_host_get_stats(host);
    CHECK_EQ_I32(st.ns_key_events_handled, keys_before_h + 1,
                 "f02: [win performKeyEquivalent:Cmd+H] dispatched to MoonBit exactly ONCE (no NSWindow super double-dispatch)");
    CHECK_EQ_I32(prism_bridge_window_last_key_handled(prism_macos_host_get_window_handle(host)), 0,
                 "f02: Cmd+H last_key_handled == 0");

    /* Follow-up keyDown: with same event (and even a cloned NSEvent with identical fields) must NOT re-dispatch. */
    NSEvent *evCmdHFollow = [NSEvent keyEventWithType:NSEventTypeKeyDown
                                             location:NSMakePoint(0.0, 0.0)
                                        modifierFlags:NSEventModifierFlagCommand
                                            timestamp:100.0
                                         windowNumber:[win windowNumber]
                                              context:nil
                                           characters:@"h"
                          charactersIgnoringModifiers:@"h"
                                            isARepeat:NO
                                              keyCode:0x04];
    [view keyDown:evCmdHFollow];
    st = prism_macos_host_get_stats(host);
    CHECK_EQ_I32(st.ns_key_events_handled, keys_before_h + 1,
                 "f02: follow-up keyDown: after performKeyEquivalent: NO did NOT double-dispatch");
    CHECK_EQ_I32(st.key_equiv_dedup_suppressed_count, dedup_before_h + 1,
                 "f02: dedup counter incremented exactly once");

    /* Subsequent new Cmd+H press (new timestamp) still dispatches cleanly once. */
    NSEvent *evCmdH2 = [NSEvent keyEventWithType:NSEventTypeKeyDown
                                        location:NSMakePoint(0.0, 0.0)
                                   modifierFlags:NSEventModifierFlagCommand
                                       timestamp:101.0
                                    windowNumber:[win windowNumber]
                                         context:nil
                                      characters:@"h"
                     charactersIgnoringModifiers:@"h"
                                       isARepeat:NO
                                         keyCode:0x04];
    CHECK([win performKeyEquivalent:evCmdH2] == NO, "f02: second Cmd+H returns NO");
    st = prism_macos_host_get_stats(host);
    CHECK_EQ_I32(st.ns_key_events_handled, keys_before_h + 2, "f02: second Cmd+H dispatched once");
    NSEvent *evCmdH2Up = [NSEvent keyEventWithType:NSEventTypeKeyUp
                                          location:NSMakePoint(0.0, 0.0)
                                     modifierFlags:NSEventModifierFlagCommand
                                         timestamp:101.1
                                      windowNumber:[win windowNumber]
                                           context:nil
                                        characters:@"h"
                       charactersIgnoringModifiers:@"h"
                                         isARepeat:NO
                                           keyCode:0x04];
    [view keyUp:evCmdH2Up];

    /* 6. Real macOS NSEvent Ctrl+A / Ctrl+E / Ctrl+K (F-01) + normal printable Shift+[ ("{") without Cmd/Ctrl! */
    /* After Step 1's Cmd+A, focus is at EOF on line 2 ("second line"). Ctrl+A moves to line 2 start (12),
     * Ctrl+E moves to line 2 end (23), Ctrl+A returns to line 2 start (12), and Ctrl+K deletes line 2 ("second line")
     * leaving "hello world\n". */
    NSEvent *evCtrlA = [NSEvent keyEventWithType:NSEventTypeKeyDown
                                        location:NSMakePoint(0.0, 0.0)
                                   modifierFlags:NSEventModifierFlagControl
                                       timestamp:110.0
                                    windowNumber:[win windowNumber]
                                         context:nil
                                      characters:@"\x01"
                     charactersIgnoringModifiers:@"a"
                                       isARepeat:NO
                                         keyCode:0x00];
    CHECK([win performKeyEquivalent:evCtrlA] == YES, "f01+f02: Ctrl+A consumed via performKeyEquivalent:");
    NSEvent *evCtrlE = [NSEvent keyEventWithType:NSEventTypeKeyDown
                                        location:NSMakePoint(0.0, 0.0)
                                   modifierFlags:NSEventModifierFlagControl
                                       timestamp:110.5
                                    windowNumber:[win windowNumber]
                                         context:nil
                                      characters:@"\x05"
                     charactersIgnoringModifiers:@"e"
                                       isARepeat:NO
                                         keyCode:0x0E];
    CHECK([win performKeyEquivalent:evCtrlE] == YES, "f01+f02: Ctrl+E consumed via performKeyEquivalent:");
    int32_t sel_loc = -1, sel_len = -1;
    CHECK_EQ_I32(prism_macos_host_ime_selected_range(host, &sel_loc, &sel_len), 1, "f01+f02: sel after Ctrl+E");
    CHECK_EQ_I32(sel_loc, 23, "f01+f02: Ctrl+E moved caret to end of line 2 (23)");
    CHECK_EQ_I32(sel_len, 0, "f01+f02: Ctrl+E collapsed selection");
    CHECK([win performKeyEquivalent:evCtrlA] == YES, "f01+f02: second Ctrl+A consumed");
    CHECK_EQ_I32(prism_macos_host_ime_selected_range(host, &sel_loc, &sel_len), 1, "f01+f02: sel after second Ctrl+A");
    CHECK_EQ_I32(sel_loc, 12, "f01+f02: Ctrl+A moved caret to start of line 2 (12)");
    NSEvent *evCtrlK = [NSEvent keyEventWithType:NSEventTypeKeyDown
                                        location:NSMakePoint(0.0, 0.0)
                                   modifierFlags:NSEventModifierFlagControl
                                       timestamp:111.0
                                    windowNumber:[win windowNumber]
                                         context:nil
                                      characters:@"\x0B"
                     charactersIgnoringModifiers:@"k"
                                       isARepeat:NO
                                         keyCode:0x28];
    CHECK([win performKeyEquivalent:evCtrlK] == YES, "f01+f02: Ctrl+K delete_to_line_end consumed");
    F02_SYNC_FRAME();
    uint16_t sub_buf[64];
    int32_t act_start = 0, act_len = 0, sub_len = 0;
    CHECK_EQ_I32(
        prism_macos_host_ime_attributed_substring(host, 0, 64, &act_start, &act_len, sub_buf, 64, &sub_len),
        PRISM_OK, "f01+f02: read editor text after Ctrl+A + Ctrl+K");
    CHECK(u16_equals_ascii(sub_buf, sub_len, "hello world\n"),
          "f01+f02: Ctrl+A + Ctrl+K deleted line 2 while preserving 'hello world\\n'");

    /* Now type normal Shift+[ ("{") without Cmd/Ctrl -> inserts '{' cleanly! */
    int32_t keys_before_brace = prism_macos_host_get_stats(host).ns_key_events_handled;
    NSEvent *evShiftLBracket = [NSEvent keyEventWithType:NSEventTypeKeyDown
                                                location:NSMakePoint(0.0, 0.0)
                                           modifierFlags:NSEventModifierFlagShift
                                               timestamp:120.0
                                            windowNumber:[win windowNumber]
                                                 context:nil
                                              characters:@"{"
                             charactersIgnoringModifiers:@"{"
                                               isARepeat:NO
                                                 keyCode:0x21];
    CHECK([win performKeyEquivalent:evShiftLBracket] == NO,
          "f02: normal Shift+[ (no Cmd/Ctrl) returns NO from performKeyEquivalent:");
    CHECK_EQ_I32(prism_macos_host_get_stats(host).ns_key_events_handled, keys_before_brace,
                 "f02: normal Shift+[ did NOT dispatch during performKeyEquivalent:");
    [view keyDown:evShiftLBracket];
    F02_SYNC_FRAME();
    CHECK_EQ_I32(
        prism_macos_host_ime_attributed_substring(host, 0, 64, &act_start, &act_len, sub_buf, 64, &sub_len),
        PRISM_OK, "f02: read editor text after Shift+[");
    CHECK(u16_equals_ascii(sub_buf, sub_len, "hello world\n{"),
          "f02: normal Shift+[ inserted '{' into focused editor without degradation");

    #undef F02_SYNC_FRAME
  }

  prism_session_diagnostics_t diag;
  prism_macos_host_stats_t final_st;
  CHECK_EQ_I32((int32_t)prism_macos_host_destroy(host, &diag, &final_st), 0, "f02: destroy clean");
  CHECK_EQ_I32(diag.is_strictly_clean, 1, "f02: runtime strictly clean");
  CHECK_EQ_I32(prism_macos_menu_live_object_count(), 0, "f02: menu_live == 0");
  CHECK_EQ_I32(prism_macos_text_global_live_count(), 0, "f02: ct_live == 0");
  CHECK_EQ_I32(prism_bridge_probe_configure_external_app(0), PRISM_OK, "f02: restore external fixture");
  printf("  [ok] m01_1_f02_perform_key_equiv_shift_punctuation_and_dedup (%s, dedup=%d, menu_accel=%d, ct_live=%d)\n",
         label,
         final_st.key_equiv_dedup_suppressed_count,
         final_st.menu_commands_via_accelerator,
         prism_macos_text_global_live_count());
}

static void test_m01_1_f02_perform_key_equiv_shift_punctuation_dedup_and_cocoa_editing(void) {
  g_tests_run += 1;
  run_f02_shortcut_suite_for_mode(0, "sync");
  run_f02_shortcut_suite_for_mode(1, "vsync_coalescing");
  CHECK_EQ_I32(prism_bridge_runtime_is_clean(), 1, "f02: shared runtime strictly clean");
}

static void test_m03_2_f04_macos_appearance_hot_switch_multiwindow_and_effective_appearance(void) {
  g_tests_run += 1;
  @autoreleasepool {
    [NSApplication sharedApplication];
    NSAppearance *prev_app_appearance = [NSApp appearance];
    [NSApp setAppearance:[NSAppearance appearanceNamed:NSAppearanceNameAqua]];

    CHECK_EQ_I32(prism_bridge_probe_configure_external_app(5), PRISM_OK,
                 "m03_2 f04 configure appearance_probe_root (mode 5)");

    /* Part A: Single-window appearance hot-switch, system isolation, dedup & viewDidChangeEffectiveAppearance. */
    prism_macos_host_config_t cfg = prism_macos_host_default_config(PRISM_APP_KIND_CUSTOM);
    cfg.logical_width = 320.0;
    cfg.logical_height = 200.0;
    cfg.scale_factor = 1.0;
    cfg.vsync_coalescing = 0;
    cfg.caret_blink_interval_ms = 0;
    cfg.use_isolated_pasteboard = 1;
    cfg.appearance = PRISM_MACOS_APPEARANCE_SYSTEM;

    prism_macos_host_t *host = prism_macos_host_create(&cfg);
    CHECK(host != NULL, "m03_2 f04 single host created");
    if (host == NULL) {
      [NSApp setAppearance:prev_app_appearance];
      (void)prism_bridge_probe_configure_external_app(0);
      return;
    }

    CHECK_EQ_I32(prism_macos_host_render_frame(host), PRISM_OK, "m03_2 f04 frame 0");
    CHECK(prism_macos_host_find_drawn_text_id_ascii(host, "F04_APP=SYS SYS=0 EFF=0 OK=0") > 0,
          "m03_2 f04 initial Frame 0 synced to system Light");
    prism_macos_host_stats_t st0 = prism_macos_host_get_stats(host);
    CHECK_EQ_I32(st0.system_appearance_is_dark, 0, "m03_2 f04 initial sys dark == 0");
    CHECK_EQ_I32(st0.system_appearance_events_sent, 1, "m03_2 f04 initial sys sync sent once");

    /* 1. OS switches to DarkAqua + viewDidChangeEffectiveAppearance fires -> reactive SYS=1 EFF=1. */
    [NSApp setAppearance:[NSAppearance appearanceNamed:NSAppearanceNameDarkAqua]];
    CHECK_EQ_I32(prism_macos_host_trigger_effective_appearance_change_for_test(host), PRISM_OK,
                 "m03_2 f04 trigger viewDidChangeEffectiveAppearance (Dark)");
    CHECK(prism_macos_host_find_drawn_text_id_ascii(host, "F04_APP=SYS SYS=1 EFF=1 OK=0") > 0,
          "m03_2 f04 viewDidChangeEffectiveAppearance updated to Dark");
    prism_macos_host_stats_t st1 = prism_macos_host_get_stats(host);
    CHECK_EQ_I32(st1.system_appearance_is_dark, 1, "m03_2 f04 sys dark == 1");
    CHECK(st1.effective_appearance_change_count >= 1, "m03_2 f04 effective_appearance_change_count >= 1");
    int32_t sent_after_dark = st1.system_appearance_events_sent;

    /* 2. Redundant viewDidChangeEffectiveAppearance with unchanged system Dark is deduplicated. */
    CHECK_EQ_I32(prism_macos_host_trigger_effective_appearance_change_for_test(host), PRISM_OK,
                 "m03_2 f04 redundant viewDidChangeEffectiveAppearance");
    CHECK_EQ_I32(prism_macos_host_get_stats(host).system_appearance_events_sent, sent_after_dark,
                 "m03_2 f04 redundant system dark deduplicated");

    /* 3. MoonBit request_set_appearance(Light) via cmd 931 -> deferred lifecycle switches NSWindow
     *    to Aqua WITHOUT polluting system_is_dark (SYS stays 1, EFF becomes 0). */
    prism_host_event_t ev_light = prism_event_menu_command(931, PRISM_MENU_COMMAND_SOURCE_PROGRAMMATIC);
    CHECK_EQ_I32(prism_macos_host_dispatch_event(host, &ev_light), PRISM_OK, "m03_2 f04 cmd Light");
    CHECK_EQ_I32((int32_t)prism_macos_host_get_stats(host).active_appearance,
                 (int32_t)PRISM_MACOS_APPEARANCE_LIGHT,
                 "m03_2 f04 NSWindow appearance switched to LIGHT");
    CHECK_EQ_I32(prism_macos_host_get_stats(host).system_appearance_is_dark, 1,
                 "m03_2 f04 per-window Light override did not pollute system_is_dark");
    CHECK(prism_macos_host_find_drawn_text_id_ascii(host, "F04_APP=LIGHT SYS=1 EFF=0 OK=1") > 0,
          "m03_2 f04 reactive text shows LIGHT override with SYS=1 EFF=0");

    /* 4. While overridden to Light, OS switches to Aqua -> viewDidChangeEffectiveAppearance updates SYS=0,
     *    then OS switches back to DarkAqua (without direct callback), then MoonBit switches back to SYSTEM
     *    (cmd 930) -> macos_apply_appearance(SYSTEM) explicitly syncs system Dark so EFF immediately == 1! */
    [NSApp setAppearance:[NSAppearance appearanceNamed:NSAppearanceNameAqua]];
    CHECK_EQ_I32(prism_macos_host_trigger_effective_appearance_change_for_test(host), PRISM_OK,
                 "m03_2 f04 OS switches to Light while window overridden");
    CHECK(prism_macos_host_find_drawn_text_id_ascii(host, "F04_APP=LIGHT SYS=0 EFF=0 OK=1") > 0,
          "m03_2 f04 background system update to Light tracked while overridden");

    [NSApp setAppearance:[NSAppearance appearanceNamed:NSAppearanceNameDarkAqua]];
    prism_host_event_t ev_sys = prism_event_menu_command(930, PRISM_MENU_COMMAND_SOURCE_PROGRAMMATIC);
    CHECK_EQ_I32(prism_macos_host_dispatch_event(host, &ev_sys), PRISM_OK, "m03_2 f04 cmd System");
    CHECK_EQ_I32((int32_t)prism_macos_host_get_stats(host).active_appearance,
                 (int32_t)PRISM_MACOS_APPEARANCE_SYSTEM,
                 "m03_2 f04 NSWindow appearance restored to SYSTEM");
    CHECK(prism_macos_host_find_drawn_text_id_ascii(host, "F04_APP=SYS SYS=1 EFF=1 OK=2") > 0,
          "m03_2 f04 switching back to SYSTEM immediately synced live OS Dark");

    prism_session_diagnostics_t diag;
    memset(&diag, 0, sizeof(diag));
    size_t leaked = prism_macos_host_destroy(host, &diag, NULL);
    CHECK(leaked == 0U, "m03_2 f04 single host zero leaked texts");
    CHECK_EQ_I32(diag.is_strictly_clean, 1, "m03_2 f04 single host strictly clean");

    /* Part B: Multi-window (prism_macos_app_t) independent per-window appearance hot-switch. */
    [NSApp setAppearance:[NSAppearance appearanceNamed:NSAppearanceNameAqua]];
    prism_macos_app_config_t app_cfg = prism_macos_app_default_config();
    app_cfg.window_mode = PRISM_MACOS_WINDOW_MODE_HEADLESS;
    app_cfg.vsync_coalescing = 0;
    app_cfg.appearance = PRISM_MACOS_APPEARANCE_SYSTEM;
    prism_macos_app_t *app = prism_macos_app_create(&app_cfg);
    CHECK(app != NULL, "m03_2 f04 multiwindow app created");
    if (app != NULL) {
      prism_macos_host_config_t wcfg = prism_macos_host_default_config(PRISM_APP_KIND_CUSTOM);
      wcfg.logical_width = 320.0;
      wcfg.logical_height = 200.0;
      wcfg.vsync_coalescing = 0;
      wcfg.use_isolated_pasteboard = 1;
      prism_macos_host_t *w1 = prism_macos_app_create_window(app, &wcfg);
      CHECK(w1 != NULL, "m03_2 f04 app window 1 created");
      if (w1 != NULL) {
        CHECK_EQ_I32(prism_macos_host_render_frame(w1), PRISM_OK, "m03_2 f04 w1 frame 0");
        /* Open second window via deferred lifecycle cmd 933. */
        prism_host_event_t ev_open = prism_event_menu_command(933, PRISM_MENU_COMMAND_SOURCE_PROGRAMMATIC);
        CHECK_EQ_I32(prism_macos_host_dispatch_event(w1, &ev_open), PRISM_OK, "m03_2 f04 open child window");
        CHECK_EQ_I32(prism_macos_app_window_count(app), 2, "m03_2 f04 app now has 2 windows");
        prism_macos_host_t *w2 = prism_macos_app_window_at(app, 1);
        CHECK(w2 != NULL && w2 != w1, "m03_2 f04 w2 handle distinct");
        if (w2 != NULL) {
          /* w1 -> Dark (cmd 932), w2 -> Light (cmd 931). */
          prism_host_event_t ev_dark = prism_event_menu_command(932, PRISM_MENU_COMMAND_SOURCE_PROGRAMMATIC);
          CHECK_EQ_I32(prism_macos_host_dispatch_event(w1, &ev_dark), PRISM_OK, "m03_2 f04 w1 -> Dark");
          CHECK_EQ_I32(prism_macos_host_dispatch_event(w2, &ev_light), PRISM_OK, "m03_2 f04 w2 -> Light");
          CHECK_EQ_I32((int32_t)prism_macos_host_get_stats(w1).active_appearance,
                       (int32_t)PRISM_MACOS_APPEARANCE_DARK, "m03_2 f04 w1 is DARK");
          CHECK_EQ_I32((int32_t)prism_macos_host_get_stats(w2).active_appearance,
                       (int32_t)PRISM_MACOS_APPEARANCE_LIGHT, "m03_2 f04 w2 is LIGHT");
          CHECK(prism_macos_host_find_drawn_text_id_ascii(w1, "F04_APP=DARK SYS=0 EFF=1 OK=1") > 0,
                "m03_2 f04 w1 text DARK SYS=0 EFF=1");
          CHECK(prism_macos_host_find_drawn_text_id_ascii(w2, "F04_APP=LIGHT SYS=0 EFF=0 OK=1") > 0,
                "m03_2 f04 w2 text LIGHT SYS=0 EFF=0");

          /* OS switches to DarkAqua; w2 switches back to SYSTEM (cmd 930) while w1 stays DARK. */
          [NSApp setAppearance:[NSAppearance appearanceNamed:NSAppearanceNameDarkAqua]];
          CHECK_EQ_I32(prism_macos_host_dispatch_event(w2, &ev_sys), PRISM_OK, "m03_2 f04 w2 -> System");
          CHECK_EQ_I32((int32_t)prism_macos_host_get_stats(w2).active_appearance,
                       (int32_t)PRISM_MACOS_APPEARANCE_SYSTEM, "m03_2 f04 w2 restored SYSTEM");
          CHECK(prism_macos_host_find_drawn_text_id_ascii(w2, "F04_APP=SYS SYS=1 EFF=1 OK=2") > 0,
                "m03_2 f04 w2 synced OS Dark on SYSTEM");
          CHECK_EQ_I32((int32_t)prism_macos_host_get_stats(w1).active_appearance,
                       (int32_t)PRISM_MACOS_APPEARANCE_DARK, "m03_2 f04 w1 stayed DARK");
        }
      }
      CHECK(prism_macos_app_destroy(app) == 0U, "m03_2 f04 destroy multiwindow app zero leaks");
    }

    [NSApp setAppearance:prev_app_appearance];
    CHECK_EQ_I32(prism_bridge_probe_configure_external_app(0), PRISM_OK,
                 "m03_2 f04 reset external probe");
    CHECK_EQ_I32(prism_bridge_runtime_is_clean(), 1, "m03_2 f04 shared runtime strictly clean");
    printf("  [ok] m03_2_f04_macos_appearance_hot_switch_multiwindow_and_effective_appearance\n");
  }
}

static void test_m03_1_macos_editor_reactivity_focus_defaults_and_clipboard(void) {
  g_tests_run += 1;
  @autoreleasepool {
    CHECK_EQ_I32(prism_bridge_probe_configure_external_app(6), PRISM_OK,
                 "m03_1 configure editor_reactivity_clipboard_probe_root (mode 6)");

    prism_macos_host_config_t cfg = prism_macos_host_default_config(PRISM_APP_KIND_CUSTOM);
    cfg.logical_width = 480.0;
    cfg.logical_height = 200.0;
    cfg.scale_factor = 1.0;
    cfg.vsync_coalescing = 0;
    cfg.caret_blink_interval_ms = 0;
    cfg.use_isolated_pasteboard = 1;

    prism_macos_host_t *host = prism_macos_host_create(&cfg);
    CHECK(host != NULL, "m03_1 host created");
    if (host == NULL) {
      (void)prism_bridge_probe_configure_external_app(0);
      return;
    }

    CHECK_EQ_I32(prism_macos_host_render_frame(host), PRISM_OK, "m03_1 frame 0");
    CHECK(prism_macos_host_find_drawn_text_id_ascii(
              host, "ED_STATE C=init D=init CH=0 IN=0 SUB=0 BLK=0") > 0,
          "m03_1 initial reactive committed_text/display_text and 0 spurious callbacks");
    CHECK(prism_macos_host_find_drawn_text_id_ascii(host, "CLIP=none") > 0,
          "m03_1 initial clipboard status");

    /* 1. Phase 2b user on_key intercepts ArrowLeft with prevent_default() before Phase 2c editor default. */
    prism_host_event_t ev_left = prism_event_key(
        PRISM_KEY_KIND_DOWN, PRISM_KEY_CODE_ARROW_LEFT, 0, 0, NULL, 0);
    CHECK_EQ_I32(prism_macos_host_dispatch_event(host, &ev_left), PRISM_OK,
                 "m03_1 dispatch ArrowLeft");
    int32_t sel_loc = -1, sel_len = -1;
    CHECK_EQ_I32(prism_macos_host_ime_selected_range(host, &sel_loc, &sel_len), 1,
                 "m03_1 read selected range after intercepted ArrowLeft");
    CHECK_EQ_I32(sel_loc, 4, "m03_1 ArrowLeft prevented editor caret move (stays at 4)");
    CHECK_EQ_I32(sel_len, 0, "m03_1 selection length stays 0");
    CHECK(prism_macos_host_find_drawn_text_id_ascii(
              host, "ED_STATE C=init D=init CH=0 IN=0 SUB=0 BLK=1") > 0,
          "m03_1 user on_key ran and blocked ArrowLeft");

    /* 2. Unmodified Enter triggers MountedTextEditor::on_submit. */
    prism_host_event_t ev_enter = prism_event_key(
        PRISM_KEY_KIND_DOWN, PRISM_KEY_CODE_ENTER, 0, 0, NULL, 0);
    CHECK_EQ_I32(prism_macos_host_dispatch_event(host, &ev_enter), PRISM_OK,
                 "m03_1 dispatch Enter");
    CHECK(prism_macos_host_find_drawn_text_id_ascii(
              host, "ED_STATE C=init D=init CH=0 IN=0 SUB=1 BLK=1") > 0,
          "m03_1 Enter triggered on_submit");

    /* 3. Real NSTextInputClient setMarkedText updates display_text + on_input ONLY (not committed_text / on_change). */
    const uint16_t u16_ni[2] = {'n', 'i'};
    CHECK_EQ_I32(
        prism_macos_host_ime_set_marked_text(
            host, u16_ni, 2, 2, 0, PRISM_IME_NO_REPLACEMENT, 0),
        PRISM_OK,
        "m03_1 setMarkedText('ni')");
    CHECK(prism_macos_host_find_drawn_text_id_ascii(
              host, "ED_STATE C=init D=initni CH=0 IN=1 SUB=1 BLK=1") > 0,
          "m03_1 IME marked text updated display_text and on_input only");

    /* 4. Real NSTextInputClient insertText commits text and fires both on_change and on_input. */
    const uint16_t u16_x[1] = {'X'};
    CHECK_EQ_I32(
        prism_macos_host_ime_insert_text(host, u16_x, 1, PRISM_IME_NO_REPLACEMENT, 0),
        PRISM_OK,
        "m03_1 insertText('X')");
    CHECK(prism_macos_host_find_drawn_text_id_ascii(
              host, "ED_STATE C=initX D=initX CH=1 IN=2 SUB=1 BLK=1") > 0,
          "m03_1 IME insertText updated committed_text/display_text and fired on_change/on_input");

    /* 5. Programmatic bind_value update updates reactive texts WITHOUT triggering on_change/on_input. */
    prism_host_event_t ev_prog = prism_event_menu_command(
        940, PRISM_MENU_COMMAND_SOURCE_PROGRAMMATIC);
    CHECK_EQ_I32(prism_macos_host_dispatch_event(host, &ev_prog), PRISM_OK,
                 "m03_1 programmatic bind_value update");
    CHECK(prism_macos_host_find_drawn_text_id_ascii(
              host, "ED_STATE C=prog D=prog CH=1 IN=2 SUB=1 BLK=1") > 0,
          "m03_1 bind_value synced text without firing on_change/on_input");

    /* 6. ViewCtx::write_clipboard / read_clipboard roundtrip through real isolated macOS NSPasteboard. */
    prism_host_event_t ev_clip_w = prism_event_menu_command(
        941, PRISM_MENU_COMMAND_SOURCE_PROGRAMMATIC);
    CHECK_EQ_I32(prism_macos_host_dispatch_event(host, &ev_clip_w), PRISM_OK,
                 "m03_1 ViewCtx::write_clipboard");
    CHECK(prism_macos_host_find_drawn_text_id_ascii(host, "CLIP=W:1") > 0,
          "m03_1 ViewCtx::write_clipboard returned true");
    uint16_t pb_buf[32];
    int32_t pb_len = 0;
    CHECK_EQ_I32(prism_macos_host_pasteboard_read_utf16(host, pb_buf, 32, &pb_len), PRISM_OK,
                 "m03_1 read macOS NSPasteboard");
    CHECK(u16_equals_ascii(pb_buf, pb_len, "MACOS_CLIP_OK"),
          "m03_1 NSPasteboard contains MACOS_CLIP_OK");

    prism_host_event_t ev_clip_r = prism_event_menu_command(
        942, PRISM_MENU_COMMAND_SOURCE_PROGRAMMATIC);
    CHECK_EQ_I32(prism_macos_host_dispatch_event(host, &ev_clip_r), PRISM_OK,
                 "m03_1 ViewCtx::read_clipboard");
    CHECK(prism_macos_host_find_drawn_text_id_ascii(host, "CLIP=R:MACOS_CLIP_OK") > 0,
          "m03_1 ViewCtx::read_clipboard read MACOS_CLIP_OK");

    prism_session_diagnostics_t diag;
    prism_macos_host_stats_t final_st;
    CHECK_EQ_I32((int32_t)prism_macos_host_destroy(host, &diag, &final_st), 0,
                 "m03_1 destroy clean");
    CHECK_EQ_I32(diag.is_strictly_clean, 1, "m03_1 session strictly clean");
    CHECK_EQ_I32(prism_macos_menu_live_object_count(), 0, "m03_1 menu_live == 0");
    CHECK_EQ_I32(prism_macos_text_global_live_count(), 0, "m03_1 ct_live == 0");
    CHECK_EQ_I32(prism_bridge_probe_configure_external_app(0), PRISM_OK,
                 "m03_1 reset external probe");
    CHECK_EQ_I32(prism_bridge_runtime_is_clean(), 1, "m03_1 shared runtime strictly clean");
    printf("  [ok] m03_1_macos_editor_reactivity_focus_defaults_and_clipboard\n");
  }
}

static void test_m03_1_f01_macos_coretext_narrow_wrap_and_split_pane_convergence(void) {
  g_tests_run += 1;
  @autoreleasepool {
    CHECK_EQ_I32(prism_bridge_probe_configure_external_app(7), PRISM_OK,
                 "m03_1 f01 configure virtual_convergence_probe_root (mode 7)");

    prism_macos_host_config_t cfg = prism_macos_host_default_config(PRISM_APP_KIND_CUSTOM);
    cfg.logical_width = 800.0;
    cfg.logical_height = 480.0;
    cfg.scale_factor = 1.0;
    cfg.vsync_coalescing = 0;
    cfg.caret_blink_interval_ms = 0;
    cfg.use_isolated_pasteboard = 1;

    prism_macos_host_t *host = prism_macos_host_create(&cfg);
    CHECK(host != NULL, "m03_1 f01 host created");
    if (host == NULL) {
      (void)prism_bridge_probe_configure_external_app(0);
      return;
    }

    /* Frame 0: single frame must converge all 5 CJK+English narrow 360pt wrapped rows with zero overlap! */
    CHECK_EQ_I32(prism_macos_host_render_frame(host), PRISM_OK, "m03_1 f01 render frame 0");
    const prism_a11y_tree_t *tree = prism_macos_host_get_a11y_tree(host);
    CHECK(tree != NULL, "m03_1 f01 a11y tree available");

    const char *row_names[5] = {"F01Row-1", "F01Row-2", "F01Row-3", "F01Row-4", "F01Row-5"};
    const char *row_ids[5] = {"f01.row.1", "f01.row.2", "f01.row.3", "f01.row.4", "f01.row.5"};
    prism_rect_t narrow_rects[5];
    for (int i = 0; i < 5; i++) {
      const prism_a11y_node_t *rn =
          prism_a11y_tree_find_exposed_by_role_and_name(tree, PRISM_A11Y_ROLE_GROUP, row_names[i]);
      CHECK(rn != NULL, "m03_1 f01 narrow row node found on Frame 0");
      if (rn == NULL) {
        (void)prism_macos_host_destroy(host, NULL, NULL);
        (void)prism_bridge_probe_configure_external_app(0);
        return;
      }
      CHECK(prism_a11y_utf16_equals_ascii(rn->identifier_utf16, rn->identifier_utf16_len, row_ids[i]),
            "m03_1 f01 narrow row a11y_id matches");
      narrow_rects[i] = rn->bounds;
      CHECK(fabs(narrow_rects[i].width - 360.0) < 1.0, "m03_1 f01 narrow row width == 360pt");
    }

    /* Wrapped CJK+English rows (2, 3, 5) must be strictly taller than default 24pt and short rows (1, 4). */
    CHECK(narrow_rects[1].height > 40.0 && narrow_rects[1].height > narrow_rects[0].height + 16.0,
          "m03_1 f01 CoreText Row 2 (CJK+English) wrapped to multi-line height on Frame 0");
    CHECK(narrow_rects[2].height > 40.0 && narrow_rects[2].height > narrow_rects[0].height + 16.0,
          "m03_1 f01 CoreText Row 3 (CJK) wrapped to multi-line height on Frame 0");
    CHECK(narrow_rects[4].height > 40.0 && narrow_rects[4].height > narrow_rects[3].height + 16.0,
          "m03_1 f01 CoreText Row 5 (English) wrapped to multi-line height on Frame 0");

    /* Contiguous zero-overlap check across all 5 mounted rows on Frame 0. */
    for (int i = 0; i < 4; i++) {
      double prev_bottom = narrow_rects[i].y + narrow_rects[i].height;
      CHECK(fabs(prev_bottom - narrow_rects[i + 1].y) < 0.5,
            "m03_1 f01 Frame 0 adjacent rows contiguous with ZERO overlap");
    }

    /* Read back backing pixels to prove CoreText actually painted glyph pixels inside Row 2 & Row 3. */
    int32_t pw = 0, ph = 0;
    prism_macos_host_get_physical_size(host, &pw, &ph);
    size_t fb_bytes = (size_t)pw * (size_t)ph * 4U;
    uint8_t *fb = (uint8_t *)malloc(fb_bytes);
    CHECK(fb != NULL, "m03_1 f01 alloc fb");
    if (fb != NULL) {
      CHECK_EQ_I32(prism_macos_host_read_pixels(host, fb, fb_bytes), PRISM_OK, "m03_1 f01 read Frame 0 pixels");
      int32_t r2_dark = 0;
      int32_t y0 = (int32_t)ceil(narrow_rects[1].y) + 2;
      int32_t y1 = (int32_t)floor(narrow_rects[1].y + narrow_rects[1].height) - 2;
      for (int32_t py = y0; py < y1 && py < ph; py++) {
        for (int32_t px = 8; px < 352 && px < pw; px++) {
          uint8_t p[4];
          sample_pixel(fb, pw, ph, px, py, p);
          if (p[0] < 120 && p[1] < 120 && p[2] < 120) {
            r2_dark += 1;
          }
        }
      }
      CHECK(r2_dark > 80, "m03_1 f01 CoreText rendered visible dark glyphs inside Row 2 bounds");
      free(fb);
    }

    /* Idle frame after Frame 0 convergence must emit 0 layout patches, 0 text measures, and be no-op. */
    prism_host_event_t ev_idle = prism_event_idle_tick();
    CHECK_EQ_I32(prism_macos_host_dispatch_event(host, &ev_idle), PRISM_OK, "m03_1 f01 dispatch IdleTick");
    prism_frame_stats_t idle_fs;
    memset(&idle_fs, 0, sizeof(idle_fs));
    CHECK_EQ_I32(prism_macos_host_get_frame_stats(host, &idle_fs), PRISM_OK, "m03_1 f01 read idle frame stats");
    CHECK_EQ_I32(idle_fs.layout_patches, 0, "m03_1 f01 post-convergence idle layout_patches == 0");
    CHECK_EQ_I32(idle_fs.text_measure_calls, 0, "m03_1 f01 post-convergence idle text_measure_calls == 0");
    CHECK_EQ_I32(idle_fs.is_noop, 1, "m03_1 f01 post-convergence idle is_noop == 1");

    /* Verify MoonBit VirtualList::stats().height_writebacks > 0 via cmd 950. */
    prism_host_event_t ev_snap = prism_event_menu_command(950, PRISM_MENU_COMMAND_SOURCE_PROGRAMMATIC);
    CHECK_EQ_I32(prism_macos_host_dispatch_event(host, &ev_snap), PRISM_OK, "m03_1 f01 snapshot narrow stats");
    CHECK(prism_macos_host_find_drawn_text_id_ascii(host, "F01_WB_OK W=360 GREW=1 TALL=1") > 0,
          "m03_1 f01 MoonBit reported height_writebacks > 0 at W=360");

    /* Real AppKit NSEvent SplitPane divider drag: widen pane_a from 360pt -> 620pt in a SINGLE drag frame! */
    CHECK_EQ_I32(prism_macos_host_send_ns_mouse_down(host, 364.0, 200.0, PRISM_MOUSE_BUTTON_LEFT, 1, 0),
                 PRISM_OK, "m03_1 f01 SplitPane divider mouseDown");
    CHECK_EQ_I32(prism_macos_host_send_ns_mouse_drag(host, 624.0, 200.0, PRISM_MOUSE_BUTTON_LEFT, 0),
                 PRISM_OK, "m03_1 f01 SplitPane divider mouseDragged to 624pt");

    /* Immediately after the single mouseDragged frame (zero extra frames), all rows must have converged to 620pt! */
    tree = prism_macos_host_get_a11y_tree(host);
    prism_rect_t wide_rects[5];
    for (int i = 0; i < 5; i++) {
      const prism_a11y_node_t *rn =
          prism_a11y_tree_find_exposed_by_role_and_name(tree, PRISM_A11Y_ROLE_GROUP, row_names[i]);
      CHECK(rn != NULL, "m03_1 f01 wide row node found on single drag frame");
      if (rn == NULL) {
        (void)prism_macos_host_destroy(host, NULL, NULL);
        (void)prism_bridge_probe_configure_external_app(0);
        return;
      }
      wide_rects[i] = rn->bounds;
      CHECK(fabs(wide_rects[i].width - 620.0) < 1.0, "m03_1 f01 widened row width == 620pt in single frame");
    }
    CHECK(wide_rects[1].height < narrow_rects[1].height - 8.0,
          "m03_1 f01 Row 2 shrank under CoreText re-wrap when widened 360pt -> 620pt");
    CHECK(wide_rects[2].height < narrow_rects[2].height - 8.0,
          "m03_1 f01 Row 3 shrank under CoreText re-wrap when widened 360pt -> 620pt");
    CHECK(wide_rects[4].height < narrow_rects[4].height - 8.0,
          "m03_1 f01 Row 5 shrank under CoreText re-wrap when widened 360pt -> 620pt");
    for (int i = 0; i < 4; i++) {
      double prev_bottom = wide_rects[i].y + wide_rects[i].height;
      CHECK(fabs(prev_bottom - wide_rects[i + 1].y) < 0.5,
            "m03_1 f01 widened single-frame adjacent rows contiguous with ZERO overlap");
    }

    CHECK_EQ_I32(prism_macos_host_send_ns_mouse_up(host, 624.0, 200.0, PRISM_MOUSE_BUTTON_LEFT, 1, 0),
                 PRISM_OK, "m03_1 f01 SplitPane divider mouseUp");
    CHECK_EQ_I32(prism_macos_host_dispatch_event(host, &ev_snap), PRISM_OK, "m03_1 f01 snapshot wide stats");
    CHECK(prism_macos_host_find_drawn_text_id_ascii(host, "F01_WB_OK W=620 GREW=1 TALL=1") > 0,
          "m03_1 f01 MoonBit reported additional height_writebacks after widening to W=620");

    prism_session_diagnostics_t diag;
    prism_macos_host_stats_t final_st;
    CHECK_EQ_I32((int32_t)prism_macos_host_destroy(host, &diag, &final_st), 0, "m03_1 f01 destroy clean");
    CHECK_EQ_I32(diag.is_strictly_clean, 1, "m03_1 f01 session strictly clean");
    CHECK_EQ_I32(prism_macos_text_global_live_count(), 0, "m03_1 f01 ct_live == 0");
    CHECK_EQ_I32(prism_macos_text_global_retain_anomalies(), 0, "m03_1 f01 ct_retain_anomalies == 0");
    CHECK_EQ_I32(prism_macos_a11y_live_element_count(), 0, "m03_1 f01 a11y_live == 0");
    CHECK_EQ_I32(prism_macos_menu_live_object_count(), 0, "m03_1 f01 menu_live == 0");
    CHECK_EQ_I32(prism_macos_host_global_image_live_count(), 0, "m03_1 f01 image_live == 0");
    CHECK_EQ_I32(prism_bridge_probe_configure_external_app(0), PRISM_OK, "m03_1 f01 reset external probe");
    CHECK_EQ_I32(prism_bridge_runtime_is_clean(), 1, "m03_1 f01 runtime_clean == 1");
    printf("  [ok] m03_1_f01_macos_coretext_narrow_wrap_and_split_pane_convergence "
           "(r2:%.1f->%.1f r3:%.1f->%.1f r5:%.1f->%.1f, zero_overlap=1, ct_live=0)\n",
           narrow_rects[1].height, wide_rects[1].height,
           narrow_rects[2].height, wide_rects[2].height,
           narrow_rects[4].height, wide_rects[4].height);
  }
}

static void test_m03_1_f02_macos_secure_editor_e2e_coretext_a11y_and_toggle(void) {
  g_tests_run += 1;
  @autoreleasepool {
    CHECK_EQ_I32(prism_bridge_probe_configure_external_app(8), PRISM_OK,
                 "m03_1 f02 configure secure_editor_probe_root (mode 8)");

    prism_macos_host_config_t cfg = prism_macos_host_default_config(PRISM_APP_KIND_CUSTOM);
    cfg.logical_width = 480.0;
    cfg.logical_height = 240.0;
    cfg.scale_factor = 1.0;
    cfg.vsync_coalescing = 0;
    cfg.caret_blink_interval_ms = 0;
    cfg.use_isolated_pasteboard = 1;

    prism_macos_host_t *host = prism_macos_host_create(&cfg);
    CHECK(host != NULL, "m03_1 f02 host created");
    if (host == NULL) {
      (void)prism_bridge_probe_configure_external_app(0);
      return;
    }

    /* Seed isolated pasteboard with sentinel before any editor operation. */
    const uint16_t keep_u16[7] = {'K', 'E', 'E', 'P', '_', 'M', 'E'};
    CHECK_EQ_I32(prism_macos_host_pasteboard_write_utf16(host, keep_u16, 7), PRISM_OK,
                 "m03_1 f02 seed isolated pasteboard");

    /* Frame 0 in secure mode. */
    CHECK_EQ_I32(prism_macos_host_render_frame(host), PRISM_OK, "m03_1 f02 render frame 0");
    CHECK(prism_macos_host_find_drawn_text_id_ascii(host, "SEC_META REV=0 LEN=17 MATCH=0") > 0,
          "m03_1 f02 business committed_text length is 17");
    CHECK_EQ_I32(prism_macos_host_find_drawn_text_id_ascii(host, "sk-live 1234-abcd"), 0,
                 "m03_1 f02 ZERO plaintext in CoreText drawn texts on Frame 0");

    /* IME attributedSubstringForProposedRange returns 17 U+2022 bullets, zero plaintext. */
    uint16_t sub_buf[64];
    int32_t act_start = 0, act_len = 0, sub_len = 0;
    CHECK_EQ_I32(
        prism_macos_host_ime_attributed_substring(host, 0, 32, &act_start, &act_len, sub_buf, 64, &sub_len),
        PRISM_OK, "m03_1 f02 IME substring query");
    CHECK_EQ_I32(sub_len, 17, "m03_1 f02 IME substring len == 17");
    for (int32_t i = 0; i < sub_len; i++) {
      CHECK_EQ_I32((int32_t)sub_buf[i], 0x2022, "m03_1 f02 IME substring unit is U+2022 bullet");
    }

    /* Real AppKit NSAccessibilityElement from real @app.text_editor exposes SecureTextFieldSubrole + bullets. */
    @autoreleasepool {
      NSView *view = prism_macos_host_get_nsview(host);
      CHECK(view != nil, "m03_1 f02 NSView non-nil");
      PrismA11yElement *edElem = find_a11y_element(
          view, NSAccessibilityTextFieldRole, NSAccessibilitySecureTextFieldSubrole, @"Secret API Key");
      CHECK(edElem != nil, "m03_1 f02 real @app.text_editor exposes NSAccessibilitySecureTextFieldSubrole");
      if (edElem != nil) {
        CHECK([[edElem accessibilityIdentifier] isEqualToString:@"f02.secure.editor"],
              "m03_1 f02 a11y identifier == f02.secure.editor");
        NSString *val = [edElem accessibilityValue];
        CHECK(val != nil && [val length] == 17, "m03_1 f02 a11y value length == 17");
        if (val != nil && [val length] == 17) {
          for (NSUInteger i = 0; i < 17; i++) {
            CHECK([val characterAtIndex:i] == 0x2022, "m03_1 f02 a11y value char is U+2022 bullet");
          }
        }
      }

      /* Cmd+A, Cmd+C, Cmd+X must NOT write plaintext to macOS NSPasteboard or delete text. */
      const uint16_t u16_a[1] = {'a'};
      const uint16_t u16_c[1] = {'c'};
      const uint16_t u16_x[1] = {'x'};
      CHECK_EQ_I32(prism_macos_host_send_ns_key_down(host, 0x00, u16_a, 1, u16_a, 1, PRISM_MODIFIER_META, 0),
                   PRISM_OK, "m03_1 f02 Cmd+A");
      CHECK_EQ_I32(prism_macos_host_send_ns_key_down(host, 0x08, u16_c, 1, u16_c, 1, PRISM_MODIFIER_META, 0),
                   PRISM_OK, "m03_1 f02 Cmd+C blocked");
      CHECK_EQ_I32(prism_macos_host_send_ns_key_down(host, 0x07, u16_x, 1, u16_x, 1, PRISM_MODIFIER_META, 0),
                   PRISM_OK, "m03_1 f02 Cmd+X blocked");
      uint16_t pb_buf[32];
      int32_t pb_len = 0;
      CHECK_EQ_I32(prism_macos_host_pasteboard_read_utf16(host, pb_buf, 32, &pb_len), PRISM_OK,
                   "m03_1 f02 read pasteboard after Cmd+C/X");
      CHECK(u16_equals_ascii(pb_buf, pb_len, "KEEP_ME"), "m03_1 f02 NSPasteboard untouched (zero clipboard leak)");
      /* Cmd+X was a strict no-op: IME substring and a11y value remain 17 masked bullets. */
      CHECK_EQ_I32(
          prism_macos_host_ime_attributed_substring(host, 0, 32, &act_start, &act_len, sub_buf, 64, &sub_len),
          PRISM_OK, "m03_1 f02 IME substring after Cmd+X");
      CHECK_EQ_I32(sub_len, 17, "m03_1 f02 Cmd+X did not mutate secure text (len stays 17)");
      if (edElem != nil) {
        NSString *val_after_x = [edElem accessibilityValue];
        CHECK(val_after_x != nil && [val_after_x length] == 17,
              "m03_1 f02 a11y value stays 17 bullets after blocked Cmd+X");
      }

      /* Move caret to end and type '!' via NSTextInputClient insertText -> on_change gets plaintext, a11y & CoreText stay masked. */
      prism_host_event_t ev_right = prism_event_key(PRISM_KEY_KIND_DOWN, PRISM_KEY_CODE_ARROW_RIGHT, 0, 0, NULL, 0);
      CHECK_EQ_I32(prism_macos_host_dispatch_event(host, &ev_right), PRISM_OK, "m03_1 f02 ArrowRight collapse selection");
      const uint16_t u16_bang[1] = {'!'};
      CHECK_EQ_I32(prism_macos_host_ime_insert_text(host, u16_bang, 1, PRISM_IME_NO_REPLACEMENT, 0),
                   PRISM_OK, "m03_1 f02 insertText('!')");
      CHECK(prism_macos_host_find_drawn_text_id_ascii(host, "SEC_META REV=0 LEN=18 MATCH=2") > 0,
            "m03_1 f02 on_change received real plaintext 'sk-live 1234-abcd!'");
      CHECK_EQ_I32(prism_macos_host_find_drawn_text_id_ascii(host, "sk-live 1234-abcd!"), 0,
                   "m03_1 f02 ZERO plaintext in CoreText after typing");
      if (edElem != nil) {
        NSString *val18 = [edElem accessibilityValue];
        CHECK(val18 != nil && [val18 length] == 18, "m03_1 f02 a11y value grew to 18 bullets");
        if (val18 != nil && [val18 length] == 18) {
          CHECK([val18 characterAtIndex:17] == 0x2022, "m03_1 f02 18th char masked");
        }
      }

      /* Runtime toggle reveal (secure: true -> false) updates CoreText, IME & NSAccessibility in ONE single frame! */
      prism_host_event_t ev_toggle = prism_event_menu_command(960, PRISM_MENU_COMMAND_SOURCE_PROGRAMMATIC);
      CHECK_EQ_I32(prism_macos_host_dispatch_event(host, &ev_toggle), PRISM_OK, "m03_1 f02 toggle reveal ON");
      CHECK(prism_macos_host_find_drawn_text_id_ascii(host, "SEC_META REV=1 LEN=18 MATCH=2") > 0,
            "m03_1 f02 reveal signal updated");
      CHECK(prism_macos_host_find_drawn_text_id_ascii(host, "sk-live 1234-abcd!") > 0,
            "m03_1 f02 CoreText now renders revealed plaintext in same frame");
      if (edElem != nil) {
        CHECK([edElem accessibilitySubrole] == nil,
              "m03_1 f02 NSAccessibility subrole cleared to nil on reveal");
        CHECK([[edElem accessibilityValue] isEqualToString:@"sk-live 1234-abcd!"],
              "m03_1 f02 NSAccessibility value shows plaintext on reveal");
      }
      CHECK_EQ_I32(
          prism_macos_host_ime_attributed_substring(host, 0, 32, &act_start, &act_len, sub_buf, 64, &sub_len),
          PRISM_OK, "m03_1 f02 IME substring on reveal");
      CHECK(u16_equals_ascii(sub_buf, sub_len, "sk-live 1234-abcd!"),
            "m03_1 f02 IME substring matches revealed plaintext");

      /* Runtime toggle mask back (secure: false -> true) immediately re-masks CoreText, IME & NSAccessibility! */
      CHECK_EQ_I32(prism_macos_host_dispatch_event(host, &ev_toggle), PRISM_OK, "m03_1 f02 toggle reveal OFF");
      CHECK_EQ_I32(prism_macos_host_find_drawn_text_id_ascii(host, "sk-live 1234-abcd!"), 0,
                   "m03_1 f02 plaintext purged from CoreText drawn texts after re-mask");
      if (edElem != nil) {
        CHECK([[edElem accessibilitySubrole] isEqualToString:NSAccessibilitySecureTextFieldSubrole],
              "m03_1 f02 NSAccessibilitySecureTextFieldSubrole restored on re-mask");
        NSString *val_remask = [edElem accessibilityValue];
        CHECK(val_remask != nil && [val_remask length] == 18 && [val_remask characterAtIndex:0] == 0x2022,
              "m03_1 f02 NSAccessibility value re-masked to 18 bullets");
      }
      CHECK_EQ_I32(
          prism_macos_host_ime_attributed_substring(host, 0, 32, &act_start, &act_len, sub_buf, 64, &sub_len),
          PRISM_OK, "m03_1 f02 IME substring after re-mask");
      CHECK_EQ_I32(sub_len, 18, "m03_1 f02 IME substring len == 18 after re-mask");
      for (int32_t i = 0; i < sub_len; i++) {
        CHECK_EQ_I32((int32_t)sub_buf[i], 0x2022, "m03_1 f02 IME substring unit re-masked to U+2022");
      }
      edElem = nil;
    }

    prism_session_diagnostics_t diag;
    prism_macos_host_stats_t final_st;
    CHECK_EQ_I32((int32_t)prism_macos_host_destroy(host, &diag, &final_st), 0, "m03_1 f02 destroy clean");
    CHECK_EQ_I32(diag.is_strictly_clean, 1, "m03_1 f02 session strictly clean");
    CHECK_EQ_I32(prism_macos_text_global_live_count(), 0, "m03_1 f02 ct_live == 0");
    CHECK_EQ_I32(prism_macos_text_global_retain_anomalies(), 0, "m03_1 f02 ct_retain_anomalies == 0");
    CHECK_EQ_I32(prism_macos_a11y_live_element_count(), 0, "m03_1 f02 a11y_live == 0");
    CHECK_EQ_I32(prism_macos_menu_live_object_count(), 0, "m03_1 f02 menu_live == 0");
    CHECK_EQ_I32(prism_macos_host_global_image_live_count(), 0, "m03_1 f02 image_live == 0");
    CHECK_EQ_I32(prism_bridge_probe_configure_external_app(0), PRISM_OK, "m03_1 f02 reset external probe");
    CHECK_EQ_I32(prism_bridge_runtime_is_clean(), 1, "m03_1 f02 runtime_clean == 1");
    printf("  [ok] m03_1_f02_macos_secure_editor_e2e_coretext_a11y_and_toggle "
           "(zero_plaintext/SecureTextFieldSubrole/clipboard_block/toggle=OK, ct_live=0)\n");
  }
}

static void test_m03_1_f03_macos_multiwindow_custom_kind_and_appearance_passthrough(void) {
  g_tests_run += 1;
  @autoreleasepool {
    [NSApplication sharedApplication];
    NSAppearance *prev_app_appearance = [NSApp appearance];
    [NSApp setAppearance:[NSAppearance appearanceNamed:NSAppearanceNameAqua]];

    CHECK_EQ_I32(prism_bridge_probe_configure_external_app(9), PRISM_OK,
                 "m03_1 f03 configure mode 9 (Dark, kinds 100/101/102)");
    prism_initial_window_config_t init_cfg;
    memset(&init_cfg, 0, sizeof(init_cfg));
    CHECK_EQ_I32(prism_bridge_query_initial_window_config(&init_cfg), PRISM_OK,
                 "m03_1 f03 query initial_window_config (Dark)");
    CHECK_EQ_I32(init_cfg.has_config, 1, "m03_1 f03 has_config == 1");
    CHECK_EQ_I32(init_cfg.appearance, PRISM_WINDOW_APPEARANCE_DARK, "m03_1 f03 config appearance == DARK");

    /* Open concurrent multi-window hosts for custom kinds 100, 101, 102 + kind 101 with System C-config
     * (proving MoonBit window_create_with_platform itself inherits Dark from initial_window_config!). */
    prism_macos_host_config_t cfg100 = prism_macos_host_default_config(100);
    prism_macos_host_apply_initial_window_config(&cfg100, &init_cfg);
    cfg100.window_mode = PRISM_MACOS_WINDOW_MODE_HEADLESS;
    cfg100.use_isolated_pasteboard = 1;

    prism_macos_host_config_t cfg101 = prism_macos_host_default_config(101);
    prism_macos_host_apply_initial_window_config(&cfg101, &init_cfg);
    cfg101.window_mode = PRISM_MACOS_WINDOW_MODE_HEADLESS;
    cfg101.use_isolated_pasteboard = 1;

    prism_macos_host_config_t cfg102 = prism_macos_host_default_config(102);
    prism_macos_host_apply_initial_window_config(&cfg102, &init_cfg);
    cfg102.window_mode = PRISM_MACOS_WINDOW_MODE_HEADLESS;
    cfg102.use_isolated_pasteboard = 1;

    prism_macos_host_config_t cfg101_raw = prism_macos_host_default_config(101);
    cfg101_raw.logical_width = 420.0;
    cfg101_raw.logical_height = 240.0;
    cfg101_raw.appearance = PRISM_MACOS_APPEARANCE_SYSTEM;
    cfg101_raw.use_isolated_pasteboard = 1;

    prism_macos_host_t *w100 = prism_macos_host_create(&cfg100);
    prism_macos_host_t *w101 = prism_macos_host_create(&cfg101);
    prism_macos_host_t *w102 = prism_macos_host_create(&cfg102);
    prism_macos_host_t *w101_raw = prism_macos_host_create(&cfg101_raw);
    CHECK(w100 != NULL && w101 != NULL && w102 != NULL && w101_raw != NULL,
          "m03_1 f03 created 4 concurrent custom-kind macOS windows (100/101/102)");

    /* Unregistered custom kind 199 must fail cleanly. */
    prism_macos_host_config_t cfg199 = prism_macos_host_default_config(199);
    CHECK(prism_macos_host_create(&cfg199) == NULL, "m03_1 f03 unregistered kind 199 rejected");

    if (w100 != NULL && w101 != NULL && w102 != NULL && w101_raw != NULL) {
      CHECK_EQ_I32(prism_macos_host_render_frame(w100), PRISM_OK, "m03_1 f03 render w100");
      CHECK_EQ_I32(prism_macos_host_render_frame(w101), PRISM_OK, "m03_1 f03 render w101");
      CHECK_EQ_I32(prism_macos_host_render_frame(w102), PRISM_OK, "m03_1 f03 render w102");
      CHECK_EQ_I32(prism_macos_host_render_frame(w101_raw), PRISM_OK, "m03_1 f03 render w101_raw");

      CHECK(prism_macos_host_find_drawn_text_id_ascii(w100, "F03_KIND=100 APP=DARK EFF=1") > 0,
            "m03_1 f03 w100 mounted custom kind 100 with Dark appearance");
      CHECK(prism_macos_host_find_drawn_text_id_ascii(w101, "F03_KIND=101 APP=DARK EFF=1") > 0,
            "m03_1 f03 w101 mounted custom kind 101 with Dark appearance");
      CHECK(prism_macos_host_find_drawn_text_id_ascii(w102, "F03_KIND=102 APP=DARK EFF=1") > 0,
            "m03_1 f03 w102 mounted custom kind 102 with Dark appearance");
      CHECK(prism_macos_host_find_drawn_text_id_ascii(w101_raw, "F03_KIND=101 APP=DARK EFF=1") > 0,
            "m03_1 f03 window_create_with_platform(101) inherited Dark appearance from initial_window_config");

      CHECK_EQ_I32((int32_t)prism_macos_host_get_stats(w100).active_appearance,
                   (int32_t)PRISM_MACOS_APPEARANCE_DARK, "m03_1 f03 w100 NSWindow Dark");
      CHECK_EQ_I32((int32_t)prism_macos_host_get_stats(w101).active_appearance,
                   (int32_t)PRISM_MACOS_APPEARANCE_DARK, "m03_1 f03 w101 NSWindow Dark");
      CHECK_EQ_I32((int32_t)prism_macos_host_get_stats(w102).active_appearance,
                   (int32_t)PRISM_MACOS_APPEARANCE_DARK, "m03_1 f03 w102 NSWindow Dark");
    }

    prism_session_diagnostics_t d;
    if (w100 != NULL) {
      CHECK_EQ_I32((int32_t)prism_macos_host_destroy(w100, &d, NULL), 0, "m03_1 f03 destroy w100");
      CHECK_EQ_I32(d.is_window_strictly_clean, 1, "m03_1 f03 w100 per-window strictly clean");
    }
    if (w101 != NULL) {
      CHECK_EQ_I32((int32_t)prism_macos_host_destroy(w101, &d, NULL), 0, "m03_1 f03 destroy w101");
      CHECK_EQ_I32(d.is_window_strictly_clean, 1, "m03_1 f03 w101 per-window strictly clean");
    }
    if (w102 != NULL) {
      CHECK_EQ_I32((int32_t)prism_macos_host_destroy(w102, &d, NULL), 0, "m03_1 f03 destroy w102");
      CHECK_EQ_I32(d.is_window_strictly_clean, 1, "m03_1 f03 w102 per-window strictly clean");
    }
    if (w101_raw != NULL) {
      CHECK_EQ_I32((int32_t)prism_macos_host_destroy(w101_raw, &d, NULL), 0, "m03_1 f03 destroy w101_raw");
      CHECK_EQ_I32(d.is_strictly_clean, 1, "m03_1 f03 last concurrent window strictly clean");
    }

    /* Mode 10 (Light initial_window_config) while OS is DarkAqua -> kind 101 inherits Light! */
    [NSApp setAppearance:[NSAppearance appearanceNamed:NSAppearanceNameDarkAqua]];
    CHECK_EQ_I32(prism_bridge_probe_configure_external_app(10), PRISM_OK,
                 "m03_1 f03 configure mode 10 (Light, kind 101)");
    prism_macos_host_t *w101_light = prism_macos_host_create(&cfg101_raw);
    CHECK(w101_light != NULL, "m03_1 f03 created kind 101 Light window");
    if (w101_light != NULL) {
      CHECK_EQ_I32(prism_macos_host_render_frame(w101_light), PRISM_OK, "m03_1 f03 render w101_light");
      CHECK(prism_macos_host_find_drawn_text_id_ascii(w101_light, "F03_KIND=101 APP=LIGHT EFF=0") > 0,
            "m03_1 f03 kind 101 inherited Light appearance even when OS is DarkAqua");
      CHECK_EQ_I32((int32_t)prism_macos_host_destroy(w101_light, &d, NULL), 0, "m03_1 f03 destroy w101_light");
      CHECK_EQ_I32(d.is_strictly_clean, 1, "m03_1 f03 w101_light clean");
    }

    /* Mode 0 cleans up custom kinds 100/101/102; kind 101 is rejected while built-in kind 0 still works! */
    CHECK_EQ_I32(prism_bridge_probe_configure_external_app(0), PRISM_OK, "m03_1 f03 reset mode 0");
    CHECK(prism_macos_host_create(&cfg101_raw) == NULL, "m03_1 f03 kind 101 rejected after mode 0 cleanup");
    prism_macos_host_config_t cfg_counter = prism_macos_host_default_config(PRISM_APP_KIND_COUNTER);
    prism_macos_host_t *w_cnt = prism_macos_host_create(&cfg_counter);
    CHECK(w_cnt != NULL, "m03_1 f03 built-in Counter still mounts cleanly");
    if (w_cnt != NULL) {
      CHECK_EQ_I32(prism_macos_host_render_frame(w_cnt), PRISM_OK, "m03_1 f03 render built-in Counter");
      CHECK(prism_macos_host_find_drawn_text_id_ascii(w_cnt, "Count: 0") > 0,
            "m03_1 f03 built-in Counter rendered Count: 0");
      CHECK_EQ_I32((int32_t)prism_macos_host_destroy(w_cnt, &d, NULL), 0, "m03_1 f03 destroy built-in Counter");
      CHECK_EQ_I32(d.is_strictly_clean, 1, "m03_1 f03 built-in Counter clean");
    }

    [NSApp setAppearance:prev_app_appearance];
    CHECK_EQ_I32(prism_macos_text_global_live_count(), 0, "m03_1 f03 ct_live == 0");
    CHECK_EQ_I32(prism_macos_text_global_retain_anomalies(), 0, "m03_1 f03 ct_retain_anomalies == 0");
    CHECK_EQ_I32(prism_macos_a11y_live_element_count(), 0, "m03_1 f03 a11y_live == 0");
    CHECK_EQ_I32(prism_macos_menu_live_object_count(), 0, "m03_1 f03 menu_live == 0");
    CHECK_EQ_I32(prism_macos_host_global_image_live_count(), 0, "m03_1 f03 image_live == 0");
    CHECK_EQ_I32(prism_bridge_runtime_is_clean(), 1, "m03_1 f03 runtime_clean == 1");
    printf("  [ok] m03_1_f03_macos_multiwindow_custom_kind_and_appearance_passthrough "
           "(kinds=100/101/102, Dark/Light/cleanup=OK, ct_live=0)\n");
  }
}

typedef struct m01_macos_open_hook_rec {
  int32_t legacy_calls;
  int32_t token_calls;
  uint64_t last_token;
} m01_macos_open_hook_rec_t;

static prism_macos_host_t *m01_macos_legacy_open_hook(
    void *user_data,
    prism_macos_app_t *app,
    prism_macos_host_t *parent_host,
    int32_t app_kind,
    double width,
    double height,
    const char *title_utf8,
    uint32_t flags) {
  (void)parent_host;
  (void)flags;
  m01_macos_open_hook_rec_t *rec = (m01_macos_open_hook_rec_t *)user_data;
  rec->legacy_calls += 1;
  prism_macos_host_config_t cfg = prism_macos_host_default_config(app_kind);
  cfg.logical_width = width;
  cfg.logical_height = height;
  cfg.title_utf8 = title_utf8;
  return prism_macos_app_create_window(app, &cfg);
}

static prism_macos_host_t *m01_macos_token_open_hook(
    void *user_data,
    prism_macos_app_t *app,
    prism_macos_host_t *parent_host,
    int32_t app_kind,
    double width,
    double height,
    const char *title_utf8,
    uint32_t flags,
    uint64_t spawn_token) {
  (void)parent_host;
  (void)flags;
  m01_macos_open_hook_rec_t *rec = (m01_macos_open_hook_rec_t *)user_data;
  rec->token_calls += 1;
  rec->last_token = spawn_token;
  prism_macos_host_config_t cfg = prism_macos_host_default_config(app_kind);
  cfg.logical_width = width;
  cfg.logical_height = height;
  cfg.title_utf8 = title_utf8;
  cfg.spawn_token = spawn_token;
  return prism_macos_app_create_window(app, &cfg);
}

static void test_m01_macos_prealloc_handle_spawn_token_hooks_and_raise_window(void) {
  g_tests_run += 1;
  @autoreleasepool {
    CHECK_EQ_I32(prism_bridge_probe_configure_external_app(11), PRISM_OK,
                 "m01 macos: configure mode 11");
    prism_macos_app_config_t acfg = prism_macos_app_default_config();
    prism_macos_app_t *app = prism_macos_app_create(&acfg);
    CHECK(app != NULL, "m01 macos: app create");

    /* 1. Window 1 with explicit spawn_token -> Frame 0 draws pre-allocated handle & token. */
    uint64_t tok1 = 0xAABBCCDDEEFF0011ULL;
    prism_macos_host_config_t cfg1 = prism_macos_host_default_config(PRISM_APP_KIND_CUSTOM);
    cfg1.logical_width = 360.0;
    cfg1.logical_height = 200.0;
    cfg1.spawn_token = tok1;
    prism_macos_host_t *w1 = prism_macos_app_create_window(app, &cfg1);
    CHECK(w1 != NULL, "m01 macos: create w1");
    CHECK_EQ_I32(prism_macos_host_render_frame(w1), PRISM_OK, "m01 macos: render w1");
    uint64_t h1 = prism_macos_host_get_window_handle(w1);
    CHECK(prism_window_handle_is_valid(h1), "m01 macos: h1 valid");

    char exp1[128];
    snprintf(exp1, sizeof(exp1), "MW_CTX H=%llu T=%llu",
             (unsigned long long)h1, (unsigned long long)tok1);
    CHECK(prism_macos_host_find_drawn_text_id_ascii(w1, exp1) > 0,
          "m01 macos: w1 root(ctx) line 1 read pre-allocated h1 and tok1");

    /* 2. Default open_window factory propagates spawn_token = 0x1122334455667788ULL to child window. */
    prism_host_event_t ev_open = prism_event_menu_command(961, PRISM_MENU_COMMAND_SOURCE_PROGRAMMATIC);
    CHECK_EQ_I32(prism_macos_host_dispatch_event(w1, &ev_open), PRISM_OK, "m01 macos: cmd 961 default");
    CHECK_EQ_I32(prism_macos_app_window_count(app), 2, "m01 macos: child window created");
    prism_macos_host_t *w2 = prism_macos_app_window_at(app, 1);
    CHECK(w2 != NULL, "m01 macos: w2 exists");
    uint64_t h2 = prism_macos_host_get_window_handle(w2);
    char exp2[128];
    snprintf(exp2, sizeof(exp2), "MW_CTX H=%llu T=%llu",
             (unsigned long long)h2, (unsigned long long)0x1122334455667788ULL);
    CHECK(prism_macos_host_find_drawn_text_id_ascii(w2, exp2) > 0,
          "m01 macos: w2 default factory propagated spawn_token into root(ctx)");

    /* 3. Cross-window RaiseWindow from w2 targeting w1 (or self) updates app & target host stats. */
    prism_host_event_t ev_raise_self = prism_event_menu_command(962, PRISM_MENU_COMMAND_SOURCE_PROGRAMMATIC);
    CHECK_EQ_I32(prism_macos_host_dispatch_event(w2, &ev_raise_self), PRISM_OK, "m01 macos: w2 raise self");
    prism_macos_app_stats_t ast = prism_macos_app_get_stats(app);
    CHECK_EQ_I32(ast.lifecycle_raise_window_calls, 1, "m01 macos: app raise_window_calls == 1");
    CHECK(ast.last_raised_window_handle == h2, "m01 macos: app last_raised_window_handle == h2");
    CHECK_EQ_I32(prism_macos_host_get_stats(w2).raise_window_calls, 1,
                 "m01 macos: w2 raise_window_calls == 1");
    CHECK_EQ_I32(prism_macos_host_get_stats(w2).nswindow_is_visible, 0,
                 "m01 macos: headless raise did not show hidden window");

    /* 4. Legacy open_window_hook remains backward compatible when with_token_hook is NULL. */
    m01_macos_open_hook_rec_t hrec;
    memset(&hrec, 0, sizeof(hrec));
    prism_macos_app_set_open_window_hook(app, m01_macos_legacy_open_hook, &hrec);
    CHECK_EQ_I32(prism_macos_host_dispatch_event(w1, &ev_open), PRISM_OK, "m01 macos: cmd 961 legacy hook");
    CHECK_EQ_I32(hrec.legacy_calls, 1, "m01 macos: legacy open_window_hook invoked");
    CHECK_EQ_I32(hrec.token_calls, 0, "m01 macos: token hook not yet set");
    CHECK_EQ_I32(prism_macos_app_window_count(app), 3, "m01 macos: 3 windows after legacy hook");

    /* 5. open_window_with_token_hook takes precedence and forwards exact spawn_token. */
    prism_macos_app_set_open_window_with_token_hook(app, m01_macos_token_open_hook, &hrec);
    CHECK_EQ_I32(prism_macos_host_dispatch_event(w1, &ev_open), PRISM_OK, "m01 macos: cmd 961 token hook");
    CHECK_EQ_I32(hrec.token_calls, 1, "m01 macos: token open_window_hook invoked");
    CHECK_EQ_I32(hrec.legacy_calls, 1, "m01 macos: legacy hook not called when token hook active");
    CHECK(hrec.last_token == 0x1122334455667788ULL, "m01 macos: token hook received exact spawn_token");
    CHECK_EQ_I32(prism_macos_app_window_count(app), 4, "m01 macos: 4 windows after token hook");
    prism_macos_host_t *w4 = prism_macos_app_window_at(app, 3);
    CHECK(w4 != NULL, "m01 macos: w4 exists");
    uint64_t h4 = prism_macos_host_get_window_handle(w4);
    char exp4[128];
    snprintf(exp4, sizeof(exp4), "MW_CTX H=%llu T=%llu",
             (unsigned long long)h4, (unsigned long long)0x1122334455667788ULL);
    CHECK(prism_macos_host_find_drawn_text_id_ascii(w4, exp4) > 0,
          "m01 macos: w4 token hook propagated spawn_token into root(ctx)");

    CHECK_EQ_I32((int32_t)prism_macos_app_destroy(app), 0, "m01 macos: app destroy 0 leaked");
    CHECK_EQ_I32(prism_bridge_probe_configure_external_app(0), PRISM_OK, "m01 macos: reset mode 0");
    CHECK_EQ_I32(prism_macos_app_global_live_count(), 0, "m01 macos: app_live == 0");
    CHECK_EQ_I32(prism_bridge_runtime_is_clean(), 1, "m01 macos: runtime_clean == 1");
    printf("  [ok] m01_macos_prealloc_handle_spawn_token_hooks_and_raise_window "
           "(prealloc+token=OK, default+legacy+token_hook=OK, raise=OK)\n");
  }
}

static void test_m01_macos_readonly_editor_ime_blink_and_cmd_y_can_redo(void) {
  g_tests_run += 1;
  @autoreleasepool {
    /* Part A: mode 12 (Edit NSMenu with Cmd+A/C/X/V/Z/Shift+Z/Y). */
    CHECK_EQ_I32(prism_bridge_probe_configure_external_app(12), PRISM_OK,
                 "m01 macos ro: configure mode 12");
    prism_macos_host_config_t cfg = prism_macos_host_default_config(PRISM_APP_KIND_CUSTOM);
    cfg.logical_width = 480.0;
    cfg.logical_height = 240.0;
    cfg.caret_blink_interval_ms = 530;
    cfg.use_isolated_pasteboard = 1;
    prism_macos_host_t *host = prism_macos_host_create(&cfg);
    CHECK(host != NULL, "m01 macos ro: create host");
    CHECK_EQ_I32(prism_macos_host_render_frame(host), PRISM_OK, "m01 macos ro: render frame 0");
    prism_macos_host_activate_main_menu(host);

    NSWindow *win = prism_macos_host_get_nswindow(host);
    NSView *view = prism_macos_host_get_nsview(host);
    CHECK(win != nil && view != nil, "m01 macos ro: win & view non-nil");

    /* 1. Read-only editor focused initially: no IME, no 530ms caret blink, selectedRange == NSNotFound. */
    prism_interaction_state_t ist;
    memset(&ist, 0, sizeof(ist));
    CHECK_EQ_I32(prism_bridge_window_query_interaction_state(
                     prism_macos_host_get_window_handle(host), &ist),
                 PRISM_OK, "m01 macos ro: query ist");
    CHECK_EQ_I32(ist.has_focused_editor, 0, "m01 macos ro: has_focused_editor == 0");
    CHECK_EQ_I32(ist.has_focused_readonly_editor, 1, "m01 macos ro: has_focused_readonly_editor == 1");
    CHECK_EQ_I32(ist.focused_editor_can_redo, 0, "m01 macos ro: focused_editor_can_redo == 0");
    CHECK_EQ_I32(prism_macos_host_get_stats(host).caret_blink_timer_active, 0,
                 "m01 macos ro: 530ms caret blink NOT active on read_only editor");

    id<NSTextInputClient> tic = (id<NSTextInputClient>)view;
    CHECK([tic selectedRange].location == NSNotFound,
          "m01 macos ro: selectedRange NSNotFound on read_only editor");
    CHECK([tic hasMarkedText] == NO, "m01 macos ro: hasMarkedText == NO");

    /* Printable keyDown on read_only editor must NOT route to NSTextInputContext. */
    NSEvent *evPlain = [NSEvent keyEventWithType:NSEventTypeKeyDown
                                        location:NSMakePoint(0.0, 0.0)
                                   modifierFlags:0
                                       timestamp:1.0
                                    windowNumber:[win windowNumber]
                                         context:nil
                                      characters:@"a"
                     charactersIgnoringModifiers:@"a"
                                       isARepeat:NO
                                         keyCode:0x00];
    [(NSResponder *)view keyDown:evPlain];
    CHECK_EQ_I32(prism_macos_host_get_stats(host).ns_ime_keydown_routed_count, 0,
                 "m01 macos ro: plain keyDown did NOT activate NSTextInputContext on read_only");

    /* 2. Cmd+A and Cmd+C route to Segment 1 (read_only select/copy) ahead of Edit NSMenu. */
    NSEvent *evCmdA = [NSEvent keyEventWithType:NSEventTypeKeyDown
                                       location:NSMakePoint(0.0, 0.0)
                                  modifierFlags:NSEventModifierFlagCommand
                                      timestamp:2.0
                                   windowNumber:[win windowNumber]
                                        context:nil
                                     characters:@"a"
                    charactersIgnoringModifiers:@"a"
                                      isARepeat:NO
                                        keyCode:0x00];
    NSEvent *evCmdC = [NSEvent keyEventWithType:NSEventTypeKeyDown
                                       location:NSMakePoint(0.0, 0.0)
                                  modifierFlags:NSEventModifierFlagCommand
                                      timestamp:3.0
                                   windowNumber:[win windowNumber]
                                        context:nil
                                     characters:@"c"
                    charactersIgnoringModifiers:@"c"
                                      isARepeat:NO
                                        keyCode:0x08];
    CHECK_EQ_I32(prism_macos_host_should_route_standard_edit_shortcut(host, evCmdA), 1,
                 "m01 macos ro: Cmd+A routes to read_only editor");
    CHECK_EQ_I32(prism_macos_host_should_route_standard_edit_shortcut(host, evCmdC), 1,
                 "m01 macos ro: Cmd+C routes to read_only editor");
    CHECK([win performKeyEquivalent:evCmdA] == YES, "m01 macos ro: performKeyEquivalent Cmd+A");
    CHECK([win performKeyEquivalent:evCmdC] == YES, "m01 macos ro: performKeyEquivalent Cmd+C");

    uint16_t cb_buf[64];
    memset(cb_buf, 0, sizeof(cb_buf));
    int32_t cb_len = 0;
    CHECK_EQ_I32(prism_macos_host_pasteboard_read_utf16(host, cb_buf, 64, &cb_len),
                 PRISM_OK, "m01 macos ro: read pasteboard");
    NSString *cb_str = [[NSString alloc] initWithCharacters:(const unichar *)cb_buf
                                                     length:(NSUInteger)cb_len];
    CHECK([cb_str isEqualToString:@"ReadOnly Copy Me"],
          "m01 macos ro: Cmd+A + Cmd+C copied exact read_only text");

    /* 3. Cmd+X/V/Z/Shift+Z/Y must NOT be intercepted by read_only editor -> fall through to Edit NSMenu. */
    NSEvent *evCmdX = [NSEvent keyEventWithType:NSEventTypeKeyDown
                                       location:NSMakePoint(0.0, 0.0)
                                  modifierFlags:NSEventModifierFlagCommand
                                      timestamp:4.0
                                   windowNumber:[win windowNumber]
                                        context:nil
                                     characters:@"x"
                    charactersIgnoringModifiers:@"x"
                                      isARepeat:NO
                                        keyCode:0x07];
    NSEvent *evCmdV = [NSEvent keyEventWithType:NSEventTypeKeyDown
                                       location:NSMakePoint(0.0, 0.0)
                                  modifierFlags:NSEventModifierFlagCommand
                                      timestamp:5.0
                                   windowNumber:[win windowNumber]
                                        context:nil
                                     characters:@"v"
                    charactersIgnoringModifiers:@"v"
                                      isARepeat:NO
                                        keyCode:0x09];
    NSEvent *evCmdZ = [NSEvent keyEventWithType:NSEventTypeKeyDown
                                       location:NSMakePoint(0.0, 0.0)
                                  modifierFlags:NSEventModifierFlagCommand
                                      timestamp:6.0
                                   windowNumber:[win windowNumber]
                                        context:nil
                                     characters:@"z"
                    charactersIgnoringModifiers:@"z"
                                      isARepeat:NO
                                        keyCode:0x06];
    NSEvent *evCmdShiftZ = [NSEvent keyEventWithType:NSEventTypeKeyDown
                                            location:NSMakePoint(0.0, 0.0)
                                       modifierFlags:(NSEventModifierFlagCommand | NSEventModifierFlagShift)
                                           timestamp:7.0
                                        windowNumber:[win windowNumber]
                                             context:nil
                                          characters:@"Z"
                         charactersIgnoringModifiers:@"Z"
                                           isARepeat:NO
                                             keyCode:0x06];
    NSEvent *evCmdY = [NSEvent keyEventWithType:NSEventTypeKeyDown
                                       location:NSMakePoint(0.0, 0.0)
                                  modifierFlags:NSEventModifierFlagCommand
                                      timestamp:8.0
                                   windowNumber:[win windowNumber]
                                        context:nil
                                     characters:@"y"
                    charactersIgnoringModifiers:@"y"
                                      isARepeat:NO
                                        keyCode:0x10];
    CHECK_EQ_I32(prism_macos_host_should_route_standard_edit_shortcut(host, evCmdX), 0,
                 "m01 macos ro: Cmd+X not routed to read_only");
    CHECK_EQ_I32(prism_macos_host_should_route_standard_edit_shortcut(host, evCmdV), 0,
                 "m01 macos ro: Cmd+V not routed to read_only");
    CHECK_EQ_I32(prism_macos_host_should_route_standard_edit_shortcut(host, evCmdZ), 0,
                 "m01 macos ro: Cmd+Z not routed to read_only");
    CHECK_EQ_I32(prism_macos_host_should_route_standard_edit_shortcut(host, evCmdShiftZ), 0,
                 "m01 macos ro: Cmd+Shift+Z not routed to read_only");
    CHECK_EQ_I32(prism_macos_host_should_route_standard_edit_shortcut(host, evCmdY), 0,
                 "m01 macos ro: Cmd+Y not routed to read_only");

    CHECK([win performKeyEquivalent:evCmdX] == YES, "m01 macos ro: Cmd+X fell through to Edit NSMenu");
    CHECK([win performKeyEquivalent:evCmdV] == YES, "m01 macos ro: Cmd+V fell through to Edit NSMenu");
    CHECK([win performKeyEquivalent:evCmdZ] == YES, "m01 macos ro: Cmd+Z fell through to Edit NSMenu");
    CHECK([win performKeyEquivalent:evCmdShiftZ] == YES, "m01 macos ro: Cmd+Shift+Z fell through to Edit NSMenu");
    CHECK([win performKeyEquivalent:evCmdY] == YES, "m01 macos ro: Cmd+Y fell through to Edit NSMenu");
    CHECK(prism_macos_host_find_drawn_text_id_ascii(
              host, "RO_COLLAB ma=0 mc=0 mx=1 mv=1 mz=1 msz=1 my=1 sy=0 sx=0 sv=0 sz=0 ed=Editable") > 0,
          "m01 macos ro: exact Segment 1 vs Segment 2 split with zero double dispatch");

    /* 4. Focus editable editor: blink timer turns ON, Cmd+Y with can_redo==0 falls through to NSMenu. */
    prism_host_event_t ev_focus_ed = prism_event_menu_command(971, PRISM_MENU_COMMAND_SOURCE_PROGRAMMATIC);
    CHECK_EQ_I32(prism_macos_host_dispatch_event(host, &ev_focus_ed), PRISM_OK, "m01 macos ro: focus ed");
    CHECK_EQ_I32(prism_macos_host_get_stats(host).caret_blink_timer_active, 1,
                 "m01 macos ro: 530ms caret blink active on editable editor");
    CHECK_EQ_I32(prism_macos_host_should_route_standard_edit_shortcut(host, evCmdY), 0,
                 "m01 macos ro: editable Cmd+Y bypassed when can_redo == 0");
    CHECK([win performKeyEquivalent:evCmdY] == YES, "m01 macos ro: Cmd+Y (can_redo==0) handled by NSMenu");
    CHECK(prism_macos_host_find_drawn_text_id_ascii(
              host, "RO_COLLAB ma=0 mc=0 mx=1 mv=1 mz=1 msz=1 my=2 sy=0 sx=0 sv=0 sz=0 ed=Editable") > 0,
          "m01 macos ro: Cmd+Y (can_redo==0) hit NSMenu (my=2) with zero FocusManager double dispatch");

    /* 5. Edit + Cmd+Z Undo -> can_redo == 1 -> Cmd+Y routes to Segment 1 editor Redo! */
    [tic insertText:@"!" replacementRange:NSMakeRange(NSNotFound, 0)];
    CHECK([win performKeyEquivalent:evCmdZ] == YES, "m01 macos ro: Cmd+Z undo on editable");
    memset(&ist, 0, sizeof(ist));
    CHECK_EQ_I32(prism_bridge_window_query_interaction_state(
                     prism_macos_host_get_window_handle(host), &ist),
                 PRISM_OK, "m01 macos ro: query ist after undo");
    CHECK_EQ_I32(ist.focused_editor_can_redo, 1, "m01 macos ro: focused_editor_can_redo == 1 after undo");
    CHECK_EQ_I32(prism_macos_host_should_route_standard_edit_shortcut(host, evCmdY), 1,
                 "m01 macos ro: editable Cmd+Y routed to Segment 1 when can_redo == 1");
    CHECK([win performKeyEquivalent:evCmdY] == YES, "m01 macos ro: Cmd+Y redo handled by editor");
    CHECK(prism_macos_host_find_drawn_text_id_ascii(
              host, "RO_COLLAB ma=0 mc=0 mx=1 mv=1 mz=1 msz=1 my=2 sy=0 sx=0 sv=0 sz=0 ed=Editable!") > 0,
          "m01 macos ro: Cmd+Y (can_redo==1) redid edit without firing NSMenu (my stayed 2)");

    prism_session_diagnostics_t d;
    CHECK_EQ_I32((int32_t)prism_macos_host_destroy(host, &d, NULL), 0, "m01 macos ro: destroy host mode 12");
    CHECK_EQ_I32(d.is_strictly_clean, 1, "m01 macos ro: mode 12 clean");

    /* Part B: mode 13 (NO Cmd+Y in NSMenu -> editable Cmd+Y with can_redo==0 falls through to Segment 3 FocusManager). */
    CHECK_EQ_I32(prism_bridge_probe_configure_external_app(13), PRISM_OK,
                 "m01 macos ro: configure mode 13");
    prism_macos_host_t *host13 = prism_macos_host_create(&cfg);
    CHECK(host13 != NULL, "m01 macos ro: create host13");
    CHECK_EQ_I32(prism_macos_host_render_frame(host13), PRISM_OK, "m01 macos ro: render host13");
    prism_macos_host_activate_main_menu(host13);
    CHECK_EQ_I32(prism_macos_host_dispatch_event(host13, &ev_focus_ed), PRISM_OK, "m01 macos ro: focus ed13");

    NSWindow *win13 = prism_macos_host_get_nswindow(host13);
    NSEvent *evCmdY13 = [NSEvent keyEventWithType:NSEventTypeKeyDown
                                         location:NSMakePoint(0.0, 0.0)
                                    modifierFlags:NSEventModifierFlagCommand
                                        timestamp:20.0
                                     windowNumber:[win13 windowNumber]
                                          context:nil
                                       characters:@"y"
                      charactersIgnoringModifiers:@"y"
                                        isARepeat:NO
                                          keyCode:0x10];
    CHECK_EQ_I32(prism_macos_host_should_route_standard_edit_shortcut(host13, evCmdY13), 0,
                 "m01 macos ro: mode 13 Cmd+Y bypassed when can_redo == 0");
    CHECK([win13 performKeyEquivalent:evCmdY13] == YES,
          "m01 macos ro: mode 13 Cmd+Y handled by Segment 3 FocusManager shortcut");
    CHECK(prism_macos_host_find_drawn_text_id_ascii(
              host13, "RO_COLLAB ma=0 mc=0 mx=0 mv=0 mz=0 msz=0 my=0 sy=1 sx=0 sv=0 sz=0 ed=Editable") > 0,
          "m01 macos ro: mode 13 Cmd+Y fired FocusManager shortcut once (sy=1)");

    CHECK_EQ_I32((int32_t)prism_macos_host_destroy(host13, &d, NULL), 0, "m01 macos ro: destroy host13");
    CHECK_EQ_I32(d.is_strictly_clean, 1, "m01 macos ro: mode 13 clean");
    CHECK_EQ_I32(prism_bridge_probe_configure_external_app(0), PRISM_OK, "m01 macos ro: reset mode 0");
    CHECK_EQ_I32(prism_bridge_runtime_is_clean(), 1, "m01 macos ro: runtime_clean == 1");
    printf("  [ok] m01_macos_readonly_editor_ime_blink_and_cmd_y_can_redo "
           "(no_ime+no_blink+CmdAC+CmdXVZZ+CmdY_can_redo=OK)\n");
  }
}

/* ---- M-02 (REQ-03, D-03, N-02, R-04): Four-dim busy guard & destroy-safe bounded external drain ---- */

typedef struct m02_dim1_bridge_obs {
  prism_macos_host_t *target_host;
  prism_macos_app_t *target_app;
  prism_text_pool_t text_pool;
  int32_t next_id;
  int32_t observed_dispatch;
  int32_t observed_host_busy;
  int32_t observed_app_busy;
  int32_t observed_host_in_cb;
  int32_t observed_host_in_life;
  int32_t observed_host_in_close;
  int32_t calls;
  int32_t last_frame_seq;
} m02_dim1_bridge_obs_t;

static void m02_dim1_free_text(void *user_data, int32_t id, void *native_handle) {
  (void)user_data;
  (void)id;
  (void)native_handle;
}

static int32_t m02_dim1_measure_cb(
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
  m02_dim1_bridge_obs_t *obs = (m02_dim1_bridge_obs_t *)user_data;
  obs->calls += 1;
  obs->observed_dispatch = prism_bridge_is_in_dispatch();
  obs->observed_host_busy = prism_macos_host_is_busy(obs->target_host);
  obs->observed_app_busy = prism_macos_app_is_busy(obs->target_app);
  obs->observed_host_in_cb = prism_macos_host_is_in_callback(obs->target_host);
  obs->observed_host_in_life = prism_macos_host_is_in_lifecycle_drain(obs->target_host);
  obs->observed_host_in_close = prism_macos_host_is_in_window_close_delegate(obs->target_host);
  int32_t id = prism_text_pool_alloc(&obs->text_pool, (void *)(uintptr_t)1U);
  if (id <= 0) {
    return (id < 0) ? id : PRISM_ERR_INVALID_SHAPED_TEXT_ID;
  }
  out_result->shaped_text_id = id;
  out_result->width = (double)(text_utf16_len > 0 ? text_utf16_len : 1) * 7.0;
  out_result->height = 16.0;
  out_result->first_baseline = 12.0;
  out_result->last_baseline = 12.0;
  out_result->line_count = 1;
  return PRISM_OK;
}

static void m02_dim1_release_cb(void *user_data, uint64_t window_handle, int32_t shaped_text_id) {
  (void)window_handle;
  m02_dim1_bridge_obs_t *obs = (m02_dim1_bridge_obs_t *)user_data;
  (void)prism_text_pool_release_layout(&obs->text_pool, shaped_text_id);
}

static void m02_dim1_commit_cb(
    void *user_data,
    uint64_t window_handle,
    const uint8_t *commit_bytes,
    int32_t commit_len) {
  (void)window_handle;
  m02_dim1_bridge_obs_t *obs = (m02_dim1_bridge_obs_t *)user_data;
  prism_frame_commit_view_t view;
  int32_t err_off = 0;
  if (prism_decode_frame_commit(commit_bytes, (size_t)commit_len, &view, &err_off) == PRISM_OK) {
    obs->last_frame_seq = view.frame_seq;
    (void)prism_text_pool_apply_commit(&obs->text_pool, &view, NULL, NULL);
  }
}

typedef struct m02_dim3_open_obs {
  int32_t calls;
  int32_t saw_dispatch;
  int32_t saw_in_cb;
  int32_t saw_in_life;
  int32_t saw_in_close;
  int32_t saw_host_busy;
  int32_t saw_app_busy;
  int32_t run_nested_loop_test;
  prism_macos_host_t *nested_dirty_host;
  int32_t nested_drain_executed_inside;
  int32_t nested_fires_delta;
  int32_t nested_deferrals_delta;
  int32_t drain_executed_total;
  int32_t drain_saw_app_busy;
} m02_dim3_open_obs_t;

static void m02_nested_deferred_drain_cb(void *user_data, prism_macos_app_t *app) {
  m02_dim3_open_obs_t *obs = (m02_dim3_open_obs_t *)user_data;
  obs->drain_executed_total += 1;
  obs->drain_saw_app_busy = prism_macos_app_is_busy(app);
  if (obs->nested_dirty_host != NULL) {
    prism_macos_host_mark_needs_frame(obs->nested_dirty_host);
  }
}

static prism_macos_host_t *m02_dim3_open_window_hook(
    void *user_data,
    prism_macos_app_t *app,
    prism_macos_host_t *parent_host,
    int32_t app_kind,
    double width,
    double height,
    const char *title_utf8,
    uint32_t flags,
    uint64_t spawn_token) {
  (void)flags;
  m02_dim3_open_obs_t *obs = (m02_dim3_open_obs_t *)user_data;
  obs->calls += 1;
  obs->saw_dispatch = prism_bridge_is_in_dispatch();
  obs->saw_in_cb = prism_macos_host_is_in_callback(parent_host);
  obs->saw_in_life = prism_macos_host_is_in_lifecycle_drain(parent_host);
  obs->saw_in_close = prism_macos_host_is_in_window_close_delegate(parent_host);
  obs->saw_host_busy = prism_macos_host_is_busy(parent_host);
  obs->saw_app_busy = prism_macos_app_is_busy(app);

  if (obs->run_nested_loop_test) {
    /* N-02 test: schedule external drain while busy inside nested RunLoop!
       Must NOT execute inside nested loop and MUST NOT busy-spin wake_source_fires.
       Run a full bounded non-returnAfterSourceHandled window so unrelated system
       RunLoop sources cannot starve app->wake_source (DEF-02). */
    prism_macos_app_stats_t before = prism_macos_app_get_stats(app);
    (void)prism_macos_app_schedule_external_drain(app, m02_nested_deferred_drain_cb, obs);
    (void)CFRunLoopRunInMode(kCFRunLoopDefaultMode, 0.025, false);
    for (int spin_try = 0; spin_try < 8; spin_try++) {
      prism_macos_app_stats_t cur = prism_macos_app_get_stats(app);
      if (cur.external_drain_busy_deferrals > before.external_drain_busy_deferrals) {
        break;
      }
      (void)CFRunLoopRunInMode(kCFRunLoopDefaultMode, 0.015, false);
    }
    prism_macos_app_stats_t after = prism_macos_app_get_stats(app);
    obs->nested_drain_executed_inside = obs->drain_executed_total;
    obs->nested_fires_delta = after.wake_source_fires - before.wake_source_fires;
    obs->nested_deferrals_delta =
        after.external_drain_busy_deferrals - before.external_drain_busy_deferrals;
  }

  prism_macos_host_config_t cfg = prism_macos_host_default_config(app_kind);
  cfg.logical_width = (width > 0.0) ? width : 320.0;
  cfg.logical_height = (height > 0.0) ? height : 220.0;
  cfg.title_utf8 = title_utf8;
  cfg.spawn_token = spawn_token;
  return prism_macos_app_create_window(app, &cfg);
}

typedef struct m02_dim4_close_obs {
  int32_t veto_calls;
  int32_t saw_dispatch;
  int32_t saw_in_cb;
  int32_t saw_in_life;
  int32_t saw_in_close;
  int32_t saw_host_busy;
} m02_dim4_close_obs_t;

static void m02_dim4_close_vetoed_cb(void *user_data, prism_macos_host_t *host) {
  m02_dim4_close_obs_t *obs = (m02_dim4_close_obs_t *)user_data;
  obs->veto_calls += 1;
  obs->saw_dispatch = prism_bridge_is_in_dispatch();
  obs->saw_in_cb = prism_macos_host_is_in_callback(host);
  obs->saw_in_life = prism_macos_host_is_in_lifecycle_drain(host);
  obs->saw_in_close = prism_macos_host_is_in_window_close_delegate(host);
  obs->saw_host_busy = prism_macos_host_is_busy(host);
}

static void test_m02_macos_four_dim_busy_predicates_and_n02_nested_loop_deferral(void) {
  g_tests_run += 1;
  @autoreleasepool {
    /* 0. NULL safety & idle baselines. */
    CHECK_EQ_I32(prism_macos_host_is_busy(NULL), 0, "m02_busy: host_is_busy(NULL) == 0");
    CHECK_EQ_I32(prism_macos_app_is_busy(NULL), 0, "m02_busy: app_is_busy(NULL) == 0");

    prism_macos_app_config_t acfg = prism_macos_app_default_config();
    prism_macos_app_t *app = prism_macos_app_create(&acfg);
    CHECK(app != NULL, "m02_busy: create app");
    CHECK_EQ_I32(prism_macos_app_is_busy(app), 0, "m02_busy: idle empty app == 0");

    prism_macos_host_config_t scfg = prism_macos_host_default_config(PRISM_APP_KIND_COUNTER);
    scfg.use_sandwich_probe = 1;
    scfg.enable_split_overlay_plane = 1;
    scfg.enable_native_slots = 1;
    scfg.logical_width = 480.0;
    scfg.logical_height = 360.0;
    prism_macos_host_t *winA = prism_macos_app_create_window(app, &scfg);
    prism_macos_host_config_t ccfg = prism_macos_host_default_config(PRISM_APP_KIND_COUNTER);
    prism_macos_host_t *winB = prism_macos_app_create_window(app, &ccfg);
    CHECK(winA != NULL && winB != NULL, "m02_busy: created winA & winB");
    CHECK_EQ_I32(prism_macos_host_render_frame(winA), PRISM_OK, "m02_busy: render winA");
    CHECK_EQ_I32(prism_macos_host_render_frame(winB), PRISM_OK, "m02_busy: render winB");
    CHECK_EQ_I32(prism_macos_host_is_busy(winA), 0, "m02_busy: idle winA == 0");
    CHECK_EQ_I32(prism_macos_host_is_busy(winB), 0, "m02_busy: idle winB == 0");
    CHECK_EQ_I32(prism_macos_app_is_busy(app), 0, "m02_busy: idle app == 0");

    /* Dimension 1 in isolation: prism_bridge_is_in_dispatch() == 1 while host local flags are all 0. */
    m02_dim1_bridge_obs_t d1;
    memset(&d1, 0, sizeof(d1));
    d1.target_host = winA;
    d1.target_app = app;
    CHECK_EQ_I32(prism_text_pool_init(&d1.text_pool, 1, m02_dim1_free_text, NULL),
                 PRISM_OK, "m02_busy: init d1 pool");
    prism_window_callbacks_t d1_cbs = {
        &d1, m02_dim1_measure_cb, m02_dim1_release_cb, m02_dim1_commit_cb};
    uint64_t raw_h = PRISM_INVALID_WINDOW_HANDLE;
    CHECK_EQ_I32(prism_bridge_window_create(PRISM_APP_KIND_COUNTER, 300.0, 200.0, 1.0, &d1_cbs, &raw_h),
                 PRISM_OK, "m02_busy: create raw bridge window");
    CHECK_EQ_I32(prism_bridge_window_render_frame(raw_h), PRISM_OK, "m02_busy: render raw bridge window");
    CHECK(d1.calls > 0, "m02_busy: dim1 measure callback fired");
    CHECK_EQ_I32(d1.observed_dispatch, 1, "m02_busy: dim1 saw prism_bridge_is_in_dispatch == 1");
    CHECK_EQ_I32(d1.observed_host_in_cb, 0, "m02_busy: dim1 winA in_host_callback == 0");
    CHECK_EQ_I32(d1.observed_host_in_life, 0, "m02_busy: dim1 winA in_lifecycle_drain == 0");
    CHECK_EQ_I32(d1.observed_host_in_close, 0, "m02_busy: dim1 winA in_window_close_delegate == 0");
    CHECK_EQ_I32(d1.observed_host_busy, 1, "m02_busy: dim1 host_is_busy == 1 purely via dispatch");
    CHECK_EQ_I32(d1.observed_app_busy, 1, "m02_busy: dim1 app_is_busy == 1 purely via dispatch");
    CHECK_EQ_I32(prism_bridge_window_ack_frame(raw_h, d1.last_frame_seq), PRISM_OK,
                 "m02_busy: ack raw bridge window");
    CHECK_EQ_I32(prism_bridge_window_destroy(raw_h), PRISM_OK, "m02_busy: destroy raw window");
    CHECK_EQ_I32((int32_t)prism_text_pool_deinit(&d1.text_pool), 0, "m02_busy: d1 pool clean");
    CHECK_EQ_I32(prism_macos_host_is_busy(winA), 0, "m02_busy: winA back to 0 after dim1");
    CHECK_EQ_I32(prism_macos_app_is_busy(app), 0, "m02_busy: app back to 0 after dim1");

    /* Dimension 2 in isolation: in_host_callback > 0 on one managed window makes app busy. */
    prism_macos_host_set_in_host_callback_for_test(winB, 1);
    CHECK_EQ_I32(prism_macos_host_is_busy(winA), 0, "m02_busy: dim2 winA still 0");
    CHECK_EQ_I32(prism_macos_host_is_busy(winB), 1, "m02_busy: dim2 winB busy via in_host_callback");
    CHECK_EQ_I32(prism_macos_app_is_busy(app), 1, "m02_busy: dim2 app busy when winB is busy");
    prism_macos_host_set_in_host_callback_for_test(winB, 0);
    CHECK_EQ_I32(prism_macos_host_is_busy(winB), 0, "m02_busy: dim2 winB restored to 0");
    CHECK_EQ_I32(prism_macos_app_is_busy(app), 0, "m02_busy: dim2 app restored to 0");

    /* Dimension 3 in isolation + N-02 nested RunLoop deferral without busy-spin:
       cmd 985 triggers OpenWindow inside macos_drain_deferred_lifecycle (in_lifecycle_drain == 1). */
    m02_dim3_open_obs_t d3;
    memset(&d3, 0, sizeof(d3));
    d3.run_nested_loop_test = 1;
    d3.nested_dirty_host = winB;
    prism_macos_app_set_open_window_with_token_hook(app, m02_dim3_open_window_hook, &d3);
    int32_t winB_commits_before = prism_macos_host_get_stats(winB).commit_calls;

    prism_host_event_t ev_open_win = prism_event_menu_command(985, PRISM_MENU_COMMAND_SOURCE_MENU);
    CHECK_EQ_I32(prism_macos_host_dispatch_event(winA, &ev_open_win), PRISM_OK,
                 "m02_busy: trigger dim3 OpenWindow");
    CHECK_EQ_I32(d3.calls, 1, "m02_busy: dim3 hook ran once");
    CHECK_EQ_I32(d3.saw_dispatch, 0, "m02_busy: dim3 prism_bridge_is_in_dispatch == 0");
    CHECK_EQ_I32(d3.saw_in_cb, 0, "m02_busy: dim3 in_host_callback == 0");
    CHECK_EQ_I32(d3.saw_in_life, 1, "m02_busy: dim3 in_lifecycle_drain == 1");
    CHECK_EQ_I32(d3.saw_in_close, 0, "m02_busy: dim3 in_window_close_delegate == 0");
    CHECK_EQ_I32(d3.saw_host_busy, 1, "m02_busy: dim3 host_is_busy == 1 purely via lifecycle_drain");
    CHECK_EQ_I32(d3.saw_app_busy, 1, "m02_busy: dim3 app_is_busy == 1 purely via lifecycle_drain");
    CHECK_EQ_I32(d3.nested_drain_executed_inside, 0,
                 "m02_busy (N-02): external_drain deferred during busy nested RunLoop");
    CHECK(d3.nested_deferrals_delta >= 1, "m02_busy (N-02): recorded busy deferral");
    CHECK(d3.nested_fires_delta <= 2,
          "m02_busy (N-02): nested RunLoop did NOT spin wake_source_fires");
    CHECK_EQ_I32(prism_macos_app_is_busy(app), 0, "m02_busy: app idle after lifecycle drain");

    /* Now outer RunLoop turn (non-busy) must automatically execute the deferred drain & render winB! */
    (void)CFRunLoopRunInMode(kCFRunLoopDefaultMode, 0.05, false);
    CHECK_EQ_I32(d3.drain_executed_total, 1,
                 "m02_busy (N-02): deferred external_drain executed after exiting busy state");
    CHECK_EQ_I32(d3.drain_saw_app_busy, 0,
                 "m02_busy (N-02): deferred external_drain ran at safe point (is_busy == 0)");
    CHECK(prism_macos_host_get_stats(winB).commit_calls > winB_commits_before,
          "m02_busy (N-02): deferred external_drain rendered dirtied winB in same wakeup cycle");

    /* Dimension 4 in isolation: in_window_close_delegate > 0 inside windowShouldClose: veto callback. */
    prism_macos_host_config_t close_cfg = prism_macos_host_default_config(PRISM_APP_KIND_COUNTER);
    close_cfg.use_sandwich_probe = 1;
    close_cfg.enable_close_interception = 1;
    prism_macos_host_t *solo = prism_macos_host_create(&close_cfg);
    CHECK(solo != NULL, "m02_busy: create solo host for dim4");
    CHECK_EQ_I32(prism_macos_host_render_frame(solo), PRISM_OK, "m02_busy: render solo");
    m02_dim4_close_obs_t d4;
    memset(&d4, 0, sizeof(d4));
    prism_macos_host_app_callbacks_t solo_cbs;
    memset(&solo_cbs, 0, sizeof(solo_cbs));
    solo_cbs.user_data = &d4;
    solo_cbs.on_window_close_vetoed = m02_dim4_close_vetoed_cb;
    prism_macos_host_set_app_callbacks(solo, &solo_cbs);
    CHECK_EQ_I32(prism_macos_host_trigger_window_should_close(solo), 0,
                 "m02_busy: dim4 windowShouldClose vetoed");
    CHECK_EQ_I32(d4.veto_calls, 1, "m02_busy: dim4 veto callback fired");
    CHECK_EQ_I32(d4.saw_dispatch, 0, "m02_busy: dim4 dispatch == 0");
    CHECK_EQ_I32(d4.saw_in_cb, 0, "m02_busy: dim4 in_host_callback == 0");
    CHECK_EQ_I32(d4.saw_in_life, 0, "m02_busy: dim4 in_lifecycle_drain == 0");
    CHECK_EQ_I32(d4.saw_in_close, 1, "m02_busy: dim4 in_window_close_delegate == 1");
    CHECK_EQ_I32(d4.saw_host_busy, 1, "m02_busy: dim4 host_is_busy == 1 purely via close delegate");
    CHECK_EQ_I32(prism_macos_host_is_busy(solo), 0, "m02_busy: solo back to 0 after close delegate");
    CHECK_EQ_I32((int32_t)prism_macos_host_destroy(solo, NULL, NULL), 0, "m02_busy: destroy solo");

    prism_macos_app_stats_t ast = prism_macos_app_get_stats(app);
    CHECK_EQ_I32(ast.pre_tick_calls, ast.post_tick_calls,
                 "m02_busy: pre_tick_calls == post_tick_calls");
    CHECK_EQ_I32((int32_t)prism_macos_app_destroy(app), 0, "m02_busy: destroy app clean");
  }
  CHECK_EQ_I32(prism_macos_app_global_live_count(), 0, "m02_busy: app_live == 0");
  CHECK_EQ_I32(prism_bridge_window_active_count(), 0, "m02_busy: active_windows == 0");
  CHECK_EQ_I32(prism_bridge_runtime_is_clean(), 1, "m02_busy: runtime clean");
  printf("  [ok] m02_macos_four_dim_busy_predicates_and_n02_nested_loop_deferral (dim1..4=OK, n02_no_spin=OK, live=0)\n");
}

typedef struct m02_order_ctx {
  prism_macos_host_t *win;
  int32_t events[32];
  int32_t event_count;
  int32_t commits_at_pre;
  int32_t commits_at_d2;
  int32_t commits_at_post;
  int32_t round2_ran;
  int32_t stop_on_round2;
  int32_t saw_busy_in_drain;
} m02_order_ctx_t;

enum {
  M02_EVT_PRE = 1,
  M02_EVT_D1 = 2,
  M02_EVT_D2 = 3,
  M02_EVT_D3 = 4,
  M02_EVT_D4 = 5,
  M02_EVT_POST = 6
};

static void m02_record_evt(m02_order_ctx_t *ctx, int32_t code) {
  if (ctx->event_count < 32) {
    ctx->events[ctx->event_count++] = code;
  }
}

static void m02_order_pre_tick(void *user_data, prism_macos_app_t *app) {
  (void)app;
  m02_order_ctx_t *ctx = (m02_order_ctx_t *)user_data;
  ctx->commits_at_pre = prism_macos_host_get_stats(ctx->win).commit_calls;
  m02_record_evt(ctx, M02_EVT_PRE);
}

static void m02_order_post_tick(void *user_data, prism_macos_app_t *app) {
  (void)app;
  m02_order_ctx_t *ctx = (m02_order_ctx_t *)user_data;
  ctx->commits_at_post = prism_macos_host_get_stats(ctx->win).commit_calls;
  m02_record_evt(ctx, M02_EVT_POST);
}

static void m02_drain_d4(void *user_data, prism_macos_app_t *app) {
  m02_order_ctx_t *ctx = (m02_order_ctx_t *)user_data;
  if (prism_macos_app_is_busy(app) != 0) {
    ctx->saw_busy_in_drain += 1;
  }
  ctx->round2_ran += 1;
  m02_record_evt(ctx, M02_EVT_D4);
  if (ctx->stop_on_round2) {
    (void)prism_macos_app_stop(app);
  }
}

static void m02_drain_d1_reentrant(void *user_data, prism_macos_app_t *app) {
  m02_order_ctx_t *ctx = (m02_order_ctx_t *)user_data;
  if (prism_macos_app_is_busy(app) != 0) {
    ctx->saw_busy_in_drain += 1;
  }
  m02_record_evt(ctx, M02_EVT_D1);
  /* Self-reentrant enqueue MUST defer D4 to the NEXT wakeup cycle (bounded snapshot). */
  (void)prism_macos_app_schedule_external_drain(app, m02_drain_d4, ctx);
}

static void m02_drain_d2_dirty(void *user_data, prism_macos_app_t *app) {
  m02_order_ctx_t *ctx = (m02_order_ctx_t *)user_data;
  if (prism_macos_app_is_busy(app) != 0) {
    ctx->saw_busy_in_drain += 1;
  }
  m02_record_evt(ctx, M02_EVT_D2);
  ctx->commits_at_d2 = prism_macos_host_get_stats(ctx->win).commit_calls;
  /* Dirty window via mark_needs_frame -> MUST render in THIS SAME wakeup cycle before post_tick! */
  prism_macos_host_mark_needs_frame(ctx->win);
}

static void m02_drain_d3(void *user_data, prism_macos_app_t *app) {
  m02_order_ctx_t *ctx = (m02_order_ctx_t *)user_data;
  if (prism_macos_app_is_busy(app) != 0) {
    ctx->saw_busy_in_drain += 1;
  }
  m02_record_evt(ctx, M02_EVT_D3);
}

typedef struct m02_bg_sched_ctx {
  prism_macos_app_t *app;
  m02_order_ctx_t *order_ctx;
  int32_t delay_ms;
  int32_t rc1;
  int32_t rc2;
} m02_bg_sched_ctx_t;

static void *m02_bg_sched_thread(void *arg) {
  m02_bg_sched_ctx_t *sc = (m02_bg_sched_ctx_t *)arg;
  if (sc->delay_ms > 0) {
    usleep((useconds_t)sc->delay_ms * 1000U);
  }
  sc->rc1 = prism_macos_app_schedule_external_drain(sc->app, m02_drain_d1_reentrant, sc->order_ctx);
  sc->rc2 = prism_macos_app_schedule_external_drain(sc->app, m02_drain_d2_dirty, sc->order_ctx);
  return NULL;
}

static void test_m02_macos_external_drain_bounded_snapshot_same_cycle_render_and_pairing(void) {
  g_tests_run += 1;
  @autoreleasepool {
    /* Invalid argument checks. */
    CHECK_EQ_I32(prism_macos_app_schedule_external_drain(NULL, m02_drain_d3, NULL),
                 PRISM_ERR_INVALID_ARG, "m02_drain: NULL app rejected");

    prism_macos_app_config_t acfg = prism_macos_app_default_config();
    prism_macos_app_t *app = prism_macos_app_create(&acfg);
    CHECK(app != NULL, "m02_drain: create app");
    CHECK_EQ_I32(prism_macos_app_schedule_external_drain(app, NULL, NULL),
                 PRISM_ERR_INVALID_ARG, "m02_drain: NULL fn rejected");

    prism_macos_host_config_t wcfg = prism_macos_host_default_config(PRISM_APP_KIND_COUNTER);
    prism_macos_host_t *win = prism_macos_app_create_window(app, &wcfg);
    CHECK(win != NULL, "m02_drain: create win");
    CHECK_EQ_I32(prism_macos_host_render_frame(win), PRISM_OK, "m02_drain: render frame 0");

    /* Part A: pump_once bounded snapshot [D1(re-enqueues D4), D2(dirties win), D3] + same-cycle render. */
    m02_order_ctx_t octx;
    memset(&octx, 0, sizeof(octx));
    octx.win = win;
    prism_macos_app_set_pump_hooks(app, m02_order_pre_tick, m02_order_post_tick, &octx);

    CHECK_EQ_I32(prism_macos_app_schedule_external_drain(app, m02_drain_d1_reentrant, &octx),
                 PRISM_OK, "m02_drain: schedule D1");
    CHECK_EQ_I32(prism_macos_app_schedule_external_drain(app, m02_drain_d2_dirty, &octx),
                 PRISM_OK, "m02_drain: schedule D2");
    CHECK_EQ_I32(prism_macos_app_schedule_external_drain(app, m02_drain_d3, &octx),
                 PRISM_OK, "m02_drain: schedule D3");

    int32_t commits_before = prism_macos_host_get_stats(win).commit_calls;
    int32_t rendered = 0;
    CHECK_EQ_I32(prism_macos_app_pump_once(app, 0, &rendered), PRISM_OK, "m02_drain: pump_once round 1");
    CHECK_EQ_I32(rendered, 1, "m02_drain: round 1 rendered dirtied win in SAME cycle");
    CHECK_EQ_I32(prism_macos_host_get_stats(win).commit_calls, commits_before + 1,
                 "m02_drain: commit_calls incremented by 1 in round 1");
    CHECK_EQ_I32(octx.round2_ran, 0, "m02_drain: D4 re-enqueued inside D1 did NOT run in round 1");
    CHECK_EQ_I32(octx.saw_busy_in_drain, 0, "m02_drain: all drains saw is_busy == 0");
    /* Verify exact FIFO & bracket order: PRE -> D1 -> D2 -> D3 -> (same-cycle render) -> POST. */
    CHECK_EQ_I32(octx.event_count, 5, "m02_drain: round 1 recorded 5 ordered events");
    CHECK_EQ_I32(octx.events[0], M02_EVT_PRE, "m02_drain: [0] PRE");
    CHECK_EQ_I32(octx.events[1], M02_EVT_D1, "m02_drain: [1] D1");
    CHECK_EQ_I32(octx.events[2], M02_EVT_D2, "m02_drain: [2] D2");
    CHECK_EQ_I32(octx.events[3], M02_EVT_D3, "m02_drain: [3] D3");
    CHECK_EQ_I32(octx.events[4], M02_EVT_POST, "m02_drain: [4] POST");
    CHECK_EQ_I32(octx.commits_at_d2, commits_before, "m02_drain: render happened after D2");
    CHECK_EQ_I32(octx.commits_at_post, commits_before + 1,
                 "m02_drain: render completed BEFORE POST in same cycle");

    /* Round 2: D4 executes cleanly in next pump_once. */
    int32_t rendered2 = 0;
    CHECK_EQ_I32(prism_macos_app_pump_once(app, 0, &rendered2), PRISM_OK, "m02_drain: pump_once round 2");
    CHECK_EQ_I32(octx.round2_ran, 1, "m02_drain: D4 ran in round 2");
    CHECK_EQ_I32(rendered2, 0, "m02_drain: round 2 rendered 0 (no dirty window)");

    /* Part B: Background pthread schedules [D1(->D4), D2(dirty)] into 0Hz idle prism_macos_app_run!
       Round 1 renders win in SAME wakeup cycle; D4 runs on next wakeup and stops app_run cleanly. */
    memset(&octx, 0, sizeof(octx));
    octx.win = win;
    octx.stop_on_round2 = 1;
    int32_t commits_before_run = prism_macos_host_get_stats(win).commit_calls;

    m02_bg_sched_ctx_t bg;
    memset(&bg, 0, sizeof(bg));
    bg.app = app;
    bg.order_ctx = &octx;
    bg.delay_ms = 15;
    pthread_t th;
    CHECK_EQ_I32(pthread_create(&th, NULL, m02_bg_sched_thread, &bg), 0, "m02_drain: spawn bg thread");
    CHECK_EQ_I32(prism_macos_app_run(app, 2000), PRISM_OK, "m02_drain: app_run returned cleanly");
    CHECK_EQ_I32(pthread_join(th, NULL), 0, "m02_drain: join bg thread");
    CHECK_EQ_I32(bg.rc1, PRISM_OK, "m02_drain: bg schedule D1 == PRISM_OK");
    CHECK_EQ_I32(bg.rc2, PRISM_OK, "m02_drain: bg schedule D2 == PRISM_OK");

    prism_macos_app_stats_t ast = prism_macos_app_get_stats(app);
    CHECK_EQ_I32(ast.run_loop_timed_out, 0, "m02_drain: exited via D4 stop, not timeout");
    CHECK_EQ_I32(octx.round2_ran, 1, "m02_drain: D4 ran on follow-up wakeup in app_run");
    CHECK_EQ_I32(octx.saw_busy_in_drain, 0, "m02_drain: app_run drains ran at safe point");
    CHECK(prism_macos_host_get_stats(win).commit_calls > commits_before_run,
          "m02_drain: app_run rendered win dirtied by background external_drain");
    CHECK(octx.commits_at_post > commits_before_run,
          "m02_drain: render happened in same RunLoop cycle before post_tick");
    CHECK_EQ_I32(ast.pre_tick_calls, ast.post_tick_calls,
                 "m02_drain: app_run pre_tick_calls == post_tick_calls");

    /* Part C: Standalone CFRunLoopRunInMode (in_run_loop==0, in_pump_once==0) pairs pre/post cleanly.
       Use a bounded loop so unrelated system/AppKit RunLoop sources cannot starve app->wake_source (DEF-02). */
    int32_t pre_before_standalone = ast.pre_tick_calls;
    int32_t commits_before_standalone = prism_macos_host_get_stats(win).commit_calls;
    CHECK_EQ_I32(prism_macos_app_schedule_external_drain(app, m02_drain_d2_dirty, &octx),
                 PRISM_OK, "m02_drain: schedule standalone D2");
    for (int stand_try = 0; stand_try < 32; stand_try++) {
      (void)CFRunLoopRunInMode(kCFRunLoopDefaultMode, 0.015, true);
      ast = prism_macos_app_get_stats(app);
      if (ast.pre_tick_calls > pre_before_standalone) {
        break;
      }
    }
    ast = prism_macos_app_get_stats(app);
    CHECK(ast.pre_tick_calls > pre_before_standalone, "m02_drain: standalone fired pre_tick");
    CHECK_EQ_I32(ast.pre_tick_calls, ast.post_tick_calls,
                 "m02_drain: standalone pre_tick_calls == post_tick_calls");
    CHECK(prism_macos_host_get_stats(win).commit_calls > commits_before_standalone,
          "m02_drain: standalone rendered dirty window in same wakeup");

    CHECK_EQ_I32((int32_t)prism_macos_app_destroy(app), 0, "m02_drain: destroy app clean");
    /* Scheduling against a destroyed app pointer must safely fail without UAF. */
    CHECK_EQ_I32(prism_macos_app_schedule_external_drain(app, m02_drain_d3, &octx),
                 PRISM_ERR_STALE_WINDOW, "m02_drain: post-destroy schedule returns STALE_WINDOW");
  }
  CHECK_EQ_I32(prism_macos_app_global_live_count(), 0, "m02_drain: app_live == 0");
  CHECK_EQ_I32(prism_bridge_window_active_count(), 0, "m02_drain: active_windows == 0");
  CHECK_EQ_I32(prism_bridge_runtime_is_clean(), 1, "m02_drain: runtime clean");
  printf("  [ok] m02_macos_external_drain_bounded_snapshot_same_cycle_render_and_pairing (pump_once=OK, app_run=OK, standalone=OK, pre==post, live=0)\n");
}

typedef struct m02_destroy_race_round {
  prism_macos_app_t *app;
  _Atomic int32_t start;
  _Atomic int32_t stop;
  _Atomic int32_t destroyed;
  _Atomic int32_t ok_calls;
  _Atomic int32_t stale_calls;
  _Atomic int32_t callback_runs;
  _Atomic int32_t callback_after_destroy;
} m02_destroy_race_round_t;

static void m02_race_drain_cb(void *user_data, prism_macos_app_t *app) {
  (void)app;
  m02_destroy_race_round_t *r = (m02_destroy_race_round_t *)user_data;
  if (atomic_load_explicit(&r->destroyed, memory_order_acquire) != 0) {
    atomic_fetch_add_explicit(&r->callback_after_destroy, 1, memory_order_relaxed);
  }
  atomic_fetch_add_explicit(&r->callback_runs, 1, memory_order_relaxed);
}

static void *m02_race_worker_thread(void *arg) {
  m02_destroy_race_round_t *r = (m02_destroy_race_round_t *)arg;
  while (atomic_load_explicit(&r->start, memory_order_acquire) == 0) {
    /* spin briefly until all workers launch simultaneously */
  }
  while (atomic_load_explicit(&r->stop, memory_order_acquire) == 0) {
    int32_t rc = prism_macos_app_schedule_external_drain(r->app, m02_race_drain_cb, r);
    if (rc == PRISM_OK) {
      atomic_fetch_add_explicit(&r->ok_calls, 1, memory_order_relaxed);
    } else if (rc == PRISM_ERR_STALE_WINDOW) {
      atomic_fetch_add_explicit(&r->stale_calls, 1, memory_order_relaxed);
    }
  }
  return NULL;
}

static void m05_def01_drain_d1_post_nsevent_and_reenqueue(
    void *user_data,
    prism_macos_app_t *app) {
  m02_order_ctx_t *ctx = (m02_order_ctx_t *)user_data;
  if (prism_macos_app_is_busy(app) != 0) {
    ctx->saw_busy_in_drain += 1;
  }
  m02_record_evt(ctx, M02_EVT_D1);
  /* Post AppKit NSEventTypeApplicationDefined events so pump_once's nextEventMatchingMask:
     loop deterministically pumps NSDefaultRunLoopMode in the same pump_once call. */
  for (int i = 0; i < 4; i++) {
    NSEvent *ev = [NSEvent otherEventWithType:NSEventTypeApplicationDefined
                                     location:NSZeroPoint
                                modifierFlags:0
                                    timestamp:0
                                 windowNumber:0
                                      context:nil
                                      subtype:0
                                        data1:i
                                        data2:0];
    if (ev != nil) {
      [NSApp postEvent:ev atStart:NO];
    }
  }
  (void)prism_macos_app_schedule_external_drain(app, m02_drain_d4, ctx);
}

typedef struct m05_def01_bg_ctx {
  prism_macos_app_t *app;
  m02_order_ctx_t *order_ctx;
  int32_t rc;
} m05_def01_bg_ctx_t;

static void *m05_def01_bg_sched_thread(void *arg) {
  m05_def01_bg_ctx_t *sc = (m05_def01_bg_ctx_t *)arg;
  usleep(8000U);
  sc->rc = prism_macos_app_schedule_external_drain(
      sc->app, m05_def01_drain_d1_post_nsevent_and_reenqueue, sc->order_ctx);
  return NULL;
}

static void test_m05_def01_pump_once_single_snapshot_with_pending_nsevent(void) {
  g_tests_run += 1;
  @autoreleasepool {
    prism_macos_app_config_t acfg = prism_macos_app_default_config();
    prism_macos_app_t *app = prism_macos_app_create(&acfg);
    CHECK(app != NULL, "m05_def01: create app");
    prism_macos_host_config_t wcfg = prism_macos_host_default_config(PRISM_APP_KIND_COUNTER);
    prism_macos_host_t *win = prism_macos_app_create_window(app, &wcfg);
    CHECK(win != NULL, "m05_def01: create win");
    CHECK_EQ_I32(prism_macos_host_render_frame(win), PRISM_OK, "m05_def01: render frame 0");

    /* Scenario 1: Queued external drains + posted AppKit NSEvents before pump_once(0).
       Even when nextEventMatchingMask: pumps NSDefaultRunLoopMode, D4 re-enqueued inside D1
       MUST NOT run in Round 1, and MUST still run on a follow-up standalone RunLoop turn
       (proving wake_source remains signaled after pump_once exits). */
    m02_order_ctx_t octx;
    memset(&octx, 0, sizeof(octx));
    octx.win = win;
    prism_macos_app_set_pump_hooks(app, m02_order_pre_tick, m02_order_post_tick, &octx);

    for (int round = 0; round < 5; round++) {
      memset(&octx, 0, sizeof(octx));
      octx.win = win;
      int32_t commits_before = prism_macos_host_get_stats(win).commit_calls;
      CHECK_EQ_I32(
          prism_macos_app_schedule_external_drain(
              app, m05_def01_drain_d1_post_nsevent_and_reenqueue, &octx),
          PRISM_OK,
          "m05_def01: schedule D1");
      CHECK_EQ_I32(
          prism_macos_app_schedule_external_drain(app, m02_drain_d2_dirty, &octx),
          PRISM_OK,
          "m05_def01: schedule D2");
      for (int i = 0; i < 4; i++) {
        NSEvent *ev = [NSEvent otherEventWithType:NSEventTypeApplicationDefined
                                         location:NSZeroPoint
                                    modifierFlags:0
                                        timestamp:0
                                     windowNumber:0
                                          context:nil
                                          subtype:1
                                            data1:i
                                            data2:round];
        if (ev != nil) {
          [NSApp postEvent:ev atStart:NO];
        }
      }

      int32_t rendered1 = 0;
      CHECK_EQ_I32(prism_macos_app_pump_once(app, 0, &rendered1), PRISM_OK, "m05_def01: pump_once r1");
      CHECK_EQ_I32(rendered1, 1, "m05_def01: r1 rendered D2-dirtied win in same cycle");
      CHECK_EQ_I32(prism_macos_host_get_stats(win).commit_calls,
                   commits_before + 1,
                   "m05_def01: r1 commit_calls +1");
      CHECK_EQ_I32(octx.round2_ran,
                   0,
                   "m05_def01: D4 re-enqueued inside D1 MUST NOT run in same pump_once");
      CHECK_EQ_I32(octx.saw_busy_in_drain, 0, "m05_def01: r1 drains saw is_busy == 0");
      prism_macos_app_stats_t st1 = prism_macos_app_get_stats(app);
      CHECK_EQ_I32(st1.pre_tick_calls, st1.post_tick_calls, "m05_def01: r1 pre==post");

      /* Follow-up standalone CFRunLoopRunInMode (without re-scheduling) MUST fire D4,
         proving pump_once kept wake_source signaled on exit. */
      for (int tries = 0; tries < 32 && octx.round2_ran == 0; tries++) {
        (void)CFRunLoopRunInMode(kCFRunLoopDefaultMode, 0.015, true);
      }
      CHECK_EQ_I32(octx.round2_ran,
                   1,
                   "m05_def01: D4 ran on follow-up standalone RunLoop turn (wake_source stayed ready)");
      prism_macos_app_stats_t st2 = prism_macos_app_get_stats(app);
      CHECK_EQ_I32(st2.pre_tick_calls, st2.post_tick_calls, "m05_def01: standalone pre==post");
    }

    /* Scenario 2: pump_once(timeout_ms > 0) receives D1 via CFRunLoopRunInMode -> wake_source_perform;
       D1 posts NSEvents & re-enqueues D4 -> nextEventMatchingMask: MUST NOT run D4 in same pump_once,
       and the very next pump_once(0) MUST run D4. */
    memset(&octx, 0, sizeof(octx));
    octx.win = win;
    int32_t drains_before_s2 = prism_macos_app_get_stats(app).external_drains_executed;
    m05_def01_bg_ctx_t bg;
    memset(&bg, 0, sizeof(bg));
    bg.app = app;
    bg.order_ctx = &octx;
    pthread_t th;
    CHECK_EQ_I32(pthread_create(&th, NULL, m05_def01_bg_sched_thread, &bg), 0, "m05_def01: spawn bg");
    for (int wait_try = 0; wait_try < 32; wait_try++) {
      int32_t rendered_wait = 0;
      CHECK_EQ_I32(prism_macos_app_pump_once(app, 25, &rendered_wait),
                   PRISM_OK,
                   "m05_def01: pump_once(25) returned");
      if (prism_macos_app_get_stats(app).external_drains_executed > drains_before_s2) {
        break;
      }
    }
    CHECK_EQ_I32(pthread_join(th, NULL), 0, "m05_def01: join bg");
    CHECK_EQ_I32(bg.rc, PRISM_OK, "m05_def01: bg schedule OK");
    CHECK_EQ_I32(prism_macos_app_get_stats(app).external_drains_executed,
                 drains_before_s2 + 1,
                 "m05_def01: timeout-wait pump_once executed exactly D1 (not D4)");
    CHECK_EQ_I32(octx.round2_ran,
                 0,
                 "m05_def01: timeout-wait pump_once MUST NOT run re-enqueued D4 in same call");
    int32_t rendered_next = 0;
    CHECK_EQ_I32(prism_macos_app_pump_once(app, 0, &rendered_next),
                 PRISM_OK,
                 "m05_def01: follow-up pump_once(0)");
    CHECK_EQ_I32(octx.round2_ran, 1, "m05_def01: follow-up pump_once(0) ran D4");
    prism_macos_app_stats_t st_end = prism_macos_app_get_stats(app);
    CHECK_EQ_I32(st_end.pre_tick_calls, st_end.post_tick_calls, "m05_def01: final pre==post");

    CHECK_EQ_I32((int32_t)prism_macos_app_destroy(app), 0, "m05_def01: destroy app clean");
  }
  CHECK_EQ_I32(prism_macos_app_global_live_count(), 0, "m05_def01: app_live == 0");
  CHECK_EQ_I32(prism_bridge_window_active_count(), 0, "m05_def01: active_windows == 0");
  CHECK_EQ_I32(prism_bridge_runtime_is_clean(), 1, "m05_def01: runtime clean");
  printf("  [ok] m05_def01_pump_once_single_snapshot_with_pending_nsevent (nsevent_5x=OK, wait_path=OK, pre==post, live=0)\n");
}

static void test_m02_macos_external_drain_multithread_destroy_uaf_stress(void) {
  g_tests_run += 1;
  int64_t total_ok = 0;
  int64_t total_stale = 0;
  int64_t total_callbacks = 0;
  int64_t total_after_destroy = 0;
  const int rounds = 20;
  const int num_threads = 4;

  for (int iter = 0; iter < rounds; iter++) {
    @autoreleasepool {
      prism_macos_app_config_t acfg = prism_macos_app_default_config();
      prism_macos_app_t *app = prism_macos_app_create(&acfg);
      CHECK(app != NULL, "m02_race: create app");

      prism_macos_host_config_t wcfg = prism_macos_host_default_config(PRISM_APP_KIND_COUNTER);
      prism_macos_host_t *win = prism_macos_app_create_window(app, &wcfg);
      CHECK(win != NULL, "m02_race: create win");
      CHECK_EQ_I32(prism_macos_host_render_frame(win), PRISM_OK, "m02_race: render win");

      m02_destroy_race_round_t r;
      r.app = app;
      atomic_init(&r.start, 0);
      atomic_init(&r.stop, 0);
      atomic_init(&r.destroyed, 0);
      atomic_init(&r.ok_calls, 0);
      atomic_init(&r.stale_calls, 0);
      atomic_init(&r.callback_runs, 0);
      atomic_init(&r.callback_after_destroy, 0);

      pthread_t threads[4];
      for (int t = 0; t < num_threads; t++) {
        CHECK_EQ_I32(pthread_create(&threads[t], NULL, m02_race_worker_thread, &r), 0,
                     "m02_race: spawn worker");
      }
      atomic_store_explicit(&r.start, 1, memory_order_release);

      /* Let workers hammer concurrently while main thread pumps twice, then destroy mid-storm! */
      usleep(1000);
      int32_t rendered = 0;
      (void)prism_macos_app_pump_once(app, 0, &rendered);
      usleep(1000);

      /* Destroy while all 4 background threads are actively hammering schedule_external_drain! */
      size_t leaked = prism_macos_app_destroy(app);
      atomic_store_explicit(&r.destroyed, 1, memory_order_release);
      /* Keep hammering briefly AFTER destroy/free to prove zero UAF on freed app pointer! */
      usleep(1500);
      atomic_store_explicit(&r.stop, 1, memory_order_release);

      for (int t = 0; t < num_threads; t++) {
        CHECK_EQ_I32(pthread_join(threads[t], NULL), 0, "m02_race: join worker");
      }

      /* Pump main RunLoop briefly to prove invalidated source never fires on freed app. */
      (void)CFRunLoopRunInMode(kCFRunLoopDefaultMode, 0.002, false);

      CHECK_EQ_I32((int32_t)leaked, 0, "m02_race: zero leaked text entries");
      total_ok += atomic_load(&r.ok_calls);
      total_stale += atomic_load(&r.stale_calls);
      total_callbacks += atomic_load(&r.callback_runs);
      total_after_destroy += atomic_load(&r.callback_after_destroy);
    }
  }

  CHECK(total_ok > 0, "m02_race: workers completed concurrent PRISM_OK schedules");
  CHECK(total_stale > 0, "m02_race: workers observed safe PRISM_ERR_STALE_WINDOW during/after destroy");
  CHECK(total_callbacks > 0, "m02_race: main thread executed queued drains before destroy");
  CHECK_EQ_I32((int32_t)total_after_destroy, 0, "m02_race: zero callbacks fired after destroy");
  CHECK_EQ_I32(prism_macos_app_global_live_count(), 0, "m02_race: app_live == 0");
  CHECK_EQ_I32(prism_bridge_window_active_count(), 0, "m02_race: active_windows == 0");
  CHECK_EQ_I32(prism_bridge_runtime_is_clean(), 1, "m02_race: runtime clean");
  printf("  [ok] m02_macos_external_drain_multithread_destroy_uaf_stress (rounds=%d threads=%d ok=%lld stale=%lld ran=%lld after_destroy=0 live=0)\n",
         rounds, num_threads, (long long)total_ok, (long long)total_stale, (long long)total_callbacks);
}

/* ---- M-03 (REQ-04, D-04, N-03, R-05): NativeSlot focus, try_handle_key_equivalent & overlay cursor shield ---- */

@interface PrismM03ExternalKeyAndCursorView : NSView
@property(nonatomic, assign) prism_macos_host_t *prismHost;
@property(nonatomic, assign) BOOL callTryHandleKeyEquiv;
@property(nonatomic, assign) int32_t performKeyEquivCalls;
@property(nonatomic, assign) int32_t tryHandleReturnedOne;
@property(nonatomic, assign) int32_t cursorUpdateCalls;
@end

@implementation PrismM03ExternalKeyAndCursorView

- (instancetype)initWithFrame:(NSRect)frameRect {
  self = [super initWithFrame:frameRect];
  if (self != nil) {
    _prismHost = NULL;
    _callTryHandleKeyEquiv = NO;
    _performKeyEquivCalls = 0;
    _tryHandleReturnedOne = 0;
    _cursorUpdateCalls = 0;
  }
  return self;
}

- (BOOL)isFlipped {
  return YES;
}

- (BOOL)acceptsFirstResponder {
  return YES;
}

- (BOOL)performKeyEquivalent:(NSEvent *)event {
  self.performKeyEquivCalls += 1;
  if (self.callTryHandleKeyEquiv && self.prismHost != NULL) {
    if (prism_macos_host_try_handle_key_equivalent(self.prismHost, event) != 0) {
      self.tryHandleReturnedOne += 1;
      return YES;
    }
  }
  return [super performKeyEquivalent:event];
}

- (void)cursorUpdate:(NSEvent *)event {
  (void)event;
  self.cursorUpdateCalls += 1;
  [[NSCursor IBeamCursor] set];
}

@end

typedef struct m03_busy_probe_ctx {
  prism_macos_host_t *host;
  __unsafe_unretained NSEvent *probe_event;
  int32_t close_delegate_calls;
  int32_t busy_during_delegate;
  int32_t try_handle_ret_during_busy;
} m03_busy_probe_ctx_t;

static int32_t m03_on_close_window_busy_probe(
    void *user_data,
    prism_macos_host_t *host,
    int32_t force) {
  (void)force;
  m03_busy_probe_ctx_t *ctx = (m03_busy_probe_ctx_t *)user_data;
  if (ctx != NULL) {
    ctx->close_delegate_calls += 1;
    ctx->busy_during_delegate = prism_macos_host_is_busy(host);
    if (ctx->probe_event != nil) {
      ctx->try_handle_ret_during_busy =
          prism_macos_host_try_handle_key_equivalent(host, ctx->probe_event);
    }
  }
  return PRISM_OK;
}

static void test_m03_macos_request_focus_native_slot_no_pullback_oscillation(void) {
  g_tests_run += 1;
  @autoreleasepool {
    prism_macos_host_config_t cfg = prism_macos_host_default_config(PRISM_APP_KIND_COUNTER);
    cfg.use_sandwich_probe = 1;
    cfg.enable_split_overlay_plane = 1;
    cfg.enable_native_slots = 1;
    cfg.logical_width = 480.0;
    cfg.logical_height = 360.0;
    cfg.scale_factor = 1.0;

    prism_macos_host_t *host = prism_macos_host_create(&cfg);
    CHECK(host != NULL, "m03_focus_slot: create host");
    CHECK_EQ_I32(prism_macos_host_render_frame(host), PRISM_OK, "m03_focus_slot: frame 0");

    NSWindow *win = prism_macos_host_get_nswindow(host);
    NSView *base_view = prism_macos_host_get_nsview(host);
    CHECK([win makeFirstResponder:base_view], "m03_focus_slot: initial firstResponder base_view");
    PrismM03ExternalKeyAndCursorView *ext =
        [[PrismM03ExternalKeyAndCursorView alloc] initWithFrame:NSMakeRect(0, 0, 200, 100)];
    CHECK_EQ_I32(prism_macos_host_attach_external_view(host, 1, ext), PRISM_OK,
                 "m03_focus_slot: attach ext to slot 1");

    /* Start with internal editor focused + active IME marked text. */
    uint16_t marked_u16[4] = {'t', 'e', 's', 't'};
    CHECK_EQ_I32(prism_macos_host_ime_set_marked_text(host, marked_u16, 4, 4, 0, -1, 0),
                 PRISM_OK, "m03_focus_slot: set marked text");
    prism_interaction_state_t istate;
    CHECK_EQ_I32(prism_macos_host_query_interaction_state(host, &istate), PRISM_OK,
                 "m03_focus_slot: query initial state");
    CHECK_EQ_I32(istate.has_focused_editor, 1, "m03_focus_slot: editor focused initially");
    CHECK_EQ_I32(istate.has_marked_text, 1, "m03_focus_slot: marked text active initially");
    CHECK(istate.focused_key_utf16_len > 0, "m03_focus_slot: focused_key non-empty initially");

    /* 1. Invalid/unregistered slot 999 (cmd 989) must NOT clear focus or emit lifecycle. */
    prism_host_event_t ev_bad = prism_event_menu_command(989, PRISM_MENU_COMMAND_SOURCE_MENU);
    CHECK_EQ_I32(prism_macos_host_dispatch_event(host, &ev_bad), PRISM_OK,
                 "m03_focus_slot: cmd 989 invalid slot");
    CHECK_EQ_I32(prism_macos_host_query_interaction_state(host, &istate), PRISM_OK,
                 "m03_focus_slot: query after invalid slot");
    CHECK_EQ_I32(istate.has_focused_editor, 1, "m03_focus_slot: invalid slot kept editor focus");
    CHECK_EQ_I32(istate.has_marked_text, 1, "m03_focus_slot: invalid slot kept marked text");
    CHECK([win firstResponder] == base_view, "m03_focus_slot: firstResponder remained base_view");
    prism_macos_host_stats_t st_bad = prism_macos_host_get_stats(host);
    CHECK_EQ_I32(st_bad.lifecycle_focus_native_slot_count, 0,
                 "m03_focus_slot: invalid slot emitted 0 lifecycle requests");

    /* 2. Valid live visible slot 1 (cmd 988) clears internal focus+IME and hands firstResponder to ext. */
    prism_host_event_t ev_good = prism_event_menu_command(988, PRISM_MENU_COMMAND_SOURCE_MENU);
    CHECK_EQ_I32(prism_macos_host_dispatch_event(host, &ev_good), PRISM_OK,
                 "m03_focus_slot: cmd 988 focus slot 1");
    CHECK([win firstResponder] == ext, "m03_focus_slot: firstResponder moved to external view");
    CHECK_EQ_I32(prism_macos_host_query_interaction_state(host, &istate), PRISM_OK,
                 "m03_focus_slot: query after focus slot 1");
    CHECK_EQ_I32(istate.has_focused_editor, 0, "m03_focus_slot: has_focused_editor == 0");
    CHECK_EQ_I32(istate.has_focused_readonly_editor, 0,
                 "m03_focus_slot: has_focused_readonly_editor == 0");
    CHECK_EQ_I32(istate.focused_key_utf16_len, 0, "m03_focus_slot: focused_key_utf16_len == 0");
    CHECK_EQ_I32(istate.has_marked_text, 0, "m03_focus_slot: marked text cancelled");
    prism_macos_host_stats_t st1 = prism_macos_host_get_stats(host);
    CHECK_EQ_I32(st1.active_external_slot_id, 1, "m03_focus_slot: active_external_slot_id == 1");
    CHECK_EQ_I32(st1.lifecycle_focus_native_slot_count, 1,
                 "m03_focus_slot: lifecycle_focus_native_slot_count == 1");
    CHECK_EQ_I32(st1.focus_native_slot_succeeded_count, 1,
                 "m03_focus_slot: focus_native_slot_succeeded_count == 1");
    int32_t pullbacks_before = st1.focus_pullback_count;

    /* Multiple subsequent frames MUST NOT trigger focus_pullback oscillation! */
    for (int f = 0; f < 5; f++) {
      CHECK_EQ_I32(prism_macos_host_render_frame(host), PRISM_OK,
                   "m03_focus_slot: subsequent frame render");
      CHECK([win firstResponder] == ext,
            "m03_focus_slot: firstResponder stayed on ext across subsequent frames");
    }
    prism_macos_host_stats_t st_after_frames = prism_macos_host_get_stats(host);
    CHECK_EQ_I32(st_after_frames.focus_pullback_count, pullbacks_before,
                 "m03_focus_slot: ZERO focus_pullback oscillation across subsequent frames");
    CHECK_EQ_I32(st_after_frames.active_external_slot_id, 1,
                 "m03_focus_slot: active_external_slot_id remained 1");

    /* 3. Re-focus internal editor (cmd 971), hide slot 1 (cmd 972), then request focus slot 1 -> rejected. */
    prism_host_event_t ev_focus_ed = prism_event_menu_command(971, PRISM_MENU_COMMAND_SOURCE_MENU);
    CHECK_EQ_I32(prism_macos_host_dispatch_event(host, &ev_focus_ed), PRISM_OK,
                 "m03_focus_slot: refocus internal editor");
    CHECK([win firstResponder] == base_view, "m03_focus_slot: editor focus pulled back to base_view");
    prism_host_event_t ev_toggle_vis = prism_event_menu_command(972, PRISM_MENU_COMMAND_SOURCE_MENU);
    CHECK_EQ_I32(prism_macos_host_dispatch_event(host, &ev_toggle_vis), PRISM_OK,
                 "m03_focus_slot: hide slot 1");
    CHECK_EQ_I32(prism_macos_host_dispatch_event(host, &ev_good), PRISM_OK,
                 "m03_focus_slot: focus hidden slot 1 rejected");
    CHECK([win firstResponder] == base_view,
          "m03_focus_slot: hidden slot request preserved base_view firstResponder");
    CHECK_EQ_I32(prism_macos_host_query_interaction_state(host, &istate), PRISM_OK,
                 "m03_focus_slot: query after hidden slot reject");
    CHECK_EQ_I32(istate.has_focused_editor, 1,
                 "m03_focus_slot: hidden slot request preserved internal editor focus");

    /* 4. Coalesced mode: unhide slot 1 + request focus slot 1 before render -> focuses once slot syncs! */
    CHECK_EQ_I32(prism_macos_host_set_vsync_coalescing(host, 1), PRISM_OK,
                 "m03_focus_slot: enable vsync coalescing");
    CHECK_EQ_I32(prism_macos_host_dispatch_event_only(host, &ev_toggle_vis), PRISM_OK,
                 "m03_focus_slot: unhide slot 1 coalesced");
    CHECK_EQ_I32(prism_macos_host_dispatch_event_only(host, &ev_good), PRISM_OK,
                 "m03_focus_slot: request focus slot 1 coalesced");
    int32_t rendered = 0;
    CHECK_EQ_I32(prism_macos_host_tick_vsync(host, &rendered), PRISM_OK,
                 "m03_focus_slot: tick_vsync flushes slot visibility & deferred slot focus");
    CHECK([win firstResponder] == ext,
          "m03_focus_slot: coalesced unhide+focus handed firstResponder to ext");
    CHECK_EQ_I32(prism_macos_host_get_stats(host).active_external_slot_id, 1,
                 "m03_focus_slot: coalesced active_external_slot_id == 1");

    prism_session_diagnostics_t diag;
    prism_macos_host_stats_t fstats;
    CHECK_EQ_I32((int32_t)prism_macos_host_destroy(host, &diag, &fstats), 0,
                 "m03_focus_slot: destroy");
    CHECK_EQ_I32(diag.is_strictly_clean, 1, "m03_focus_slot: strictly clean");
    CHECK_EQ_I32(fstats.reentrancy_errors, 0, "m03_focus_slot: zero reentrancy errors");
  }
  CHECK_EQ_I32(prism_macos_host_global_slot_clip_view_live_count(), 0,
               "m03_focus_slot: clip views == 0");
  printf("  [ok] m03_macos_request_focus_native_slot_no_pullback_oscillation (valid+invalid+hidden+coalesced=OK, osc=0)\n");
}

static void test_m03_macos_try_handle_key_equivalent_dedup_busy_and_deferred_sync(void) {
  g_tests_run += 1;
  @autoreleasepool {
    prism_macos_app_config_t acfg = prism_macos_app_default_config();
    acfg.exit_on_last_window_closed = 0;
    prism_macos_app_t *app = prism_macos_app_create(&acfg);
    CHECK(app != NULL, "m03_try_key: create app");

    prism_macos_host_config_t cfg = prism_macos_host_default_config(PRISM_APP_KIND_COUNTER);
    cfg.use_sandwich_probe = 1;
    cfg.enable_split_overlay_plane = 1;
    cfg.enable_native_slots = 1;
    cfg.logical_width = 480.0;
    cfg.logical_height = 360.0;
    cfg.scale_factor = 1.0;

    prism_macos_host_t *host = prism_macos_host_create(&cfg);
    CHECK(host != NULL, "m03_try_key: create host");
    CHECK_EQ_I32(prism_macos_app_attach_window(app, host, 0), PRISM_OK,
                 "m03_try_key: attach host to app");
    CHECK_EQ_I32(prism_macos_host_render_frame(host), PRISM_OK, "m03_try_key: frame 0");

    NSWindow *win = prism_macos_host_get_nswindow(host);
    NSView *base_view = prism_macos_host_get_nsview(host);
    CHECK([win makeFirstResponder:base_view], "m03_focus_slot: initial firstResponder base_view");
    PrismM03ExternalKeyAndCursorView *ext =
        [[PrismM03ExternalKeyAndCursorView alloc] initWithFrame:NSMakeRect(0, 0, 200, 100)];
    ext.prismHost = host;
    ext.callTryHandleKeyEquiv = YES;
    CHECK_EQ_I32(prism_macos_host_attach_external_view(host, 1, ext), PRISM_OK,
                 "m03_try_key: attach ext");

    /* 1. Boundary guards: NULL host, nil event, non-KeyDown (KeyUp) -> 0 with zero side effects. */
    NSEvent *evKeyUp = [NSEvent keyEventWithType:NSEventTypeKeyUp
                                        location:NSMakePoint(0.0, 0.0)
                                   modifierFlags:NSEventModifierFlagControl
                                       timestamp:10.0
                                    windowNumber:[win windowNumber]
                                         context:nil
                                      characters:@"\t"
                     charactersIgnoringModifiers:@"\t"
                                       isARepeat:NO
                                         keyCode:0x30];
    CHECK_EQ_I32(prism_macos_host_try_handle_key_equivalent(NULL, evKeyUp), 0,
                 "m03_try_key: NULL host returns 0");
    CHECK_EQ_I32(prism_macos_host_try_handle_key_equivalent(host, nil), 0,
                 "m03_try_key: nil event returns 0");
    CHECK_EQ_I32(prism_macos_host_try_handle_key_equivalent(host, evKeyUp), 0,
                 "m03_try_key: KeyUp returns 0");

    /* Focus ext via native slot focus so internal focus is clear. */
    prism_host_event_t ev_focus_s1 = prism_event_menu_command(988, PRISM_MENU_COMMAND_SOURCE_MENU);
    CHECK_EQ_I32(prism_macos_host_dispatch_event(host, &ev_focus_s1), PRISM_OK,
                 "m03_try_key: focus slot 1");
    CHECK([win firstResponder] == ext, "m03_try_key: ext is firstResponder");

    /* 2. N-03 dedup preservation: [win performKeyEquivalent:Cmd+H] -> PrismHostView -> ext -> keyDown:
     *    MoonBit MUST receive Cmd+H EXACTLY ONCE across all three! */
    prism_macos_host_stats_t st0 = prism_macos_host_get_stats(host);
    NSEvent *evCmdH = [NSEvent keyEventWithType:NSEventTypeKeyDown
                                       location:NSMakePoint(0.0, 0.0)
                                  modifierFlags:NSEventModifierFlagCommand
                                      timestamp:20.0
                                   windowNumber:[win windowNumber]
                                        context:nil
                                     characters:@"h"
                    charactersIgnoringModifiers:@"h"
                                      isARepeat:NO
                                        keyCode:0x04];
    CHECK([win performKeyEquivalent:evCmdH] == NO,
          "m03_try_key: unconsumed Cmd+H performKeyEquivalent returns NO");
    prism_macos_host_stats_t st_after_pke = prism_macos_host_get_stats(host);
    CHECK_EQ_I32(st_after_pke.ns_key_events_handled, st0.ns_key_events_handled + 1,
                 "m03_try_key: Cmd+H dispatched once during performKeyEquivalent");
    CHECK(ext.performKeyEquivCalls >= 1, "m03_try_key: ext performKeyEquivalent was invoked");
    CHECK_EQ_I32(st_after_pke.try_key_equiv_dedup_hits, st0.try_key_equiv_dedup_hits + 1,
                 "m03_try_key: try_handle_key_equivalent hit read-only dedup without double-dispatch");

    /* Follow-up keyDown: bubbling up to PrismHostView MUST still be suppressed! */
    NSEvent *evCmdHBubble = [NSEvent keyEventWithType:NSEventTypeKeyDown
                                             location:NSMakePoint(0.0, 0.0)
                                        modifierFlags:NSEventModifierFlagCommand
                                            timestamp:20.0
                                         windowNumber:[win windowNumber]
                                              context:nil
                                           characters:@"h"
                          charactersIgnoringModifiers:@"h"
                                            isARepeat:NO
                                              keyCode:0x04];
    [base_view keyDown:evCmdHBubble];
    prism_macos_host_stats_t st_after_bubble = prism_macos_host_get_stats(host);
    CHECK_EQ_I32(st_after_bubble.ns_key_events_handled, st0.ns_key_events_handled + 1,
                 "m03_try_key: follow-up keyDown: still suppressed after read-only dedup match");
    CHECK_EQ_I32(st_after_bubble.key_equiv_dedup_suppressed_count,
                 st0.key_equiv_dedup_suppressed_count + 1,
                 "m03_try_key: key_equiv_dedup_suppressed_count incremented once");

    /* 3. Consumed Ctrl+Tab (focuses internal editor): zero sync side effects on stack, deferred pullback on tick! */
    prism_macos_host_stats_t st_pre_ctab = prism_macos_host_get_stats(host);
    NSEvent *evCtrlTab = [NSEvent keyEventWithType:NSEventTypeKeyDown
                                          location:NSMakePoint(0.0, 0.0)
                                     modifierFlags:NSEventModifierFlagControl
                                         timestamp:30.0
                                      windowNumber:[win windowNumber]
                                           context:nil
                                        characters:@"\t"
                       charactersIgnoringModifiers:@"\t"
                                         isARepeat:NO
                                           keyCode:0x30];
    CHECK_EQ_I32(prism_macos_host_try_handle_key_equivalent(host, evCtrlTab), 1,
                 "m03_try_key: Ctrl+Tab consumed -> returns 1");
    prism_macos_host_stats_t st_imm_ctab = prism_macos_host_get_stats(host);
    CHECK([win firstResponder] == ext,
          "m03_try_key: Ctrl+Tab did NOT call makeFirstResponder synchronously on stack");
    CHECK_EQ_I32(st_imm_ctab.focus_pullback_count, st_pre_ctab.focus_pullback_count,
                 "m03_try_key: Ctrl+Tab focus_pullback_count unchanged on stack");
    CHECK_EQ_I32(st_imm_ctab.commit_calls, st_pre_ctab.commit_calls,
                 "m03_try_key: Ctrl+Tab did NOT render synchronously on stack");
    CHECK_EQ_I32(st_imm_ctab.native_slot_sync_calls, st_pre_ctab.native_slot_sync_calls,
                 "m03_try_key: Ctrl+Tab did NOT sync native slots on stack");
    CHECK_EQ_I32(st_imm_ctab.lifecycle_drained_count, st_pre_ctab.lifecycle_drained_count,
                 "m03_try_key: Ctrl+Tab did NOT drain lifecycle on stack");
    CHECK_EQ_I32(prism_macos_host_needs_frame_or_timers(host), 1,
                 "m03_try_key: host flagged dirty/pending deferred sync");

    /* Safe point tick drains deferred pullback & render. */
    int32_t rendered = 0;
    CHECK_EQ_I32(prism_macos_host_tick_vsync(host, &rendered), PRISM_OK,
                 "m03_try_key: tick_vsync after Ctrl+Tab");
    CHECK([win firstResponder] == base_view,
          "m03_try_key: safe-point tick pulled firstResponder back to base_view");
    prism_macos_host_stats_t st_post_ctab = prism_macos_host_get_stats(host);
    CHECK_EQ_I32(st_post_ctab.focus_pullback_count, st_pre_ctab.focus_pullback_count + 1,
                 "m03_try_key: deferred pullback executed at safe point");
    CHECK_EQ_I32(st_post_ctab.deferred_key_equiv_sync_drained_count,
                 st_pre_ctab.deferred_key_equiv_sync_drained_count + 1,
                 "m03_try_key: deferred_key_equiv_sync_drained_count incremented");

    /* 4. Consumed F2 (noop frame title change): zero stack drain, drains even on noop frame! */
    CHECK_EQ_I32(prism_macos_host_dispatch_event(host, &ev_focus_s1), PRISM_OK,
                 "m03_try_key: refocus slot 1 before F2");
    CHECK([win firstResponder] == ext, "m03_try_key: ext focused before F2");
    prism_macos_host_stats_t st_pre_f2 = prism_macos_host_get_stats(host);
    unichar f2_ch = NSF2FunctionKey;
    NSString *f2_str = [NSString stringWithCharacters:&f2_ch length:1];
    NSEvent *evF2 = [NSEvent keyEventWithType:NSEventTypeKeyDown
                                     location:NSMakePoint(0.0, 0.0)
                                modifierFlags:0
                                    timestamp:40.0
                                 windowNumber:[win windowNumber]
                                      context:nil
                                   characters:f2_str
                  charactersIgnoringModifiers:f2_str
                                    isARepeat:NO
                                      keyCode:0x78];
    CHECK_EQ_I32(prism_macos_host_try_handle_key_equivalent(host, evF2), 1,
                 "m03_try_key: F2 consumed -> returns 1");
    char title_buf[128];
    CHECK_EQ_I32(prism_macos_host_get_title(host, title_buf, sizeof(title_buf)), PRISM_OK,
                 "m03_try_key: get title immediately after F2");
    CHECK(strcmp(title_buf, "F2DeferredTitle") != 0,
          "m03_try_key: F2 did NOT drain title lifecycle synchronously on stack");
    CHECK_EQ_I32(prism_macos_host_tick_vsync(host, &rendered), PRISM_OK,
                 "m03_try_key: tick_vsync drains F2 even on noop frame");
    CHECK_EQ_I32(prism_macos_host_get_title(host, title_buf, sizeof(title_buf)), PRISM_OK,
                 "m03_try_key: get title after F2 safe point");
    CHECK(strcmp(title_buf, "F2DeferredTitle") == 0,
          "m03_try_key: F2 deferred title applied on noop frame safe point");
    prism_macos_host_stats_t st_post_f2 = prism_macos_host_get_stats(host);
    CHECK(st_post_f2.skipped_noop_frames > st_pre_f2.skipped_noop_frames,
          "m03_try_key: F2 frame was indeed a noop frame");
    CHECK_EQ_I32(st_post_f2.deferred_key_equiv_sync_drained_count,
                 st_pre_f2.deferred_key_equiv_sync_drained_count + 1,
                 "m03_try_key: deferred sync drained on noop frame");

    /* 5. Consumed Alt+ArrowLeft (shifts slot 1 geometry): deferred native slot sync! */
    prism_macos_host_stats_t st_pre_alt = prism_macos_host_get_stats(host);
    unichar left_ch = NSLeftArrowFunctionKey;
    NSString *left_str = [NSString stringWithCharacters:&left_ch length:1];
    NSEvent *evAltLeft = [NSEvent keyEventWithType:NSEventTypeKeyDown
                                          location:NSMakePoint(0.0, 0.0)
                                     modifierFlags:NSEventModifierFlagOption
                                         timestamp:50.0
                                      windowNumber:[win windowNumber]
                                           context:nil
                                        characters:left_str
                       charactersIgnoringModifiers:left_str
                                         isARepeat:NO
                                           keyCode:0x7B];
    CHECK_EQ_I32(prism_macos_host_try_handle_key_equivalent(host, evAltLeft), 1,
                 "m03_try_key: Alt+ArrowLeft consumed -> returns 1");
    CHECK_EQ_I32(prism_macos_host_get_stats(host).native_slot_sync_calls,
                 st_pre_alt.native_slot_sync_calls,
                 "m03_try_key: Alt+ArrowLeft did NOT sync native slots on stack");
    CHECK_EQ_I32(prism_macos_host_tick_vsync(host, &rendered), PRISM_OK,
                 "m03_try_key: tick_vsync after Alt+ArrowLeft");
    CHECK(prism_macos_host_get_stats(host).native_slot_sync_calls > st_pre_alt.native_slot_sync_calls,
          "m03_try_key: Alt+ArrowLeft deferred native slot sync executed at safe point");

    /* 6. UCKeyTranslate Shift+punctuation normalization: Cmd+Shift+[ (reported as "{"). */
    NSEvent *evCmdShiftBracket = [NSEvent keyEventWithType:NSEventTypeKeyDown
                                                  location:NSMakePoint(0.0, 0.0)
                                             modifierFlags:(NSEventModifierFlagCommand |
                                                            NSEventModifierFlagShift)
                                                 timestamp:55.0
                                              windowNumber:[win windowNumber]
                                                   context:nil
                                                characters:@"{"
                               charactersIgnoringModifiers:@"{"
                                                 isARepeat:NO
                                                   keyCode:0x21];
    CHECK_EQ_I32(prism_macos_host_try_handle_key_equivalent(host, evCmdShiftBracket), 1,
                 "m03_try_key: Cmd+Shift+[ normalized via UCKeyTranslate -> returns 1");
    CHECK_EQ_I32(prism_macos_host_get_stats(host).last_key_event_arg, (int32_t)'[',
                 "m03_try_key: normalized base scalar == '['");
    CHECK_EQ_I32(prism_macos_host_tick_vsync(host, &rendered), PRISM_OK,
                 "m03_try_key: tick_vsync after Cmd+Shift+[");
    CHECK_EQ_I32(prism_macos_host_get_title(host, title_buf, sizeof(title_buf)), PRISM_OK,
                 "m03_try_key: get title after Cmd+Shift+[");
    CHECK(strcmp(title_buf, "CmdShiftBracketOK") == 0,
          "m03_try_key: Cmd+Shift+[ deferred title applied");

    /* 7. Unconsumed key ('x'): returns 0, records dedup so subsequent keyDown: does NOT double-dispatch. */
    prism_macos_host_stats_t st_pre_x = prism_macos_host_get_stats(host);
    NSEvent *evPlainX = [NSEvent keyEventWithType:NSEventTypeKeyDown
                                         location:NSMakePoint(0.0, 0.0)
                                    modifierFlags:0
                                        timestamp:60.0
                                     windowNumber:[win windowNumber]
                                          context:nil
                                       characters:@"x"
                      charactersIgnoringModifiers:@"x"
                                        isARepeat:NO
                                          keyCode:0x07];
    CHECK_EQ_I32(prism_macos_host_try_handle_key_equivalent(host, evPlainX), 0,
                 "m03_try_key: unconsumed 'x' returns 0");
    CHECK_EQ_I32(prism_macos_host_get_stats(host).ns_key_events_handled,
                 st_pre_x.ns_key_events_handled + 1,
                 "m03_try_key: unconsumed 'x' dispatched once");
    [base_view keyDown:evPlainX];
    CHECK_EQ_I32(prism_macos_host_get_stats(host).ns_key_events_handled,
                 st_pre_x.ns_key_events_handled + 1,
                 "m03_try_key: follow-up keyDown: for unconsumed 'x' suppressed by dedup");

    /* 8. Busy guard + Escape deferred close drained via prism_macos_app_pump_once safe point! */
    m03_busy_probe_ctx_t bctx;
    memset(&bctx, 0, sizeof(bctx));
    bctx.host = host;
    bctx.probe_event = evCtrlTab;
    bctx.try_handle_ret_during_busy = -1;
    prism_macos_host_lifecycle_delegate_t ldel;
    memset(&ldel, 0, sizeof(ldel));
    ldel.user_data = &bctx;
    ldel.on_close_window = m03_on_close_window_busy_probe;
    prism_macos_host_set_lifecycle_delegate(host, &ldel);

    NSEvent *evEsc = [NSEvent keyEventWithType:NSEventTypeKeyDown
                                      location:NSMakePoint(0.0, 0.0)
                                 modifierFlags:0
                                     timestamp:70.0
                                  windowNumber:[win windowNumber]
                                       context:nil
                                    characters:@"\x1b"
                   charactersIgnoringModifiers:@"\x1b"
                                     isARepeat:NO
                                       keyCode:0x35];
    CHECK_EQ_I32(prism_macos_host_try_handle_key_equivalent(host, evEsc), 1,
                 "m03_try_key: Escape consumed -> returns 1");
    CHECK_EQ_I32(bctx.close_delegate_calls, 0,
                 "m03_try_key: Escape did NOT drain close lifecycle synchronously on stack");

    /* Drain via prism_macos_app_pump_once (proves prism_macos_app safe point drains deferred sync!). */
    int32_t app_rendered = 0;
    CHECK_EQ_I32(prism_macos_app_pump_once(app, 0, &app_rendered), PRISM_OK,
                 "m03_try_key: app_pump_once drains deferred Escape close");
    CHECK_EQ_I32(bctx.close_delegate_calls, 1,
                 "m03_try_key: Escape close lifecycle drained at prism_macos_app safe point");
    CHECK_EQ_I32(bctx.busy_during_delegate, 1,
                 "m03_try_key: prism_macos_host_is_busy == 1 during lifecycle drain");
    CHECK_EQ_I32(bctx.try_handle_ret_during_busy, 0,
                 "m03_try_key: try_handle_key_equivalent returned 0 safely while busy");
    CHECK(prism_macos_host_get_stats(host).try_key_equiv_busy_rejects >= 1,
          "m03_try_key: try_key_equiv_busy_rejects incremented");

    prism_macos_host_set_lifecycle_delegate(host, NULL);
    CHECK_EQ_I32((int32_t)prism_macos_app_destroy(app), 0, "m03_try_key: destroy app");
    prism_session_diagnostics_t diag;
    prism_macos_host_stats_t fstats;
    CHECK_EQ_I32((int32_t)prism_macos_host_destroy(host, &diag, &fstats), 0,
                 "m03_try_key: destroy host");
    CHECK_EQ_I32(diag.is_strictly_clean, 1, "m03_try_key: strictly clean");
    CHECK_EQ_I32(fstats.reentrancy_errors, 0, "m03_try_key: zero reentrancy errors");
  }
  CHECK_EQ_I32(prism_macos_app_global_live_count(), 0, "m03_try_key: app_live == 0");
  CHECK_EQ_I32(prism_macos_host_global_slot_clip_view_live_count(), 0,
               "m03_try_key: clip views == 0");
  printf("  [ok] m03_macos_try_handle_key_equivalent_dedup_busy_and_deferred_sync (dedup+busy+CtrlTab+F2_noop+AltLeft+UCKey+Esc_app=OK)\n");
}

static void test_m03_macos_overlay_hover_cursor_shield_and_tracking_area_lifecycle(void) {
  g_tests_run += 1;
  @autoreleasepool {
    for (int cycle = 0; cycle < 3; cycle++) {
      prism_macos_host_config_t cfg = prism_macos_host_default_config(PRISM_APP_KIND_COUNTER);
      cfg.use_sandwich_probe = 1;
      cfg.enable_split_overlay_plane = 1;
      cfg.enable_native_slots = 1;
      cfg.logical_width = 480.0;
      cfg.logical_height = 360.0;
      cfg.scale_factor = 1.0;

      prism_macos_host_t *host = prism_macos_host_create(&cfg);
      CHECK(host != NULL, "m03_ov_cursor: create host");
      CHECK_EQ_I32(prism_macos_host_render_frame(host), PRISM_OK, "m03_ov_cursor: frame 0");

      NSWindow *win = prism_macos_host_get_nswindow(host);
      NSView *base_view = prism_macos_host_get_nsview(host);
      NSView *overlay_view = prism_macos_host_get_overlay_view(host);
      CHECK(overlay_view != nil, "m03_ov_cursor: overlay_view exists");

      /* Verify NSTrackingArea options on Layer-2 PrismOverlayHostView. */
      [overlay_view updateTrackingAreas];
      NSArray<NSTrackingArea *> *areas = [overlay_view trackingAreas];
      CHECK([areas count] == 1, "m03_ov_cursor: overlay_view has exactly 1 NSTrackingArea");
      NSTrackingAreaOptions expected_opts =
          NSTrackingMouseMoved | NSTrackingCursorUpdate |
          NSTrackingActiveInKeyWindow | NSTrackingInVisibleRect;
      CHECK(([areas[0] options] & expected_opts) == expected_opts,
            "m03_ov_cursor: trackingArea has required options");

      PrismM03ExternalKeyAndCursorView *ext =
          [[PrismM03ExternalKeyAndCursorView alloc] initWithFrame:NSMakeRect(0, 0, 200, 100)];
      CHECK_EQ_I32(prism_macos_host_attach_external_view(host, 1, ext), PRISM_OK,
                   "m03_ov_cursor: attach ext");

      /* Open Layer-2 popover (cmd 970) covering left half (20..120, 70..170) with PointingHand cursor. */
      prism_host_event_t ev_ov = prism_event_menu_command(970, PRISM_MENU_COMMAND_SOURCE_MENU);
      CHECK_EQ_I32(prism_macos_host_dispatch_event(host, &ev_ov), PRISM_OK,
                   "m03_ov_cursor: open overlay");

      NSPoint win_pt_over_overlay = [base_view convertPoint:NSMakePoint(70.0, 120.0) toView:nil];
      NSPoint win_pt_uncovered_ext = [base_view convertPoint:NSMakePoint(170.0, 120.0) toView:nil];

      NSEvent *evMoveOv = [NSEvent mouseEventWithType:NSEventTypeMouseMoved
                                             location:win_pt_over_overlay
                                        modifierFlags:0
                                            timestamp:1.0
                                         windowNumber:[win windowNumber]
                                              context:nil
                                          eventNumber:1
                                           clickCount:0
                                             pressure:0.0];
      NSEvent *evCurOv = [NSEvent enterExitEventWithType:NSEventTypeCursorUpdate
                                                location:win_pt_over_overlay
                                           modifierFlags:0
                                               timestamp:1.1
                                            windowNumber:[win windowNumber]
                                                 context:nil
                                             eventNumber:2
                                          trackingNumber:1
                                                userData:NULL];
      NSEvent *evMoveExt = [NSEvent mouseEventWithType:NSEventTypeMouseMoved
                                              location:win_pt_uncovered_ext
                                         modifierFlags:0
                                             timestamp:2.0
                                          windowNumber:[win windowNumber]
                                               context:nil
                                           eventNumber:3
                                            clickCount:0
                                              pressure:0.0];
      NSEvent *evCurExt = [NSEvent enterExitEventWithType:NSEventTypeCursorUpdate
                                                 location:win_pt_uncovered_ext
                                            modifierFlags:0
                                                timestamp:2.1
                                             windowNumber:[win windowNumber]
                                                  context:nil
                                              eventNumber:4
                                           trackingNumber:1
                                                 userData:NULL];

      /* 1. Over active overlay (70,120): ext tries to set IBeam; overlay mouseMoved:/cursorUpdate: forces PointingHand! */
      [ext cursorUpdate:evCurOv];
      CHECK([NSCursor currentCursor] == [NSCursor IBeamCursor],
            "m03_ov_cursor: simulated ext trackingArea hijacked cursor to IBeam");
      [overlay_view mouseMoved:evMoveOv];
      CHECK_EQ_I32(prism_macos_host_get_stats(host).current_cursor_kind, PRISM_CURSOR_POINTING_HAND,
                   "m03_ov_cursor: overlay mouseMoved resolved PointingHand");
      CHECK([NSCursor currentCursor] == [NSCursor pointingHandCursor],
            "m03_ov_cursor: overlay mouseMoved forced PointingHand over ext IBeam");

      [ext cursorUpdate:evCurOv];
      CHECK([NSCursor currentCursor] == [NSCursor IBeamCursor],
            "m03_ov_cursor: simulated ext cursorUpdate hijacked cursor to IBeam again");
      [overlay_view cursorUpdate:evCurOv];
      CHECK([NSCursor currentCursor] == [NSCursor pointingHandCursor],
            "m03_ov_cursor: overlay cursorUpdate intercepted and restored PointingHand");
      prism_macos_host_stats_t st_ov = prism_macos_host_get_stats(host);
      CHECK_EQ_I32(st_ov.overlay_mouse_moved_intercepted_count, 1,
                   "m03_ov_cursor: mouseMoved intercepted count == 1");
      CHECK_EQ_I32(st_ov.overlay_cursor_update_intercepted_count, 1,
                   "m03_ov_cursor: cursorUpdate intercepted count == 1");

      /* 2. Over uncovered ExternalView (170,120): overlay passes through and preserves ext's IBeam cursor! */
      [ext cursorUpdate:evCurExt];
      CHECK([NSCursor currentCursor] == [NSCursor IBeamCursor],
            "m03_ov_cursor: ext set IBeam over uncovered slot region");
      [overlay_view mouseMoved:evMoveExt];
      [overlay_view cursorUpdate:evCurExt];
      CHECK([NSCursor currentCursor] == [NSCursor IBeamCursor],
            "m03_ov_cursor: non-overlay region passed through without clobbering ext cursor");
      CHECK_EQ_I32(prism_macos_host_get_stats(host).overlay_cursor_update_passthrough_count, 1,
                   "m03_ov_cursor: cursorUpdate passthrough count == 1");

      /* 3. Close overlay -> (70,120) now passes through and preserves ext's IBeam cursor! */
      CHECK_EQ_I32(prism_macos_host_dispatch_event(host, &ev_ov), PRISM_OK,
                   "m03_ov_cursor: close overlay");
      [ext cursorUpdate:evCurOv];
      [overlay_view cursorUpdate:evCurOv];
      CHECK([NSCursor currentCursor] == [NSCursor IBeamCursor],
            "m03_ov_cursor: closed overlay passes through cursorUpdate");
      CHECK_EQ_I32(prism_macos_host_get_stats(host).overlay_cursor_update_passthrough_count, 2,
                   "m03_ov_cursor: closed overlay passthrough count == 2");

      /* Retain overlay_view briefly across destroy to verify trackingAreas were explicitly removed. */
      NSView *retained_ov = overlay_view;
      prism_session_diagnostics_t diag;
      prism_macos_host_stats_t fstats;
      CHECK_EQ_I32((int32_t)prism_macos_host_destroy(host, &diag, &fstats), 0,
                   "m03_ov_cursor: destroy host");
      CHECK_EQ_I32((int32_t)[[retained_ov trackingAreas] count], 0,
                   "m03_ov_cursor: overlay trackingArea removed on destroy");
      retained_ov = nil;
      CHECK_EQ_I32(diag.is_strictly_clean, 1, "m03_ov_cursor: strictly clean");
      CHECK_EQ_I32(fstats.reentrancy_errors, 0, "m03_ov_cursor: zero reentrancy errors");
    }
  }
  CHECK_EQ_I32(prism_macos_host_global_slot_clip_view_live_count(), 0,
               "m03_ov_cursor: clip views == 0");
  printf("  [ok] m03_macos_overlay_hover_cursor_shield_and_tracking_area_lifecycle (cycles=3 shield=OK passthrough=OK trackingArea_removed=OK)\n");
}

static void m04_rgb_to_nv12_bt601(
    uint8_t r,
    uint8_t g,
    uint8_t b,
    int32_t full_range,
    uint8_t *out_y,
    uint8_t *out_u,
    uint8_t *out_v) {
  double rf = (double)r / 255.0;
  double gf = (double)g / 255.0;
  double bf = (double)b / 255.0;
  double yf = 0.299 * rf + 0.587 * gf + 0.114 * bf;
  double cb = (bf - yf) / 1.772;
  double cr = (rf - yf) / 1.402;
  double y_enc = full_range ? (yf * 255.0) : (16.0 + yf * 219.0);
  double u_enc = full_range ? (128.0 + cb * 255.0) : (128.0 + cb * 224.0);
  double v_enc = full_range ? (128.0 + cr * 255.0) : (128.0 + cr * 224.0);
  if (y_enc < 0.0) y_enc = 0.0;
  if (y_enc > 255.0) y_enc = 255.0;
  if (u_enc < 0.0) u_enc = 0.0;
  if (u_enc > 255.0) u_enc = 255.0;
  if (v_enc < 0.0) v_enc = 0.0;
  if (v_enc > 255.0) v_enc = 255.0;
  *out_y = (uint8_t)llround(y_enc);
  *out_u = (uint8_t)llround(u_enc);
  *out_v = (uint8_t)llround(v_enc);
}

static void m04_assert_cvbuffer_color_attachments(
    CVPixelBufferRef pb,
    prism_macos_video_color_matrix_t expected,
    const char *label) {
  CHECK(pb != NULL, label);
  CFTypeRef mat = CVBufferCopyAttachment(pb, kCVImageBufferYCbCrMatrixKey, NULL);
  CFTypeRef prim = CVBufferCopyAttachment(pb, kCVImageBufferColorPrimariesKey, NULL);
  CFTypeRef xfer = CVBufferCopyAttachment(pb, kCVImageBufferTransferFunctionKey, NULL);
  CHECK(mat != NULL && prim != NULL && xfer != NULL, label);
  if (expected == PRISM_MACOS_VIDEO_COLOR_MATRIX_BT601) {
    CHECK(CFEqual(mat, kCVImageBufferYCbCrMatrix_ITU_R_601_4), label);
    CHECK(CFEqual(prim, kCVImageBufferColorPrimaries_SMPTE_C), label);
    CHECK(CFEqual(xfer, kCVImageBufferTransferFunction_ITU_R_709_2), label);
  } else {
    CHECK(CFEqual(mat, kCVImageBufferYCbCrMatrix_ITU_R_709_2), label);
    CHECK(CFEqual(prim, kCVImageBufferColorPrimaries_ITU_R_709_2), label);
    CHECK(CFEqual(xfer, kCVImageBufferTransferFunction_ITU_R_709_2), label);
  }
  if (mat != NULL) CFRelease(mat);
  if (prim != NULL) CFRelease(prim);
  if (xfer != NULL) CFRelease(xfer);
}

static void test_m04_macos_video_bt601_bt709_color_matrix_and_attachments(void) {
  g_tests_run += 1;
  @autoreleasepool {
    prism_macos_host_config_t cfg = prism_macos_host_default_config(PRISM_APP_KIND_COUNTER);
    cfg.use_sandwich_probe = 1;
    cfg.enable_split_overlay_plane = 1;
    cfg.enable_native_slots = 1;
    cfg.logical_width = 480.0;
    cfg.logical_height = 240.0;
    cfg.scale_factor = 1.0;
    cfg.requested_backend = PRISM_MACOS_BACKEND_AUTO;

    prism_macos_host_t *host = prism_macos_host_create(&cfg);
    CHECK(host != NULL, "m04_video_matrix: create sandwich host");
    CHECK_EQ_I32(prism_macos_host_render_frame(host), PRISM_OK, "m04_video_matrix: render frame 0");

    /* 1. Default matrix must be BT.709 (backward compatible). */
    prism_macos_video_color_matrix_t qmat = PRISM_MACOS_VIDEO_COLOR_MATRIX_BT601;
    CHECK_EQ_I32(prism_macos_host_get_video_color_matrix(host, 2, &qmat),
                 PRISM_OK, "m04_video_matrix: query default matrix");
    CHECK_EQ_I32((int32_t)qmat, (int32_t)PRISM_MACOS_VIDEO_COLOR_MATRIX_BT709,
                 "m04_video_matrix: default matrix is BT.709");

    prism_macos_video_slot_info_t info;
    CHECK_EQ_I32(prism_macos_host_get_video_slot_info(host, 2, &info),
                 PRISM_OK, "m04_video_matrix: query initial slot info");
    CHECK_EQ_I32((int32_t)info.color_matrix, (int32_t)PRISM_MACOS_VIDEO_COLOR_MATRIX_BT709,
                 "m04_video_matrix: initial info color_matrix is BT.709");

    /* 2. BT.601 6-bar color bars (Red, Green, Blue, Yellow, Cyan, Magenta) in both 420f and 420v. */
    const int32_t fw = 120; /* 6 bars * 20 px */
    const int32_t fh = 60;
    uint8_t *y_buf = (uint8_t *)malloc((size_t)fw * (size_t)fh);
    uint8_t *uv_buf = (uint8_t *)malloc((size_t)fw * (size_t)(fh / 2));
    uint8_t *rgba = (uint8_t *)calloc(1, 160u * 100u * 4u);
    CHECK(y_buf != NULL && uv_buf != NULL && rgba != NULL, "m04_video_matrix: alloc buffers");

    const uint8_t bars_rgb[6][3] = {
      {255, 0, 0},     /* Red */
      {0, 255, 0},     /* Green */
      {0, 0, 255},     /* Blue */
      {255, 255, 0},   /* Yellow */
      {0, 255, 255},   /* Cyan */
      {255, 0, 255},   /* Magenta */
    };

    for (int32_t range_idx = 0; range_idx < 2; range_idx++) {
      int32_t full_range = (range_idx == 0) ? 1 : 0;
      uint8_t by[6], bu[6], bv[6];
      for (int b = 0; b < 6; b++) {
        m04_rgb_to_nv12_bt601(
            bars_rgb[b][0], bars_rgb[b][1], bars_rgb[b][2], full_range, &by[b], &bu[b], &bv[b]);
      }
      for (int32_t r = 0; r < fh; r++) {
        uint8_t *row = y_buf + (size_t)r * (size_t)fw;
        for (int32_t c = 0; c < fw; c++) {
          int bar = c / 20;
          row[c] = by[bar];
        }
      }
      for (int32_t r = 0; r < fh / 2; r++) {
        uint8_t *row = uv_buf + (size_t)r * (size_t)fw;
        for (int32_t c = 0; c < fw; c += 2) {
          int bar = c / 20;
          row[c] = bu[bar];
          row[c + 1] = bv[bar];
        }
      }

      CHECK_EQ_I32(
          prism_macos_host_submit_video_nv12_with_matrix(
              host, 2, fw, fh, y_buf, fw, uv_buf, fw, full_range,
              PRISM_MACOS_VIDEO_COLOR_MATRIX_BT601),
          PRISM_OK,
          full_range ? "m04_video_matrix: submit BT.601 420f bars"
                     : "m04_video_matrix: submit BT.601 420v bars");

      CHECK_EQ_I32(prism_macos_host_get_video_slot_info(host, 2, &info),
                   PRISM_OK, "m04_video_matrix: info after BT.601 bars");
      CHECK_EQ_I32(info.active, 1, "m04_video_matrix: slot active");
      CHECK_EQ_I32(info.using_metal, 1, "m04_video_matrix: Metal active");
      CHECK_EQ_I32(info.full_range, full_range, "m04_video_matrix: full_range matches");
      CHECK_EQ_I32((int32_t)info.color_matrix, (int32_t)PRISM_MACOS_VIDEO_COLOR_MATRIX_BT601,
                   "m04_video_matrix: active color_matrix is BT.601");

      m04_assert_cvbuffer_color_attachments(
          prism_macos_host_get_video_slot_pixel_buffer(host, 2),
          PRISM_MACOS_VIDEO_COLOR_MATRIX_BT601,
          "m04_video_matrix: CVBufferSetAttachment BT.601");

      int32_t rw = 0, rh = 0;
      CHECK_EQ_I32(
          prism_macos_host_read_video_slot_pixels(host, 2, rgba, 160u * 100u * 4u, &rw, &rh),
          PRISM_OK,
          "m04_video_matrix: read BT.601 bar pixels");
      CHECK_EQ_I32(rw, 160, "m04_video_matrix: rw == 160");
      CHECK_EQ_I32(rh, 100, "m04_video_matrix: rh == 100");
      /* Slot 2 is 160x100 (aspect 1.6), frame is 120x60 (aspect 2.0) -> aspect-fit occupies y=[10..90], x=[0..160]. */
      int32_t sample_y = rh / 2;
      for (int b = 0; b < 6; b++) {
        int32_t sample_x = (int32_t)(((double)b + 0.5) * ((double)rw / 6.0));
        const uint8_t *px = &rgba[((size_t)sample_y * (size_t)rw + (size_t)sample_x) * 4u];
        int dr = abs((int)px[0] - (int)bars_rgb[b][0]);
        int dg = abs((int)px[1] - (int)bars_rgb[b][1]);
        int db = abs((int)px[2] - (int)bars_rgb[b][2]);
        CHECK(dr <= 6 && dg <= 6 && db <= 6 && px[3] == 255,
              "m04_video_matrix: BT.601 color bar pixel zero color cast");
      }
    }

    /* 3. Direct BT.601 vs BT.709 separation proof on identical BT.601-encoded pure Green NV12 bytes. */
    uint8_t g601_y = 0, g601_u = 0, g601_v = 0;
    m04_rgb_to_nv12_bt601(0, 255, 0, 0, &g601_y, &g601_u, &g601_v);
    m03_fill_nv12_solid_padded(y_buf, fw, uv_buf, fw, fw, fh, g601_y, g601_u, g601_v);

    CHECK_EQ_I32(
        prism_macos_host_submit_video_nv12_with_matrix(
            host, 2, fw, fh, y_buf, fw, uv_buf, fw, 0, PRISM_MACOS_VIDEO_COLOR_MATRIX_BT601),
        PRISM_OK,
        "m04_video_matrix: submit BT.601 green with BT.601");
    int32_t rw = 0, rh = 0;
    CHECK_EQ_I32(prism_macos_host_read_video_slot_pixels(host, 2, rgba, 160u * 100u * 4u, &rw, &rh),
                 PRISM_OK, "m04_video_matrix: read green BT.601");
    int32_t green_as_601 = rgba[((size_t)(rh / 2) * (size_t)rw + (size_t)(rw / 2)) * 4u + 1u];

    CHECK_EQ_I32(
        prism_macos_host_submit_video_nv12_with_matrix(
            host, 2, fw, fh, y_buf, fw, uv_buf, fw, 0, PRISM_MACOS_VIDEO_COLOR_MATRIX_BT709),
        PRISM_OK,
        "m04_video_matrix: submit same bytes with BT.709");
    m04_assert_cvbuffer_color_attachments(
        prism_macos_host_get_video_slot_pixel_buffer(host, 2),
        PRISM_MACOS_VIDEO_COLOR_MATRIX_BT709,
        "m04_video_matrix: CVBufferSetAttachment switched back to BT.709");
    CHECK_EQ_I32(prism_macos_host_read_video_slot_pixels(host, 2, rgba, 160u * 100u * 4u, &rw, &rh),
                 PRISM_OK, "m04_video_matrix: read green BT.709");
    int32_t green_as_709 = rgba[((size_t)(rh / 2) * (size_t)rw + (size_t)(rw / 2)) * 4u + 1u];
    CHECK(green_as_601 >= 249, "m04_video_matrix: BT.601 green decoded with BT.601 >= 249");
    CHECK(green_as_601 - green_as_709 >= 30,
          "m04_video_matrix: BT.601 vs BT.709 separation >= 30 on identical green NV12 bytes");

    /* 4. Slot preference set/get + live re-render + legacy submit_video_nv12 inheritance. */
    CHECK_EQ_I32(
        prism_macos_host_set_video_color_matrix(host, 2, PRISM_MACOS_VIDEO_COLOR_MATRIX_BT601),
        PRISM_OK,
        "m04_video_matrix: set slot matrix BT.601");
    CHECK_EQ_I32(prism_macos_host_get_video_color_matrix(host, 2, &qmat),
                 PRISM_OK, "m04_video_matrix: get slot matrix BT.601");
    CHECK_EQ_I32((int32_t)qmat, (int32_t)PRISM_MACOS_VIDEO_COLOR_MATRIX_BT601,
                 "m04_video_matrix: queried slot matrix == BT.601");
    /* Live re-render of currently latched pooled frame must update both GPU pixels and CVBuffer attachments. */
    m04_assert_cvbuffer_color_attachments(
        prism_macos_host_get_video_slot_pixel_buffer(host, 2),
        PRISM_MACOS_VIDEO_COLOR_MATRIX_BT601,
        "m04_video_matrix: live set_video_color_matrix updates CVBuffer attachments");
    CHECK_EQ_I32(prism_macos_host_read_video_slot_pixels(host, 2, rgba, 160u * 100u * 4u, &rw, &rh),
                 PRISM_OK, "m04_video_matrix: read live re-rendered green");
    int32_t live_rerender_g = rgba[((size_t)(rh / 2) * (size_t)rw + (size_t)(rw / 2)) * 4u + 1u];
    CHECK(live_rerender_g >= 249, "m04_video_matrix: live re-render restored pure green >= 249");

    /* Legacy 9-arg submit_video_nv12 uses configured slot preference (BT.601). */
    CHECK_EQ_I32(
        prism_macos_host_submit_video_nv12(host, 2, fw, fh, y_buf, fw, uv_buf, fw, 0),
        PRISM_OK,
        "m04_video_matrix: legacy submit_video_nv12 inherits slot BT.601");
    CHECK_EQ_I32(prism_macos_host_get_video_slot_info(host, 2, &info),
                 PRISM_OK, "m04_video_matrix: info after legacy submit");
    CHECK_EQ_I32((int32_t)info.color_matrix, (int32_t)PRISM_MACOS_VIDEO_COLOR_MATRIX_BT601,
                 "m04_video_matrix: legacy submit active matrix == BT.601");
    CHECK_EQ_I32(prism_macos_host_read_video_slot_pixels(host, 2, rgba, 160u * 100u * 4u, &rw, &rh),
                 PRISM_OK, "m04_video_matrix: read legacy submit green");
    CHECK(rgba[((size_t)(rh / 2) * (size_t)rw + (size_t)(rw / 2)) * 4u + 1u] >= 249,
          "m04_video_matrix: legacy submit with BT.601 slot config renders pure green");

    /* Switch slot back to BT.709 and verify default BT.709 zero regression. */
    CHECK_EQ_I32(
        prism_macos_host_set_video_color_matrix(host, 2, PRISM_MACOS_VIDEO_COLOR_MATRIX_BT709),
        PRISM_OK,
        "m04_video_matrix: reset slot matrix BT.709");
    uint8_t g709_y = 0, g709_u = 0, g709_v = 0;
    m03_rgb_to_nv12_bt709(0, 255, 0, 0, &g709_y, &g709_u, &g709_v);
    m03_fill_nv12_solid_padded(y_buf, fw, uv_buf, fw, fw, fh, g709_y, g709_u, g709_v);
    CHECK_EQ_I32(
        prism_macos_host_submit_video_nv12(host, 2, fw, fh, y_buf, fw, uv_buf, fw, 0),
        PRISM_OK,
        "m04_video_matrix: legacy submit BT.709 green");
    CHECK_EQ_I32(prism_macos_host_read_video_slot_pixels(host, 2, rgba, 160u * 100u * 4u, &rw, &rh),
                 PRISM_OK, "m04_video_matrix: read BT.709 green");
    CHECK(rgba[((size_t)(rh / 2) * (size_t)rw + (size_t)(rw / 2)) * 4u + 1u] >= 249,
          "m04_video_matrix: default BT.709 zero regression");

    /* 5. submit_video_cvpixelbuffer: prefers input buffer YCbCrMatrix attachment, falls back to slot matrix when missing. */
    CVPixelBufferRef pb_bt601_tagged =
        m03_create_iosurface_nv12_pixel_buffer(fw, fh, 0, g601_y, g601_u, g601_v);
    CHECK(pb_bt601_tagged != NULL, "m04_video_matrix: create tagged BT.601 CVPixelBuffer");
    CVBufferSetAttachment(
        pb_bt601_tagged,
        kCVImageBufferYCbCrMatrixKey,
        kCVImageBufferYCbCrMatrix_ITU_R_601_4,
        kCVAttachmentMode_ShouldPropagate);
    /* Slot preference is currently BT.709; tagged input buffer must override to BT.601. */
    CHECK_EQ_I32(prism_macos_host_submit_video_cvpixelbuffer(host, 2, pb_bt601_tagged),
                 PRISM_OK, "m04_video_matrix: submit tagged BT.601 CVPixelBuffer");
    CVPixelBufferRelease(pb_bt601_tagged);
    CHECK_EQ_I32(prism_macos_host_get_video_slot_info(host, 2, &info),
                 PRISM_OK, "m04_video_matrix: info after tagged CVPixelBuffer");
    CHECK_EQ_I32((int32_t)info.color_matrix, (int32_t)PRISM_MACOS_VIDEO_COLOR_MATRIX_BT601,
                 "m04_video_matrix: CVPixelBuffer BT.601 attachment overrides slot BT.709");
    CHECK_EQ_I32(prism_macos_host_get_video_color_matrix(host, 2, &qmat),
                 PRISM_OK, "m04_video_matrix: slot preference untouched after CVPixelBuffer");
    CHECK_EQ_I32((int32_t)qmat, (int32_t)PRISM_MACOS_VIDEO_COLOR_MATRIX_BT709,
                 "m04_video_matrix: slot preference remains BT.709");
    CHECK_EQ_I32(prism_macos_host_read_video_slot_pixels(host, 2, rgba, 160u * 100u * 4u, &rw, &rh),
                 PRISM_OK, "m04_video_matrix: read tagged CVPixelBuffer pixels");
    CHECK(rgba[((size_t)(rh / 2) * (size_t)rw + (size_t)(rw / 2)) * 4u + 1u] >= 249,
          "m04_video_matrix: tagged BT.601 CVPixelBuffer rendered accurately");

    /* Missing attachment falls back to slot configured matrix (set slot to BT.601). */
    CHECK_EQ_I32(
        prism_macos_host_set_video_color_matrix(host, 2, PRISM_MACOS_VIDEO_COLOR_MATRIX_BT601),
        PRISM_OK, "m04_video_matrix: set slot BT.601 for unattached fallback");
    CVPixelBufferRef pb_untagged =
        m03_create_iosurface_nv12_pixel_buffer(fw, fh, 0, g601_y, g601_u, g601_v);
    CHECK(pb_untagged != NULL, "m04_video_matrix: create untagged CVPixelBuffer");
    CHECK_EQ_I32(prism_macos_host_submit_video_cvpixelbuffer(host, 2, pb_untagged),
                 PRISM_OK, "m04_video_matrix: submit untagged CVPixelBuffer");
    CVPixelBufferRelease(pb_untagged);
    CHECK_EQ_I32(prism_macos_host_get_video_slot_info(host, 2, &info),
                 PRISM_OK, "m04_video_matrix: info after untagged CVPixelBuffer");
    CHECK_EQ_I32((int32_t)info.color_matrix, (int32_t)PRISM_MACOS_VIDEO_COLOR_MATRIX_BT601,
                 "m04_video_matrix: untagged CVPixelBuffer falls back to slot BT.601");
    CHECK_EQ_I32(prism_macos_host_read_video_slot_pixels(host, 2, rgba, 160u * 100u * 4u, &rw, &rh),
                 PRISM_OK, "m04_video_matrix: read untagged CVPixelBuffer pixels");
    CHECK(rgba[((size_t)(rh / 2) * (size_t)rw + (size_t)(rw / 2)) * 4u + 1u] >= 249,
          "m04_video_matrix: untagged CVPixelBuffer fallback rendered pure green");

    /* Tagged BT.709 CVPixelBuffer overrides slot BT.601 back to BT.709. */
    CVPixelBufferRef pb_bt709_tagged =
        m03_create_iosurface_nv12_pixel_buffer(fw, fh, 0, g709_y, g709_u, g709_v);
    CHECK(pb_bt709_tagged != NULL, "m04_video_matrix: create tagged BT.709 CVPixelBuffer");
    CVBufferSetAttachment(
        pb_bt709_tagged,
        kCVImageBufferYCbCrMatrixKey,
        kCVImageBufferYCbCrMatrix_ITU_R_709_2,
        kCVAttachmentMode_ShouldPropagate);
    CHECK_EQ_I32(prism_macos_host_submit_video_cvpixelbuffer(host, 2, pb_bt709_tagged),
                 PRISM_OK, "m04_video_matrix: submit tagged BT.709 CVPixelBuffer");
    CVPixelBufferRelease(pb_bt709_tagged);
    CHECK_EQ_I32(prism_macos_host_get_video_slot_info(host, 2, &info),
                 PRISM_OK, "m04_video_matrix: info after tagged BT.709 CVPixelBuffer");
    CHECK_EQ_I32((int32_t)info.color_matrix, (int32_t)PRISM_MACOS_VIDEO_COLOR_MATRIX_BT709,
                 "m04_video_matrix: CVPixelBuffer BT.709 attachment overrides slot BT.601");

    /* 6. IOSurface fallback path preserves BT.601 CVBuffer attachments. */
    CHECK_EQ_I32(prism_macos_host_set_video_force_iosurface_fallback_for_test(host, 1),
                 PRISM_OK, "m04_video_matrix: enable IOSurface fallback");
    CHECK_EQ_I32(
        prism_macos_host_submit_video_nv12_with_matrix(
            host, 2, fw, fh, y_buf, fw, uv_buf, fw, 0, PRISM_MACOS_VIDEO_COLOR_MATRIX_BT601),
        PRISM_OK,
        "m04_video_matrix: submit BT.601 on IOSurface fallback");
    CHECK_EQ_I32(prism_macos_host_get_video_slot_info(host, 2, &info),
                 PRISM_OK, "m04_video_matrix: info on IOSurface fallback");
    CHECK_EQ_I32(info.using_metal, 0, "m04_video_matrix: IOSurface fallback active");
    CHECK_EQ_I32(info.has_iosurface, 1, "m04_video_matrix: IOSurface present");
    CHECK_EQ_I32((int32_t)info.color_matrix, (int32_t)PRISM_MACOS_VIDEO_COLOR_MATRIX_BT601,
                 "m04_video_matrix: fallback info color_matrix == BT.601");
    m04_assert_cvbuffer_color_attachments(
        prism_macos_host_get_video_slot_pixel_buffer(host, 2),
        PRISM_MACOS_VIDEO_COLOR_MATRIX_BT601,
        "m04_video_matrix: IOSurface fallback CVBufferSetAttachment BT.601");
    CHECK_EQ_I32(prism_macos_host_set_video_force_iosurface_fallback_for_test(host, 0),
                 PRISM_OK, "m04_video_matrix: disable IOSurface fallback");

    /* 7. Invalid argument rejection. */
    CHECK_EQ_I32(
        prism_macos_host_set_video_color_matrix(host, 2, (prism_macos_video_color_matrix_t)99),
        PRISM_ERR_INVALID_ARG, "m04_video_matrix: reject invalid matrix 99");
    CHECK_EQ_I32(
        prism_macos_host_set_video_color_matrix(host, 2, (prism_macos_video_color_matrix_t)-1),
        PRISM_ERR_INVALID_ARG, "m04_video_matrix: reject invalid matrix -1");
    CHECK_EQ_I32(
        prism_macos_host_set_video_color_matrix(NULL, 2, PRISM_MACOS_VIDEO_COLOR_MATRIX_BT601),
        PRISM_ERR_INVALID_ARG, "m04_video_matrix: reject NULL host");
    CHECK_EQ_I32(
        prism_macos_host_set_video_color_matrix(host, 0, PRISM_MACOS_VIDEO_COLOR_MATRIX_BT601),
        PRISM_ERR_INVALID_ARG, "m04_video_matrix: reject slot_id 0");
    CHECK_EQ_I32(
        prism_macos_host_get_video_color_matrix(host, 2, NULL),
        PRISM_ERR_INVALID_ARG, "m04_video_matrix: reject NULL out_color_matrix");
    CHECK_EQ_I32(
        prism_macos_host_submit_video_nv12_with_matrix(
            host, 2, fw, fh, y_buf, fw, uv_buf, fw, 0, (prism_macos_video_color_matrix_t)7),
        PRISM_ERR_INVALID_ARG, "m04_video_matrix: submit_with_matrix rejects invalid matrix");

    free(rgba);
    free(y_buf);
    free(uv_buf);

    prism_session_diagnostics_t diag;
    size_t leaked = prism_macos_host_destroy(host, &diag, NULL);
    CHECK_EQ_I32((int32_t)leaked, 0, "m04_video_matrix: text pool leaked == 0");
    CHECK_EQ_I32(diag.is_strictly_clean, 1, "m04_video_matrix: is_strictly_clean == 1");
    CHECK_EQ_I32(prism_bridge_runtime_is_clean(), 1, "m04_video_matrix: runtime_is_clean == 1");
    CHECK_EQ_I32(prism_macos_video_global_slot_live_count(), 0, "m04_video_matrix: video_slots_live == 0");
    CHECK_EQ_I32(prism_macos_video_global_pool_live_count(), 0, "m04_video_matrix: video_pools_live == 0");
    CHECK_EQ_I32(prism_macos_video_global_buffer_live_count(), 0, "m04_video_matrix: video_buffers_live == 0");
    CHECK_EQ_I32(prism_macos_video_global_layer_live_count(), 0, "m04_video_matrix: video_layers_live == 0");
    CHECK_EQ_I32(prism_macos_video_global_metal_tex_cache_live_count(), 0,
                 "m04_video_matrix: metal_tex_cache_live == 0");
    CHECK_EQ_I32(prism_macos_host_global_cg_image_live_count(), 0,
                 "m04_video_matrix: cg_image_live == 0");
    printf("  [ok] m04_macos_video_bt601_bt709_color_matrix_and_attachments (bars_420f+420v=OK green_601=%d green_709=%d cvpb_att+fallback+invalid=OK live=0)\n",
           green_as_601, green_as_709);
  }
}

/* ---- PRISM-P1-01 (M-01.1): macOS Run-Once first-frame lifecycle two-phase drain ---- */

typedef struct m01_1_macos_life_rec {
  int32_t open_token_calls;
  int32_t open_app_kind;
  double open_w;
  double open_h;
  uint32_t open_flags;
  uint64_t open_token;
  char open_title[128];
  int32_t open_is_alive_rc;
  int32_t raise_calls;
  uint64_t raised_target;
  int32_t raise_is_alive_rc;
  int32_t close_calls;
  int32_t close_force;
  int32_t close_is_alive_rc;
} m01_1_macos_life_rec_t;

static int32_t m01_1_macos_on_open_with_token(
    void *user_data,
    prism_macos_host_t *parent_host,
    int32_t app_kind,
    double width,
    double height,
    const char *title_utf8,
    uint32_t flags,
    uint64_t spawn_token) {
  m01_1_macos_life_rec_t *r = (m01_1_macos_life_rec_t *)user_data;
  r->open_token_calls += 1;
  r->open_app_kind = app_kind;
  r->open_w = width;
  r->open_h = height;
  r->open_flags = flags;
  r->open_token = spawn_token;
  snprintf(r->open_title, sizeof(r->open_title), "%s", title_utf8 ? title_utf8 : "");
  r->open_is_alive_rc = prism_bridge_window_is_alive(prism_macos_host_get_window_handle(parent_host));
  return PRISM_OK;
}

static int32_t m01_1_macos_on_raise_window(
    void *user_data,
    prism_macos_host_t *host,
    uint64_t target_window_handle) {
  m01_1_macos_life_rec_t *r = (m01_1_macos_life_rec_t *)user_data;
  r->raise_calls += 1;
  r->raised_target = target_window_handle;
  r->raise_is_alive_rc = prism_bridge_window_is_alive(prism_macos_host_get_window_handle(host));
  return PRISM_OK;
}

static int32_t m01_1_macos_on_close_window(
    void *user_data,
    prism_macos_host_t *host,
    int32_t force) {
  m01_1_macos_life_rec_t *r = (m01_1_macos_life_rec_t *)user_data;
  r->close_calls += 1;
  r->close_force = force;
  r->close_is_alive_rc = prism_bridge_window_is_alive(prism_macos_host_get_window_handle(host));
  return PRISM_OK;
}

static void test_m01_1_macos_run_once_first_frame_lifecycle_two_phase_drain(void) {
  g_tests_run += 1;
  @autoreleasepool {
    CHECK_EQ_I32(prism_bridge_probe_configure_external_app(14), PRISM_OK,
                 "m01_1 macos: configure mode 14");
    prism_macos_host_config_t cfg = prism_macos_host_default_config(PRISM_APP_KIND_CUSTOM);
    cfg.logical_width = 480.0;
    cfg.logical_height = 320.0;
    cfg.scale_factor = 1.0;
    cfg.enable_native_slots = 1;
    cfg.title_utf8 = "InitialBeforeDrain";

    prism_macos_host_t *host = prism_macos_host_create(&cfg);
    CHECK(host != NULL, "m01_1 macos: create host");
    uint64_t wh = prism_macos_host_get_window_handle(host);
    CHECK(prism_window_handle_is_valid(wh), "m01_1 macos: valid handle");

    NSWindow *win = prism_macos_host_get_nswindow(host);
    NSView *base_view = prism_macos_host_get_nsview(host);
    CHECK(win != nil && base_view != nil, "m01_1 macos: win & base_view");
    CHECK([win makeFirstResponder:base_view], "m01_1 macos: initial firstResponder base_view");

    /* Attach external NSView & lifecycle delegates AFTER create, BEFORE frame 0. */
    PrismM03ExternalKeyAndCursorView *ext =
        [[PrismM03ExternalKeyAndCursorView alloc] initWithFrame:NSMakeRect(0, 0, 160, 64)];
    CHECK_EQ_I32(prism_macos_host_attach_external_view(host, 1, ext), PRISM_OK,
                 "m01_1 macos: attach external view slot 1 before frame 0");

    m01_1_macos_life_rec_t rec;
    memset(&rec, 0, sizeof(rec));
    prism_macos_host_lifecycle_delegate_t del;
    memset(&del, 0, sizeof(del));
    del.user_data = &rec;
    del.on_close_window = m01_1_macos_on_close_window;
    prism_macos_host_set_lifecycle_delegate(host, &del);
    prism_macos_host_set_lifecycle_ext_callbacks(
        host, &rec, m01_1_macos_on_open_with_token, m01_1_macos_on_raise_window);

    /* Phase 2 must NOT have executed prematurely during create. */
    prism_macos_host_stats_t st0 = prism_macos_host_get_stats(host);
    CHECK_EQ_I32(st0.lifecycle_drained_count, 0, "m01_1 macos: 0 drained before frame 0");
    CHECK_EQ_I32(st0.child_popups_live, 0, "m01_1 macos: 0 popups before frame 0");
    CHECK_EQ_I32(rec.open_token_calls, 0, "m01_1 macos: 0 open_window before frame 0");
    CHECK_EQ_I32(rec.raise_calls, 0, "m01_1 macos: 0 raise_window before frame 0");
    CHECK_EQ_I32(rec.close_calls, 0, "m01_1 macos: 0 close_window before frame 0");
    char title_buf[128];
    CHECK_EQ_I32(prism_macos_host_get_title(host, title_buf, sizeof(title_buf)), PRISM_OK,
                 "m01_1 macos: get initial title");
    CHECK(strcmp(title_buf, "InitialBeforeDrain") == 0,
          "m01_1 macos: title unchanged before frame 0");

    /* Frame 0 renders, syncs native slots, and drains all 8 Run-Once lifecycle requests non-reentrantly. */
    CHECK_EQ_I32(prism_macos_host_render_frame(host), PRISM_OK, "m01_1 macos: render frame 0");
    prism_macos_host_stats_t st1 = prism_macos_host_get_stats(host);
    CHECK_EQ_I32(st1.lifecycle_drained_count, 8, "m01_1 macos: all 8 lifecycle requests drained on frame 0");
    CHECK_EQ_I32(st1.reentrancy_errors, 0, "m01_1 macos: 0 reentrancy errors");

    CHECK_EQ_I32(prism_macos_host_get_title(host, title_buf, sizeof(title_buf)), PRISM_OK,
                 "m01_1 macos: get updated title");
    CHECK(strcmp(title_buf, "RunOnce Title \xE6\xA0\x87\xE9\xA2\x98 \xE2\x9C\xA8") == 0,
          "m01_1 macos: SetWindowTitle applied exact UTF-8 title");
    CHECK_EQ_I32(st1.active_appearance, PRISM_MACOS_APPEARANCE_DARK,
                 "m01_1 macos: SetWindowAppearance applied Dark");
    CHECK_EQ_I32(rec.open_token_calls, 1, "m01_1 macos: OpenWindowWithToken called once");
    CHECK_EQ_I32(rec.open_app_kind, PRISM_APP_KIND_COUNTER, "m01_1 macos: OpenWindow app_kind");
    CHECK(fabs(rec.open_w - 480.0) < 1e-3 && fabs(rec.open_h - 320.0) < 1e-3,
          "m01_1 macos: OpenWindow dims 480x320");
    CHECK(rec.open_flags == 5U, "m01_1 macos: OpenWindow flags == 5");
    CHECK(rec.open_token == 0xDEAD1234BEEF5678ULL, "m01_1 macos: OpenWindow exact spawn_token");
    CHECK(strcmp(rec.open_title, "RunOnce Child \xE7\xAA\x97\xE5\x8F\xA3") == 0,
          "m01_1 macos: OpenWindow exact title");
    CHECK_EQ_I32(rec.open_is_alive_rc, 1, "m01_1 macos: OpenWindow delegate ran outside in_host_callback");
    CHECK_EQ_I32(rec.raise_calls, 1, "m01_1 macos: RaiseWindow called once");
    CHECK(rec.raised_target == wh, "m01_1 macos: RaiseWindow target == self");
    CHECK_EQ_I32(rec.raise_is_alive_rc, 1, "m01_1 macos: RaiseWindow delegate ran outside in_host_callback");
    CHECK_EQ_I32(st1.lifecycle_focus_native_slot_count, 1, "m01_1 macos: FocusNativeSlot drained once");
    CHECK([win firstResponder] == ext, "m01_1 macos: FocusNativeSlot focused attached slot 1 view");
    CHECK_EQ_I32(st1.child_popups_live, 1, "m01_1 macos: OpenChildPopup(42) created live popup");
    CHECK_EQ_I32(prism_macos_host_child_popup_is_visible(host, 42), 1,
                 "m01_1 macos: UpdateChildPopupFrame(42) visible == 1");
    CHECK_EQ_I32(rec.close_calls, 1, "m01_1 macos: CloseWindow called once");
    CHECK_EQ_I32(rec.close_force, 1, "m01_1 macos: CloseWindow force == 1");
    CHECK_EQ_I32(rec.close_is_alive_rc, 1, "m01_1 macos: CloseWindow delegate ran outside in_host_callback");

    /* Frame 1 must not replay any Run-Once lifecycle requests. */
    CHECK_EQ_I32(prism_macos_host_render_frame(host), PRISM_OK, "m01_1 macos: render frame 1");
    prism_macos_host_stats_t st2 = prism_macos_host_get_stats(host);
    CHECK_EQ_I32(st2.lifecycle_drained_count, 8, "m01_1 macos: zero duplicate drain on frame 1");
    CHECK_EQ_I32(rec.open_token_calls, 1, "m01_1 macos: open_token_calls still 1");
    CHECK_EQ_I32(rec.raise_calls, 1, "m01_1 macos: raise_calls still 1");
    CHECK_EQ_I32(rec.close_calls, 1, "m01_1 macos: close_calls still 1");

    prism_session_diagnostics_t diag;
    size_t leaked = prism_macos_host_destroy(host, &diag, NULL);
    CHECK_EQ_I32((int32_t)leaked, 0, "m01_1 macos: text pool leaked == 0");
    CHECK_EQ_I32(diag.is_strictly_clean, 1, "m01_1 macos: is_strictly_clean == 1");
    CHECK_EQ_I32(prism_bridge_probe_configure_external_app(0), PRISM_OK, "m01_1 macos: reset mode 0");
    CHECK_EQ_I32(prism_macos_host_global_child_popup_live_count(), 0, "m01_1 macos: child_popup_live == 0");
    CHECK_EQ_I32(prism_macos_host_global_slot_clip_view_live_count(), 0, "m01_1 macos: slot_clip_live == 0");
    CHECK_EQ_I32(prism_bridge_runtime_is_clean(), 1, "m01_1 macos: runtime_is_clean == 1");
    printf("  [ok] m01_1_macos_run_once_first_frame_lifecycle_two_phase_drain (8/8 drained once, slot1 focused, popups=0, leaks=0)\n");
  }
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
    /* Q-05 M-02.1 CoreText zero-reshape queries & macOS NSTextInputClient/NSPasteboard/Input exoskeleton */
    test_m02_1_coretext_zero_reshape_layout_queries();
    test_m02_1_nstextinputclient_pasteboard_keys_scroll_drag_cursors();
    test_m02_1_def04_ctrl_control_chars_do_not_hijack_special_keys();
    /* Q-05 M-02.2 End-to-end macOS workspace parity, IME underline pixels/Retina coords, 4K blink & interaction suite */
    test_m02_2_workspace_deterministic_replay_parity();
    test_m02_2_ime_pixels_scroll_retina_reorder_offscreen_emoji_clipboard_undo(PRISM_MACOS_BACKEND_AUTO, "AUTO/Metal");
    test_m02_2_ime_pixels_scroll_retina_reorder_offscreen_emoji_clipboard_undo(PRISM_MACOS_BACKEND_CG, "CG-fallback");
    test_m02_2_4k_caret_blink_micro_damage_and_zero_remeasure();
    test_m02_2_cross_edge_split_drag_focustrap_wheel_cursor_context_menu_and_exit();
    /* Q-06 M-02.1 macOS NSAccessibility subtree, 13 roles, 5 actions, screen flip, modal isolation & ARC zero leak */
    test_m02_1_macos_a11y_counter_tree_coords_actions_pixels_and_focus_order();
    test_m02_1_macos_a11y_workspace_all_13_roles_5_actions_100k_bound_scroll_retina_and_modal();
    test_m02_1_macos_a11y_multiwindow_isolation_and_full_reset();
    /* Q-07 M-02.1 macOS native NSMenu sync/shortcuts/popup/modal/N-04 & NSDraggingDestination pixel/clip/payload closure */
    test_m02_1_macos_native_menu_sync_shortcuts_popup_modal_and_rebuilds();
    test_m02_1_macos_menu_multiwindow_isolation_n04();
    test_m02_1_macos_dnd_rounded_clip_scroll_pixels_payloads_and_modal(PRISM_MACOS_BACKEND_AUTO, "AUTO/Metal");
    test_m02_1_macos_dnd_rounded_clip_scroll_pixels_payloads_and_modal(PRISM_MACOS_BACKEND_CG, "CG-fallback");
    /* Q-08 M-01.1 Replaceable custom business root (PRISM_APP_KIND_CUSTOM / prism_window_create_app) */
    test_custom_app_root_entry_macos();
    /* Q-08 M-02.1 200-round full-stack 8-stage endurance, CFGetRetainCount & RSS steady-state */
    test_m02_macos_endurance_200_rounds_and_rss_steady_state();
    /* Lossless @locus M-02 Full 17-op macOS rasterizer, image pool, R-04 shadow 1x/2x & CoreText characterIndexForPoint: */
    test_m02_gradients_linear_and_radial_fill_and_stroke(PRISM_MACOS_BACKEND_AUTO, "AUTO/Metal");
    test_m02_gradients_linear_and_radial_fill_and_stroke(PRISM_MACOS_BACKEND_CG, "CG-fallback");
    test_m02_vector_path_fill_rules_curves_and_clip_path(PRISM_MACOS_BACKEND_AUTO, "AUTO/Metal");
    test_m02_vector_path_fill_rules_curves_and_clip_path(PRISM_MACOS_BACKEND_CG, "CG-fallback");
    test_m02_box_shadow_outer_and_inset_1x_and_2x(PRISM_MACOS_BACKEND_AUTO, 1.0, "AUTO/Metal@1x");
    test_m02_box_shadow_outer_and_inset_1x_and_2x(PRISM_MACOS_BACKEND_AUTO, 2.0, "AUTO/Metal@2x");
    test_m02_box_shadow_outer_and_inset_1x_and_2x(PRISM_MACOS_BACKEND_CG, 1.0, "CG-fallback@1x");
    test_m02_box_shadow_outer_and_inset_1x_and_2x(PRISM_MACOS_BACKEND_CG, 2.0, "CG-fallback@2x");
    test_m02_stroke_alignment_center_inside_outside(PRISM_MACOS_BACKEND_AUTO, "AUTO/Metal");
    test_m02_stroke_alignment_center_inside_outside(PRISM_MACOS_BACKEND_CG, "CG-fallback");
    test_m02_draw_image_fits_crop_radii_and_pool_lifecycle(PRISM_MACOS_BACKEND_AUTO, "AUTO/Metal");
    test_m02_draw_image_fits_crop_radii_and_pool_lifecycle(PRISM_MACOS_BACKEND_CG, "CG-fallback");
    test_m02_blend_modes_opacity_layer(PRISM_MACOS_BACKEND_AUTO, "AUTO/Metal");
    test_m02_blend_modes_opacity_layer(PRISM_MACOS_BACKEND_CG, "CG-fallback");
    test_m02_character_index_for_point_coretext_hit_and_surrogates();
    /* DEF-01 regression: wide/4K partial damage with distant, transformed, trail-only & inside-box shadows */
    test_m02_def01_partial_damage_distant_and_transformed_shadows(PRISM_MACOS_BACKEND_AUTO, 1.0, "AUTO/Metal@1x");
    test_m02_def01_partial_damage_distant_and_transformed_shadows(PRISM_MACOS_BACKEND_AUTO, 2.0, "AUTO/Metal@2x");
    test_m02_def01_partial_damage_distant_and_transformed_shadows(PRISM_MACOS_BACKEND_CG, 1.0, "CG-fallback@1x");
    test_m02_def01_partial_damage_distant_and_transformed_shadows(PRISM_MACOS_BACKEND_CG, 2.0, "CG-fallback@2x");
    /* M-01.1 Dual-mode Onscreen interactive shell, CAMetalLayer/CG fallback, VSync 100-Move coalescing & NSTimer */
    test_m01_macos_onscreen_window_shell_constraints_and_appearance();
    test_m01_macos_onscreen_cg_fallback_draw_rect_orientation();
    test_m01_macos_vsync_100_mouse_move_coalescing_and_live_resize();
    test_m01_macos_run_loop_vsync_and_caret_blink_nstimer();
    test_m01_macos_post_onscreen_headless_compatibility();
    /* Phase 2 Q-04 M-01.1: Flagship workspace showcase full-primitive pixel readback & interactions */
    test_m01_macos_workspace_phase2_showcase_pixels_and_interactions(PRISM_MACOS_BACKEND_AUTO, "AUTO/Metal");
    test_m01_macos_workspace_phase2_showcase_pixels_and_interactions(PRISM_MACOS_BACKEND_CG, "CG-fallback");
    /* Phase 2 Hotfix P2-1: macOS auxiliary/side mouse button symmetry (buttonNumber 3=BACK, 4=FORWARD, other=MIDDLE) */
    test_p2_1_macos_other_mouse_side_buttons_back_forward_middle();
    /* Q-02 M-01.2: macOS keyDown->inputContext/Option chars, CoreText trailing newline empty line & VSync IME zero lag */
    test_m01_2_macos_keydown_ime_input_context_and_option_chars();
    test_m01_2_coretext_trailing_newline_empty_line_parity();
    test_m01_2_macos_vsync_coalescing_ime_first_rect_zero_lag();
    /* Q-02 M-02.1 (REQ-06): macOS slot-0 Application Menu, keyWindow gating, ACCELERATOR/MENU source, F13..F24 & focus-priority edit shortcuts */
    test_m02_1_req06_macos_app_menu_slot0_and_key_window_gating();
    test_m02_1_req06_macos_menu_command_source_and_f13_f24();
    test_m02_1_req06_macos_focus_priority_standard_edit_shortcuts();
    /* Q-02 M-02.2 (REQ-05 & REQ-07): macOS RunLoop SURFACE_LOST auto-recovery, CADisplayLink no-fallback & focus/idle caret blink */
    test_m02_2_req05_macos_run_loop_surface_loss_auto_recovery_and_retry_cap(PRISM_MACOS_BACKEND_AUTO, "AUTO/Metal");
    test_m02_2_req05_macos_run_loop_surface_loss_auto_recovery_and_retry_cap(PRISM_MACOS_BACKEND_CG, "CG-fallback");
    test_m02_2_req07_macos_display_link_no_fallback_timer_and_fallback_path();
    test_m02_2_req07_macos_caret_blink_idle_focus_transitions_and_resign_become_key();
    /* Q-03 M-01.2 (REQ-02): macOS ImageIO PRMI decode/update/scope/errors & zero-C-preregister workspace icon */
    test_m01_2_macos_imageio_prmi_decode_update_scope_and_errors(PRISM_MACOS_BACKEND_AUTO, "AUTO/Metal");
    test_m01_2_macos_imageio_prmi_decode_update_scope_and_errors(PRISM_MACOS_BACKEND_CG, "CG-fallback");
    test_m01_2_macos_workspace_zero_manual_preregister_icon(PRISM_MACOS_BACKEND_AUTO, "AUTO/Metal");
    test_m01_2_macos_workspace_zero_manual_preregister_icon(PRISM_MACOS_BACKEND_CG, "CG-fallback");
    /* Q-03 M-02.2 (REQ-03 & REQ-04): macOS monotonic clock VSync, 0Hz idle, ScrollView & external WindowConfig */
    test_m02_2_macos_monotonic_clock_tooltip_smooth_scroll_and_idle_convergence();
    test_m02_2_macos_external_root_and_initial_window_config_passthrough();
    /* M-04 (R-05 / D-05): macOS NSAccessibility accessibilityIdentifier end-to-end, UTF-16 & teardown */
    test_m04_macos_a11y_identifier_roundtrip_unicode_update_and_teardown();
    /* Q-02 M-01.1: macOS 3-layer flipped NSView sandwich, PRMS slots, overlay hitTest & KVO focus */
    test_m01_macos_sandwich_pixels_hittest_passthrough_and_clip_containers(PRISM_MACOS_BACKEND_AUTO, "AUTO/Metal");
    test_m01_macos_sandwich_pixels_hittest_passthrough_and_clip_containers(PRISM_MACOS_BACKEND_CG, "CG-fallback");
    test_m01_macos_focus_kvo_descendant_pullback_and_no_oscillation();
    test_m01_macos_dual_plane_defer_reject_resize_dpi_surface_loss_and_teardown();
    test_m01_def01_macos_split_overlay_toggle_resize_dpi_and_stale_clear(PRISM_MACOS_BACKEND_AUTO, "AUTO/Metal");
    test_m01_def01_macos_split_overlay_toggle_resize_dpi_and_stale_clear(PRISM_MACOS_BACKEND_CG, "CG-fallback");
    test_m01_def02_macos_overlay_only_failure_atomic_scene_held_and_async_gpu_resync();
    test_m01_def03_macos_deferred_split_overlay_toggle_lockstep_and_resync(0, "sync");
    test_m01_def03_macos_deferred_split_overlay_toggle_lockstep_and_resync(1, "async_gpu");
    /* Q-02 M-02.1 (REQ-02, D-03, R-02): Non-activating child NSPanel & deferred lifecycle queue */
    test_m02_macos_child_nspanel_coords_ime_preservation_and_headless_guarantee();
    test_m02_macos_child_nspanel_outside_click_anchor_layer1_and_outside_parent();
    test_m02_macos_child_nspanel_parent_move_resize_2x_dpi_and_destroy_sync();
    test_m02_macos_deferred_lifecycle_delegate_queue_and_teardown_discard();
    /* Q-02 M-03.1 (REQ-03, D-04, R-03): Hardware VideoSurface slots, NV12 420v/420f, contentsGravity & 200-round endurance */
    test_m03_macos_video_nv12_colors_420v_vs_420f_checkerboard_and_stride_padding();
    test_m03_macos_video_contents_gravity_clip_overlay_and_cvpixelbuffer_bgra();
    test_m03_macos_video_iosurface_fallback_dpi_resize_defer_and_invalid_args();
    test_m03_macos_video_endurance_200_rounds_dynamic_slots_and_zero_leak();
    /* Q-02 M-04.1 (REQ-04, D-05, DEF-04): Multi-window controller, pthread wake, CloseRequested & overlapping window ownership */
    test_m04_def04_macos_overlapping_windows_outside_click_ownership();
    test_m04_macos_app_pthread_wake_0hz_idle_targeted_and_close_race();
    test_m04_macos_app_close_requested_veto_approve_and_non_last_window();
    test_m04_macos_app_deferred_lifecycle_mixed_open_popup_close_and_hooks();
    test_m04_macos_app_dual_window_video_popup_sandwich_headless_matrix();
    /* M-01.1 (REQ-01/REQ-02, D-01/D-02, R-03): macOS performKeyEquivalent receipt, dedup, Carbon Shift-punctuation normalization & Cocoa editing */
    test_m01_1_f02_perform_key_equiv_shift_punctuation_dedup_and_cocoa_editing();
    /* M-02.1 (REQ-03, D-03, R-04): macOS ViewCtx user timers, Debouncer, scope unmount cleanup & 0Hz idle pump */
    test_m02_1_f03_macos_user_timers_debouncer_scope_unmount_and_idle_pump();
    /* M-03.2 (REQ-04, D-04, R-05): macOS appearance hot-switch, multi-window isolation & viewDidChangeEffectiveAppearance */
    test_m03_2_f04_macos_appearance_hot_switch_multiwindow_and_effective_appearance();
    /* M-03.1 (REQ-01..REQ-04): macOS real host MountedTextEditor reactivity, Phase 2b/2c default key ordering & ViewCtx clipboard */
    test_m03_1_macos_editor_reactivity_focus_defaults_and_clipboard();
    /* M-02.1 (REQ-04, D-06): macOS NSAccessibilitySecureTextFieldSubrole mapping & role guard */
    test_m02_macos_a11y_secure_text_field_subrole();
    /* M-03.1 (REQ-02/REQ-04/REQ-05, D-07): macOS real CoreText F-01 wrap/SplitPane, F-02 secure editor E2E & F-03 multi-window custom kind */
    test_m03_1_f01_macos_coretext_narrow_wrap_and_split_pane_convergence();
    test_m03_1_f02_macos_secure_editor_e2e_coretext_a11y_and_toggle();
    test_m03_1_f03_macos_multiwindow_custom_kind_and_appearance_passthrough();
    /* M-01 (REQ-01/REQ-02, D-01/D-02): Pre-allocated WindowHandle/spawn_token, RaiseWindow, and read_only editor + Cmd+Y(can_redo) */
    test_m01_macos_prealloc_handle_spawn_token_hooks_and_raise_window();
    test_m01_macos_readonly_editor_ime_blink_and_cmd_y_can_redo();
    /* M-02 (REQ-03, D-03, N-02, R-04): Four-dim busy guard, bounded snapshot external drain, same-cycle render & destroy-race stress */
    test_m02_macos_four_dim_busy_predicates_and_n02_nested_loop_deferral();
    test_m02_macos_external_drain_bounded_snapshot_same_cycle_render_and_pairing();
    test_m05_def01_pump_once_single_snapshot_with_pending_nsevent();
    test_m02_macos_external_drain_multithread_destroy_uaf_stress();
    /* M-03 (REQ-04, D-04, N-03, R-05): NativeSlot focus, try_handle_key_equivalent & Layer-2 overlay cursor shield */
    test_m03_macos_request_focus_native_slot_no_pullback_oscillation();
    test_m03_macos_try_handle_key_equivalent_dedup_busy_and_deferred_sync();
    test_m03_macos_overlay_hover_cursor_shield_and_tracking_area_lifecycle();
    /* M-04 (REQ-05, D-05, N-05): Hardware video BT.601/BT.709 color matrix, CVBufferSetAttachment & fallback */
    test_m04_macos_video_bt601_bt709_color_matrix_and_attachments();
    /* PRISM-P1-01 (M-01.1): Run-Once first-frame 8-request lifecycle two-phase non-reentrant drain */
    test_m01_1_macos_run_once_first_frame_lifecycle_two_phase_drain();

    prism_bridge_rc_stats_t rc = prism_bridge_get_rc_stats();
    int32_t menu_live = prism_macos_menu_live_object_count();
    int32_t a11y_live = prism_macos_a11y_live_element_count();
    int32_t ct_live = prism_macos_text_global_live_count();
    int32_t ct_retain_anomalies = prism_macos_text_global_retain_anomalies();
    int32_t image_live =
        prism_macos_host_global_image_live_count() + prism_macos_host_global_cg_image_live_count();
    int32_t slot_clip_live = prism_macos_host_global_slot_clip_view_live_count();
    int32_t child_popup_live = prism_macos_host_global_child_popup_live_count();
    int32_t video_slots_live = prism_macos_video_global_slot_live_count();
    int32_t video_pools_live = prism_macos_video_global_pool_live_count();
    int32_t video_buffers_live = prism_macos_video_global_buffer_live_count();
    int32_t video_layers_live = prism_macos_video_global_layer_live_count();
    int32_t video_tex_cache_live = prism_macos_video_global_metal_tex_cache_live_count();
    int32_t app_live = prism_macos_app_global_live_count();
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
    if (menu_live != 0) {
      fprintf(stderr, "FAIL: leaked macOS native menu objects = %d\n", menu_live);
      g_failures += 1;
    }
    if (a11y_live != 0) {
      fprintf(stderr, "FAIL: leaked macOS NSAccessibility elements = %d\n", a11y_live);
      g_failures += 1;
    }
    if (ct_live != 0) {
      fprintf(stderr, "FAIL: leaked macOS CoreText shaped objects = %d\n", ct_live);
      g_failures += 1;
    }
    if (ct_retain_anomalies != 0) {
      fprintf(stderr, "FAIL: CoreText CFGetRetainCount anomalies = %d\n", ct_retain_anomalies);
      g_failures += 1;
    }
    if (image_live != 0) {
      fprintf(stderr, "FAIL: leaked macOS image pool/CGImageRef objects = %d\n", image_live);
      g_failures += 1;
    }
    if (slot_clip_live != 0) {
      fprintf(stderr, "FAIL: leaked macOS Layer 1 slot clip views = %d\n", slot_clip_live);
      g_failures += 1;
    }
    if (child_popup_live != 0) {
      fprintf(stderr, "FAIL: leaked macOS child NSPanel popups = %d\n", child_popup_live);
      g_failures += 1;
    }
    if (video_slots_live != 0 || video_pools_live != 0 || video_buffers_live != 0 ||
        video_layers_live != 0 || video_tex_cache_live != 0) {
      fprintf(stderr,
              "FAIL: leaked macOS video resources slots=%d pools=%d buffers=%d layers=%d tex_cache=%d\n",
              video_slots_live,
              video_pools_live,
              video_buffers_live,
              video_layers_live,
              video_tex_cache_live);
      g_failures += 1;
    }
    if (app_live != 0) {
      fprintf(stderr, "FAIL: leaked macOS app controllers = %d\n", app_live);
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
      fprintf(stderr, "MACOS_HOST_FAIL failures=%d tests=%d menu_live=%d a11y_live=%d ct_live=%d image_live=%d video_slots_live=%d video_pools_live=%d video_buffers_live=%d\n",
              g_failures, g_tests_run, menu_live, a11y_live, ct_live, image_live,
              video_slots_live, video_pools_live, video_buffers_live);
      return 1;
    }
    printf("MACOS_HOST_PASS tests=%d moonbit_init=%lld bytes_rc=%lld/%lld active_sessions=%d active_windows=%d menu_live=%d a11y_live=%d ct_live=%d ct_retain_anomalies=%d image_live=%d video_slots_live=%d video_pools_live=%d video_buffers_live=%d runtime_clean=%d\n",
           g_tests_run,
           (long long)rc.moonbit_init_calls,
           (long long)rc.bytes_alloc_count,
           (long long)rc.bytes_decref_count,
           prism_bridge_active_session_count(),
           prism_bridge_window_active_count(),
           menu_live,
           a11y_live,
           ct_live,
           ct_retain_anomalies,
           image_live,
           video_slots_live,
           video_pools_live,
           video_buffers_live,
           prism_bridge_runtime_is_clean());
    return 0;
  }
}
