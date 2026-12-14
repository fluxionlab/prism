#include <cmath>
#include <cstdint>
#include <cstdio>
#include <cstdlib>
#include <cstring>

#include "prism_spine_bridge.h"
#include "prism_windows_host.h"
#include "prism_windows_text.h"
#include "prism_wire.h"

#include <d2d1_1.h>
#include <d2d1_1helper.h>
#include <objbase.h>
#include <wincodec.h>

static int g_failures = 0;
static int g_tests_run = 0;

#define CHECK(cond, msg)                                                       \
  do {                                                                         \
    if (!(cond)) {                                                             \
      std::fprintf(stderr, "FAIL [%s:%d]: %s\n", __FILE__, __LINE__, (msg));   \
      g_failures += 1;                                                         \
      return;                                                                  \
    }                                                                          \
  } while (0)

#define CHECK_EQ_I32(actual, expected, msg)                                    \
  do {                                                                         \
    int32_t _a = (actual);                                                     \
    int32_t _e = (expected);                                                   \
    if (_a != _e) {                                                            \
      std::fprintf(stderr, "FAIL [%s:%d]: %s (actual=%d expected=%d)\n",       \
                   __FILE__, __LINE__, (msg), _a, _e);                         \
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
    std::memset(out, 0, 4);
    return;
  }
  size_t idx = (static_cast<size_t>(y) * static_cast<size_t>(width) + static_cast<size_t>(x)) * 4U;
  std::memcpy(out, rgba + idx, 4);
}

static int color_near(const uint8_t px[4], uint8_t r, uint8_t g, uint8_t b, int tol) {
  int dr = std::abs(static_cast<int>(px[0]) - static_cast<int>(r));
  int dg = std::abs(static_cast<int>(px[1]) - static_cast<int>(g));
  int db = std::abs(static_cast<int>(px[2]) - static_cast<int>(b));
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
      size_t idx = (static_cast<size_t>(y) * static_cast<size_t>(width) + static_cast<size_t>(x)) * 4U;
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
      size_t idx = (static_cast<size_t>(y) * static_cast<size_t>(width) + static_cast<size_t>(x)) * 4U;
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
      size_t idx = (static_cast<size_t>(y) * static_cast<size_t>(width) + static_cast<size_t>(x)) * 4U;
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
      size_t idx = (static_cast<size_t>(y) * static_cast<size_t>(width) + static_cast<size_t>(x)) * 4U;
      if (std::memcmp(a + idx, b + idx, 4) != 0) {
        diff += 1;
      }
    }
  }
  return diff;
}

static void write_u32_le(uint8_t *p, uint32_t v) {
  p[0] = static_cast<uint8_t>(v & 0xFFU);
  p[1] = static_cast<uint8_t>((v >> 8) & 0xFFU);
  p[2] = static_cast<uint8_t>((v >> 16) & 0xFFU);
  p[3] = static_cast<uint8_t>((v >> 24) & 0xFFU);
}

static void write_i32_le(uint8_t *p, int32_t v) {
  uint32_t u;
  std::memcpy(&u, &v, sizeof(u));
  write_u32_le(p, u);
}

static void write_f64_le(uint8_t *p, double v) {
  uint64_t bits;
  std::memcpy(&bits, &v, sizeof(bits));
  write_u32_le(p, static_cast<uint32_t>(bits & 0xFFFFFFFFULL));
  write_u32_le(p + 4, static_cast<uint32_t>(bits >> 32));
}

static const char *backend_name(prism_windows_backend_t b) {
  switch (b) {
    case PRISM_WINDOWS_BACKEND_D3D11_HW:
      return "D3D11_HW";
    case PRISM_WINDOWS_BACKEND_D3D11_WARP:
      return "D3D11_WARP";
    case PRISM_WINDOWS_BACKEND_WIC:
      return "WIC";
    default:
      return "AUTO";
  }
}

/* ---- Test 1 & 2: Full counter_app_root pixel & lifecycle sequence (AUTO + forced D3D11 WARP) ---- */

static void test_counter_app_full_pixel_sequence(
    prism_windows_backend_t requested_backend,
    const char *label) {
  g_tests_run += 1;

  prism_windows_host_config_t cfg = prism_windows_host_default_config(PRISM_APP_KIND_COUNTER);
  cfg.logical_width = 400.0;
  cfg.logical_height = 300.0;
  cfg.scale_factor = 1.0;
  cfg.requested_backend = requested_backend;

  prism_windows_host_t *host = prism_windows_host_create(&cfg);
  CHECK(host != nullptr, "prism_windows_host_create succeeded");

  int32_t pw = 0;
  int32_t ph = 0;
  prism_windows_host_get_physical_size(host, &pw, &ph);
  CHECK_EQ_I32(pw, 400, "physical width == 400");
  CHECK_EQ_I32(ph, 300, "physical height == 300");

  prism_windows_host_stats_t st = prism_windows_host_get_stats(host);
  CHECK_EQ_I32(st.hwnd_created, 1, "real Win32 HWND created");
  CHECK_EQ_I32(st.current_cursor_kind, PRISM_CURSOR_ARROW, "initial cursor Arrow");
  CHECK_EQ_I32(st.hcursor_matches_kind, 1, "initial HCURSOR matches IDC_ARROW");
  CHECK(st.wm_setcursor_handled >= 1, "WM_SETCURSOR handled by WndProc");
  if (requested_backend == PRISM_WINDOWS_BACKEND_D3D11_WARP) {
    CHECK_EQ_I32(
        static_cast<int32_t>(st.active_backend),
        static_cast<int32_t>(PRISM_WINDOWS_BACKEND_D3D11_WARP),
        "forced D3D11 WARP backend active");
  }

  size_t fb_bytes = static_cast<size_t>(pw) * static_cast<size_t>(ph) * 4U;
  uint8_t *fb0 = static_cast<uint8_t *>(std::malloc(fb_bytes));
  uint8_t *fb1 = static_cast<uint8_t *>(std::malloc(fb_bytes));
  uint8_t *fb2 = static_cast<uint8_t *>(std::malloc(fb_bytes));
  CHECK(fb0 != nullptr && fb1 != nullptr && fb2 != nullptr, "allocated readback buffers");

  /* 1. Initial frame: real DirectWrite glyphs + rounded buttons + pure white far background */
  CHECK_EQ_I32(prism_windows_host_render_frame(host), PRISM_OK, "frame 0 render ok");
  CHECK_EQ_I32(prism_windows_host_read_pixels(host, fb0, fb_bytes), PRISM_OK, "read frame 0 pixels");

  st = prism_windows_host_get_stats(host);
  CHECK_EQ_I32(st.decode_errors, 0, "frame 0 decode_errors == 0");
  CHECK_EQ_I32(st.raster_errors, 0, "frame 0 raster_errors == 0");
  CHECK_EQ_I32(st.backing_draw_count, 1, "frame 0 backing_draw_count == 1");
  CHECK(st.dw_measure_calls >= 3, "frame 0 invoked real DirectWrite measure >= 3 times");
  CHECK(st.dw_live_count >= 3, "frame 0 has >= 3 live IDWriteTextLayout objects");
  CHECK(st.dw_draw_calls >= 3, "frame 0 drew >= 3 DirectWrite text runs");

  /* Verify "Count: 0" text box (16..180, 16..44) contains real dark glyph pixels */
  int32_t label_dark_0 = count_dark_pixels(fb0, pw, ph, 16, 16, 180, 44);
  CHECK(label_dark_0 >= 30, "first frame label contains real DirectWrite glyph pixels");

  /* Verify Increment button (16..176, 56..96): blue normal fill (#2563EB) + white text glyphs */
  uint8_t btn_px[4];
  sample_pixel(fb0, pw, ph, 24, 64, btn_px);
  CHECK(color_near(btn_px, 37, 99, 235, 3), "Increment button normal fill matches #2563EB");
  int32_t btn_glyphs_0 = count_bright_white_pixels(fb0, pw, ph, 36, 62, 156, 90);
  CHECK(btn_glyphs_0 >= 30, "Increment button contains white DirectWrite glyph pixels");

  /* Verify far background (240..395, 180..295) is 100% pure white */
  CHECK_EQ_I32(
      count_non_bg_pixels(fb0, pw, ph, 240, 180, 395, 295, 255, 255, 255),
      0,
      "far background is pure white");

  /* 2. Hover onto Increment button (96, 76) via genuine Win32 WM_MOUSEMOVE */
  int32_t dw_measures_before_hover = st.dw_measure_calls;
  CHECK_EQ_I32(prism_windows_host_send_win32_mouse_move(host, 96.0, 76.0, 0), PRISM_OK, "WM_MOUSEMOVE hover ok");
  CHECK_EQ_I32(prism_windows_host_read_pixels(host, fb1, fb_bytes), PRISM_OK, "read hover pixels");

  st = prism_windows_host_get_stats(host);
  prism_frame_stats_t fstats;
  CHECK_EQ_I32(prism_windows_host_get_frame_stats(host, &fstats), PRISM_OK, "hover frame stats ok");
  CHECK_EQ_I32(st.current_cursor_kind, PRISM_CURSOR_POINTING_HAND, "hover cursor PointingHand");
  CHECK_EQ_I32(st.hcursor_matches_kind, 1, "HCURSOR matches IDC_HAND");
  CHECK_EQ_I32(fstats.layout_patches, 0, "hover caused 0 layout patches");
  CHECK_EQ_I32(fstats.text_measure_calls, 0, "hover caused 0 layout text_measure_calls");
  CHECK_EQ_I32(st.dw_measure_calls, dw_measures_before_hover, "hover caused 0 DirectWrite remeasures");
  CHECK(st.win32_mouse_events_handled >= 1, "Win32 WndProc handled WM_MOUSEMOVE");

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

  /* 3. Leave viewport via genuine Win32 WM_MOUSELEAVE -> Arrow cursor + pixels restored */
  CHECK_EQ_I32(prism_windows_host_send_win32_mouse_leave(host), PRISM_OK, "WM_MOUSELEAVE ok");
  CHECK_EQ_I32(prism_windows_host_read_pixels(host, fb1, fb_bytes), PRISM_OK, "read post-leave pixels");

  st = prism_windows_host_get_stats(host);
  CHECK_EQ_I32(prism_windows_host_get_frame_stats(host, &fstats), PRISM_OK, "leave frame stats ok");
  CHECK_EQ_I32(st.current_cursor_kind, PRISM_CURSOR_ARROW, "leave restored Arrow cursor");
  CHECK_EQ_I32(st.hcursor_matches_kind, 1, "HCURSOR matches IDC_ARROW");
  CHECK_EQ_I32(fstats.layout_patches, 0, "leave caused 0 layout patches");
  CHECK_EQ_I32(st.dw_measure_calls, dw_measures_before_hover, "leave caused 0 DirectWrite remeasures");
  CHECK(std::memcmp(fb0, fb1, fb_bytes) == 0, "leave restored framebuffer byte-for-byte to frame 0");

  /* 4. Click Increment button via genuine Win32 WM_MOUSEMOVE -> WM_LBUTTONDOWN -> WM_LBUTTONUP */
  CHECK_EQ_I32(prism_windows_host_send_win32_mouse_move(host, 96.0, 76.0, 0), PRISM_OK, "pre-click move ok");
  CHECK_EQ_I32(
      prism_windows_host_send_win32_mouse_down(host, 96.0, 76.0, PRISM_MOUSE_BUTTON_LEFT, 1, 0),
      PRISM_OK,
      "WM_LBUTTONDOWN ok");
  CHECK_EQ_I32(prism_windows_host_read_pixels(host, fb1, fb_bytes), PRISM_OK, "read pressed pixels");
  sample_pixel(fb1, pw, ph, 24, 64, btn_px);
  CHECK(color_near(btn_px, 29, 78, 216, 3), "Increment button pressed fill matches #1D4ED8");

  CHECK_EQ_I32(
      prism_windows_host_send_win32_mouse_up(host, 96.0, 76.0, PRISM_MOUSE_BUTTON_LEFT, 1, 0),
      PRISM_OK,
      "WM_LBUTTONUP ok");
  CHECK_EQ_I32(prism_windows_host_read_pixels(host, fb1, fb_bytes), PRISM_OK, "read clicked pixels");

  st = prism_windows_host_get_stats(host);
  CHECK(st.dw_release_count >= 1, "click physically IUnknown::Released superseded 'Count: 0' IDWriteTextLayout");
  int32_t label_diff = count_differing_pixels(fb0, fb1, pw, ph, 16, 16, 180, 44);
  int32_t label_dark_1 = count_dark_pixels(fb1, pw, ph, 16, 16, 180, 44);
  CHECK(label_diff > 10, "click updated label pixels ('Count: 0' -> 'Count: 1')");
  CHECK(label_dark_1 >= 30, "updated 'Count: 1' label has non-empty glyph pixels");
  /* Untouched Theme button (16..176, 108..144) and far background must be byte-for-byte unchanged */
  CHECK_EQ_I32(
      count_differing_pixels(fb0, fb1, pw, ph, 16, 108, 176, 144),
      0,
      "click left Theme button untouched (strict local damage repaint)");
  CHECK_EQ_I32(
      count_differing_pixels(fb0, fb1, pw, ph, 240, 180, 395, 295),
      0,
      "click left far background byte-for-byte unchanged");

  /* 5. Move away to clear hover, then visual-only button color update -> 0 layout, 0 DirectWrite remeasure */
  CHECK_EQ_I32(prism_windows_host_send_win32_mouse_move(host, 340.0, 240.0, 0), PRISM_OK, "move away ok");
  CHECK_EQ_I32(prism_windows_host_read_pixels(host, fb1, fb_bytes), PRISM_OK, "read pre-visual pixels");
  st = prism_windows_host_get_stats(host);
  CHECK_EQ_I32(st.current_cursor_kind, PRISM_CURSOR_ARROW, "move away restored Arrow cursor");
  int32_t dw_measures_before_vis = st.dw_measure_calls;

  prism_host_event_t ev_vis = prism_event_visual_only_update();
  CHECK_EQ_I32(prism_windows_host_dispatch_event(host, &ev_vis), PRISM_OK, "visual-only update ok");
  CHECK_EQ_I32(prism_windows_host_read_pixels(host, fb2, fb_bytes), PRISM_OK, "read post-visual pixels");

  st = prism_windows_host_get_stats(host);
  CHECK_EQ_I32(prism_windows_host_get_frame_stats(host, &fstats), PRISM_OK, "visual frame stats ok");
  CHECK_EQ_I32(fstats.layout_patches, 0, "visual-only update 0 layout patches");
  CHECK_EQ_I32(fstats.text_measure_calls, 0, "visual-only update 0 layout text_measure_calls");
  CHECK_EQ_I32(st.dw_measure_calls, dw_measures_before_vis, "visual-only update 0 DirectWrite remeasures");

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

  /* 6. Idle tick -> IS_NOOP strictly skips backing draw */
  int32_t draws_before_idle = st.backing_draw_count;
  int32_t noop_before_idle = st.skipped_noop_frames;

  prism_host_event_t ev_idle = prism_event_idle_tick();
  CHECK_EQ_I32(prism_windows_host_dispatch_event(host, &ev_idle), PRISM_OK, "idle tick ok");
  CHECK_EQ_I32(prism_windows_host_read_pixels(host, fb1, fb_bytes), PRISM_OK, "read post-idle pixels");

  st = prism_windows_host_get_stats(host);
  CHECK_EQ_I32(st.last_flags, PRISM_FRAME_FLAG_IS_NOOP, "idle frame IS_NOOP");
  CHECK_EQ_I32(st.backing_draw_count, draws_before_idle, "idle frame skipped backing draw");
  CHECK_EQ_I32(st.skipped_noop_frames, noop_before_idle + 1, "skipped_noop_frames incremented");
  CHECK(std::memcmp(fb1, fb2, fb_bytes) == 0, "idle frame left persistent backing untouched");

  /* 7. Clear last visible node -> has_damage && !has_ops erases every pixel to pure background */
  prism_host_event_t ev_clear = prism_event_clear_last_node();
  CHECK_EQ_I32(prism_windows_host_dispatch_event(host, &ev_clear), PRISM_OK, "clear last node ok");
  CHECK_EQ_I32(prism_windows_host_read_pixels(host, fb1, fb_bytes), PRISM_OK, "read post-clear pixels");

  st = prism_windows_host_get_stats(host);
  CHECK_EQ_I32(st.last_flags, PRISM_FRAME_FLAG_HAS_DAMAGE, "clear-last-node has_damage && !has_ops");
  CHECK_EQ_I32(st.clear_only_frames, 1, "clear_only_frames == 1");
  CHECK_EQ_I32(st.last_command_count, 0, "clear-last-node command_count == 0");
  CHECK(st.last_damage_count >= 1, "clear-last-node damage_count >= 1");
  CHECK_EQ_I32(
      count_non_bg_pixels(fb1, pw, ph, 0, 0, pw, ph, 255, 255, 255),
      0,
      "clear-last-node erased ALL pixels to pure white with zero ghost remnants");

  /* 8. Destroy window -> strict clean diagnostics + IUnknown::Release live count == 0 */
  prism_session_diagnostics_t final_diag;
  prism_windows_host_stats_t final_stats;
  std::memset(&final_diag, 0, sizeof(final_diag));
  std::memset(&final_stats, 0, sizeof(final_stats));
  size_t leaked = prism_windows_host_destroy(host, &final_diag, &final_stats);

  std::free(fb0);
  std::free(fb1);
  std::free(fb2);

  CHECK_EQ_I32(static_cast<int32_t>(leaked), 0, "text pool leaked 0 entries");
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
  CHECK_EQ_I32(final_stats.dw_live_count, 0, "DirectWrite live IDWriteTextLayout count == 0");
  CHECK_EQ_I32(final_stats.dw_alloc_count, final_stats.dw_release_count, "all DirectWrite objects Released");
  CHECK_EQ_I32(final_stats.dw_nonzero_final_release_count, 0, "all IUnknown::Release returned refcount 0");
  CHECK_EQ_I32(prism_bridge_active_session_count(), 0, "active MoonBit sessions == 0");

  std::printf(
      "  [ok] counter_app_root (%s, backend=%s, dw_alloc=%d, dw_rel=%d, dw_live=%d, label_px=%d)\n",
      label,
      backend_name(final_stats.active_backend),
      final_stats.dw_alloc_count,
      final_stats.dw_release_count,
      final_stats.dw_live_count,
      label_dark_0);
}

/* ---- Test 3: Second business root (toggle_banner_root) at High-DPI 2.0x + direct no-next-frame destroy ---- */

static void test_toggle_banner_root_hidpi_2x_direct_destroy(void) {
  g_tests_run += 1;

  prism_windows_host_config_t cfg = prism_windows_host_default_config(PRISM_APP_KIND_TOGGLE_BANNER);
  cfg.logical_width = 420.0;
  cfg.logical_height = 280.0;
  cfg.scale_factor = 2.0;
  cfg.requested_backend = PRISM_WINDOWS_BACKEND_AUTO;

  prism_windows_host_t *host = prism_windows_host_create(&cfg);
  CHECK(host != nullptr, "toggle_banner host created");

  int32_t pw = 0;
  int32_t ph = 0;
  prism_windows_host_get_physical_size(host, &pw, &ph);
  CHECK_EQ_I32(pw, 840, "High-DPI 2x physical width == 840");
  CHECK_EQ_I32(ph, 560, "High-DPI 2x physical height == 560");

  size_t fb_bytes = static_cast<size_t>(pw) * static_cast<size_t>(ph) * 4U;
  uint8_t *fb0 = static_cast<uint8_t *>(std::malloc(fb_bytes));
  uint8_t *fb1 = static_cast<uint8_t *>(std::malloc(fb_bytes));
  CHECK(fb0 != nullptr && fb1 != nullptr, "allocated 2x readback buffers");

  CHECK_EQ_I32(prism_windows_host_render_frame(host), PRISM_OK, "toggle_banner frame 0 ok");
  CHECK_EQ_I32(prism_windows_host_read_pixels(host, fb0, fb_bytes), PRISM_OK, "read toggle_banner frame 0");

  /* Banner (16..276, 16..60 logical -> 32..552, 32..120 physical): standby bg #E2E8F0 + dark text */
  uint8_t px[4];
  sample_pixel(fb0, pw, ph, 520, 76, px);
  CHECK(color_near(px, 226, 232, 240, 3), "banner standby bg matches #E2E8F0");
  int32_t banner_dark = count_dark_pixels(fb0, pw, ph, 48, 36, 480, 112);
  CHECK(banner_dark >= 100, "High-DPI 2x banner text has crisp non-empty DirectWrite glyphs");

  /* Toggle Mode button (16..196, 72..112 logical -> 32..392, 144..224 physical): #0F766E */
  sample_pixel(fb0, pw, ph, 48, 160, px);
  CHECK(color_near(px, 15, 118, 110, 3), "Toggle Mode button normal fill matches #0F766E");

  /* Hover Toggle Mode button (logical 106, 92) -> PointingHand + #14B8A6 + 0 layout + 0 DirectWrite remeasure */
  prism_windows_host_stats_t st_before = prism_windows_host_get_stats(host);
  CHECK_EQ_I32(prism_windows_host_send_win32_mouse_move(host, 106.0, 92.0, 0), PRISM_OK, "toggle hover ok");
  CHECK_EQ_I32(prism_windows_host_read_pixels(host, fb1, fb_bytes), PRISM_OK, "read toggle hover");

  prism_windows_host_stats_t st = prism_windows_host_get_stats(host);
  prism_frame_stats_t fstats;
  CHECK_EQ_I32(prism_windows_host_get_frame_stats(host, &fstats), PRISM_OK, "toggle hover stats ok");
  CHECK_EQ_I32(st.current_cursor_kind, PRISM_CURSOR_POINTING_HAND, "toggle hover cursor PointingHand");
  CHECK_EQ_I32(fstats.layout_patches, 0, "toggle hover 0 layout patches");
  CHECK_EQ_I32(st.dw_measure_calls, st_before.dw_measure_calls, "toggle hover 0 DirectWrite remeasures");
  sample_pixel(fb1, pw, ph, 48, 160, px);
  CHECK(color_near(px, 20, 184, 166, 3), "Toggle Mode hover fill matches #14B8A6");

  /* Click Toggle Mode -> banner flips to Active green #BBF7D0 + text updates + far bg untouched */
  CHECK_EQ_I32(
      prism_windows_host_send_win32_mouse_down(host, 106.0, 92.0, PRISM_MOUSE_BUTTON_LEFT, 1, 0),
      PRISM_OK,
      "toggle down ok");
  CHECK_EQ_I32(
      prism_windows_host_send_win32_mouse_up(host, 106.0, 92.0, PRISM_MOUSE_BUTTON_LEFT, 1, 0),
      PRISM_OK,
      "toggle up ok");
  CHECK_EQ_I32(prism_windows_host_read_pixels(host, fb1, fb_bytes), PRISM_OK, "read toggle active");

  sample_pixel(fb1, pw, ph, 520, 76, px);
  CHECK(color_near(px, 187, 247, 208, 3), "banner active bg matches #BBF7D0");
  CHECK_EQ_I32(
      count_differing_pixels(fb0, fb1, pw, ph, 600, 320, 820, 540),
      0,
      "toggle click left far High-DPI background byte-for-byte unchanged");

  /* Direct destroy with live DirectWrite objects held (NO ClearLastNode, NO Close, NO next frame) */
  st = prism_windows_host_get_stats(host);
  CHECK(st.dw_live_count >= 2, "at least 2 live DirectWrite objects prior to direct destroy");

  prism_session_diagnostics_t final_diag;
  prism_windows_host_stats_t final_stats;
  size_t leaked = prism_windows_host_destroy(host, &final_diag, &final_stats);

  std::free(fb0);
  std::free(fb1);

  CHECK_EQ_I32(static_cast<int32_t>(leaked), 0, "direct destroy leaked 0 pool entries");
  CHECK_EQ_I32(final_diag.is_strictly_clean, 1, "toggle_banner strictly clean after direct destroy");
  CHECK_EQ_I32(final_stats.dw_live_count, 0, "DirectWrite live count == 0 after direct destroy");
  CHECK_EQ_I32(final_stats.dw_alloc_count, final_stats.dw_release_count, "all DW objects Released");
  CHECK_EQ_I32(final_stats.dw_nonzero_final_release_count, 0, "all IUnknown::Release returned 0");
  CHECK_EQ_I32(prism_bridge_active_session_count(), 0, "active sessions == 0");

  std::printf(
      "  [ok] toggle_banner_root (HiDPI 2x 840x560, dw_alloc=%d, dw_rel=%d, dw_live=%d, banner_px=%d)\n",
      final_stats.dw_alloc_count,
      final_stats.dw_release_count,
      final_stats.dw_live_count,
      banner_dark);
}

/* ---- Test 4: UTF-16 embedded NUL & color Emoji ("A\0😀") real DirectWrite rendering ---- */

static void test_utf16_embedded_nul_and_emoji_directwrite_pixels(void) {
  g_tests_run += 1;

  prism_windows_host_config_t cfg = prism_windows_host_default_config(PRISM_APP_KIND_COUNTER);
  cfg.use_utf16_probe = 1;
  cfg.logical_width = 300.0;
  cfg.logical_height = 120.0;
  cfg.scale_factor = 1.0;

  prism_windows_host_t *host = prism_windows_host_create(&cfg);
  CHECK(host != nullptr, "utf16 probe Windows host created");

  int32_t pw = 0;
  int32_t ph = 0;
  prism_windows_host_get_physical_size(host, &pw, &ph);
  size_t fb_bytes = static_cast<size_t>(pw) * static_cast<size_t>(ph) * 4U;
  uint8_t *fb = static_cast<uint8_t *>(std::malloc(fb_bytes));
  CHECK(fb != nullptr, "allocated utf16 probe fb");

  CHECK_EQ_I32(prism_windows_host_render_frame(host), PRISM_OK, "utf16 probe render ok");
  CHECK_EQ_I32(prism_windows_host_read_pixels(host, fb, fb_bytes), PRISM_OK, "read utf16 probe pixels");

  int32_t non_white = count_non_bg_pixels(fb, pw, ph, 0, 0, 160, 80, 255, 255, 255);
  int32_t chromatic = 0;
  for (int32_t y = 0; y < 80; y++) {
    for (int32_t x = 0; x < 160; x++) {
      uint8_t px[4];
      sample_pixel(fb, pw, ph, x, y, px);
      if (std::abs(static_cast<int>(px[0]) - static_cast<int>(px[2])) > 30) {
        chromatic += 1;
      }
    }
  }
  CHECK(non_white >= 40, "UTF-16 probe 'A\\0😀' rendered non-empty DirectWrite pixels");
  CHECK(chromatic >= 15, "UTF-16 probe rendered color Emoji surrogate pair pixels via ENABLE_COLOR_FONT");

  prism_session_diagnostics_t final_diag;
  prism_windows_host_stats_t final_stats;
  size_t leaked = prism_windows_host_destroy(host, &final_diag, &final_stats);
  std::free(fb);

  CHECK_EQ_I32(static_cast<int32_t>(leaked), 0, "utf16 probe leaked 0 entries");
  CHECK_EQ_I32(final_diag.is_strictly_clean, 1, "utf16 probe strictly clean");
  CHECK_EQ_I32(final_stats.dw_live_count, 0, "utf16 probe DirectWrite live count == 0");
  CHECK_EQ_I32(final_stats.dw_nonzero_final_release_count, 0, "utf16 probe final Release == 0");

  std::printf(
      "  [ok] utf16_probe ('A\\0😀', non_white_px=%d, emoji_chromatic_px=%d, dw_live=%d)\n",
      non_white,
      chromatic,
      final_stats.dw_live_count);
}

/* ---- Test 5: D-05 / N-03 single-pass union clip (no Clear() wipe + zero double-blend) ---- */

static void test_overlapping_damage_rects_no_double_blend_and_no_clear_wipe(void) {
  g_tests_run += 1;

  prism_windows_host_config_t cfg = prism_windows_host_default_config(PRISM_APP_KIND_COUNTER);
  cfg.logical_width = 240.0;
  cfg.logical_height = 240.0;
  cfg.scale_factor = 1.0;

  prism_windows_host_t *host = prism_windows_host_create(&cfg);
  CHECK(host != nullptr, "union-clip host created");

  /*
   * Step A (N-03 proof): Pre-seed the entire persistent backing with solid teal (0, 128, 128)
   * using a full-viewport damage frame. If an incremental frame mistakenly called
   * ID2D1RenderTarget::Clear(), pixels outside the damage union at (10, 10) and (140, 35)
   * would be wiped to white (255, 255, 255) instead of preserving teal (0, 128, 128)!
   */
  {
    const int32_t seed_display_len = 24 + 32 + 80; /* 136 */
    const int32_t seed_total_len = 40 + seed_display_len; /* 176 */
    uint8_t sbuf[176];
    std::memset(sbuf, 0, sizeof(sbuf));
    write_u32_le(sbuf + 0, PRISM_FRAME_COMMIT_MAGIC);
    write_i32_le(sbuf + 4, PRISM_PROTOCOL_VERSION);
    write_i32_le(sbuf + 8, 1);
    write_i32_le(sbuf + 12, PRISM_FRAME_FLAG_HAS_DAMAGE | PRISM_FRAME_FLAG_HAS_OPS);
    write_i32_le(sbuf + 16, PRISM_CURSOR_ARROW);
    write_i32_le(sbuf + 28, seed_display_len);
    write_i32_le(sbuf + 32, seed_total_len);

    uint8_t *sd = sbuf + 40;
    write_u32_le(sd + 0, PRISM_LOCUS_WIRE_MAGIC);
    write_i32_le(sd + 4, PRISM_LOCUS_WIRE_VERSION);
    write_i32_le(sd + 8, 1);
    write_i32_le(sd + 12, 1);
    write_i32_le(sd + 16, seed_display_len);

    write_f64_le(sd + 24, 0.0);
    write_f64_le(sd + 32, 0.0);
    write_f64_le(sd + 40, 240.0);
    write_f64_le(sd + 48, 240.0);

    uint8_t *sop = sd + 56;
    write_i32_le(sop + 0, PRISM_LOCUS_OP_DRAW_RECT_FILL);
    write_i32_le(sop + 4, 80);
    write_f64_le(sop + 8, 0.0);
    write_f64_le(sop + 16, 0.0);
    write_f64_le(sop + 24, 240.0);
    write_f64_le(sop + 32, 240.0);
    write_i32_le(sop + 40, PRISM_PAINT_SOLID);
    write_f64_le(sop + 48, 0.0);
    write_f64_le(sop + 56, 128.0 / 255.0);
    write_f64_le(sop + 64, 128.0 / 255.0);
    write_f64_le(sop + 72, 1.0);

    prism_frame_commit_view_t sview;
    int32_t serr = 0;
    CHECK_EQ_I32(prism_decode_frame_commit(sbuf, sizeof(sbuf), &sview, &serr), PRISM_OK, "seed commit decode ok");
    CHECK_EQ_I32(prism_windows_host_rasterize_commit_for_test(host, &sview), PRISM_OK, "seed commit rasterize ok");
  }

  /*
   * Step B (D-05 + N-03): Incremental frame with:
   * - 2 overlapping damage rects: (20, 20, 100, 100) and (60, 60, 100, 100)
   *   Overlap region: (60..120, 60..120).
   *   Point (140, 35) is inside bounding box (20..160, 20..160) but OUTSIDE the union!
   * - 1 DrawRectFill (20, 20, 140, 140) with semi-transparent red (1.0, 0.0, 0.0, 0.5).
   *
   * Single-pass WINDING union clip + FillGeometry(union_geom, white) MUST yield:
   * - (35,35), (90,90), (140,140): IDENTICAL single-blended ~(255, 128, 128, 255)
   * - (10,10) AND (140,35): UNTOUCHED teal (0, 128, 128, 255) proving Clear() was NEVER called!
   */
  const int32_t display_len = 24 + 2 * 32 + 80; /* 168 */
  const int32_t total_len = 40 + display_len;   /* 208 */
  uint8_t buf[208];
  std::memset(buf, 0, sizeof(buf));

  write_u32_le(buf + 0, PRISM_FRAME_COMMIT_MAGIC);
  write_i32_le(buf + 4, PRISM_PROTOCOL_VERSION);
  write_i32_le(buf + 8, 2);
  write_i32_le(buf + 12, PRISM_FRAME_FLAG_HAS_DAMAGE | PRISM_FRAME_FLAG_HAS_OPS);
  write_i32_le(buf + 16, PRISM_CURSOR_ARROW);
  write_i32_le(buf + 28, display_len);
  write_i32_le(buf + 32, total_len);

  uint8_t *d = buf + 40;
  write_u32_le(d + 0, PRISM_LOCUS_WIRE_MAGIC);
  write_i32_le(d + 4, PRISM_LOCUS_WIRE_VERSION);
  write_i32_le(d + 8, 2);
  write_i32_le(d + 12, 1);
  write_i32_le(d + 16, display_len);

  write_f64_le(d + 24, 20.0);
  write_f64_le(d + 32, 20.0);
  write_f64_le(d + 40, 100.0);
  write_f64_le(d + 48, 100.0);

  write_f64_le(d + 56, 60.0);
  write_f64_le(d + 64, 60.0);
  write_f64_le(d + 72, 100.0);
  write_f64_le(d + 80, 100.0);

  uint8_t *op = d + 88;
  write_i32_le(op + 0, PRISM_LOCUS_OP_DRAW_RECT_FILL);
  write_i32_le(op + 4, 80);
  write_f64_le(op + 8, 20.0);
  write_f64_le(op + 16, 20.0);
  write_f64_le(op + 24, 140.0);
  write_f64_le(op + 32, 140.0);
  write_i32_le(op + 40, PRISM_PAINT_SOLID);
  write_f64_le(op + 48, 1.0);
  write_f64_le(op + 56, 0.0);
  write_f64_le(op + 64, 0.0);
  write_f64_le(op + 72, 0.5);

  prism_frame_commit_view_t view;
  int32_t err_off = 0;
  CHECK_EQ_I32(
      prism_decode_frame_commit(buf, sizeof(buf), &view, &err_off),
      PRISM_OK,
      "synthetic overlapping-damage FrameCommit decoded cleanly");
  CHECK_EQ_I32(
      prism_windows_host_rasterize_commit_for_test(host, &view),
      PRISM_OK,
      "synthetic overlapping-damage rasterization ok");

  int32_t pw = 0;
  int32_t ph = 0;
  prism_windows_host_get_physical_size(host, &pw, &ph);
  size_t fb_bytes = static_cast<size_t>(pw) * static_cast<size_t>(ph) * 4U;
  uint8_t *fb = static_cast<uint8_t *>(std::malloc(fb_bytes));
  CHECK(fb != nullptr, "allocated union-clip fb");
  CHECK_EQ_I32(prism_windows_host_read_pixels(host, fb, fb_bytes), PRISM_OK, "read union-clip pixels");

  uint8_t px_r1[4], px_overlap[4], px_r2[4], px_out_corner[4], px_out_bbox[4];
  sample_pixel(fb, pw, ph, 35, 35, px_r1);
  sample_pixel(fb, pw, ph, 90, 90, px_overlap);
  sample_pixel(fb, pw, ph, 140, 140, px_r2);
  sample_pixel(fb, pw, ph, 10, 10, px_out_corner);
  sample_pixel(fb, pw, ph, 140, 35, px_out_bbox);

  CHECK(color_near(px_r1, 255, 128, 128, 3), "rect-1-only pixel blended once (~255,128,128)");
  CHECK(std::memcmp(px_r1, px_overlap, 4) == 0, "overlap pixel IDENTICAL to rect-1-only (ZERO double-blending)");
  CHECK(std::memcmp(px_r1, px_r2, 4) == 0, "rect-2-only pixel IDENTICAL to rect-1-only");
  CHECK(color_near(px_out_corner, 0, 128, 128, 1), "outside-bbox corner preserved pre-existing teal (N-03 no Clear wipe)");
  CHECK(color_near(px_out_bbox, 0, 128, 128, 1), "inside-bbox-outside-union preserved pre-existing teal (exact union clip)");

  prism_session_diagnostics_t final_diag;
  prism_windows_host_stats_t final_stats;
  size_t leaked = prism_windows_host_destroy(host, &final_diag, &final_stats);
  std::free(fb);

  CHECK_EQ_I32(static_cast<int32_t>(leaked), 0, "union-clip host leaked 0 entries");
  CHECK_EQ_I32(final_diag.is_strictly_clean, 1, "union-clip host strictly clean");
  CHECK_EQ_I32(final_stats.dw_live_count, 0, "union-clip host DirectWrite live == 0");

  std::printf(
      "  [ok] overlapping_damage_union_clip (r1=(%u,%u,%u) overlap=(%u,%u,%u) bbox_outside=(%u,%u,%u))\n",
      px_r1[0], px_r1[1], px_r1[2],
      px_overlap[0], px_overlap[1], px_overlap[2],
      px_out_bbox[0], px_out_bbox[1], px_out_bbox[2]);
}

/* ---- Test 6: Dynamic Resize + DPI change (2.0x and fractional 1.5x) backing reallocation ---- */

static void test_resize_and_dpi_scale_change(void) {
  g_tests_run += 1;

  prism_windows_host_config_t cfg = prism_windows_host_default_config(PRISM_APP_KIND_COUNTER);
  cfg.logical_width = 400.0;
  cfg.logical_height = 300.0;
  cfg.scale_factor = 1.0;

  prism_windows_host_t *host = prism_windows_host_create(&cfg);
  CHECK(host != nullptr, "resize host created");
  CHECK_EQ_I32(prism_windows_host_render_frame(host), PRISM_OK, "pre-resize frame 0 ok");

  prism_host_event_t ev_resize = prism_event_resize(500.0, 360.0, 2.0);
  CHECK_EQ_I32(prism_windows_host_dispatch_event(host, &ev_resize), PRISM_OK, "resize 500x360@2x ok");

  int32_t pw = 0;
  int32_t ph = 0;
  prism_windows_host_get_physical_size(host, &pw, &ph);
  CHECK_EQ_I32(pw, 1000, "resized 2x physical width == 1000");
  CHECK_EQ_I32(ph, 720, "resized 2x physical height == 720");

  size_t fb_bytes = static_cast<size_t>(pw) * static_cast<size_t>(ph) * 4U;
  uint8_t *fb = static_cast<uint8_t *>(std::malloc(fb_bytes));
  CHECK(fb != nullptr, "allocated resized 2x fb");
  CHECK_EQ_I32(prism_windows_host_read_pixels(host, fb, fb_bytes), PRISM_OK, "read resized 2x pixels");

  uint8_t px[4];
  sample_pixel(fb, pw, ph, 48, 128, px);
  CHECK(color_near(px, 37, 99, 235, 3), "resized 2x Increment button rendered at scaled physical coords");
  int32_t dark_2x = count_dark_pixels(fb, pw, ph, 32, 32, 360, 88);
  CHECK(dark_2x >= 100, "resized 2x label glyphs non-empty");
  std::free(fb);

  /* Fractional 1.5x DPI resize + hover check */
  prism_host_event_t ev_15x = prism_event_resize(400.0, 300.0, 1.5);
  CHECK_EQ_I32(prism_windows_host_dispatch_event(host, &ev_15x), PRISM_OK, "resize 400x300@1.5x ok");
  prism_windows_host_get_physical_size(host, &pw, &ph);
  CHECK_EQ_I32(pw, 600, "resized 1.5x physical width == 600");
  CHECK_EQ_I32(ph, 450, "resized 1.5x physical height == 450");
  CHECK_EQ_I32(prism_windows_host_send_win32_mouse_move(host, 96.0, 76.0, 0), PRISM_OK, "1.5x Win32 hover ok");

  prism_windows_host_stats_t st_15x = prism_windows_host_get_stats(host);
  CHECK_EQ_I32(st_15x.current_cursor_kind, PRISM_CURSOR_POINTING_HAND, "1.5x hover set PointingHand");

  fb_bytes = static_cast<size_t>(pw) * static_cast<size_t>(ph) * 4U;
  fb = static_cast<uint8_t *>(std::malloc(fb_bytes));
  CHECK(fb != nullptr, "allocated 1.5x fb");
  CHECK_EQ_I32(prism_windows_host_read_pixels(host, fb, fb_bytes), PRISM_OK, "read 1.5x pixels");
  sample_pixel(fb, pw, ph, 36, 96, px);
  CHECK(color_near(px, 59, 130, 246, 3), "1.5x hover button rendered with hover color #3B82F6");
  std::free(fb);

  prism_session_diagnostics_t final_diag;
  prism_windows_host_stats_t final_stats;
  size_t leaked = prism_windows_host_destroy(host, &final_diag, &final_stats);

  CHECK_EQ_I32(static_cast<int32_t>(leaked), 0, "resize host leaked 0 entries");
  CHECK_EQ_I32(final_diag.is_strictly_clean, 1, "resize host strictly clean");
  CHECK_EQ_I32(final_stats.dw_live_count, 0, "resize host DirectWrite live == 0");
  CHECK_EQ_I32(final_stats.dw_nonzero_final_release_count, 0, "resize host final Release == 0");

  std::printf(
      "  [ok] resize_and_dpi_scale_change (1000x720@2x -> 600x450@1.5x, label_px_2x=%d, dw_live=%d)\n",
      dark_2x,
      final_stats.dw_live_count);
}

/* ---- Test 7: DirectWrite uprightness ('TTTT' vs 'LLLL'), empty/multiline, zero-remeasure recolor ---- */

static void test_directwrite_upright_multiline_and_recolor(void) {
  g_tests_run += 1;

  HRESULT com_hr = CoInitializeEx(nullptr, COINIT_APARTMENTTHREADED);
  int should_uninit = (com_hr == S_OK || com_hr == S_FALSE) ? 1 : 0;

  prism_text_pool_t pool;
  prism_windows_text_engine_t engine;
  CHECK_EQ_I32(
      prism_text_pool_init(&pool, 1, prism_windows_text_destroy_callback, &engine),
      PRISM_OK,
      "directwrite unit pool init");
  CHECK_EQ_I32(prism_windows_text_engine_init(&engine, &pool), PRISM_OK, "directwrite engine init");

  const uint16_t t_chars[4] = {'T', 'T', 'T', 'T'};
  const uint16_t l_chars[4] = {'L', 'L', 'L', 'L'};
  prism_text_measure_params_t params;
  std::memset(&params, 0, sizeof(params));
  params.font_weight = 700;
  params.font_style_tag = PRISM_FONT_STYLE_NORMAL;
  params.wrap_mode_tag = PRISM_TEXT_WRAP_NO_WRAP;
  params.line_height_kind = PRISM_LINE_HEIGHT_NORMAL;
  params.avail_width_kind = PRISM_AVAIL_MAX_CONTENT;
  params.avail_height_kind = PRISM_AVAIL_MAX_CONTENT;
  params.font_size = 32.0;

  prism_text_measure_result_t res_t, res_l, res_empty, res_ml;
  CHECK_EQ_I32(
      prism_windows_text_measure(&engine, t_chars, 4, nullptr, 0, &params, &res_t),
      PRISM_OK,
      "measure TTTT");
  CHECK_EQ_I32(
      prism_windows_text_measure(&engine, l_chars, 4, nullptr, 0, &params, &res_l),
      PRISM_OK,
      "measure LLLL");
  CHECK_EQ_I32(
      prism_windows_text_measure(&engine, nullptr, 0, nullptr, 0, &params, &res_empty),
      PRISM_OK,
      "measure empty string");
  CHECK(res_empty.width == 0.0 && res_empty.height > 0.0, "empty string has 0 width and positive line height");

  /* Multiline wrap with max_lines = 2 */
  const char *ml_ascii = "alpha beta gamma delta epsilon zeta eta theta";
  uint16_t ml_utf16[64];
  int32_t ml_len = static_cast<int32_t>(std::strlen(ml_ascii));
  for (int32_t i = 0; i < ml_len; i++) {
    ml_utf16[i] = static_cast<uint16_t>(ml_ascii[i]);
  }
  prism_text_measure_params_t ml_params = params;
  ml_params.font_size = 16.0;
  ml_params.wrap_mode_tag = PRISM_TEXT_WRAP_WRAP;
  ml_params.avail_width_kind = PRISM_AVAIL_DEFINITE;
  ml_params.avail_width_value = 90.0;
  ml_params.max_lines = 2;
  CHECK_EQ_I32(
      prism_windows_text_measure(&engine, ml_utf16, ml_len, nullptr, 0, &ml_params, &res_ml),
      PRISM_OK,
      "measure multiline max_lines=2");
  CHECK_EQ_I32(res_ml.line_count, 2, "max_lines=2 clamped line_count to 2");

  /* Render TTTT and LLLL to offscreen WIC bitmaps via Direct2D and verify upright ink distribution */
  ID2D1Factory1 *d2d_factory = nullptr;
  IWICImagingFactory *wic_factory = nullptr;
  D2D1_FACTORY_OPTIONS fopts = {};
  CHECK(SUCCEEDED(D2D1CreateFactory(
            D2D1_FACTORY_TYPE_SINGLE_THREADED,
            __uuidof(ID2D1Factory1),
            &fopts,
            reinterpret_cast<void **>(&d2d_factory))),
        "D2D1CreateFactory for uprightness test");
  CHECK(SUCCEEDED(CoCreateInstance(
            CLSID_WICImagingFactory,
            nullptr,
            CLSCTX_INPROC_SERVER,
            __uuidof(IWICImagingFactory),
            reinterpret_cast<void **>(&wic_factory))),
        "WIC factory for uprightness test");

  const int32_t w = 200;
  const int32_t h = 80;
  uint8_t *buf_t = static_cast<uint8_t *>(std::malloc(static_cast<size_t>(w) * static_cast<size_t>(h) * 4U));
  uint8_t *buf_l = static_cast<uint8_t *>(std::malloc(static_cast<size_t>(w) * static_cast<size_t>(h) * 4U));
  uint8_t *buf_recolor = static_cast<uint8_t *>(std::malloc(static_cast<size_t>(w) * static_cast<size_t>(h) * 4U));
  CHECK(buf_t != nullptr && buf_l != nullptr && buf_recolor != nullptr, "allocated uprightness buffers");

  auto render_single = [&](int32_t shaped_id,
                           const prism_text_measure_result_t &mr,
                           double r,
                           double g,
                           double b,
                           int32_t decoration,
                           uint8_t *out_rgba) -> int32_t {
    IWICBitmap *bmp = nullptr;
    ID2D1RenderTarget *rt = nullptr;
    if (FAILED(wic_factory->CreateBitmap(
            static_cast<UINT>(w),
            static_cast<UINT>(h),
            GUID_WICPixelFormat32bppPBGRA,
            WICBitmapCacheOnLoad,
            &bmp))) {
      return PRISM_ERR_OUT_OF_MEMORY;
    }
    D2D1_RENDER_TARGET_PROPERTIES rtp = D2D1::RenderTargetProperties(
        D2D1_RENDER_TARGET_TYPE_SOFTWARE,
        D2D1::PixelFormat(DXGI_FORMAT_B8G8R8A8_UNORM, D2D1_ALPHA_MODE_PREMULTIPLIED),
        96.0f,
        96.0f);
    if (FAILED(d2d_factory->CreateWicBitmapRenderTarget(bmp, rtp, &rt))) {
      bmp->Release();
      return PRISM_ERR_OUT_OF_MEMORY;
    }
    rt->SetTextAntialiasMode(D2D1_TEXT_ANTIALIAS_MODE_GRAYSCALE);
    rt->BeginDraw();
    rt->Clear(D2D1::ColorF(1.0f, 1.0f, 1.0f, 1.0f));
    prism_locus_op_t op;
    std::memset(&op, 0, sizeof(op));
    op.opcode = PRISM_LOCUS_OP_DRAW_TEXT_RUN;
    op.shaped_text_id = shaped_id;
    op.rect.x = 10.0;
    op.rect.y = 10.0;
    op.rect.width = mr.width;
    op.rect.height = mr.height;
    op.has_baseline = 1;
    op.baseline = mr.first_baseline;
    op.color.r = r;
    op.color.g = g;
    op.color.b = b;
    op.color.a = 1.0;
    op.text_decoration = decoration;
    op.decoration_thickness = 2.0;
    int32_t drc = prism_windows_text_draw(&engine, rt, &op);
    HRESULT ehr = rt->EndDraw();
    rt->Release();
    if (drc != PRISM_OK || FAILED(ehr)) {
      bmp->Release();
      return PRISM_ERR_INVALID_VALUE;
    }
    WICRect lr = {0, 0, w, h};
    IWICBitmapLock *lock = nullptr;
    if (FAILED(bmp->Lock(&lr, WICBitmapLockRead, &lock))) {
      bmp->Release();
      return PRISM_ERR_INVALID_VALUE;
    }
    UINT stride = 0, bsz = 0;
    BYTE *data = nullptr;
    (void)lock->GetStride(&stride);
    (void)lock->GetDataPointer(&bsz, &data);
    for (int32_t y = 0; y < h; y++) {
      const uint8_t *sr = data + static_cast<size_t>(y) * static_cast<size_t>(stride);
      uint8_t *dr = out_rgba + static_cast<size_t>(y) * static_cast<size_t>(w) * 4U;
      for (int32_t x = 0; x < w; x++) {
        dr[x * 4 + 0] = sr[x * 4 + 2];
        dr[x * 4 + 1] = sr[x * 4 + 1];
        dr[x * 4 + 2] = sr[x * 4 + 0];
        dr[x * 4 + 3] = sr[x * 4 + 3];
      }
    }
    lock->Release();
    bmp->Release();
    return PRISM_OK;
  };

  int32_t measures_before_draw = engine.stats.measure_calls;
  CHECK_EQ_I32(render_single(res_t.shaped_text_id, res_t, 0.0, 0.0, 0.0, 0, buf_t), PRISM_OK, "draw TTTT");
  CHECK_EQ_I32(render_single(res_l.shaped_text_id, res_l, 0.0, 0.0, 0.0, 0, buf_l), PRISM_OK, "draw LLLL");
  /* Dynamic recolor + underline on the exact same ShapedTextId with ZERO remeasurements */
  CHECK_EQ_I32(render_single(res_t.shaped_text_id, res_t, 0.9, 0.1, 0.1, 1, buf_recolor), PRISM_OK, "recolor TTTT");
  CHECK_EQ_I32(engine.stats.measure_calls, measures_before_draw, "recolor same ShapedTextId caused 0 remeasures");

  int32_t red_px = 0;
  for (int32_t y = 0; y < h; y++) {
    for (int32_t x = 0; x < w; x++) {
      uint8_t px[4];
      sample_pixel(buf_recolor, w, h, x, y, px);
      if (px[0] > 180 && px[1] < 100 && px[2] < 100) {
        red_px += 1;
      }
    }
  }
  CHECK(red_px >= 60, "recolored + underlined TTTT rendered red glyph & underline pixels");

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

  std::free(buf_t);
  std::free(buf_l);
  std::free(buf_recolor);
  wic_factory->Release();
  d2d_factory->Release();

  CHECK_EQ_I32(prism_text_pool_release_layout(&pool, res_t.shaped_text_id), PRISM_OK, "release TTTT");
  CHECK_EQ_I32(prism_text_pool_release_layout(&pool, res_l.shaped_text_id), PRISM_OK, "release LLLL");
  CHECK_EQ_I32(prism_text_pool_release_layout(&pool, res_empty.shaped_text_id), PRISM_OK, "release empty");
  CHECK_EQ_I32(prism_text_pool_release_layout(&pool, res_ml.shaped_text_id), PRISM_OK, "release multiline");
  CHECK_EQ_I32(engine.stats.dw_live_count, 0, "DirectWrite unit test live == 0");
  CHECK_EQ_I32(engine.stats.dw_nonzero_final_release_count, 0, "DirectWrite unit test final Release == 0");
  CHECK_EQ_I32(static_cast<int32_t>(prism_text_pool_deinit(&pool)), 0, "pool leaked == 0");
  prism_windows_text_engine_deinit(&engine);

  if (should_uninit) {
    CoUninitialize();
  }

  std::printf(
      "  [ok] directwrite_upright_multiline_recolor (TTTT top=%d>bot=%d, LLLL bot=%d>top=%d, red_px=%d, dw_live=%d)\n",
      t_top, t_bot, l_bot, l_top, red_px, engine.stats.dw_live_count);
}

/* ---- Test 8: Close event teardown + invalid config boundary checks ---- */

static void test_close_event_and_invalid_create_boundaries(void) {
  g_tests_run += 1;

  prism_windows_host_config_t bad = prism_windows_host_default_config(99);
  CHECK(prism_windows_host_create(&bad) == nullptr, "invalid app_kind=99 rejected");
  bad = prism_windows_host_default_config(PRISM_APP_KIND_COUNTER);
  bad.logical_width = 0.0;
  CHECK(prism_windows_host_create(&bad) == nullptr, "invalid width=0 rejected");
  CHECK_EQ_I32(prism_bridge_active_session_count(), 0, "0 sessions leaked after rejected creates");

  prism_windows_host_config_t cfg = prism_windows_host_default_config(PRISM_APP_KIND_COUNTER);
  prism_windows_host_t *host = prism_windows_host_create(&cfg);
  CHECK(host != nullptr, "close-event host created");
  CHECK_EQ_I32(prism_windows_host_render_frame(host), PRISM_OK, "close-event frame 0 ok");

  prism_windows_host_stats_t st = prism_windows_host_get_stats(host);
  CHECK(st.dw_live_count >= 3, "live DirectWrite objects before Close event");

  prism_host_event_t ev_close = prism_event_close();
  CHECK_EQ_I32(prism_windows_host_dispatch_event(host, &ev_close), PRISM_OK, "HostEvent::Close ok");

  /* DirectWrite live count must ALREADY be 0 immediately upon Close event (no next frame!) */
  st = prism_windows_host_get_stats(host);
  CHECK_EQ_I32(st.dw_live_count, 0, "Close event immediately IUnknown::Released all DirectWrite objects to 0");
  CHECK_EQ_I32(st.pool_active_count, 0, "Close event emptied shared text pool to 0");
  CHECK_EQ_I32(st.dw_nonzero_final_release_count, 0, "Close event final Release == 0");

  /* Post-Close dispatch must fail with PRISM_ERR_SESSION_DISPOSED without mutating backing */
  prism_host_event_t ev_resize = prism_event_resize(640.0, 480.0, 2.0);
  CHECK_EQ_I32(
      prism_windows_host_dispatch_event(host, &ev_resize),
      PRISM_ERR_SESSION_DISPOSED,
      "post-Close Resize rejected with PRISM_ERR_SESSION_DISPOSED");
  int32_t pw = 0, ph = 0;
  prism_windows_host_get_physical_size(host, &pw, &ph);
  CHECK_EQ_I32(pw, 400, "post-Close Resize did not mutate backing width");
  CHECK_EQ_I32(ph, 300, "post-Close Resize did not mutate backing height");

  prism_session_diagnostics_t final_diag;
  prism_windows_host_stats_t final_stats;
  size_t leaked = prism_windows_host_destroy(host, &final_diag, &final_stats);
  CHECK_EQ_I32(static_cast<int32_t>(leaked), 0, "post-Close destroy leaked 0 entries");
  CHECK_EQ_I32(final_diag.is_strictly_clean, 1, "post-Close diagnostics strictly clean");
  CHECK_EQ_I32(final_stats.dw_live_count, 0, "post-Close DirectWrite live == 0");
  CHECK_EQ_I32(final_stats.dw_nonzero_final_release_count, 0, "post-Close final Release == 0");
  CHECK_EQ_I32(prism_bridge_active_session_count(), 0, "active sessions == 0");

  std::printf("  [ok] close_event_and_invalid_create_boundaries (dw_live_after_close=0, clean=1)\n");
}

int main(void) {
  std::printf("==> Running Windows headless/offscreen native host pixel & lifecycle tests...\n");
  test_counter_app_full_pixel_sequence(PRISM_WINDOWS_BACKEND_AUTO, "AUTO");
  test_counter_app_full_pixel_sequence(PRISM_WINDOWS_BACKEND_D3D11_WARP, "D3D11-WARP");
  test_toggle_banner_root_hidpi_2x_direct_destroy();
  test_utf16_embedded_nul_and_emoji_directwrite_pixels();
  test_overlapping_damage_rects_no_double_blend_and_no_clear_wipe();
  test_resize_and_dpi_scale_change();
  test_directwrite_upright_multiline_and_recolor();
  test_close_event_and_invalid_create_boundaries();

  prism_bridge_rc_stats_t rc = prism_bridge_get_rc_stats();
  if (rc.moonbit_init_calls != 1) {
    std::fprintf(stderr, "FAIL: expected moonbit_init_calls == 1, got %lld\n",
                 static_cast<long long>(rc.moonbit_init_calls));
    g_failures += 1;
  }
  if (rc.live_bytes_count != 0 || rc.bytes_alloc_count != rc.bytes_decref_count) {
    std::fprintf(stderr, "FAIL: unbalanced moonbit bytes rc alloc=%lld decref=%lld live=%lld\n",
                 static_cast<long long>(rc.bytes_alloc_count),
                 static_cast<long long>(rc.bytes_decref_count),
                 static_cast<long long>(rc.live_bytes_count));
    g_failures += 1;
  }
  if (prism_bridge_active_session_count() != 0) {
    std::fprintf(stderr, "FAIL: leaked active sessions = %d\n", prism_bridge_active_session_count());
    g_failures += 1;
  }

  if (g_failures != 0) {
    std::fprintf(stderr, "WINDOWS_HOST_FAIL failures=%d tests=%d\n", g_failures, g_tests_run);
    return 1;
  }
  std::printf(
      "WINDOWS_HOST_PASS tests=%d moonbit_init=%lld bytes_rc=%lld/%lld active_sessions=%d\n",
      g_tests_run,
      static_cast<long long>(rc.moonbit_init_calls),
      static_cast<long long>(rc.bytes_alloc_count),
      static_cast<long long>(rc.bytes_decref_count),
      prism_bridge_active_session_count());
  return 0;
}
