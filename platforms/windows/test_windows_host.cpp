#include <cmath>
#include <cstdint>
#include <cstdio>
#include <cstdlib>
#include <cstring>
#include <cwchar>
#include <limits>
#include <string>
#include <vector>

#include "prism_spine_bridge.h"
#include "prism_windows_a11y.h"
#include "prism_windows_dnd.h"
#include "prism_windows_host.h"
#include "prism_windows_menu.h"
#include "prism_windows_text.h"
#include "prism_wire.h"

#include <d2d1_1.h>
#include <d2d1_1helper.h>
#include <objbase.h>
#include <psapi.h>
#include <shlobj.h>
#include <wincodec.h>

static int win_sample_process_memory_bytes(
    uint64_t *out_private_bytes,
    uint64_t *out_working_set_bytes) {
  PROCESS_MEMORY_COUNTERS_EX pmc;
  std::memset(&pmc, 0, sizeof(pmc));
  pmc.cb = static_cast<DWORD>(sizeof(pmc));
  if (!GetProcessMemoryInfo(
          GetCurrentProcess(),
          reinterpret_cast<PROCESS_MEMORY_COUNTERS *>(&pmc),
          pmc.cb)) {
    if (out_private_bytes != nullptr) *out_private_bytes = 0ULL;
    if (out_working_set_bytes != nullptr) *out_working_set_bytes = 0ULL;
    return 0;
  }
  if (out_private_bytes != nullptr) {
    *out_private_bytes = static_cast<uint64_t>(pmc.PrivateUsage);
  }
  if (out_working_set_bytes != nullptr) {
    *out_working_set_bytes = static_cast<uint64_t>(pmc.WorkingSetSize);
  }
  return 1;
}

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

static int u16_equals_ascii(const uint16_t *u16, int32_t len, const char *ascii) {
  if (ascii == nullptr) return 0;
  size_t alen = std::strlen(ascii);
  if (len != static_cast<int32_t>(alen)) return 0;
  for (int32_t i = 0; i < len; i++) {
    if (u16[i] != static_cast<uint16_t>(static_cast<unsigned char>(ascii[i]))) {
      return 0;
    }
  }
  return 1;
}

static int u16_equals_units(
    const uint16_t *a,
    int32_t alen,
    const uint16_t *b,
    int32_t blen) {
  if (alen != blen) return 0;
  for (int32_t i = 0; i < alen; i++) {
    if (a[i] != b[i]) return 0;
  }
  return 1;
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

  /* Post-Close dispatch must fail with PRISM_ERR_STALE_WINDOW without mutating backing */
  prism_host_event_t ev_resize = prism_event_resize(640.0, 480.0, 2.0);
  CHECK_EQ_I32(
      prism_windows_host_dispatch_event(host, &ev_resize),
      PRISM_ERR_STALE_WINDOW,
      "post-Close Resize rejected with PRISM_ERR_STALE_WINDOW");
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
  CHECK_EQ_I32(prism_bridge_window_active_count(), 0, "active windows == 0");
  CHECK_EQ_I32(prism_bridge_runtime_is_clean(), 1, "shared DesktopRuntime clean == 1");

  std::printf("  [ok] close_event_and_invalid_create_boundaries (dw_live_after_close=0, clean=1)\n");
}

/* ---- Q-02 Helpers: 50.5px box zero-seam & live-resize border checks ---- */

static void check_50_5px_boxes_zero_seam(
    const uint8_t *fb,
    int32_t pw,
    int32_t ph,
    double scale,
    int32_t *out_red_px,
    int32_t *out_blue_px,
    int32_t *out_seam_px) {
  int32_t px_left = static_cast<int32_t>(std::llround(16.0 * scale));
  int32_t px_right = static_cast<int32_t>(std::llround(117.0 * scale));
  int32_t py_top = static_cast<int32_t>(std::llround(16.0 * scale));
  int32_t py_bot = static_cast<int32_t>(std::llround(56.0 * scale));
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
  if (out_red_px != nullptr) *out_red_px = red_px;
  if (out_blue_px != nullptr) *out_blue_px = blue_px;
  if (out_seam_px != nullptr) *out_seam_px = seam_px;
}

static int32_t count_black_or_uninit_border_pixels(
    const uint8_t *fb,
    int32_t pw,
    int32_t ph,
    int32_t prev_pw,
    int32_t prev_ph) {
  int32_t bad = 0;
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

/* ---- Test 9: Concurrent dual Win32 HWND (1.0x & 2.0x) isolation, close cleanup & ABA stale handles ---- */

static void test_multiwindow_concurrent_hwnd_isolation_and_aba_stale_handles(void) {
  g_tests_run += 1;
  prism_bridge_window_router_reset_stats();

  prism_windows_host_config_t cfg1 = prism_windows_host_default_config(PRISM_APP_KIND_COUNTER);
  cfg1.logical_width = 400.0;
  cfg1.logical_height = 300.0;
  cfg1.scale_factor = 1.0;
  cfg1.requested_backend = PRISM_WINDOWS_BACKEND_AUTO;

  prism_windows_host_config_t cfg2 = prism_windows_host_default_config(PRISM_APP_KIND_DPI_SEAM_TEST);
  cfg2.logical_width = 420.0;
  cfg2.logical_height = 280.0;
  cfg2.scale_factor = 2.0;
  cfg2.requested_backend = PRISM_WINDOWS_BACKEND_AUTO;

  prism_windows_host_t *w1 = prism_windows_host_create(&cfg1);
  prism_windows_host_t *w2 = prism_windows_host_create(&cfg2);
  CHECK(w1 != nullptr && w2 != nullptr, "concurrent w1 (1.0x) and w2 (2.0x) HWNDs created");

  uint64_t h1 = prism_windows_host_get_window_handle(w1);
  uint64_t h2 = prism_windows_host_get_window_handle(w2);
  CHECK(prism_window_handle_is_valid(h1) && prism_window_handle_is_valid(h2) && h1 != h2,
        "distinct valid generational handles");
  int32_t w1_id = prism_window_handle_id(h1);
  int32_t w1_gen = prism_window_handle_generation(h1);
  CHECK_EQ_I32(prism_bridge_window_active_count(), 2, "2 active concurrent windows");
  CHECK_EQ_I32(prism_bridge_runtime_is_clean(), 0, "runtime not clean while 2 windows open");

  int32_t pw1 = 0, ph1 = 0, pw2 = 0, ph2 = 0;
  prism_windows_host_get_physical_size(w1, &pw1, &ph1);
  prism_windows_host_get_physical_size(w2, &pw2, &ph2);
  CHECK_EQ_I32(pw1, 400, "w1 physical width == 400");
  CHECK_EQ_I32(ph1, 300, "w1 physical height == 300");
  CHECK_EQ_I32(pw2, 840, "w2 physical width == 840");
  CHECK_EQ_I32(ph2, 560, "w2 physical height == 560");

  CHECK_EQ_I32(prism_windows_host_render_frame(w1), PRISM_OK, "w1 initial render ok");
  CHECK_EQ_I32(prism_windows_host_render_frame(w2), PRISM_OK, "w2 initial render ok");

  CHECK(prism_windows_host_find_drawn_text_id_ascii(w1, "Count: 0") > 0, "w1 drew Count: 0");
  CHECK(prism_windows_host_find_drawn_text_id_ascii(w2, "Scale: 2 Clicks: 0") > 0,
        "w2 drew Scale: 2 Clicks: 0");

  size_t bytes1 = static_cast<size_t>(pw1) * static_cast<size_t>(ph1) * 4U;
  size_t bytes2 = static_cast<size_t>(pw2) * static_cast<size_t>(ph2) * 4U;
  uint8_t *fb1_a = static_cast<uint8_t *>(std::malloc(bytes1));
  uint8_t *fb1_b = static_cast<uint8_t *>(std::malloc(bytes1));
  uint8_t *fb2_a = static_cast<uint8_t *>(std::malloc(bytes2));
  uint8_t *fb2_b = static_cast<uint8_t *>(std::malloc(bytes2));
  CHECK(fb1_a != nullptr && fb1_b != nullptr && fb2_a != nullptr && fb2_b != nullptr, "alloc dual fb");

  CHECK_EQ_I32(prism_windows_host_read_pixels(w1, fb1_a, bytes1), PRISM_OK, "read w1 initial");
  CHECK_EQ_I32(prism_windows_host_read_pixels(w2, fb2_a, bytes2), PRISM_OK, "read w2 initial");

  /* Interact with w1 (hover + click Increment via Win32) -> w2 gets ZERO callbacks & ZERO pixel changes */
  prism_windows_host_stats_t st2_before = prism_windows_host_get_stats(w2);
  CHECK_EQ_I32(prism_windows_host_send_win32_mouse_move(w1, 96.0, 76.0, 0), PRISM_OK, "w1 hover");
  CHECK_EQ_I32(
      prism_windows_host_send_win32_mouse_down(w1, 96.0, 76.0, PRISM_MOUSE_BUTTON_LEFT, 1, 0),
      PRISM_OK,
      "w1 down");
  CHECK_EQ_I32(
      prism_windows_host_send_win32_mouse_up(w1, 96.0, 76.0, PRISM_MOUSE_BUTTON_LEFT, 1, 0),
      PRISM_OK,
      "w1 up");
  CHECK(prism_windows_host_find_drawn_text_id_ascii(w1, "Count: 1") > 0, "w1 updated to Count: 1");

  prism_windows_host_stats_t st2_after = prism_windows_host_get_stats(w2);
  CHECK_EQ_I32(st2_after.commit_calls, st2_before.commit_calls, "w2 received 0 commits from w1 click");
  CHECK_EQ_I32(prism_windows_host_read_pixels(w2, fb2_b, bytes2), PRISM_OK, "read w2 post-w1-click");
  CHECK(std::memcmp(fb2_a, fb2_b, bytes2) == 0, "w2 framebuffer byte-for-byte untouched by w1 click");

  CHECK_EQ_I32(prism_windows_host_read_pixels(w1, fb1_a, bytes1), PRISM_OK, "snapshot w1 post-click");

  /* Interact with w2 (click Bump at 96, 128) -> w1 gets ZERO callbacks & ZERO pixel changes */
  prism_windows_host_stats_t st1_before = prism_windows_host_get_stats(w1);
  CHECK_EQ_I32(
      prism_windows_host_send_win32_mouse_down(w2, 96.0, 128.0, PRISM_MOUSE_BUTTON_LEFT, 1, 0),
      PRISM_OK,
      "w2 down");
  CHECK_EQ_I32(
      prism_windows_host_send_win32_mouse_up(w2, 96.0, 128.0, PRISM_MOUSE_BUTTON_LEFT, 1, 0),
      PRISM_OK,
      "w2 up");
  CHECK(prism_windows_host_find_drawn_text_id_ascii(w2, "Scale: 2 Clicks: 1") > 0,
        "w2 updated to Clicks: 1");

  prism_windows_host_stats_t st1_after = prism_windows_host_get_stats(w1);
  CHECK_EQ_I32(st1_after.commit_calls, st1_before.commit_calls, "w1 received 0 commits from w2 click");
  CHECK_EQ_I32(prism_windows_host_read_pixels(w1, fb1_b, bytes1), PRISM_OK, "read w1 post-w2-click");
  CHECK(std::memcmp(fb1_a, fb1_b, bytes1) == 0, "w1 framebuffer byte-for-byte untouched by w2 click");

  /* Live-resize & WM_DPICHANGED hot-switch w2 (2.0x -> 1.25x) while w1 (1.0x) is open -> w1 strictly isolated */
  CHECK_EQ_I32(prism_windows_host_live_resize_to(w2, 460.0, 300.0), PRISM_OK, "w2 live resize");
  CHECK_EQ_I32(prism_windows_host_trigger_dpi_changed(w2, 1.25), PRISM_OK, "w2 WM_DPICHANGED -> 1.25x");
  int32_t w2_new_pw = 0, w2_new_ph = 0;
  prism_windows_host_get_physical_size(w2, &w2_new_pw, &w2_new_ph);
  CHECK_EQ_I32(w2_new_pw, 575, "w2 resized 1.25x pw == 575");
  CHECK_EQ_I32(w2_new_ph, 375, "w2 resized 1.25x ph == 375");
  CHECK_EQ_I32(prism_windows_host_get_stats(w1).commit_calls, st1_before.commit_calls,
               "w1 received 0 commits from w2 live resize & WM_DPICHANGED");
  CHECK(std::fabs(prism_windows_host_get_scale_factor(w1) - 1.0) < 1e-6, "w1 scale stayed 1.0x");
  CHECK_EQ_I32(prism_windows_host_read_pixels(w1, fb1_b, bytes1), PRISM_OK, "read w1 post-w2-dpi");
  CHECK(std::memcmp(fb1_a, fb1_b, bytes1) == 0, "w1 framebuffer byte-for-byte untouched by w2 DPI switch");

  /* Close & destroy w1 while w2 stays alive (N-01 window clean vs shared runtime clean) */
  prism_session_diagnostics_t d1;
  prism_windows_host_stats_t final_st1;
  std::memset(&d1, 0, sizeof(d1));
  std::memset(&final_st1, 0, sizeof(final_st1));
  size_t leaked1 = prism_windows_host_destroy(w1, &d1, &final_st1);
  CHECK_EQ_I32(static_cast<int32_t>(leaked1), 0, "w1 leaked 0 pool entries");
  CHECK_EQ_I32(d1.disposed, 1, "w1 disposed == 1");
  CHECK_EQ_I32(d1.is_window_strictly_clean, 1, "w1 window strictly clean == 1 (N-01)");
  CHECK_EQ_I32(d1.tracked_text_nodes, 0, "w1 tracked_text_nodes == 0");
  CHECK_EQ_I32(d1.delta_clean, 0, "shared delta still alive for w2");
  CHECK_EQ_I32(final_st1.dw_live_count, 0, "w1 DirectWrite objects immediately Released to 0");
  CHECK_EQ_I32(final_st1.dw_nonzero_final_release_count, 0, "w1 all IUnknown::Release returned 0");
  CHECK_EQ_I32(final_st1.wrong_handle_callbacks, 0, "w1 0 wrong-handle callbacks");
  CHECK_EQ_I32(prism_bridge_window_active_count(), 1, "1 active window remains");
  CHECK_EQ_I32(prism_bridge_runtime_is_clean(), 0, "runtime not clean while w2 alive");

  /* Open w3 -> reuses w1's slot ID with incremented generation (ABA protection) */
  prism_windows_host_config_t cfg3 = prism_windows_host_default_config(PRISM_APP_KIND_TOGGLE_BANNER);
  cfg3.logical_width = 380.0;
  cfg3.logical_height = 260.0;
  cfg3.scale_factor = 1.5;
  cfg3.requested_backend = PRISM_WINDOWS_BACKEND_D3D11_WARP;
  prism_windows_host_t *w3 = prism_windows_host_create(&cfg3);
  CHECK(w3 != nullptr, "w3 created reusing slot");
  uint64_t h3 = prism_windows_host_get_window_handle(w3);
  CHECK_EQ_I32(prism_window_handle_id(h3), w1_id, "w3 reused w1 slot id");
  CHECK_EQ_I32(prism_window_handle_generation(h3), w1_gen + 1, "w3 bumped generation == w1_gen + 1");
  CHECK(h3 != h1, "w3 handle != stale w1 handle");
  CHECK_EQ_I32(prism_windows_host_render_frame(w3), PRISM_OK, "w3 initial render ok");
  CHECK(prism_windows_host_find_drawn_text_id_ascii(w3, "Status: Standby") > 0, "w3 drew Standby");

  /* Inject late events/operations to STALE handle h1 -> ALL safely rejected with PRISM_ERR_STALE_WINDOW */
  int32_t w2_commits_pre_stale = prism_windows_host_get_stats(w2).commit_calls;
  int32_t w3_commits_pre_stale = prism_windows_host_get_stats(w3).commit_calls;
  prism_host_event_t ev_move = prism_event_pointer_move(0, 80.0, 80.0, 0);
  CHECK_EQ_I32(prism_bridge_window_render_frame(h1), PRISM_ERR_STALE_WINDOW, "stale render rejected");
  CHECK_EQ_I32(prism_bridge_window_dispatch_event(h1, &ev_move), PRISM_ERR_STALE_WINDOW, "stale dispatch rejected");
  CHECK_EQ_I32(prism_bridge_window_ack_frame(h1, 0), PRISM_ERR_STALE_WINDOW, "stale ack rejected");
  CHECK_EQ_I32(prism_bridge_window_reject_frame(h1, 0), PRISM_ERR_STALE_WINDOW, "stale reject rejected");
  CHECK_EQ_I32(prism_bridge_window_surface_lost(h1), PRISM_ERR_STALE_WINDOW, "stale surface_lost rejected");
  CHECK_EQ_I32(prism_bridge_window_destroy(h1), PRISM_ERR_STALE_WINDOW, "stale destroy rejected");
  CHECK_EQ_I32(prism_windows_host_get_stats(w2).commit_calls, w2_commits_pre_stale, "w2 untouched by stale h1");
  CHECK_EQ_I32(prism_windows_host_get_stats(w3).commit_calls, w3_commits_pre_stale, "w3 untouched by stale h1");

  /* Destroy remaining windows -> shared DesktopRuntime strictly clean */
  prism_session_diagnostics_t d2, d3;
  prism_windows_host_stats_t final_st2, final_st3;
  size_t leaked2 = prism_windows_host_destroy(w2, &d2, &final_st2);
  size_t leaked3 = prism_windows_host_destroy(w3, &d3, &final_st3);

  std::free(fb1_a);
  std::free(fb1_b);
  std::free(fb2_a);
  std::free(fb2_b);

  CHECK_EQ_I32(static_cast<int32_t>(leaked2), 0, "w2 leaked 0");
  CHECK_EQ_I32(static_cast<int32_t>(leaked3), 0, "w3 leaked 0");
  CHECK_EQ_I32(d2.is_window_strictly_clean, 1, "w2 window strictly clean");
  CHECK_EQ_I32(d3.is_window_strictly_clean, 1, "w3 window strictly clean");
  CHECK_EQ_I32(d3.delta_clean, 1, "shared delta clean after last window closed");
  CHECK_EQ_I32(d3.is_strictly_clean, 1, "w3 full is_strictly_clean == 1");
  CHECK_EQ_I32(final_st2.dw_live_count, 0, "w2 dw_live == 0");
  CHECK_EQ_I32(final_st3.dw_live_count, 0, "w3 dw_live == 0");
  CHECK_EQ_I32(final_st2.dw_nonzero_final_release_count + final_st3.dw_nonzero_final_release_count, 0,
               "all IUnknown::Release returned 0");
  CHECK_EQ_I32(final_st2.wrong_handle_callbacks + final_st3.wrong_handle_callbacks, 0, "0 wrong handles");
  CHECK_EQ_I32(prism_bridge_window_active_count(), 0, "0 active windows");
  CHECK_EQ_I32(prism_bridge_runtime_is_clean(), 1, "shared DesktopRuntime clean == 1");

  std::printf(
      "  [ok] multiwindow_hwnd_isolation_aba (w1@1x + w2@2x + w3@1.5x gen=%d->%d, stale_rejects=6, clean=1)\n",
      w1_gen, w1_gen + 1);
}

/* ---- Test 10 & 11: Per-Monitor DPI v2 + WM_SIZING/WM_SIZE Live Resize + WM_DPICHANGED 1x->2x->1.25x + 50.5px seam ---- */

static void test_live_resize_dpi_hot_switch_50_5px_seam_and_micro_damage(
    prism_windows_backend_t requested_backend,
    const char *label) {
  g_tests_run += 1;

  prism_windows_host_config_t cfg = prism_windows_host_default_config(PRISM_APP_KIND_DPI_SEAM_TEST);
  cfg.logical_width = 400.0;
  cfg.logical_height = 300.0;
  cfg.scale_factor = 1.0;
  cfg.requested_backend = requested_backend;

  prism_windows_host_t *host = prism_windows_host_create(&cfg);
  CHECK(host != nullptr, "dpi_seam Windows host created");
  CHECK_EQ_I32(prism_windows_host_render_frame(host), PRISM_OK, "dpi_seam initial render ok");

  prism_windows_host_stats_t st = prism_windows_host_get_stats(host);
  CHECK_EQ_I32(st.dpi_awareness_v2_attempted, 1, "Per-Monitor DPI v2 attempted");
  CHECK_EQ_I32(st.dpi_awareness_v2_enabled, 1, "Per-Monitor DPI v2 enabled");

  /* Verify 1.0x initial 50.5px seam == 0 */
  int32_t pw = 0, ph = 0;
  prism_windows_host_get_physical_size(host, &pw, &ph);
  CHECK_EQ_I32(pw, 400, "1.0x pw == 400");
  CHECK_EQ_I32(ph, 300, "1.0x ph == 300");
  size_t fb_bytes = static_cast<size_t>(pw) * static_cast<size_t>(ph) * 4U;
  uint8_t *fb = static_cast<uint8_t *>(std::malloc(fb_bytes));
  CHECK(fb != nullptr, "alloc 1.0x fb");
  CHECK_EQ_I32(prism_windows_host_read_pixels(host, fb, fb_bytes), PRISM_OK, "read 1.0x pixels");
  int32_t red1 = 0, blue1 = 0, seam1 = -1;
  check_50_5px_boxes_zero_seam(fb, pw, ph, 1.0, &red1, &blue1, &seam1);
  CHECK(red1 > 0 && blue1 > 0, "1.0x both 50.5px boxes rendered");
  CHECK_EQ_I32(seam1, 0, "1.0x adjacent 50.5px boxes seam_pixels == 0");
  std::free(fb);

  /* Continuous modal Live Resize sequence via WM_ENTERSIZEMOVE / WM_SIZING / WM_SIZE / WM_EXITSIZEMOVE */
  const double resize_w[4] = {440.0, 510.0, 620.0, 480.0};
  const double resize_h[4] = {320.0, 370.0, 440.0, 340.0};
  int32_t prev_pw = pw;
  int32_t prev_ph = ph;

  CHECK_EQ_I32(prism_windows_host_begin_live_resize(host), PRISM_OK, "WM_ENTERSIZEMOVE ok");
  for (int i = 0; i < 4; i++) {
    CHECK_EQ_I32(
        prism_windows_host_live_resize_to(host, resize_w[i], resize_h[i]),
        PRISM_OK,
        "live_resize_to step ok");
    prism_windows_host_get_physical_size(host, &pw, &ph);
    CHECK_EQ_I32(pw, static_cast<int32_t>(std::ceil(resize_w[i] * 1.0)), "live resize physical width matches");
    CHECK_EQ_I32(ph, static_cast<int32_t>(std::ceil(resize_h[i] * 1.0)), "live resize physical height matches");

    fb_bytes = static_cast<size_t>(pw) * static_cast<size_t>(ph) * 4U;
    fb = static_cast<uint8_t *>(std::malloc(fb_bytes));
    CHECK(fb != nullptr, "alloc live resize fb");
    CHECK_EQ_I32(prism_windows_host_read_pixels(host, fb, fb_bytes), PRISM_OK, "read live resize fb");
    CHECK_EQ_I32(
        count_black_or_uninit_border_pixels(fb, pw, ph, prev_pw, prev_ph),
        0,
        "live resize step has ZERO black/uninitialized border pixels");
    int32_t rpx = 0, bpx = 0, spx = -1;
    check_50_5px_boxes_zero_seam(fb, pw, ph, 1.0, &rpx, &bpx, &spx);
    CHECK(rpx > 0 && bpx > 0 && spx == 0, "live resize step 50.5px seam_pixels == 0");
    std::free(fb);
    prev_pw = pw;
    prev_ph = ph;
  }
  CHECK_EQ_I32(prism_windows_host_end_live_resize(host), PRISM_OK, "WM_EXITSIZEMOVE ok");

  st = prism_windows_host_get_stats(host);
  CHECK_EQ_I32(st.wm_entersizemove_count, 1, "WM_ENTERSIZEMOVE handled once");
  CHECK_EQ_I32(st.wm_exitsizemove_count, 1, "WM_EXITSIZEMOVE handled once");
  CHECK(st.wm_sizing_count >= 4, "WM_SIZING handled for all live resize steps");
  CHECK(st.wm_size_count >= 4, "WM_SIZE handled for all live resize steps");

  /* DPI hot-switch 1.0x -> 2.0x via real WM_DPICHANGED */
  int32_t dw_measures_before_2x = st.dw_measure_calls;
  int32_t dpi_before_2x = st.wm_dpichanged_count;
  CHECK_EQ_I32(
      prism_windows_host_trigger_dpi_changed(host, 2.0),
      PRISM_OK,
      "WM_DPICHANGED 1.0x -> 2.0x ok");
  st = prism_windows_host_get_stats(host);
  prism_frame_stats_t fstats;
  CHECK_EQ_I32(prism_windows_host_get_frame_stats(host, &fstats), PRISM_OK, "2.0x frame stats");
  CHECK(st.wm_dpichanged_count >= dpi_before_2x + 1, "WM_DPICHANGED fired for 1.0x -> 2.0x");
  CHECK(fstats.text_measure_calls >= 2, "2.0x DPI switch invalidated & remeasured text nodes");
  CHECK(st.dw_measure_calls >= dw_measures_before_2x + 2, "2.0x DirectWrite measure_calls increased >= 2");
  CHECK(prism_windows_host_find_drawn_text_id_ascii(host, "Scale: 2 Clicks: 0") > 0,
        "2.0x drew Scale: 2 Clicks: 0");

  prism_windows_host_get_physical_size(host, &pw, &ph);
  CHECK_EQ_I32(pw, 960, "2.0x physical width == 960");
  CHECK_EQ_I32(ph, 680, "2.0x physical height == 680");
  fb_bytes = static_cast<size_t>(pw) * static_cast<size_t>(ph) * 4U;
  fb = static_cast<uint8_t *>(std::malloc(fb_bytes));
  CHECK(fb != nullptr, "alloc 2.0x fb");
  CHECK_EQ_I32(prism_windows_host_read_pixels(host, fb, fb_bytes), PRISM_OK, "read 2.0x pixels");
  int32_t red2 = 0, blue2 = 0, seam2 = -1;
  check_50_5px_boxes_zero_seam(fb, pw, ph, 2.0, &red2, &blue2, &seam2);
  CHECK(red2 > 0 && blue2 > 0, "2.0x both 50.5px boxes rendered");
  CHECK_EQ_I32(seam2, 0, "2.0x adjacent 50.5px boxes seam_pixels == 0");
  CHECK_EQ_I32(count_black_or_uninit_border_pixels(fb, pw, ph, 0, 0), 0, "2.0x zero black borders");
  std::free(fb);

  /* DPI hot-switch 2.0x -> 1.25x via real WM_DPICHANGED */
  int32_t dw_measures_before_125 = st.dw_measure_calls;
  int32_t dpi_before_125 = st.wm_dpichanged_count;
  CHECK_EQ_I32(
      prism_windows_host_trigger_dpi_changed(host, 1.25),
      PRISM_OK,
      "WM_DPICHANGED 2.0x -> 1.25x ok");
  st = prism_windows_host_get_stats(host);
  CHECK_EQ_I32(prism_windows_host_get_frame_stats(host, &fstats), PRISM_OK, "1.25x frame stats");
  CHECK(st.wm_dpichanged_count >= dpi_before_125 + 1, "WM_DPICHANGED fired for 2.0x -> 1.25x");
  CHECK(fstats.text_measure_calls >= 2, "1.25x DPI switch invalidated & remeasured text nodes");
  CHECK(st.dw_measure_calls >= dw_measures_before_125 + 2, "1.25x DirectWrite measure_calls increased >= 2");
  CHECK(prism_windows_host_find_drawn_text_id_ascii(host, "Scale: 1.25 Clicks: 0") > 0,
        "1.25x drew Scale: 1.25 Clicks: 0");

  prism_windows_host_get_physical_size(host, &pw, &ph);
  CHECK_EQ_I32(pw, 600, "1.25x physical width == 600 (480*1.25)");
  CHECK_EQ_I32(ph, 425, "1.25x physical height == 425 (340*1.25)");
  fb_bytes = static_cast<size_t>(pw) * static_cast<size_t>(ph) * 4U;
  uint8_t *fb_125_0 = static_cast<uint8_t *>(std::malloc(fb_bytes));
  uint8_t *fb_125_1 = static_cast<uint8_t *>(std::malloc(fb_bytes));
  CHECK(fb_125_0 != nullptr && fb_125_1 != nullptr, "alloc 1.25x steady-state fbs");
  CHECK_EQ_I32(prism_windows_host_read_pixels(host, fb_125_0, fb_bytes), PRISM_OK, "read 1.25x pixels");
  int32_t red125 = 0, blue125 = 0, seam125 = -1;
  check_50_5px_boxes_zero_seam(fb_125_0, pw, ph, 1.25, &red125, &blue125, &seam125);
  CHECK(red125 >= 2500 && blue125 >= 2500, "1.25x both 50.5px boxes have full expected area (~63x50 each)");
  CHECK_EQ_I32(seam125, 0, "1.25x adjacent 50.5px boxes seam_pixels == 0");
  CHECK_EQ_I32(count_black_or_uninit_border_pixels(fb_125_0, pw, ph, 0, 0), 0, "1.25x zero black borders");

  /* Steady-state recovery at 1.25x: hover, click, visual-only update MUST stay local micro-damage */
  int32_t dw_measures_steady = st.dw_measure_calls;
  CHECK_EQ_I32(prism_windows_host_send_win32_mouse_move(host, 96.0, 128.0, 0), PRISM_OK, "1.25x hover Bump");
  CHECK_EQ_I32(prism_windows_host_read_pixels(host, fb_125_1, fb_bytes), PRISM_OK, "read 1.25x hover");
  st = prism_windows_host_get_stats(host);
  CHECK_EQ_I32(prism_windows_host_get_frame_stats(host, &fstats), PRISM_OK, "1.25x hover stats");
  CHECK_EQ_I32(fstats.layout_patches, 0, "1.25x hover 0 layout patches");
  CHECK_EQ_I32(fstats.text_measure_calls, 0, "1.25x hover 0 text_measure_calls");
  CHECK_EQ_I32(st.dw_measure_calls, dw_measures_steady, "1.25x hover 0 DirectWrite remeasures");
  CHECK(st.last_damage_area > 0.0 && st.last_damage_area < 480.0 * 340.0 * 0.25,
        "1.25x hover strictly local micro-damage (< 25% viewport)");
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
      prism_windows_host_send_win32_mouse_down(host, 96.0, 128.0, PRISM_MOUSE_BUTTON_LEFT, 1, 0),
      PRISM_OK,
      "1.25x click down");
  CHECK_EQ_I32(
      prism_windows_host_send_win32_mouse_up(host, 96.0, 128.0, PRISM_MOUSE_BUTTON_LEFT, 1, 0),
      PRISM_OK,
      "1.25x click up");
  CHECK_EQ_I32(prism_windows_host_read_pixels(host, fb_125_1, fb_bytes), PRISM_OK, "read 1.25x click");
  st = prism_windows_host_get_stats(host);
  CHECK(st.last_damage_area > 0.0 && st.last_damage_area < 480.0 * 340.0 * 0.5,
        "1.25x click strictly local micro-damage");
  CHECK(prism_windows_host_find_drawn_text_id_ascii(host, "Scale: 1.25 Clicks: 1") > 0,
        "1.25x click updated label to Clicks: 1");
  CHECK_EQ_I32(
      count_differing_pixels(fb_125_0, fb_125_1, pw, ph, 0, 0, pw, 75),
      0,
      "1.25x click left top 50.5px boxes byte-for-byte unchanged");
  CHECK_EQ_I32(
      count_differing_pixels(fb_125_0, fb_125_1, pw, ph, 300, 220, pw, ph),
      0,
      "1.25x click left far background byte-for-byte unchanged");

  /* Visual-only update at 1.25x after leaving hover -> 0 layout, 0 DirectWrite remeasure, local micro-damage */
  CHECK_EQ_I32(prism_windows_host_send_win32_mouse_leave(host), PRISM_OK, "1.25x mouse leave");
  CHECK_EQ_I32(prism_windows_host_read_pixels(host, fb_125_0, fb_bytes), PRISM_OK, "read pre-vis 1.25x");
  int32_t dw_measures_pre_vis = prism_windows_host_get_stats(host).dw_measure_calls;
  prism_host_event_t ev_vis = prism_event_visual_only_update();
  CHECK_EQ_I32(prism_windows_host_dispatch_event(host, &ev_vis), PRISM_OK, "1.25x visual-only update");
  CHECK_EQ_I32(prism_windows_host_read_pixels(host, fb_125_1, fb_bytes), PRISM_OK, "read post-vis 1.25x");
  st = prism_windows_host_get_stats(host);
  CHECK_EQ_I32(prism_windows_host_get_frame_stats(host, &fstats), PRISM_OK, "1.25x vis stats");
  CHECK_EQ_I32(fstats.layout_patches, 0, "1.25x visual-only 0 layout patches");
  CHECK_EQ_I32(st.dw_measure_calls, dw_measures_pre_vis, "1.25x visual-only 0 DirectWrite remeasures");
  CHECK(st.last_damage_area > 0.0 && st.last_damage_area < 480.0 * 340.0 * 0.25,
        "1.25x visual-only strictly local micro-damage");
  CHECK_EQ_I32(
      count_differing_pixels(fb_125_0, fb_125_1, pw, ph, 0, 0, pw, 125),
      0,
      "1.25x visual-only left top boxes & label byte-for-byte unchanged");

  prism_session_diagnostics_t final_diag;
  prism_windows_host_stats_t final_stats;
  size_t leaked = prism_windows_host_destroy(host, &final_diag, &final_stats);
  std::free(fb_125_0);
  std::free(fb_125_1);

  CHECK_EQ_I32(static_cast<int32_t>(leaked), 0, "dpi_seam host leaked 0");
  CHECK_EQ_I32(final_diag.is_strictly_clean, 1, "dpi_seam host strictly clean");
  CHECK_EQ_I32(final_stats.dw_live_count, 0, "dpi_seam DirectWrite live == 0");
  CHECK_EQ_I32(final_stats.dw_nonzero_final_release_count, 0, "dpi_seam final Release == 0");
  CHECK_EQ_I32(final_stats.decode_errors + final_stats.raster_errors, 0, "0 decode/raster errors");

  std::printf(
      "  [ok] live_resize_dpi_50_5px_seam (%s, backend=%s, seams=[1x:%d,2x:%d,1.25x:%d], wm_size=%d, wm_dpichanged=%d, dw_live=%d)\n",
      label, backend_name(final_stats.active_backend), seam1, seam2, seam125,
      final_stats.wm_size_count, final_stats.wm_dpichanged_count, final_stats.dw_live_count);
}

/* ---- Test 12: Core Goal 3 Scenarios (1) shared split-frame delete, (2) A->B->A, (3) user_tag 0-remeasure ---- */

static void test_goal3_shared_text_aba_and_user_tag_zero_remeasure_windows(void) {
  g_tests_run += 1;

  prism_windows_host_config_t cfg = prism_windows_host_default_config(PRISM_APP_KIND_LIFECYCLE_PROBE);
  cfg.logical_width = 400.0;
  cfg.logical_height = 300.0;
  cfg.scale_factor = 1.0;

  prism_windows_host_t *host = prism_windows_host_create(&cfg);
  CHECK(host != nullptr, "lifecycle_probe Windows host created");
  CHECK_EQ_I32(prism_windows_host_render_frame(host), PRISM_OK, "lifecycle_probe initial render");

  int32_t s1 = prism_windows_host_find_drawn_text_id_ascii(host, "Shared Paragraph");
  int32_t aba_a = prism_windows_host_find_drawn_text_id_ascii(host, "ABA-Alpha");
  int32_t rebind_id = prism_windows_host_find_drawn_text_id_ascii(host, "Rebind-Text");
  CHECK(s1 >= 1 && aba_a >= 1 && rebind_id >= 1, "found real positive 31-bit DirectWrite IDs");

  /* Scenario 1: Dual-node sharing of S1 + split-frame deletion (ProbeStep 1 -> 2 -> 3) */
  prism_host_event_t ev_s1 = prism_event_probe_step(1);
  CHECK_EQ_I32(prism_windows_host_dispatch_event(host, &ev_s1), PRISM_OK, "ProbeStep(1) attach node_b");
  prism_text_holder_counts_t hc;
  CHECK(prism_windows_host_get_text_holders(host, s1, &hc) == 1, "S1 live after ProbeStep(1)");
  CHECK_EQ_I32(hc.layout_held, 1, "S1 layout_held == 1");
  CHECK_EQ_I32(hc.scene_held, 1, "S1 scene_held == 1");

  /* Verify second shared node actually rendered real DirectWrite glyphs at (200..380, 94..122) */
  int32_t pw = 0, ph = 0;
  prism_windows_host_get_physical_size(host, &pw, &ph);
  size_t fb_bytes = static_cast<size_t>(pw) * static_cast<size_t>(ph) * 4U;
  uint8_t *fb = static_cast<uint8_t *>(std::malloc(fb_bytes));
  CHECK(fb != nullptr, "alloc probe fb");
  CHECK_EQ_I32(prism_windows_host_read_pixels(host, fb, fb_bytes), PRISM_OK, "read step 1 pixels");
  int32_t shared_b_glyphs = count_dark_pixels(fb, pw, ph, 200, 94, 380, 122);
  CHECK(shared_b_glyphs >= 30, "second shared node rendered real DirectWrite glyphs using same S1");
  std::free(fb);

  /* ProbeStep(2): delete node_a while node_b keeps S1 -> S1 NOT retired, NOT IUnknown::Released */
  int32_t dw_rel_before_s2 = prism_windows_host_get_stats(host).dw_release_count;
  prism_host_event_t ev_s2 = prism_event_probe_step(2);
  CHECK_EQ_I32(prism_windows_host_dispatch_event(host, &ev_s2), PRISM_OK, "ProbeStep(2) remove node_a");
  CHECK(!prism_windows_host_last_retired_contains(host, s1), "S1 NOT retired while node_b alive");
  CHECK(prism_windows_host_get_text_holders(host, s1, &hc) == 1, "S1 STILL live after first delete");
  CHECK_EQ_I32(hc.layout_held, 0, "S1 layout_held == 0 after node_a disposed");
  CHECK_EQ_I32(hc.scene_held, 1, "S1 scene_held == 1 while node_b alive");
  CHECK_EQ_I32(prism_windows_host_get_stats(host).dw_release_count, dw_rel_before_s2,
               "S1 NOT IUnknown::Released on first split-frame delete");

  /* ProbeStep(3) with deferred ack: S1 alive before ack, physically Released ONLY after ack */
  prism_windows_host_set_defer_commit(host, 1);
  prism_host_event_t ev_s3 = prism_event_probe_step(3);
  CHECK_EQ_I32(prism_windows_host_dispatch_event(host, &ev_s3), PRISM_OK, "ProbeStep(3) remove node_b");
  CHECK(prism_windows_host_last_retired_contains(host, s1), "S1 retired when last holder removed");
  CHECK(prism_windows_host_get_text_holders(host, s1, &hc) == 1, "S1 STILL live before ack");
  CHECK(hc.scene_held == 1 && hc.candidate_held >= 1, "S1 held by scene & candidate before ack");
  CHECK_EQ_I32(prism_windows_host_get_stats(host).dw_release_count, dw_rel_before_s2,
               "S1 NOT IUnknown::Released before ack");
  CHECK_EQ_I32(prism_windows_host_commit_pending_frame(host), PRISM_OK, "commit & ack ProbeStep(3)");
  CHECK(prism_windows_host_get_text_holders(host, s1, &hc) == 0, "S1 physically destroyed after ack");
  CHECK_EQ_I32(prism_windows_host_get_stats(host).dw_release_count, dw_rel_before_s2 + 1,
               "S1 physically IUnknown::Released exactly once after ack");
  prism_windows_host_set_defer_commit(host, 0);

  /* Scenario 2: Same-frame A -> B -> A roundtrip (ProbeStep 4) -> 0 premature Release */
  int32_t dw_rel_before_aba = prism_windows_host_get_stats(host).dw_release_count;
  prism_host_event_t ev_s4 = prism_event_probe_step(4);
  CHECK_EQ_I32(prism_windows_host_dispatch_event(host, &ev_s4), PRISM_OK, "ProbeStep(4) A->B->A");
  CHECK(!prism_windows_host_last_retired_contains(host, aba_a), "ABA-Alpha NOT retired");
  CHECK(prism_windows_host_get_text_holders(host, aba_a, &hc) == 1, "ABA-Alpha remains live");
  CHECK_EQ_I32(hc.scene_held, 1, "ABA-Alpha scene_held == 1");
  CHECK_EQ_I32(prism_windows_host_get_stats(host).dw_release_count, dw_rel_before_aba,
               "0 premature IUnknown::Releases on same-frame A->B->A");

  /* Scenario 3: set_user_tag zero-remeasure rebind (ProbeStep 5) */
  int32_t dw_measures_before_rebind = prism_windows_host_get_stats(host).dw_measure_calls;
  prism_host_event_t ev_s5 = prism_event_probe_step(5);
  CHECK_EQ_I32(prism_windows_host_dispatch_event(host, &ev_s5), PRISM_OK, "ProbeStep(5) user_tag rebind");
  CHECK(!prism_windows_host_last_retired_contains(host, rebind_id), "Rebind-Text NOT retired");

  prism_frame_stats_t fstats;
  CHECK_EQ_I32(prism_windows_host_get_frame_stats(host, &fstats), PRISM_OK, "rebind frame stats");
  CHECK_EQ_I32(fstats.text_measure_calls, 0, "user_tag rebind layout text_measure_calls == 0");
  CHECK(fstats.layout_upserts >= 1, "user_tag rebind layout_upserts >= 1");
  CHECK_EQ_I32(prism_windows_host_get_stats(host).dw_measure_calls, dw_measures_before_rebind,
               "user_tag rebind DirectWrite measure_calls delta == 0");
  CHECK(prism_windows_host_get_text_holders(host, rebind_id, &hc) == 1, "rebind_id remains live");
  CHECK_EQ_I32(prism_windows_host_find_drawn_text_id_ascii(host, "Rebind-Text"), rebind_id,
               "same ShapedTextId preserved & drawn after user_tag rebind");

  prism_session_diagnostics_t final_diag;
  prism_windows_host_stats_t final_stats;
  size_t leaked = prism_windows_host_destroy(host, &final_diag, &final_stats);
  CHECK_EQ_I32(static_cast<int32_t>(leaked), 0, "lifecycle_probe leaked 0");
  CHECK_EQ_I32(final_diag.is_strictly_clean, 1, "lifecycle_probe strictly clean");
  CHECK_EQ_I32(final_stats.dw_live_count, 0, "lifecycle_probe dw_live == 0");
  CHECK_EQ_I32(final_stats.dw_nonzero_final_release_count, 0, "lifecycle_probe final Release == 0");
  CHECK_EQ_I32(final_stats.pool_violation_count, 0, "0 pool violations");

  std::printf(
      "  [ok] goal3_shared_aba_user_tag_windows (s1=%d shared_b_px=%d, aba_rel_delta=0, rebind_measures=0, dw_live=%d)\n",
      s1, shared_b_glyphs, final_stats.dw_live_count);
}

/* ---- Test 13: Core Goal 3 Scenario (4) frame rejection + continued clicks auto full-viewport resync ---- */

static void test_goal3_frame_rejection_and_click_resync_windows(void) {
  g_tests_run += 1;

  prism_windows_host_config_t cfg = prism_windows_host_default_config(PRISM_APP_KIND_LIFECYCLE_PROBE);
  cfg.logical_width = 400.0;
  cfg.logical_height = 300.0;
  cfg.scale_factor = 1.0;

  prism_windows_host_t *host = prism_windows_host_create(&cfg);
  CHECK(host != nullptr, "reject_resync host created");
  CHECK_EQ_I32(prism_windows_host_render_frame(host), PRISM_OK, "reject_resync initial render");

  int32_t clicks0_id = prism_windows_host_find_drawn_text_id_ascii(host, "ProbeClicks: 0");
  CHECK(clicks0_id >= 1, "found ProbeClicks: 0 ID");

  int32_t pw = 0, ph = 0;
  prism_windows_host_get_physical_size(host, &pw, &ph);
  size_t fb_bytes = static_cast<size_t>(pw) * static_cast<size_t>(ph) * 4U;
  uint8_t *fb_before = static_cast<uint8_t *>(std::malloc(fb_bytes));
  uint8_t *fb_after_reject = static_cast<uint8_t *>(std::malloc(fb_bytes));
  uint8_t *fb_after_resync = static_cast<uint8_t *>(std::malloc(fb_bytes));
  CHECK(fb_before != nullptr && fb_after_reject != nullptr && fb_after_resync != nullptr, "alloc reject fbs");

  /* Click 1 down (committed) */
  CHECK_EQ_I32(
      prism_windows_host_send_win32_mouse_down(host, 96.0, 36.0, PRISM_MOUSE_BUTTON_LEFT, 1, 0),
      PRISM_OK,
      "click 1 down");
  CHECK_EQ_I32(prism_windows_host_read_pixels(host, fb_before, fb_bytes), PRISM_OK, "read pre-reject");

  /* Click 1 up with deferred commit -> REJECT candidate frame! */
  int32_t dw_rel_before_rej = prism_windows_host_get_stats(host).dw_release_count;
  prism_windows_host_set_defer_commit(host, 1);
  CHECK_EQ_I32(
      prism_windows_host_send_win32_mouse_up(host, 96.0, 36.0, PRISM_MOUSE_BUTTON_LEFT, 1, 0),
      PRISM_OK,
      "click 1 up staged");
  CHECK(prism_windows_host_last_retired_contains(host, clicks0_id),
        "staged click 1 up proposed retiring ProbeClicks: 0");
  int32_t clicks1_id = prism_windows_host_find_drawn_text_id_ascii(host, "ProbeClicks: 1");
  CHECK(clicks1_id >= 1 && clicks1_id != clicks0_id, "staged ProbeClicks: 1 allocated");

  CHECK_EQ_I32(prism_windows_host_reject_pending_frame(host), PRISM_OK, "explicitly reject candidate");
  prism_windows_host_stats_t st = prism_windows_host_get_stats(host);
  CHECK_EQ_I32(st.rejected_frames, 1, "rejected_frames == 1");
  CHECK_EQ_I32(st.dw_release_count, dw_rel_before_rej, "reject did NOT Release ProbeClicks: 0");
  prism_text_holder_counts_t hc;
  CHECK(prism_windows_host_get_text_holders(host, clicks0_id, &hc) == 1, "clicks0_id STILL live after reject");
  CHECK_EQ_I32(hc.scene_held, 1, "clicks0_id scene_held == 1 (baseline NOT advanced)");
  CHECK_EQ_I32(hc.candidate_held, 0, "candidate_held == 0 after reject");
  CHECK_EQ_I32(prism_windows_host_read_pixels(host, fb_after_reject, fb_bytes), PRISM_OK, "read post-reject");
  CHECK(std::memcmp(fb_before, fb_after_reject, fb_bytes) == 0, "rejected frame did NOT mutate backing pixels");

  /* Re-enable auto-commit and continue responding to real Win32 click -> automatic full-viewport resync! */
  prism_windows_host_set_defer_commit(host, 0);
  CHECK_EQ_I32(
      prism_windows_host_send_win32_mouse_down(host, 96.0, 36.0, PRISM_MOUSE_BUTTON_LEFT, 1, 0),
      PRISM_OK,
      "click 2 down resync");
  st = prism_windows_host_get_stats(host);
  CHECK(st.last_damage_area >= 400.0 * 300.0 - 1.0,
        "first frame after rejection triggered full-viewport resync");
  CHECK(prism_windows_host_last_retired_contains(host, clicks0_id),
        "resync frame retired confirmed clicks0_id");
  CHECK(prism_windows_host_last_acquired_contains(host, clicks1_id),
        "resync frame acquired clicks1_id");
  CHECK(prism_windows_host_get_text_holders(host, clicks0_id, &hc) == 0,
        "clicks0_id physically Released after resync ack");

  CHECK_EQ_I32(
      prism_windows_host_send_win32_mouse_up(host, 96.0, 36.0, PRISM_MOUSE_BUTTON_LEFT, 1, 0),
      PRISM_OK,
      "click 2 up");
  CHECK(prism_windows_host_find_drawn_text_id_ascii(host, "ProbeClicks: 2") > 0,
        "continued click advanced to ProbeClicks: 2");
  CHECK_EQ_I32(prism_windows_host_read_pixels(host, fb_after_resync, fb_bytes), PRISM_OK, "read post-resync");
  CHECK(count_differing_pixels(fb_before, fb_after_resync, pw, ph, 16, 60, 220, 92) > 5,
        "backing pixels updated with ProbeClicks: 2 glyphs");

  prism_session_diagnostics_t final_diag;
  prism_windows_host_stats_t final_stats;
  size_t leaked = prism_windows_host_destroy(host, &final_diag, &final_stats);
  std::free(fb_before);
  std::free(fb_after_reject);
  std::free(fb_after_resync);

  CHECK_EQ_I32(static_cast<int32_t>(leaked), 0, "reject_resync leaked 0");
  CHECK_EQ_I32(final_diag.is_strictly_clean, 1, "reject_resync strictly clean");
  CHECK_EQ_I32(final_stats.dw_live_count, 0, "reject_resync dw_live == 0");
  CHECK_EQ_I32(final_stats.dw_nonzero_final_release_count, 0, "reject_resync final Release == 0");
  CHECK_EQ_I32(final_stats.pool_violation_count, 0, "0 pool violations");

  std::printf(
      "  [ok] goal3_frame_rejection_click_resync_windows (rejected=%d, full_resync=1, clicks=2, dw_live=%d)\n",
      final_stats.rejected_frames, final_stats.dw_live_count);
}

/* ---- Test 14 & 15: Core Goal 3 Scenario (5) DXGI_ERROR_DEVICE_REMOVED rebuild byte-for-byte == cold render ---- */

static void test_goal3_device_removed_recovery_cold_render_byte_exact(
    prism_windows_backend_t requested_backend,
    const char *label) {
  g_tests_run += 1;

  prism_windows_host_config_t cfg = prism_windows_host_default_config(PRISM_APP_KIND_DPI_SEAM_TEST);
  cfg.logical_width = 420.0;
  cfg.logical_height = 300.0;
  cfg.scale_factor = 1.25;
  cfg.requested_backend = requested_backend;

  /* Window A: normal interaction -> DXGI_ERROR_DEVICE_REMOVED -> mid-flight reject -> rebuild & recovery */
  prism_windows_host_t *win_a = prism_windows_host_create(&cfg);
  CHECK(win_a != nullptr, "device_removed win_a created");
  CHECK_EQ_I32(prism_windows_host_render_frame(win_a), PRISM_OK, "win_a frame 0 ok");

  /* Click 1 + visual-only update + leave viewport */
  CHECK_EQ_I32(prism_windows_host_send_win32_mouse_move(win_a, 96.0, 128.0, 0), PRISM_OK, "win_a move 1");
  CHECK_EQ_I32(
      prism_windows_host_send_win32_mouse_down(win_a, 96.0, 128.0, PRISM_MOUSE_BUTTON_LEFT, 1, 0),
      PRISM_OK,
      "win_a down 1");
  CHECK_EQ_I32(
      prism_windows_host_send_win32_mouse_up(win_a, 96.0, 128.0, PRISM_MOUSE_BUTTON_LEFT, 1, 0),
      PRISM_OK,
      "win_a up 1");
  prism_host_event_t ev_vis = prism_event_visual_only_update();
  CHECK_EQ_I32(prism_windows_host_dispatch_event(win_a, &ev_vis), PRISM_OK, "win_a visual update");
  CHECK_EQ_I32(prism_windows_host_send_win32_mouse_leave(win_a), PRISM_OK, "win_a leave 1");

  /* Inject DXGI_ERROR_DEVICE_REMOVED (tears down D3D11/Direct2D/backing COM interfaces) */
  CHECK_EQ_I32(prism_windows_host_inject_device_removed(win_a), PRISM_OK, "inject DXGI_ERROR_DEVICE_REMOVED");

  /* Mid-flight click 2 hits lost device -> fails with PRISM_ERR_WINDOWS_DEVICE_LOST & rejects candidate */
  CHECK_EQ_I32(
      prism_windows_host_send_win32_mouse_down(win_a, 96.0, 128.0, PRISM_MOUSE_BUTTON_LEFT, 1, 0),
      PRISM_ERR_WINDOWS_DEVICE_LOST,
      "mid-flight down fails & rejects on removed device");
  CHECK_EQ_I32(
      prism_windows_host_send_win32_mouse_up(win_a, 96.0, 128.0, PRISM_MOUSE_BUTTON_LEFT, 1, 0),
      PRISM_ERR_WINDOWS_DEVICE_LOST,
      "mid-flight up fails & rejects on removed device");
  CHECK_EQ_I32(
      prism_windows_host_send_win32_mouse_leave(win_a),
      PRISM_ERR_WINDOWS_DEVICE_LOST,
      "mid-flight leave fails & rejects on removed device");

  prism_windows_host_stats_t st_a = prism_windows_host_get_stats(win_a);
  CHECK_EQ_I32(st_a.device_loss_count, 1, "device_loss_count == 1");
  CHECK_EQ_I32(st_a.device_loss_rejects, 3, "all 3 mid-flight frames cleanly rejected");
  CHECK_EQ_I32(st_a.rejected_frames, 3, "rejected_frames == 3");
  CHECK_EQ_I32(st_a.raster_errors, 0, "0 unexpected raster_errors");
  CHECK_EQ_I32(st_a.pool_violation_count, 0, "0 pool violations during device removal");

  /* Recover device: surface_lost -> recreate D3D11/D2D + persistent backing -> full-viewport render & ack */
  CHECK_EQ_I32(prism_windows_host_recover_device(win_a), PRISM_OK, "recover device ok");
  st_a = prism_windows_host_get_stats(win_a);
  CHECK_EQ_I32(st_a.device_recovery_count, 1, "device_recovery_count == 1");
  CHECK(st_a.last_damage_area >= 420.0 * 300.0 - 1.0, "recovery rendered full viewport");
  CHECK(prism_windows_host_find_drawn_text_id_ascii(win_a, "Scale: 1.25 Clicks: 2") > 0,
        "recovered frame drew Scale: 1.25 Clicks: 2");

  int32_t pw = 0, ph = 0;
  prism_windows_host_get_physical_size(win_a, &pw, &ph);
  size_t fb_bytes = static_cast<size_t>(pw) * static_cast<size_t>(ph) * 4U;
  uint8_t *fb_recovered = static_cast<uint8_t *>(std::malloc(fb_bytes));
  uint8_t *fb_recovered_wire = static_cast<uint8_t *>(std::malloc(fb_bytes));
  uint8_t *fb_cold = static_cast<uint8_t *>(std::malloc(fb_bytes));
  CHECK(fb_recovered != nullptr && fb_recovered_wire != nullptr && fb_cold != nullptr, "alloc recovery fbs");
  CHECK_EQ_I32(prism_windows_host_read_pixels(win_a, fb_recovered, fb_bytes), PRISM_OK, "read recovered");

  /* Verify 50.5px seam == 0 after recovery */
  int32_t rpx = 0, bpx = 0, spx = -1;
  check_50_5px_boxes_zero_seam(fb_recovered, pw, ph, 1.25, &rpx, &bpx, &spx);
  CHECK(rpx > 0 && bpx > 0 && spx == 0, "recovered 1.25x 50.5px seam_pixels == 0");

  /* Also verify Path B: device removal + HostEvent::SurfaceLost over 56-byte wire protocol */
  CHECK_EQ_I32(prism_windows_host_inject_device_removed(win_a), PRISM_OK, "inject 2nd device removal");
  prism_host_event_t ev_sl = prism_event_surface_lost();
  CHECK_EQ_I32(prism_windows_host_dispatch_event(win_a, &ev_sl), PRISM_OK, "wire SurfaceLost recovery ok");
  CHECK_EQ_I32(prism_windows_host_read_pixels(win_a, fb_recovered_wire, fb_bytes), PRISM_OK, "read wire recovered");

  /* Window B: brand-new cold-rendered window brought to the exact same state */
  prism_windows_host_t *win_b = prism_windows_host_create(&cfg);
  CHECK(win_b != nullptr, "cold-render win_b created");
  CHECK_EQ_I32(prism_windows_host_render_frame(win_b), PRISM_OK, "win_b frame 0");
  CHECK_EQ_I32(prism_windows_host_send_win32_mouse_move(win_b, 96.0, 128.0, 0), PRISM_OK, "win_b move 1");
  CHECK_EQ_I32(
      prism_windows_host_send_win32_mouse_down(win_b, 96.0, 128.0, PRISM_MOUSE_BUTTON_LEFT, 1, 0),
      PRISM_OK,
      "win_b down 1");
  CHECK_EQ_I32(
      prism_windows_host_send_win32_mouse_up(win_b, 96.0, 128.0, PRISM_MOUSE_BUTTON_LEFT, 1, 0),
      PRISM_OK,
      "win_b up 1");
  CHECK_EQ_I32(prism_windows_host_dispatch_event(win_b, &ev_vis), PRISM_OK, "win_b visual update");
  CHECK_EQ_I32(
      prism_windows_host_send_win32_mouse_down(win_b, 96.0, 128.0, PRISM_MOUSE_BUTTON_LEFT, 1, 0),
      PRISM_OK,
      "win_b down 2");
  CHECK_EQ_I32(
      prism_windows_host_send_win32_mouse_up(win_b, 96.0, 128.0, PRISM_MOUSE_BUTTON_LEFT, 1, 0),
      PRISM_OK,
      "win_b up 2");
  CHECK_EQ_I32(prism_windows_host_send_win32_mouse_leave(win_b), PRISM_OK, "win_b leave");
  CHECK_EQ_I32(prism_windows_host_read_pixels(win_b, fb_cold, fb_bytes), PRISM_OK, "read cold pixels");

  /* Byte-for-byte identity against cold render (0 bytes difference!) */
  CHECK(std::memcmp(fb_recovered, fb_cold, fb_bytes) == 0,
        "DXGI_ERROR_DEVICE_REMOVED recovered framebuffer IDENTICAL byte-for-byte to cold render (memcmp == 0)");
  CHECK(std::memcmp(fb_recovered_wire, fb_cold, fb_bytes) == 0,
        "wire SurfaceLost recovered framebuffer IDENTICAL byte-for-byte to cold render (memcmp == 0)");

  /* Steady-state update after recovery returns to local micro-damage */
  CHECK_EQ_I32(prism_windows_host_dispatch_event(win_a, &ev_vis), PRISM_OK, "post-recovery visual update");
  st_a = prism_windows_host_get_stats(win_a);
  CHECK(st_a.last_damage_area > 0.0 && st_a.last_damage_area < 420.0 * 300.0 * 0.25,
        "post-recovery steady-state returned to local micro-damage");

  prism_session_diagnostics_t da, db;
  prism_windows_host_stats_t fsa, fsb;
  size_t la = prism_windows_host_destroy(win_a, &da, &fsa);
  size_t lb = prism_windows_host_destroy(win_b, &db, &fsb);
  std::free(fb_recovered);
  std::free(fb_recovered_wire);
  std::free(fb_cold);

  CHECK_EQ_I32(static_cast<int32_t>(la), 0, "win_a leaked 0");
  CHECK_EQ_I32(static_cast<int32_t>(lb), 0, "win_b leaked 0");
  CHECK_EQ_I32(da.is_window_strictly_clean, 1, "win_a clean");
  CHECK_EQ_I32(db.is_strictly_clean, 1, "win_b & runtime clean");
  CHECK_EQ_I32(fsa.dw_live_count, 0, "win_a dw_live == 0");
  CHECK_EQ_I32(fsb.dw_live_count, 0, "win_b dw_live == 0");
  CHECK_EQ_I32(fsa.dw_nonzero_final_release_count + fsb.dw_nonzero_final_release_count, 0,
               "all IUnknown::Release returned 0");
  CHECK_EQ_I32(fsa.pool_violation_count + fsb.pool_violation_count, 0, "0 pool violations");

  std::printf(
      "  [ok] goal3_device_removed_cold_render_exact (%s, backend=%s, %dx%d %zu bytes memcmp==0, recoveries=%d, dw_live=0)\n",
      label, backend_name(fsa.active_backend), pw, ph, fb_bytes, fsa.device_recovery_count);
}

/* ---- Test 16: Core Goal 3 Scenario (6) Async GPU in-flight outliving early close -> deferred IUnknown::Release ---- */

static void test_goal3_async_gpu_in_flight_early_close_deferred_release(void) {
  g_tests_run += 1;

  prism_windows_host_config_t cfg = prism_windows_host_default_config(PRISM_APP_KIND_COUNTER);
  cfg.logical_width = 400.0;
  cfg.logical_height = 300.0;
  cfg.scale_factor = 1.0;

  prism_windows_host_t *host = prism_windows_host_create(&cfg);
  CHECK(host != nullptr, "async_gpu host created");
  prism_windows_host_set_async_gpu_flight(host, 1);

  CHECK_EQ_I32(prism_windows_host_render_frame(host), PRISM_OK, "async_gpu frame 0 render & ack");
  int32_t id_count0 = prism_windows_host_find_drawn_text_id_ascii(host, "Count: 0");
  int32_t id_inc = prism_windows_host_find_drawn_text_id_ascii(host, "Increment");
  int32_t id_theme = prism_windows_host_find_drawn_text_id_ascii(host, "Theme");
  CHECK(id_count0 >= 1 && id_inc >= 1 && id_theme >= 1, "found all 3 DirectWrite IDs in flight");

  prism_windows_host_stats_t st = prism_windows_host_get_stats(host);
  CHECK_EQ_I32(st.active_gpu_flights, 1, "1 async GPU flight active");
  CHECK(st.dw_live_count >= 3, "at least 3 DirectWrite objects live");

  /* Also stage an unconfirmed candidate (click down + up -> Count: 1) WITHOUT acking before early close */
  prism_windows_host_set_defer_commit(host, 1);
  CHECK_EQ_I32(
      prism_windows_host_send_win32_mouse_down(host, 96.0, 76.0, PRISM_MOUSE_BUTTON_LEFT, 1, 0),
      PRISM_OK,
      "stage unacked down");
  CHECK_EQ_I32(
      prism_windows_host_send_win32_mouse_up(host, 96.0, 76.0, PRISM_MOUSE_BUTTON_LEFT, 1, 0),
      PRISM_OK,
      "stage unacked up");
  CHECK_EQ_I32(prism_windows_host_get_stats(host).has_staged_commit, 1, "unconfirmed candidate staged");

  /* Early window close WHILE GPU flight is still running AND unconfirmed candidate is staged */
  prism_session_diagnostics_t close_diag;
  std::memset(&close_diag, 0, sizeof(close_diag));
  CHECK_EQ_I32(prism_windows_host_close_window(host, &close_diag), PRISM_OK, "early window close ok");

  /* MoonBit side is IMMEDIATELY strictly clean, while DirectWrite objects stay alive for in-flight GPU */
  CHECK_EQ_I32(close_diag.is_window_strictly_clean, 1, "MoonBit window immediately strictly clean");
  CHECK_EQ_I32(close_diag.disposed, 1, "MoonBit window disposed == 1");
  CHECK_EQ_I32(prism_bridge_window_active_count(), 0, "0 active MoonBit windows");
  CHECK_EQ_I32(prism_bridge_runtime_is_clean(), 1, "shared DesktopRuntime immediately clean");

  st = prism_windows_host_get_stats(host);
  CHECK(st.dw_live_count >= 3, "DirectWrite objects stay alive (dw_live > 0) during in-flight GPU draw");
  CHECK(st.pool_active_count >= 3, "pool retains in-flight entries after early close");
  CHECK_EQ_I32(st.pool_violation_count, 0, "0 pool violations on early close");

  int32_t flight_ids[3] = {id_count0, id_inc, id_theme};
  for (int i = 0; i < 3; i++) {
    prism_text_holder_counts_t hc;
    CHECK(prism_windows_host_get_text_holders(host, flight_ids[i], &hc) == 1,
          "in-flight DirectWrite ID still live after early close");
    CHECK(hc.layout_held == 0 && hc.scene_held == 0 && hc.candidate_held == 0 && hc.gpu_in_flight >= 1,
          "ONLY gpu_in_flight keeps DirectWrite object alive");
  }

  /* GPU finishes later -> deferred IUnknown::Release drains dw_live to 0! */
  CHECK_EQ_I32(prism_windows_host_finish_gpu_flights(host), PRISM_OK, "finish async GPU flights");
  st = prism_windows_host_get_stats(host);
  CHECK_EQ_I32(st.active_gpu_flights, 0, "0 active GPU flights left");
  CHECK_EQ_I32(st.dw_live_count, 0, "deferred IUnknown::Release drained dw_live to 0");
  CHECK_EQ_I32(st.dw_alloc_count, st.dw_release_count, "all DirectWrite objects Released");
  CHECK_EQ_I32(st.dw_nonzero_final_release_count, 0, "all deferred IUnknown::Release returned refcount 0");
  CHECK_EQ_I32(st.pool_active_count, 0, "pool active_count == 0");
  CHECK_EQ_I32(st.pool_violation_count, 0, "0 pool violations");

  prism_windows_host_stats_t final_stats;
  size_t leaked = prism_windows_host_destroy(host, nullptr, &final_stats);
  CHECK_EQ_I32(static_cast<int32_t>(leaked), 0, "destroy leaked 0 entries");
  CHECK_EQ_I32(final_stats.dw_live_count, 0, "final dw_live == 0");
  CHECK_EQ_I32(final_stats.dw_nonzero_final_release_count, 0, "final Release == 0");

  std::printf(
      "  [ok] goal3_async_gpu_early_close_deferred_release (dw_alloc=%d, dw_rel=%d, dw_live=%d, violations=0)\n",
      final_stats.dw_alloc_count, final_stats.dw_release_count, final_stats.dw_live_count);
}

/* ---- Injectable IMM32 thin-layer test harness (D-06) ---- */

struct test_imm_harness {
  const uint16_t *comp_str;
  int32_t comp_len;
  int32_t cursor_pos;
  const uint16_t *result_str;
  int32_t result_len;
  int32_t get_ctx_calls;
  int32_t rel_ctx_calls;
  int32_t set_cand_calls;
  CANDIDATEFORM last_cand;
};

static HIMC test_imm_get_context(void *user_data, HWND hwnd) {
  (void)hwnd;
  test_imm_harness *h = static_cast<test_imm_harness *>(user_data);
  if (h == nullptr) return nullptr;
  h->get_ctx_calls += 1;
  return reinterpret_cast<HIMC>(static_cast<uintptr_t>(0x1234U));
}

static BOOL test_imm_release_context(void *user_data, HWND hwnd, HIMC himc) {
  (void)hwnd;
  (void)himc;
  test_imm_harness *h = static_cast<test_imm_harness *>(user_data);
  if (h == nullptr) return FALSE;
  h->rel_ctx_calls += 1;
  return TRUE;
}

static LONG test_imm_get_composition_string(
    void *user_data,
    HIMC himc,
    DWORD index,
    LPVOID buf,
    DWORD buf_len) {
  (void)himc;
  test_imm_harness *h = static_cast<test_imm_harness *>(user_data);
  if (h == nullptr) return IMM_ERROR_GENERAL;
  if (index == GCS_CURSORPOS) {
    return static_cast<LONG>(h->cursor_pos);
  }
  const uint16_t *src = nullptr;
  int32_t slen = 0;
  if (index == GCS_COMPSTR) {
    src = h->comp_str;
    slen = h->comp_len;
  } else if (index == GCS_RESULTSTR) {
    src = h->result_str;
    slen = h->result_len;
  } else {
    return IMM_ERROR_NODATA;
  }
  if (slen < 0) return IMM_ERROR_NODATA;
  LONG bytes = static_cast<LONG>(slen * 2);
  if (buf == nullptr || buf_len == 0) {
    return bytes;
  }
  DWORD copy_bytes = (static_cast<DWORD>(bytes) < buf_len) ? static_cast<DWORD>(bytes) : buf_len;
  if (copy_bytes > 0 && src != nullptr) {
    std::memcpy(buf, src, copy_bytes);
  }
  return static_cast<LONG>(copy_bytes);
}

static BOOL test_imm_set_candidate_window(
    void *user_data,
    HIMC himc,
    LPCANDIDATEFORM candidate) {
  (void)himc;
  test_imm_harness *h = static_cast<test_imm_harness *>(user_data);
  if (h == nullptr || candidate == nullptr) return FALSE;
  h->set_cand_calls += 1;
  h->last_cand = *candidate;
  return TRUE;
}

static BOOL test_imm_notify_ime(
    void *user_data,
    HIMC himc,
    DWORD action,
    DWORD index,
    DWORD value) {
  (void)user_data;
  (void)himc;
  (void)action;
  (void)index;
  (void)value;
  return TRUE;
}

static prism_win_imm_ops_t make_test_imm_ops(test_imm_harness *h) {
  prism_win_imm_ops_t ops;
  std::memset(&ops, 0, sizeof(ops));
  ops.user_data = h;
  ops.get_context = test_imm_get_context;
  ops.release_context = test_imm_release_context;
  ops.get_composition_string = test_imm_get_composition_string;
  ops.set_candidate_window = test_imm_set_candidate_window;
  ops.notify_ime = test_imm_notify_ime;
  return ops;
}

/* ---- Test 17 (M-03.1): DirectWrite zero-reshape caret_rect, selection_rects & hit_test_point ---- */

static void test_m03_1_directwrite_zero_reshape_layout_queries(void) {
  g_tests_run += 1;

  prism_text_pool_t pool;
  prism_windows_text_engine_t engine;
  CHECK_EQ_I32(prism_text_pool_init(&pool, 1, prism_windows_text_destroy_callback, &engine), PRISM_OK, "init pool");
  CHECK_EQ_I32(prism_windows_text_engine_init(&engine, &pool), PRISM_OK, "init dw engine");

  prism_text_measure_params_t params;
  std::memset(&params, 0, sizeof(params));
  params.font_weight = 400;
  params.font_style_tag = PRISM_FONT_STYLE_NORMAL;
  params.wrap_mode_tag = PRISM_TEXT_WRAP_NO_WRAP;
  params.line_height_kind = PRISM_LINE_HEIGHT_NORMAL;
  params.max_lines = 0;
  params.avail_width_kind = PRISM_AVAIL_MAX_CONTENT;
  params.avail_height_kind = PRISM_AVAIL_MAX_CONTENT;
  params.font_size = 16.0;

  /* 1. Empty text */
  prism_text_measure_result_t r_empty;
  std::memset(&r_empty, 0, sizeof(r_empty));
  CHECK_EQ_I32(prism_windows_text_measure(&engine, nullptr, 0, nullptr, 0, &params, &r_empty), PRISM_OK, "measure empty");
  CHECK(r_empty.shaped_text_id >= 1, "empty shaped_text_id >= 1");

  /* 2. Mixed ASCII + CJK + 4-byte Emoji surrogate pair: "A你好😀B" (len=6, 😀 at [3,5)) */
  const uint16_t u16_mix[6] = {'A', 0x4F60U, 0x597DU, 0xD83DU, 0xDE00U, 'B'};
  prism_text_measure_result_t r_mix;
  std::memset(&r_mix, 0, sizeof(r_mix));
  CHECK_EQ_I32(prism_windows_text_measure(&engine, u16_mix, 6, nullptr, 0, &params, &r_mix), PRISM_OK, "measure mix");
  CHECK(r_mix.shaped_text_id >= 1 && r_mix.width > 20.0, "mix measured width > 20");

  /* 3. Multi-line text "Hello\nWorld" */
  const uint16_t u16_ml[11] = {'H', 'e', 'l', 'l', 'o', '\n', 'W', 'o', 'r', 'l', 'd'};
  prism_text_measure_params_t ml_params = params;
  ml_params.wrap_mode_tag = PRISM_TEXT_WRAP_WRAP;
  ml_params.avail_width_kind = PRISM_AVAIL_DEFINITE;
  ml_params.avail_width_value = 200.0;
  prism_text_measure_result_t r_ml;
  std::memset(&r_ml, 0, sizeof(r_ml));
  CHECK_EQ_I32(prism_windows_text_measure(&engine, u16_ml, 11, nullptr, 0, &ml_params, &r_ml), PRISM_OK, "measure multiline");
  CHECK_EQ_I32(r_ml.line_count, 2, "multiline line_count == 2");

  /* 4. max_lines = 1 truncation */
  prism_text_measure_params_t trunc_params = ml_params;
  trunc_params.max_lines = 1;
  prism_text_measure_result_t r_trunc;
  std::memset(&r_trunc, 0, sizeof(r_trunc));
  CHECK_EQ_I32(prism_windows_text_measure(&engine, u16_ml, 11, nullptr, 0, &trunc_params, &r_trunc), PRISM_OK, "measure max_lines=1");
  CHECK_EQ_I32(r_trunc.line_count, 1, "max_lines=1 line_count == 1");

  int32_t measures_before_queries = engine.stats.measure_calls;
  int32_t allocs_before_queries = engine.stats.dw_alloc_count;

  /* Caret rect queries (empty, monotonic offsets, mid-surrogate snap, multiline, unknown ID) */
  int32_t valid = 0;
  prism_rect_t c0, c1, c3, c4, c5, c6, c_empty, c_line0, c_line1;
  CHECK_EQ_I32(prism_windows_text_caret_rect(&engine, r_empty.shaped_text_id, 0, &valid, &c_empty), PRISM_OK, "caret empty");
  CHECK(valid == 1 && c_empty.x == 0.0 && c_empty.height > 0.0, "empty caret valid");

  CHECK_EQ_I32(prism_windows_text_caret_rect(&engine, r_mix.shaped_text_id, 0, &valid, &c0), PRISM_OK, "caret 0");
  CHECK(valid == 1, "caret 0 valid");
  CHECK_EQ_I32(prism_windows_text_caret_rect(&engine, r_mix.shaped_text_id, 1, &valid, &c1), PRISM_OK, "caret 1");
  CHECK_EQ_I32(prism_windows_text_caret_rect(&engine, r_mix.shaped_text_id, 3, &valid, &c3), PRISM_OK, "caret 3");
  CHECK_EQ_I32(prism_windows_text_caret_rect(&engine, r_mix.shaped_text_id, 4, &valid, &c4), PRISM_OK, "caret 4 mid-surrogate");
  CHECK_EQ_I32(prism_windows_text_caret_rect(&engine, r_mix.shaped_text_id, 5, &valid, &c5), PRISM_OK, "caret 5");
  CHECK_EQ_I32(prism_windows_text_caret_rect(&engine, r_mix.shaped_text_id, 6, &valid, &c6), PRISM_OK, "caret 6");
  CHECK(c0.x < c1.x && c1.x < c3.x && c3.x < c5.x && c5.x < c6.x, "caret x strictly monotonic across ASCII/CJK/Emoji");
  CHECK(std::fabs(c4.x - c3.x) < 1e-6, "mid-surrogate offset 4 snapped down to 3");

  CHECK_EQ_I32(prism_windows_text_caret_rect(&engine, r_ml.shaped_text_id, 0, &valid, &c_line0), PRISM_OK, "ml caret line 0");
  CHECK_EQ_I32(prism_windows_text_caret_rect(&engine, r_ml.shaped_text_id, 6, &valid, &c_line1), PRISM_OK, "ml caret line 1");
  CHECK(valid == 1 && c_line1.y > c_line0.y + 4.0, "multiline caret y advances on line 2");

  prism_rect_t c_trunc_end;
  CHECK_EQ_I32(prism_windows_text_caret_rect(&engine, r_trunc.shaped_text_id, 11, &valid, &c_trunc_end), PRISM_OK, "max_lines=1 caret clamped");
  CHECK(valid == 1 && c_trunc_end.y < c_line1.y, "max_lines=1 caret remains on line 0");

  prism_rect_t c_bad;
  CHECK_EQ_I32(prism_windows_text_caret_rect(&engine, 99999, 0, &valid, &c_bad), PRISM_OK, "unknown id caret ok");
  CHECK_EQ_I32(valid, 0, "unknown id caret valid == 0");

  /* Selection rects: collapsed mid-surrogate [4,4) == 0 (DEF-03 parity), half-surrogate expands to [3,5), BUFFER_TOO_SMALL */
  prism_rect_t srects[4];
  int32_t scount = -1;
  CHECK_EQ_I32(prism_windows_text_selection_rects(&engine, r_mix.shaped_text_id, 0, 0, srects, 4, &scount), PRISM_OK, "sel [0,0)");
  CHECK_EQ_I32(scount, 0, "collapsed [0,0) -> 0");
  CHECK_EQ_I32(prism_windows_text_selection_rects(&engine, r_mix.shaped_text_id, 3, 3, srects, 4, &scount), PRISM_OK, "sel [3,3)");
  CHECK_EQ_I32(scount, 0, "collapsed high surrogate [3,3) -> 0");
  CHECK_EQ_I32(prism_windows_text_selection_rects(&engine, r_mix.shaped_text_id, 4, 4, srects, 4, &scount), PRISM_OK, "sel [4,4)");
  CHECK_EQ_I32(scount, 0, "DEF-03 parity: collapsed mid-surrogate [4,4) -> 0");
  CHECK_EQ_I32(prism_windows_text_selection_rects(&engine, r_mix.shaped_text_id, 99, 99, srects, 4, &scount), PRISM_OK, "sel [99,99)");
  CHECK_EQ_I32(scount, 0, "collapsed out-of-range [99,99) -> 0");

  prism_rect_t sel_full[2], sel_half1[2], sel_half2[2], sel_rev[2];
  CHECK_EQ_I32(prism_windows_text_selection_rects(&engine, r_mix.shaped_text_id, 3, 5, sel_full, 2, &scount), PRISM_OK, "sel [3,5)");
  CHECK_EQ_I32(scount, 1, "emoji [3,5) -> 1 rect");
  CHECK(sel_full[0].width > 5.0, "emoji rect width > 5");

  CHECK_EQ_I32(prism_windows_text_selection_rects(&engine, r_mix.shaped_text_id, 3, 4, sel_half1, 2, &scount), PRISM_OK, "sel [3,4)");
  CHECK_EQ_I32(scount, 1, "half-surrogate [3,4) -> 1 rect");
  CHECK(std::fabs(sel_half1[0].x - sel_full[0].x) < 0.05 && std::fabs(sel_half1[0].width - sel_full[0].width) < 0.05,
        "half-surrogate [3,4) expands to full [3,5)");

  CHECK_EQ_I32(prism_windows_text_selection_rects(&engine, r_mix.shaped_text_id, 4, 5, sel_half2, 2, &scount), PRISM_OK, "sel [4,5)");
  CHECK_EQ_I32(scount, 1, "half-surrogate [4,5) -> 1 rect");
  CHECK(std::fabs(sel_half2[0].x - sel_full[0].x) < 0.05 && std::fabs(sel_half2[0].width - sel_full[0].width) < 0.05,
        "half-surrogate [4,5) expands to full [3,5)");

  CHECK_EQ_I32(prism_windows_text_selection_rects(&engine, r_mix.shaped_text_id, 5, 4, sel_rev, 2, &scount), PRISM_OK, "sel [5,4)");
  CHECK_EQ_I32(scount, 1, "reversed half-surrogate [5,4) -> 1 rect");
  CHECK(std::fabs(sel_rev[0].x - sel_full[0].x) < 0.05 && std::fabs(sel_rev[0].width - sel_full[0].width) < 0.05,
        "reversed [5,4) expands to full [3,5)");

  /* Multi-line selection + BUFFER_TOO_SMALL truncation */
  CHECK_EQ_I32(prism_windows_text_selection_rects(&engine, r_ml.shaped_text_id, 2, 9, srects, 1, &scount),
               PRISM_ERR_BUFFER_TOO_SMALL, "multiline sel max_rects=1 -> BUFFER_TOO_SMALL");
  CHECK_EQ_I32(scount, 2, "multiline sel reports total count=2");
  CHECK_EQ_I32(prism_windows_text_selection_rects(&engine, r_ml.shaped_text_id, 2, 9, srects, 4, &scount),
               PRISM_OK, "multiline sel max_rects=4 -> PRISM_OK");
  CHECK_EQ_I32(scount, 2, "multiline sel returns 2 rects");
  CHECK(srects[1].y > srects[0].y + 4.0, "line 2 selection rect below line 1");

  /* Hit-test point: never splits surrogate pair at 4, rejects NaN/Inf */
  prism_text_hit_result_t hit;
  CHECK_EQ_I32(prism_windows_text_hit_test_point(&engine, r_mix.shaped_text_id, std::nan(""), 5.0, &valid, &hit),
               PRISM_ERR_NON_FINITE_FLOAT, "hit_test NaN rejected");
  CHECK_EQ_I32(prism_windows_text_hit_test_point(&engine, r_mix.shaped_text_id, 5.0, HUGE_VAL, &valid, &hit),
               PRISM_ERR_NON_FINITE_FLOAT, "hit_test Inf rejected");

  for (int step = 0; step <= 10; step++) {
    double px = sel_full[0].x + (sel_full[0].width * static_cast<double>(step)) / 10.0;
    CHECK_EQ_I32(prism_windows_text_hit_test_point(&engine, r_mix.shaped_text_id, px, c3.height * 0.5, &valid, &hit),
                 PRISM_OK, "hit_test across emoji ok");
    CHECK_EQ_I32(valid, 1, "hit_test across emoji valid");
    CHECK(hit.utf16_offset != 4, "hit_test NEVER splits UTF-16 surrogate pair at offset 4");
  }

  CHECK_EQ_I32(prism_windows_text_hit_test_point(&engine, r_ml.shaped_text_id, 10.0, c_line1.y + c_line1.height * 0.5, &valid, &hit),
               PRISM_OK, "hit_test line 2 ok");
  CHECK(valid == 1 && hit.line_index == 1 && hit.utf16_offset >= 6, "hit_test line 2 returns line_index=1 & offset>=6");

  /* Zero reshapes & zero DirectWrite allocations during ALL queries */
  CHECK_EQ_I32(engine.stats.measure_calls, measures_before_queries, "ZERO DirectWrite reshapes during layout queries");
  CHECK_EQ_I32(engine.stats.dw_alloc_count, allocs_before_queries, "ZERO DirectWrite allocations during layout queries");
  CHECK(engine.stats.caret_rect_calls >= 9 && engine.stats.selection_rects_calls >= 10 && engine.stats.hit_test_calls >= 12,
        "all three DirectWrite query counters incremented");

  /* Release all 4 texts and confirm dw_live == 0 */
  CHECK_EQ_I32(prism_text_pool_release_layout(&pool, r_empty.shaped_text_id), PRISM_OK, "release empty");
  CHECK_EQ_I32(prism_text_pool_release_layout(&pool, r_mix.shaped_text_id), PRISM_OK, "release mix");
  CHECK_EQ_I32(prism_text_pool_release_layout(&pool, r_ml.shaped_text_id), PRISM_OK, "release ml");
  CHECK_EQ_I32(prism_text_pool_release_layout(&pool, r_trunc.shaped_text_id), PRISM_OK, "release trunc");
  CHECK_EQ_I32(static_cast<int32_t>(prism_text_pool_deinit(&pool)), 0, "pool leaked 0");
  CHECK_EQ_I32(engine.stats.dw_live_count, 0, "dw_live_count == 0");
  CHECK_EQ_I32(engine.stats.dw_nonzero_final_release_count, 0, "all IUnknown::Release == 0");
  prism_windows_text_engine_deinit(&engine);

  std::printf("  [ok] m03_1_directwrite_zero_reshape_layout_queries (measures_delta=0, dw_live=0)\n");
}

/* ---- Test 18 (M-03.1): Win32 WM_KEYDOWN/WM_CHAR Ctrl control-code immunity, Space dedup & surrogate pair ---- */

static void test_m03_1_win32_keys_ctrl_control_chars_and_surrogate_wm_char(void) {
  g_tests_run += 1;

  prism_windows_host_config_t cfg = prism_windows_host_default_config(PRISM_APP_KIND_WORKSPACE);
  cfg.logical_width = 960.0;
  cfg.logical_height = 600.0;
  cfg.scale_factor = 1.0;

  prism_windows_host_t *host = prism_windows_host_create(&cfg);
  CHECK(host != nullptr, "create workspace host for Win32 key/char test");
  CHECK_EQ_I32(prism_windows_host_render_frame(host), PRISM_OK, "frame 0 ok");
  CHECK_EQ_I32(prism_windows_host_send_workspace_action(host, PRISM_WORKSPACE_ACTION_FOCUS_EDITOR, 0, 0), PRISM_OK, "focus editor");
  CHECK_EQ_I32(prism_windows_host_send_win32_key_down(host, VK_END, 0, 0), PRISM_OK, "End");

  /* All 8 Ctrl+<key> + ASCII control-code WM_CHAR pairs must NOT delete text or move focus */
  struct ctrl_case {
    uint32_t vk;
    uint16_t ctrl_ch;
    int32_t mods;
  };
  const ctrl_case cases[8] = {
      {'H', 0x0008U, PRISM_MODIFIER_CTRL},
      {VK_OEM_2, 0x007FU, PRISM_MODIFIER_CTRL | PRISM_MODIFIER_SHIFT},
      {'I', 0x0009U, PRISM_MODIFIER_CTRL},
      {'Y', 0x0019U, PRISM_MODIFIER_CTRL},
      {'C', 0x0003U, PRISM_MODIFIER_CTRL},
      {'J', 0x000AU, PRISM_MODIFIER_CTRL},
      {'M', 0x000DU, PRISM_MODIFIER_CTRL},
      {VK_OEM_4, 0x001BU, PRISM_MODIFIER_CTRL},
  };
  prism_workspace_snapshot_t snap;
  for (int i = 0; i < 8; i++) {
    CHECK_EQ_I32(prism_windows_host_send_win32_key_down(host, cases[i].vk, cases[i].mods, 0), PRISM_OK, "ctrl keydown");
    CHECK_EQ_I32(prism_windows_host_send_win32_char(host, cases[i].ctrl_ch, cases[i].mods), PRISM_OK, "ctrl wm_char");
    CHECK_EQ_I32(prism_windows_host_send_win32_key_up(host, cases[i].vk, cases[i].mods), PRISM_OK, "ctrl keyup");
    CHECK_EQ_I32(prism_windows_host_query_workspace_snapshot(host, &snap), PRISM_OK, "snap after ctrl");
    CHECK(u16_equals_ascii(snap.editor_text_utf16, snap.editor_text_utf16_len, "Hello"),
          "Ctrl+<key>+control WM_CHAR did NOT mutate 'Hello'");
    CHECK(u16_equals_ascii(snap.focused_key_utf16, snap.focused_key_utf16_len, "editor-row-0"),
          "Ctrl+<key>+control WM_CHAR did NOT move focus");
  }

  /* Open modal FocusTrap and verify Ctrl+<key>+control WM_CHAR does NOT confirm or close modal */
  CHECK_EQ_I32(prism_windows_host_send_workspace_action(host, PRISM_WORKSPACE_ACTION_OPEN_MODAL, 0, 0), PRISM_OK, "open modal");
  for (int i = 0; i < 8; i++) {
    CHECK_EQ_I32(prism_windows_host_send_win32_key_down(host, cases[i].vk, cases[i].mods, 0), PRISM_OK, "modal ctrl down");
    CHECK_EQ_I32(prism_windows_host_send_win32_char(host, cases[i].ctrl_ch, cases[i].mods), PRISM_OK, "modal ctrl char");
    CHECK_EQ_I32(prism_windows_host_query_workspace_snapshot(host, &snap), PRISM_OK, "snap modal ctrl");
    CHECK_EQ_I32(snap.modal_open, 1, "Ctrl+<key> did NOT close modal");
    CHECK_EQ_I32(snap.modal_confirm_count, 0, "Ctrl+<key> did NOT confirm modal");
  }
  CHECK_EQ_I32(prism_windows_host_send_win32_key_down(host, VK_ESCAPE, 0, 0), PRISM_OK, "Escape closes modal");
  CHECK_EQ_I32(prism_windows_host_query_workspace_snapshot(host, &snap), PRISM_OK, "snap post esc");
  CHECK_EQ_I32(snap.modal_open, 0, "Escape closed modal");

  /* VK_SPACE + WM_CHAR(' ') inserts exactly ONE space, WM_KEYDOWN('A')+WM_CHAR('!') inserts ONE '!', surrogate WM_CHAR inserts 🚀 */
  CHECK_EQ_I32(prism_windows_host_send_win32_key_down(host, VK_SPACE, 0, 0), PRISM_OK, "VK_SPACE down");
  CHECK_EQ_I32(prism_windows_host_send_win32_char(host, ' ', 0), PRISM_OK, "WM_CHAR space dedup");
  CHECK_EQ_I32(prism_windows_host_send_win32_key_up(host, VK_SPACE, 0), PRISM_OK, "VK_SPACE up");
  CHECK_EQ_I32(prism_windows_host_send_win32_key_down(host, '1', PRISM_MODIFIER_SHIFT, 0), PRISM_OK, "VK '1' down");
  CHECK_EQ_I32(prism_windows_host_send_win32_char(host, '!', PRISM_MODIFIER_SHIFT), PRISM_OK, "WM_CHAR '!'");
  CHECK_EQ_I32(prism_windows_host_send_win32_char(host, 0xD83DU, 0), PRISM_OK, "WM_CHAR high surrogate");
  CHECK_EQ_I32(prism_windows_host_send_win32_char(host, 0xDE80U, 0), PRISM_OK, "WM_CHAR low surrogate");
  CHECK_EQ_I32(prism_windows_host_query_workspace_snapshot(host, &snap), PRISM_OK, "snap after space+!+rocket");
  const uint16_t exp_typed[9] = {'H', 'e', 'l', 'l', 'o', ' ', '!', 0xD83DU, 0xDE80U};
  CHECK(u16_equals_units(snap.editor_text_utf16, snap.editor_text_utf16_len, exp_typed, 9),
        "WM_KEYDOWN+WM_CHAR produced exact 'Hello !🚀' without double-insert or surrogate split");

  /* Genuine VK_BACK deletes entire surrogate pair 🚀 in one press */
  CHECK_EQ_I32(prism_windows_host_send_win32_key_down(host, VK_BACK, 0, 0), PRISM_OK, "VK_BACK across 🚀");
  CHECK_EQ_I32(prism_windows_host_query_workspace_snapshot(host, &snap), PRISM_OK, "snap after VK_BACK");
  CHECK(u16_equals_ascii(snap.editor_text_utf16, snap.editor_text_utf16_len, "Hello !"),
        "VK_BACK cleanly removed entire 4-byte Emoji surrogate pair");

  prism_session_diagnostics_t final_diag;
  prism_windows_host_stats_t final_stats;
  size_t leaked = prism_windows_host_destroy(host, &final_diag, &final_stats);
  CHECK_EQ_I32(static_cast<int32_t>(leaked), 0, "key test pool leaked 0");
  CHECK_EQ_I32(final_diag.is_strictly_clean, 1, "key test strictly clean");
  CHECK_EQ_I32(final_stats.dw_live_count, 0, "key test dw_live == 0");
  CHECK_EQ_I32(final_stats.dw_nonzero_final_release_count, 0, "key test final Release == 0");

  std::printf("  [ok] m03_1_win32_keys_ctrl_control_chars_and_surrogate_wm_char (keys=%d, chars=%d, dw_live=%d)\n",
              final_stats.wm_key_events_handled,
              final_stats.wm_char_events_handled,
              final_stats.dw_live_count);
}

/* ---- Test 19 (M-03.1): Workspace 24-event deterministic replay parity with VirtualHost, C11 & macOS ---- */

static void test_m03_1_workspace_deterministic_replay_parity(void) {
  g_tests_run += 1;

  prism_windows_host_config_t cfg = prism_windows_host_default_config(PRISM_APP_KIND_WORKSPACE);
  cfg.logical_width = 960.0;
  cfg.logical_height = 600.0;
  cfg.scale_factor = 1.0;
  cfg.requested_backend = PRISM_WINDOWS_BACKEND_AUTO;

  prism_windows_host_t *host = prism_windows_host_create(&cfg);
  CHECK(host != nullptr, "create Windows workspace host for deterministic parity replay");

  test_imm_harness imm;
  std::memset(&imm, 0, sizeof(imm));
  prism_win_imm_ops_t imm_ops = make_test_imm_ops(&imm);
  CHECK_EQ_I32(prism_windows_host_set_imm_ops(host, &imm_ops), PRISM_OK, "install injectable IMM32 ops");
  CHECK_EQ_I32(prism_windows_host_render_frame(host), PRISM_OK, "initial workspace render ok");

  /* Verify N-03: dynamic drawn ID array tracks > 64 texts on workspace frame 0 without truncation */
  prism_workspace_snapshot_t s0;
  CHECK_EQ_I32(prism_windows_host_query_workspace_snapshot(host, &s0), PRISM_OK, "query s0");
  CHECK_EQ_I32(s0.valid, 1, "s0 valid");
  CHECK(std::fabs(s0.split_first_size - 220.0) < 0.01, "s0 split_first_size == 220.0");
  CHECK_EQ_I32(s0.tree_visible_count, 11, "s0 tree_visible_count == 11");
  CHECK_EQ_I32(s0.table_item_count, 100000, "s0 table_item_count == 100000");
  CHECK(s0.table_mounted_count > 0 && s0.table_mounted_count <= 25, "s0 100k mounted bounded <= 25");
  CHECK_EQ_I32(s0.table_pinned_count, 1, "s0 table_pinned_count == 1");
  CHECK(u16_equals_ascii(s0.editor_text_utf16, s0.editor_text_utf16_len, "Hello"), "s0 editor == Hello");
  CHECK(prism_windows_host_find_drawn_text_id_ascii(host, "Hello") >= 1,
        "N-03: dynamic drawn tracker finds 'Hello' beyond old 64-entry limit");

  const uint16_t u16_marked[4] = {0x4E2DU, 0x6587U, 0x62FCU, 0x97F3U}; /* 中文拼音 */
  const uint16_t u16_world[2] = {0x4E16U, 0x754CU};                   /* 世界 */
  const uint16_t u16_expected_final[9] = {
      0x0048U, 0x0065U, 0x006CU, 0x006CU, 0x006FU,
      0x4E16U, 0x754CU, 0xD83DU, 0xDE80U}; /* Hello世界🚀 */

  /* Exact 24-event workspace_core_trajectory() routed through genuine Win32 WndProc + IMM32 + CF_UNICODETEXT */
  /* 0..4: SplitPane drag to negative X then wider then release */
  CHECK_EQ_I32(prism_windows_host_send_win32_mouse_move(host, 224.0, 200.0, 0), PRISM_OK, "traj[0] move divider");
  CHECK_EQ_I32(prism_windows_host_send_win32_mouse_down(host, 224.0, 200.0, PRISM_MOUSE_BUTTON_LEFT, 1, 0), PRISM_OK, "traj[1] down divider");
  CHECK_EQ_I32(prism_windows_host_send_win32_mouse_move(host, -40.0, 200.0, 0), PRISM_OK, "traj[2] drag neg X");
  CHECK_EQ_I32(prism_windows_host_send_win32_mouse_move(host, 320.0, 200.0, 0), PRISM_OK, "traj[3] drag 320");
  CHECK_EQ_I32(prism_windows_host_send_win32_mouse_up(host, 320.0, 200.0, PRISM_MOUSE_BUTTON_LEFT, 1, 0), PRISM_OK, "traj[4] up 320");
  /* 5..7: Reset split, expand tree node 2, focus editor row 0 */
  CHECK_EQ_I32(prism_windows_host_send_workspace_action(host, PRISM_WORKSPACE_ACTION_RESET_SPLIT, 0, 0), PRISM_OK, "traj[5] reset split");
  CHECK_EQ_I32(prism_windows_host_send_workspace_action(host, PRISM_WORKSPACE_ACTION_TOGGLE_TREE_NODE, 2, 0), PRISM_OK, "traj[6] toggle tree");
  CHECK_EQ_I32(prism_windows_host_send_workspace_action(host, PRISM_WORKSPACE_ACTION_FOCUS_EDITOR, 0, 0), PRISM_OK, "traj[7] focus editor");
  /* 8..9: End + genuine Win32 WM_IME_STARTCOMPOSITION / WM_IME_COMPOSITION("中文拼音", cursor=2) */
  CHECK_EQ_I32(prism_windows_host_send_win32_key_down(host, VK_END, 0, 0), PRISM_OK, "traj[8] End");
  imm.comp_str = u16_marked;
  imm.comp_len = 4;
  imm.cursor_pos = 2;
  CHECK_EQ_I32(prism_windows_host_send_win32_ime_start(host), PRISM_OK, "traj[9a] WM_IME_STARTCOMPOSITION");
  CHECK_EQ_I32(prism_windows_host_send_win32_ime_composition(host, GCS_COMPSTR | GCS_CURSORPOS), PRISM_OK, "traj[9b] WM_IME_COMPOSITION");
  /* 10..12: Same-key Reorder 0->2 + scroll offscreen to 5000 + scroll back to 0 */
  CHECK_EQ_I32(prism_windows_host_send_workspace_action(host, PRISM_WORKSPACE_ACTION_REORDER_ROWS, 0, 2), PRISM_OK, "traj[10] reorder 0->2");
  CHECK_EQ_I32(prism_windows_host_send_workspace_action(host, PRISM_WORKSPACE_ACTION_SCROLL_TABLE_TO_ROW, 5000, 0), PRISM_OK, "traj[11] scroll 5000");
  CHECK_EQ_I32(prism_windows_host_send_workspace_action(host, PRISM_WORKSPACE_ACTION_SCROLL_TABLE_TO_ROW, 0, 0), PRISM_OK, "traj[12] scroll 0");
  /* 13..14: Commit Chinese "世界" via WM_IME_COMPOSITION(GCS_RESULTSTR) + 4-byte Emoji "🚀" via WM_CHAR surrogate pair */
  imm.result_str = u16_world;
  imm.result_len = 2;
  imm.comp_str = nullptr;
  imm.comp_len = 0;
  CHECK_EQ_I32(prism_windows_host_send_win32_ime_composition(host, GCS_RESULTSTR), PRISM_OK, "traj[13a] GCS_RESULTSTR 世界");
  CHECK_EQ_I32(prism_windows_host_send_win32_ime_end(host), PRISM_OK, "traj[13b] WM_IME_ENDCOMPOSITION");
  CHECK_EQ_I32(prism_windows_host_send_win32_char(host, 0xD83DU, 0), PRISM_OK, "traj[14a] WM_CHAR high surrogate 🚀");
  CHECK_EQ_I32(prism_windows_host_send_win32_char(host, 0xDE80U, 0), PRISM_OK, "traj[14b] WM_CHAR low surrogate 🚀");
  /* 15..19: Ctrl+A -> Ctrl+C -> End -> Ctrl+V -> Ctrl+Z via real Win32 CF_UNICODETEXT */
  CHECK_EQ_I32(prism_windows_host_send_win32_key_down(host, 'A', PRISM_MODIFIER_CTRL, 0), PRISM_OK, "traj[15] Ctrl+A");
  CHECK_EQ_I32(prism_windows_host_send_win32_key_down(host, 'C', PRISM_MODIFIER_CTRL, 0), PRISM_OK, "traj[16] Ctrl+C");
  CHECK_EQ_I32(prism_windows_host_send_win32_key_down(host, VK_END, 0, 0), PRISM_OK, "traj[17] End");
  CHECK_EQ_I32(prism_windows_host_send_win32_key_down(host, 'V', PRISM_MODIFIER_CTRL, 0), PRISM_OK, "traj[18] Ctrl+V");
  CHECK_EQ_I32(prism_windows_host_send_win32_key_down(host, 'Z', PRISM_MODIFIER_CTRL, 0), PRISM_OK, "traj[19] Ctrl+Z");
  /* 20..23: Open modal FocusTrap, Tab twice (trapped), Enter confirms */
  CHECK_EQ_I32(prism_windows_host_send_workspace_action(host, PRISM_WORKSPACE_ACTION_OPEN_MODAL, 0, 0), PRISM_OK, "traj[20] open modal");
  CHECK_EQ_I32(prism_windows_host_send_win32_key_down(host, VK_TAB, 0, 0), PRISM_OK, "traj[21] Tab 1");
  CHECK_EQ_I32(prism_windows_host_send_win32_key_down(host, VK_TAB, 0, 0), PRISM_OK, "traj[22] Tab 2");
  CHECK_EQ_I32(prism_windows_host_send_win32_key_down(host, VK_RETURN, 0, 0), PRISM_OK, "traj[23] Return");

  prism_workspace_snapshot_t snap;
  prism_interaction_state_t ist;
  CHECK_EQ_I32(prism_windows_host_query_workspace_snapshot(host, &snap), PRISM_OK, "query final snapshot");
  CHECK_EQ_I32(prism_windows_host_query_interaction_state(host, &ist), PRISM_OK, "query final interaction state");

  /* Field-by-field parity with VirtualHost, C11 Test 18, and macOS Test 20 */
  CHECK_EQ_I32(snap.valid, 1, "snapshot valid == 1");
  CHECK(std::fabs(snap.split_first_size - 220.0) < 0.01, "split_first_size == 220.0");
  CHECK_EQ_I32(snap.tree_visible_count, 24, "tree_visible_count == 24");
  CHECK_EQ_I32(snap.table_item_count, 100000, "table_item_count == 100000");
  CHECK(snap.table_mounted_count > 0 && snap.table_mounted_count <= 25, "100k table_mounted_count bounded <= 25");
  CHECK_EQ_I32(snap.table_pinned_count, 1, "table_pinned_count == 1");
  CHECK(std::fabs(snap.table_scroll_y - 0.0) < 0.01, "table_scroll_y == 0.0");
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

  /* Verify real Win32 CF_UNICODETEXT clipboard contents & host telemetry */
  uint16_t cb_buf[32];
  int32_t cb_len = 0;
  CHECK_EQ_I32(prism_windows_host_clipboard_read_utf16(host, cb_buf, 32, &cb_len), PRISM_OK, "read CF_UNICODETEXT");
  CHECK(u16_equals_units(cb_buf, cb_len, u16_expected_final, 9), "CF_UNICODETEXT == Hello世界🚀");

  prism_windows_host_stats_t st = prism_windows_host_get_stats(host);
  CHECK_EQ_I32(st.current_cursor_kind, snap.cursor_kind, "host cursor matches snapshot");
  CHECK_EQ_I32(st.hcursor_matches_kind, 1, "HCURSOR matches cursor kind");
  CHECK(st.dw_caret_rect_calls > 0 && st.dw_selection_rects_calls > 0, "DirectWrite caret & selection queries ran");
  CHECK(st.clipboard_write_calls >= 1 && st.clipboard_read_calls >= 1, "CF_UNICODETEXT write/read ran");
  CHECK(imm.get_ctx_calls == imm.rel_ctx_calls && imm.get_ctx_calls >= 4, "ImmGetContext/ImmReleaseContext paired");
  CHECK(imm.set_cand_calls >= 2, "ImmSetCandidateWindow called during composition & updates");
  CHECK_EQ_I32(st.decode_errors + st.raster_errors + st.wrong_handle_callbacks, 0, "0 errors");

  /* Strict zero-leak teardown */
  prism_session_diagnostics_t final_diag;
  prism_windows_host_stats_t final_stats;
  std::memset(&final_diag, 0, sizeof(final_diag));
  std::memset(&final_stats, 0, sizeof(final_stats));
  size_t leaked = prism_windows_host_destroy(host, &final_diag, &final_stats);
  CHECK_EQ_I32(static_cast<int32_t>(leaked), 0, "parity pool leaked 0");
  CHECK_EQ_I32(final_diag.delta_clean, 1, "delta_clean == 1");
  CHECK_EQ_I32(final_diag.layout_clean, 1, "layout_clean == 1");
  CHECK_EQ_I32(final_diag.scene_strictly_clean, 1, "scene_strictly_clean == 1");
  CHECK_EQ_I32(final_diag.router_strictly_clean, 1, "router_strictly_clean == 1");
  CHECK_EQ_I32(final_diag.focus_clean, 1, "focus_clean == 1");
  CHECK_EQ_I32(final_diag.registered_editors, 0, "registered_editors == 0");
  CHECK_EQ_I32(final_diag.registered_node_cursors, 0, "registered_node_cursors == 0");
  CHECK_EQ_I32(final_diag.is_window_strictly_clean, 1, "is_window_strictly_clean == 1");
  CHECK_EQ_I32(final_diag.is_strictly_clean, 1, "is_strictly_clean == 1");
  CHECK_EQ_I32(final_stats.dw_live_count, 0, "dw_live_count == 0");
  CHECK_EQ_I32(final_stats.dw_alloc_count, final_stats.dw_release_count, "dw_alloc == dw_release");
  CHECK_EQ_I32(final_stats.dw_nonzero_final_release_count, 0, "all IUnknown::Release == 0");
  CHECK_EQ_I32(final_stats.pool_active_count, 0, "pool_active_count == 0");
  CHECK_EQ_I32(final_stats.pool_violation_count, 0, "pool_violation_count == 0");

  std::printf(
      "  [ok] m03_1_workspace_deterministic_replay_parity (mounted=%d, scopes=%d, layout=%d, scene=%d, shaped=%d, os_clip=%d, dw_live=%d)\n",
      snap.table_mounted_count,
      snap.active_scopes,
      snap.active_layout_nodes,
      snap.active_scene_nodes,
      snap.active_shaped_texts,
      final_stats.win32_clipboard_os_ops,
      final_stats.dw_live_count);
}

/* ---- Test 20 & 21 (M-03.1, R-06): IMM32 underline pixels, physical DPI candidate coords, reorder/offscreen, Emoji/CF_UNICODETEXT/Ctrl+Z ---- */

static void test_m03_1_ime_pixels_scroll_dpi_reorder_offscreen_emoji_clipboard_undo(
    prism_windows_backend_t requested_backend,
    const char *label) {
  g_tests_run += 1;

  prism_windows_host_config_t cfg = prism_windows_host_default_config(PRISM_APP_KIND_WORKSPACE);
  cfg.logical_width = 960.0;
  cfg.logical_height = 600.0;
  cfg.scale_factor = 1.0;
  cfg.requested_backend = requested_backend;

  prism_windows_host_t *host = prism_windows_host_create(&cfg);
  CHECK(host != nullptr, "create Windows workspace host for IME pixel/DPI test");

  test_imm_harness imm;
  std::memset(&imm, 0, sizeof(imm));
  prism_win_imm_ops_t imm_ops = make_test_imm_ops(&imm);
  CHECK_EQ_I32(prism_windows_host_set_imm_ops(host, &imm_ops), PRISM_OK, "install injectable IMM32 ops");
  CHECK_EQ_I32(prism_windows_host_render_frame(host), PRISM_OK, "initial render ok");

  const uint16_t u16_marked[4] = {0x4E2DU, 0x6587U, 0x62FCU, 0x97F3U}; /* 中文拼音 */
  const uint16_t u16_world[2] = {0x4E16U, 0x754CU};                   /* 世界 */
  const uint16_t u16_ext[4] = {0xD83CU, 0xDF89U, 0x6D4BU, 0x8BD5U};   /* 🎉测试 */
  const uint16_t u16_hello_world[7] = {'H', 'e', 'l', 'l', 'o', 0x4E16U, 0x754CU};
  const uint16_t u16_hello_world_rocket[9] = {
      'H', 'e', 'l', 'l', 'o', 0x4E16U, 0x754CU, 0xD83DU, 0xDE80U};
  const uint16_t u16_hello_world_rocket_x2[18] = {
      'H', 'e', 'l', 'l', 'o', 0x4E16U, 0x754CU, 0xD83DU, 0xDE80U,
      'H', 'e', 'l', 'l', 'o', 0x4E16U, 0x754CU, 0xD83DU, 0xDE80U};
  const uint16_t u16_hello_world_rocket_ext[13] = {
      'H', 'e', 'l', 'l', 'o', 0x4E16U, 0x754CU, 0xD83DU, 0xDE80U,
      0xD83CU, 0xDF89U, 0x6D4BU, 0x8BD5U};

  CHECK_EQ_I32(prism_windows_host_send_workspace_action(host, PRISM_WORKSPACE_ACTION_FOCUS_EDITOR, 0, 0), PRISM_OK, "focus row 0");
  CHECK_EQ_I32(prism_windows_host_send_win32_key_down(host, VK_END, 0, 0), PRISM_OK, "End key");

  /* Snapshot 1.0x offscreen D2D/WARP backing pixels BEFORE IME composition */
  int32_t pw1 = 0, ph1 = 0;
  prism_windows_host_get_physical_size(host, &pw1, &ph1);
  CHECK_EQ_I32(pw1, 960, "1.0x phys_w == 960");
  CHECK_EQ_I32(ph1, 600, "1.0x phys_h == 600");
  size_t bytes1 = static_cast<size_t>(pw1) * static_cast<size_t>(ph1) * 4U;
  uint8_t *px_before = static_cast<uint8_t *>(std::malloc(bytes1));
  uint8_t *px_marked = static_cast<uint8_t *>(std::malloc(bytes1));
  CHECK(px_before != nullptr && px_marked != nullptr, "alloc 1.0x pixel buffers");
  CHECK_EQ_I32(prism_windows_host_read_pixels(host, px_before, bytes1), PRISM_OK, "read px_before");

  /* 1. Drive genuine SendMessageW(WM_IME_STARTCOMPOSITION / WM_IME_COMPOSITION) -> "中文拼音", cursor=2 */
  imm.comp_str = u16_marked;
  imm.comp_len = 4;
  imm.cursor_pos = 2;
  CHECK_EQ_I32(prism_windows_host_send_win32_ime_start(host), PRISM_OK, "WM_IME_STARTCOMPOSITION");
  CHECK_EQ_I32(prism_windows_host_send_win32_ime_composition(host, GCS_COMPSTR | GCS_CURSORPOS), PRISM_OK, "WM_IME_COMPOSITION");

  prism_workspace_snapshot_t snap;
  prism_interaction_state_t ist;
  CHECK_EQ_I32(prism_windows_host_query_workspace_snapshot(host, &snap), PRISM_OK, "snap during IMM32 comp");
  CHECK_EQ_I32(prism_windows_host_query_interaction_state(host, &ist), PRISM_OK, "ist during IMM32 comp");
  CHECK_EQ_I32(snap.editor_has_marked, 1, "editor_has_marked == 1");
  CHECK(snap.editor_visible_ime_underlines >= 1, "visible IME underline >= 1");
  CHECK(u16_equals_units(snap.editor_marked_utf16, snap.editor_marked_utf16_len, u16_marked, 4), "marked == 中文拼音");
  CHECK_EQ_I32(ist.has_marked_text, 1, "ist has_marked_text == 1");
  CHECK_EQ_I32(ist.marked_start, 5, "marked_start == 5");
  CHECK_EQ_I32(ist.marked_len, 4, "marked_len == 4");
  CHECK_EQ_I32(ist.selected_start, 7, "cursor_pos=2 -> selected_start == 7");
  CHECK_EQ_I32(ist.ime_candidate_valid, 1, "ime_candidate_valid == 1");

  /* Verify ZERO DirectWrite reshapes during IME queries & exact 1.0x CANDIDATEFORM client coordinates */
  prism_windows_host_stats_t st_q0 = prism_windows_host_get_stats(host);
  prism_ime_rect_result_t world_marked;
  CHECK_EQ_I32(prism_windows_host_query_ime_rect_for_range(host, 5, 4, &world_marked), PRISM_OK, "world [5,4)");
  CHECK(world_marked.valid == 1 && world_marked.world_rect.width > 20.0, "world marked rect positive width");
  prism_ime_substring_result_t sub_res;
  uint16_t sub_buf[16];
  CHECK_EQ_I32(prism_windows_host_query_ime_substring(host, 5, 4, &sub_res, sub_buf, 16), PRISM_OK, "query ime substring");
  CHECK(sub_res.valid == 1 && u16_equals_units(sub_buf, sub_res.utf16_len, u16_marked, 4), "ime substring == 中文拼音");
  prism_windows_host_stats_t st_q1 = prism_windows_host_get_stats(host);
  CHECK_EQ_I32(st_q1.dw_measure_calls, st_q0.dw_measure_calls, "ZERO DirectWrite reshapes during IME queries at 1.0x");

  prism_win_imm_candidate_record_t cand_1x;
  CHECK_EQ_I32(prism_windows_host_get_last_ime_candidate(host, &cand_1x), PRISM_OK, "get 1.0x candidate");
  CHECK_EQ_I32(cand_1x.valid, 1, "1.0x candidate valid");
  CHECK_EQ_I32(cand_1x.style, static_cast<int32_t>(CFS_EXCLUDE), "candidate style == CFS_EXCLUDE");
  int32_t exp_1x_x = static_cast<int32_t>(std::llround(ist.ime_candidate_rect.x * 1.0));
  int32_t exp_1x_y = static_cast<int32_t>(std::llround((ist.ime_candidate_rect.y + ist.ime_candidate_rect.height) * 1.0));
  CHECK(std::abs(cand_1x.pt_x - exp_1x_x) <= 1 && std::abs(cand_1x.pt_y - exp_1x_y) <= 1,
        "1.0x ImmSetCandidateWindow physical client coords match world_rect * 1.0");
  CHECK_EQ_I32(static_cast<int32_t>(imm.last_cand.ptCurrentPos.x), cand_1x.pt_x, "harness captured exact ptCurrentPos.x");
  CHECK_EQ_I32(static_cast<int32_t>(imm.last_cand.ptCurrentPos.y), cand_1x.pt_y, "harness captured exact ptCurrentPos.y");

  /* Offscreen pixel readback: prove (37,99,235) IME underline is genuinely drawn in D2D/WARP backing */
  CHECK_EQ_I32(prism_windows_host_read_pixels(host, px_marked, bytes1), PRISM_OK, "read px_marked");
  int32_t ul_x0 = static_cast<int32_t>(std::floor(world_marked.world_rect.x));
  int32_t ul_x1 = static_cast<int32_t>(std::ceil(world_marked.world_rect.x + world_marked.world_rect.width));
  int32_t ul_y0 = static_cast<int32_t>(std::floor(world_marked.world_rect.y + world_marked.world_rect.height - 2.5));
  int32_t ul_y1 = static_cast<int32_t>(std::ceil(world_marked.world_rect.y + world_marked.world_rect.height + 0.5));
  int32_t blue_before = count_color_near_pixels(px_before, pw1, ph1, ul_x0, ul_y0, ul_x1, ul_y1, 37, 99, 235, 3);
  int32_t blue_marked = count_color_near_pixels(px_marked, pw1, ph1, ul_x0, ul_y0, ul_x1, ul_y1, 37, 99, 235, 3);
  int32_t diff_ul = count_differing_pixels(px_before, px_marked, pw1, ph1, ul_x0, ul_y0, ul_x1, ul_y1);
  CHECK_EQ_I32(blue_before, 0, "0 IME underline pixels before WM_IME_COMPOSITION");
  CHECK(blue_marked >= 20, "genuine (37,99,235) IME underline rendered in offscreen D2D/WARP backing");
  CHECK(diff_ul >= 20, "deterministic non-zero pixel diff in IME underline strip");

  /* 2. Scroll nested table down +10px via genuine WM_MOUSEWHEEL -> candidate & underline move -10px with 0 reshapes on query */
  CHECK_EQ_I32(prism_windows_host_send_win32_mouse_wheel(host, 400.0, 200.0, 0.0, 10.0, 0), PRISM_OK, "WM_MOUSEWHEEL +10px");
  st_q0 = prism_windows_host_get_stats(host);
  prism_ime_rect_result_t world_scrolled;
  CHECK_EQ_I32(prism_windows_host_query_ime_rect_for_range(host, 5, 4, &world_scrolled), PRISM_OK, "world after +10 scroll");
  st_q1 = prism_windows_host_get_stats(host);
  CHECK_EQ_I32(st_q1.dw_measure_calls, st_q0.dw_measure_calls, "ZERO DirectWrite reshapes during post-scroll IME query");
  CHECK(std::fabs((world_marked.world_rect.y - world_scrolled.world_rect.y) - 10.0) < 0.05,
        "world IME rect shifted up -10px on wheel scroll");
  prism_win_imm_candidate_record_t cand_scroll;
  CHECK_EQ_I32(prism_windows_host_get_last_ime_candidate(host, &cand_scroll), PRISM_OK, "get post-scroll candidate");
  CHECK(std::abs((cand_1x.pt_y - cand_scroll.pt_y) - 10) <= 1,
        "ImmSetCandidateWindow Y shifted up -10 physical px on +10px wheel scroll");

  CHECK_EQ_I32(prism_windows_host_read_pixels(host, px_marked, bytes1), PRISM_OK, "read px after scroll");
  int32_t blue_scrolled = count_color_near_pixels(
      px_marked, pw1, ph1, ul_x0, ul_y0 - 10, ul_x1, ul_y1 - 10, 37, 99, 235, 3);
  CHECK(blue_scrolled >= 20, "IME underline pixels shifted up -10px in offscreen backing");
  std::free(px_before);
  std::free(px_marked);
  px_before = nullptr;
  px_marked = nullptr;

  /* 3. Per-Monitor DPI v2 hot-switch 1.0x -> 1.5x -> 2.0x via genuine WM_DPICHANGED */
  CHECK_EQ_I32(prism_windows_host_trigger_dpi_changed(host, 1.5), PRISM_OK, "WM_DPICHANGED -> 1.5x");
  CHECK(std::fabs(prism_windows_host_get_scale_factor(host) - 1.5) < 1e-6, "scale == 1.5");
  CHECK_EQ_I32(prism_windows_host_query_interaction_state(host, &ist), PRISM_OK, "ist at 1.5x");
  prism_win_imm_candidate_record_t cand_15x;
  CHECK_EQ_I32(prism_windows_host_get_last_ime_candidate(host, &cand_15x), PRISM_OK, "get 1.5x candidate");
  int32_t exp_15x_x = static_cast<int32_t>(std::llround(ist.ime_candidate_rect.x * 1.5));
  int32_t exp_15x_y = static_cast<int32_t>(std::llround((ist.ime_candidate_rect.y + ist.ime_candidate_rect.height) * 1.5));
  CHECK(std::abs(cand_15x.pt_x - exp_15x_x) <= 2 && std::abs(cand_15x.pt_y - exp_15x_y) <= 2,
        "1.5x ImmSetCandidateWindow physical coords scale accurately with DPI");

  CHECK_EQ_I32(prism_windows_host_trigger_dpi_changed(host, 2.0), PRISM_OK, "WM_DPICHANGED -> 2.0x");
  CHECK(std::fabs(prism_windows_host_get_scale_factor(host) - 2.0) < 1e-6, "scale == 2.0");
  int32_t pw2 = 0, ph2 = 0;
  prism_windows_host_get_physical_size(host, &pw2, &ph2);
  CHECK_EQ_I32(pw2, 1920, "2.0x phys_w == 1920");
  CHECK_EQ_I32(ph2, 1200, "2.0x phys_h == 1200");

  st_q0 = prism_windows_host_get_stats(host);
  prism_ime_rect_result_t world_marked_2x;
  CHECK_EQ_I32(prism_windows_host_query_ime_rect_for_range(host, 5, 4, &world_marked_2x), PRISM_OK, "world [5,4) at 2.0x");
  CHECK_EQ_I32(prism_windows_host_query_interaction_state(host, &ist), PRISM_OK, "ist at 2.0x");
  st_q1 = prism_windows_host_get_stats(host);
  CHECK_EQ_I32(st_q1.dw_measure_calls, st_q0.dw_measure_calls, "ZERO DirectWrite reshapes during 2.0x IME query");

  prism_win_imm_candidate_record_t cand_2x;
  CHECK_EQ_I32(prism_windows_host_get_last_ime_candidate(host, &cand_2x), PRISM_OK, "get 2.0x candidate");
  int32_t exp_2x_x = static_cast<int32_t>(std::llround(ist.ime_candidate_rect.x * 2.0));
  int32_t exp_2x_y = static_cast<int32_t>(std::llround((ist.ime_candidate_rect.y + ist.ime_candidate_rect.height) * 2.0));
  CHECK(std::abs(cand_2x.pt_x - exp_2x_x) <= 2 && std::abs(cand_2x.pt_y - exp_2x_y) <= 2,
        "2.0x ImmSetCandidateWindow physical coords scale accurately (2.0x)");

  size_t bytes2 = static_cast<size_t>(pw2) * static_cast<size_t>(ph2) * 4U;
  uint8_t *px_2x = static_cast<uint8_t *>(std::malloc(bytes2));
  CHECK(px_2x != nullptr, "alloc 2.0x pixel buffer");
  CHECK_EQ_I32(prism_windows_host_read_pixels(host, px_2x, bytes2), PRISM_OK, "read 2.0x pixels");
  int32_t ul2_x0 = static_cast<int32_t>(std::floor(world_marked_2x.world_rect.x * 2.0));
  int32_t ul2_x1 = static_cast<int32_t>(std::ceil((world_marked_2x.world_rect.x + world_marked_2x.world_rect.width) * 2.0));
  int32_t ul2_y0 = static_cast<int32_t>(std::floor((world_marked_2x.world_rect.y + world_marked_2x.world_rect.height - 2.5) * 2.0));
  int32_t ul2_y1 = static_cast<int32_t>(std::ceil((world_marked_2x.world_rect.y + world_marked_2x.world_rect.height + 0.5) * 2.0));
  int32_t blue_2x = count_color_near_pixels(px_2x, pw2, ph2, ul2_x0, ul2_y0, ul2_x1, ul2_y1, 37, 99, 235, 3);
  CHECK(blue_2x >= 60, "2.0x backing renders scaled IME underline (>= 60 physical px)");
  std::free(px_2x);
  px_2x = nullptr;

  /* Additional +6px scroll at 2.0x shifts physical candidate Y by -12 physical px */
  CHECK_EQ_I32(prism_windows_host_send_win32_mouse_wheel(host, 400.0, 200.0, 0.0, 6.0, 0), PRISM_OK, "2.0x wheel +6px");
  prism_win_imm_candidate_record_t cand_2x_s2;
  CHECK_EQ_I32(prism_windows_host_get_last_ime_candidate(host, &cand_2x_s2), PRISM_OK, "get 2.0x post-scroll candidate");
  CHECK(std::abs((cand_2x.pt_y - cand_2x_s2.pt_y) - 12) <= 1,
        "2.0x ImmSetCandidateWindow Y shifted -12 physical px on +6 logical px scroll");

  /* Scroll back to 0 and return to 1.0x */
  CHECK_EQ_I32(prism_windows_host_send_win32_mouse_wheel(host, 400.0, 200.0, 0.0, -16.0, 0), PRISM_OK, "wheel back -16px");
  CHECK_EQ_I32(prism_windows_host_trigger_dpi_changed(host, 1.0), PRISM_OK, "WM_DPICHANGED back to 1.0x");
  CHECK_EQ_I32(prism_windows_host_query_workspace_snapshot(host, &snap), PRISM_OK, "snap scroll 0");
  CHECK(std::fabs(snap.table_scroll_y) < 0.05, "table_scroll_y == 0.0");

  /* 4. Same-key Reorder (0 -> 2) & far-offscreen scroll (row 5000 -> 0) during active IMM32 composition */
  prism_win_imm_candidate_record_t cand_pre_reorder;
  CHECK_EQ_I32(prism_windows_host_get_last_ime_candidate(host, &cand_pre_reorder), PRISM_OK, "pre-reorder cand");

  CHECK_EQ_I32(prism_windows_host_send_workspace_action(host, PRISM_WORKSPACE_ACTION_REORDER_ROWS, 0, 2), PRISM_OK, "reorder 0->2");
  CHECK_EQ_I32(prism_windows_host_query_workspace_snapshot(host, &snap), PRISM_OK, "snap post reorder");
  CHECK_EQ_I32(snap.active_row_key, 0, "active_row_key == 0");
  CHECK_EQ_I32(snap.active_row_index, 2, "active_row_index == 2");
  CHECK_EQ_I32(snap.active_row_mount_count, 1, "zero unmount on reorder");
  CHECK_EQ_I32(snap.editor_has_marked, 1, "composition alive on reorder");
  CHECK(u16_equals_units(snap.editor_marked_utf16, snap.editor_marked_utf16_len, u16_marked, 4), "marked text intact on reorder");
  CHECK(u16_equals_ascii(snap.focused_key_utf16, snap.focused_key_utf16_len, "editor-row-0"), "focus kept on editor-row-0");

  prism_win_imm_candidate_record_t cand_post_reorder;
  CHECK_EQ_I32(prism_windows_host_get_last_ime_candidate(host, &cand_post_reorder), PRISM_OK, "post-reorder cand");
  CHECK(std::abs((cand_post_reorder.pt_y - cand_pre_reorder.pt_y) - 72) <= 1,
        "ImmSetCandidateWindow Y shifted down +72px (2 rows * 36px) after reorder");

  CHECK_EQ_I32(prism_windows_host_send_workspace_action(host, PRISM_WORKSPACE_ACTION_SCROLL_TABLE_TO_ROW, 5000, 0), PRISM_OK, "scroll offscreen 5000");
  CHECK_EQ_I32(prism_windows_host_query_workspace_snapshot(host, &snap), PRISM_OK, "snap offscreen");
  CHECK(snap.table_scroll_y >= 179000.0, "scrolled offscreen >= 179000");
  CHECK(snap.table_mounted_count <= 25, "100k offscreen mounted <= 25");
  CHECK_EQ_I32(snap.table_pinned_count, 1, "active row pinned offscreen");
  CHECK_EQ_I32(snap.active_row_mount_count, 1, "zero unmount offscreen");
  CHECK(snap.active_scopes < 950 && snap.active_layout_nodes < 380 &&
            snap.active_scene_nodes < 430 && snap.active_shaped_texts < 130,
        "100k offscreen resource counts bounded");
  CHECK_EQ_I32(snap.editor_has_marked, 1, "composition alive offscreen");
  CHECK(u16_equals_units(snap.editor_marked_utf16, snap.editor_marked_utf16_len, u16_marked, 4), "marked text intact offscreen");
  CHECK(u16_equals_ascii(snap.focused_key_utf16, snap.focused_key_utf16_len, "editor-row-0"), "focus intact offscreen");

  CHECK_EQ_I32(prism_windows_host_send_workspace_action(host, PRISM_WORKSPACE_ACTION_SCROLL_TABLE_TO_ROW, 0, 0), PRISM_OK, "scroll back 0");
  CHECK_EQ_I32(prism_windows_host_query_workspace_snapshot(host, &snap), PRISM_OK, "snap returned");
  CHECK(std::fabs(snap.table_scroll_y) < 0.05, "returned to scroll_y == 0");
  CHECK_EQ_I32(snap.active_row_mount_count, 1, "still mount_count == 1 after scroll return");
  CHECK_EQ_I32(snap.editor_has_marked, 1, "composition intact after return");
  CHECK(u16_equals_units(snap.editor_marked_utf16, snap.editor_marked_utf16_len, u16_marked, 4), "marked intact after return");

  /* 5. Commit Chinese "世界" via WM_IME_COMPOSITION(GCS_RESULTSTR) -> verify underline erased in backing */
  prism_ime_rect_result_t world_row2_marked;
  CHECK_EQ_I32(prism_windows_host_query_ime_rect_for_range(host, 5, 4, &world_row2_marked), PRISM_OK, "row2 world marked rect");
  imm.result_str = u16_world;
  imm.result_len = 2;
  imm.comp_str = nullptr;
  imm.comp_len = 0;
  CHECK_EQ_I32(prism_windows_host_send_win32_ime_composition(host, GCS_RESULTSTR), PRISM_OK, "commit 世界 via GCS_RESULTSTR");
  CHECK_EQ_I32(prism_windows_host_send_win32_ime_end(host), PRISM_OK, "WM_IME_ENDCOMPOSITION");
  CHECK_EQ_I32(prism_windows_host_query_workspace_snapshot(host, &snap), PRISM_OK, "snap after commit");
  CHECK_EQ_I32(snap.editor_has_marked, 0, "has_marked == 0 after commit");
  CHECK_EQ_I32(snap.editor_visible_ime_underlines, 0, "0 visible underlines after commit");
  CHECK(u16_equals_units(snap.editor_text_utf16, snap.editor_text_utf16_len, u16_hello_world, 7), "text == Hello世界");

  uint8_t *px_commit = static_cast<uint8_t *>(std::malloc(bytes1));
  CHECK(px_commit != nullptr, "alloc commit pixel buffer");
  CHECK_EQ_I32(prism_windows_host_read_pixels(host, px_commit, bytes1), PRISM_OK, "read px after commit");
  int32_t blue_after_commit = count_color_near_pixels(
      px_commit,
      pw1,
      ph1,
      static_cast<int32_t>(std::floor(world_row2_marked.world_rect.x)),
      static_cast<int32_t>(std::floor(world_row2_marked.world_rect.y + world_row2_marked.world_rect.height - 2.5)),
      static_cast<int32_t>(std::ceil(world_row2_marked.world_rect.x + world_row2_marked.world_rect.width)),
      static_cast<int32_t>(std::ceil(world_row2_marked.world_rect.y + world_row2_marked.world_rect.height + 0.5)),
      37,
      99,
      235,
      3);
  CHECK_EQ_I32(blue_after_commit, 0, "IME underline cleanly erased from backing after commit");
  std::free(px_commit);
  px_commit = nullptr;

  /* 6. Insert 4-byte Emoji "🚀" via surrogate WM_CHAR + Left/Right non-split + CF_UNICODETEXT + Ctrl+Z */
  CHECK_EQ_I32(prism_windows_host_send_win32_char(host, 0xD83DU, 0), PRISM_OK, "WM_CHAR high 🚀");
  CHECK_EQ_I32(prism_windows_host_send_win32_char(host, 0xDE80U, 0), PRISM_OK, "WM_CHAR low 🚀");
  CHECK_EQ_I32(prism_windows_host_query_workspace_snapshot(host, &snap), PRISM_OK, "snap after 🚀");
  CHECK(u16_equals_units(snap.editor_text_utf16, snap.editor_text_utf16_len, u16_hello_world_rocket, 9), "text == Hello世界🚀");
  CHECK_EQ_I32(snap.editor_sel_start, 9, "caret at 9");

  CHECK_EQ_I32(prism_windows_host_send_win32_key_down(host, VK_LEFT, 0, 0), PRISM_OK, "Left across 🚀");
  CHECK_EQ_I32(prism_windows_host_query_interaction_state(host, &ist), PRISM_OK, "ist after Left");
  CHECK_EQ_I32(ist.selected_start, 7, "Left jumped whole Emoji surrogate pair 9 -> 7");
  CHECK_EQ_I32(prism_windows_host_send_win32_key_down(host, VK_RIGHT, 0, 0), PRISM_OK, "Right across 🚀");
  CHECK_EQ_I32(prism_windows_host_query_interaction_state(host, &ist), PRISM_OK, "ist after Right");
  CHECK_EQ_I32(ist.selected_start, 9, "Right jumped whole Emoji surrogate pair 7 -> 9");

  /* Ctrl+A -> Ctrl+C -> End -> Ctrl+V -> Ctrl+Z -> external CF_UNICODETEXT -> Ctrl+V -> Ctrl+Z */
  CHECK_EQ_I32(prism_windows_host_send_win32_key_down(host, 'A', PRISM_MODIFIER_CTRL, 0), PRISM_OK, "Ctrl+A");
  CHECK_EQ_I32(prism_windows_host_send_win32_key_down(host, 'C', PRISM_MODIFIER_CTRL, 0), PRISM_OK, "Ctrl+C");
  uint16_t cb_buf[32];
  int32_t cb_len = 0;
  CHECK_EQ_I32(prism_windows_host_clipboard_read_utf16(host, cb_buf, 32, &cb_len), PRISM_OK, "read CF_UNICODETEXT");
  CHECK(u16_equals_units(cb_buf, cb_len, u16_hello_world_rocket, 9), "CF_UNICODETEXT holds Hello世界🚀");

  CHECK_EQ_I32(prism_windows_host_send_win32_key_down(host, VK_END, 0, 0), PRISM_OK, "End");
  CHECK_EQ_I32(prism_windows_host_send_win32_key_down(host, 'V', PRISM_MODIFIER_CTRL, 0), PRISM_OK, "Ctrl+V");
  CHECK_EQ_I32(prism_windows_host_query_workspace_snapshot(host, &snap), PRISM_OK, "snap after Ctrl+V");
  CHECK(u16_equals_units(snap.editor_text_utf16, snap.editor_text_utf16_len, u16_hello_world_rocket_x2, 18), "Ctrl+V duplicated text");

  CHECK_EQ_I32(prism_windows_host_send_win32_key_down(host, 'Z', PRISM_MODIFIER_CTRL, 0), PRISM_OK, "Ctrl+Z 1");
  CHECK_EQ_I32(prism_windows_host_query_workspace_snapshot(host, &snap), PRISM_OK, "snap after Ctrl+Z 1");
  CHECK(u16_equals_units(snap.editor_text_utf16, snap.editor_text_utf16_len, u16_hello_world_rocket, 9), "Ctrl+Z restored Hello世界🚀");

  CHECK_EQ_I32(prism_windows_host_clipboard_write_utf16(host, u16_ext, 4), PRISM_OK, "write external 🎉测试");
  CHECK_EQ_I32(prism_windows_host_send_win32_key_down(host, 'V', PRISM_MODIFIER_CTRL, 0), PRISM_OK, "Ctrl+V external");
  CHECK_EQ_I32(prism_windows_host_query_workspace_snapshot(host, &snap), PRISM_OK, "snap after external Ctrl+V");
  CHECK(u16_equals_units(snap.editor_text_utf16, snap.editor_text_utf16_len, u16_hello_world_rocket_ext, 13), "Ctrl+V pasted 🎉测试");
  CHECK_EQ_I32(prism_windows_host_send_win32_key_down(host, 'Z', PRISM_MODIFIER_CTRL, 0), PRISM_OK, "Ctrl+Z 2");
  CHECK_EQ_I32(prism_windows_host_query_workspace_snapshot(host, &snap), PRISM_OK, "snap after Ctrl+Z 2");
  CHECK(u16_equals_units(snap.editor_text_utf16, snap.editor_text_utf16_len, u16_hello_world_rocket, 9), "Ctrl+Z restored Hello世界🚀 again");

  /* Strict zero-leak teardown */
  prism_session_diagnostics_t final_diag;
  prism_windows_host_stats_t final_stats;
  std::memset(&final_diag, 0, sizeof(final_diag));
  std::memset(&final_stats, 0, sizeof(final_stats));
  size_t leaked = prism_windows_host_destroy(host, &final_diag, &final_stats);
  CHECK_EQ_I32(static_cast<int32_t>(leaked), 0, "IME pixel test pool leaked 0");
  CHECK_EQ_I32(final_diag.is_strictly_clean, 1, "IME pixel test strictly clean");
  CHECK_EQ_I32(final_diag.focus_clean, 1, "focus_clean == 1");
  CHECK_EQ_I32(final_diag.registered_editors, 0, "registered_editors == 0");
  CHECK_EQ_I32(final_stats.dw_live_count, 0, "dw_live_count == 0");
  CHECK_EQ_I32(final_stats.dw_alloc_count, final_stats.dw_release_count, "dw_alloc == dw_release");
  CHECK_EQ_I32(final_stats.dw_nonzero_final_release_count, 0, "all IUnknown::Release == 0");
  CHECK_EQ_I32(final_stats.pool_violation_count, 0, "pool_violation_count == 0");
  CHECK(imm.get_ctx_calls == imm.rel_ctx_calls && imm.set_cand_calls >= 6, "IMM32 ctx paired & cand updates >= 6");

  std::printf(
      "  [ok] m03_1_ime_pixels_scroll_dpi_reorder_offscreen_emoji_clipboard_undo [%s] "
      "(ul_1x=%d, ul_scroll=%d, ul_2x=%d, cand_updates=%d, os_clip=%d, dw_live=%d)\n",
      label,
      blue_marked,
      blue_scrolled,
      blue_2x,
      final_stats.ime_candidate_updates,
      final_stats.win32_clipboard_os_ops,
      final_stats.dw_live_count);
}

/* ---- Test 22 (M-03.1): 4K (3840x2160) CaretBlinkTick micro-damage < 1000 px^2 & 0 DirectWrite reshapes ---- */

static void test_m03_1_4k_caret_blink_micro_damage_and_zero_remeasure(void) {
  g_tests_run += 1;

  prism_windows_host_config_t cfg = prism_windows_host_default_config(PRISM_APP_KIND_WORKSPACE);
  cfg.logical_width = 3840.0;
  cfg.logical_height = 2160.0;
  cfg.scale_factor = 1.0;
  cfg.requested_backend = PRISM_WINDOWS_BACKEND_D3D11_WARP;

  prism_windows_host_t *host = prism_windows_host_create(&cfg);
  CHECK(host != nullptr, "create 4K (3840x2160) Windows workspace host");
  CHECK_EQ_I32(prism_windows_host_render_frame(host), PRISM_OK, "4K frame 0 ok");

  int32_t pw = 0, ph = 0;
  prism_windows_host_get_physical_size(host, &pw, &ph);
  CHECK_EQ_I32(pw, 3840, "4K phys_width == 3840");
  CHECK_EQ_I32(ph, 2160, "4K phys_height == 2160");

  CHECK_EQ_I32(prism_windows_host_send_workspace_action(host, PRISM_WORKSPACE_ACTION_FOCUS_EDITOR, 0, 0), PRISM_OK, "focus row 0 in 4K");
  prism_workspace_snapshot_t snap;
  prism_interaction_state_t ist;
  CHECK_EQ_I32(prism_windows_host_query_workspace_snapshot(host, &snap), PRISM_OK, "4K snap focused");
  CHECK_EQ_I32(snap.editor_caret_visible, 1, "caret initially visible");
  CHECK_EQ_I32(prism_windows_host_query_interaction_state(host, &ist), PRISM_OK, "4K interaction state");
  CHECK_EQ_I32(ist.ime_candidate_valid, 1, "4K caret rect valid");

  /* Idle frame on 4K must be skipped as no-op */
  prism_windows_host_stats_t st_idle_before = prism_windows_host_get_stats(host);
  prism_host_event_t ev_idle = prism_event_idle_tick();
  CHECK_EQ_I32(prism_windows_host_dispatch_event(host, &ev_idle), PRISM_OK, "4K idle tick ok");
  prism_windows_host_stats_t st_idle_after = prism_windows_host_get_stats(host);
  CHECK_EQ_I32(st_idle_after.skipped_noop_frames, st_idle_before.skipped_noop_frames + 1, "4K idle skipped as noop");
  CHECK_EQ_I32(st_idle_after.dw_measure_calls, st_idle_before.dw_measure_calls, "4K idle 0 DirectWrite measures");

  int32_t dw_measures_before = st_idle_after.dw_measure_calls;
  int32_t dw_allocs_before = st_idle_after.dw_alloc_count;
  int32_t draws_before = st_idle_after.backing_draw_count;

  /* Blink OFF on 4K */
  CHECK_EQ_I32(prism_windows_host_send_caret_blink_tick(host), PRISM_OK, "4K CaretBlinkTick OFF");
  prism_frame_stats_t fstats_off;
  CHECK_EQ_I32(prism_windows_host_get_frame_stats(host, &fstats_off), PRISM_OK, "4K blink OFF frame stats");
  prism_windows_host_stats_t st_off = prism_windows_host_get_stats(host);
  CHECK_EQ_I32(prism_windows_host_query_workspace_snapshot(host, &snap), PRISM_OK, "4K snap blink OFF");
  CHECK_EQ_I32(snap.editor_caret_visible, 0, "4K caret invisible after blink OFF");
  CHECK_EQ_I32(fstats_off.layout_patches, 0, "4K blink OFF 0 layout patches");
  CHECK_EQ_I32(fstats_off.text_measure_calls, 0, "4K blink OFF 0 text_measure_calls");
  CHECK_EQ_I32(st_off.dw_measure_calls, dw_measures_before, "4K blink OFF 0 DirectWrite measure_calls");
  CHECK_EQ_I32(st_off.dw_alloc_count, dw_allocs_before, "4K blink OFF 0 DirectWrite allocs");
  CHECK_EQ_I32(fstats_off.damage_rect_count, 1, "4K blink OFF 1 damage rect");
  CHECK(fstats_off.damage_area > 0.0 && fstats_off.damage_area < 1000.0, "4K blink OFF stats damage_area < 1000 px^2");
  CHECK_EQ_I32(st_off.last_damage_count, 1, "4K blink OFF host damage_count == 1");
  CHECK(st_off.last_damage_area > 0.0 && st_off.last_damage_area < 1000.0, "4K blink OFF host damage_area < 1000 px^2");
  CHECK_EQ_I32(st_off.backing_draw_count, draws_before + 1, "4K blink OFF rasterized once");

  size_t bytes_4k = static_cast<size_t>(pw) * static_cast<size_t>(ph) * 4U;
  uint8_t *px_off = static_cast<uint8_t *>(std::malloc(bytes_4k));
  CHECK(px_off != nullptr, "alloc 4K px_off");
  CHECK_EQ_I32(prism_windows_host_read_pixels(host, px_off, bytes_4k), PRISM_OK, "read 4K px_off");

  int32_t cx0 = static_cast<int32_t>(std::floor(ist.ime_candidate_rect.x)) - 2;
  int32_t cy0 = static_cast<int32_t>(std::floor(ist.ime_candidate_rect.y)) - 2;
  int32_t cx1 = static_cast<int32_t>(std::ceil(ist.ime_candidate_rect.x + ist.ime_candidate_rect.width)) + 2;
  int32_t cy1 = static_cast<int32_t>(std::ceil(ist.ime_candidate_rect.y + ist.ime_candidate_rect.height)) + 2;
  int32_t caret_dark_off = count_dark_pixels(px_off, pw, ph, cx0, cy0, cx1, cy1);
  uint8_t far_px_off[4];
  sample_pixel(px_off, pw, ph, 3200, 1800, far_px_off);
  std::free(px_off);
  px_off = nullptr;

  /* Blink ON on 4K */
  CHECK_EQ_I32(prism_windows_host_send_caret_blink_tick(host), PRISM_OK, "4K CaretBlinkTick ON");
  prism_frame_stats_t fstats_on;
  CHECK_EQ_I32(prism_windows_host_get_frame_stats(host, &fstats_on), PRISM_OK, "4K blink ON frame stats");
  prism_windows_host_stats_t st_on = prism_windows_host_get_stats(host);
  CHECK_EQ_I32(prism_windows_host_query_workspace_snapshot(host, &snap), PRISM_OK, "4K snap blink ON");
  CHECK_EQ_I32(snap.editor_caret_visible, 1, "4K caret visible after blink ON");
  CHECK_EQ_I32(fstats_on.layout_patches, 0, "4K blink ON 0 layout patches");
  CHECK_EQ_I32(fstats_on.text_measure_calls, 0, "4K blink ON 0 text_measure_calls");
  CHECK_EQ_I32(st_on.dw_measure_calls, dw_measures_before, "4K blink ON 0 DirectWrite measure_calls");
  CHECK_EQ_I32(st_on.dw_alloc_count, dw_allocs_before, "4K blink ON 0 DirectWrite allocs");
  CHECK_EQ_I32(fstats_on.damage_rect_count, 1, "4K blink ON 1 damage rect");
  CHECK(fstats_on.damage_area > 0.0 && fstats_on.damage_area < 1000.0, "4K blink ON stats damage_area < 1000 px^2");
  CHECK_EQ_I32(st_on.last_damage_count, 1, "4K blink ON host damage_count == 1");
  CHECK(st_on.last_damage_area > 0.0 && st_on.last_damage_area < 1000.0, "4K blink ON host damage_area < 1000 px^2");
  CHECK_EQ_I32(st_on.backing_draw_count, draws_before + 2, "4K blink ON rasterized once");

  uint8_t *px_on = static_cast<uint8_t *>(std::malloc(bytes_4k));
  CHECK(px_on != nullptr, "alloc 4K px_on");
  CHECK_EQ_I32(prism_windows_host_read_pixels(host, px_on, bytes_4k), PRISM_OK, "read 4K px_on");
  int32_t caret_dark_on = count_dark_pixels(px_on, pw, ph, cx0, cy0, cx1, cy1);
  uint8_t far_px_on[4];
  sample_pixel(px_on, pw, ph, 3200, 1800, far_px_on);
  std::free(px_on);
  px_on = nullptr;

  CHECK(caret_dark_on > caret_dark_off, "4K backing caret pixels visibly toggled OFF -> ON");
  CHECK(std::memcmp(far_px_off, far_px_on, 4) == 0, "4K far background pixel untouched during caret blink");

  prism_session_diagnostics_t final_diag;
  prism_windows_host_stats_t final_stats;
  std::memset(&final_diag, 0, sizeof(final_diag));
  std::memset(&final_stats, 0, sizeof(final_stats));
  size_t leaked = prism_windows_host_destroy(host, &final_diag, &final_stats);
  CHECK_EQ_I32(static_cast<int32_t>(leaked), 0, "4K host pool leaked 0");
  CHECK_EQ_I32(final_diag.is_strictly_clean, 1, "4K host strictly clean");
  CHECK_EQ_I32(final_diag.focus_clean, 1, "4K focus_clean == 1");
  CHECK_EQ_I32(final_stats.dw_live_count, 0, "4K dw_live_count == 0");
  CHECK_EQ_I32(final_stats.dw_alloc_count, final_stats.dw_release_count, "4K dw_alloc == dw_release");
  CHECK_EQ_I32(final_stats.dw_nonzero_final_release_count, 0, "4K final Release == 0");

  std::printf(
      "  [ok] m03_1_4k_caret_blink_micro_damage_and_zero_remeasure "
      "(viewport=3840x2160, backend=%s, area_off=%.1f, area_on=%.1f, caret_dark=%d->%d, dw_live=%d)\n",
      backend_name(final_stats.active_backend),
      st_off.last_damage_area,
      st_on.last_damage_area,
      caret_dark_off,
      caret_dark_on,
      final_stats.dw_live_count);
}

/* ---- Test 23 (M-03.1): Cross-edge SplitPane drag, SetCapture/WM_CAPTURECHANGED, TrackMouseEvent/WM_MOUSELEAVE, FocusTrap, wheel IBeam<->PointingHand & ContextMenu ---- */

static void test_m03_1_cross_edge_split_drag_capture_focustrap_wheel_cursor_menu_and_leave(void) {
  g_tests_run += 1;

  prism_windows_host_config_t cfg = prism_windows_host_default_config(PRISM_APP_KIND_WORKSPACE);
  cfg.logical_width = 960.0;
  cfg.logical_height = 600.0;
  cfg.scale_factor = 1.0;

  prism_windows_host_t *host = prism_windows_host_create(&cfg);
  CHECK(host != nullptr, "create workspace host for Win32 interaction suite");
  CHECK_EQ_I32(prism_windows_host_render_frame(host), PRISM_OK, "frame 0 ok");

  prism_workspace_snapshot_t snap;
  prism_interaction_state_t ist;
  prism_windows_host_stats_t st;

  /* 1. Cross-edge SplitPane drag to negative X and release outside window + SetCapture/ReleaseCapture */
  CHECK_EQ_I32(prism_windows_host_send_win32_mouse_move(host, 224.0, 200.0, 0), PRISM_OK, "hover divider");
  st = prism_windows_host_get_stats(host);
  CHECK_EQ_I32(st.current_cursor_kind, PRISM_CURSOR_RESIZE_EW, "divider hover cursor ResizeEW");
  CHECK_EQ_I32(st.hcursor_matches_kind, 1, "HCURSOR matches ResizeEW");
  CHECK(st.track_mouse_event_calls >= 1, "WM_MOUSEMOVE armed TrackMouseEvent(TME_LEAVE)");

  CHECK_EQ_I32(prism_windows_host_send_win32_mouse_down(host, 224.0, 200.0, PRISM_MOUSE_BUTTON_LEFT, 1, 0), PRISM_OK, "divider down");
  st = prism_windows_host_get_stats(host);
  CHECK_EQ_I32(st.has_pointer_capture, 1, "capture active during divider drag");
  CHECK_EQ_I32(st.captured_pointer_id, 0, "captured_pointer_id == 0");
  CHECK(st.set_capture_calls >= 1, "SetCapture invoked post-dispatch");

  CHECK_EQ_I32(prism_windows_host_send_win32_mouse_move(host, -60.0, 200.0, 0), PRISM_OK, "drag outside left edge x=-60");
  CHECK_EQ_I32(prism_windows_host_query_workspace_snapshot(host, &snap), PRISM_OK, "snap neg drag");
  CHECK(std::fabs(snap.split_first_size - 120.0) < 0.05, "split clamped to min 120.0 at x=-60");
  st = prism_windows_host_get_stats(host);
  CHECK_EQ_I32(st.has_pointer_capture, 1, "capture still held outside window before release");

  CHECK_EQ_I32(prism_windows_host_send_win32_mouse_up(host, -60.0, 200.0, PRISM_MOUSE_BUTTON_LEFT, 1, 0), PRISM_OK, "release outside window x=-60");
  CHECK_EQ_I32(prism_windows_host_query_workspace_snapshot(host, &snap), PRISM_OK, "snap after off-window release");
  CHECK(std::fabs(snap.split_first_size - 120.0) < 0.05, "split proportion 120.0 preserved after off-window release");
  st = prism_windows_host_get_stats(host);
  CHECK_EQ_I32(st.has_pointer_capture, 0, "capture safely released after off-window mouseUp");
  CHECK(st.release_capture_calls >= 1, "ReleaseCapture synced post-dispatch");

  /* Drag wider from new divider position (124, 200) -> (340, 200) and release */
  CHECK_EQ_I32(prism_windows_host_send_win32_mouse_down(host, 124.0, 200.0, PRISM_MOUSE_BUTTON_LEFT, 1, 0), PRISM_OK, "divider down at 124");
  CHECK_EQ_I32(prism_windows_host_send_win32_mouse_move(host, 340.0, 200.0, 0), PRISM_OK, "drag wider to 340");
  CHECK_EQ_I32(prism_windows_host_send_win32_mouse_up(host, 340.0, 200.0, PRISM_MOUSE_BUTTON_LEFT, 1, 0), PRISM_OK, "release at 340");
  CHECK_EQ_I32(prism_windows_host_query_workspace_snapshot(host, &snap), PRISM_OK, "snap after wider drag");
  CHECK(std::fabs(snap.split_first_size - 336.0) < 0.05, "split updated accurately to 336.0");

  /* Genuine WM_CAPTURECHANGED cancels active drag capture safely */
  CHECK_EQ_I32(prism_windows_host_send_win32_mouse_down(host, 340.0, 200.0, PRISM_MOUSE_BUTTON_LEFT, 1, 0), PRISM_OK, "re-capture divider");
  st = prism_windows_host_get_stats(host);
  CHECK_EQ_I32(st.has_pointer_capture, 1, "re-captured");
  CHECK_EQ_I32(prism_windows_host_send_win32_capture_changed(host), PRISM_OK, "WM_CAPTURECHANGED");
  st = prism_windows_host_get_stats(host);
  CHECK_EQ_I32(st.has_pointer_capture, 0, "capture safely cancelled by WM_CAPTURECHANGED");
  CHECK(st.wm_capturechanged_count >= 1, "WM_CAPTURECHANGED handled");

  CHECK_EQ_I32(prism_windows_host_send_workspace_action(host, PRISM_WORKSPACE_ACTION_RESET_SPLIT, 0, 0), PRISM_OK, "reset split to 220");

  /* 2. Stationary pointer WM_MOUSEWHEEL switches HCURSOR IBeam <-> PointingHand + WM_MOUSELEAVE clears hover */
  CHECK_EQ_I32(prism_windows_host_send_win32_mouse_move(host, 400.0, 82.0, 0), PRISM_OK, "hover row 0 editor cell");
  st = prism_windows_host_get_stats(host);
  CHECK_EQ_I32(st.current_cursor_kind, PRISM_CURSOR_IBEAM, "cursor IBeam over editor cell");
  CHECK_EQ_I32(st.hcursor_matches_kind, 1, "HCURSOR matches IDC_IBEAM");
  int32_t cursor_changes_0 = st.cursor_change_count;

  CHECK_EQ_I32(prism_windows_host_send_win32_mouse_wheel(host, 400.0, 82.0, 0.0, 36.0, 0), PRISM_OK, "WM_MOUSEWHEEL +36px");
  CHECK_EQ_I32(prism_windows_host_query_workspace_snapshot(host, &snap), PRISM_OK, "snap after wheel +36");
  CHECK(std::fabs(snap.table_scroll_y - 36.0) < 0.05, "table_scroll_y == 36.0");
  st = prism_windows_host_get_stats(host);
  CHECK_EQ_I32(st.current_cursor_kind, PRISM_CURSOR_POINTING_HAND, "stationary pointer switched to PointingHand");
  CHECK_EQ_I32(st.hcursor_matches_kind, 1, "HCURSOR matches IDC_HAND");
  CHECK(st.cursor_change_count > cursor_changes_0, "cursor_change_count incremented on wheel sync_hover");

  CHECK_EQ_I32(prism_windows_host_send_win32_mouse_wheel(host, 400.0, 82.0, 0.0, -36.0, 0), PRISM_OK, "WM_MOUSEWHEEL -36px");
  CHECK_EQ_I32(prism_windows_host_query_workspace_snapshot(host, &snap), PRISM_OK, "snap after wheel -36");
  CHECK(std::fabs(snap.table_scroll_y) < 0.05, "table_scroll_y == 0.0");
  st = prism_windows_host_get_stats(host);
  CHECK_EQ_I32(st.current_cursor_kind, PRISM_CURSOR_IBEAM, "stationary pointer switched back to IBeam");

  /* Also exercise WM_MOUSEHWHEEL */
  CHECK_EQ_I32(prism_windows_host_send_win32_mouse_wheel(host, 400.0, 82.0, 12.0, 0.0, 0), PRISM_OK, "WM_MOUSEHWHEEL +12px");
  CHECK_EQ_I32(prism_windows_host_send_win32_mouse_wheel(host, 400.0, 82.0, -12.0, 0.0, 0), PRISM_OK, "WM_MOUSEHWHEEL -12px");

  /* WM_MOUSELEAVE clears hover and restores Arrow cursor */
  CHECK_EQ_I32(prism_windows_host_send_win32_mouse_leave(host), PRISM_OK, "WM_MOUSELEAVE clears hover");
  st = prism_windows_host_get_stats(host);
  CHECK_EQ_I32(st.current_cursor_kind, PRISM_CURSOR_ARROW, "WM_MOUSELEAVE restored Arrow cursor");
  CHECK_EQ_I32(st.hcursor_matches_kind, 1, "HCURSOR matches IDC_ARROW");
  CHECK(st.wm_mouseleave_count >= 1, "WM_MOUSELEAVE counter incremented");

  /* 3. Clicking editor triggers synchronous DirectWrite hit_test_point & focuses editor */
  int32_t hits_before = st.dw_hit_test_calls;
  CHECK_EQ_I32(prism_windows_host_send_win32_mouse_down(host, 400.0, 82.0, PRISM_MOUSE_BUTTON_LEFT, 1, 0), PRISM_OK, "click editor down");
  CHECK_EQ_I32(prism_windows_host_send_win32_mouse_up(host, 400.0, 82.0, PRISM_MOUSE_BUTTON_LEFT, 1, 0), PRISM_OK, "click editor up");
  st = prism_windows_host_get_stats(host);
  CHECK(st.dw_hit_test_calls > hits_before, "clicking editor invoked DirectWrite hit_test_point synchronously");
  CHECK_EQ_I32(prism_windows_host_query_workspace_snapshot(host, &snap), PRISM_OK, "snap after editor click");
  CHECK(u16_equals_ascii(snap.focused_key_utf16, snap.focused_key_utf16_len, "editor-row-0"), "click focused editor-row-0");

  /* 4. Full Tab / Shift+Tab focus ring traversal + Modal FocusTrap containment + Escape restore */
  const char *ring_after_editor[6] = {
      "btn-status", "tree-root", "btn-modal", "btn-reorder", "btn-menu", "editor-row-0"};
  for (int idx = 0; idx < 6; idx++) {
    CHECK_EQ_I32(prism_windows_host_send_win32_key_down(host, VK_TAB, 0, 0), PRISM_OK, "Tab ring step");
    CHECK_EQ_I32(prism_windows_host_query_workspace_snapshot(host, &snap), PRISM_OK, "snap Tab ring");
    CHECK(u16_equals_ascii(snap.focused_key_utf16, snap.focused_key_utf16_len, ring_after_editor[idx]),
          "Tab traversed expected focus ring order");
  }
  CHECK_EQ_I32(prism_windows_host_send_win32_key_down(host, VK_TAB, PRISM_MODIFIER_SHIFT, 0), PRISM_OK, "Shift+Tab");
  CHECK_EQ_I32(prism_windows_host_query_workspace_snapshot(host, &snap), PRISM_OK, "snap Shift+Tab");
  CHECK(u16_equals_ascii(snap.focused_key_utf16, snap.focused_key_utf16_len, "btn-menu"), "Shift+Tab moved back to btn-menu");
  CHECK_EQ_I32(prism_windows_host_send_win32_key_down(host, VK_TAB, 0, 0), PRISM_OK, "Tab back to editor-row-0");

  CHECK_EQ_I32(prism_windows_host_send_workspace_action(host, PRISM_WORKSPACE_ACTION_OPEN_MODAL, 0, 0), PRISM_OK, "open modal");
  CHECK_EQ_I32(prism_windows_host_query_interaction_state(host, &ist), PRISM_OK, "ist modal open");
  CHECK_EQ_I32(ist.trap_depth, 1, "FocusTrap depth == 1");
  CHECK(u16_equals_ascii(ist.focused_key_utf16, ist.focused_key_utf16_len, "modal-confirm"), "modal focused confirm");

  const char *trap_seq[4] = {"modal-cancel", "modal-confirm", "modal-cancel", "modal-confirm"};
  for (int idx = 0; idx < 4; idx++) {
    CHECK_EQ_I32(prism_windows_host_send_win32_key_down(host, VK_TAB, 0, 0), PRISM_OK, "Tab inside modal trap");
    CHECK_EQ_I32(prism_windows_host_query_interaction_state(host, &ist), PRISM_OK, "ist modal Tab");
    CHECK_EQ_I32(ist.trap_depth, 1, "FocusTrap depth stays 1");
    CHECK(u16_equals_ascii(ist.focused_key_utf16, ist.focused_key_utf16_len, trap_seq[idx]),
          "Tab strictly trapped inside modal");
  }
  CHECK_EQ_I32(prism_windows_host_send_win32_key_down(host, VK_TAB, PRISM_MODIFIER_SHIFT, 0), PRISM_OK, "Shift+Tab in modal");
  CHECK_EQ_I32(prism_windows_host_query_interaction_state(host, &ist), PRISM_OK, "ist modal Shift+Tab");
  CHECK(u16_equals_ascii(ist.focused_key_utf16, ist.focused_key_utf16_len, "modal-cancel"), "Shift+Tab trapped inside modal");

  /* Clicking outside modal cannot steal focus while FocusTrap is active */
  CHECK_EQ_I32(prism_windows_host_send_win32_mouse_down(host, 400.0, 82.0, PRISM_MOUSE_BUTTON_LEFT, 1, 0), PRISM_OK, "click outside modal down");
  CHECK_EQ_I32(prism_windows_host_send_win32_mouse_up(host, 400.0, 82.0, PRISM_MOUSE_BUTTON_LEFT, 1, 0), PRISM_OK, "click outside modal up");
  CHECK_EQ_I32(prism_windows_host_query_interaction_state(host, &ist), PRISM_OK, "ist after outside click");
  CHECK_EQ_I32(ist.trap_depth, 1, "FocusTrap still active after outside click");
  CHECK(u16_equals_ascii(ist.focused_key_utf16, ist.focused_key_utf16_len, "modal-cancel"), "outside click could not steal focus");

  /* Escape dismisses modal and restores focus to editor-row-0 */
  CHECK_EQ_I32(prism_windows_host_send_win32_key_down(host, VK_ESCAPE, 0, 0), PRISM_OK, "Escape closes modal");
  CHECK_EQ_I32(prism_windows_host_query_interaction_state(host, &ist), PRISM_OK, "ist post Escape");
  CHECK_EQ_I32(ist.trap_depth, 0, "FocusTrap depth == 0 after Escape");
  CHECK(u16_equals_ascii(ist.focused_key_utf16, ist.focused_key_utf16_len, "editor-row-0"), "Escape restored editor-row-0");

  /* 5. Right-click ContextMenu open & item select via real WM_RBUTTONDOWN/UP */
  CHECK_EQ_I32(prism_windows_host_send_win32_mouse_down(host, 400.0, 118.0, PRISM_MOUSE_BUTTON_RIGHT, 1, 0), PRISM_OK, "WM_RBUTTONDOWN");
  CHECK_EQ_I32(prism_windows_host_send_win32_mouse_up(host, 400.0, 118.0, PRISM_MOUSE_BUTTON_RIGHT, 1, 0), PRISM_OK, "WM_RBUTTONUP");
  CHECK_EQ_I32(prism_windows_host_query_workspace_snapshot(host, &snap), PRISM_OK, "snap context menu open");
  CHECK_EQ_I32(snap.context_menu_open, 1, "context menu opened on right click");

  CHECK_EQ_I32(prism_windows_host_send_win32_mouse_down(host, 416.0, 134.0, PRISM_MOUSE_BUTTON_LEFT, 1, 0), PRISM_OK, "click menu item down");
  CHECK_EQ_I32(prism_windows_host_send_win32_mouse_up(host, 416.0, 134.0, PRISM_MOUSE_BUTTON_LEFT, 1, 0), PRISM_OK, "click menu item up");
  CHECK_EQ_I32(prism_windows_host_query_workspace_snapshot(host, &snap), PRISM_OK, "snap context menu selected");
  CHECK_EQ_I32(snap.context_menu_open, 0, "context menu closed after selection");
  CHECK(u16_equals_ascii(snap.last_menu_action_utf16, snap.last_menu_action_utf16_len, "pin-row"),
        "context menu selected pin-row");

  /* 6. Strict zero-leak teardown */
  prism_session_diagnostics_t final_diag;
  prism_windows_host_stats_t final_stats;
  std::memset(&final_diag, 0, sizeof(final_diag));
  std::memset(&final_stats, 0, sizeof(final_stats));
  size_t leaked = prism_windows_host_destroy(host, &final_diag, &final_stats);
  CHECK_EQ_I32(static_cast<int32_t>(leaked), 0, "interaction suite pool leaked 0");
  CHECK_EQ_I32(final_diag.delta_clean, 1, "delta_clean == 1");
  CHECK_EQ_I32(final_diag.layout_clean, 1, "layout_clean == 1");
  CHECK_EQ_I32(final_diag.scene_strictly_clean, 1, "scene_strictly_clean == 1");
  CHECK_EQ_I32(final_diag.router_strictly_clean, 1, "router_strictly_clean == 1");
  CHECK_EQ_I32(final_diag.focus_clean, 1, "focus_clean == 1");
  CHECK_EQ_I32(final_diag.registered_editors, 0, "registered_editors == 0");
  CHECK_EQ_I32(final_diag.registered_node_cursors, 0, "registered_node_cursors == 0");
  CHECK_EQ_I32(final_diag.is_strictly_clean, 1, "is_strictly_clean == 1");
  CHECK_EQ_I32(final_stats.dw_live_count, 0, "dw_live_count == 0");
  CHECK_EQ_I32(final_stats.dw_alloc_count, final_stats.dw_release_count, "dw_alloc == dw_release");
  CHECK_EQ_I32(final_stats.dw_nonzero_final_release_count, 0, "all IUnknown::Release == 0");
  CHECK_EQ_I32(final_stats.pool_violation_count, 0, "pool_violation_count == 0");

  std::printf(
      "  [ok] m03_1_cross_edge_split_drag_capture_focustrap_wheel_cursor_menu_and_leave "
      "(cursor_changes=%d, set_cap=%d, rel_cap=%d, cap_chg=%d, tme=%d, hit_tests=%d, dw_live=%d)\n",
      final_stats.cursor_change_count,
      final_stats.set_capture_calls,
      final_stats.release_capture_calls,
      final_stats.wm_capturechanged_count,
      final_stats.track_mouse_event_calls,
      final_stats.dw_hit_test_calls,
      final_stats.dw_live_count);
}

/* ---- Test 24 (M-03.1): Default production imm32.lib path smoke & all 5 Win32 HCURSOR handles ---- */

static void test_m03_1_default_imm32_path_and_all_five_hcursors(void) {
  g_tests_run += 1;

  /* Verify all 5 system cursor resources load as non-null, distinct Win32 HCURSOR handles */
  HCURSOR c_arrow = LoadCursorW(nullptr, IDC_ARROW);
  HCURSOR c_hand = LoadCursorW(nullptr, IDC_HAND);
  HCURSOR c_ibeam = LoadCursorW(nullptr, IDC_IBEAM);
  HCURSOR c_we = LoadCursorW(nullptr, IDC_SIZEWE);
  HCURSOR c_ns = LoadCursorW(nullptr, IDC_SIZENS);
  CHECK(c_arrow != nullptr && c_hand != nullptr && c_ibeam != nullptr &&
            c_we != nullptr && c_ns != nullptr,
        "all 5 Win32 system HCURSORs loaded non-null");
  CHECK(c_arrow != c_hand && c_arrow != c_ibeam && c_arrow != c_we && c_arrow != c_ns &&
            c_hand != c_ibeam && c_we != c_ns,
        "all 5 Win32 system HCURSOR handles are distinct");

  /* Exercise real production imm32.lib default ops (no test injection) through WM_IME_* */
  prism_windows_host_config_t cfg = prism_windows_host_default_config(PRISM_APP_KIND_WORKSPACE);
  cfg.logical_width = 960.0;
  cfg.logical_height = 600.0;
  cfg.scale_factor = 1.0;

  prism_windows_host_t *host = prism_windows_host_create(&cfg);
  CHECK(host != nullptr, "create host with default production imm32.lib ops");
  CHECK_EQ_I32(prism_windows_host_render_frame(host), PRISM_OK, "frame 0 ok");
  CHECK_EQ_I32(prism_windows_host_send_workspace_action(host, PRISM_WORKSPACE_ACTION_FOCUS_EDITOR, 0, 0), PRISM_OK, "focus editor");

  CHECK_EQ_I32(prism_windows_host_send_win32_ime_start(host), PRISM_OK, "real imm32.lib WM_IME_STARTCOMPOSITION ok");
  CHECK_EQ_I32(prism_windows_host_send_win32_ime_end(host), PRISM_OK, "real imm32.lib WM_IME_ENDCOMPOSITION ok");

  /* Also verify set_imm_ops(host, nullptr) safely restores default ops */
  CHECK_EQ_I32(prism_windows_host_set_imm_ops(host, nullptr), PRISM_OK, "reset default imm32.lib ops ok");

  prism_session_diagnostics_t final_diag;
  prism_windows_host_stats_t final_stats;
  std::memset(&final_diag, 0, sizeof(final_diag));
  std::memset(&final_stats, 0, sizeof(final_stats));
  size_t leaked = prism_windows_host_destroy(host, &final_diag, &final_stats);
  CHECK_EQ_I32(static_cast<int32_t>(leaked), 0, "default imm32 host leaked 0");
  CHECK_EQ_I32(final_diag.is_strictly_clean, 1, "default imm32 host strictly clean");
  CHECK_EQ_I32(final_stats.dw_live_count, 0, "default imm32 dw_live == 0");
  CHECK_EQ_I32(final_stats.dw_nonzero_final_release_count, 0, "default imm32 final Release == 0");
  CHECK(final_stats.wm_ime_events_handled >= 2, "real imm32.lib WM_IME_* handled");

  std::printf("  [ok] m03_1_default_imm32_path_and_all_five_hcursors (wm_ime=%d, dw_live=%d)\n",
              final_stats.wm_ime_events_handled,
              final_stats.dw_live_count);
}

/* ---- Q-06 M-03.1: Windows UIAutomation Server-Side Provider helpers & RAII wrappers ---- */

template <typename T>
struct WinComPtr {
  T *p;
  WinComPtr() : p(nullptr) {}
  explicit WinComPtr(T *ptr) : p(ptr) {}
  ~WinComPtr() { reset(); }
  WinComPtr(const WinComPtr &) = delete;
  WinComPtr &operator=(const WinComPtr &) = delete;
  WinComPtr(WinComPtr &&other) noexcept : p(other.p) { other.p = nullptr; }
  WinComPtr &operator=(WinComPtr &&other) noexcept {
    if (this != &other) {
      reset();
      p = other.p;
      other.p = nullptr;
    }
    return *this;
  }
  void reset(T *next = nullptr) {
    if (p != nullptr) {
      p->Release();
    }
    p = next;
  }
  T **put() {
    reset();
    return &p;
  }
  T *get() const { return p; }
  T *operator->() const { return p; }
  explicit operator bool() const { return p != nullptr; }
};

struct WinVariant {
  VARIANT v;
  WinVariant() { VariantInit(&v); }
  ~WinVariant() { (void)VariantClear(&v); }
  WinVariant(const WinVariant &) = delete;
  WinVariant &operator=(const WinVariant &) = delete;
};

struct WinBstr {
  BSTR b;
  WinBstr() : b(nullptr) {}
  explicit WinBstr(BSTR s) : b(s) {}
  ~WinBstr() {
    if (b != nullptr) {
      SysFreeString(b);
      b = nullptr;
    }
  }
  WinBstr(const WinBstr &) = delete;
  WinBstr &operator=(const WinBstr &) = delete;
  BSTR *put() {
    if (b != nullptr) {
      SysFreeString(b);
      b = nullptr;
    }
    return &b;
  }
};

struct WinSafeArray {
  SAFEARRAY *sa;
  WinSafeArray() : sa(nullptr) {}
  ~WinSafeArray() {
    if (sa != nullptr) {
      (void)SafeArrayDestroy(sa);
      sa = nullptr;
    }
  }
  WinSafeArray(const WinSafeArray &) = delete;
  WinSafeArray &operator=(const WinSafeArray &) = delete;
  SAFEARRAY **put() {
    if (sa != nullptr) {
      (void)SafeArrayDestroy(sa);
      sa = nullptr;
    }
    return &sa;
  }
};

static bool uia_get_i32_prop(IRawElementProviderSimple *p, PROPERTYID pid, int32_t *out) {
  if (p == nullptr || out == nullptr) return false;
  WinVariant var;
  if (FAILED(p->GetPropertyValue(pid, &var.v)) || var.v.vt != VT_I4) {
    return false;
  }
  *out = static_cast<int32_t>(var.v.lVal);
  return true;
}

static bool uia_get_bool_prop(IRawElementProviderSimple *p, PROPERTYID pid, bool *out) {
  if (p == nullptr || out == nullptr) return false;
  WinVariant var;
  if (FAILED(p->GetPropertyValue(pid, &var.v)) || var.v.vt != VT_BOOL) {
    return false;
  }
  *out = (var.v.boolVal != VARIANT_FALSE);
  return true;
}

static bool uia_get_str_prop(IRawElementProviderSimple *p, PROPERTYID pid, std::wstring *out) {
  if (p == nullptr || out == nullptr) return false;
  WinVariant var;
  if (FAILED(p->GetPropertyValue(pid, &var.v)) || var.v.vt != VT_BSTR || var.v.bstrVal == nullptr) {
    return false;
  }
  out->assign(var.v.bstrVal, SysStringLen(var.v.bstrVal));
  return true;
}

static bool uia_node_matches(
    IRawElementProviderSimple *simple,
    int32_t control_type,
    const wchar_t *localized_type,
    const wchar_t *name) {
  int32_t ct = 0;
  if (!uia_get_i32_prop(simple, UIA_ControlTypePropertyId, &ct) || ct != control_type) {
    return false;
  }
  if (localized_type != nullptr) {
    std::wstring loc;
    if (!uia_get_str_prop(simple, UIA_LocalizedControlTypePropertyId, &loc) ||
        loc != localized_type) {
      return false;
    }
  }
  if (name != nullptr) {
    std::wstring n;
    if (!uia_get_str_prop(simple, UIA_NamePropertyId, &n) || n != name) {
      return false;
    }
  }
  return true;
}

static WinComPtr<IRawElementProviderSimple> uia_find_recursive(
    IRawElementProviderFragment *frag,
    int32_t control_type,
    const wchar_t *localized_type,
    const wchar_t *name,
    int depth) {
  if (frag == nullptr || depth > 256) {
    return WinComPtr<IRawElementProviderSimple>();
  }
  WinComPtr<IRawElementProviderSimple> simple;
  if (SUCCEEDED(frag->QueryInterface(
          __uuidof(IRawElementProviderSimple), reinterpret_cast<void **>(simple.put()))) &&
      simple) {
    if (uia_node_matches(simple.get(), control_type, localized_type, name)) {
      return simple;
    }
  }
  WinComPtr<IRawElementProviderFragment> child;
  if (SUCCEEDED(frag->Navigate(NavigateDirection_FirstChild, child.put()))) {
    while (child) {
      WinComPtr<IRawElementProviderSimple> found =
          uia_find_recursive(child.get(), control_type, localized_type, name, depth + 1);
      if (found) {
        return found;
      }
      WinComPtr<IRawElementProviderFragment> next;
      if (FAILED(child->Navigate(NavigateDirection_NextSibling, next.put()))) {
        break;
      }
      child = std::move(next);
    }
  }
  return WinComPtr<IRawElementProviderSimple>();
}

static int32_t uia_count_recursive(
    IRawElementProviderFragment *frag,
    int32_t control_type,
    const wchar_t *localized_type,
    int depth) {
  if (frag == nullptr || depth > 256) {
    return 0;
  }
  int32_t total = 0;
  WinComPtr<IRawElementProviderSimple> simple;
  if (SUCCEEDED(frag->QueryInterface(
          __uuidof(IRawElementProviderSimple), reinterpret_cast<void **>(simple.put()))) &&
      simple) {
    if (uia_node_matches(simple.get(), control_type, localized_type, nullptr)) {
      total += 1;
    }
  }
  WinComPtr<IRawElementProviderFragment> child;
  if (SUCCEEDED(frag->Navigate(NavigateDirection_FirstChild, child.put()))) {
    while (child) {
      total += uia_count_recursive(child.get(), control_type, localized_type, depth + 1);
      WinComPtr<IRawElementProviderFragment> next;
      if (FAILED(child->Navigate(NavigateDirection_NextSibling, next.put()))) {
        break;
      }
      child = std::move(next);
    }
  }
  return total;
}

static bool uia_verify_all_exposed_physical_bounds_and_links(
    prism_windows_host_t *host,
    IRawElementProviderFragment *frag,
    IRawElementProviderFragment *expected_parent,
    int32_t *visited_count,
    int depth) {
  if (frag == nullptr || depth > 256) {
    return false;
  }
  const prism_a11y_tree_t *tree = prism_windows_host_get_a11y_tree(host);
  HWND hwnd = prism_windows_host_get_hwnd(host);
  if (tree == nullptr || hwnd == nullptr) {
    return false;
  }
  double scale = prism_windows_host_get_scale_factor(host);
  POINT origin = {0, 0};
  if (!ClientToScreen(hwnd, &origin)) {
    return false;
  }

  WinComPtr<IRawElementProviderSimple> simple;
  if (FAILED(frag->QueryInterface(
          __uuidof(IRawElementProviderSimple), reinterpret_cast<void **>(simple.put()))) ||
      !simple) {
    return false;
  }
  int32_t nid = prism_windows_a11y_provider_node_id(simple.get());
  const prism_a11y_node_t *node = prism_a11y_tree_find(tree, nid);
  if (node == nullptr || !prism_a11y_tree_is_exposed(tree, nid)) {
    return false;
  }

  UiaRect r = {};
  if (FAILED(frag->get_BoundingRectangle(&r))) {
    return false;
  }
  double exp_left = static_cast<double>(origin.x) + node->bounds.x * scale;
  double exp_top = static_cast<double>(origin.y) + node->bounds.y * scale;
  double exp_w = node->bounds.width * scale;
  double exp_h = node->bounds.height * scale;
  if (std::fabs(r.left - exp_left) > 0.05 ||
      std::fabs(r.top - exp_top) > 0.05 ||
      std::fabs(r.width - exp_w) > 0.05 ||
      std::fabs(r.height - exp_h) > 0.05) {
    return false;
  }

  /* Verify Parent link consistency. */
  WinComPtr<IRawElementProviderFragment> parent;
  if (FAILED(frag->Navigate(NavigateDirection_Parent, parent.put()))) {
    return false;
  }
  if (expected_parent == nullptr) {
    if (parent.get() != nullptr) {
      return false;
    }
  } else {
    if (parent.get() != expected_parent) {
      return false;
    }
  }

  /* Verify RuntimeId is [UiaAppendRuntimeId, nid]. */
  WinSafeArray rid;
  if (FAILED(frag->GetRuntimeId(rid.put())) || rid.sa == nullptr) {
    return false;
  }
  int32_t rid0 = 0, rid1 = 0;
  LONG i0 = 0, i1 = 1;
  if (FAILED(SafeArrayGetElement(rid.sa, &i0, &rid0)) ||
      FAILED(SafeArrayGetElement(rid.sa, &i1, &rid1)) ||
      rid0 != UiaAppendRuntimeId || rid1 != nid) {
    return false;
  }

  *visited_count += 1;

  /* Verify FirstChild/NextSibling/LastChild/PreviousSibling bidirectional traversal. */
  std::vector<IRawElementProviderFragment *> raw_kids;
  WinComPtr<IRawElementProviderFragment> child;
  if (FAILED(frag->Navigate(NavigateDirection_FirstChild, child.put()))) {
    return false;
  }
  while (child) {
    raw_kids.push_back(child.get());
    if (!uia_verify_all_exposed_physical_bounds_and_links(
            host, child.get(), frag, visited_count, depth + 1)) {
      return false;
    }
    WinComPtr<IRawElementProviderFragment> next;
    if (FAILED(child->Navigate(NavigateDirection_NextSibling, next.put()))) {
      return false;
    }
    child = std::move(next);
  }
  if (!raw_kids.empty()) {
    WinComPtr<IRawElementProviderFragment> last;
    if (FAILED(frag->Navigate(NavigateDirection_LastChild, last.put())) ||
        last.get() != raw_kids.back()) {
      return false;
    }
    if (raw_kids.size() >= 2) {
      WinComPtr<IRawElementProviderFragment> prev;
      if (FAILED(last->Navigate(NavigateDirection_PreviousSibling, prev.put())) ||
          prev.get() != raw_kids[raw_kids.size() - 2]) {
        return false;
      }
    }
  }
  return true;
}

struct win_a11y_focus_obs_ctx_t {
  prism_windows_host_t *host;
  int32_t call_count;
  int32_t query_ok_count;
  int32_t reentrancy_errors;
  int32_t chain_target_node_id;
  int32_t chain_fired;
};

static void win_a11y_test_focus_observer(
    void *ctx,
    int32_t previous_id,
    int32_t current_id,
    HRESULT uia_hr,
    IRawElementProviderSimple *posted_provider) {
  (void)previous_id;
  (void)current_id;
  (void)uia_hr;
  win_a11y_focus_obs_ctx_t *obs = static_cast<win_a11y_focus_obs_ctx_t *>(ctx);
  if (obs == nullptr || obs->host == nullptr) {
    return;
  }
  obs->call_count += 1;
  if (posted_provider != nullptr) {
    prism_interaction_state_t ist;
    std::memset(&ist, 0, sizeof(ist));
    int32_t rc = prism_windows_host_query_interaction_state(obs->host, &ist);
    if (rc == PRISM_OK) {
      obs->query_ok_count += 1;
    } else if (rc == PRISM_ERR_REENTRANCY) {
      obs->reentrancy_errors += 1;
    }
  }
  if (obs->chain_target_node_id >= 1 && !obs->chain_fired) {
    obs->chain_fired = 1;
    WinComPtr<IRawElementProviderSimple> target_simple;
    if (SUCCEEDED(prism_windows_host_get_a11y_provider_for_node_id(
            obs->host, obs->chain_target_node_id, target_simple.put())) &&
        target_simple) {
      WinComPtr<IRawElementProviderFragment> target_frag;
      if (SUCCEEDED(target_simple->QueryInterface(
              __uuidof(IRawElementProviderFragment),
              reinterpret_cast<void **>(target_frag.put()))) &&
          target_frag) {
        (void)target_frag->SetFocus();
      }
    }
  }
}

struct uia_client_probe_args_t {
  HWND hwnd;
  HRESULT hr_coinit;
  HRESULT hr_create;
  HRESULT hr_from_hwnd;
  CONTROLTYPEID control_type;
  int32_t framework_is_prism;
  volatile LONG done;
};

static DWORD WINAPI uia_client_probe_thread(LPVOID param) {
  uia_client_probe_args_t *args = static_cast<uia_client_probe_args_t *>(param);
  args->hr_coinit = CoInitializeEx(nullptr, COINIT_MULTITHREADED);
  if (SUCCEEDED(args->hr_coinit)) {
    WinComPtr<IUIAutomation> uia;
    args->hr_create = CoCreateInstance(
        __uuidof(CUIAutomation),
        nullptr,
        CLSCTX_INPROC_SERVER,
        __uuidof(IUIAutomation),
        reinterpret_cast<void **>(uia.put()));
    if (SUCCEEDED(args->hr_create) && uia) {
      WinComPtr<IUIAutomationElement> elem;
      args->hr_from_hwnd = uia->ElementFromHandle(args->hwnd, elem.put());
      if (SUCCEEDED(args->hr_from_hwnd) && elem) {
        (void)elem->get_CurrentControlType(&args->control_type);
        WinBstr fw;
        if (SUCCEEDED(elem->get_CurrentFrameworkId(fw.put())) && fw.b != nullptr &&
            std::wcscmp(fw.b, L"Prism") == 0) {
          args->framework_is_prism = 1;
        }
      }
    }
    CoUninitialize();
  }
  InterlockedExchange(&args->done, 1);
  return 0;
}

static bool run_real_uia_client_wm_getobject_probe(HWND hwnd, uia_client_probe_args_t *out_args) {
  std::memset(out_args, 0, sizeof(*out_args));
  out_args->hwnd = hwnd;
  HANDLE th = CreateThread(nullptr, 0, uia_client_probe_thread, out_args, 0, nullptr);
  if (th == nullptr) {
    return false;
  }
  ULONGLONG start_ms = GetTickCount64();
  while (true) {
    DWORD wait_res = MsgWaitForMultipleObjects(1, &th, FALSE, 50, QS_ALLINPUT);
    MSG msg = {};
    while (PeekMessageW(&msg, nullptr, 0, 0, PM_REMOVE)) {
      TranslateMessage(&msg);
      DispatchMessageW(&msg);
    }
    if (wait_res == WAIT_OBJECT_0) {
      break;
    }
    if (GetTickCount64() - start_ms > 5000ULL) {
      break;
    }
  }
  WaitForSingleObject(th, 1000);
  CloseHandle(th);
  MSG tail = {};
  for (int i = 0; i < 64 && PeekMessageW(&tail, nullptr, 0, 0, PM_REMOVE); i++) {
    TranslateMessage(&tail);
    DispatchMessageW(&tail);
  }
  return (InterlockedCompareExchange(&out_args->done, 0, 0) == 1) &&
         SUCCEEDED(out_args->hr_from_hwnd) &&
         out_args->control_type == UIA_WindowControlTypeId &&
         out_args->framework_is_prism == 1;
}

/* ---- Test 23 (Q-06 M-03.1): APP_KIND_COUNTER UIA WM_GETOBJECT, DPI coords, actions, focus order, chained focus & 0 COM leak ---- */

static void test_m03_1_windows_uia_counter_wm_getobject_coords_actions_focus_and_zero_com_leak(void) {
  g_tests_run += 1;

  CHECK_EQ_I32(prism_windows_a11y_live_provider_count(), 0, "uia_live == 0 before Counter test");
  CHECK_EQ_I32(prism_windows_text_global_live_count(), 0, "dw_live == 0 before Counter test");

  /* 0. Zero-frame destroy boundary: WM_GETOBJECT before frame 0 safely yields 0 & zero leak. */
  {
    prism_windows_host_config_t cfg0 = prism_windows_host_default_config(PRISM_APP_KIND_COUNTER);
    prism_windows_host_t *h0 = prism_windows_host_create(&cfg0);
    CHECK(h0 != nullptr, "create zero-frame Counter host");
    HWND hwnd0 = prism_windows_host_get_hwnd(h0);
    CHECK(hwnd0 != nullptr, "zero-frame HWND valid");
    LRESULT lr0 = SendMessageW(hwnd0, WM_GETOBJECT, 0, static_cast<LPARAM>(UiaRootObjectId));
    CHECK(lr0 == 0, "zero-frame WM_GETOBJECT returns 0 before frame 0");
    WinComPtr<IRawElementProviderFragmentRoot> r0;
    CHECK(prism_windows_host_get_a11y_root_provider(h0, r0.put()) == UIA_E_ELEMENTNOTAVAILABLE,
          "zero-frame get_root_provider returns UIA_E_ELEMENTNOTAVAILABLE");
    prism_session_diagnostics_t d0 = {};
    prism_windows_host_stats_t s0 = {};
    size_t leak0 = prism_windows_host_destroy(h0, &d0, &s0);
    CHECK_EQ_I32(static_cast<int32_t>(leak0), 0, "zero-frame pool leaked 0");
    CHECK_EQ_I32(d0.a11y_clean, 1, "zero-frame a11y_clean == 1");
    CHECK_EQ_I32(d0.is_strictly_clean, 1, "zero-frame is_strictly_clean == 1");
    CHECK_EQ_I32(prism_windows_a11y_live_provider_count(), 0, "zero-frame uia_live == 0");
  }

  /* Verify all 13 Prism roles map to valid UIA ControlTypeId & localized name, and unknown tags fail. */
  for (int32_t r = PRISM_A11Y_ROLE_MIN; r <= PRISM_A11Y_ROLE_MAX; r++) {
    CHECK(prism_windows_a11y_control_type_for_role(r) != 0, "role tag 1..13 maps to valid UIA ControlTypeId");
    CHECK(prism_windows_a11y_localized_type_for_role(r) != nullptr, "role tag 1..13 maps to localized type");
  }
  CHECK_EQ_I32(prism_windows_a11y_control_type_for_role(0), 0, "unknown role 0 rejected");
  CHECK_EQ_I32(prism_windows_a11y_control_type_for_role(99), 0, "unknown role 99 rejected");
  CHECK(prism_windows_a11y_localized_type_for_role(0) == nullptr, "unknown role 0 localized == nullptr");

  prism_windows_host_config_t cfg = prism_windows_host_default_config(PRISM_APP_KIND_COUNTER);
  cfg.logical_width = 420.0;
  cfg.logical_height = 320.0;
  cfg.scale_factor = 1.0;
  cfg.requested_backend = PRISM_WINDOWS_BACKEND_AUTO;

  prism_windows_host_t *host = prism_windows_host_create(&cfg);
  CHECK(host != nullptr, "create Windows Counter host for UIA test");

  win_a11y_focus_obs_ctx_t obs = {};
  obs.host = host;
  prism_windows_host_set_a11y_focus_observer(host, win_a11y_test_focus_observer, &obs);

  CHECK_EQ_I32(prism_windows_host_render_frame(host), PRISM_OK, "render Counter frame 0");

  HWND hwnd = prism_windows_host_get_hwnd(host);
  CHECK(hwnd != nullptr, "Counter HWND valid");

  /* 1. Exercise genuine end-to-end IUIAutomation::ElementFromHandle -> WM_GETOBJECT -> UiaReturnRawElementProvider! */
  uia_client_probe_args_t uia_probe = {};
  CHECK(run_real_uia_client_wm_getobject_probe(hwnd, &uia_probe),
        "real IUIAutomation::ElementFromHandle traversed WM_GETOBJECT -> UiaReturnRawElementProvider and read Window/Prism");
  prism_windows_host_stats_t st_wm = prism_windows_host_get_stats(host);
  CHECK(st_wm.a11y_wm_getobject_count >= 1, "WM_GETOBJECT handled via UiaReturnRawElementProvider");

  int32_t inc_id = 0;
  int32_t theme_id = 0;

  {
    WinComPtr<IRawElementProviderFragmentRoot> root;
    CHECK(SUCCEEDED(prism_windows_host_get_a11y_root_provider(host, root.put())) && root,
          "get Counter IRawElementProviderFragmentRoot");

    WinComPtr<IRawElementProviderSimple> rootSimple;
    WinComPtr<IRawElementProviderFragment> rootFrag;
    CHECK(SUCCEEDED(root->QueryInterface(
              __uuidof(IRawElementProviderSimple),
              reinterpret_cast<void **>(rootSimple.put()))) &&
              rootSimple,
          "QI IRawElementProviderSimple on root");
    CHECK(SUCCEEDED(root->QueryInterface(
              __uuidof(IRawElementProviderFragment),
              reinterpret_cast<void **>(rootFrag.put()))) &&
              rootFrag,
          "QI IRawElementProviderFragment on root");

    ProviderOptions opts = ProviderOptions_ClientSideProvider;
    CHECK(SUCCEEDED(rootSimple->get_ProviderOptions(&opts)) &&
              (opts & ProviderOptions_ServerSideProvider) != 0,
          "root ProviderOptions includes ServerSideProvider");

    WinComPtr<IRawElementProviderSimple> hostRaw;
    CHECK(SUCCEEDED(rootSimple->get_HostRawElementProvider(hostRaw.put())) && hostRaw,
          "root get_HostRawElementProvider returns UiaHostProviderFromHwnd");
    hostRaw.reset();

    int32_t visited = 0;
    CHECK(uia_verify_all_exposed_physical_bounds_and_links(host, rootFrag.get(), nullptr, &visited, 0),
          "all Counter exposed providers match physical screen coords, RuntimeIds & fragment links at 1x");
    CHECK_EQ_I32(visited, prism_a11y_tree_exposed_count(prism_windows_host_get_a11y_tree(host)),
                 "Fragment traversal visited every exposed Counter node");

    WinComPtr<IRawElementProviderSimple> counterSimple =
        uia_find_recursive(rootFrag.get(), UIA_GroupControlTypeId, L"group", L"Counter", 0);
    WinComPtr<IRawElementProviderSimple> incSimple =
        uia_find_recursive(rootFrag.get(), UIA_ButtonControlTypeId, L"button", L"Increment", 0);
    WinComPtr<IRawElementProviderSimple> themeSimple =
        uia_find_recursive(rootFrag.get(), UIA_ButtonControlTypeId, L"button", L"Theme", 0);
    CHECK(counterSimple && incSimple && themeSimple,
          "Counter, Increment, and Theme providers discovered via IRawElementProviderFragment::Navigate");

    /* Non-root provider must NOT expose IRawElementProviderFragmentRoot or HostRawElementProvider. */
    WinComPtr<IRawElementProviderFragmentRoot> badRoot;
    CHECK(incSimple->QueryInterface(
              __uuidof(IRawElementProviderFragmentRoot),
              reinterpret_cast<void **>(badRoot.put())) == E_NOINTERFACE,
          "non-root button does not expose IRawElementProviderFragmentRoot");
    WinComPtr<IRawElementProviderSimple> incHostRaw;
    CHECK(SUCCEEDED(incSimple->get_HostRawElementProvider(incHostRaw.put())) && !incHostRaw,
          "non-root button get_HostRawElementProvider == nullptr");

    inc_id = prism_windows_a11y_provider_node_id(incSimple.get());
    theme_id = prism_windows_a11y_provider_node_id(themeSimple.get());
    CHECK(inc_id >= 1 && theme_id >= 1 && inc_id != theme_id, "distinct positive node IDs");

    /* Check initial Counter value via IValueProvider & Increment enabled/patterns. */
    WinComPtr<IUnknown> cntValUnk;
    WinComPtr<IValueProvider> cntVal;
    CHECK(SUCCEEDED(counterSimple->GetPatternProvider(UIA_ValuePatternId, cntValUnk.put())) && cntValUnk,
          "Counter exposes IValueProvider");
    CHECK(SUCCEEDED(cntValUnk->QueryInterface(
              __uuidof(IValueProvider), reinterpret_cast<void **>(cntVal.put()))) &&
              cntVal,
          "QI IValueProvider on Counter");
    WinBstr initVal;
    CHECK(SUCCEEDED(cntVal->get_Value(initVal.put())) && initVal.b != nullptr &&
              std::wcscmp(initVal.b, L"Count: 0") == 0,
          "Counter initial IValueProvider::get_Value == 'Count: 0'");

    bool incEnabled = false;
    CHECK(uia_get_bool_prop(incSimple.get(), UIA_IsEnabledPropertyId, &incEnabled) && incEnabled,
          "Increment IsEnabled == true");
    WinComPtr<IUnknown> incValUnk;
    CHECK(SUCCEEDED(incSimple->GetPatternProvider(UIA_ValuePatternId, incValUnk.put())) && !incValUnk,
          "Increment does not expose IValueProvider");

    /* Verify exact physical BoundingRectangle & ElementProviderFromPoint hit-test on Increment. */
    WinComPtr<IRawElementProviderFragment> incFrag;
    WinComPtr<IRawElementProviderFragment> themeFrag;
    CHECK(SUCCEEDED(incSimple->QueryInterface(
              __uuidof(IRawElementProviderFragment), reinterpret_cast<void **>(incFrag.put()))) &&
              incFrag,
          "QI IRawElementProviderFragment on Increment");
    CHECK(SUCCEEDED(themeSimple->QueryInterface(
              __uuidof(IRawElementProviderFragment), reinterpret_cast<void **>(themeFrag.put()))) &&
              themeFrag,
          "QI IRawElementProviderFragment on Theme");

    POINT origin = {0, 0};
    CHECK(ClientToScreen(hwnd, &origin) != FALSE, "ClientToScreen succeeded");
    UiaRect incRect = {};
    CHECK(SUCCEEDED(incFrag->get_BoundingRectangle(&incRect)), "Increment get_BoundingRectangle");
    CHECK(std::fabs(incRect.left - (static_cast<double>(origin.x) + 16.0)) < 0.05 &&
              std::fabs(incRect.top - (static_cast<double>(origin.y) + 56.0)) < 0.05 &&
              std::fabs(incRect.width - 160.0) < 0.05 &&
              std::fabs(incRect.height - 40.0) < 0.05,
          "Increment physical BoundingRectangle matches (origin+16, origin+56, 160, 40) at 1x");

    WinComPtr<IRawElementProviderFragment> hitFrag;
    CHECK(SUCCEEDED(root->ElementProviderFromPoint(
              incRect.left + incRect.width * 0.5,
              incRect.top + incRect.height * 0.5,
              hitFrag.put())) &&
              hitFrag.get() == incFrag.get(),
          "ElementProviderFromPoint at Increment center returns Increment provider");

    /* 2. Real IInvokeProvider::Invoke() on Increment updates Counter value AND backing pixels! */
    int32_t pw = 0, ph = 0;
    prism_windows_host_get_physical_size(host, &pw, &ph);
    size_t pbytes = static_cast<size_t>(pw) * static_cast<size_t>(ph) * 4U;
    std::vector<uint8_t> px_before(pbytes, 0);
    std::vector<uint8_t> px_after(pbytes, 0);
    CHECK_EQ_I32(prism_windows_host_read_pixels(host, px_before.data(), pbytes), PRISM_OK, "read Counter px_before");

    WinComPtr<IUnknown> incInvokeUnk;
    WinComPtr<IInvokeProvider> incInvoke;
    CHECK(SUCCEEDED(incSimple->GetPatternProvider(UIA_InvokePatternId, incInvokeUnk.put())) && incInvokeUnk,
          "Increment exposes IInvokeProvider");
    CHECK(SUCCEEDED(incInvokeUnk->QueryInterface(
              __uuidof(IInvokeProvider), reinterpret_cast<void **>(incInvoke.put()))) &&
              incInvoke,
          "QI IInvokeProvider on Increment");

    CHECK(SUCCEEDED(incInvoke->Invoke()), "Increment IInvokeProvider::Invoke() succeeded");
    WinBstr val1;
    CHECK(SUCCEEDED(cntVal->get_Value(val1.put())) && val1.b != nullptr &&
              std::wcscmp(val1.b, L"Count: 1") == 0,
          "Counter IValueProvider::get_Value updated to 'Count: 1' after Invoke()");

    CHECK_EQ_I32(prism_windows_host_read_pixels(host, px_after.data(), pbytes), PRISM_OK, "read Counter px_after");
    const prism_a11y_node_t *cnt_node =
        prism_a11y_tree_find(prism_windows_host_get_a11y_tree(host),
                             prism_windows_a11y_provider_node_id(counterSimple.get()));
    CHECK(cnt_node != nullptr, "Counter node in mirror tree");
    int32_t diff_cnt = count_differing_pixels(
        px_before.data(),
        px_after.data(),
        pw,
        ph,
        static_cast<int32_t>(std::floor(cnt_node->bounds.x)),
        static_cast<int32_t>(std::floor(cnt_node->bounds.y)),
        static_cast<int32_t>(std::ceil(cnt_node->bounds.x + cnt_node->bounds.width)),
        static_cast<int32_t>(std::ceil(cnt_node->bounds.y + cnt_node->bounds.height)));
    CHECK(diff_cnt > 0, "Counter backing pixels visibly changed inside BoundingRectangle region");

    /* 3. Theme IInvokeProvider::Invoke() toggles ToggleState with 0 layout patches & O(1) upsert. */
    WinComPtr<IUnknown> themeInvokeUnk;
    WinComPtr<IInvokeProvider> themeInvoke;
    CHECK(SUCCEEDED(themeSimple->GetPatternProvider(UIA_InvokePatternId, themeInvokeUnk.put())) &&
              themeInvokeUnk &&
              SUCCEEDED(themeInvokeUnk->QueryInterface(
                  __uuidof(IInvokeProvider), reinterpret_cast<void **>(themeInvoke.put()))) &&
              themeInvoke,
          "Theme exposes IInvokeProvider");
    int32_t toggle_before = -1, toggle_after = -1;
    CHECK(uia_get_i32_prop(themeSimple.get(), UIA_ToggleToggleStatePropertyId, &toggle_before) &&
              toggle_before == ToggleState_Off,
          "Theme initially ToggleState_Off");
    CHECK(SUCCEEDED(themeInvoke->Invoke()), "Theme Invoke() succeeded");
    CHECK(uia_get_i32_prop(themeSimple.get(), UIA_ToggleToggleStatePropertyId, &toggle_after) &&
              toggle_after == ToggleState_On,
          "Theme updated to ToggleState_On after Invoke()");
    prism_frame_stats_t fstats = {};
    CHECK_EQ_I32(prism_windows_host_get_frame_stats(host, &fstats), PRISM_OK, "frame stats after Theme Invoke");
    CHECK_EQ_I32(fstats.layout_patches, 0, "Theme toggle caused 0 layout patches");
    const prism_a11y_tree_t *tree = prism_windows_host_get_a11y_tree(host);
    CHECK_EQ_I32(tree->last_upsert_count, 1, "Theme toggle emitted strictly 1 a11y upsert");
    CHECK_EQ_I32(tree->last_remove_count, 0, "Theme toggle emitted 0 a11y removes");

    /* IdleTick emits strictly 0 a11y updates. */
    prism_windows_host_stats_t st_pre_idle = prism_windows_host_get_stats(host);
    prism_host_event_t ev_idle = prism_event_idle_tick();
    CHECK_EQ_I32(prism_windows_host_dispatch_event(host, &ev_idle), PRISM_OK, "IdleTick ok");
    CHECK_EQ_I32(prism_windows_host_get_stats(host).a11y_update_calls, st_pre_idle.a11y_update_calls,
                 "IdleTick emits 0 a11y updates");

    /* 4. Ordered focus transfer via SetFocus() + chained focus inside UiaRaiseAutomationEvent observer (D-04). */
    prism_windows_host_clear_a11y_focus_notifications(host);
    obs.call_count = 0;
    obs.query_ok_count = 0;
    obs.reentrancy_errors = 0;
    obs.chain_target_node_id = theme_id;
    obs.chain_fired = 0;

    CHECK(SUCCEEDED(incFrag->SetFocus()), "Increment SetFocus() succeeded (chaining to Theme)");
    WinComPtr<IRawElementProviderFragment> focusedFrag;
    CHECK(SUCCEEDED(root->GetFocus(focusedFrag.put())) && focusedFrag.get() == themeFrag.get(),
          "root->GetFocus() == Theme after chained SetFocus()");
    bool themeHasFocus = false, incHasFocus = true;
    CHECK(uia_get_bool_prop(themeSimple.get(), UIA_HasKeyboardFocusPropertyId, &themeHasFocus) && themeHasFocus,
          "Theme HasKeyboardFocus == true");
    CHECK(uia_get_bool_prop(incSimple.get(), UIA_HasKeyboardFocusPropertyId, &incHasFocus) && !incHasFocus,
          "Increment HasKeyboardFocus == false");

    CHECK_EQ_I32(prism_windows_host_get_a11y_focus_notification_count(host), 2,
                 "exact 2 UiaRaiseAutomationEvent focus notifications posted in order");
    prism_windows_a11y_focus_notif_t fn0 = {}, fn1 = {};
    CHECK_EQ_I32(prism_windows_host_get_a11y_focus_notification(host, 0, &fn0), PRISM_OK, "read focus notif 0");
    CHECK_EQ_I32(prism_windows_host_get_a11y_focus_notification(host, 1, &fn1), PRISM_OK, "read focus notif 1");
    CHECK_EQ_I32(fn0.previous_id, 0, "notif 0 prev == 0");
    CHECK_EQ_I32(fn0.current_id, inc_id, "notif 0 cur == inc_id");
    CHECK(SUCCEEDED(static_cast<HRESULT>(fn0.uia_hr)), "notif 0 UiaRaiseAutomationEvent SUCCEEDED");
    CHECK_EQ_I32(fn1.previous_id, inc_id, "notif 1 prev == inc_id");
    CHECK_EQ_I32(fn1.current_id, theme_id, "notif 1 cur == theme_id");
    CHECK(SUCCEEDED(static_cast<HRESULT>(fn1.uia_hr)), "notif 1 UiaRaiseAutomationEvent SUCCEEDED");
    CHECK_EQ_I32(obs.call_count, 2, "focus observer ran twice");
    CHECK_EQ_I32(obs.query_ok_count, 2, "synchronous bridge query inside UIA focus notification succeeded (in_host_callback==0)");
    CHECK_EQ_I32(obs.reentrancy_errors, 0, "0 reentrancy errors during chained UIA focus notifications");

    /* 5. Real WM_DPICHANGED (1.25x & 2.0x) + DeviceRemoved/RecoverDevice physical BoundingRectangle parity. */
    CHECK_EQ_I32(prism_windows_host_trigger_dpi_changed(host, 1.25), PRISM_OK, "WM_DPICHANGED to 1.25x");
    int32_t vis_125 = 0;
    CHECK(uia_verify_all_exposed_physical_bounds_and_links(host, rootFrag.get(), nullptr, &vis_125, 0),
          "all Counter providers match physical BoundingRectangle at 1.25x DPI");
    UiaRect incRect125 = {};
    CHECK(SUCCEEDED(incFrag->get_BoundingRectangle(&incRect125)), "Increment BoundingRectangle at 1.25x");
    CHECK(std::fabs(incRect125.width - 200.0) < 0.1 && std::fabs(incRect125.height - 50.0) < 0.1,
          "Increment physical size == 200x50 at 1.25x DPI");

    CHECK_EQ_I32(prism_windows_host_trigger_dpi_changed(host, 2.0), PRISM_OK, "WM_DPICHANGED to 2.0x");
    int32_t vis_2x = 0;
    CHECK(uia_verify_all_exposed_physical_bounds_and_links(host, rootFrag.get(), nullptr, &vis_2x, 0),
          "all Counter providers match physical BoundingRectangle at 2.0x DPI");
    UiaRect incRect2x = {};
    CHECK(SUCCEEDED(incFrag->get_BoundingRectangle(&incRect2x)), "Increment BoundingRectangle at 2.0x");
    CHECK(std::fabs(incRect2x.width - 320.0) < 0.1 && std::fabs(incRect2x.height - 80.0) < 0.1,
          "Increment physical size == 320x80 at 2.0x DPI");

    CHECK_EQ_I32(prism_windows_host_inject_device_removed(host), PRISM_OK, "inject device removed");
    CHECK_EQ_I32(prism_windows_host_recover_device(host), PRISM_OK, "recover device");
    int32_t vis_rec = 0;
    CHECK(uia_verify_all_exposed_physical_bounds_and_links(host, rootFrag.get(), nullptr, &vis_rec, 0),
          "all Counter providers remain intact after DeviceRemoved + RecoverDevice");

    /* 6. Close & destroy while retaining strong COM refs: negative controls return UIA_E_ELEMENTNOTAVAILABLE & 0 UAF! */
    prism_host_event_t ev_close = prism_event_close();
    CHECK_EQ_I32(prism_windows_host_dispatch_event(host, &ev_close), PRISM_OK, "HostEvent::Close ok");

    WinComPtr<IRawElementProviderFragmentRoot> closedRoot;
    CHECK(prism_windows_host_get_a11y_root_provider(host, closedRoot.put()) == UIA_E_ELEMENTNOTAVAILABLE,
          "closed window has no root provider");
    CHECK(incInvoke->Invoke() == UIA_E_ELEMENTNOTAVAILABLE,
          "closed-window retained IInvokeProvider returns UIA_E_ELEMENTNOTAVAILABLE");
    UiaRect closedRect = {};
    CHECK(incFrag->get_BoundingRectangle(&closedRect) == UIA_E_ELEMENTNOTAVAILABLE,
          "closed-window retained BoundingRectangle returns UIA_E_ELEMENTNOTAVAILABLE");
    WinVariant closedProp;
    CHECK(incSimple->GetPropertyValue(UIA_NamePropertyId, &closedProp.v) == UIA_E_ELEMENTNOTAVAILABLE,
          "closed-window retained GetPropertyValue returns UIA_E_ELEMENTNOTAVAILABLE");

    prism_session_diagnostics_t final_diag = {};
    prism_windows_host_stats_t final_stats = {};
    size_t leaked = prism_windows_host_destroy(host, &final_diag, &final_stats);
    host = nullptr;
    CHECK_EQ_I32(static_cast<int32_t>(leaked), 0, "Counter pool leaked 0");
    CHECK_EQ_I32(final_diag.a11y_clean, 1, "Counter a11y_clean == 1");
    CHECK_EQ_I32(final_diag.is_strictly_clean, 1, "Counter is_strictly_clean == 1");
    CHECK_EQ_I32(final_stats.dw_live_count, 0, "Counter dw_live == 0");
    CHECK_EQ_I32(final_stats.a11y_live_node_count, 0, "Counter a11y_live_node_count == 0");
    CHECK_EQ_I32(final_stats.a11y_provider_live_count, 0, "Counter a11y_provider_live_count == 0");
    CHECK_EQ_I32(final_stats.a11y_decode_errors, 0, "Counter a11y_decode_errors == 0");
    CHECK_EQ_I32(final_stats.a11y_reentrancy_errors, 0, "Counter a11y_reentrancy_errors == 0");

    /* Post-destroy COM safety: calling methods on retained COM pointers after host free never crashes! */
    CHECK(incInvoke->Invoke() == UIA_E_ELEMENTNOTAVAILABLE, "post-destroy Invoke returns UIA_E_ELEMENTNOTAVAILABLE");
    CHECK(incFrag->SetFocus() == UIA_E_ELEMENTNOTAVAILABLE, "post-destroy SetFocus returns UIA_E_ELEMENTNOTAVAILABLE");
    CHECK(incFrag->get_BoundingRectangle(&closedRect) == UIA_E_ELEMENTNOTAVAILABLE,
          "post-destroy BoundingRectangle returns UIA_E_ELEMENTNOTAVAILABLE");
    WinComPtr<IRawElementProviderFragment> deadNav;
    CHECK(incFrag->Navigate(NavigateDirection_Parent, deadNav.put()) == UIA_E_ELEMENTNOTAVAILABLE,
          "post-destroy Navigate returns UIA_E_ELEMENTNOTAVAILABLE");
  } /* All WinComPtr COM refs Release() here! */

  CHECK_EQ_I32(prism_windows_a11y_live_provider_count(), 0,
               "0 COM leaks: global UIA Provider live count == 0 after Counter teardown");
  CHECK_EQ_I32(prism_windows_text_global_live_count(), 0, "dw_live == 0 after Counter teardown");

  std::printf("  [ok] m03_1_windows_uia_counter_wm_getobject_coords_actions_focus_and_zero_com_leak "
              "(uia_live=%d, dw_live=%d)\n",
              prism_windows_a11y_live_provider_count(),
              prism_windows_text_global_live_count());
}

/* ---- Test 24 (Q-06 M-03.1, R-05): APP_KIND_WORKSPACE all 13 roles, 5 actions, 100k bound, DPI/scroll/split, modal isolation & 0 COM leak ---- */

static void test_m03_1_windows_uia_workspace_all_13_roles_5_actions_100k_bound_dpi_scroll_modal_and_zero_com_leak(void) {
  g_tests_run += 1;

  CHECK_EQ_I32(prism_windows_a11y_live_provider_count(), 0, "uia_live == 0 before Workspace test");
  CHECK_EQ_I32(prism_windows_text_global_live_count(), 0, "dw_live == 0 before Workspace test");

  prism_windows_host_config_t cfg = prism_windows_host_default_config(PRISM_APP_KIND_WORKSPACE);
  cfg.logical_width = 960.0;
  cfg.logical_height = 600.0;
  cfg.scale_factor = 1.0;
  cfg.requested_backend = PRISM_WINDOWS_BACKEND_AUTO;

  prism_windows_host_t *host = prism_windows_host_create(&cfg);
  CHECK(host != nullptr, "create Windows Workspace host for UIA test");

  win_a11y_focus_obs_ctx_t obs = {};
  obs.host = host;
  prism_windows_host_set_a11y_focus_observer(host, win_a11y_test_focus_observer, &obs);

  CHECK_EQ_I32(prism_windows_host_render_frame(host), PRISM_OK, "render Workspace frame 0");
  HWND hwnd = prism_windows_host_get_hwnd(host);
  CHECK(hwnd != nullptr, "Workspace HWND valid");
  uia_client_probe_args_t ws_uia_probe = {};
  CHECK(run_real_uia_client_wm_getobject_probe(hwnd, &ws_uia_probe),
        "real IUIAutomation::ElementFromHandle succeeded on Workspace HWND");
  CHECK(prism_windows_host_get_stats(host).a11y_wm_getobject_count >= 1, "Workspace WM_GETOBJECT handled");

  uint32_t roles_seen_mask = 0U;
  int32_t peak_live_providers = 0;

  {
    WinComPtr<IRawElementProviderFragmentRoot> root;
    WinComPtr<IRawElementProviderFragment> rootFrag;
    CHECK(SUCCEEDED(prism_windows_host_get_a11y_root_provider(host, root.put())) && root,
          "get Workspace IRawElementProviderFragmentRoot");
    CHECK(SUCCEEDED(root->QueryInterface(
              __uuidof(IRawElementProviderFragment),
              reinterpret_cast<void **>(rootFrag.put()))) &&
              rootFrag,
          "QI IRawElementProviderFragment on Workspace root");

    int32_t vis0 = 0;
    CHECK(uia_verify_all_exposed_physical_bounds_and_links(host, rootFrag.get(), nullptr, &vis0, 0),
          "all initial Workspace UIA providers match physical screen bounds at 1x");

    /* 1. Verify initial 10 of 13 roles (Menu, MenuItem, Dialog verified below) & 100,000-row constant Provider bound. */
    CHECK_EQ_I32(uia_count_recursive(rootFrag.get(), UIA_WindowControlTypeId, L"window", 0), 1, "1 Window");
    CHECK_EQ_I32(uia_count_recursive(rootFrag.get(), UIA_PaneControlTypeId, L"split group", 0), 1, "1 SplitGroup");
    CHECK(uia_count_recursive(rootFrag.get(), UIA_GroupControlTypeId, L"group", 0) >= 3, ">= 3 Group");
    CHECK_EQ_I32(uia_count_recursive(rootFrag.get(), UIA_ListControlTypeId, L"list", 0), 1, "1 List");
    CHECK_EQ_I32(uia_count_recursive(rootFrag.get(), UIA_TreeItemControlTypeId, L"tree item", 0), 11, "11 TreeItem");
    CHECK_EQ_I32(uia_count_recursive(rootFrag.get(), UIA_TableControlTypeId, L"table", 0), 1, "1 Table");
    CHECK(uia_count_recursive(rootFrag.get(), UIA_DataItemControlTypeId, L"row", 0) >= 10, ">= 10 visible Row");
    CHECK(uia_count_recursive(rootFrag.get(), UIA_CustomControlTypeId, L"cell", 0) >= 30, ">= 30 Cell");
    CHECK(uia_count_recursive(rootFrag.get(), UIA_EditControlTypeId, L"text field", 0) >= 5, ">= 5 TextField");
    CHECK(uia_count_recursive(rootFrag.get(), UIA_ButtonControlTypeId, L"button", 0) >= 9, ">= 9 Button");
    roles_seen_mask |= (1U << 0) | (1U << 1) | (1U << 2) | (1U << 3) | (1U << 4) |
                       (1U << 5) | (1U << 6) | (1U << 7) | (1U << 8) | (1U << 9);

    int32_t live_init = prism_windows_a11y_live_provider_count();
    peak_live_providers = live_init;
    CHECK(live_init > 20 && live_init <= 160,
          "100,000-row Workspace live COM Provider count strictly bounded <= 160");

    WinComPtr<IRawElementProviderSimple> tableSimple =
        uia_find_recursive(rootFrag.get(), UIA_TableControlTypeId, L"table", L"Workspace Table", 0);
    WinComPtr<IRawElementProviderSimple> navListSimple =
        uia_find_recursive(rootFrag.get(), UIA_ListControlTypeId, L"list", L"Navigation Tree", 0);
    WinComPtr<IRawElementProviderSimple> row0Simple =
        uia_find_recursive(rootFrag.get(), UIA_DataItemControlTypeId, L"row", L"Row #0", 0);
    WinComPtr<IRawElementProviderSimple> editor0Simple =
        uia_find_recursive(rootFrag.get(), UIA_EditControlTypeId, L"text field", L"Editor #0", 0);
    WinComPtr<IRawElementProviderSimple> inspect1Simple =
        uia_find_recursive(rootFrag.get(), UIA_ButtonControlTypeId, L"button", L"Inspect #1", 0);
    WinComPtr<IRawElementProviderSimple> modalBtnSimple =
        uia_find_recursive(rootFrag.get(), UIA_ButtonControlTypeId, L"button", L"Modal", 0);
    WinComPtr<IRawElementProviderSimple> reorderBtnSimple =
        uia_find_recursive(rootFrag.get(), UIA_ButtonControlTypeId, L"button", L"Reorder", 0);
    WinComPtr<IRawElementProviderSimple> menuBtnSimple =
        uia_find_recursive(rootFrag.get(), UIA_ButtonControlTypeId, L"button", L"Menu", 0);
    WinComPtr<IRawElementProviderSimple> archiveSimple =
        uia_find_recursive(rootFrag.get(), UIA_TreeItemControlTypeId, L"tree item", L"Archive", 0);
    WinComPtr<IRawElementProviderSimple> statusSimple =
        uia_find_recursive(rootFrag.get(), UIA_GroupControlTypeId, L"group", L"Workspace Status", 0);

    CHECK(tableSimple && navListSimple && row0Simple && editor0Simple && inspect1Simple &&
              modalBtnSimple && reorderBtnSimple && menuBtnSimple && archiveSimple && statusSimple,
          "all core Workspace UIA providers discovered");

    /* Verify IGridProvider / IGridItemProvider metadata on 100,000-row Workspace Table. */
    WinComPtr<IUnknown> gridUnk;
    WinComPtr<IGridProvider> tableGrid;
    CHECK(SUCCEEDED(tableSimple->GetPatternProvider(UIA_GridPatternId, gridUnk.put())) && gridUnk &&
              SUCCEEDED(gridUnk->QueryInterface(
                  __uuidof(IGridProvider), reinterpret_cast<void **>(tableGrid.put()))) &&
              tableGrid,
          "Workspace Table exposes IGridProvider");
    int tbl_rows = 0, tbl_cols = 0;
    CHECK(SUCCEEDED(tableGrid->get_RowCount(&tbl_rows)) && tbl_rows == 100000,
          "Workspace Table IGridProvider::get_RowCount == 100000");
    CHECK(SUCCEEDED(tableGrid->get_ColumnCount(&tbl_cols)) && tbl_cols == 3,
          "Workspace Table IGridProvider::get_ColumnCount == 3");

    WinComPtr<IRawElementProviderSimple> cell00;
    CHECK(SUCCEEDED(tableGrid->GetItem(0, 0, cell00.put())) && cell00,
          "Workspace Table GetItem(0, 0) returns mounted Cell");
    WinComPtr<IUnknown> cellItemUnk;
    WinComPtr<IGridItemProvider> cellItem;
    CHECK(SUCCEEDED(cell00->GetPatternProvider(UIA_GridItemPatternId, cellItemUnk.put())) && cellItemUnk &&
              SUCCEEDED(cellItemUnk->QueryInterface(
                  __uuidof(IGridItemProvider), reinterpret_cast<void **>(cellItem.put()))) &&
              cellItem,
          "Cell exposes IGridItemProvider");
    int c_row = -1, c_col = -1;
    CHECK(SUCCEEDED(cellItem->get_Row(&c_row)) && c_row == 0, "Cell(0,0) get_Row == 0");
    CHECK(SUCCEEDED(cellItem->get_Column(&c_col)) && c_col == 0, "Cell(0,0) get_Column == 0");
    WinComPtr<IRawElementProviderSimple> c_grid;
    CHECK(SUCCEEDED(cellItem->get_ContainingGrid(c_grid.put())) && c_grid.get() == tableSimple.get(),
          "Cell(0,0) get_ContainingGrid == Workspace Table");
    c_grid.reset();
    cellItem.reset();
    cellItemUnk.reset();
    cell00.reset();

    WinComPtr<IUnknown> navGridUnk;
    WinComPtr<IGridProvider> navGrid;
    CHECK(SUCCEEDED(navListSimple->GetPatternProvider(UIA_GridPatternId, navGridUnk.put())) && navGridUnk &&
              SUCCEEDED(navGridUnk->QueryInterface(
                  __uuidof(IGridProvider), reinterpret_cast<void **>(navGrid.put()))) &&
              navGrid,
          "Navigation Tree exposes IGridProvider");
    int nav_rows = 0;
    CHECK(SUCCEEDED(navGrid->get_RowCount(&nav_rows)) && nav_rows == 11,
          "Navigation Tree initial row_count == 11");

    /* 2. Action 1 (SetFocus) + Action 2 (IValueProvider::SetValue with Emoji & embedded NUL) + ITextProvider selection + pixels. */
    WinComPtr<IRawElementProviderFragment> editor0Frag;
    CHECK(SUCCEEDED(editor0Simple->QueryInterface(
              __uuidof(IRawElementProviderFragment),
              reinterpret_cast<void **>(editor0Frag.put()))) &&
              editor0Frag,
          "QI IRawElementProviderFragment on Editor #0");
    CHECK(SUCCEEDED(editor0Frag->SetFocus()), "Editor #0 SetFocus() succeeded");
    WinComPtr<IRawElementProviderFragment> curFocus;
    CHECK(SUCCEEDED(root->GetFocus(curFocus.put())) && curFocus.get() == editor0Frag.get(),
          "root->GetFocus() == Editor #0");
    curFocus.reset();

    /* CaretBlinkTick emits 0 a11y updates. */
    prism_windows_host_stats_t st_pre_blink = prism_windows_host_get_stats(host);
    CHECK_EQ_I32(prism_windows_host_send_caret_blink_tick(host), PRISM_OK, "CaretBlinkTick ok");
    CHECK_EQ_I32(prism_windows_host_get_stats(host).a11y_update_calls, st_pre_blink.a11y_update_calls,
                 "CaretBlinkTick emits 0 a11y updates");

    WinComPtr<IUnknown> edValUnk;
    WinComPtr<IValueProvider> edVal;
    CHECK(SUCCEEDED(editor0Simple->GetPatternProvider(UIA_ValuePatternId, edValUnk.put())) && edValUnk &&
              SUCCEEDED(edValUnk->QueryInterface(
                  __uuidof(IValueProvider), reinterpret_cast<void **>(edVal.put()))) &&
              edVal,
          "Editor #0 exposes IValueProvider");
    BOOL edReadOnly = TRUE;
    CHECK(SUCCEEDED(edVal->get_IsReadOnly(&edReadOnly)) && edReadOnly == FALSE,
          "Editor #0 IsReadOnly == FALSE");
    bool ed0IsPwd = true;
    CHECK(uia_get_bool_prop(editor0Simple.get(), UIA_IsPasswordPropertyId, &ed0IsPwd) && !ed0IsPwd,
          "Editor #0 non-secure UIA_IsPasswordPropertyId == false");
    WinBstr edInit;
    CHECK(SUCCEEDED(edVal->get_Value(edInit.put())) && edInit.b != nullptr &&
              std::wcscmp(edInit.b, L"Hello") == 0,
          "Editor #0 initial value == 'Hello'");

    int32_t pw1 = 0, ph1 = 0;
    prism_windows_host_get_physical_size(host, &pw1, &ph1);
    size_t bytes1 = static_cast<size_t>(pw1) * static_cast<size_t>(ph1) * 4U;
    std::vector<uint8_t> px_before(bytes1, 0);
    std::vector<uint8_t> px_after(bytes1, 0);
    CHECK_EQ_I32(prism_windows_host_read_pixels(host, px_before.data(), bytes1), PRISM_OK, "read Workspace px_before");

    /* Standard LPCWSTR IValueProvider::SetValue with Emoji surrogate pair. */
    const wchar_t emoji_cstr[] = {L'W', L'i', L'n', L' ', 0xD83D, 0xDE00, L'!', L'\0'};
    CHECK(SUCCEEDED(edVal->SetValue(emoji_cstr)), "IValueProvider::SetValue(LPCWSTR with Emoji) succeeded");
    WinBstr edAfterEmoji;
    CHECK(SUCCEEDED(edVal->get_Value(edAfterEmoji.put())) && edAfterEmoji.b != nullptr &&
              SysStringLen(edAfterEmoji.b) == 7 &&
              u16_equals_units(reinterpret_cast<const uint16_t *>(edAfterEmoji.b),
                               7,
                               reinterpret_cast<const uint16_t *>(emoji_cstr),
                               7),
          "IValueProvider::get_Value preserved Emoji surrogate pair verbatim");

    /* Explicit-length BSTR SetValue preserving embedded NUL + Emoji surrogate pair. */
    const uint16_t payload_units[5] = {'A', 0x0000U, 0xD83DU, 0xDE00U, '!'};
    WinBstr payloadBstr(SysAllocStringLen(reinterpret_cast<const OLECHAR *>(payload_units), 5));
    CHECK(payloadBstr.b != nullptr, "alloc 5-unit BSTR with embedded NUL & Emoji");
    CHECK(SUCCEEDED(prism_windows_a11y_value_provider_set_bstr(edVal.get(), payloadBstr.b)),
          "SetValue BSTR with embedded NUL & Emoji succeeded");
    WinBstr edReadNul;
    CHECK(SUCCEEDED(edVal->get_Value(edReadNul.put())) && edReadNul.b != nullptr &&
              SysStringLen(edReadNul.b) == 5 &&
              u16_equals_units(reinterpret_cast<const uint16_t *>(edReadNul.b), 5, payload_units, 5),
          "IValueProvider::get_Value preserved embedded NUL and Emoji surrogate pair verbatim");

    /* Verify ITextProvider::GetSelection before & after Ctrl+A (with 0 COM leaks of ITextRangeProvider). */
    {
      WinComPtr<IUnknown> edTextUnk;
      WinComPtr<ITextProvider> edText;
      CHECK(SUCCEEDED(editor0Simple->GetPatternProvider(UIA_TextPatternId, edTextUnk.put())) && edTextUnk &&
                SUCCEEDED(edTextUnk->QueryInterface(
                    __uuidof(ITextProvider), reinterpret_cast<void **>(edText.put()))) &&
                edText,
            "Editor #0 exposes ITextProvider");
      WinComPtr<ITextRangeProvider> docRange;
      CHECK(SUCCEEDED(edText->get_DocumentRange(docRange.put())) && docRange, "get_DocumentRange ok");

      WinSafeArray selBefore;
      CHECK(SUCCEEDED(edText->GetSelection(selBefore.put())) && selBefore.sa != nullptr,
            "GetSelection before Ctrl+A ok");
      IUnknown *selUnk0 = nullptr;
      LONG sidx = 0;
      CHECK(SUCCEEDED(SafeArrayGetElement(selBefore.sa, &sidx, &selUnk0)) && selUnk0 != nullptr,
            "extract ITextRangeProvider from GetSelection SAFEARRAY");
      WinComPtr<IUnknown> selUnkHolder(selUnk0);
      WinComPtr<ITextRangeProvider> selRange0;
      CHECK(SUCCEEDED(selUnkHolder->QueryInterface(
                __uuidof(ITextRangeProvider), reinterpret_cast<void **>(selRange0.put()))) &&
                selRange0,
            "QI ITextRangeProvider");
      int cmp_end = -999;
      CHECK(SUCCEEDED(selRange0->CompareEndpoints(
                TextPatternRangeEndpoint_Start, docRange.get(), TextPatternRangeEndpoint_End, &cmp_end)) &&
                cmp_end == 0,
            "caret at UTF-16 offset 5 (DocumentRange End) after SetValue");
      WinBstr selTxt0;
      CHECK(SUCCEEDED(selRange0->GetText(-1, selTxt0.put())) && selTxt0.b != nullptr &&
                SysStringLen(selTxt0.b) == 0,
            "collapsed selection GetText length == 0");

      /* Send Ctrl+A -> selection covers all 5 UTF-16 code units including embedded NUL & Emoji! */
      CHECK_EQ_I32(prism_windows_host_send_win32_key_down(host, 'A', PRISM_MODIFIER_CTRL, 0),
                   PRISM_OK, "Ctrl+A on Editor #0");
      WinSafeArray selAfter;
      CHECK(SUCCEEDED(edText->GetSelection(selAfter.put())) && selAfter.sa != nullptr,
            "GetSelection after Ctrl+A ok");
      IUnknown *selUnk1 = nullptr;
      CHECK(SUCCEEDED(SafeArrayGetElement(selAfter.sa, &sidx, &selUnk1)) && selUnk1 != nullptr,
            "extract post-Ctrl+A ITextRangeProvider");
      WinComPtr<IUnknown> selUnkHolder1(selUnk1);
      WinComPtr<ITextRangeProvider> selRange1;
      CHECK(SUCCEEDED(selUnkHolder1->QueryInterface(
                __uuidof(ITextRangeProvider), reinterpret_cast<void **>(selRange1.put()))) &&
                selRange1,
            "QI post-Ctrl+A ITextRangeProvider");
      WinBstr selTxt1;
      CHECK(SUCCEEDED(selRange1->GetText(-1, selTxt1.put())) && selTxt1.b != nullptr &&
                SysStringLen(selTxt1.b) == 5 &&
                u16_equals_units(reinterpret_cast<const uint16_t *>(selTxt1.b), 5, payload_units, 5),
            "Ctrl+A ITextRangeProvider::GetText returns exact 5 UTF-16 units with embedded NUL & Emoji");
    }

    CHECK_EQ_I32(prism_windows_host_read_pixels(host, px_after.data(), bytes1), PRISM_OK, "read px after SetValue+Ctrl+A");
    const prism_a11y_node_t *ed_node =
        prism_a11y_tree_find(prism_windows_host_get_a11y_tree(host),
                             prism_windows_a11y_provider_node_id(editor0Simple.get()));
    CHECK(ed_node != nullptr, "Editor #0 node in mirror tree");
    int32_t ed_diff = count_differing_pixels(
        px_before.data(),
        px_after.data(),
        pw1,
        ph1,
        static_cast<int32_t>(std::floor(ed_node->bounds.x)),
        static_cast<int32_t>(std::floor(ed_node->bounds.y)),
        static_cast<int32_t>(std::ceil(ed_node->bounds.x + ed_node->bounds.width)),
        static_cast<int32_t>(std::ceil(ed_node->bounds.y + ed_node->bounds.height)));
    CHECK(ed_diff > 20, "Editor #0 backing pixels visibly changed after SetValue + Ctrl+A");

    /* 3. Action 3 (Invoke): Inspect #1 & Context Menu (roles #11 Menu & #12 MenuItem). */
    {
      WinComPtr<IUnknown> u;
      WinComPtr<IInvokeProvider> inv;
      CHECK(SUCCEEDED(inspect1Simple->GetPatternProvider(UIA_InvokePatternId, u.put())) && u &&
                SUCCEEDED(u->QueryInterface(__uuidof(IInvokeProvider), reinterpret_cast<void **>(inv.put()))) &&
                inv,
            "Inspect #1 exposes IInvokeProvider");
      CHECK(SUCCEEDED(inv->Invoke()), "Inspect #1 Invoke() ok");
    }
    std::wstring statusVal;
    CHECK(uia_get_str_prop(statusSimple.get(), UIA_ValueValuePropertyId, &statusVal) &&
              statusVal.find(L"Inspect: 1") != std::wstring::npos,
          "Workspace Status updated to contain 'Inspect: 1'");

    {
      WinComPtr<IUnknown> u;
      WinComPtr<IInvokeProvider> inv;
      CHECK(SUCCEEDED(menuBtnSimple->GetPatternProvider(UIA_InvokePatternId, u.put())) && u &&
                SUCCEEDED(u->QueryInterface(__uuidof(IInvokeProvider), reinterpret_cast<void **>(inv.put()))) &&
                inv,
            "Menu button exposes IInvokeProvider");
      CHECK(SUCCEEDED(inv->Invoke()), "Menu button Invoke() opens ContextMenu");
    }
    CHECK_EQ_I32(uia_count_recursive(rootFrag.get(), UIA_MenuControlTypeId, L"menu", 0), 1,
                 "1 Menu exposed when ContextMenu open");
    CHECK_EQ_I32(uia_count_recursive(rootFrag.get(), UIA_MenuItemControlTypeId, L"menu item", 0), 3,
                 "3 MenuItem exposed when ContextMenu open");
    roles_seen_mask |= (1U << 10) | (1U << 11);

    {
      WinComPtr<IRawElementProviderSimple> pinItem =
          uia_find_recursive(rootFrag.get(), UIA_MenuItemControlTypeId, L"menu item", L"Pin Active Row", 0);
      CHECK(pinItem, "Pin Active Row MenuItem discovered");
      WinComPtr<IUnknown> u;
      WinComPtr<IInvokeProvider> inv;
      CHECK(SUCCEEDED(pinItem->GetPatternProvider(UIA_InvokePatternId, u.put())) && u &&
                SUCCEEDED(u->QueryInterface(__uuidof(IInvokeProvider), reinterpret_cast<void **>(inv.put()))) &&
                inv,
            "Pin Active Row exposes IInvokeProvider");
      CHECK(SUCCEEDED(inv->Invoke()), "Pin Active Row Invoke() ok");
    }
    CHECK_EQ_I32(uia_count_recursive(rootFrag.get(), UIA_MenuControlTypeId, L"menu", 0), 0,
                 "Menu unmounted after MenuItem Invoke");
    prism_workspace_snapshot_t snap = {};
    CHECK_EQ_I32(prism_windows_host_query_workspace_snapshot(host, &snap), PRISM_OK, "query snap after menu");
    CHECK(u16_equals_ascii(snap.last_menu_action_utf16, snap.last_menu_action_utf16_len, "pin-row"),
          "last_menu_action == pin-row");

    /* 4. Action 4 (IExpandCollapseProvider): Archive expands 11 -> 24, idempotent Expand, collapses 24 -> 11. */
    {
      WinComPtr<IUnknown> ecUnk;
      WinComPtr<IExpandCollapseProvider> ec;
      CHECK(SUCCEEDED(archiveSimple->GetPatternProvider(UIA_ExpandCollapsePatternId, ecUnk.put())) && ecUnk &&
                SUCCEEDED(ecUnk->QueryInterface(
                    __uuidof(IExpandCollapseProvider), reinterpret_cast<void **>(ec.put()))) &&
                ec,
            "Archive exposes IExpandCollapseProvider");
      ExpandCollapseState ecState = ExpandCollapseState_LeafNode;
      CHECK(SUCCEEDED(ec->get_ExpandCollapseState(&ecState)) && ecState == ExpandCollapseState_Collapsed,
            "Archive initially Collapsed");
      CHECK(SUCCEEDED(ec->Expand()), "Archive Expand() ok");
      CHECK(SUCCEEDED(ec->get_ExpandCollapseState(&ecState)) && ecState == ExpandCollapseState_Expanded,
            "Archive state == Expanded");
      CHECK(SUCCEEDED(navGrid->get_RowCount(&nav_rows)) && nav_rows == 24,
            "Navigation Tree row_count == 24 after Expand");
      CHECK(prism_windows_a11y_live_provider_count() <= 160, "live COM Providers <= 160 after Tree expand");
      CHECK(SUCCEEDED(ec->Expand()), "repeated Expand() is idempotent");
      CHECK(SUCCEEDED(navGrid->get_RowCount(&nav_rows)) && nav_rows == 24,
            "Navigation Tree row_count stays 24 on idempotent Expand");
      CHECK(SUCCEEDED(ec->Collapse()), "Archive Collapse() ok");
      CHECK(SUCCEEDED(ec->get_ExpandCollapseState(&ecState)) && ecState == ExpandCollapseState_Collapsed,
            "Archive restored to Collapsed");
      CHECK(SUCCEEDED(navGrid->get_RowCount(&nav_rows)) && nav_rows == 11,
            "Navigation Tree row_count == 11 after Collapse");
    }

    /* 5. Real WM_MOUSEWHEEL + SplitPane drag + 2.0x WM_DPICHANGED physical BoundingRectangle tracking. */
    UiaRect edRectBeforeScroll = {};
    CHECK(SUCCEEDED(editor0Frag->get_BoundingRectangle(&edRectBeforeScroll)), "Editor #0 rect before scroll");
    CHECK_EQ_I32(prism_windows_host_send_win32_mouse_wheel(host, 400.0, 200.0, 0.0, 10.0, 0),
                 PRISM_OK, "WM_MOUSEWHEEL +10px on table");
    UiaRect edRectAfterScroll = {};
    CHECK(SUCCEEDED(editor0Frag->get_BoundingRectangle(&edRectAfterScroll)), "Editor #0 rect after scroll");
    CHECK(std::fabs((edRectBeforeScroll.top - edRectAfterScroll.top) - 10.0) < 0.05,
          "WM_MOUSEWHEEL +10px shifts Editor #0 physical top up by -10.0px at 1x");
    int32_t vis_scroll = 0;
    CHECK(uia_verify_all_exposed_physical_bounds_and_links(host, rootFrag.get(), nullptr, &vis_scroll, 0),
          "all Workspace providers match physical coords after WM_MOUSEWHEEL");
    WinComPtr<IRawElementProviderFragment> scrolledHit;
    CHECK(SUCCEEDED(root->ElementProviderFromPoint(
              edRectAfterScroll.left + edRectAfterScroll.width * 0.5,
              edRectAfterScroll.top + edRectAfterScroll.height * 0.5,
              scrolledHit.put())) &&
              scrolledHit.get() == editor0Frag.get(),
          "ElementProviderFromPoint hits scrolled Editor #0 at shifted physical coords");
    scrolledHit.reset();

    WinComPtr<IRawElementProviderFragment> modalBtnFrag;
    CHECK(SUCCEEDED(modalBtnSimple->QueryInterface(
              __uuidof(IRawElementProviderFragment),
              reinterpret_cast<void **>(modalBtnFrag.put()))) &&
              modalBtnFrag,
          "QI IRawElementProviderFragment on Modal button");
    UiaRect modalBeforeSplit = {};
    CHECK(SUCCEEDED(modalBtnFrag->get_BoundingRectangle(&modalBeforeSplit)), "Modal rect before split");
    CHECK_EQ_I32(prism_windows_host_send_win32_mouse_move(host, 224.0, 200.0, 0), PRISM_OK, "split move");
    CHECK_EQ_I32(prism_windows_host_send_win32_mouse_down(host, 224.0, 200.0, PRISM_MOUSE_BUTTON_LEFT, 1, 0), PRISM_OK, "split down");
    CHECK_EQ_I32(prism_windows_host_send_win32_mouse_move(host, 300.0, 200.0, 0), PRISM_OK, "split drag 300");
    CHECK_EQ_I32(prism_windows_host_send_win32_mouse_up(host, 300.0, 200.0, PRISM_MOUSE_BUTTON_LEFT, 1, 0), PRISM_OK, "split up 300");
    UiaRect modalAfterSplit = {};
    CHECK(SUCCEEDED(modalBtnFrag->get_BoundingRectangle(&modalAfterSplit)), "Modal rect after split");
    CHECK(std::fabs((modalAfterSplit.left - modalBeforeSplit.left) - 76.0) < 0.5,
          "SplitPane drag +76px shifts Modal button physical left by +76px");
    CHECK_EQ_I32(prism_windows_host_send_workspace_action(host, PRISM_WORKSPACE_ACTION_RESET_SPLIT, 0, 0),
                 PRISM_OK, "reset split");

    CHECK_EQ_I32(prism_windows_host_trigger_dpi_changed(host, 2.0), PRISM_OK, "WM_DPICHANGED to 2.0x");
    int32_t pw2 = 0, ph2 = 0;
    prism_windows_host_get_physical_size(host, &pw2, &ph2);
    CHECK_EQ_I32(pw2, 1920, "2.0x phys_w == 1920");
    CHECK_EQ_I32(ph2, 1200, "2.0x phys_h == 1200");
    int32_t vis_2x = 0;
    CHECK(uia_verify_all_exposed_physical_bounds_and_links(host, rootFrag.get(), nullptr, &vis_2x, 0),
          "all Workspace providers match 2.0x physical BoundingRectangle");
    /* Cross-verify rendered 2.0x backing pixels align inside Editor #0 physical BoundingRectangle. */
    {
      size_t bytes2 = static_cast<size_t>(pw2) * static_cast<size_t>(ph2) * 4U;
      std::vector<uint8_t> px_2x(bytes2, 0);
      CHECK_EQ_I32(prism_windows_host_read_pixels(host, px_2x.data(), bytes2), PRISM_OK, "read 2.0x pixels");
      POINT org2 = {0, 0};
      CHECK(ClientToScreen(hwnd, &org2) != FALSE, "ClientToScreen at 2.0x");
      UiaRect edRect2x = {};
      CHECK(SUCCEEDED(editor0Frag->get_BoundingRectangle(&edRect2x)), "Editor #0 rect at 2.0x");
      int32_t x0 = static_cast<int32_t>(std::floor(edRect2x.left - static_cast<double>(org2.x)));
      int32_t y0 = static_cast<int32_t>(std::floor(edRect2x.top - static_cast<double>(org2.y)));
      int32_t x1 = static_cast<int32_t>(std::ceil(edRect2x.left - static_cast<double>(org2.x) + edRect2x.width));
      int32_t y1 = static_cast<int32_t>(std::ceil(edRect2x.top - static_cast<double>(org2.y) + edRect2x.height));
      int32_t non_white = count_non_bg_pixels(px_2x.data(), pw2, ph2, x0, y0, x1, y1, 255, 255, 255);
      CHECK(non_white > 100, "2.0x backing contains rendered Editor #0 pixels inside physical BoundingRectangle");
    }

    /* 6. 100,000-row scroll stops (50000 & 99999) + Action 5 (IScrollItemProvider::ScrollIntoView). */
    row0Simple.reset();
    inspect1Simple.reset();
    CHECK_EQ_I32(prism_windows_host_send_workspace_action(host, PRISM_WORKSPACE_ACTION_SCROLL_TABLE_TO_ROW, 50000, 0),
                 PRISM_OK, "scroll table to row 50000");
    int32_t live_50k = prism_windows_a11y_live_provider_count();
    if (live_50k > peak_live_providers) peak_live_providers = live_50k;
    CHECK(live_50k <= 160, "live COM Provider count strictly <= 160 at row 50000 of 100,000");
    {
      WinComPtr<IRawElementProviderSimple> row50k =
          uia_find_recursive(rootFrag.get(), UIA_DataItemControlTypeId, L"row", L"Row #50000", 0);
      CHECK(row50k, "Row #50000 exposed in UIA Table at row 50000");
      WinComPtr<IUnknown> u;
      WinComPtr<IGridItemProvider> gi;
      CHECK(SUCCEEDED(row50k->GetPatternProvider(UIA_GridItemPatternId, u.put())) && u &&
                SUCCEEDED(u->QueryInterface(__uuidof(IGridItemProvider), reinterpret_cast<void **>(gi.put()))) &&
                gi,
            "Row #50000 exposes IGridItemProvider");
      int r50 = -1;
      CHECK(SUCCEEDED(gi->get_Row(&r50)) && r50 == 50000, "Row #50000 get_Row == 50000");
    }

    /* Offscreen pinned Editor #0 must NOT be hit-tested outside clipped Table viewport! */
    {
      UiaRect edOffRect = {};
      CHECK(SUCCEEDED(editor0Frag->get_BoundingRectangle(&edOffRect)), "pinned Editor #0 rect");
      WinComPtr<IRawElementProviderFragment> offHit;
      CHECK(SUCCEEDED(root->ElementProviderFromPoint(
                edOffRect.left + edOffRect.width * 0.5,
                edOffRect.top + edOffRect.height * 0.5,
                offHit.put())) &&
                offHit.get() != editor0Frag.get(),
            "clipped Table prevents offscreen pinned Editor #0 from hijacking ElementProviderFromPoint");
    }

    CHECK_EQ_I32(prism_windows_host_send_workspace_action(host, PRISM_WORKSPACE_ACTION_SCROLL_TABLE_TO_ROW, 99999, 0),
                 PRISM_OK, "scroll table to row 99999");
    int32_t live_99k = prism_windows_a11y_live_provider_count();
    if (live_99k > peak_live_providers) peak_live_providers = live_99k;
    CHECK(live_99k <= 160, "live COM Provider count strictly <= 160 at row 99999 of 100,000");

    {
      WinComPtr<IUnknown> siUnk;
      WinComPtr<IScrollItemProvider> si;
      CHECK(SUCCEEDED(editor0Simple->GetPatternProvider(UIA_ScrollItemPatternId, siUnk.put())) && siUnk &&
                SUCCEEDED(siUnk->QueryInterface(
                    __uuidof(IScrollItemProvider), reinterpret_cast<void **>(si.put()))) &&
                si,
            "Editor #0 exposes IScrollItemProvider");
      CHECK(SUCCEEDED(si->ScrollIntoView()), "Editor #0 IScrollItemProvider::ScrollIntoView() ok");
      CHECK_EQ_I32(prism_windows_host_query_workspace_snapshot(host, &snap), PRISM_OK, "snap after ScrollIntoView");
      CHECK(std::fabs(snap.table_scroll_y) < 0.05, "ScrollIntoView scrolled table back to row 0 (scroll_y == 0)");
    }

    /* 7. Modal FocusTrap isolation (role #13 Dialog), negative controls & exact focus notification order. */
    CHECK(SUCCEEDED(modalBtnFrag->SetFocus()), "Modal button SetFocus() before opening modal");
    int32_t modal_btn_id = prism_windows_a11y_provider_node_id(modalBtnSimple.get());
    prism_windows_host_clear_a11y_focus_notifications(host);
    obs.call_count = 0;
    obs.query_ok_count = 0;
    obs.reentrancy_errors = 0;

    WinComPtr<IRawElementProviderFragment> reorderFrag;
    CHECK(SUCCEEDED(reorderBtnSimple->QueryInterface(
              __uuidof(IRawElementProviderFragment),
              reinterpret_cast<void **>(reorderFrag.put()))) &&
              reorderFrag,
          "QI IRawElementProviderFragment on Reorder");
    UiaRect bgReorderRect = {};
    CHECK(SUCCEEDED(reorderFrag->get_BoundingRectangle(&bgReorderRect)), "Reorder rect before modal");

    WinComPtr<IUnknown> reorderInvUnk;
    WinComPtr<IInvokeProvider> reorderInvoke;
    CHECK(SUCCEEDED(reorderBtnSimple->GetPatternProvider(UIA_InvokePatternId, reorderInvUnk.put())) &&
              reorderInvUnk &&
              SUCCEEDED(reorderInvUnk->QueryInterface(
                  __uuidof(IInvokeProvider), reinterpret_cast<void **>(reorderInvoke.put()))) &&
              reorderInvoke,
          "acquire Reorder IInvokeProvider before modal for negative control");

    {
      WinComPtr<IUnknown> u;
      WinComPtr<IInvokeProvider> modalInvoke;
      CHECK(SUCCEEDED(modalBtnSimple->GetPatternProvider(UIA_InvokePatternId, u.put())) && u &&
                SUCCEEDED(u->QueryInterface(
                    __uuidof(IInvokeProvider), reinterpret_cast<void **>(modalInvoke.put()))) &&
                modalInvoke,
            "Modal button exposes IInvokeProvider");
      CHECK(SUCCEEDED(modalInvoke->Invoke()), "Modal button Invoke() opens modal dialog");
    }

    CHECK_EQ_I32(uia_count_recursive(rootFrag.get(), UIA_WindowControlTypeId, L"dialog", 0), 1,
                 "1 Dialog exposed when modal open");
    roles_seen_mask |= (1U << 12);

    WinComPtr<IRawElementProviderSimple> dialogSimple =
        uia_find_recursive(rootFrag.get(), UIA_WindowControlTypeId, L"dialog", L"Confirm Dialog", 0);
    WinComPtr<IRawElementProviderSimple> confirmSimple =
        uia_find_recursive(rootFrag.get(), UIA_ButtonControlTypeId, L"button", L"Confirm", 0);
    WinComPtr<IRawElementProviderSimple> cancelSimple =
        uia_find_recursive(rootFrag.get(), UIA_ButtonControlTypeId, L"button", L"Cancel", 0);
    CHECK(dialogSimple && confirmSimple && cancelSimple,
          "Confirm Dialog, Confirm, and Cancel providers exposed during modal");
#ifdef UIA_IsDialogPropertyId
    bool isDlg = false;
    CHECK(uia_get_bool_prop(dialogSimple.get(), UIA_IsDialogPropertyId, &isDlg) && isDlg,
          "Confirm Dialog UIA_IsDialogPropertyId == true");
#endif
    int32_t confirm_btn_id = prism_windows_a11y_provider_node_id(confirmSimple.get());

    /* Background controls MUST disappear from UIA fragment tree & reject all actions with UIA_E_ELEMENTNOTAVAILABLE! */
    CHECK(!uia_find_recursive(rootFrag.get(), UIA_ButtonControlTypeId, L"button", L"Modal", 0),
          "background Modal button hidden from UIA fragment tree during modal");
    CHECK(!uia_find_recursive(rootFrag.get(), UIA_ButtonControlTypeId, L"button", L"Reorder", 0),
          "background Reorder button hidden from UIA fragment tree during modal");
    CHECK(!uia_find_recursive(rootFrag.get(), UIA_TableControlTypeId, L"table", L"Workspace Table", 0),
          "background Workspace Table hidden from UIA fragment tree during modal");

    prism_windows_host_stats_t st_pre_rej = prism_windows_host_get_stats(host);
    CHECK(reorderInvoke->Invoke() == UIA_E_ELEMENTNOTAVAILABLE,
          "negative control: modal-hidden background Invoke returns UIA_E_ELEMENTNOTAVAILABLE");
    CHECK(reorderFrag->SetFocus() == UIA_E_ELEMENTNOTAVAILABLE,
          "negative control: modal-hidden background SetFocus returns UIA_E_ELEMENTNOTAVAILABLE");
    UiaRect hiddenRect = {};
    CHECK(reorderFrag->get_BoundingRectangle(&hiddenRect) == UIA_E_ELEMENTNOTAVAILABLE,
          "negative control: modal-hidden background BoundingRectangle returns UIA_E_ELEMENTNOTAVAILABLE");
    WinComPtr<IRawElementProviderFragment> modalHit;
    CHECK(SUCCEEDED(root->ElementProviderFromPoint(
              bgReorderRect.left + bgReorderRect.width * 0.5,
              bgReorderRect.top + bgReorderRect.height * 0.5,
              modalHit.put())) &&
              modalHit.get() != reorderFrag.get(),
          "negative control: ElementProviderFromPoint does not return modal-hidden background button");
    modalHit.reset();
    prism_windows_host_stats_t st_post_rej = prism_windows_host_get_stats(host);
    CHECK(st_post_rej.a11y_actions_rejected >= st_pre_rej.a11y_actions_rejected + 2,
          "rejected modal-hidden actions counted in host stats");

    WinComPtr<IRawElementProviderFragment> focusInModal;
    CHECK(SUCCEEDED(root->GetFocus(focusInModal.put())) && focusInModal, "focus exists inside modal");
    WinComPtr<IRawElementProviderSimple> focusInModalSimple;
    CHECK(SUCCEEDED(focusInModal->QueryInterface(
              __uuidof(IRawElementProviderSimple),
              reinterpret_cast<void **>(focusInModalSimple.put()))) &&
              focusInModalSimple.get() == confirmSimple.get(),
          "focus stays on Confirm inside modal");
    focusInModalSimple.reset();
    focusInModal.reset();

    /* Close modal via Confirm Invoke -> background controls restored & focus restored in exact order! */
    {
      WinComPtr<IUnknown> u;
      WinComPtr<IInvokeProvider> confirmInvoke;
      CHECK(SUCCEEDED(confirmSimple->GetPatternProvider(UIA_InvokePatternId, u.put())) && u &&
                SUCCEEDED(u->QueryInterface(
                    __uuidof(IInvokeProvider), reinterpret_cast<void **>(confirmInvoke.put()))) &&
                confirmInvoke,
            "Confirm exposes IInvokeProvider");
      CHECK(SUCCEEDED(confirmInvoke->Invoke()), "Confirm Invoke() closes modal");
    }
    CHECK_EQ_I32(uia_count_recursive(rootFrag.get(), UIA_WindowControlTypeId, L"dialog", 0), 0,
                 "Dialog gone after Confirm Invoke");
    CHECK(uia_find_recursive(rootFrag.get(), UIA_ButtonControlTypeId, L"button", L"Reorder", 0).get() ==
              reorderBtnSimple.get(),
          "background Reorder button restored to UIA fragment tree after modal close");
    WinComPtr<IRawElementProviderFragment> focusRestored;
    CHECK(SUCCEEDED(root->GetFocus(focusRestored.put())) && focusRestored.get() == modalBtnFrag.get(),
          "focus restored to Modal button after modal close");

    CHECK_EQ_I32(prism_windows_host_get_a11y_focus_notification_count(host), 2,
                 "exact 2 UiaRaiseAutomationEvent focus notifications across modal open + close");
    prism_windows_a11y_focus_notif_t mf0 = {}, mf1 = {};
    CHECK_EQ_I32(prism_windows_host_get_a11y_focus_notification(host, 0, &mf0), PRISM_OK, "modal notif 0");
    CHECK_EQ_I32(prism_windows_host_get_a11y_focus_notification(host, 1, &mf1), PRISM_OK, "modal notif 1");
    CHECK_EQ_I32(mf0.previous_id, modal_btn_id, "modal notif 0 prev == modal_btn_id");
    CHECK_EQ_I32(mf0.current_id, confirm_btn_id, "modal notif 0 cur == confirm_btn_id");
    CHECK(SUCCEEDED(static_cast<HRESULT>(mf0.uia_hr)), "modal notif 0 UiaRaiseAutomationEvent SUCCEEDED");
    CHECK_EQ_I32(mf1.previous_id, confirm_btn_id, "modal notif 1 prev == confirm_btn_id");
    CHECK_EQ_I32(mf1.current_id, modal_btn_id, "modal notif 1 cur == modal_btn_id");
    CHECK(SUCCEEDED(static_cast<HRESULT>(mf1.uia_hr)), "modal notif 1 UiaRaiseAutomationEvent SUCCEEDED");
    CHECK_EQ_I32(obs.call_count, 2, "modal focus observer ran twice");
    CHECK_EQ_I32(obs.query_ok_count, 2, "0 reentrancy on modal UIA focus notifications");
    CHECK_EQ_I32(obs.reentrancy_errors, 0, "obs.reentrancy_errors == 0");

    CHECK_EQ_I32(prism_windows_host_query_workspace_snapshot(host, &snap), PRISM_OK, "query final snap");
    CHECK_EQ_I32(snap.modal_open, 0, "modal_open == 0");
    CHECK_EQ_I32(snap.modal_confirm_count, 1, "modal_confirm_count == 1");
  } /* All WinComPtr COM refs Release() here! */

  CHECK_EQ_I32(static_cast<int32_t>(roles_seen_mask), (1 << 13) - 1,
               "all 13 accessibility roles verified live on Windows UIAutomation");

  prism_session_diagnostics_t final_diag = {};
  prism_windows_host_stats_t final_stats = {};
  size_t leaked = prism_windows_host_destroy(host, &final_diag, &final_stats);
  CHECK_EQ_I32(static_cast<int32_t>(leaked), 0, "Workspace a11y pool leaked 0");
  CHECK_EQ_I32(final_diag.a11y_clean, 1, "Workspace a11y_clean == 1");
  CHECK_EQ_I32(final_diag.is_strictly_clean, 1, "Workspace is_strictly_clean == 1");
  CHECK_EQ_I32(final_stats.dw_live_count, 0, "Workspace dw_live == 0");
  CHECK_EQ_I32(final_stats.a11y_live_node_count, 0, "Workspace a11y_live_node_count == 0");
  CHECK_EQ_I32(final_stats.a11y_provider_live_count, 0, "Workspace a11y_provider_live_count == 0");
  CHECK_EQ_I32(final_stats.a11y_decode_errors, 0, "Workspace a11y_decode_errors == 0");
  CHECK_EQ_I32(final_stats.a11y_reentrancy_errors, 0, "Workspace a11y_reentrancy_errors == 0");
  CHECK_EQ_I32(prism_windows_a11y_live_provider_count(), 0,
               "0 COM leaks: global UIA Provider live count == 0 after Workspace teardown");
  CHECK_EQ_I32(prism_windows_text_global_live_count(), 0, "dw_live == 0 after Workspace teardown");

  std::printf(
      "  [ok] m03_1_windows_uia_workspace_all_13_roles_5_actions_100k_bound_dpi_scroll_modal_and_zero_com_leak "
      "(roles=13/13, peak_providers=%d<=160, actions=%d, rejected=%d, uia_live=%d, dw_live=%d)\n",
      peak_live_providers,
      final_stats.a11y_actions_dispatched,
      final_stats.a11y_actions_rejected,
      prism_windows_a11y_live_provider_count(),
      prism_windows_text_global_live_count());
}

/* ---- Test 25 (Q-06 M-03.1): Multi-window UIA Provider isolation, full-reset rebuild & per-window UiaDisconnectProvider ---- */

static void test_m03_1_windows_uia_multiwindow_isolation_and_full_reset(void) {
  g_tests_run += 1;

  CHECK_EQ_I32(prism_windows_a11y_live_provider_count(), 0, "uia_live == 0 before multiwindow test");

  prism_windows_host_config_t cfg_a = prism_windows_host_default_config(PRISM_APP_KIND_COUNTER);
  cfg_a.logical_width = 400.0;
  cfg_a.logical_height = 300.0;
  cfg_a.scale_factor = 1.0;

  prism_windows_host_config_t cfg_b = prism_windows_host_default_config(PRISM_APP_KIND_COUNTER);
  cfg_b.logical_width = 420.0;
  cfg_b.logical_height = 320.0;
  cfg_b.scale_factor = 2.0;

  prism_windows_host_t *win_a = prism_windows_host_create(&cfg_a);
  prism_windows_host_t *win_b = prism_windows_host_create(&cfg_b);
  CHECK(win_a != nullptr && win_b != nullptr, "create two concurrent Windows hosts");
  CHECK_EQ_I32(prism_windows_host_render_frame(win_a), PRISM_OK, "render win_a");
  CHECK_EQ_I32(prism_windows_host_render_frame(win_b), PRISM_OK, "render win_b");

  uia_client_probe_args_t probe_a = {}, probe_b = {};
  CHECK(run_real_uia_client_wm_getobject_probe(prism_windows_host_get_hwnd(win_a), &probe_a),
        "real IUIAutomation::ElementFromHandle succeeded on win_a");
  CHECK(run_real_uia_client_wm_getobject_probe(prism_windows_host_get_hwnd(win_b), &probe_b),
        "real IUIAutomation::ElementFromHandle succeeded on win_b");

  {
    WinComPtr<IRawElementProviderFragmentRoot> root_a, root_b;
    WinComPtr<IRawElementProviderFragment> frag_a, frag_b;
    CHECK(SUCCEEDED(prism_windows_host_get_a11y_root_provider(win_a, root_a.put())) && root_a &&
              SUCCEEDED(root_a->QueryInterface(
                  __uuidof(IRawElementProviderFragment), reinterpret_cast<void **>(frag_a.put()))) &&
              frag_a,
          "get win_a root");
    CHECK(SUCCEEDED(prism_windows_host_get_a11y_root_provider(win_b, root_b.put())) && root_b &&
              SUCCEEDED(root_b->QueryInterface(
                  __uuidof(IRawElementProviderFragment), reinterpret_cast<void **>(frag_b.put()))) &&
              frag_b,
          "get win_b root");

    WinComPtr<IRawElementProviderSimple> inc_a =
        uia_find_recursive(frag_a.get(), UIA_ButtonControlTypeId, L"button", L"Increment", 0);
    WinComPtr<IRawElementProviderSimple> cnt_a =
        uia_find_recursive(frag_a.get(), UIA_GroupControlTypeId, L"group", L"Counter", 0);
    WinComPtr<IRawElementProviderSimple> inc_b =
        uia_find_recursive(frag_b.get(), UIA_ButtonControlTypeId, L"button", L"Increment", 0);
    WinComPtr<IRawElementProviderSimple> cnt_b =
        uia_find_recursive(frag_b.get(), UIA_GroupControlTypeId, L"group", L"Counter", 0);
    CHECK(inc_a && cnt_a && inc_b && cnt_b, "both windows expose independent providers");
    CHECK(inc_a.get() != inc_b.get(), "distinct COM Provider instances across windows");

    {
      WinComPtr<IUnknown> u;
      WinComPtr<IInvokeProvider> inv;
      CHECK(SUCCEEDED(inc_a->GetPatternProvider(UIA_InvokePatternId, u.put())) && u &&
                SUCCEEDED(u->QueryInterface(__uuidof(IInvokeProvider), reinterpret_cast<void **>(inv.put()))) &&
                inv,
            "win_a Increment IInvokeProvider");
      CHECK(SUCCEEDED(inv->Invoke()), "win_a Increment Invoke");
    }
    std::wstring va, vb;
    CHECK(uia_get_str_prop(cnt_a.get(), UIA_ValueValuePropertyId, &va) && va == L"Count: 1",
          "win_a updated to Count: 1");
    CHECK(uia_get_str_prop(cnt_b.get(), UIA_ValueValuePropertyId, &vb) && vb == L"Count: 0",
          "win_b untouched at Count: 0");

    /* Request full reset on win_a: stale old provider safely rejects; rebuilt tree works! */
    WinComPtr<IRawElementProviderSimple> stale_inc_a = std::move(inc_a);
    cnt_a.reset();
    frag_a.reset();
    root_a.reset();
    CHECK_EQ_I32(prism_windows_host_a11y_request_full_reset(win_a), PRISM_OK, "win_a full reset request");
    CHECK_EQ_I32(prism_windows_host_render_frame(win_a), PRISM_OK, "win_a render after full reset");
    WinVariant stale_v;
    CHECK(stale_inc_a->GetPropertyValue(UIA_NamePropertyId, &stale_v.v) == UIA_E_ELEMENTNOTAVAILABLE,
          "pre-reset win_a provider disconnected & returns UIA_E_ELEMENTNOTAVAILABLE");
    stale_inc_a.reset();

    CHECK(SUCCEEDED(prism_windows_host_get_a11y_root_provider(win_a, root_a.put())) && root_a &&
              SUCCEEDED(root_a->QueryInterface(
                  __uuidof(IRawElementProviderFragment), reinterpret_cast<void **>(frag_a.put()))) &&
              frag_a,
          "get rebuilt win_a root");
    WinComPtr<IRawElementProviderSimple> rebuilt_cnt_a =
        uia_find_recursive(frag_a.get(), UIA_GroupControlTypeId, L"group", L"Counter", 0);
    CHECK(rebuilt_cnt_a && uia_get_str_prop(rebuilt_cnt_a.get(), UIA_ValueValuePropertyId, &va) &&
              va == L"Count: 1",
          "rebuilt win_a preserves Count: 1");
    rebuilt_cnt_a.reset();
    frag_a.reset();
    root_a.reset();

    /* Destroy win_a first -> win_b MUST stay fully operational (per-window UiaDisconnectProvider)! */
    prism_session_diagnostics_t da = {};
    prism_windows_host_stats_t sa = {};
    CHECK_EQ_I32(static_cast<int32_t>(prism_windows_host_destroy(win_a, &da, &sa)), 0, "win_a leaked 0");
    win_a = nullptr;
    CHECK_EQ_I32(da.a11y_clean, 1, "win_a a11y_clean == 1");
    CHECK_EQ_I32(sa.a11y_provider_live_count, 0, "win_a provider live == 0");

    {
      WinComPtr<IUnknown> u;
      WinComPtr<IInvokeProvider> inv_b;
      CHECK(SUCCEEDED(inc_b->GetPatternProvider(UIA_InvokePatternId, u.put())) && u &&
                SUCCEEDED(u->QueryInterface(__uuidof(IInvokeProvider), reinterpret_cast<void **>(inv_b.put()))) &&
                inv_b,
            "win_b Increment still exposes IInvokeProvider after win_a destroy");
      CHECK(SUCCEEDED(inv_b->Invoke()), "win_b Increment Invoke works after win_a destroy");
    }
    CHECK(uia_get_str_prop(cnt_b.get(), UIA_ValueValuePropertyId, &vb) && vb == L"Count: 1",
          "win_b updated to Count: 1 after win_a destroy");
  }

  prism_session_diagnostics_t db = {};
  prism_windows_host_stats_t sb = {};
  CHECK_EQ_I32(static_cast<int32_t>(prism_windows_host_destroy(win_b, &db, &sb)), 0, "win_b leaked 0");
  CHECK_EQ_I32(db.a11y_clean, 1, "win_b a11y_clean == 1");
  CHECK_EQ_I32(db.is_strictly_clean, 1, "win_b is_strictly_clean == 1");
  CHECK_EQ_I32(sb.a11y_provider_live_count, 0, "win_b provider live == 0");
  CHECK_EQ_I32(prism_windows_a11y_live_provider_count(), 0,
               "0 COM leaks: global UIA Provider live count == 0 after multiwindow teardown");
  CHECK_EQ_I32(prism_windows_text_global_live_count(), 0, "dw_live == 0 after multiwindow teardown");

  std::printf("  [ok] m03_1_windows_uia_multiwindow_isolation_and_full_reset (uia_live=%d, dw_live=%d)\n",
              prism_windows_a11y_live_provider_count(),
              prism_windows_text_global_live_count());
}

/* ---- Q-07 M-03.1 Helpers: Win32 HMENU readback & counted COM IDataObject ---- */

static bool win_read_menu_item_info(
    HMENU hmenu,
    UINT pos,
    UINT *out_state,
    UINT *out_ftype,
    UINT *out_id,
    HMENU *out_sub,
    std::wstring *out_text) {
  wchar_t buf[256] = {};
  MENUITEMINFOW mii = {};
  mii.cbSize = sizeof(mii);
  mii.fMask = MIIM_STATE | MIIM_FTYPE | MIIM_ID | MIIM_SUBMENU | MIIM_STRING;
  mii.dwTypeData = buf;
  mii.cch = 255;
  if (!GetMenuItemInfoW(hmenu, pos, TRUE, &mii)) {
    return false;
  }
  if (out_state != nullptr) *out_state = mii.fState;
  if (out_ftype != nullptr) *out_ftype = mii.fType;
  if (out_id != nullptr) *out_id = mii.wID;
  if (out_sub != nullptr) *out_sub = mii.hSubMenu;
  if (out_text != nullptr) {
    size_t n = (mii.cch < 255U) ? static_cast<size_t>(mii.cch) : 255U;
    *out_text = std::wstring(buf, n);
  }
  return true;
}

static volatile LONG g_test_data_obj_live = 0;

class TestWinDataObject final : public IDataObject {
 public:
  TestWinDataObject(
      const uint16_t *text_utf16,
      int32_t text_len,
      const prism_utf16_slice_t *paths,
      int32_t path_count)
      : ref_count_(1), has_text_(false), has_files_(false) {
    InterlockedIncrement(&g_test_data_obj_live);
    if (text_utf16 != nullptr && text_len >= 0) {
      has_text_ = true;
      text_.assign(text_utf16, text_utf16 + text_len);
    }
    if (paths != nullptr && path_count > 0) {
      has_files_ = true;
      for (int32_t i = 0; i < path_count; i++) {
        std::vector<uint16_t> p;
        if (paths[i].units != nullptr && paths[i].len > 0) {
          p.assign(paths[i].units, paths[i].units + paths[i].len);
        }
        paths_.push_back(std::move(p));
      }
    }
  }

  ~TestWinDataObject(void) {
    InterlockedDecrement(&g_test_data_obj_live);
  }

  HRESULT STDMETHODCALLTYPE QueryInterface(REFIID riid, void **ppv) override {
    if (ppv == nullptr) return E_POINTER;
    if (IsEqualIID(riid, IID_IUnknown) || IsEqualIID(riid, IID_IDataObject)) {
      *ppv = static_cast<IDataObject *>(this);
      AddRef();
      return S_OK;
    }
    *ppv = nullptr;
    return E_NOINTERFACE;
  }

  ULONG STDMETHODCALLTYPE AddRef(void) override {
    return static_cast<ULONG>(InterlockedIncrement(&ref_count_));
  }

  ULONG STDMETHODCALLTYPE Release(void) override {
    ULONG next = static_cast<ULONG>(InterlockedDecrement(&ref_count_));
    if (next == 0) {
      delete this;
    }
    return next;
  }

  HRESULT STDMETHODCALLTYPE GetData(FORMATETC *pformatetc, STGMEDIUM *pmedium) override {
    if (pformatetc == nullptr || pmedium == nullptr) {
      return E_INVALIDARG;
    }
    std::memset(pmedium, 0, sizeof(*pmedium));
    if ((pformatetc->tymed & TYMED_HGLOBAL) == 0 ||
        pformatetc->dwAspect != DVASPECT_CONTENT) {
      return DV_E_FORMATETC;
    }
    if (pformatetc->cfFormat == CF_HDROP && has_files_) {
      size_t total_units = 1; /* trailing double-NUL terminator */
      for (const auto &p : paths_) {
        total_units += p.size() + 1U;
      }
      size_t alloc_bytes = sizeof(DROPFILES) + total_units * sizeof(uint16_t);
      HGLOBAL hmem = GlobalAlloc(GMEM_MOVEABLE | GMEM_ZEROINIT, alloc_bytes);
      if (hmem == nullptr) {
        return E_OUTOFMEMORY;
      }
      uint8_t *raw = static_cast<uint8_t *>(GlobalLock(hmem));
      if (raw == nullptr) {
        GlobalFree(hmem);
        return E_OUTOFMEMORY;
      }
      DROPFILES *df = reinterpret_cast<DROPFILES *>(raw);
      df->pFiles = sizeof(DROPFILES);
      df->pt.x = 0;
      df->pt.y = 0;
      df->fNC = FALSE;
      df->fWide = TRUE;
      uint16_t *dst = reinterpret_cast<uint16_t *>(raw + sizeof(DROPFILES));
      for (const auto &p : paths_) {
        if (!p.empty()) {
          std::memcpy(dst, p.data(), p.size() * sizeof(uint16_t));
          dst += p.size();
        }
        *dst++ = 0;
      }
      *dst = 0;
      GlobalUnlock(hmem);
      pmedium->tymed = TYMED_HGLOBAL;
      pmedium->hGlobal = hmem;
      pmedium->pUnkForRelease = nullptr;
      return S_OK;
    }
    if (pformatetc->cfFormat == CF_UNICODETEXT && has_text_) {
      size_t alloc_bytes = (text_.size() + 1U) * sizeof(uint16_t);
      HGLOBAL hmem = GlobalAlloc(GMEM_MOVEABLE | GMEM_ZEROINIT, alloc_bytes);
      if (hmem == nullptr) {
        return E_OUTOFMEMORY;
      }
      uint16_t *dst = static_cast<uint16_t *>(GlobalLock(hmem));
      if (dst == nullptr) {
        GlobalFree(hmem);
        return E_OUTOFMEMORY;
      }
      if (!text_.empty()) {
        std::memcpy(dst, text_.data(), text_.size() * sizeof(uint16_t));
      }
      dst[text_.size()] = 0;
      GlobalUnlock(hmem);
      pmedium->tymed = TYMED_HGLOBAL;
      pmedium->hGlobal = hmem;
      pmedium->pUnkForRelease = nullptr;
      return S_OK;
    }
    return DV_E_FORMATETC;
  }

  HRESULT STDMETHODCALLTYPE GetDataHere(FORMATETC *pformatetc, STGMEDIUM *pmedium) override {
    (void)pformatetc;
    (void)pmedium;
    return E_NOTIMPL;
  }

  HRESULT STDMETHODCALLTYPE QueryGetData(FORMATETC *pformatetc) override {
    if (pformatetc == nullptr) return E_INVALIDARG;
    if ((pformatetc->tymed & TYMED_HGLOBAL) == 0) return DV_E_TYMED;
    if (pformatetc->cfFormat == CF_HDROP && has_files_) return S_OK;
    if (pformatetc->cfFormat == CF_UNICODETEXT && has_text_) return S_OK;
    return DV_E_FORMATETC;
  }

  HRESULT STDMETHODCALLTYPE GetCanonicalFormatEtc(
      FORMATETC *pformatectIn,
      FORMATETC *pformatetcOut) override {
    (void)pformatectIn;
    if (pformatetcOut != nullptr) pformatetcOut->ptd = nullptr;
    return E_NOTIMPL;
  }

  HRESULT STDMETHODCALLTYPE SetData(
      FORMATETC *pformatetc,
      STGMEDIUM *pmedium,
      BOOL fRelease) override {
    (void)pformatetc;
    (void)pmedium;
    (void)fRelease;
    return E_NOTIMPL;
  }

  HRESULT STDMETHODCALLTYPE EnumFormatEtc(
      DWORD dwDirection,
      IEnumFORMATETC **ppenumFormatEtc) override {
    (void)dwDirection;
    if (ppenumFormatEtc != nullptr) *ppenumFormatEtc = nullptr;
    return E_NOTIMPL;
  }

  HRESULT STDMETHODCALLTYPE DAdvise(
      FORMATETC *pformatetc,
      DWORD advf,
      IAdviseSink *pAdvSink,
      DWORD *pdwConnection) override {
    (void)pformatetc;
    (void)advf;
    (void)pAdvSink;
    (void)pdwConnection;
    return OLE_E_ADVISENOTSUPPORTED;
  }

  HRESULT STDMETHODCALLTYPE DUnadvise(DWORD dwConnection) override {
    (void)dwConnection;
    return OLE_E_ADVISENOTSUPPORTED;
  }

  HRESULT STDMETHODCALLTYPE EnumDAdvise(IEnumSTATDATA **ppenumAdvise) override {
    (void)ppenumAdvise;
    return OLE_E_ADVISENOTSUPPORTED;
  }

 private:
  volatile LONG ref_count_;
  bool has_text_;
  bool has_files_;
  std::vector<uint16_t> text_;
  std::vector<std::vector<uint16_t>> paths_;
};

static POINTL logical_to_screen_pointl(
    const prism_windows_host_t *host,
    double logical_x,
    double logical_y) {
  double scale = prism_windows_host_get_scale_factor(host);
  if (scale <= 0.0) scale = 1.0;
  POINT pt;
  pt.x = static_cast<LONG>(std::llround(logical_x * scale));
  pt.y = static_cast<LONG>(std::llround(logical_y * scale));
  HWND hwnd = prism_windows_host_get_hwnd(host);
  if (hwnd != nullptr) {
    (void)ClientToScreen(hwnd, &pt);
  }
  POINTL ptl = {pt.x, pt.y};
  return ptl;
}

/* ---- Test 26 (Q-07 M-03.1): Windows HMENU + CreateAcceleratorTableW + WM_COMMAND + Modal + DPI (R-05) + Rebuilds ---- */

static void test_m03_1_windows_hmenu_accels_wm_command_modal_dpi_and_rebuilds(void) {
  g_tests_run += 1;

  CHECK_EQ_I32(prism_windows_menu_live_hmenu_count(), 0, "hmenu_live == 0 before menu test");
  CHECK_EQ_I32(prism_windows_menu_live_haccel_count(), 0, "haccel_live == 0 before menu test");
  CHECK_EQ_I32(prism_windows_dnd_live_drop_target_count(), 0, "drop_target_live == 0 before menu test");

  prism_windows_host_config_t cfg = prism_windows_host_default_config(PRISM_APP_KIND_WORKSPACE);
  cfg.logical_width = 1000.0;
  cfg.logical_height = 600.0;
  cfg.scale_factor = 1.0;
  cfg.requested_backend = PRISM_WINDOWS_BACKEND_AUTO;

  prism_windows_host_t *host = prism_windows_host_create(&cfg);
  CHECK(host != nullptr, "create workspace host for Windows HMENU/HACCEL test");
  CHECK_EQ_I32(prism_windows_host_render_frame(host), PRISM_OK, "render frame 0");

  HWND hwnd = prism_windows_host_get_hwnd(host);
  HMENU root_menu = prism_windows_host_get_hmenu(host);
  HACCEL haccel0 = prism_windows_host_get_haccel(host);
  CHECK(hwnd != nullptr && root_menu != nullptr && haccel0 != nullptr,
        "HWND, HMENU and HACCEL created and mounted");
  CHECK(GetMenu(hwnd) == root_menu, "GetMenu(hwnd) matches prism root HMENU");

  /* Risk R-05: verify HMENU attachment preserved exact client area (1000x600) across 1.0x/1.5x/2.0x DPI! */
  RECT cli = {};
  CHECK(GetClientRect(hwnd, &cli) != FALSE, "GetClientRect 1.0x");
  CHECK_EQ_I32(static_cast<int32_t>(cli.right - cli.left), 1000, "R-05: 1.0x client width == 1000 with HMENU");
  CHECK_EQ_I32(static_cast<int32_t>(cli.bottom - cli.top), 600, "R-05: 1.0x client height == 600 with HMENU");
  prism_windows_host_stats_t st = prism_windows_host_get_stats(host);
  CHECK_EQ_I32(st.wm_size_count, 0, "R-05: attaching HMENU triggered 0 spurious WM_SIZE events");
  CHECK_EQ_I32(st.menu_attached_to_hwnd, 1, "menu_attached_to_hwnd == 1");
  CHECK_EQ_I32(st.menu_decode_errors, 0, "0 menu decode errors");
  CHECK_EQ_I32(st.menu_hmenu_live_count, 5, "5 live HMENUs (root + File, Export, View, Window)");
  CHECK_EQ_I32(st.menu_haccel_live_count, 1, "1 live HACCEL");

  CHECK_EQ_I32(prism_windows_host_trigger_dpi_changed(host, 1.5), PRISM_OK, "R-05: DPI 1.5x with HMENU");
  CHECK(GetClientRect(hwnd, &cli) != FALSE, "GetClientRect 1.5x");
  CHECK_EQ_I32(static_cast<int32_t>(cli.right - cli.left), 1500, "R-05: 1.5x client width == 1500");
  CHECK_EQ_I32(static_cast<int32_t>(cli.bottom - cli.top), 900, "R-05: 1.5x client height == 900");
  CHECK(GetMenu(hwnd) == root_menu, "R-05: HMENU preserved at 1.5x");

  CHECK_EQ_I32(prism_windows_host_trigger_dpi_changed(host, 2.0), PRISM_OK, "R-05: DPI 2.0x with HMENU");
  CHECK(GetClientRect(hwnd, &cli) != FALSE, "GetClientRect 2.0x");
  CHECK_EQ_I32(static_cast<int32_t>(cli.right - cli.left), 2000, "R-05: 2.0x client width == 2000");
  CHECK_EQ_I32(static_cast<int32_t>(cli.bottom - cli.top), 1200, "R-05: 2.0x client height == 1200");

  CHECK_EQ_I32(prism_windows_host_trigger_dpi_changed(host, 1.0), PRISM_OK, "R-05: DPI back to 1.0x");
  CHECK(GetClientRect(hwnd, &cli) != FALSE, "GetClientRect back to 1.0x");
  CHECK_EQ_I32(static_cast<int32_t>(cli.right - cli.left), 1000, "R-05: restored 1.0x client width == 1000");
  CHECK_EQ_I32(static_cast<int32_t>(cli.bottom - cli.top), 600, "R-05: restored 1.0x client height == 600");

  /* 1. Verify multi-level Win32 HMENU hierarchy via GetMenuItemInfoW */
  CHECK_EQ_I32(GetMenuItemCount(root_menu), 3, "root HMENU has 3 top-level menus (File/View/Window)");
  UINT fstate = 0, ftype = 0, wid = 0;
  HMENU sub = nullptr;
  std::wstring text;

  CHECK(win_read_menu_item_info(root_menu, 0, &fstate, &ftype, &wid, &sub, &text), "read File");
  CHECK(text == L"File" && sub != nullptr && GetMenuItemCount(sub) == 4, "File submenu has 4 entries");
  HMENU file_menu = sub;

  CHECK(win_read_menu_item_info(file_menu, 0, &fstate, &ftype, &wid, &sub, &text), "read New Item");
  CHECK(text == L"New Item\tCtrl+N" && wid == PRISM_WORKSPACE_CMD_NEW_ITEM &&
            (fstate & MFS_GRAYED) == 0,
        "New Item title/shortcut/id/enabled match");

  CHECK(win_read_menu_item_info(file_menu, 1, &fstate, &ftype, &wid, &sub, &text), "read Save Workspace");
  CHECK(text == L"Save Workspace\tCtrl+S" && wid == PRISM_WORKSPACE_CMD_SAVE &&
            (fstate & MFS_GRAYED) == 0,
        "Save Workspace title/shortcut/id/enabled match");

  CHECK(win_read_menu_item_info(file_menu, 2, &fstate, &ftype, &wid, &sub, &text), "read Separator");
  CHECK((ftype & MFT_SEPARATOR) != 0, "File index 2 is MFT_SEPARATOR");

  CHECK(win_read_menu_item_info(file_menu, 3, &fstate, &ftype, &wid, &sub, &text), "read Export submenu");
  CHECK(text == L"Export" && sub != nullptr && GetMenuItemCount(sub) == 1 &&
            (fstate & MFS_GRAYED) == 0,
        "Export nested submenu has 1 entry");
  HMENU export_menu = sub;

  CHECK(win_read_menu_item_info(export_menu, 0, &fstate, &ftype, &wid, &sub, &text), "read Export CSV");
  CHECK(text == L"Export CSV\tCtrl+Shift+E" && wid == PRISM_WORKSPACE_CMD_EXPORT_CSV &&
            (fstate & MFS_GRAYED) == 0,
        "Export CSV title/shortcut/id/enabled match");

  CHECK(win_read_menu_item_info(root_menu, 1, &fstate, &ftype, &wid, &sub, &text), "read View");
  CHECK(text == L"View" && sub != nullptr && GetMenuItemCount(sub) == 3, "View submenu has 3 entries");
  HMENU view_menu = sub;

  CHECK(win_read_menu_item_info(view_menu, 0, &fstate, &ftype, &wid, &sub, &text), "read Toggle Auto-Save");
  CHECK(text == L"Toggle Auto-Save\tCtrl+Shift+T" &&
            wid == PRISM_WORKSPACE_CMD_TOGGLE_AUTO_SAVE &&
            (fstate & MFS_GRAYED) == 0 && (fstate & MFS_CHECKED) == 0,
        "Toggle Auto-Save initially enabled & unchecked");

  CHECK(win_read_menu_item_info(root_menu, 2, &fstate, &ftype, &wid, &sub, &text), "read Window");
  CHECK(text == L"Window" && sub != nullptr && GetMenuItemCount(sub) == 2, "Window submenu has 2 entries");
  HMENU window_menu = sub;

  CHECK(win_read_menu_item_info(window_menu, 0, &fstate, &ftype, &wid, &sub, &text), "read Open Confirm Dialog");
  CHECK(text == L"Open Confirm Dialog\tCtrl+Shift+M" && (fstate & MFS_GRAYED) == 0,
        "Open Confirm Dialog initially enabled");
  CHECK(win_read_menu_item_info(window_menu, 1, &fstate, &ftype, &wid, &sub, &text), "read Dismiss Modal");
  CHECK(text == L"Dismiss Modal\tCtrl+Shift+D" && (fstate & MFS_GRAYED) == 0,
        "Dismiss Modal initially enabled");

  /* 2. Enabled WM_COMMAND triggers Save Workspace */
  prism_workspace_snapshot_t snap;
  prism_interaction_state_t ist;
  CHECK_EQ_I32(prism_windows_host_send_win32_menu_command(host, PRISM_WORKSPACE_CMD_SAVE, 0),
               PRISM_OK, "WM_COMMAND Save");
  CHECK_EQ_I32(prism_windows_host_query_workspace_snapshot(host, &snap), PRISM_OK, "snap after WM_COMMAND Save");
  CHECK_EQ_I32(snap.app_menu_command_count, 1, "app_menu_command_count == 1");
  CHECK_EQ_I32(snap.last_app_menu_command_id, PRISM_WORKSPACE_CMD_SAVE, "last cmd == SAVE");
  CHECK(u16_equals_ascii(snap.last_menu_action_utf16, snap.last_menu_action_utf16_len, "app-save"),
        "last_menu_action == app-save");

  /* 3. Reactive enabled=false -> O(1) incremental SetMenuItemInfoW (0 full rebuilds, same HMENU handles!) */
  st = prism_windows_host_get_stats(host);
  int32_t rebuilds_before = st.menu_full_rebuild_count;
  int32_t hmenu_creates_before = st.menu_hmenu_create_count;
  int32_t inc_before = st.menu_incremental_sync_count;

  CHECK_EQ_I32(
      prism_windows_host_send_workspace_action(host, PRISM_WORKSPACE_ACTION_TOGGLE_MENU_SAVE_ENABLED, -1, 0),
      PRISM_OK,
      "reactively disable Save Workspace");
  st = prism_windows_host_get_stats(host);
  CHECK_EQ_I32(st.menu_full_rebuild_count, rebuilds_before, "incremental disable did 0 full rebuilds");
  CHECK_EQ_I32(st.menu_hmenu_create_count, hmenu_creates_before, "incremental disable created 0 new HMENUs");
  CHECK(st.menu_incremental_sync_count > inc_before, "incremental SetMenuItemInfoW counter incremented");
  CHECK(prism_windows_host_get_hmenu(host) == root_menu, "root HMENU handle identity preserved");
  CHECK(GetSubMenu(root_menu, 0) == file_menu, "File submenu HMENU handle identity preserved");

  CHECK(win_read_menu_item_info(file_menu, 1, &fstate, &ftype, &wid, &sub, &text), "read disabled Save");
  CHECK((fstate & MFS_GRAYED) == MFS_GRAYED, "Save Workspace has MFS_GRAYED after reactive disable");

  /* Disabled negative tests: TranslateAcceleratorW, WM_COMMAND (menu & accel), and direct MoonBit event */
  CHECK_EQ_I32(prism_windows_host_translate_accelerator(host, 'S', PRISM_MODIFIER_CTRL),
               0, "Ctrl+S TranslateAcceleratorW returns 0 when Save disabled");
  int32_t rej_before = prism_windows_host_get_stats(host).menu_commands_rejected;
  CHECK_EQ_I32(prism_windows_host_send_win32_menu_command(host, PRISM_WORKSPACE_CMD_SAVE, 0),
               PRISM_OK, "direct WM_COMMAND (menu) disabled intercepted");
  CHECK_EQ_I32(prism_windows_host_send_win32_menu_command(host, PRISM_WORKSPACE_CMD_SAVE, 1),
               PRISM_OK, "direct WM_COMMAND (accel) disabled intercepted");
  int32_t rej_after = prism_windows_host_get_stats(host).menu_commands_rejected;
  CHECK(rej_after >= rej_before + 2, "single-authority gate rejected direct disabled WM_COMMAND calls");
  prism_host_event_t ev_dis = prism_event_menu_command(
      PRISM_WORKSPACE_CMD_SAVE, PRISM_MENU_COMMAND_SOURCE_PROGRAMMATIC);
  CHECK_EQ_I32(prism_windows_host_dispatch_event(host, &ev_dis), PRISM_OK, "raw disabled event");
  CHECK_EQ_I32(prism_windows_host_query_workspace_snapshot(host, &snap), PRISM_OK, "snap after disabled probes");
  CHECK_EQ_I32(snap.app_menu_command_count, 1, "disabled Save Workspace had 0 triggers across all paths");

  /* 4. Re-enable Save Workspace -> real TranslateAcceleratorW (Ctrl+S) fires! */
  CHECK_EQ_I32(
      prism_windows_host_send_workspace_action(host, PRISM_WORKSPACE_ACTION_TOGGLE_MENU_SAVE_ENABLED, 1, 0),
      PRISM_OK,
      "re-enable Save Workspace");
  CHECK(win_read_menu_item_info(file_menu, 1, &fstate, &ftype, &wid, &sub, &text), "read re-enabled Save");
  CHECK((fstate & MFS_GRAYED) == 0, "Save Workspace MFS_ENABLED again");
  CHECK_EQ_I32(prism_windows_host_translate_accelerator(host, 'S', PRISM_MODIFIER_CTRL),
               1, "Ctrl+S TranslateAcceleratorW handled when enabled");
  CHECK_EQ_I32(prism_windows_host_query_workspace_snapshot(host, &snap), PRISM_OK, "snap after Ctrl+S");
  CHECK_EQ_I32(snap.app_menu_command_count, 2, "Ctrl+S incremented command count -> 2");

  /* 5. Reactive Checkbox toggle via Ctrl+Shift+T & WM_COMMAND */
  CHECK_EQ_I32(
      prism_windows_host_translate_accelerator(host, 'T', PRISM_MODIFIER_CTRL | PRISM_MODIFIER_SHIFT),
      1,
      "Ctrl+Shift+T handled");
  CHECK_EQ_I32(prism_windows_host_query_workspace_snapshot(host, &snap), PRISM_OK, "snap checkbox ON");
  CHECK_EQ_I32(snap.menu_auto_save_checked, 1, "menu_auto_save_checked == 1");
  CHECK_EQ_I32(snap.app_menu_command_count, 3, "command count == 3");
  CHECK(win_read_menu_item_info(view_menu, 0, &fstate, &ftype, &wid, &sub, &text), "read checked Auto-Save");
  CHECK((fstate & MFS_CHECKED) != 0, "Toggle Auto-Save has MFS_CHECKED");

  CHECK_EQ_I32(
      prism_windows_host_send_win32_menu_command(host, PRISM_WORKSPACE_CMD_TOGGLE_AUTO_SAVE, 0),
      PRISM_OK,
      "WM_COMMAND toggle Auto-Save OFF");
  CHECK_EQ_I32(prism_windows_host_query_workspace_snapshot(host, &snap), PRISM_OK, "snap checkbox OFF");
  CHECK_EQ_I32(snap.menu_auto_save_checked, 0, "menu_auto_save_checked == 0");
  CHECK_EQ_I32(snap.app_menu_command_count, 4, "command count == 4");
  CHECK(win_read_menu_item_info(view_menu, 0, &fstate, &ftype, &wid, &sub, &text), "read unchecked Auto-Save");
  CHECK((fstate & MFS_CHECKED) == 0, "Toggle Auto-Save back to MFS_UNCHECKED");

  /* 6. Nested Export -> Export CSV via Ctrl+Shift+E */
  CHECK_EQ_I32(
      prism_windows_host_translate_accelerator(host, 'E', PRISM_MODIFIER_CTRL | PRISM_MODIFIER_SHIFT),
      1,
      "Ctrl+Shift+E handled");
  CHECK_EQ_I32(prism_windows_host_query_workspace_snapshot(host, &snap), PRISM_OK, "snap after Export CSV");
  CHECK_EQ_I32(snap.app_menu_command_count, 5, "command count == 5");
  CHECK_EQ_I32(snap.last_app_menu_command_id, PRISM_WORKSPACE_CMD_EXPORT_CSV, "last cmd == EXPORT_CSV");

  /* 7. Modal FocusTrap synergy: Ctrl+Shift+M opens modal -> controlled items MFS_GRAYED, Dismiss Modal MFS_ENABLED */
  int32_t rebuilds_pre_modal = prism_windows_host_get_stats(host).menu_full_rebuild_count;
  CHECK_EQ_I32(
      prism_windows_host_translate_accelerator(host, 'M', PRISM_MODIFIER_CTRL | PRISM_MODIFIER_SHIFT),
      1,
      "Ctrl+Shift+M opens modal");
  CHECK_EQ_I32(prism_windows_host_query_workspace_snapshot(host, &snap), PRISM_OK, "snap modal open");
  CHECK_EQ_I32(prism_windows_host_query_interaction_state(host, &ist), PRISM_OK, "ist modal open");
  CHECK_EQ_I32(snap.modal_open, 1, "modal_open == 1");
  CHECK_EQ_I32(ist.trap_depth, 1, "FocusTrap depth == 1");
  CHECK(u16_equals_ascii(ist.focused_key_utf16, ist.focused_key_utf16_len, "modal-confirm"),
        "modal focused confirm");
  CHECK_EQ_I32(snap.app_menu_command_count, 6, "command count == 6");
  CHECK_EQ_I32(prism_windows_host_get_stats(host).menu_full_rebuild_count, rebuilds_pre_modal,
               "modal toggle synced HMENU incrementally with 0 full rebuilds");

  CHECK(win_read_menu_item_info(file_menu, 0, &fstate, &ftype, &wid, &sub, &text) && (fstate & MFS_GRAYED) == MFS_GRAYED,
        "New Item MFS_GRAYED during modal");
  CHECK(win_read_menu_item_info(file_menu, 1, &fstate, &ftype, &wid, &sub, &text) && (fstate & MFS_GRAYED) == MFS_GRAYED,
        "Save Workspace MFS_GRAYED during modal");
  CHECK(win_read_menu_item_info(file_menu, 3, &fstate, &ftype, &wid, &sub, &text) && (fstate & MFS_GRAYED) == MFS_GRAYED,
        "Export submenu MFS_GRAYED during modal");
  CHECK(win_read_menu_item_info(export_menu, 0, &fstate, &ftype, &wid, &sub, &text) && (fstate & MFS_GRAYED) == MFS_GRAYED,
        "Export CSV MFS_GRAYED during modal");
  CHECK(win_read_menu_item_info(view_menu, 0, &fstate, &ftype, &wid, &sub, &text) && (fstate & MFS_GRAYED) == MFS_GRAYED,
        "Toggle Auto-Save MFS_GRAYED during modal");
  CHECK(win_read_menu_item_info(window_menu, 0, &fstate, &ftype, &wid, &sub, &text) && (fstate & MFS_GRAYED) == MFS_GRAYED,
        "Open Confirm Dialog MFS_GRAYED during modal");
  CHECK(win_read_menu_item_info(window_menu, 1, &fstate, &ftype, &wid, &sub, &text) && (fstate & MFS_GRAYED) == 0,
        "Dismiss Modal remains MFS_ENABLED during modal");

  /* Attempt modal-disabled accelerators & direct WM_COMMAND -> 0 triggers! */
  CHECK_EQ_I32(prism_windows_host_translate_accelerator(host, 'N', PRISM_MODIFIER_CTRL), 0, "Ctrl+N blocked in modal");
  CHECK_EQ_I32(prism_windows_host_translate_accelerator(host, 'S', PRISM_MODIFIER_CTRL), 0, "Ctrl+S blocked in modal");
  CHECK_EQ_I32(prism_windows_host_translate_accelerator(host, 'E', PRISM_MODIFIER_CTRL | PRISM_MODIFIER_SHIFT),
               0, "Ctrl+Shift+E blocked in modal");
  CHECK_EQ_I32(prism_windows_host_send_win32_menu_command(host, PRISM_WORKSPACE_CMD_NEW_ITEM, 0),
               PRISM_OK, "direct NEW_ITEM blocked in modal");
  CHECK_EQ_I32(prism_windows_host_send_win32_menu_command(host, PRISM_WORKSPACE_CMD_EXPORT_CSV, 0),
               PRISM_OK, "direct EXPORT_CSV blocked in modal");
  CHECK_EQ_I32(prism_windows_host_query_workspace_snapshot(host, &snap), PRISM_OK, "snap after modal blocked cmds");
  CHECK_EQ_I32(snap.app_menu_command_count, 6, "0 triggers for modal-disabled commands/accelerators");

  /* Exempt Dismiss Modal (Ctrl+Shift+D) dismisses modal & restores menu enablement */
  CHECK_EQ_I32(
      prism_windows_host_translate_accelerator(host, 'D', PRISM_MODIFIER_CTRL | PRISM_MODIFIER_SHIFT),
      1,
      "Ctrl+Shift+D dismisses modal");
  CHECK_EQ_I32(prism_windows_host_query_workspace_snapshot(host, &snap), PRISM_OK, "snap post modal");
  CHECK_EQ_I32(prism_windows_host_query_interaction_state(host, &ist), PRISM_OK, "ist post modal");
  CHECK_EQ_I32(snap.modal_open, 0, "modal_open == 0");
  CHECK_EQ_I32(ist.trap_depth, 0, "FocusTrap depth == 0");
  CHECK_EQ_I32(snap.app_menu_command_count, 7, "Dismiss Modal incremented command count -> 7");
  CHECK(win_read_menu_item_info(file_menu, 0, &fstate, &ftype, &wid, &sub, &text) && (fstate & MFS_GRAYED) == 0,
        "New Item restored MFS_ENABLED");
  CHECK(win_read_menu_item_info(export_menu, 0, &fstate, &ftype, &wid, &sub, &text) && (fstate & MFS_GRAYED) == 0,
        "Export CSV restored MFS_ENABLED");
  CHECK_EQ_I32(
      prism_windows_host_translate_accelerator(host, 'E', PRISM_MODIFIER_CTRL | PRISM_MODIFIER_SHIFT),
      1,
      "Ctrl+Shift+E fires again after modal close");
  CHECK_EQ_I32(prism_windows_host_query_workspace_snapshot(host, &snap), PRISM_OK, "snap post modal export");
  CHECK_EQ_I32(snap.app_menu_command_count, 8, "command count == 8");

  /* 8. Repeated menu rebuilds (>= 6 times) + explicit full reset -> 0 HMENU/HACCEL leaks */
  int32_t hmenu_live_before = prism_windows_menu_live_hmenu_count();
  int32_t haccel_live_before = prism_windows_menu_live_haccel_count();
  for (int i = 0; i < 6; i++) {
    CHECK_EQ_I32(
        prism_windows_host_send_workspace_action(host, PRISM_WORKSPACE_ACTION_REBUILD_MENU, 0, 0),
        PRISM_OK,
        "rebuild menu iteration");
  }
  CHECK_EQ_I32(prism_windows_host_menu_request_full_reset(host), PRISM_OK, "request menu full reset");
  CHECK_EQ_I32(prism_windows_host_render_frame(host), PRISM_OK, "render after menu full reset");
  CHECK_EQ_I32(prism_windows_menu_live_hmenu_count(), hmenu_live_before,
               "6 rebuilds + full reset leaked 0 HMENU handles");
  CHECK_EQ_I32(prism_windows_menu_live_haccel_count(), haccel_live_before,
               "6 rebuilds + full reset leaked 0 HACCEL handles");
  CHECK_EQ_I32(prism_windows_host_query_workspace_snapshot(host, &snap), PRISM_OK, "snap after rebuilds");
  CHECK_EQ_I32(snap.menu_rebuild_count, 6, "menu_rebuild_count == 6");

  /* Reactive binding still works on rebuilt HMENU */
  CHECK_EQ_I32(
      prism_windows_host_send_workspace_action(host, PRISM_WORKSPACE_ACTION_TOGGLE_MENU_AUTO_SAVE, 1, 0),
      PRISM_OK,
      "toggle auto-save ON after rebuild");
  HMENU rebuilt_parent = nullptr;
  UINT rebuilt_pos = 0;
  CHECK_EQ_I32(
      prism_windows_host_find_hmenu_item_by_command(
          host, PRISM_WORKSPACE_CMD_TOGGLE_AUTO_SAVE, &rebuilt_parent, &rebuilt_pos),
      1,
      "find rebuilt Toggle Auto-Save item");
  CHECK(win_read_menu_item_info(rebuilt_parent, rebuilt_pos, &fstate, &ftype, &wid, &sub, &text) &&
            (fstate & MFS_CHECKED) != 0,
        "rebuilt Toggle Auto-Save reflects reactive MFS_CHECKED");

  /* Strict zero-leak teardown */
  prism_session_diagnostics_t final_diag = {};
  prism_windows_host_stats_t final_stats = {};
  size_t leaked = prism_windows_host_destroy(host, &final_diag, &final_stats);
  CHECK_EQ_I32(static_cast<int32_t>(leaked), 0, "menu test pool leaked 0");
  CHECK_EQ_I32(final_diag.shell_clean, 1, "shell_clean == 1");
  CHECK_EQ_I32(final_diag.is_strictly_clean, 1, "is_strictly_clean == 1");
  CHECK_EQ_I32(final_stats.menu_decode_errors, 0, "menu_decode_errors == 0");
  CHECK_EQ_I32(final_stats.menu_reentrancy_errors, 0, "menu_reentrancy_errors == 0");
  CHECK_EQ_I32(final_stats.menu_hmenu_live_count, 0, "local hmenu_live == 0");
  CHECK_EQ_I32(final_stats.menu_haccel_live_count, 0, "local haccel_live == 0");
  CHECK_EQ_I32(prism_windows_menu_live_hmenu_count(), 0, "global hmenu_live == 0");
  CHECK_EQ_I32(prism_windows_menu_live_haccel_count(), 0, "global haccel_live == 0");
  CHECK_EQ_I32(prism_windows_dnd_live_drop_target_count(), 0, "global drop_target_live == 0");
  CHECK_EQ_I32(prism_windows_a11y_live_provider_count(), 0, "global uia_live == 0");
  CHECK_EQ_I32(prism_windows_text_global_live_count(), 0, "global dw_live == 0");

  std::printf(
      "  [ok] m03_1_windows_hmenu_accels_wm_command_modal_dpi_and_rebuilds "
      "(cmds=%d, rejected=%d, rebuilds=%d, hmenu_live=%d, haccel_live=%d, drop_target_live=%d)\n",
      final_stats.menu_commands_dispatched,
      final_stats.menu_commands_rejected,
      final_stats.menu_full_rebuild_count,
      prism_windows_menu_live_hmenu_count(),
      prism_windows_menu_live_haccel_count(),
      prism_windows_dnd_live_drop_target_count());
}

/* ---- Test 27 (Q-07 M-03.1): Multi-window HMENU/HACCEL isolation & HostEvent::Close immediate teardown ---- */

static void test_m03_1_windows_menu_multiwindow_isolation_and_close_path(void) {
  g_tests_run += 1;

  CHECK_EQ_I32(prism_windows_menu_live_hmenu_count(), 0, "hmenu_live == 0 at start");
  CHECK_EQ_I32(prism_windows_menu_live_haccel_count(), 0, "haccel_live == 0 at start");
  CHECK_EQ_I32(prism_windows_dnd_live_drop_target_count(), 0, "drop_target_live == 0 at start");

  prism_windows_host_config_t cfg_ws = prism_windows_host_default_config(PRISM_APP_KIND_WORKSPACE);
  cfg_ws.logical_width = 1000.0;
  cfg_ws.logical_height = 600.0;
  prism_windows_host_config_t cfg_cnt = prism_windows_host_default_config(PRISM_APP_KIND_COUNTER);
  cfg_cnt.logical_width = 400.0;
  cfg_cnt.logical_height = 300.0;

  prism_windows_host_t *win_a = prism_windows_host_create(&cfg_ws);
  prism_windows_host_t *win_b = prism_windows_host_create(&cfg_ws);
  prism_windows_host_t *win_c = prism_windows_host_create(&cfg_cnt);
  CHECK(win_a != nullptr && win_b != nullptr && win_c != nullptr, "created 3 concurrent Windows hosts");

  CHECK_EQ_I32(prism_windows_host_render_frame(win_a), PRISM_OK, "render win_a");
  CHECK_EQ_I32(prism_windows_host_render_frame(win_b), PRISM_OK, "render win_b");
  CHECK_EQ_I32(prism_windows_host_render_frame(win_c), PRISM_OK, "render win_c");

  CHECK(prism_windows_host_get_hmenu(win_a) != nullptr &&
            prism_windows_host_get_hmenu(win_b) != nullptr &&
            prism_windows_host_get_hmenu(win_a) != prism_windows_host_get_hmenu(win_b),
        "distinct HMENU handles per workspace window");
  CHECK(prism_windows_host_get_hmenu(win_c) == nullptr &&
            GetMenu(prism_windows_host_get_hwnd(win_c)) == nullptr,
        "empty-menu counter window has no HMENU attached");
  CHECK_EQ_I32(prism_windows_menu_live_hmenu_count(), 10, "10 live HMENUs across 2 workspace windows");
  CHECK_EQ_I32(prism_windows_menu_live_haccel_count(), 2, "2 live HACCELs across 2 workspace windows");
  CHECK_EQ_I32(prism_windows_dnd_live_drop_target_count(), 3, "3 live COM IDropTargets across 3 windows");

  /* Disable Save on win_a only -> win_b unaffected */
  CHECK_EQ_I32(
      prism_windows_host_send_workspace_action(win_a, PRISM_WORKSPACE_ACTION_TOGGLE_MENU_SAVE_ENABLED, -1, 0),
      PRISM_OK,
      "disable Save on win_a only");
  CHECK_EQ_I32(prism_windows_host_translate_accelerator(win_a, 'S', PRISM_MODIFIER_CTRL),
               0, "win_a Ctrl+S disabled");
  CHECK_EQ_I32(prism_windows_host_translate_accelerator(win_b, 'S', PRISM_MODIFIER_CTRL),
               1, "win_b Ctrl+S still enabled");
  prism_workspace_snapshot_t snap_a, snap_b;
  CHECK_EQ_I32(prism_windows_host_query_workspace_snapshot(win_a, &snap_a), PRISM_OK, "snap_a");
  CHECK_EQ_I32(prism_windows_host_query_workspace_snapshot(win_b, &snap_b), PRISM_OK, "snap_b");
  CHECK_EQ_I32(snap_a.app_menu_command_count, 0, "win_a cmd count == 0");
  CHECK_EQ_I32(snap_b.app_menu_command_count, 1, "win_b cmd count == 1");

  /* Destroy win_a -> win_b stays fully functional */
  prism_session_diagnostics_t da = {}, db = {}, dc = {};
  prism_windows_host_stats_t sa = {}, sb = {}, sc = {};
  CHECK_EQ_I32(static_cast<int32_t>(prism_windows_host_destroy(win_a, &da, &sa)), 0, "destroy win_a");
  CHECK_EQ_I32(da.shell_clean, 1, "win_a shell_clean == 1");
  CHECK_EQ_I32(prism_windows_menu_live_hmenu_count(), 5, "5 live HMENUs remain for win_b");
  CHECK_EQ_I32(prism_windows_menu_live_haccel_count(), 1, "1 live HACCEL remains for win_b");
  CHECK_EQ_I32(prism_windows_host_translate_accelerator(win_b, 'E', PRISM_MODIFIER_CTRL | PRISM_MODIFIER_SHIFT),
               1, "win_b Ctrl+Shift+E works after win_a destroy");

  /* HostEvent::Close immediately tears down win_b's HMENU, HACCEL, and IDropTarget BEFORE destroy() */
  prism_host_event_t ev_close = prism_event_close();
  CHECK_EQ_I32(prism_windows_host_dispatch_event(win_b, &ev_close), PRISM_OK, "dispatch Close to win_b");
  CHECK_EQ_I32(prism_windows_menu_live_hmenu_count(), 0, "hmenu_live == 0 immediately after HostEvent::Close");
  CHECK_EQ_I32(prism_windows_menu_live_haccel_count(), 0, "haccel_live == 0 immediately after HostEvent::Close");
  CHECK_EQ_I32(prism_windows_dnd_live_drop_target_count(), 1, "only win_c IDropTarget remains after win_b Close");

  CHECK_EQ_I32(static_cast<int32_t>(prism_windows_host_destroy(win_b, &db, &sb)), 0, "destroy win_b");
  CHECK_EQ_I32(db.shell_clean, 1, "win_b shell_clean == 1");
  CHECK_EQ_I32(static_cast<int32_t>(prism_windows_host_destroy(win_c, &dc, &sc)), 0, "destroy win_c");
  CHECK_EQ_I32(dc.shell_clean, 1, "win_c shell_clean == 1");
  CHECK_EQ_I32(dc.is_strictly_clean, 1, "shared runtime strictly clean");
  CHECK_EQ_I32(prism_windows_menu_live_hmenu_count(), 0, "hmenu_live == 0");
  CHECK_EQ_I32(prism_windows_menu_live_haccel_count(), 0, "haccel_live == 0");
  CHECK_EQ_I32(prism_windows_dnd_live_drop_target_count(), 0, "drop_target_live == 0");

  std::printf(
      "  [ok] m03_1_windows_menu_multiwindow_isolation_and_close_path "
      "(hmenu_live=%d, haccel_live=%d, drop_target_live=%d, runtime_clean=%d)\n",
      prism_windows_menu_live_hmenu_count(),
      prism_windows_menu_live_haccel_count(),
      prism_windows_dnd_live_drop_target_count(),
      prism_bridge_runtime_is_clean());
}

/* ---- Test 28 & 29 (Q-07 M-03.1): COM IDropTarget + OLE/UIA STA coexistence (R-04), rounded/scroll clip, D2D/WARP pixels, Unicode/Emoji, modal & 2x DPI ---- */

static void test_m03_1_windows_com_idrop_target_rounded_clip_scroll_pixels_payloads_and_modal(
    prism_windows_backend_t requested_backend,
    const char *label) {
  g_tests_run += 1;

  CHECK_EQ_I32(prism_windows_dnd_live_drop_target_count(), 0, "drop_target_live == 0 before DnD test");
  CHECK_EQ_I32(static_cast<int32_t>(InterlockedCompareExchange(&g_test_data_obj_live, 0, 0)),
               0, "test data object live == 0");

  prism_windows_host_config_t cfg = prism_windows_host_default_config(PRISM_APP_KIND_WORKSPACE);
  cfg.logical_width = 1000.0;
  cfg.logical_height = 600.0;
  cfg.scale_factor = 1.0;
  cfg.requested_backend = requested_backend;

  prism_windows_host_t *host = prism_windows_host_create(&cfg);
  CHECK(host != nullptr, "create workspace host for Windows COM IDropTarget test");
  CHECK_EQ_I32(prism_windows_host_render_frame(host), PRISM_OK, "render frame 0");

  /* Risk R-04: verify OleInitialize + RegisterDragDrop succeeded alongside CoInitializeEx(STA) & UIAutomation! */
  prism_windows_host_stats_t st = prism_windows_host_get_stats(host);
  CHECK(SUCCEEDED(static_cast<HRESULT>(st.dnd_ole_init_hr)),
        "R-04: OleInitialize succeeded on STA thread without RPC_E_CHANGED_MODE");
  CHECK_EQ_I32(st.dnd_ole_register_hr, static_cast<int32_t>(S_OK),
               "R-04: RegisterDragDrop(hwnd, IDropTarget) returned S_OK");
  CHECK_EQ_I32(st.dnd_registered_with_ole, 1, "R-04: registered_with_ole == 1");
  CHECK_EQ_I32(prism_windows_dnd_live_drop_target_count(), 1, "exactly 1 live COM IDropTarget");

  /* Verify UIAutomation COM Provider still coexists cleanly on the same OLE-registered HWND (R-04). */
  {
    WinComPtr<IRawElementProviderFragmentRoot> uia_root;
    CHECK(SUCCEEDED(prism_windows_host_get_a11y_root_provider(host, uia_root.put())) && uia_root,
          "R-04: UIAutomation root provider coexists with OLE RegisterDragDrop");
  }

  int32_t pw = 0, ph = 0;
  prism_windows_host_get_physical_size(host, &pw, &ph);
  CHECK_EQ_I32(pw, 1000, "1.0x phys_w == 1000");
  CHECK_EQ_I32(ph, 600, "1.0x phys_h == 600");
  size_t px_bytes = static_cast<size_t>(pw) * static_cast<size_t>(ph) * 4U;
  uint8_t *px_base = static_cast<uint8_t *>(std::malloc(px_bytes));
  uint8_t *px_cur = static_cast<uint8_t *>(std::malloc(px_bytes));
  CHECK(px_base != nullptr && px_cur != nullptr, "alloc 1.0x pixel buffers");
  CHECK_EQ_I32(prism_windows_host_read_pixels(host, px_base, px_bytes), PRISM_OK, "read baseline pixels");
  CHECK_EQ_I32(count_color_near_pixels(px_base, pw, ph, 40, 408, 180, 448, 59, 130, 246, 2), 0,
               "0 highlight pixels in drop-files baseline");
  CHECK_EQ_I32(count_color_near_pixels(px_base, pw, ph, 40, 500, 180, 544, 59, 130, 246, 2), 0,
               "0 highlight pixels in drop-text baseline");

  /* Windows backslash paths with Chinese & 4-byte Emoji surrogate pairs + Unicode text */
  /* Raw: "C:\测试目录\报告_😀.txt" -> Normalized: "C:/测试目录/报告_😀.txt" */
  const uint16_t u16_win_path0[17] = {
      'C', ':', '\\', 0x6D4BU, 0x8BD5U, 0x76EEU, 0x5F55U, '\\',
      0x62A5U, 0x544AU, '_', 0xD83DU, 0xDE00U, '.', 't', 'x', 't'};
  const uint16_t u16_exp_path0[17] = {
      'C', ':', '/', 0x6D4BU, 0x8BD5U, 0x76EEU, 0x5F55U, '/',
      0x62A5U, 0x544AU, '_', 0xD83DU, 0xDE00U, '.', 't', 'x', 't'};
  /* Raw: "C:\文档\\汇总_🎉.xlsx" -> Normalized: "C:/文档/汇总_🎉.xlsx" */
  const uint16_t u16_win_path1[17] = {
      'C', ':', '\\', 0x6587U, 0x6863U, '\\', '\\',
      0x6C47U, 0x603BU, '_', 0xD83CU, 0xDF89U, '.', 'x', 'l', 's', 'x'};
  const uint16_t u16_exp_path1[16] = {
      'C', ':', '/', 0x6587U, 0x6863U, '/',
      0x6C47U, 0x603BU, '_', 0xD83CU, 0xDF89U, '.', 'x', 'l', 's', 'x'};
  const prism_utf16_slice_t drag_paths[2] = {
      {u16_win_path0, 17},
      {u16_win_path1, 17},
  };
  /* "你好🚀Prism😀中文" */
  const uint16_t u16_emoji_text[13] = {
      0x4F60U, 0x597DU, 0xD83DU, 0xDE80U, 'P', 'r', 'i', 's', 'm',
      0xD83DU, 0xDE00U, 0x4E2DU, 0x6587U};

  int32_t files_hl_blue = 0;
  int32_t text_hl_blue = 0;
  int32_t hidden_hl_blue = 0;

  {
    WinComPtr<IDropTarget> drop_target;
    CHECK(SUCCEEDED(prism_windows_host_get_drop_target(host, drop_target.put())) && drop_target,
          "acquired live COM IDropTarget");
    /* Verify standard COM QueryInterface identity */
    {
      WinComPtr<IUnknown> unk;
      CHECK(SUCCEEDED(drop_target->QueryInterface(IID_IUnknown, reinterpret_cast<void **>(unk.put()))) && unk,
            "IDropTarget QueryInterface(IID_IUnknown) S_OK");
    }

    WinComPtr<IDataObject> data_both(new TestWinDataObject(u16_emoji_text, 13, drag_paths, 2));
    WinComPtr<IDataObject> data_files(new TestWinDataObject(nullptr, 0, drag_paths, 2));
    WinComPtr<IDataObject> data_text(new TestWinDataObject(u16_emoji_text, 13, nullptr, 0));

    prism_drag_feedback_t fb;
    prism_frame_stats_t fstats;
    prism_workspace_snapshot_t snap;

    /* 1. RoundedRect (r=24px) corner clip negative controls: (6,390), (214,390), (6,562) */
    const double corner_pts[3][2] = {{6.0, 390.0}, {214.0, 390.0}, {6.0, 562.0}};
    for (int i = 0; i < 3; i++) {
      DWORD eff = DROPEFFECT_COPY | DROPEFFECT_MOVE;
      POINTL ptl = logical_to_screen_pointl(host, corner_pts[i][0], corner_pts[i][1]);
      CHECK(SUCCEEDED(drop_target->DragEnter(data_both.get(), 0, ptl, &eff)), "corner DragEnter S_OK");
      CHECK_EQ_I32(static_cast<int32_t>(eff), static_cast<int32_t>(DROPEFFECT_NONE),
                   "rounded corner clip negative returns DROPEFFECT_NONE");
      CHECK_EQ_I32(prism_windows_host_query_drag_feedback(host, &fb), PRISM_OK, "query fb corner");
      CHECK_EQ_I32(fb.active_target_id, 0, "0 active target outside rounded corner");
      CHECK(SUCCEEDED(drop_target->DragLeave()), "corner DragLeave S_OK");
    }
    CHECK_EQ_I32(prism_windows_host_read_pixels(host, px_cur, px_bytes), PRISM_OK, "read px after corners");
    CHECK_EQ_I32(count_differing_pixels(px_base, px_cur, pw, ph, 0, 0, pw, ph), 0,
                 "0 backing pixel changes after rounded corner negative checks");

    /* 2. Enter visible drop-files (110,428) -> DROPEFFECT_COPY + local micro-damage (0 layout, 0 DWrite reshape) */
    int32_t dw_before = prism_windows_host_get_stats(host).dw_measure_calls;
    DWORD eff = DROPEFFECT_COPY | DROPEFFECT_MOVE;
    POINTL pt_files = logical_to_screen_pointl(host, 110.0, 428.0);
    CHECK(SUCCEEDED(drop_target->DragEnter(data_files.get(), 0, pt_files, &eff)), "drop-files DragEnter S_OK");
    CHECK_EQ_I32(static_cast<int32_t>(eff), static_cast<int32_t>(DROPEFFECT_COPY),
                 "drop-files returns DROPEFFECT_COPY");
    CHECK_EQ_I32(prism_windows_host_query_drag_feedback(host, &fb), PRISM_OK, "query fb drop-files");
    CHECK_EQ_I32(fb.drag_active, 1, "drag_active == 1");
    CHECK(fb.active_target_id > 0, "drop-files target id valid");
    int32_t files_target_id = fb.active_target_id;

    CHECK_EQ_I32(prism_windows_host_get_frame_stats(host, &fstats), PRISM_OK, "frame stats highlight");
    st = prism_windows_host_get_stats(host);
    CHECK_EQ_I32(fstats.layout_patches, 0, "highlight triggered 0 layout patches");
    CHECK_EQ_I32(fstats.text_measure_calls, 0, "highlight triggered 0 text measures");
    CHECK_EQ_I32(st.dw_measure_calls, dw_before, "highlight triggered 0 DirectWrite reshapes");
    CHECK_EQ_I32(fstats.damage_rect_count, 1, "highlight emitted 1 local damage rect");
    CHECK(fstats.damage_area > 0.0 && fstats.damage_area < 25000.0,
          "highlight damage_area strictly local (< 25000 px^2 vs 600000 viewport)");

    CHECK_EQ_I32(prism_windows_host_read_pixels(host, px_cur, px_bytes), PRISM_OK, "read px drop-files highlight");
    files_hl_blue = count_color_near_pixels(px_cur, pw, ph, 40, 408, 180, 448, 59, 130, 246, 2);
    CHECK(files_hl_blue >= 5000, "drop-files rendered vivid blue highlight in D2D/WARP backing");
    CHECK_EQ_I32(count_differing_pixels(px_base, px_cur, pw, ph, 240, 40, 980, 560), 0,
                 "right pane pixels untouched during local drop-files highlight");

    /* 3. Mismatched data kind (text-only over drop-files) -> DROPEFFECT_NONE, then DragOver to drop-text -> MOVE */
    CHECK(SUCCEEDED(drop_target->DragLeave()), "leave files drag");
    eff = DROPEFFECT_COPY | DROPEFFECT_MOVE;
    CHECK(SUCCEEDED(drop_target->DragEnter(data_text.get(), 0, pt_files, &eff)), "text over drop-files DragEnter");
    CHECK_EQ_I32(static_cast<int32_t>(eff), static_cast<int32_t>(DROPEFFECT_NONE),
                 "text-only over drop-files returns DROPEFFECT_NONE");

    eff = DROPEFFECT_COPY | DROPEFFECT_MOVE;
    POINTL pt_text = logical_to_screen_pointl(host, 110.0, 522.0);
    CHECK(SUCCEEDED(drop_target->DragOver(0, pt_text, &eff)), "DragOver drop-text with cached text payload");
    CHECK_EQ_I32(static_cast<int32_t>(eff), static_cast<int32_t>(DROPEFFECT_MOVE),
                 "drop-text returns DROPEFFECT_MOVE");
    CHECK_EQ_I32(prism_windows_host_query_drag_feedback(host, &fb), PRISM_OK, "query fb drop-text");
    CHECK(fb.active_target_id > 0 && fb.active_target_id != files_target_id, "switched to drop-text target");

    CHECK_EQ_I32(prism_windows_host_read_pixels(host, px_cur, px_bytes), PRISM_OK, "read px drop-text highlight");
    CHECK_EQ_I32(count_color_near_pixels(px_cur, pw, ph, 40, 408, 180, 448, 59, 130, 246, 2), 0,
                 "drop-files highlight cleared");
    text_hl_blue = count_color_near_pixels(px_cur, pw, ph, 40, 500, 180, 544, 59, 130, 246, 2);
    CHECK(text_hl_blue >= 5000, "drop-text rendered vivid blue highlight in D2D/WARP backing");

    /* 4. DragLeave clears highlight with byte-exact baseline recovery (zero afterimage) */
    CHECK(SUCCEEDED(drop_target->DragLeave()), "DragLeave S_OK");
    CHECK_EQ_I32(prism_windows_host_query_drag_feedback(host, &fb), PRISM_OK, "query fb after leave");
    CHECK_EQ_I32(fb.drag_active, 0, "drag_active == 0 after DragLeave");
    CHECK_EQ_I32(fb.active_target_id, 0, "active_target_id == 0 after DragLeave");
    CHECK_EQ_I32(prism_windows_host_get_frame_stats(host, &fstats), PRISM_OK, "frame stats after leave");
    CHECK_EQ_I32(fstats.layout_patches, 0, "leave triggered 0 layout patches");
    CHECK(fstats.damage_area > 0.0 && fstats.damage_area < 25000.0, "leave erasure strictly local");
    CHECK_EQ_I32(prism_windows_host_read_pixels(host, px_cur, px_bytes), PRISM_OK, "read px after leave");
    CHECK_EQ_I32(count_differing_pixels(px_base, px_cur, pw, ph, 0, 0, pw, ph), 0,
                 "backing pixels restored byte-for-byte to baseline after DragLeave");

    /* 5. Scroll-clipped drop-hidden: negative at scroll_y=0, scroll to 160 -> drop-files clipped & drop-hidden accepts CF_HDROP! */
    eff = DROPEFFECT_COPY;
    POINTL pt_hidden0 = logical_to_screen_pointl(host, 110.0, 640.0);
    CHECK(SUCCEEDED(drop_target->DragEnter(data_files.get(), 0, pt_hidden0, &eff)), "unscrolled hidden DragEnter");
    CHECK_EQ_I32(static_cast<int32_t>(eff), static_cast<int32_t>(DROPEFFECT_NONE),
                 "unscrolled drop-hidden returns DROPEFFECT_NONE");
    CHECK(SUCCEEDED(drop_target->DragLeave()), "leave unscrolled hidden");

    CHECK_EQ_I32(
        prism_windows_host_send_workspace_action(host, PRISM_WORKSPACE_ACTION_SCROLL_DROP_DOCK, 160, 0),
        PRISM_OK,
        "scroll DropDock to 160");
    CHECK_EQ_I32(prism_windows_host_query_workspace_snapshot(host, &snap), PRISM_OK, "snap dock scrolled");
    CHECK(std::fabs(snap.drop_dock_scroll_y - 160.0) < 0.05, "drop_dock_scroll_y == 160.0");

    eff = DROPEFFECT_COPY;
    POINTL pt_scrolled_out = logical_to_screen_pointl(host, 110.0, 268.0);
    CHECK(SUCCEEDED(drop_target->DragEnter(data_files.get(), 0, pt_scrolled_out, &eff)), "scrolled-out drop-files");
    CHECK_EQ_I32(static_cast<int32_t>(eff), static_cast<int32_t>(DROPEFFECT_NONE),
                 "scrolled-out drop-files returns DROPEFFECT_NONE");

    eff = DROPEFFECT_COPY;
    POINTL pt_hidden1 = logical_to_screen_pointl(host, 110.0, 490.0);
    CHECK(SUCCEEDED(drop_target->DragOver(0, pt_hidden1, &eff)), "scrolled-in drop-hidden DragOver");
    CHECK_EQ_I32(static_cast<int32_t>(eff), static_cast<int32_t>(DROPEFFECT_COPY),
                 "scrolled-in drop-hidden returns DROPEFFECT_COPY");
    CHECK_EQ_I32(prism_windows_host_read_pixels(host, px_cur, px_bytes), PRISM_OK, "read px drop-hidden highlight");
    hidden_hl_blue = count_color_near_pixels(px_cur, pw, ph, 40, 468, 180, 512, 59, 130, 246, 2);
    CHECK(hidden_hl_blue >= 5000, "scrolled-in drop-hidden rendered blue highlight");

    eff = DROPEFFECT_COPY;
    CHECK(SUCCEEDED(drop_target->Drop(data_files.get(), 0, pt_hidden1, &eff)), "Drop CF_HDROP onto drop-hidden");
    CHECK_EQ_I32(static_cast<int32_t>(eff), static_cast<int32_t>(DROPEFFECT_COPY),
                 "Drop returned DROPEFFECT_COPY");

    CHECK_EQ_I32(prism_windows_host_query_drag_feedback(host, &fb), PRISM_OK, "query fb after file drop");
    CHECK_EQ_I32(fb.drag_active, 0, "drag_active == 0 after drop");
    CHECK_EQ_I32(fb.last_drop_accepted, 1, "last_drop_accepted == 1");
    CHECK_EQ_I32(fb.last_drop_effect, PRISM_DROP_EFFECT_COPY, "last_drop_effect == COPY");
    CHECK_EQ_I32(fb.dropped_path_count, 2, "dropped_path_count == 2");

    uint16_t pbuf[64] = {};
    int32_t plen = 0;
    CHECK_EQ_I32(prism_windows_host_read_dropped_path(0, pbuf, 64, &plen), PRISM_OK, "read normalized path 0");
    CHECK(u16_equals_units(pbuf, plen, u16_exp_path0, 17),
          "CF_HDROP path 0 normalized to C:/测试目录/报告_😀.txt exact");
    CHECK_EQ_I32(prism_windows_host_read_dropped_path(1, pbuf, 64, &plen), PRISM_OK, "read normalized path 1");
    CHECK(u16_equals_units(pbuf, plen, u16_exp_path1, 16),
          "CF_HDROP path 1 normalized to C:/文档/汇总_🎉.xlsx exact");

    CHECK_EQ_I32(prism_windows_host_query_workspace_snapshot(host, &snap), PRISM_OK, "snap after file drop");
    CHECK_EQ_I32(snap.drop_count, 1, "drop_count == 1");
    CHECK(u16_equals_ascii(snap.last_drop_zone_utf16, snap.last_drop_zone_utf16_len, "drop-hidden"),
          "last_drop_zone == drop-hidden");
    CHECK_EQ_I32(prism_windows_host_read_pixels(host, px_cur, px_bytes), PRISM_OK, "read px after file drop");
    CHECK_EQ_I32(count_color_near_pixels(px_cur, pw, ph, 40, 468, 180, 512, 59, 130, 246, 2), 0,
                 "drop-hidden highlight cleared immediately after drop");

    /* 6. Scroll back to 0 and Drop CF_UNICODETEXT with 4-byte Emoji surrogate pairs onto drop-text */
    CHECK_EQ_I32(
        prism_windows_host_send_workspace_action(host, PRISM_WORKSPACE_ACTION_SCROLL_DROP_DOCK, 0, 0),
        PRISM_OK,
        "scroll DropDock back to 0");
    eff = DROPEFFECT_MOVE;
    CHECK(SUCCEEDED(drop_target->Drop(data_text.get(), 0, pt_text, &eff)), "Drop CF_UNICODETEXT onto drop-text");
    CHECK_EQ_I32(static_cast<int32_t>(eff), static_cast<int32_t>(DROPEFFECT_MOVE),
                 "text drop returned DROPEFFECT_MOVE");
    CHECK_EQ_I32(prism_windows_host_query_drag_feedback(host, &fb), PRISM_OK, "query fb after text drop");
    CHECK_EQ_I32(fb.last_drop_accepted, 1, "last_drop_accepted == 1");
    CHECK_EQ_I32(fb.last_drop_effect, PRISM_DROP_EFFECT_MOVE, "last_drop_effect == MOVE");
    CHECK(u16_equals_units(fb.dropped_text_utf16, fb.dropped_text_utf16_len, u16_emoji_text, 13),
          "CF_UNICODETEXT dropped_text_utf16 matches 你好🚀Prism😀中文 exact");
    CHECK_EQ_I32(prism_windows_host_query_workspace_snapshot(host, &snap), PRISM_OK, "snap after text drop");
    CHECK_EQ_I32(snap.drop_count, 2, "drop_count == 2");
    CHECK(u16_equals_ascii(snap.last_drop_zone_utf16, snap.last_drop_zone_utf16_len, "drop-text"),
          "last_drop_zone == drop-text");

    /* 7. Modal occlusion: open modal -> background DropDock zero penetration */
    CHECK_EQ_I32(
        prism_windows_host_send_workspace_action(host, PRISM_WORKSPACE_ACTION_OPEN_MODAL, 0, 0),
        PRISM_OK,
        "open modal for drag occlusion");
    eff = DROPEFFECT_COPY;
    CHECK(SUCCEEDED(drop_target->DragEnter(data_files.get(), 0, pt_files, &eff)), "modal DragEnter");
    CHECK_EQ_I32(static_cast<int32_t>(eff), static_cast<int32_t>(DROPEFFECT_NONE),
                 "modal blocks background drop-files DragEnter");
    eff = DROPEFFECT_COPY;
    CHECK(SUCCEEDED(drop_target->Drop(data_files.get(), 0, pt_files, &eff)), "modal Drop");
    CHECK_EQ_I32(static_cast<int32_t>(eff), static_cast<int32_t>(DROPEFFECT_NONE),
                 "modal blocks background drop-files Drop");
    CHECK_EQ_I32(prism_windows_host_query_workspace_snapshot(host, &snap), PRISM_OK, "snap during modal");
    CHECK_EQ_I32(snap.drop_count, 2, "drop_count unchanged during modal");

    CHECK_EQ_I32(
        prism_windows_host_send_workspace_action(host, PRISM_WORKSPACE_ACTION_CLOSE_MODAL, 0, 0),
        PRISM_OK,
        "close modal");
    eff = DROPEFFECT_COPY;
    CHECK(SUCCEEDED(drop_target->DragEnter(data_files.get(), 0, pt_files, &eff)), "post-modal DragEnter");
    CHECK_EQ_I32(static_cast<int32_t>(eff), static_cast<int32_t>(DROPEFFECT_COPY),
                 "drop-files restored after modal close");
    CHECK(SUCCEEDED(drop_target->DragLeave()), "leave post-modal");

    /* 8. High-DPI 2.0x hot-switch: ScreenToClient + / 2.0 scaling & 2x physical highlight pixels */
    CHECK_EQ_I32(prism_windows_host_trigger_dpi_changed(host, 2.0), PRISM_OK, "DPI hot-switch 2.0x for DnD");
    int32_t pw2 = 0, ph2 = 0;
    prism_windows_host_get_physical_size(host, &pw2, &ph2);
    CHECK_EQ_I32(pw2, 2000, "2x phys_w == 2000");
    CHECK_EQ_I32(ph2, 1200, "2x phys_h == 1200");

    eff = DROPEFFECT_COPY;
    POINTL pt_2x_corner = logical_to_screen_pointl(host, 6.0, 390.0);
    CHECK(SUCCEEDED(drop_target->DragEnter(data_files.get(), 0, pt_2x_corner, &eff)), "2x corner DragEnter");
    CHECK_EQ_I32(static_cast<int32_t>(eff), static_cast<int32_t>(DROPEFFECT_NONE),
                 "2x rounded corner negative -> DROPEFFECT_NONE");
    eff = DROPEFFECT_COPY;
    POINTL pt_2x_files = logical_to_screen_pointl(host, 110.0, 428.0);
    CHECK(SUCCEEDED(drop_target->DragOver(0, pt_2x_files, &eff)), "2x drop-files DragOver");
    CHECK_EQ_I32(static_cast<int32_t>(eff), static_cast<int32_t>(DROPEFFECT_COPY),
                 "2x drop-files hit -> DROPEFFECT_COPY");

    size_t px2_bytes = static_cast<size_t>(pw2) * static_cast<size_t>(ph2) * 4U;
    uint8_t *px_2x = static_cast<uint8_t *>(std::malloc(px2_bytes));
    CHECK(px_2x != nullptr, "alloc 2x pixel buffer");
    CHECK_EQ_I32(prism_windows_host_read_pixels(host, px_2x, px2_bytes), PRISM_OK, "read 2x pixels");
    int32_t hl_2x_blue = count_color_near_pixels(px_2x, pw2, ph2, 80, 816, 360, 896, 59, 130, 246, 2);
    CHECK(hl_2x_blue >= 20000, "2.0x D2D/WARP backing rendered scaled highlight (>= 20000 physical px)");
    CHECK(SUCCEEDED(drop_target->DragLeave()), "2x DragLeave");
    CHECK_EQ_I32(prism_windows_host_read_pixels(host, px_2x, px2_bytes), PRISM_OK, "read 2x pixels after leave");
    CHECK_EQ_I32(count_color_near_pixels(px_2x, pw2, ph2, 80, 816, 360, 896, 59, 130, 246, 2), 0,
                 "2.0x highlight cleanly erased after DragLeave");
    std::free(px_2x);
  } /* All COM WinComPtr<IDropTarget> and TestWinDataObject refs released here */

  std::free(px_base);
  std::free(px_cur);

  CHECK_EQ_I32(static_cast<int32_t>(InterlockedCompareExchange(&g_test_data_obj_live, 0, 0)),
               0, "0 leaked TestWinDataObject COM instances");

  /* Strict zero-leak teardown */
  prism_session_diagnostics_t final_diag = {};
  prism_windows_host_stats_t final_stats = {};
  size_t leaked = prism_windows_host_destroy(host, &final_diag, &final_stats);
  CHECK_EQ_I32(static_cast<int32_t>(leaked), 0, "DnD test pool leaked 0");
  CHECK_EQ_I32(final_diag.shell_clean, 1, "DnD test shell_clean == 1");
  CHECK_EQ_I32(final_diag.a11y_clean, 1, "DnD test a11y_clean == 1");
  CHECK_EQ_I32(final_diag.is_strictly_clean, 1, "DnD test is_strictly_clean == 1");
  CHECK_EQ_I32(final_stats.dnd_ole_revoke_hr, static_cast<int32_t>(S_OK),
               "R-04: RevokeDragDrop returned S_OK");
  CHECK_EQ_I32(prism_windows_menu_live_hmenu_count(), 0, "DnD test hmenu_live == 0");
  CHECK_EQ_I32(prism_windows_menu_live_haccel_count(), 0, "DnD test haccel_live == 0");
  CHECK_EQ_I32(prism_windows_dnd_live_drop_target_count(), 0, "DnD test drop_target_live == 0");
  CHECK_EQ_I32(prism_windows_a11y_live_provider_count(), 0, "DnD test uia_live == 0");
  CHECK_EQ_I32(prism_windows_text_global_live_count(), 0, "DnD test dw_live == 0");

  std::printf(
      "  [ok] m03_1_windows_com_idrop_target_rounded_clip_scroll_pixels_payloads_and_modal [%s] "
      "(enter=%d, over=%d, leave=%d, drop=%d, hl_files=%d, hl_text=%d, hl_hidden=%d, drop_target_live=%d)\n",
      label,
      final_stats.dnd_drag_enter_count,
      final_stats.dnd_drag_over_count,
      final_stats.dnd_drag_leave_count,
      final_stats.dnd_drop_count,
      files_hl_blue,
      text_hl_blue,
      hidden_hl_blue,
      prism_windows_dnd_live_drop_target_count());
}

/* ---- Test 30 (Q-08 M-02.1): 200-round full-stack 8-stage Windows endurance, COM/DW/GDI & GetProcessMemoryInfo ---- */

typedef struct win_endurance_acc {
  int64_t layout_visited;
  int64_t layout_cache_hits;
  int64_t scene_recomputed;
  int32_t max_scene_recomputed;
  int64_t commit_bytes;
} win_endurance_acc_t;

static void win_endurance_record_stats(
    const prism_windows_host_t *host,
    win_endurance_acc_t *acc) {
  prism_frame_stats_t st = {};
  if (prism_windows_host_get_frame_stats(host, &st) == PRISM_OK) {
    acc->layout_visited += static_cast<int64_t>(st.layout_visited_nodes);
    acc->layout_cache_hits += static_cast<int64_t>(st.layout_cache_hits);
    acc->scene_recomputed += static_cast<int64_t>(st.scene_recomputed_nodes);
    if (st.scene_recomputed_nodes > acc->max_scene_recomputed) {
      acc->max_scene_recomputed = st.scene_recomputed_nodes;
    }
    acc->commit_bytes += static_cast<int64_t>(st.commit_bytes);
  }
}

static void test_m02_windows_endurance_200_rounds_and_memory_steady_state(void) {
  g_tests_run += 1;

  const int32_t rounds = 200;
  win_endurance_acc_t acc = {};
  int64_t total_dw_alloc = 0;
  int64_t total_dw_release = 0;
  int64_t total_dw_nonzero_final = 0;
  int64_t total_brush_create = 0;
  int64_t total_brush_release = 0;
  int64_t total_grad_draws = 0;
  int64_t total_path_draws = 0;
  int64_t total_clip_paths = 0;
  int64_t total_shadow_draws = 0;
  int64_t total_image_draws = 0;
  int64_t total_d2d_bmp_alloc = 0;
  int64_t total_d2d_bmp_release = 0;
  int32_t total_overlay_text_checks = 0;
  uint8_t showcase_rgba[16 * 16 * 4];
  for (int i = 0; i < 16 * 16; i++) {
    showcase_rgba[i * 4 + 0] = 236;
    showcase_rgba[i * 4 + 1] = 36;
    showcase_rgba[i * 4 + 2] = 164;
    showcase_rgba[i * 4 + 3] = 255;
  }
  int32_t max_brush_per_host = 0;
  int32_t blink_4k_samples = 0;
  double max_4k_blink_damage_area = 0.0;
  int32_t blink_4k_measure_calls = 0;

  const uint16_t u16_marked[4] = {0x4E2DU, 0x6587U, 0x62FCU, 0x97F3U}; /* 中文拼音 */
  const uint16_t u16_commit[2] = {0x4E2DU, 0x6587U};                   /* 中文 */
  const uint16_t u16_expected[7] = {'H', 'e', 'l', 'l', 'o', 0x4E2DU, 0x6587U};
  const uint16_t u16_win_path0[17] = {
      'C', ':', '\\', 0x6D4BU, 0x8BD5U, 0x76EEU, 0x5F55U, '\\',
      0x62A5U, 0x544AU, '_', 0xD83DU, 0xDE00U, '.', 't', 'x', 't'};
  const uint16_t u16_win_path1[17] = {
      'C', ':', '\\', 0x6587U, 0x6863U, '\\', '\\',
      0x6C47U, 0x603BU, '_', 0xD83CU, 0xDF89U, '.', 'x', 'l', 's', 'x'};
  const prism_utf16_slice_t drag_paths[2] = {
      {u16_win_path0, 17},
      {u16_win_path1, 17},
  };
  const uint16_t u16_emoji_text[13] = {
      0x4F60U, 0x597DU, 0xD83DU, 0xDE80U, 'P', 'r', 'i', 's', 'm',
      0xD83DU, 0xDE00U, 0x4E2DU, 0x6587U};

  uint64_t priv_r0 = 0ULL, ws_r0 = 0ULL;
  CHECK(win_sample_process_memory_bytes(&priv_r0, &ws_r0) == 1 && priv_r0 > 0ULL && ws_r0 > 0ULL,
        "GetProcessMemoryInfo before round 0 > 0");
  uint64_t priv_r25 = 0ULL, priv_r50 = 0ULL, priv_r100 = 0ULL, priv_r150 = 0ULL, priv_r200 = 0ULL;
  uint64_t ws_r25 = 0ULL, ws_r200 = 0ULL;

  for (int32_t r = 0; r < rounds; r++) {
    /* Stage 1: Multi-window concurrent creation (100k workspace + companion window). */
    prism_windows_host_config_t ws_cfg = prism_windows_host_default_config(PRISM_APP_KIND_WORKSPACE);
    ws_cfg.logical_width = 1000.0;
    ws_cfg.logical_height = 600.0;
    ws_cfg.scale_factor = 1.0;
    ws_cfg.requested_backend = PRISM_WINDOWS_BACKEND_AUTO;

    prism_windows_host_config_t aux_cfg = prism_windows_host_default_config(
        (r % 2 == 0) ? PRISM_APP_KIND_COUNTER : PRISM_APP_KIND_DPI_SEAM_TEST);
    aux_cfg.logical_width = 400.0;
    aux_cfg.logical_height = 300.0;
    aux_cfg.scale_factor = 2.0;
    aux_cfg.requested_backend = PRISM_WINDOWS_BACKEND_AUTO;

    prism_windows_host_t *ws = prism_windows_host_create(&ws_cfg);
    prism_windows_host_t *aux = prism_windows_host_create(&aux_cfg);
    CHECK(ws != nullptr && aux != nullptr, "Windows endurance created 2 concurrent windows");
    CHECK_EQ_I32(prism_bridge_window_active_count(), 2, "2 active windows");

    test_imm_harness imm = {};
    prism_win_imm_ops_t imm_ops = make_test_imm_ops(&imm);
    CHECK_EQ_I32(prism_windows_host_set_imm_ops(ws, &imm_ops), PRISM_OK, "install IMM32 ops");
    CHECK_EQ_I32(
        prism_windows_host_register_image_rgba8_with_id(ws, 1001, 16, 16, showcase_rgba, 16 * 4),
        PRISM_OK,
        "register WORKSPACE_SHOWCASE_IMAGE_ID=1001");
    CHECK_EQ_I32(static_cast<int32_t>(prism_windows_host_image_live_count(ws)), 1,
                 "ws image_live == 1 after register");
    CHECK_EQ_I32(prism_windows_host_render_frame(ws), PRISM_OK, "render ws frame 0");
    win_endurance_record_stats(ws, &acc);
    prism_windows_host_stats_t st_f0 = prism_windows_host_get_stats(ws);
    CHECK(st_f0.gradient_draw_calls >= 2, "Windows frame 0 rasterized linear & radial gradients");
    CHECK(st_f0.path_draw_calls >= 2, "Windows frame 0 rasterized Bezier path fill & stroke");
    CHECK(st_f0.clip_path_calls >= 1, "Windows frame 0 executed PushClipPath");
    CHECK(st_f0.image_draw_calls >= 1 && st_f0.image_bitmap_alloc_count >= 1,
          "Windows frame 0 uploaded & rasterized ID2D1Bitmap for WORKSPACE_SHOWCASE_IMAGE_ID");
    CHECK_EQ_I32(prism_windows_host_render_frame(aux), PRISM_OK, "render aux frame 0");
    win_endurance_record_stats(aux, &acc);

    /* Stage 2: 100,000-row virtual table scroll & same-key reorder. */
    CHECK_EQ_I32(
        prism_windows_host_send_workspace_action(ws, PRISM_WORKSPACE_ACTION_FOCUS_EDITOR, 0, 0),
        PRISM_OK,
        "focus editor");
    win_endurance_record_stats(ws, &acc);
    CHECK_EQ_I32(
        prism_windows_host_send_workspace_action(ws, PRISM_WORKSPACE_ACTION_REORDER_ROWS, 0, 2),
        PRISM_OK,
        "reorder 0->2");
    win_endurance_record_stats(ws, &acc);
    CHECK_EQ_I32(
        prism_windows_host_send_workspace_action(
            ws, PRISM_WORKSPACE_ACTION_SCROLL_TABLE_TO_ROW, 5000 + (r % 50) * 100, 0),
        PRISM_OK,
        "scroll offscreen");
    win_endurance_record_stats(ws, &acc);
    prism_workspace_snapshot_t snap = {};
    CHECK_EQ_I32(prism_windows_host_query_workspace_snapshot(ws, &snap), PRISM_OK, "snap offscreen");
    CHECK_EQ_I32(snap.table_item_count, 100000, "100k table items");
    CHECK(snap.table_mounted_count > 0 && snap.table_mounted_count <= 25, "bounded mounted <= 25");
    CHECK_EQ_I32(snap.table_pinned_count, 1, "1 pinned row");
    CHECK_EQ_I32(snap.active_row_mount_count, 1, "pinned row zero unmount");
    CHECK_EQ_I32(snap.active_row_index, 2, "reordered index == 2");
    CHECK_EQ_I32(
        prism_windows_host_send_workspace_action(ws, PRISM_WORKSPACE_ACTION_SCROLL_TABLE_TO_ROW, 0, 0),
        PRISM_OK,
        "scroll back 0");
    win_endurance_record_stats(ws, &acc);

    /* Stage 3: Live Resize + Per-Monitor DPI v2 hot-switch + periodic 4K (3840x2160) caret blink. */
    CHECK_EQ_I32(prism_windows_host_begin_live_resize(ws), PRISM_OK, "begin live resize");
    CHECK_EQ_I32(prism_windows_host_live_resize_to(ws, 1120.0, 660.0), PRISM_OK, "live resize 1120x660");
    win_endurance_record_stats(ws, &acc);
    CHECK_EQ_I32(prism_windows_host_live_resize_to(ws, 1000.0, 600.0), PRISM_OK, "live resize 1000x600");
    win_endurance_record_stats(ws, &acc);
    CHECK_EQ_I32(prism_windows_host_end_live_resize(ws), PRISM_OK, "end live resize");

    CHECK_EQ_I32(prism_windows_host_trigger_dpi_changed(ws, 2.0), PRISM_OK, "DPI 2.0x");
    win_endurance_record_stats(ws, &acc);
    CHECK_EQ_I32(prism_windows_host_trigger_dpi_changed(ws, 1.25), PRISM_OK, "DPI 1.25x");
    win_endurance_record_stats(ws, &acc);
    CHECK_EQ_I32(prism_windows_host_trigger_dpi_changed(ws, 1.0), PRISM_OK, "DPI 1.0x");
    win_endurance_record_stats(ws, &acc);

    /* Align 4K sampling with all steady-state memory checkpoints (r=0,24,49,99,149,199 -> rounds 1,25,50,100,150,200)
     * so r25 and r200 measure PrivateUsage in identical post-4K phase without false WARP pool oscillation. */
    if (r == 0 || r == 24 || r == 49 || r == 99 || r == 149 || r == 199) {
      prism_host_event_t ev_4k = prism_event_resize(3840.0, 2160.0, 1.0);
      CHECK_EQ_I32(prism_windows_host_dispatch_event(ws, &ev_4k), PRISM_OK, "resize 4K");
      win_endurance_record_stats(ws, &acc);
      prism_host_event_t ev_idle = prism_event_idle_tick();
      CHECK_EQ_I32(prism_windows_host_dispatch_event(ws, &ev_idle), PRISM_OK, "4K idle tick");
      prism_frame_stats_t st_4k = {};
      CHECK_EQ_I32(prism_windows_host_get_frame_stats(ws, &st_4k), PRISM_OK, "4K idle stats");
      CHECK_EQ_I32(st_4k.is_noop, 1, "4K idle noop");

      int32_t dw_measures_before = prism_windows_host_get_stats(ws).dw_measure_calls;
      for (int b = 0; b < 2; b++) {
        CHECK_EQ_I32(prism_windows_host_send_caret_blink_tick(ws), PRISM_OK, "4K blink tick");
        CHECK_EQ_I32(prism_windows_host_get_frame_stats(ws, &st_4k), PRISM_OK, "4K blink stats");
        win_endurance_record_stats(ws, &acc);
        CHECK_EQ_I32(st_4k.layout_patches, 0, "4K blink 0 layout patches");
        CHECK_EQ_I32(st_4k.text_measure_calls, 0, "4K blink 0 text_measure_calls");
        CHECK_EQ_I32(prism_windows_host_get_stats(ws).dw_measure_calls, dw_measures_before,
                     "4K blink 0 DirectWrite reshapes");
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
      CHECK_EQ_I32(prism_windows_host_dispatch_event(ws, &ev_back), PRISM_OK, "resize back from 4K");
      win_endurance_record_stats(ws, &acc);
    }

    /* Stage 4: Chinese IMM32 composition + Win32 clipboard copy/paste + Ctrl+Z undo. */
    CHECK_EQ_I32(prism_windows_host_send_win32_key_down(ws, VK_END, 0, 0), PRISM_OK, "VK_END");
    imm.comp_str = u16_marked;
    imm.comp_len = 4;
    imm.cursor_pos = 2;
    CHECK_EQ_I32(prism_windows_host_send_win32_ime_start(ws), PRISM_OK, "WM_IME_STARTCOMPOSITION");
    CHECK_EQ_I32(prism_windows_host_send_win32_ime_composition(ws, GCS_COMPSTR | GCS_CURSORPOS), PRISM_OK, "GCS_COMPSTR");
    imm.result_str = u16_commit;
    imm.result_len = 2;
    imm.comp_str = nullptr;
    imm.comp_len = 0;
    CHECK_EQ_I32(prism_windows_host_send_win32_ime_composition(ws, GCS_RESULTSTR), PRISM_OK, "GCS_RESULTSTR 中文");
    CHECK_EQ_I32(prism_windows_host_send_win32_ime_end(ws), PRISM_OK, "WM_IME_ENDCOMPOSITION");

    CHECK_EQ_I32(prism_windows_host_send_win32_key_down(ws, 'A', PRISM_MODIFIER_CTRL, 0), PRISM_OK, "Ctrl+A");
    CHECK_EQ_I32(prism_windows_host_send_win32_key_down(ws, 'C', PRISM_MODIFIER_CTRL, 0), PRISM_OK, "Ctrl+C");
    CHECK_EQ_I32(prism_windows_host_send_win32_key_down(ws, VK_END, 0, 0), PRISM_OK, "VK_END");
    CHECK_EQ_I32(prism_windows_host_send_win32_key_down(ws, 'V', PRISM_MODIFIER_CTRL, 0), PRISM_OK, "Ctrl+V");
    CHECK_EQ_I32(prism_windows_host_send_win32_key_down(ws, 'Z', PRISM_MODIFIER_CTRL, 0), PRISM_OK, "Ctrl+Z");
    win_endurance_record_stats(ws, &acc);
    CHECK_EQ_I32(prism_windows_host_query_workspace_snapshot(ws, &snap), PRISM_OK, "snap post undo");
    CHECK_EQ_I32(snap.editor_has_marked, 0, "marked cleared");
    CHECK(u16_equals_units(snap.editor_text_utf16, snap.editor_text_utf16_len, u16_expected, 7),
          "editor_text == Hello中文");

    /* Stage 5: Hover Tooltip + ContextMenu (blurred BoxShadow & visible text) + Modal FocusTrap. */
    int32_t shadows_before_tip = prism_windows_host_get_stats(ws).box_shadow_draw_calls;
    CHECK_EQ_I32(prism_windows_host_send_win32_mouse_move(ws, 276.0, 18.0, 0), PRISM_OK, "hover Modal tooltip");
    CHECK(prism_windows_host_get_stats(ws).box_shadow_draw_calls > shadows_before_tip,
          "Tooltip rasterized blurred BoxShadow");
    CHECK(prism_windows_host_find_drawn_text_id_ascii(ws, "Open confirm dialog (Cmd+Shift+M)") > 0,
          "Tooltip rasterized visible DirectWrite label");
    CHECK_EQ_I32(prism_windows_host_send_win32_mouse_move(ws, 10.0, 10.0, 0), PRISM_OK, "leave Modal tooltip");
    CHECK(prism_windows_host_find_drawn_text_id_ascii(ws, "Open confirm dialog (Cmd+Shift+M)") <= 0,
          "Tooltip label retired on hover leave");
    total_overlay_text_checks += 1;

    int32_t shadows_before_menu = prism_windows_host_get_stats(ws).box_shadow_draw_calls;
    CHECK_EQ_I32(
        prism_windows_host_send_workspace_action(ws, PRISM_WORKSPACE_ACTION_OPEN_CONTEXT_MENU, 420, 160),
        PRISM_OK,
        "open context menu");
    CHECK_EQ_I32(prism_windows_host_query_workspace_snapshot(ws, &snap), PRISM_OK, "snap ctx open");
    CHECK_EQ_I32(snap.context_menu_open, 1, "context_menu_open == 1");
    CHECK(prism_windows_host_get_stats(ws).box_shadow_draw_calls > shadows_before_menu,
          "ContextMenu rasterized blurred BoxShadow");
    CHECK(prism_windows_host_find_drawn_text_id_ascii(ws, "Pin Active Row") > 0,
          "ContextMenu rasterized Pin Active Row");
    CHECK(prism_windows_host_find_drawn_text_id_ascii(ws, "Open Confirm Dialog") > 0,
          "ContextMenu rasterized Open Confirm Dialog");
    CHECK_EQ_I32(prism_windows_host_send_win32_mouse_down(ws, 436.0, 176.0, PRISM_MOUSE_BUTTON_LEFT, 1, 0), PRISM_OK, "ctx down");
    CHECK_EQ_I32(prism_windows_host_send_win32_mouse_up(ws, 436.0, 176.0, PRISM_MOUSE_BUTTON_LEFT, 1, 0), PRISM_OK, "ctx up");
    CHECK_EQ_I32(prism_windows_host_query_workspace_snapshot(ws, &snap), PRISM_OK, "snap ctx close");
    CHECK_EQ_I32(snap.context_menu_open, 0, "context_menu_open == 0");
    CHECK(prism_windows_host_find_drawn_text_id_ascii(ws, "Pin Active Row") <= 0,
          "ContextMenu text retired on close");
    total_overlay_text_checks += 1;

    int32_t shadows_before_modal = prism_windows_host_get_stats(ws).box_shadow_draw_calls;
    CHECK_EQ_I32(prism_windows_host_send_workspace_action(ws, PRISM_WORKSPACE_ACTION_OPEN_MODAL, 0, 0), PRISM_OK, "open modal");
    CHECK(prism_windows_host_get_stats(ws).box_shadow_draw_calls > shadows_before_modal,
          "Modal rasterized blurred BoxShadow");
    CHECK(prism_windows_host_find_drawn_text_id_ascii(ws, "Confirm Dialog") > 0,
          "Modal rasterized Confirm Dialog title");
    total_overlay_text_checks += 1;
    prism_interaction_state_t ist = {};
    CHECK_EQ_I32(prism_windows_host_query_interaction_state(ws, &ist), PRISM_OK, "ist modal");
    CHECK_EQ_I32(ist.trap_depth, 1, "trap_depth == 1");
    CHECK_EQ_I32(prism_windows_host_send_win32_key_down(ws, VK_TAB, 0, 0), PRISM_OK, "VK_TAB in modal");
    CHECK_EQ_I32(prism_windows_host_query_interaction_state(ws, &ist), PRISM_OK, "ist after Tab");
    CHECK_EQ_I32(ist.trap_depth, 1, "still trapped");
    CHECK_EQ_I32(prism_windows_host_send_workspace_action(ws, PRISM_WORKSPACE_ACTION_CLOSE_MODAL, 0, 0), PRISM_OK, "close modal");
    CHECK_EQ_I32(prism_windows_host_query_interaction_state(ws, &ist), PRISM_OK, "ist post modal");
    CHECK_EQ_I32(ist.trap_depth, 0, "trap_depth == 0");

    /* Stage 6: UIAutomation query/Expand + Win32 HMENU/HACCEL + COM IDropTarget Unicode/Emoji DnD. */
    {
      WinComPtr<IRawElementProviderFragmentRoot> uia_root;
      CHECK(SUCCEEDED(prism_windows_host_get_a11y_root_provider(ws, uia_root.put())) && uia_root,
            "acquired UIA root provider");
      WinComPtr<IRawElementProviderFragment> root_frag;
      CHECK(SUCCEEDED(uia_root->QueryInterface(
                __uuidof(IRawElementProviderFragment),
                reinterpret_cast<void **>(root_frag.put()))) &&
                root_frag,
            "UIA root QI Fragment");
      WinComPtr<IRawElementProviderSimple> archive_simple =
          uia_find_recursive(root_frag.get(), UIA_TreeItemControlTypeId, L"tree item", L"Archive", 0);
      CHECK(archive_simple, "UIA found Archive tree item");
      WinComPtr<IUnknown> ec_unk;
      WinComPtr<IExpandCollapseProvider> ec;
      CHECK(SUCCEEDED(archive_simple->GetPatternProvider(UIA_ExpandCollapsePatternId, ec_unk.put())) && ec_unk &&
                SUCCEEDED(ec_unk->QueryInterface(
                    __uuidof(IExpandCollapseProvider), reinterpret_cast<void **>(ec.put()))) &&
                ec,
            "Archive IExpandCollapseProvider");
      CHECK(SUCCEEDED(ec->Expand()), "UIA Archive Expand()");
    }
    CHECK_EQ_I32(prism_windows_host_query_workspace_snapshot(ws, &snap), PRISM_OK, "snap post UIA");
    CHECK_EQ_I32(snap.tree_visible_count, 24, "Archive expanded -> 24");

    CHECK_EQ_I32(prism_windows_host_translate_accelerator(ws, 'S', PRISM_MODIFIER_CTRL), 1, "Ctrl+S via HACCEL");
    CHECK_EQ_I32(prism_windows_host_query_workspace_snapshot(ws, &snap), PRISM_OK, "snap Save");
    CHECK_EQ_I32(snap.app_menu_command_count, 1, "Save executed");
    CHECK_EQ_I32(
        prism_windows_host_send_workspace_action(ws, PRISM_WORKSPACE_ACTION_TOGGLE_MENU_SAVE_ENABLED, -1, 0),
        PRISM_OK,
        "disable Save");
    CHECK_EQ_I32(prism_windows_host_translate_accelerator(ws, 'S', PRISM_MODIFIER_CTRL), 0, "disabled Ctrl+S blocked");
    CHECK_EQ_I32(prism_windows_host_query_workspace_snapshot(ws, &snap), PRISM_OK, "snap blocked Save");
    CHECK_EQ_I32(snap.app_menu_command_count, 1, "disabled Save 0 execution");
    CHECK_EQ_I32(
        prism_windows_host_send_workspace_action(ws, PRISM_WORKSPACE_ACTION_TOGGLE_MENU_SAVE_ENABLED, 1, 0),
        PRISM_OK,
        "re-enable Save");

    {
      WinComPtr<IDropTarget> drop_target;
      CHECK(SUCCEEDED(prism_windows_host_get_drop_target(ws, drop_target.put())) && drop_target,
            "acquired COM IDropTarget");
      WinComPtr<IDataObject> data_files(new TestWinDataObject(nullptr, 0, drag_paths, 2));
      WinComPtr<IDataObject> data_text(new TestWinDataObject(u16_emoji_text, 13, nullptr, 0));

      DWORD eff = DROPEFFECT_COPY | DROPEFFECT_MOVE;
      POINTL pt_files = logical_to_screen_pointl(ws, 110.0, 428.0);
      CHECK(SUCCEEDED(drop_target->DragEnter(data_files.get(), 0, pt_files, &eff)), "COM DragEnter files");
      CHECK_EQ_I32(static_cast<int32_t>(eff), static_cast<int32_t>(DROPEFFECT_COPY), "drop-files COPY");
      eff = DROPEFFECT_COPY;
      CHECK(SUCCEEDED(drop_target->Drop(data_files.get(), 0, pt_files, &eff)), "COM Drop files");
      CHECK_EQ_I32(static_cast<int32_t>(eff), static_cast<int32_t>(DROPEFFECT_COPY), "file drop COPY");

      eff = DROPEFFECT_MOVE;
      POINTL pt_text = logical_to_screen_pointl(ws, 110.0, 522.0);
      CHECK(SUCCEEDED(drop_target->Drop(data_text.get(), 0, pt_text, &eff)), "COM Drop emoji text");
      CHECK_EQ_I32(static_cast<int32_t>(eff), static_cast<int32_t>(DROPEFFECT_MOVE), "text drop MOVE");
    }
    CHECK_EQ_I32(prism_windows_host_query_workspace_snapshot(ws, &snap), PRISM_OK, "snap post drops");
    CHECK_EQ_I32(snap.drop_count, 2, "drop_count == 2");

    /* Stage 7: Frame rejection recovery + companion window tick. */
    prism_windows_host_set_defer_commit(ws, 1);
    CHECK_EQ_I32(prism_windows_host_send_win32_mouse_move(ws, 420.0, 120.0, 0), PRISM_OK, "stage move");
    CHECK_EQ_I32(prism_windows_host_reject_pending_frame(ws), PRISM_OK, "reject pending frame");
    prism_windows_host_set_defer_commit(ws, 0);
    CHECK_EQ_I32(prism_windows_host_send_win32_mouse_move(ws, 400.0, 82.0, 0), PRISM_OK, "recovery move");
    win_endurance_record_stats(ws, &acc);

    prism_host_event_t ev_aux_idle = prism_event_idle_tick();
    CHECK_EQ_I32(prism_windows_host_dispatch_event(aux, &ev_aux_idle), PRISM_OK, "aux idle tick");
    win_endurance_record_stats(aux, &acc);

    /* Stage 8: No-next-frame direct window destroy & per-round strict zero-leak verification. */
    /* Alternate explicit image release (odd rounds) vs automatic teardown drain (even rounds). */
    if ((r % 2) == 1) {
      CHECK_EQ_I32(prism_windows_host_release_image(ws, 1001), PRISM_OK, "explicit release showcase image");
      CHECK_EQ_I32(static_cast<int32_t>(prism_windows_host_image_live_count(ws)), 0,
                   "ws image_live == 0 after explicit release");
    }
    prism_session_diagnostics_t d_ws = {}, d_aux = {};
    prism_windows_host_stats_t s_ws = {}, s_aux = {};
    CHECK_EQ_I32(static_cast<int32_t>(prism_windows_host_destroy(ws, &d_ws, &s_ws)), 0, "ws pool leaked 0");
    CHECK_EQ_I32(static_cast<int32_t>(prism_windows_host_destroy(aux, &d_aux, &s_aux)), 0, "aux pool leaked 0");

    MSG msg;
    while (PeekMessageW(&msg, nullptr, 0, 0, PM_REMOVE)) {
      TranslateMessage(&msg);
      DispatchMessageW(&msg);
    }

    CHECK_EQ_I32(d_ws.is_window_strictly_clean, 1, "ws strictly clean");
    CHECK_EQ_I32(d_aux.is_window_strictly_clean, 1, "aux strictly clean");
    CHECK_EQ_I32(s_ws.dw_live_count, 0, "ws dw_live == 0");
    CHECK_EQ_I32(s_aux.dw_live_count, 0, "aux dw_live == 0");
    CHECK_EQ_I32(s_ws.dw_alloc_count, s_ws.dw_release_count, "ws dw_alloc == dw_release");
    CHECK_EQ_I32(s_aux.dw_alloc_count, s_aux.dw_release_count, "aux dw_alloc == dw_release");
    CHECK_EQ_I32(s_ws.dw_nonzero_final_release_count, 0, "ws final IUnknown::Release == 0");
    CHECK_EQ_I32(s_aux.dw_nonzero_final_release_count, 0, "aux final IUnknown::Release == 0");
    CHECK_EQ_I32(s_ws.image_live_count, 0, "ws image_live == 0");
    CHECK(s_ws.image_bitmap_alloc_count >= 1 &&
              s_ws.image_bitmap_alloc_count == s_ws.image_bitmap_release_count,
          "ws ID2D1Bitmap alloc == release");
    CHECK_EQ_I32(s_ws.decode_errors + s_aux.decode_errors, 0, "0 decode errors");
    CHECK_EQ_I32(s_ws.raster_errors + s_aux.raster_errors, 0, "0 raster errors");
    CHECK_EQ_I32(s_ws.pool_violation_count + s_aux.pool_violation_count, 0, "0 pool violations");

    CHECK_EQ_I32(prism_bridge_window_active_count(), 0, "0 active windows after round");
    CHECK_EQ_I32(prism_bridge_runtime_is_clean(), 1, "runtime clean after round");
    CHECK_EQ_I32(prism_windows_text_global_live_count(), 0, "global dw_live == 0 after round");
    CHECK_EQ_I32(prism_windows_a11y_live_provider_count(), 0, "global uia_live == 0 after round");
    CHECK_EQ_I32(prism_windows_menu_live_hmenu_count(), 0, "global hmenu_live == 0 after round");
    CHECK_EQ_I32(prism_windows_menu_live_haccel_count(), 0, "global haccel_live == 0 after round");
    CHECK_EQ_I32(prism_windows_dnd_live_drop_target_count(), 0, "global drop_target_live == 0 after round");
    CHECK_EQ_I32(prism_windows_host_global_image_live_count(), 0, "global image_live == 0 after round");
    CHECK_EQ_I32(prism_windows_host_global_d2d_bitmap_live_count(), 0, "global d2d_bitmap_live == 0 after round");
    CHECK_EQ_I32(prism_windows_host_global_solid_brush_live_count(), 0, "global solid_brush_live == 0 after round");
    CHECK_EQ_I32(prism_windows_host_global_swapchain_live_count(), 0, "global swapchain_live == 0 after round");
    int32_t ws_brush_cap = (s_ws.active_backend == PRISM_WINDOWS_BACKEND_WIC) ? 16 : 2;
    int32_t aux_brush_cap = (s_aux.active_backend == PRISM_WINDOWS_BACKEND_WIC) ? 16 : 2;
    CHECK(s_ws.solid_brush_create_count >= 1 && s_ws.solid_brush_create_count <= ws_brush_cap,
          "ws cached solid brush count stays O(1) <= 2 across entire endurance round");
    CHECK(s_aux.solid_brush_create_count >= 1 && s_aux.solid_brush_create_count <= aux_brush_cap,
          "aux cached solid brush count stays O(1) <= 2 across entire endurance round");
    CHECK_EQ_I32(s_ws.solid_brush_create_count, s_ws.solid_brush_release_count,
                 "ws solid_brush create == release");
    CHECK_EQ_I32(s_aux.solid_brush_create_count, s_aux.solid_brush_release_count,
                 "aux solid_brush create == release");
    total_brush_create += static_cast<int64_t>(s_ws.solid_brush_create_count) +
                          static_cast<int64_t>(s_aux.solid_brush_create_count);
    total_brush_release += static_cast<int64_t>(s_ws.solid_brush_release_count) +
                           static_cast<int64_t>(s_aux.solid_brush_release_count);
    if (s_ws.solid_brush_create_count > max_brush_per_host) {
      max_brush_per_host = s_ws.solid_brush_create_count;
    }
    if (s_aux.solid_brush_create_count > max_brush_per_host) {
      max_brush_per_host = s_aux.solid_brush_create_count;
    }
    CHECK_EQ_I32(static_cast<int32_t>(InterlockedCompareExchange(&g_test_data_obj_live, 0, 0)),
                 0, "0 leaked TestWinDataObject after round");

    total_dw_alloc += static_cast<int64_t>(s_ws.dw_alloc_count) + static_cast<int64_t>(s_aux.dw_alloc_count);
    total_dw_release += static_cast<int64_t>(s_ws.dw_release_count) + static_cast<int64_t>(s_aux.dw_release_count);
    total_dw_nonzero_final += static_cast<int64_t>(s_ws.dw_nonzero_final_release_count) +
                              static_cast<int64_t>(s_aux.dw_nonzero_final_release_count);
    total_grad_draws += static_cast<int64_t>(s_ws.gradient_draw_calls);
    total_path_draws += static_cast<int64_t>(s_ws.path_draw_calls);
    total_clip_paths += static_cast<int64_t>(s_ws.clip_path_calls);
    total_shadow_draws += static_cast<int64_t>(s_ws.box_shadow_draw_calls);
    total_image_draws += static_cast<int64_t>(s_ws.image_draw_calls);
    total_d2d_bmp_alloc += static_cast<int64_t>(s_ws.image_bitmap_alloc_count);
    total_d2d_bmp_release += static_cast<int64_t>(s_ws.image_bitmap_release_count);

    int32_t done = r + 1;
    uint64_t cur_priv = 0ULL, cur_ws = 0ULL;
    if (done == 25 || done == 50 || done == 100 || done == 150 || done == 200) {
      CHECK(win_sample_process_memory_bytes(&cur_priv, &cur_ws) == 1 && cur_priv > 0ULL,
            "GetProcessMemoryInfo checkpoint > 0");
      if (done == 25) { priv_r25 = cur_priv; ws_r25 = cur_ws; }
      else if (done == 50) priv_r50 = cur_priv;
      else if (done == 100) priv_r100 = cur_priv;
      else if (done == 150) priv_r150 = cur_priv;
      else if (done == 200) { priv_r200 = cur_priv; ws_r200 = cur_ws; }
    }
  }

  CHECK(priv_r25 > 0ULL && priv_r50 > 0ULL && priv_r100 > 0ULL && priv_r150 > 0ULL && priv_r200 > 0ULL,
        "all Windows PrivateUsage checkpoints non-zero");
  /* D-05 / OOS-01: Keep total drift < 48 MB from r25 and tighten steady-state plateau
   * detection on r50..r200 (< 24 MB, < 64 KB/r, monotonic tail < 32 KB/r aligned with C11). */
  double drift_mb = (static_cast<double>(priv_r200) - static_cast<double>(priv_r25)) / (1024.0 * 1024.0);
  double steady_drift_mb = (static_cast<double>(priv_r200) - static_cast<double>(priv_r50)) / (1024.0 * 1024.0);
  double steady_slope_kb_r = (static_cast<double>(priv_r200) - static_cast<double>(priv_r50)) / 1024.0 / 150.0;
  double tail_slope_kb_r = (static_cast<double>(priv_r200) - static_cast<double>(priv_r100)) / 1024.0 / 100.0;
  int monotonic_tail =
      (priv_r100 > priv_r50 && priv_r150 > priv_r100 && priv_r200 > priv_r150) ? 1 : 0;
  if (!(drift_mb < 48.0) || !(steady_drift_mb < 24.0) || !(steady_slope_kb_r < 64.0) ||
      (monotonic_tail && tail_slope_kb_r >= 32.0)) {
    std::fprintf(
        stderr,
        "  [mem-fail] windows_endurance private_mb=[r0:%.2f,r25:%.2f,r50:%.2f,r100:%.2f,r150:%.2f,r200:%.2f] ws_mb=[r25:%.2f,r200:%.2f] drift_mb=%.2f steady_drift_mb=%.2f steady_slope_kb_r=%.2f tail_slope_kb_r=%.2f mono=%d\n",
        static_cast<double>(priv_r0) / (1024.0 * 1024.0),
        static_cast<double>(priv_r25) / (1024.0 * 1024.0),
        static_cast<double>(priv_r50) / (1024.0 * 1024.0),
        static_cast<double>(priv_r100) / (1024.0 * 1024.0),
        static_cast<double>(priv_r150) / (1024.0 * 1024.0),
        static_cast<double>(priv_r200) / (1024.0 * 1024.0),
        static_cast<double>(ws_r25) / (1024.0 * 1024.0),
        static_cast<double>(ws_r200) / (1024.0 * 1024.0),
        drift_mb,
        steady_drift_mb,
        steady_slope_kb_r,
        tail_slope_kb_r,
        monotonic_tail);
  }

  CHECK(acc.layout_visited > 0 && acc.layout_cache_hits > 0, "layout cache hits > 0");
  CHECK(acc.scene_recomputed > 0 && acc.max_scene_recomputed < 1200, "scene recomputed bounded");
  CHECK_EQ_I32(blink_4k_samples, 6, "6 periodic 4K blink samples (phase-aligned with r25..r200)");
  CHECK(max_4k_blink_damage_area > 0.0 && max_4k_blink_damage_area < 1000.0,
        "4K blink max damage_area < 1000 px^2");
  CHECK_EQ_I32(blink_4k_measure_calls, 0, "4K blink 0 text_measure_calls");
  CHECK(acc.commit_bytes > 0, "commit bytes recorded");
  CHECK(total_dw_alloc > 0 && total_dw_alloc == total_dw_release, "DirectWrite alloc == release");
  CHECK_EQ_I32(static_cast<int32_t>(total_dw_nonzero_final), 0, "DirectWrite final Release == 0");
  CHECK(total_brush_create > 0 && total_brush_create == total_brush_release,
        "endurance solid_brush create == release");
  CHECK(max_brush_per_host >= 1 && max_brush_per_host <= 2,
        "endurance per-host solid_brush_create_count stays O(1) <= 2");
  CHECK(total_grad_draws >= static_cast<int64_t>(rounds * 2), "Windows gradients rasterized every round");
  CHECK(total_path_draws >= static_cast<int64_t>(rounds * 2), "Windows Bezier paths rasterized every round");
  CHECK(total_clip_paths >= static_cast<int64_t>(rounds), "Windows PushClipPath executed every round");
  CHECK(total_shadow_draws >= static_cast<int64_t>(rounds * 3), "Windows blurred BoxShadows rasterized across overlays");
  CHECK(total_image_draws >= static_cast<int64_t>(rounds), "Windows DrawImage rasterized every round");
  CHECK(total_d2d_bmp_alloc >= static_cast<int64_t>(rounds) && total_d2d_bmp_alloc == total_d2d_bmp_release,
        "Windows ID2D1Bitmap alloc == release");
  CHECK_EQ_I32(total_overlay_text_checks, rounds * 3, "Windows overlay text checks == 3*rounds");
  CHECK_EQ_I32(prism_windows_host_global_image_live_count(), 0, "final global image_live == 0");
  CHECK_EQ_I32(prism_windows_host_global_d2d_bitmap_live_count(), 0, "final global d2d_bitmap_live == 0");
  CHECK_EQ_I32(prism_windows_host_global_swapchain_live_count(), 0, "final global swapchain_live == 0");
  CHECK(drift_mb < 48.0, "Windows total PrivateUsage drift (r25..r200) < 48 MB");
  CHECK(steady_drift_mb < 24.0, "Windows steady-state PrivateUsage drift (r50..r200) < 24 MB");
  CHECK(steady_slope_kb_r < 64.0, "Windows steady-state PrivateUsage slope (r50..r200) < 64 KB/round");
  CHECK(!(monotonic_tail && tail_slope_kb_r >= 32.0),
        "Windows steady-state PrivateUsage must not grow monotonically with tail slope >= 32 KB/round");

  int64_t hit_pct = (acc.layout_visited > 0)
                        ? (acc.layout_cache_hits * 100 / acc.layout_visited)
                        : 0;
  std::printf(
      "ENDURANCE_200_WINDOWS_PASS rounds=%d layout_hits=%lld/%lld (%lld%%) scene_recomp=%lld max_scene=%d blink4k_max_area=%.1f commit_bytes=%lld dw_shaped=%lld/%lld dw_nonzero_final_release=%lld solid_brushes=%lld/%lld max_brush_per_host=%d grad_draws=%lld path_draws=%lld clip_paths=%lld shadow_draws=%lld image_draws=%lld d2d_bitmaps=%lld/%lld overlay_text_checks=%d private_mb=[r0:%.2f,r25:%.2f,r50:%.2f,r100:%.2f,r150:%.2f,r200:%.2f] ws_mb=[r25:%.2f,r200:%.2f] drift_mb=%.2f steady_drift_mb=%.2f steady_slope_kb_r=%.2f tail_slope_kb_r=%.2f dw_live=0 image_live=0 d2d_bitmap_live=0 uia_live=0 hmenu_live=0 haccel_live=0 drop_target_live=0 solid_brush_live=0 swapchain_live=0 runtime_clean=1\n",
      rounds,
      static_cast<long long>(acc.layout_cache_hits),
      static_cast<long long>(acc.layout_visited),
      static_cast<long long>(hit_pct),
      static_cast<long long>(acc.scene_recomputed),
      acc.max_scene_recomputed,
      max_4k_blink_damage_area,
      static_cast<long long>(acc.commit_bytes),
      static_cast<long long>(total_dw_alloc),
      static_cast<long long>(total_dw_release),
      static_cast<long long>(total_dw_nonzero_final),
      static_cast<long long>(total_brush_create),
      static_cast<long long>(total_brush_release),
      max_brush_per_host,
      static_cast<long long>(total_grad_draws),
      static_cast<long long>(total_path_draws),
      static_cast<long long>(total_clip_paths),
      static_cast<long long>(total_shadow_draws),
      static_cast<long long>(total_image_draws),
      static_cast<long long>(total_d2d_bmp_alloc),
      static_cast<long long>(total_d2d_bmp_release),
      total_overlay_text_checks,
      static_cast<double>(priv_r0) / (1024.0 * 1024.0),
      static_cast<double>(priv_r25) / (1024.0 * 1024.0),
      static_cast<double>(priv_r50) / (1024.0 * 1024.0),
      static_cast<double>(priv_r100) / (1024.0 * 1024.0),
      static_cast<double>(priv_r150) / (1024.0 * 1024.0),
      static_cast<double>(priv_r200) / (1024.0 * 1024.0),
      static_cast<double>(ws_r25) / (1024.0 * 1024.0),
      static_cast<double>(ws_r200) / (1024.0 * 1024.0),
      drift_mb,
      steady_drift_mb,
      steady_slope_kb_r,
      tail_slope_kb_r);
}

/* ---- Lossless @locus M-03 Windows Full 17-op Rasterizer, Image Pool, Brush Cache, Locale & First-Frame Platform ---- */

struct win_wire_buf_t {
  uint8_t data[16384];
  size_t len;
};

static void ww_u32(win_wire_buf_t *b, uint32_t v) {
  write_u32_le(b->data + b->len, v);
  b->len += 4;
}

static void ww_i32(win_wire_buf_t *b, int32_t v) {
  write_i32_le(b->data + b->len, v);
  b->len += 4;
}

static void ww_f64(win_wire_buf_t *b, double v) {
  write_f64_le(b->data + b->len, v);
  b->len += 8;
}

static void ww_patch_i32(win_wire_buf_t *b, size_t off, int32_t v) {
  write_i32_le(b->data + off, v);
}

static void ww_rect(win_wire_buf_t *b, double x, double y, double w, double h) {
  ww_f64(b, x); ww_f64(b, y); ww_f64(b, w); ww_f64(b, h);
}

static void ww_radii(
    win_wire_buf_t *b,
    double tlx, double tly, double trx, double try_,
    double brx, double bry, double blx, double bly) {
  ww_f64(b, tlx); ww_f64(b, tly);
  ww_f64(b, trx); ww_f64(b, try_);
  ww_f64(b, brx); ww_f64(b, bry);
  ww_f64(b, blx); ww_f64(b, bly);
}

static void ww_rrect(win_wire_buf_t *b, double x, double y, double w, double h, double r) {
  ww_rect(b, x, y, w, h);
  ww_radii(b, r, r, r, r, r, r, r, r);
}

static void ww_color(win_wire_buf_t *b, double r, double g, double bl, double a) {
  ww_f64(b, r); ww_f64(b, g); ww_f64(b, bl); ww_f64(b, a);
}

static void ww_paint_solid(win_wire_buf_t *b, double r, double g, double bl, double a) {
  ww_i32(b, PRISM_PAINT_SOLID);
  ww_i32(b, 0);
  ww_color(b, r, g, bl, a);
}

static void ww_stroke_hdr(
    win_wire_buf_t *b,
    double width,
    double miter,
    int32_t cap,
    int32_t join,
    int32_t align) {
  ww_f64(b, width);
  ww_f64(b, miter);
  ww_i32(b, cap);
  ww_i32(b, join);
  ww_i32(b, align);
  ww_i32(b, 0);
}

static void ww_path_move(win_wire_buf_t *b, double x, double y) {
  ww_i32(b, PRISM_PATH_CMD_MOVE_TO);
  ww_i32(b, 0);
  ww_f64(b, x); ww_f64(b, y);
}

static void ww_path_line(win_wire_buf_t *b, double x, double y) {
  ww_i32(b, PRISM_PATH_CMD_LINE_TO);
  ww_i32(b, 0);
  ww_f64(b, x); ww_f64(b, y);
}

static void ww_path_quad(win_wire_buf_t *b, double cx, double cy, double x, double y) {
  ww_i32(b, PRISM_PATH_CMD_QUAD_TO);
  ww_i32(b, 0);
  ww_f64(b, cx); ww_f64(b, cy);
  ww_f64(b, x); ww_f64(b, y);
}

static void ww_path_cubic(
    win_wire_buf_t *b,
    double c1x, double c1y,
    double c2x, double c2y,
    double x, double y) {
  ww_i32(b, PRISM_PATH_CMD_CUBIC_TO);
  ww_i32(b, 0);
  ww_f64(b, c1x); ww_f64(b, c1y);
  ww_f64(b, c2x); ww_f64(b, c2y);
  ww_f64(b, x); ww_f64(b, y);
}

static void ww_path_close(win_wire_buf_t *b) {
  ww_i32(b, PRISM_PATH_CMD_CLOSE);
  ww_i32(b, 0);
}

static void ww_begin_df_rect(
    win_wire_buf_t *df,
    double dmg_x,
    double dmg_y,
    double dmg_w,
    double dmg_h) {
  std::memset(df, 0, sizeof(*df));
  ww_u32(df, PRISM_LOCUS_WIRE_MAGIC);
  ww_i32(df, PRISM_LOCUS_WIRE_VERSION);
  ww_i32(df, 1); /* damage_count = 1 */
  ww_i32(df, 0); /* command_count placeholder */
  ww_i32(df, 0); /* byte_len placeholder */
  ww_i32(df, 0); /* flags */
  ww_rect(df, dmg_x, dmg_y, dmg_w, dmg_h);
}

static void ww_begin_df(win_wire_buf_t *df, double dmg_w, double dmg_h) {
  ww_begin_df_rect(df, 0.0, 0.0, dmg_w, dmg_h);
}

static void ww_push_transform(
    win_wire_buf_t *df,
    double a, double b, double c, double d, double e, double f) {
  ww_i32(df, PRISM_LOCUS_OP_PUSH_TRANSFORM);
  ww_i32(df, 56);
  ww_f64(df, a); ww_f64(df, b);
  ww_f64(df, c); ww_f64(df, d);
  ww_f64(df, e); ww_f64(df, f);
}

static void ww_pop_transform(win_wire_buf_t *df) {
  ww_i32(df, PRISM_LOCUS_OP_POP_TRANSFORM);
  ww_i32(df, 8);
}

static int32_t ww_rasterize_df(
    prism_windows_host_t *host,
    win_wire_buf_t *df,
    int32_t op_count) {
  ww_patch_i32(df, 12, op_count);
  ww_patch_i32(df, 16, static_cast<int32_t>(df->len));

  win_wire_buf_t commit;
  std::memset(&commit, 0, sizeof(commit));
  ww_u32(&commit, PRISM_FRAME_COMMIT_MAGIC);
  ww_i32(&commit, PRISM_PROTOCOL_VERSION);
  ww_i32(&commit, 1);
  ww_i32(&commit, PRISM_FRAME_FLAG_HAS_DAMAGE | (op_count > 0 ? PRISM_FRAME_FLAG_HAS_OPS : 0));
  ww_i32(&commit, PRISM_CURSOR_ARROW);
  ww_i32(&commit, 0); /* acq */
  ww_i32(&commit, 0); /* ret */
  ww_i32(&commit, static_cast<int32_t>(df->len));
  ww_i32(&commit, static_cast<int32_t>(PRISM_FRAME_COMMIT_HEADER_BYTES + df->len));
  ww_i32(&commit, 0);
  if (commit.len + df->len > sizeof(commit.data)) {
    return PRISM_ERR_BUFFER_TOO_SMALL;
  }
  std::memcpy(commit.data + commit.len, df->data, df->len);
  commit.len += df->len;

  prism_frame_commit_view_t view = {};
  int32_t err_off = 0;
  int32_t rc = prism_decode_frame_commit(commit.data, commit.len, &view, &err_off);
  if (rc != PRISM_OK) {
    return rc;
  }
  return prism_windows_host_rasterize_commit_for_test(host, &view);
}

/* ---- Test 33: Symmetric Custom App Root Entry on Windows (R-05) ---- */

static void test_custom_app_root_entry_windows(void) {
  g_tests_run += 1;
  prism_windows_host_config_t cfg = prism_windows_host_default_config(PRISM_APP_KIND_CUSTOM);
  cfg.logical_width = 1000.0;
  cfg.logical_height = 600.0;
  cfg.scale_factor = 1.0;
  cfg.requested_backend = PRISM_WINDOWS_BACKEND_AUTO;

  prism_windows_host_t *host = prism_windows_host_create(&cfg);
  CHECK(host != nullptr, "Windows host created with PRISM_APP_KIND_CUSTOM (prism_window_create_app_with_platform)");
  CHECK_EQ_I32(prism_windows_host_render_frame(host), PRISM_OK, "custom root frame 0 rendered");

  prism_workspace_snapshot_t snap = {};
  CHECK_EQ_I32(
      prism_windows_host_query_workspace_snapshot(host, &snap),
      PRISM_OK,
      "custom root snapshot readable on Windows host");
  CHECK_EQ_I32(snap.valid, 1, "default custom_app_root mounts workspace on Windows");
  CHECK_EQ_I32(snap.table_item_count, 100000, "custom root 100k table items on Windows");

  /* Verify Windows Ctrl+S menu shortcut semantics work immediately on frame 0 */
  CHECK_EQ_I32(prism_windows_host_translate_accelerator(host, 'S', PRISM_MODIFIER_CTRL), 1,
               "custom root Ctrl+S HACCEL works on Windows");
  CHECK_EQ_I32(prism_windows_host_query_workspace_snapshot(host, &snap), PRISM_OK, "snap after Ctrl+S");
  CHECK_EQ_I32(snap.app_menu_command_count, 1, "custom root Ctrl+S incremented menu command count");

  /* Verify non-empty offscreen backing pixels & interaction */
  int32_t pw = 0, ph = 0;
  prism_windows_host_get_physical_size(host, &pw, &ph);
  CHECK_EQ_I32(pw, 1000, "custom root pw == 1000");
  CHECK_EQ_I32(ph, 600, "custom root ph == 600");
  size_t px_bytes = static_cast<size_t>(pw) * static_cast<size_t>(ph) * 4U;
  std::vector<uint8_t> px(px_bytes);
  CHECK_EQ_I32(prism_windows_host_read_pixels(host, px.data(), px.size()), PRISM_OK, "read custom root pixels");
  int32_t non_black = 0;
  for (size_t i = 0; i < px_bytes; i += 4U) {
    if (px[i] != 0 || px[i + 1] != 0 || px[i + 2] != 0) {
      non_black += 1;
    }
  }
  CHECK(non_black > 10000, "custom root rendered visible backing pixels");

  CHECK_EQ_I32(
      prism_windows_host_send_workspace_action(host, PRISM_WORKSPACE_ACTION_SCROLL_TABLE_TO_ROW, 20, 0),
      PRISM_OK,
      "custom root interactive scroll on Windows");

  prism_session_diagnostics_t final_diag = {};
  prism_windows_host_stats_t final_stats = {};
  size_t leaked = prism_windows_host_destroy(host, &final_diag, &final_stats);
  CHECK_EQ_I32(static_cast<int32_t>(leaked), 0, "custom root Windows pool leaked 0");
  CHECK_EQ_I32(final_diag.is_strictly_clean, 1, "custom root Windows strictly clean");
  CHECK_EQ_I32(final_stats.dw_live_count, 0, "custom root Windows dw_live == 0");
  CHECK_EQ_I32(final_stats.dw_nonzero_final_release_count, 0, "custom root Windows dw_nonzero_final_release == 0");
  CHECK_EQ_I32(prism_windows_menu_live_hmenu_count(), 0, "custom root Windows hmenu_live == 0");
  CHECK_EQ_I32(prism_windows_a11y_live_provider_count(), 0, "custom root Windows uia_live == 0");
  CHECK_EQ_I32(prism_windows_dnd_live_drop_target_count(), 0, "custom root Windows drop_target_live == 0");
  std::printf(
      "  [ok] custom_app_root_entry_windows (non_black_px=%d, dw_live=%d, hmenu_live=%d, uia_live=%d)\n",
      non_black,
      final_stats.dw_live_count,
      prism_windows_menu_live_hmenu_count(),
      prism_windows_a11y_live_provider_count());
}

/* ---- Test 34: First-Frame Run-Once PlatformKind == Windows Probe (R-05 / D-03) ---- */

static void test_m03_first_frame_platform_windows_probe(void) {
  g_tests_run += 1;
  prism_windows_host_config_t cfg = prism_windows_host_default_config(PRISM_APP_KIND_COUNTER);
  cfg.use_platform_probe = 1;
  cfg.logical_width = 400.0;
  cfg.logical_height = 200.0;
  cfg.scale_factor = 1.0;

  prism_windows_host_t *host = prism_windows_host_create(&cfg);
  CHECK(host != nullptr, "Windows platform probe host created");
  CHECK_EQ_I32(prism_windows_host_render_frame(host), PRISM_OK, "platform probe frame 0 rendered");

  int32_t win_id = prism_windows_host_find_drawn_text_id_ascii(host, "MOUNT_PLATFORM=Windows");
  int32_t mac_id = prism_windows_host_find_drawn_text_id_ascii(host, "MOUNT_PLATFORM=MacOS");
  CHECK(win_id >= PRISM_SHAPED_TEXT_ID_MIN, "Run-Once first-frame mount read PlatformKind::Windows");
  CHECK_EQ_I32(mac_id, 0, "Run-Once first-frame mount did NOT misread PlatformKind::MacOS");

  prism_session_diagnostics_t diag = {};
  prism_windows_host_stats_t st = {};
  CHECK_EQ_I32(static_cast<int32_t>(prism_windows_host_destroy(host, &diag, &st)), 0, "platform probe clean");
  CHECK_EQ_I32(diag.is_strictly_clean, 1, "platform probe strictly clean");
  CHECK_EQ_I32(st.dw_live_count, 0, "platform probe dw_live == 0");
  std::printf("  [ok] m03_first_frame_platform_windows_probe (win_text_id=%d, mac_text_id=%d)\n",
              win_id, mac_id);
}

/* ---- Test 35-36: Linear & Radial Gradients (Rect/RoundedRect/Path Fill & Stroke, 1-stop & 20-stop) ---- */

static void test_m03_gradients_linear_and_radial_fill_and_stroke(
    prism_windows_backend_t backend,
    const char *label) {
  g_tests_run += 1;

  prism_windows_host_config_t cfg = prism_windows_host_default_config(PRISM_APP_KIND_COUNTER);
  cfg.logical_width = 420.0;
  cfg.logical_height = 280.0;
  cfg.scale_factor = 1.0;
  cfg.requested_backend = backend;

  prism_windows_host_t *host = prism_windows_host_create(&cfg);
  CHECK(host != nullptr, "gradient host created");

  win_wire_buf_t df;
  ww_begin_df(&df, 420.0, 280.0);
  int32_t ops = 0;

  /* Op 1: LinearGradient RectFill (20..180, 20..80): Red (0.0) -> Green (0.5) -> Blue (1.0) */
  {
    size_t s = df.len;
    ww_i32(&df, PRISM_LOCUS_OP_DRAW_RECT_FILL);
    ww_i32(&df, 0);
    ww_rect(&df, 20.0, 20.0, 160.0, 60.0);
    ww_i32(&df, PRISM_PAINT_LINEAR_GRADIENT);
    ww_i32(&df, 3);
    ww_f64(&df, 20.0); ww_f64(&df, 50.0);
    ww_f64(&df, 180.0); ww_f64(&df, 50.0);
    ww_f64(&df, 0.0); ww_color(&df, 1.0, 0.0, 0.0, 1.0);
    ww_f64(&df, 0.5); ww_color(&df, 0.0, 1.0, 0.0, 1.0);
    ww_f64(&df, 1.0); ww_color(&df, 0.0, 0.0, 1.0, 1.0);
    ww_patch_i32(&df, s + 4, static_cast<int32_t>(df.len - s));
    ops += 1;
  }

  /* Op 2: RadialGradient RoundedRectFill (220..360, 20..120, r=20): center Red -> outer Blue */
  {
    size_t s = df.len;
    ww_i32(&df, PRISM_LOCUS_OP_DRAW_ROUNDED_RECT_FILL);
    ww_i32(&df, 0);
    ww_rrect(&df, 220.0, 20.0, 140.0, 100.0, 20.0);
    ww_i32(&df, PRISM_PAINT_RADIAL_GRADIENT);
    ww_i32(&df, 2);
    ww_f64(&df, 290.0); ww_f64(&df, 70.0);
    ww_f64(&df, 60.0);
    ww_f64(&df, 0.0); ww_color(&df, 1.0, 0.0, 0.0, 1.0);
    ww_f64(&df, 1.0); ww_color(&df, 0.0, 0.0, 1.0, 1.0);
    ww_patch_i32(&df, s + 4, static_cast<int32_t>(df.len - s));
    ops += 1;
  }

  /* Op 3: LinearGradient RectStroke (20..180, 110..170, sw=10): Red -> Blue */
  {
    size_t s = df.len;
    ww_i32(&df, PRISM_LOCUS_OP_DRAW_RECT_STROKE);
    ww_i32(&df, 0);
    ww_rect(&df, 20.0, 110.0, 160.0, 60.0);
    ww_stroke_hdr(&df, 10.0, 4.0, PRISM_STROKE_CAP_BUTT, PRISM_STROKE_JOIN_MITER, PRISM_STROKE_ALIGN_CENTER);
    ww_i32(&df, PRISM_PAINT_LINEAR_GRADIENT);
    ww_i32(&df, 2);
    ww_f64(&df, 20.0); ww_f64(&df, 110.0);
    ww_f64(&df, 180.0); ww_f64(&df, 110.0);
    ww_f64(&df, 0.0); ww_color(&df, 1.0, 0.0, 0.0, 1.0);
    ww_f64(&df, 1.0); ww_color(&df, 0.0, 0.0, 1.0, 1.0);
    ww_patch_i32(&df, s + 4, static_cast<int32_t>(df.len - s));
    ops += 1;
  }

  /* Op 4: RadialGradient PathFill (triangle 220..360, 140..220) */
  {
    size_t s = df.len;
    ww_i32(&df, PRISM_LOCUS_OP_DRAW_PATH_FILL);
    ww_i32(&df, 0);
    ww_i32(&df, PRISM_FILL_RULE_NON_ZERO);
    ww_i32(&df, 4);
    ww_path_move(&df, 290.0, 140.0);
    ww_path_line(&df, 360.0, 220.0);
    ww_path_line(&df, 220.0, 220.0);
    ww_path_close(&df);
    ww_i32(&df, PRISM_PAINT_RADIAL_GRADIENT);
    ww_i32(&df, 2);
    ww_f64(&df, 290.0); ww_f64(&df, 195.0);
    ww_f64(&df, 50.0);
    ww_f64(&df, 0.0); ww_color(&df, 0.0, 1.0, 0.0, 1.0);
    ww_f64(&df, 1.0); ww_color(&df, 1.0, 0.0, 1.0, 1.0);
    ww_patch_i32(&df, s + 4, static_cast<int32_t>(df.len - s));
    ops += 1;
  }

  /* Op 5: LinearGradient PathStroke (horizontal line 20..180 at y=205, sw=12): Green -> Red */
  {
    size_t s = df.len;
    ww_i32(&df, PRISM_LOCUS_OP_DRAW_PATH_STROKE);
    ww_i32(&df, 0);
    ww_i32(&df, PRISM_FILL_RULE_NON_ZERO);
    ww_i32(&df, 2);
    ww_path_move(&df, 20.0, 205.0);
    ww_path_line(&df, 180.0, 205.0);
    ww_stroke_hdr(&df, 12.0, 4.0, PRISM_STROKE_CAP_BUTT, PRISM_STROKE_JOIN_MITER, PRISM_STROKE_ALIGN_CENTER);
    ww_i32(&df, PRISM_PAINT_LINEAR_GRADIENT);
    ww_i32(&df, 2);
    ww_f64(&df, 20.0); ww_f64(&df, 205.0);
    ww_f64(&df, 180.0); ww_f64(&df, 205.0);
    ww_f64(&df, 0.0); ww_color(&df, 0.0, 1.0, 0.0, 1.0);
    ww_f64(&df, 1.0); ww_color(&df, 1.0, 0.0, 0.0, 1.0);
    ww_patch_i32(&df, s + 4, static_cast<int32_t>(df.len - s));
    ops += 1;
  }

  /* Op 6: LinearGradient RoundedRectStroke (20..180, 222..236, sw=6): Blue -> Yellow */
  {
    size_t s = df.len;
    ww_i32(&df, PRISM_LOCUS_OP_DRAW_ROUNDED_RECT_STROKE);
    ww_i32(&df, 0);
    ww_rrect(&df, 20.0, 222.0, 160.0, 14.0, 4.0);
    ww_stroke_hdr(&df, 6.0, 4.0, PRISM_STROKE_CAP_BUTT, PRISM_STROKE_JOIN_MITER, PRISM_STROKE_ALIGN_CENTER);
    ww_i32(&df, PRISM_PAINT_LINEAR_GRADIENT);
    ww_i32(&df, 2);
    ww_f64(&df, 20.0); ww_f64(&df, 222.0);
    ww_f64(&df, 180.0); ww_f64(&df, 222.0);
    ww_f64(&df, 0.0); ww_color(&df, 0.0, 0.0, 1.0, 1.0);
    ww_f64(&df, 1.0); ww_color(&df, 1.0, 1.0, 0.0, 1.0);
    ww_patch_i32(&df, s + 4, static_cast<int32_t>(df.len - s));
    ops += 1;
  }

  /* Op 7: 1-stop LinearGradient edge case (220..280, 240..270): solid Cyan */
  {
    size_t s = df.len;
    ww_i32(&df, PRISM_LOCUS_OP_DRAW_RECT_FILL);
    ww_i32(&df, 0);
    ww_rect(&df, 220.0, 240.0, 60.0, 30.0);
    ww_i32(&df, PRISM_PAINT_LINEAR_GRADIENT);
    ww_i32(&df, 1);
    ww_f64(&df, 220.0); ww_f64(&df, 255.0);
    ww_f64(&df, 280.0); ww_f64(&df, 255.0);
    ww_f64(&df, 0.5); ww_color(&df, 0.0, 1.0, 1.0, 1.0);
    ww_patch_i32(&df, s + 4, static_cast<int32_t>(df.len - s));
    ops += 1;
  }

  /* Op 8: 20-stop LinearGradient (>16 stops) at (300..400, 240..270): Black -> White */
  {
    size_t s = df.len;
    ww_i32(&df, PRISM_LOCUS_OP_DRAW_RECT_FILL);
    ww_i32(&df, 0);
    ww_rect(&df, 300.0, 240.0, 100.0, 30.0);
    ww_i32(&df, PRISM_PAINT_LINEAR_GRADIENT);
    ww_i32(&df, 20);
    ww_f64(&df, 300.0); ww_f64(&df, 255.0);
    ww_f64(&df, 400.0); ww_f64(&df, 255.0);
    for (int i = 0; i < 20; i++) {
      double t = static_cast<double>(i) / 19.0;
      ww_f64(&df, t);
      ww_color(&df, t, t, t, 1.0);
    }
    ww_patch_i32(&df, s + 4, static_cast<int32_t>(df.len - s));
    ops += 1;
  }

  CHECK_EQ_I32(ww_rasterize_df(host, &df, ops), PRISM_OK, "gradient rasterize ok");

  int32_t pw = 0, ph = 0;
  prism_windows_host_get_physical_size(host, &pw, &ph);
  std::vector<uint8_t> fb(static_cast<size_t>(pw) * static_cast<size_t>(ph) * 4U);
  CHECK_EQ_I32(prism_windows_host_read_pixels(host, fb.data(), fb.size()), PRISM_OK, "read gradient fb");

  uint8_t p_l[4], p_q1[4], p_m[4], p_q3[4], p_r[4];
  sample_pixel(fb.data(), pw, ph, 22, 50, p_l);
  sample_pixel(fb.data(), pw, ph, 60, 50, p_q1);
  sample_pixel(fb.data(), pw, ph, 100, 50, p_m);
  sample_pixel(fb.data(), pw, ph, 140, 50, p_q3);
  sample_pixel(fb.data(), pw, ph, 178, 50, p_r);
  CHECK(p_l[0] > 235 && p_l[1] < 25 && p_l[2] < 20, "lin grad left is red");
  CHECK(p_q1[0] > 90 && p_q1[0] < 170 && p_q1[1] > 90 && p_q1[1] < 170, "lin grad 25% transitions R->G");
  CHECK(p_m[1] > 230 && p_m[0] < 25 && p_m[2] < 25, "lin grad center is green");
  CHECK(p_q3[1] > 90 && p_q3[1] < 170 && p_q3[2] > 90 && p_q3[2] < 170, "lin grad 75% transitions G->B");
  CHECK(p_r[2] > 235 && p_r[0] < 20 && p_r[1] < 25, "lin grad right is blue");
  CHECK(p_l[0] > p_q1[0] && p_q1[0] > p_m[0] && p_m[2] < p_q3[2] && p_q3[2] < p_r[2],
        "lin grad strictly monotonic across stops");

  uint8_t rc0[4], rcm[4], rce[4], rcorner[4];
  sample_pixel(fb.data(), pw, ph, 290, 70, rc0);
  sample_pixel(fb.data(), pw, ph, 320, 70, rcm);
  sample_pixel(fb.data(), pw, ph, 355, 70, rce);
  sample_pixel(fb.data(), pw, ph, 222, 22, rcorner);
  CHECK(rc0[0] > 235 && rc0[2] < 20, "radial center is red");
  CHECK(rcm[0] > 90 && rcm[0] < 175 && rcm[2] > 90 && rcm[2] < 175, "radial mid is purple blend");
  CHECK(rce[2] > 235 && rce[0] < 20, "radial outer is blue");
  CHECK(color_near(rcorner, 255, 255, 255, 2), "radial rounded rect corner clipped cleanly to white");

  uint8_t sl[4], sm[4], sr[4], sin_px[4];
  sample_pixel(fb.data(), pw, ph, 25, 110, sl);
  sample_pixel(fb.data(), pw, ph, 100, 110, sm);
  sample_pixel(fb.data(), pw, ph, 175, 110, sr);
  sample_pixel(fb.data(), pw, ph, 100, 140, sin_px);
  CHECK(sl[0] > 220 && sl[2] < 35, "rect stroke grad left red");
  CHECK(sm[0] > 90 && sm[0] < 175 && sm[2] > 90 && sm[2] < 175, "rect stroke grad mid purple");
  CHECK(sr[2] > 220 && sr[0] < 35, "rect stroke grad right blue");
  CHECK(color_near(sin_px, 255, 255, 255, 0), "rect stroke interior stays pure white");

  uint8_t pf_c[4], pf_e[4], ps_l[4], ps_r[4], rrs_l[4], rrs_r[4];
  sample_pixel(fb.data(), pw, ph, 290, 195, pf_c);
  sample_pixel(fb.data(), pw, ph, 345, 215, pf_e);
  sample_pixel(fb.data(), pw, ph, 25, 205, ps_l);
  sample_pixel(fb.data(), pw, ph, 175, 205, ps_r);
  sample_pixel(fb.data(), pw, ph, 30, 222, rrs_l);
  sample_pixel(fb.data(), pw, ph, 170, 222, rrs_r);
  CHECK(pf_c[1] > 230 && pf_c[0] < 25, "path fill radial center green");
  CHECK(pf_e[0] > 220 && pf_e[2] > 220 && pf_e[1] < 35, "path fill radial edge magenta");
  CHECK(ps_l[1] > 220 && ps_l[0] < 35, "path stroke linear left green");
  CHECK(ps_r[0] > 220 && ps_r[1] < 35, "path stroke linear right red");
  CHECK(rrs_l[2] > 210 && rrs_l[0] < 45, "rrect stroke linear left blue");
  CHECK(rrs_r[0] > 210 && rrs_r[1] > 210 && rrs_r[2] < 45, "rrect stroke linear right yellow");

  /* 1-stop cyan & 20-stop ramp */
  uint8_t s1[4], s20_l[4], s20_m[4], s20_r[4];
  sample_pixel(fb.data(), pw, ph, 250, 255, s1);
  sample_pixel(fb.data(), pw, ph, 304, 255, s20_l);
  sample_pixel(fb.data(), pw, ph, 350, 255, s20_m);
  sample_pixel(fb.data(), pw, ph, 396, 255, s20_r);
  CHECK(color_near(s1, 0, 255, 255, 3), "1-stop gradient renders uniform cyan");
  CHECK(s20_l[0] < 30 && s20_m[0] > 100 && s20_m[0] < 155 && s20_r[0] > 225,
        "20-stop gradient transitions smoothly from black to white");

  prism_session_diagnostics_t diag = {};
  prism_windows_host_stats_t st = {};
  CHECK_EQ_I32(static_cast<int32_t>(prism_windows_host_destroy(host, &diag, &st)), 0, "gradient host clean");
  CHECK_EQ_I32(st.raster_errors, 0, "gradient 0 raster errors");
  std::printf("  [ok] m03_gradients (%s, lin=(%u,%u,%u)->(%u,%u,%u)->(%u,%u,%u), rad=(%u,%u,%u)->(%u,%u,%u))\n",
              label, p_l[0], p_l[1], p_l[2], p_m[0], p_m[1], p_m[2], p_r[0], p_r[1], p_r[2],
              rc0[0], rc0[1], rc0[2], rce[0], rce[1], rce[2]);
}

/* ---- Test 37-38: VectorPath NonZero vs EvenOdd, Quad/Cubic Bezier & PushClipPath ---- */

static void test_m03_vector_path_fill_rules_curves_and_clip_path(
    prism_windows_backend_t backend,
    const char *label) {
  g_tests_run += 1;

  prism_windows_host_config_t cfg = prism_windows_host_default_config(PRISM_APP_KIND_COUNTER);
  cfg.logical_width = 420.0;
  cfg.logical_height = 260.0;
  cfg.scale_factor = 1.0;
  cfg.requested_backend = backend;

  prism_windows_host_t *host = prism_windows_host_create(&cfg);
  CHECK(host != nullptr, "vector path host created");

  win_wire_buf_t df;
  ww_begin_df(&df, 420.0, 260.0);
  int32_t ops = 0;

  /* Op 1: Two concentric CW squares with NonZero -> center (60, 60) filled red */
  {
    size_t s = df.len;
    ww_i32(&df, PRISM_LOCUS_OP_DRAW_PATH_FILL);
    ww_i32(&df, 0);
    ww_i32(&df, PRISM_FILL_RULE_NON_ZERO);
    ww_i32(&df, 10);
    ww_path_move(&df, 20.0, 20.0);
    ww_path_line(&df, 100.0, 20.0);
    ww_path_line(&df, 100.0, 100.0);
    ww_path_line(&df, 20.0, 100.0);
    ww_path_close(&df);
    ww_path_move(&df, 40.0, 40.0);
    ww_path_line(&df, 80.0, 40.0);
    ww_path_line(&df, 80.0, 80.0);
    ww_path_line(&df, 40.0, 80.0);
    ww_path_close(&df);
    ww_paint_solid(&df, 0.9, 0.1, 0.1, 1.0);
    ww_patch_i32(&df, s + 4, static_cast<int32_t>(df.len - s));
    ops += 1;
  }

  /* Op 2: Identical concentric CW squares with EvenOdd -> center (160, 60) hollow white */
  {
    size_t s = df.len;
    ww_i32(&df, PRISM_LOCUS_OP_DRAW_PATH_FILL);
    ww_i32(&df, 0);
    ww_i32(&df, PRISM_FILL_RULE_EVEN_ODD);
    ww_i32(&df, 10);
    ww_path_move(&df, 120.0, 20.0);
    ww_path_line(&df, 200.0, 20.0);
    ww_path_line(&df, 200.0, 100.0);
    ww_path_line(&df, 120.0, 100.0);
    ww_path_close(&df);
    ww_path_move(&df, 140.0, 40.0);
    ww_path_line(&df, 180.0, 40.0);
    ww_path_line(&df, 180.0, 80.0);
    ww_path_line(&df, 140.0, 80.0);
    ww_path_close(&df);
    ww_paint_solid(&df, 0.1, 0.7, 0.2, 1.0);
    ww_patch_i32(&df, s + 4, static_cast<int32_t>(df.len - s));
    ops += 1;
  }

  /* Op 3: Quad + Cubic Bezier lens at (230..370, 20..100) */
  {
    size_t s = df.len;
    ww_i32(&df, PRISM_LOCUS_OP_DRAW_PATH_FILL);
    ww_i32(&df, 0);
    ww_i32(&df, PRISM_FILL_RULE_NON_ZERO);
    ww_i32(&df, 4);
    ww_path_move(&df, 230.0, 60.0);
    ww_path_quad(&df, 300.0, 5.0, 370.0, 60.0);
    ww_path_cubic(&df, 350.0, 115.0, 250.0, 115.0, 230.0, 60.0);
    ww_path_close(&df);
    ww_paint_solid(&df, 0.1, 0.2, 0.9, 1.0);
    ww_patch_i32(&df, s + 4, static_cast<int32_t>(df.len - s));
    ops += 1;
  }

  /* Op 4..6: PushClipPath (EvenOdd diamond with center hole) + full orange rect + PopClip */
  {
    size_t s = df.len;
    ww_i32(&df, PRISM_LOCUS_OP_PUSH_CLIP_PATH);
    ww_i32(&df, 0);
    ww_i32(&df, PRISM_FILL_RULE_EVEN_ODD);
    ww_i32(&df, 10);
    ww_path_move(&df, 100.0, 130.0);
    ww_path_line(&df, 170.0, 185.0);
    ww_path_line(&df, 100.0, 240.0);
    ww_path_line(&df, 30.0, 185.0);
    ww_path_close(&df);
    ww_path_move(&df, 85.0, 170.0);
    ww_path_line(&df, 115.0, 170.0);
    ww_path_line(&df, 115.0, 200.0);
    ww_path_line(&df, 85.0, 200.0);
    ww_path_close(&df);
    ww_patch_i32(&df, s + 4, static_cast<int32_t>(df.len - s));
    ops += 1;

    s = df.len;
    ww_i32(&df, PRISM_LOCUS_OP_DRAW_RECT_FILL);
    ww_i32(&df, 0);
    ww_rect(&df, 0.0, 120.0, 200.0, 130.0);
    ww_paint_solid(&df, 1.0, 0.5, 0.0, 1.0);
    ww_patch_i32(&df, s + 4, static_cast<int32_t>(df.len - s));
    ops += 1;

    ww_i32(&df, PRISM_LOCUS_OP_POP_CLIP);
    ww_i32(&df, 8);
    ops += 1;
  }

  /* Op 7..9: Empty PushClipPath clips out 100% of enclosed rect at (220..380, 130..240) */
  {
    size_t s = df.len;
    ww_i32(&df, PRISM_LOCUS_OP_PUSH_CLIP_PATH);
    ww_i32(&df, 0);
    ww_i32(&df, PRISM_FILL_RULE_NON_ZERO);
    ww_i32(&df, 0);
    ww_patch_i32(&df, s + 4, static_cast<int32_t>(df.len - s));
    ops += 1;

    s = df.len;
    ww_i32(&df, PRISM_LOCUS_OP_DRAW_RECT_FILL);
    ww_i32(&df, 0);
    ww_rect(&df, 220.0, 130.0, 160.0, 110.0);
    ww_paint_solid(&df, 0.0, 0.0, 0.0, 1.0);
    ww_patch_i32(&df, s + 4, static_cast<int32_t>(df.len - s));
    ops += 1;

    ww_i32(&df, PRISM_LOCUS_OP_POP_CLIP);
    ww_i32(&df, 8);
    ops += 1;
  }

  CHECK_EQ_I32(ww_rasterize_df(host, &df, ops), PRISM_OK, "vector path rasterize ok");

  int32_t pw = 0, ph = 0;
  prism_windows_host_get_physical_size(host, &pw, &ph);
  std::vector<uint8_t> fb(static_cast<size_t>(pw) * static_cast<size_t>(ph) * 4U);
  CHECK_EQ_I32(prism_windows_host_read_pixels(host, fb.data(), fb.size()), PRISM_OK, "read path fb");

  uint8_t nz_ring[4], nz_center[4], eo_ring[4], eo_center[4];
  sample_pixel(fb.data(), pw, ph, 30, 60, nz_ring);
  sample_pixel(fb.data(), pw, ph, 60, 60, nz_center);
  sample_pixel(fb.data(), pw, ph, 130, 60, eo_ring);
  sample_pixel(fb.data(), pw, ph, 160, 60, eo_center);
  CHECK(color_near(nz_ring, 230, 26, 26, 3), "NonZero ring filled red");
  CHECK(color_near(nz_center, 230, 26, 26, 3), "NonZero center filled solid red");
  CHECK(color_near(eo_ring, 26, 179, 51, 3), "EvenOdd ring filled green");
  CHECK(color_near(eo_center, 255, 255, 255, 0), "EvenOdd center is pure white hole");

  uint8_t bz_in[4], bz_out[4];
  sample_pixel(fb.data(), pw, ph, 300, 60, bz_in);
  sample_pixel(fb.data(), pw, ph, 235, 25, bz_out);
  CHECK(color_near(bz_in, 26, 51, 230, 3), "Quad/Cubic Bezier interior filled blue");
  CHECK(color_near(bz_out, 255, 255, 255, 0), "Quad/Cubic Bezier exterior untouched white");

  uint8_t cl_in[4], cl_hole[4], cl_out_tl[4], cl_out_br[4];
  sample_pixel(fb.data(), pw, ph, 60, 185, cl_in);
  sample_pixel(fb.data(), pw, ph, 100, 185, cl_hole);
  sample_pixel(fb.data(), pw, ph, 35, 135, cl_out_tl);
  sample_pixel(fb.data(), pw, ph, 165, 235, cl_out_br);
  CHECK(color_near(cl_in, 255, 128, 0, 3), "PushClipPath interior painted orange");
  CHECK(color_near(cl_hole, 255, 255, 255, 0), "PushClipPath EvenOdd center hole zero pollution");
  CHECK(color_near(cl_out_tl, 255, 255, 255, 0), "PushClipPath exterior top-left zero pollution");
  CHECK(color_near(cl_out_br, 255, 255, 255, 0), "PushClipPath exterior bottom-right zero pollution");

  CHECK_EQ_I32(count_non_bg_pixels(fb.data(), pw, ph, 220, 130, 380, 240, 255, 255, 255), 0,
               "empty PushClipPath leaves 0 non-white pixels");

  prism_session_diagnostics_t diag = {};
  prism_windows_host_stats_t st = {};
  CHECK_EQ_I32(static_cast<int32_t>(prism_windows_host_destroy(host, &diag, &st)), 0, "path host clean");
  std::printf("  [ok] m03_vector_path_and_clip (%s, nz_ctr=(%u,%u,%u) eo_ctr=(%u,%u,%u) clip_out=(%u,%u,%u))\n",
              label, nz_center[0], nz_center[1], nz_center[2],
              eo_center[0], eo_center[1], eo_center[2],
              cl_out_tl[0], cl_out_tl[1], cl_out_tl[2]);
}

/* ---- Test 39-43: BoxShadow Outer (zero semi-transparent artifact) + Inset @ 1x, 2x & WIC (Retires R-03) ---- */

static void test_m03_box_shadow_outer_and_inset(
    prism_windows_backend_t backend,
    double scale_factor,
    const char *label) {
  g_tests_run += 1;

  prism_windows_host_config_t cfg = prism_windows_host_default_config(PRISM_APP_KIND_COUNTER);
  cfg.logical_width = 440.0;
  cfg.logical_height = 220.0;
  cfg.scale_factor = scale_factor;
  cfg.requested_backend = backend;

  prism_windows_host_t *host = prism_windows_host_create(&cfg);
  CHECK(host != nullptr, "shadow host created");

  win_wire_buf_t df;
  ww_begin_df(&df, 440.0, 220.0);
  int32_t ops = 0;

  /* Op 1: Outer BoxShadow on (60, 50, 120, 80, r=10) */
  {
    size_t s = df.len;
    ww_i32(&df, PRISM_LOCUS_OP_DRAW_BOX_SHADOW);
    ww_i32(&df, 0);
    ww_rrect(&df, 60.0, 50.0, 120.0, 80.0, 10.0);
    ww_f64(&df, 8.0);  /* offset.x */
    ww_f64(&df, 10.0); /* offset.y */
    ww_f64(&df, 8.0);  /* blur_radius */
    ww_f64(&df, 4.0);  /* spread_radius */
    ww_color(&df, 0.0, 0.0, 0.0, 0.85);
    ww_i32(&df, 0);    /* inset = 0 */
    ww_i32(&df, 0);
    ww_patch_i32(&df, s + 4, static_cast<int32_t>(df.len - s));
    ops += 1;
  }

  /* Op 2: Semi-transparent blue RoundedRectFill on top of outer shadow (0,0,1,0.5) */
  {
    size_t s = df.len;
    ww_i32(&df, PRISM_LOCUS_OP_DRAW_ROUNDED_RECT_FILL);
    ww_i32(&df, 0);
    ww_rrect(&df, 60.0, 50.0, 120.0, 80.0, 10.0);
    ww_paint_solid(&df, 0.0, 0.0, 1.0, 0.5);
    ww_patch_i32(&df, s + 4, static_cast<int32_t>(df.len - s));
    ops += 1;
  }

  /* Op 3: Inset BoxShadow on (250, 50, 130, 90, r=10) */
  {
    size_t s = df.len;
    ww_i32(&df, PRISM_LOCUS_OP_DRAW_BOX_SHADOW);
    ww_i32(&df, 0);
    ww_rrect(&df, 250.0, 50.0, 130.0, 90.0, 10.0);
    ww_f64(&df, 6.0);  /* offset.x */
    ww_f64(&df, 8.0);  /* offset.y */
    ww_f64(&df, 8.0);  /* blur_radius */
    ww_f64(&df, 2.0);  /* spread_radius */
    ww_color(&df, 0.0, 0.0, 0.0, 0.85);
    ww_i32(&df, 1);    /* inset = 1 */
    ww_i32(&df, 0);
    ww_patch_i32(&df, s + 4, static_cast<int32_t>(df.len - s));
    ops += 1;
  }

  CHECK_EQ_I32(ww_rasterize_df(host, &df, ops), PRISM_OK, "shadow rasterize ok");

  int32_t pw = 0, ph = 0;
  prism_windows_host_get_physical_size(host, &pw, &ph);
  std::vector<uint8_t> fb(static_cast<size_t>(pw) * static_cast<size_t>(ph) * 4U);
  CHECK_EQ_I32(prism_windows_host_read_pixels(host, fb.data(), fb.size()), PRISM_OK, "read shadow fb");

  int32_t sc = static_cast<int32_t>(std::llround(scale_factor));
  /* Semi-transparent blue box interior MUST have ZERO black solid artifact: (128,128,255) */
  uint8_t box_c[4], box_tl[4], box_br[4];
  sample_pixel(fb.data(), pw, ph, 120 * sc, 90 * sc, box_c);
  sample_pixel(fb.data(), pw, ph, 80 * sc, 70 * sc, box_tl);
  sample_pixel(fb.data(), pw, ph, 160 * sc, 115 * sc, box_br);
  CHECK(color_near(box_c, 128, 128, 255, 3), "semi-transparent box center ZERO black shadow artifact");
  CHECK(color_near(box_tl, 128, 128, 255, 3), "semi-transparent box top-left ZERO black shadow artifact");
  CHECK(color_near(box_br, 128, 128, 255, 3), "semi-transparent box bottom-right ZERO black shadow artifact");

  /* Outer shadow peak & smooth Gaussian falloff along +Y bottom side */
  uint8_t sh_near[4], sh_mid[4], sh_far[4];
  sample_pixel(fb.data(), pw, ph, 120 * sc, 134 * sc, sh_near);
  sample_pixel(fb.data(), pw, ph, 120 * sc, 145 * sc, sh_mid);
  sample_pixel(fb.data(), pw, ph, 120 * sc, 185 * sc, sh_far);
  CHECK(sh_near[0] < 160 && sh_near[1] < 160 && sh_near[2] < 160,
        "outer shadow peak near bottom edge is visibly dark");
  int32_t smooth_steps = 0;
  for (int32_t ly = 131; ly <= 165; ly++) {
    uint8_t p[4];
    sample_pixel(fb.data(), pw, ph, 120 * sc, ly * sc, p);
    if (p[0] > static_cast<uint8_t>(sh_near[0] + 15) && p[0] < 245) {
      smooth_steps += 1;
    }
  }
  CHECK(smooth_steps >= 3, "outer shadow exhibits smooth Gaussian blur attenuation");
  CHECK(sh_mid[0] > sh_near[0], "outer shadow lightens smoothly with distance");
  CHECK(color_near(sh_far, 255, 255, 255, 1), "far outside outer shadow stays pure white");

  uint8_t sh_r_near[4], sh_r_far[4];
  sample_pixel(fb.data(), pw, ph, 184 * sc, 95 * sc, sh_r_near);
  sample_pixel(fb.data(), pw, ph, 225 * sc, 95 * sc, sh_r_far);
  CHECK(sh_r_near[0] < 180, "outer shadow casts to the right (+offset.x)");
  CHECK(color_near(sh_r_far, 255, 255, 255, 1), "space between outer & inset boxes stays white");

  /* Inset shadow: ZERO exterior pollution + smooth interior attenuation */
  CHECK_EQ_I32(count_non_bg_pixels(fb.data(), pw, ph, 240 * sc, 35 * sc, 395 * sc, 48 * sc, 255, 255, 255), 0,
               "inset shadow 0 exterior pollution above box");
  CHECK_EQ_I32(count_non_bg_pixels(fb.data(), pw, ph, 240 * sc, 142 * sc, 395 * sc, 160 * sc, 255, 255, 255), 0,
               "inset shadow 0 exterior pollution below box");
  CHECK_EQ_I32(count_non_bg_pixels(fb.data(), pw, ph, 232 * sc, 45 * sc, 248 * sc, 145 * sc, 255, 255, 255), 0,
               "inset shadow 0 exterior pollution left of box");
  CHECK_EQ_I32(count_non_bg_pixels(fb.data(), pw, ph, 382 * sc, 45 * sc, 405 * sc, 145 * sc, 255, 255, 255), 0,
               "inset shadow 0 exterior pollution right of box");

  uint8_t in_top[4], in_left[4], in_center[4];
  sample_pixel(fb.data(), pw, ph, 315 * sc, 54 * sc, in_top);
  sample_pixel(fb.data(), pw, ph, 254 * sc, 95 * sc, in_left);
  sample_pixel(fb.data(), pw, ph, 325 * sc, 108 * sc, in_center);
  CHECK(in_top[0] < 170, "inset shadow visibly darkens inside top edge");
  CHECK(in_left[0] < 185, "inset shadow visibly darkens inside left edge");
  CHECK(in_center[0] > 235, "inset shadow fades cleanly toward interior center");
  int32_t inset_smooth = 0;
  for (int32_t ly = 51; ly <= 85; ly++) {
    uint8_t p[4];
    sample_pixel(fb.data(), pw, ph, 315 * sc, ly * sc, p);
    if (p[0] > static_cast<uint8_t>(in_top[0] + 15) && p[0] < 245) {
      inset_smooth += 1;
    }
  }
  CHECK(inset_smooth >= 3, "inset shadow exhibits smooth Gaussian blur attenuation");

  /* Verify spread_radius=0 vs spread_radius=8 with blur=0 and negative collapsed spread */
  win_wire_buf_t df_s0, df_s8, df_neg;
  ww_begin_df(&df_s0, 440.0, 220.0);
  {
    size_t s = df_s0.len;
    ww_i32(&df_s0, PRISM_LOCUS_OP_DRAW_BOX_SHADOW);
    ww_i32(&df_s0, 0);
    ww_rrect(&df_s0, 60.0, 50.0, 100.0, 60.0, 0.0);
    ww_f64(&df_s0, 0.0); ww_f64(&df_s0, 0.0);
    ww_f64(&df_s0, 0.0); ww_f64(&df_s0, 0.0);
    ww_color(&df_s0, 0.0, 0.0, 0.0, 1.0);
    ww_i32(&df_s0, 0); ww_i32(&df_s0, 0);
    ww_patch_i32(&df_s0, s + 4, static_cast<int32_t>(df_s0.len - s));
  }
  CHECK_EQ_I32(ww_rasterize_df(host, &df_s0, 1), PRISM_OK, "spread=0 ok");
  CHECK_EQ_I32(prism_windows_host_read_pixels(host, fb.data(), fb.size()), PRISM_OK, "read spread=0");
  uint8_t sp0_px[4];
  sample_pixel(fb.data(), pw, ph, 165 * sc, 80 * sc, sp0_px);
  CHECK(color_near(sp0_px, 255, 255, 255, 0), "spread=0 does not reach +5px outside box");

  ww_begin_df(&df_s8, 440.0, 220.0);
  {
    size_t s = df_s8.len;
    ww_i32(&df_s8, PRISM_LOCUS_OP_DRAW_BOX_SHADOW);
    ww_i32(&df_s8, 0);
    ww_rrect(&df_s8, 60.0, 50.0, 100.0, 60.0, 0.0);
    ww_f64(&df_s8, 0.0); ww_f64(&df_s8, 0.0);
    ww_f64(&df_s8, 0.0); ww_f64(&df_s8, 8.0);
    ww_color(&df_s8, 0.0, 0.0, 0.0, 1.0);
    ww_i32(&df_s8, 0); ww_i32(&df_s8, 0);
    ww_patch_i32(&df_s8, s + 4, static_cast<int32_t>(df_s8.len - s));
  }
  CHECK_EQ_I32(ww_rasterize_df(host, &df_s8, 1), PRISM_OK, "spread=8 ok");
  CHECK_EQ_I32(prism_windows_host_read_pixels(host, fb.data(), fb.size()), PRISM_OK, "read spread=8");
  uint8_t sp8_px[4], sp8_in[4];
  sample_pixel(fb.data(), pw, ph, 165 * sc, 80 * sc, sp8_px);
  sample_pixel(fb.data(), pw, ph, 110 * sc, 80 * sc, sp8_in);
  CHECK(color_near(sp8_px, 0, 0, 0, 2), "spread=8 reaches +5px outside box");
  CHECK(color_near(sp8_in, 255, 255, 255, 0), "spread=8 leaves box interior 100% excluded");

  ww_begin_df(&df_neg, 440.0, 220.0);
  {
    size_t s = df_neg.len;
    ww_i32(&df_neg, PRISM_LOCUS_OP_DRAW_BOX_SHADOW);
    ww_i32(&df_neg, 0);
    ww_rrect(&df_neg, 60.0, 50.0, 60.0, 60.0, 4.0);
    ww_f64(&df_neg, 4.0); ww_f64(&df_neg, 4.0);
    ww_f64(&df_neg, 6.0); ww_f64(&df_neg, -40.0);
    ww_color(&df_neg, 0.0, 0.0, 0.0, 1.0);
    ww_i32(&df_neg, 0); ww_i32(&df_neg, 0);
    ww_patch_i32(&df_neg, s + 4, static_cast<int32_t>(df_neg.len - s));
  }
  CHECK_EQ_I32(ww_rasterize_df(host, &df_neg, 1), PRISM_OK, "collapsed negative spread ok");
  CHECK_EQ_I32(prism_windows_host_read_pixels(host, fb.data(), fb.size()), PRISM_OK, "read neg spread");
  CHECK_EQ_I32(count_non_bg_pixels(fb.data(), pw, ph, 0, 0, pw, ph, 255, 255, 255), 0,
               "collapsed negative spread produces 0 non-white pixels");

  prism_session_diagnostics_t diag = {};
  prism_windows_host_stats_t st = {};
  CHECK_EQ_I32(static_cast<int32_t>(prism_windows_host_destroy(host, &diag, &st)), 0, "shadow host clean");
  std::printf("  [ok] m03_box_shadow (%s, box_in=(%u,%u,%u) sh_near=%u sh_mid=%u smooth=%d in_top=%u in_ctr=%u)\n",
              label, box_c[0], box_c[1], box_c[2], sh_near[0], sh_mid[0], smooth_steps, in_top[0], in_center[0]);
}

/* ---- Test 44-47 (DEF-01 Parity): Partial Damage, Wide/4K Distant & Transformed Shadows ---- */

static void test_m03_def01_partial_damage_distant_and_transformed_shadows(
    prism_windows_backend_t backend,
    double scale_factor,
    const char *label) {
  g_tests_run += 1;

  prism_windows_host_config_t cfg = prism_windows_host_default_config(PRISM_APP_KIND_COUNTER);
  cfg.logical_width = 1600.0;
  cfg.logical_height = 220.0;
  cfg.scale_factor = scale_factor;
  cfg.requested_backend = backend;

  prism_windows_host_t *host = prism_windows_host_create(&cfg);
  CHECK(host != nullptr, "DEF-01 wide host created");

  int32_t pw = 0, ph = 0;
  prism_windows_host_get_physical_size(host, &pw, &ph);
  std::vector<uint8_t> fb(static_cast<size_t>(pw) * static_cast<size_t>(ph) * 4U);
  int32_t sc = static_cast<int32_t>(std::llround(scale_factor));

  /* Case 1: Partial left damage (0,0,120,120) with distant outer & inset shadows at x=1280 */
  {
    win_wire_buf_t df;
    ww_begin_df_rect(&df, 0.0, 0.0, 120.0, 120.0);
    int32_t ops = 0;
    {
      size_t s = df.len;
      ww_i32(&df, PRISM_LOCUS_OP_DRAW_BOX_SHADOW);
      ww_i32(&df, 0);
      ww_rrect(&df, 1280.0, 20.0, 120.0, 80.0, 8.0);
      ww_f64(&df, 0.0); ww_f64(&df, 4.0);
      ww_f64(&df, 8.0); ww_f64(&df, 4.0);
      ww_color(&df, 0.0, 0.0, 0.0, 0.85);
      ww_i32(&df, 0); ww_i32(&df, 0);
      ww_patch_i32(&df, s + 4, static_cast<int32_t>(df.len - s));
      ops += 1;
    }
    {
      size_t s = df.len;
      ww_i32(&df, PRISM_LOCUS_OP_DRAW_BOX_SHADOW);
      ww_i32(&df, 0);
      ww_rrect(&df, 1280.0, 110.0, 120.0, 80.0, 8.0);
      ww_f64(&df, 4.0); ww_f64(&df, 6.0);
      ww_f64(&df, 8.0); ww_f64(&df, 2.0);
      ww_color(&df, 0.0, 0.0, 0.0, 0.85);
      ww_i32(&df, 1); ww_i32(&df, 0);
      ww_patch_i32(&df, s + 4, static_cast<int32_t>(df.len - s));
      ops += 1;
    }
    CHECK_EQ_I32(ww_rasterize_df(host, &df, ops), PRISM_OK, "DEF-01 case1 ok");
    CHECK_EQ_I32(prism_windows_host_read_pixels(host, fb.data(), fb.size()), PRISM_OK, "DEF-01 case1 read");
    CHECK_EQ_I32(count_non_bg_pixels(fb.data(), pw, ph, 0, 0, 120 * sc, 120 * sc, 255, 255, 255), 0,
                 "DEF-01 distant shadows leave 0 non-white pixels in unrelated left damage");
  }

  /* Case 2: PushTransform(translate(1280, 0)) + unrelated left damage */
  {
    win_wire_buf_t df;
    ww_begin_df_rect(&df, 0.0, 0.0, 120.0, 120.0);
    int32_t ops = 0;
    ww_push_transform(&df, 1.0, 0.0, 0.0, 1.0, 1280.0, 0.0);
    ops += 1;
    {
      size_t s = df.len;
      ww_i32(&df, PRISM_LOCUS_OP_DRAW_BOX_SHADOW);
      ww_i32(&df, 0);
      ww_rrect(&df, 0.0, 20.0, 120.0, 80.0, 8.0);
      ww_f64(&df, 0.0); ww_f64(&df, 4.0);
      ww_f64(&df, 8.0); ww_f64(&df, 4.0);
      ww_color(&df, 0.0, 0.0, 0.0, 0.85);
      ww_i32(&df, 0); ww_i32(&df, 0);
      ww_patch_i32(&df, s + 4, static_cast<int32_t>(df.len - s));
      ops += 1;
    }
    ww_pop_transform(&df);
    ops += 1;
    CHECK_EQ_I32(ww_rasterize_df(host, &df, ops), PRISM_OK, "DEF-01 case2 ok");
    CHECK_EQ_I32(prism_windows_host_read_pixels(host, fb.data(), fb.size()), PRISM_OK, "DEF-01 case2 read");
    CHECK_EQ_I32(count_non_bg_pixels(fb.data(), pw, ph, 0, 0, 120 * sc, 120 * sc, 255, 255, 255), 0,
                 "DEF-01 transformed distant shadow leaves 0 non-white pixels in left damage");
  }

  /* Case 3: Trail-only partial damage (1280, 122, 120, 45) hitting only bottom blur trail */
  {
    win_wire_buf_t df;
    ww_begin_df_rect(&df, 1280.0, 122.0, 120.0, 45.0);
    int32_t ops = 0;
    {
      size_t s = df.len;
      ww_i32(&df, PRISM_LOCUS_OP_DRAW_BOX_SHADOW);
      ww_i32(&df, 0);
      ww_rrect(&df, 1280.0, 40.0, 120.0, 80.0, 8.0);
      ww_f64(&df, 0.0); ww_f64(&df, 10.0);
      ww_f64(&df, 8.0); ww_f64(&df, 4.0);
      ww_color(&df, 0.0, 0.0, 0.0, 0.85);
      ww_i32(&df, 0); ww_i32(&df, 0);
      ww_patch_i32(&df, s + 4, static_cast<int32_t>(df.len - s));
      ops += 1;
    }
    CHECK_EQ_I32(ww_rasterize_df(host, &df, ops), PRISM_OK, "DEF-01 case3 ok");
    CHECK_EQ_I32(prism_windows_host_read_pixels(host, fb.data(), fb.size()), PRISM_OK, "DEF-01 case3 read");
    uint8_t trail_near[4], trail_mid[4];
    sample_pixel(fb.data(), pw, ph, 1340 * sc, 125 * sc, trail_near);
    sample_pixel(fb.data(), pw, ph, 1340 * sc, 136 * sc, trail_mid);
    CHECK(trail_near[0] > 20 && trail_near[0] < 160, "trail-only damage has real semi-transparent shadow peak");
    CHECK(trail_mid[0] > trail_near[0] + 15 && trail_mid[0] < 248, "trail-only damage attenuates smoothly");
    CHECK_EQ_I32(count_color_near_pixels(fb.data(), pw, ph, 1280 * sc, 122 * sc, 1400 * sc, 167 * sc, 0, 0, 0, 2), 0,
                 "trail-only damage has 0 solid-black caster pixels");
    CHECK_EQ_I32(count_non_bg_pixels(fb.data(), pw, ph, 0, 0, 200 * sc, 200 * sc, 255, 255, 255), 0,
                 "trail-only damage leaves left region untouched white");
  }

  /* Case 4: Partial damage inside semi-transparent transformed box -> zero black artifact */
  {
    win_wire_buf_t df;
    ww_begin_df_rect(&df, 1300.0, 60.0, 60.0, 40.0);
    int32_t ops = 0;
    ww_push_transform(&df, 1.0, 0.0, 0.0, 1.0, 1280.0, 40.0);
    ops += 1;
    {
      size_t s = df.len;
      ww_i32(&df, PRISM_LOCUS_OP_DRAW_BOX_SHADOW);
      ww_i32(&df, 0);
      ww_rrect(&df, 0.0, 0.0, 120.0, 80.0, 8.0);
      ww_f64(&df, 6.0); ww_f64(&df, 8.0);
      ww_f64(&df, 8.0); ww_f64(&df, 4.0);
      ww_color(&df, 0.0, 0.0, 0.0, 0.85);
      ww_i32(&df, 0); ww_i32(&df, 0);
      ww_patch_i32(&df, s + 4, static_cast<int32_t>(df.len - s));
      ops += 1;
    }
    {
      size_t s = df.len;
      ww_i32(&df, PRISM_LOCUS_OP_DRAW_ROUNDED_RECT_FILL);
      ww_i32(&df, 0);
      ww_rrect(&df, 0.0, 0.0, 120.0, 80.0, 8.0);
      ww_paint_solid(&df, 0.0, 0.0, 1.0, 0.5);
      ww_patch_i32(&df, s + 4, static_cast<int32_t>(df.len - s));
      ops += 1;
    }
    ww_pop_transform(&df);
    ops += 1;
    CHECK_EQ_I32(ww_rasterize_df(host, &df, ops), PRISM_OK, "DEF-01 case4 ok");
    CHECK_EQ_I32(prism_windows_host_read_pixels(host, fb.data(), fb.size()), PRISM_OK, "DEF-01 case4 read");
    uint8_t in_px[4];
    sample_pixel(fb.data(), pw, ph, 1330 * sc, 80 * sc, in_px);
    CHECK(color_near(in_px, 128, 128, 255, 3),
          "partial damage inside semi-transparent transformed box has ZERO black shadow artifact");
  }

  /* Case 5: Offscreen left box (x=-1200) casting large +1250 offset shadow into left damage (0,0,160,160) */
  {
    win_wire_buf_t df;
    ww_begin_df_rect(&df, 0.0, 0.0, 160.0, 160.0);
    int32_t ops = 0;
    {
      size_t s = df.len;
      ww_i32(&df, PRISM_LOCUS_OP_DRAW_BOX_SHADOW);
      ww_i32(&df, 0);
      ww_rrect(&df, -1200.0, 40.0, 80.0, 60.0, 6.0);
      ww_f64(&df, 1250.0); ww_f64(&df, 0.0);
      ww_f64(&df, 8.0); ww_f64(&df, 0.0);
      ww_color(&df, 0.0, 0.0, 0.0, 0.85);
      ww_i32(&df, 0); ww_i32(&df, 0);
      ww_patch_i32(&df, s + 4, static_cast<int32_t>(df.len - s));
      ops += 1;
    }
    CHECK_EQ_I32(ww_rasterize_df(host, &df, ops), PRISM_OK, "DEF-01 case5 offscreen-offset ok");
    CHECK_EQ_I32(prism_windows_host_read_pixels(host, fb.data(), fb.size()), PRISM_OK, "DEF-01 case5 read");
    uint8_t cast_mid[4];
    sample_pixel(fb.data(), pw, ph, 90 * sc, 70 * sc, cast_mid);
    CHECK(cast_mid[0] < 120, "offscreen box with large +offset is NOT falsely culled");
  }

  prism_session_diagnostics_t diag = {};
  prism_windows_host_stats_t st = {};
  CHECK_EQ_I32(static_cast<int32_t>(prism_windows_host_destroy(host, &diag, &st)), 0, "DEF-01 wide host clean");

  /* Case 6: 4K width (3840x240) @ 1x distant + scaled transform shadow -> 0 pollution */
  if (scale_factor < 1.5) {
    prism_windows_host_config_t cfg4k = prism_windows_host_default_config(PRISM_APP_KIND_COUNTER);
    cfg4k.logical_width = 3840.0;
    cfg4k.logical_height = 240.0;
    cfg4k.scale_factor = 1.0;
    cfg4k.requested_backend = backend;
    prism_windows_host_t *h4k = prism_windows_host_create(&cfg4k);
    CHECK(h4k != nullptr, "DEF-01 4K host created");
    int32_t pw4 = 0, ph4 = 0;
    prism_windows_host_get_physical_size(h4k, &pw4, &ph4);
    std::vector<uint8_t> fb4(static_cast<size_t>(pw4) * static_cast<size_t>(ph4) * 4U);

    win_wire_buf_t df4;
    ww_begin_df_rect(&df4, 0.0, 0.0, 120.0, 120.0);
    int32_t ops4 = 0;
    {
      size_t s = df4.len;
      ww_i32(&df4, PRISM_LOCUS_OP_DRAW_BOX_SHADOW);
      ww_i32(&df4, 0);
      ww_rrect(&df4, 2800.0, 30.0, 200.0, 100.0, 10.0);
      ww_f64(&df4, -8.0); ww_f64(&df4, 6.0);
      ww_f64(&df4, 12.0); ww_f64(&df4, 4.0);
      ww_color(&df4, 0.0, 0.0, 0.0, 0.85);
      ww_i32(&df4, 0); ww_i32(&df4, 0);
      ww_patch_i32(&df4, s + 4, static_cast<int32_t>(df4.len - s));
      ops4 += 1;
    }
    ww_push_transform(&df4, 1.5, 0.0, 0.0, 1.5, 2000.0, 10.0);
    ops4 += 1;
    {
      size_t s = df4.len;
      ww_i32(&df4, PRISM_LOCUS_OP_DRAW_BOX_SHADOW);
      ww_i32(&df4, 0);
      ww_rrect(&df4, 20.0, 20.0, 120.0, 80.0, 8.0);
      ww_f64(&df4, 4.0); ww_f64(&df4, 4.0);
      ww_f64(&df4, 10.0); ww_f64(&df4, 2.0);
      ww_color(&df4, 0.0, 0.0, 0.0, 0.85);
      ww_i32(&df4, 0); ww_i32(&df4, 0);
      ww_patch_i32(&df4, s + 4, static_cast<int32_t>(df4.len - s));
      ops4 += 1;
    }
    ww_pop_transform(&df4);
    ops4 += 1;
    CHECK_EQ_I32(ww_rasterize_df(h4k, &df4, ops4), PRISM_OK, "DEF-01 4K ok");
    CHECK_EQ_I32(prism_windows_host_read_pixels(h4k, fb4.data(), fb4.size()), PRISM_OK, "DEF-01 4K read");
    CHECK_EQ_I32(count_non_bg_pixels(fb4.data(), pw4, ph4, 0, 0, 120, 120, 255, 255, 255), 0,
                 "DEF-01 4K distant/scaled shadows leave 0 non-white pixels in unrelated left damage");

    prism_session_diagnostics_t d4 = {};
    prism_windows_host_stats_t s4 = {};
    CHECK_EQ_I32(static_cast<int32_t>(prism_windows_host_destroy(h4k, &d4, &s4)), 0, "DEF-01 4K clean");
  }

  std::printf("  [ok] m03_def01_partial_damage_shadows (%s, distant+transform+trail+inside+offscreen+4K zero_artifact=1)\n",
              label);
}

/* ---- Test 48-49: StrokeAlignment (Center / Inside / Outside) on Rect, RoundedRect & Path ---- */

static void test_m03_stroke_alignment_center_inside_outside(
    prism_windows_backend_t backend,
    const char *label) {
  g_tests_run += 1;

  prism_windows_host_config_t cfg = prism_windows_host_default_config(PRISM_APP_KIND_COUNTER);
  cfg.logical_width = 420.0;
  cfg.logical_height = 280.0;
  cfg.scale_factor = 1.0;
  cfg.requested_backend = backend;

  prism_windows_host_t *host = prism_windows_host_create(&cfg);
  CHECK(host != nullptr, "stroke align host created");

  win_wire_buf_t df;
  ww_begin_df(&df, 420.0, 280.0);
  int32_t ops = 0;

  const int32_t aligns[3] = {
      PRISM_STROKE_ALIGN_CENTER,
      PRISM_STROKE_ALIGN_INSIDE,
      PRISM_STROKE_ALIGN_OUTSIDE,
  };
  const double xs[3] = {30.0, 140.0, 250.0};

  for (int i = 0; i < 3; i++) {
    size_t s = df.len;
    ww_i32(&df, PRISM_LOCUS_OP_DRAW_RECT_STROKE);
    ww_i32(&df, 0);
    ww_rect(&df, xs[i], 20.0, 60.0, 60.0);
    ww_stroke_hdr(&df, 10.0, 4.0, PRISM_STROKE_CAP_BUTT, PRISM_STROKE_JOIN_MITER, aligns[i]);
    ww_paint_solid(&df, 0.85, 0.1, 0.1, 1.0);
    ww_patch_i32(&df, s + 4, static_cast<int32_t>(df.len - s));
    ops += 1;
  }

  for (int i = 0; i < 3; i++) {
    size_t s = df.len;
    ww_i32(&df, PRISM_LOCUS_OP_DRAW_ROUNDED_RECT_STROKE);
    ww_i32(&df, 0);
    ww_rrect(&df, xs[i], 110.0, 60.0, 60.0, 10.0);
    ww_stroke_hdr(&df, 10.0, 4.0, PRISM_STROKE_CAP_BUTT, PRISM_STROKE_JOIN_MITER, aligns[i]);
    ww_paint_solid(&df, 0.1, 0.2, 0.85, 1.0);
    ww_patch_i32(&df, s + 4, static_cast<int32_t>(df.len - s));
    ops += 1;
  }
  {
    size_t s = df.len;
    ww_i32(&df, PRISM_LOCUS_OP_DRAW_ROUNDED_RECT_STROKE);
    ww_i32(&df, 0);
    ww_rrect(&df, 345.0, 115.0, 50.0, 50.0, 8.0);
    ww_stroke_hdr(&df, 40.0, 4.0, PRISM_STROKE_CAP_BUTT, PRISM_STROKE_JOIN_MITER, PRISM_STROKE_ALIGN_INSIDE);
    ww_paint_solid(&df, 0.1, 0.6, 0.1, 1.0);
    ww_patch_i32(&df, s + 4, static_cast<int32_t>(df.len - s));
    ops += 1;
  }

  for (int i = 1; i < 3; i++) {
    size_t s = df.len;
    ww_i32(&df, PRISM_LOCUS_OP_DRAW_PATH_STROKE);
    ww_i32(&df, 0);
    ww_i32(&df, PRISM_FILL_RULE_NON_ZERO);
    ww_i32(&df, 5);
    ww_path_move(&df, xs[i], 200.0);
    ww_path_line(&df, xs[i] + 60.0, 200.0);
    ww_path_line(&df, xs[i] + 60.0, 260.0);
    ww_path_line(&df, xs[i], 260.0);
    ww_path_close(&df);
    ww_stroke_hdr(&df, 10.0, 4.0, PRISM_STROKE_CAP_BUTT, PRISM_STROKE_JOIN_MITER, aligns[i]);
    ww_paint_solid(&df, 0.6, 0.1, 0.7, 1.0);
    ww_patch_i32(&df, s + 4, static_cast<int32_t>(df.len - s));
    ops += 1;
  }
  {
    size_t s = df.len;
    ww_i32(&df, PRISM_LOCUS_OP_DRAW_PATH_STROKE);
    ww_i32(&df, 0);
    ww_i32(&df, PRISM_FILL_RULE_NON_ZERO);
    ww_i32(&df, 2);
    ww_path_move(&df, 30.0, 230.0);
    ww_path_line(&df, 90.0, 230.0);
    ww_stroke_hdr(&df, 10.0, 4.0, PRISM_STROKE_CAP_BUTT, PRISM_STROKE_JOIN_MITER, PRISM_STROKE_ALIGN_INSIDE);
    ww_paint_solid(&df, 0.6, 0.1, 0.7, 1.0);
    ww_patch_i32(&df, s + 4, static_cast<int32_t>(df.len - s));
    ops += 1;
  }

  CHECK_EQ_I32(ww_rasterize_df(host, &df, ops), PRISM_OK, "stroke align rasterize ok");

  int32_t pw = 0, ph = 0;
  prism_windows_host_get_physical_size(host, &pw, &ph);
  std::vector<uint8_t> fb(static_cast<size_t>(pw) * static_cast<size_t>(ph) * 4U);
  CHECK_EQ_I32(prism_windows_host_read_pixels(host, fb.data(), fb.size()), PRISM_OK, "read stroke fb");

  uint8_t px[4];
  sample_pixel(fb.data(), pw, ph, 27, 50, px); CHECK(color_near(px, 217, 26, 26, 3), "Rect Center paints outside");
  sample_pixel(fb.data(), pw, ph, 33, 50, px); CHECK(color_near(px, 217, 26, 26, 3), "Rect Center paints inside");
  sample_pixel(fb.data(), pw, ph, 138, 50, px); CHECK(color_near(px, 255, 255, 255, 0), "Rect Inside zero exterior bleed");
  sample_pixel(fb.data(), pw, ph, 145, 50, px); CHECK(color_near(px, 217, 26, 26, 3), "Rect Inside paints inside");
  sample_pixel(fb.data(), pw, ph, 170, 50, px); CHECK(color_near(px, 255, 255, 255, 0), "Rect Inside center white");
  sample_pixel(fb.data(), pw, ph, 245, 50, px); CHECK(color_near(px, 217, 26, 26, 3), "Rect Outside paints outside");
  sample_pixel(fb.data(), pw, ph, 253, 50, px); CHECK(color_near(px, 255, 255, 255, 0), "Rect Outside zero interior bleed");

  sample_pixel(fb.data(), pw, ph, 27, 140, px); CHECK(color_near(px, 26, 51, 217, 3), "RRect Center paints outside");
  sample_pixel(fb.data(), pw, ph, 33, 140, px); CHECK(color_near(px, 26, 51, 217, 3), "RRect Center paints inside");
  sample_pixel(fb.data(), pw, ph, 138, 140, px); CHECK(color_near(px, 255, 255, 255, 0), "RRect Inside zero exterior bleed");
  sample_pixel(fb.data(), pw, ph, 145, 140, px); CHECK(color_near(px, 26, 51, 217, 3), "RRect Inside paints inside");
  sample_pixel(fb.data(), pw, ph, 245, 140, px); CHECK(color_near(px, 26, 51, 217, 3), "RRect Outside paints outside");
  sample_pixel(fb.data(), pw, ph, 253, 140, px); CHECK(color_near(px, 255, 255, 255, 0), "RRect Outside zero interior bleed");
  sample_pixel(fb.data(), pw, ph, 370, 140, px); CHECK(color_near(px, 26, 153, 26, 3), "Oversized Inside fills center");
  sample_pixel(fb.data(), pw, ph, 343, 140, px); CHECK(color_near(px, 255, 255, 255, 0), "Oversized Inside zero left leak");
  sample_pixel(fb.data(), pw, ph, 397, 140, px); CHECK(color_near(px, 255, 255, 255, 0), "Oversized Inside zero right leak");

  sample_pixel(fb.data(), pw, ph, 138, 230, px); CHECK(color_near(px, 255, 255, 255, 0), "Path Inside zero exterior bleed");
  sample_pixel(fb.data(), pw, ph, 145, 230, px); CHECK(color_near(px, 153, 26, 179, 3), "Path Inside paints inside");
  sample_pixel(fb.data(), pw, ph, 245, 230, px); CHECK(color_near(px, 153, 26, 179, 3), "Path Outside paints outside");
  sample_pixel(fb.data(), pw, ph, 253, 230, px); CHECK(color_near(px, 255, 255, 255, 0), "Path Outside zero interior bleed");
  sample_pixel(fb.data(), pw, ph, 60, 227, px); CHECK(color_near(px, 153, 26, 179, 3), "Open path Inside falls back to Center (above)");
  sample_pixel(fb.data(), pw, ph, 60, 233, px); CHECK(color_near(px, 153, 26, 179, 3), "Open path Inside falls back to Center (below)");

  prism_session_diagnostics_t diag = {};
  prism_windows_host_stats_t st = {};
  CHECK_EQ_I32(static_cast<int32_t>(prism_windows_host_destroy(host, &diag, &st)), 0, "stroke align host clean");
  std::printf("  [ok] m03_stroke_alignment (%s, Center/Inside/Outside Rect+RRect+Path verified)\n", label);
}

/* ---- Test 50-51: DrawImage (Fits, source_rect, CornerRadii, Device Loss Re-upload & Zero COM Leak) ---- */

static void test_m03_draw_image_fits_crop_radii_device_loss_and_pool_lifecycle(
    prism_windows_backend_t backend,
    const char *label) {
  g_tests_run += 1;

  prism_windows_host_config_t cfg = prism_windows_host_default_config(PRISM_APP_KIND_COUNTER);
  cfg.logical_width = 440.0;
  cfg.logical_height = 240.0;
  cfg.scale_factor = 1.0;
  cfg.requested_backend = backend;

  prism_windows_host_t *host = prism_windows_host_create(&cfg);
  CHECK(host != nullptr, "image host created");

  uint8_t img_rgba[8 * 8 * 4];
  for (int y = 0; y < 8; y++) {
    for (int x = 0; x < 8; x++) {
      uint8_t *p = img_rgba + static_cast<size_t>(y * 8 + x) * 4U;
      if (y < 4 && x < 4) { p[0] = 255; p[1] = 0; p[2] = 0; p[3] = 255; }
      else if (y < 4 && x >= 4) { p[0] = 0; p[1] = 255; p[2] = 0; p[3] = 255; }
      else if (y >= 4 && x < 4) { p[0] = 0; p[1] = 0; p[2] = 255; p[3] = 255; }
      else { p[0] = 255; p[1] = 255; p[2] = 0; p[3] = 255; }
    }
  }
  int32_t img_id = 0;
  CHECK_EQ_I32(
      prism_windows_host_register_image_rgba8(host, 8, 8, img_rgba, 0, &img_id),
      PRISM_OK,
      "register 8x8 RGBA8 image");
  CHECK(img_id >= PRISM_IMAGE_ID_MIN, "valid positive ImageId");
  CHECK_EQ_I32(static_cast<int32_t>(prism_windows_host_image_live_count(host)), 1, "image_live == 1");

  win_wire_buf_t df;
  ww_begin_df(&df, 440.0, 240.0);
  int32_t ops = 0;

  /* Op 1: Fill (20..100, 20..100) */
  {
    size_t s = df.len;
    ww_i32(&df, PRISM_LOCUS_OP_DRAW_IMAGE);
    ww_i32(&df, 0);
    ww_i32(&df, img_id);
    ww_i32(&df, PRISM_IMAGE_FIT_FILL);
    ww_i32(&df, 0);
    ww_i32(&df, 0);
    ww_rect(&df, 20.0, 20.0, 80.0, 80.0);
    ww_rect(&df, 0.0, 0.0, 0.0, 0.0);
    ww_radii(&df, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0);
    ww_patch_i32(&df, s + 4, static_cast<int32_t>(df.len - s));
    ops += 1;
  }

  /* Op 2: source_rect crop (4, 0, 4, 4) -> Green quadrant into (120..200, 20..100) */
  {
    size_t s = df.len;
    ww_i32(&df, PRISM_LOCUS_OP_DRAW_IMAGE);
    ww_i32(&df, 0);
    ww_i32(&df, img_id);
    ww_i32(&df, PRISM_IMAGE_FIT_FILL);
    ww_i32(&df, 1);
    ww_i32(&df, 0);
    ww_rect(&df, 120.0, 20.0, 80.0, 80.0);
    ww_rect(&df, 4.0, 0.0, 4.0, 4.0);
    ww_radii(&df, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0);
    ww_patch_i32(&df, s + 4, static_cast<int32_t>(df.len - s));
    ops += 1;
  }

  /* Op 3: Contain in wide box (220..380, 20..80) */
  {
    size_t s = df.len;
    ww_i32(&df, PRISM_LOCUS_OP_DRAW_IMAGE);
    ww_i32(&df, 0);
    ww_i32(&df, img_id);
    ww_i32(&df, PRISM_IMAGE_FIT_CONTAIN);
    ww_i32(&df, 0);
    ww_i32(&df, 0);
    ww_rect(&df, 220.0, 20.0, 160.0, 60.0);
    ww_rect(&df, 0.0, 0.0, 0.0, 0.0);
    ww_radii(&df, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0);
    ww_patch_i32(&df, s + 4, static_cast<int32_t>(df.len - s));
    ops += 1;
  }

  /* Op 4: Rounded corners (r=24) on (20..100, 120..200) */
  {
    size_t s = df.len;
    ww_i32(&df, PRISM_LOCUS_OP_DRAW_IMAGE);
    ww_i32(&df, 0);
    ww_i32(&df, img_id);
    ww_i32(&df, PRISM_IMAGE_FIT_COVER);
    ww_i32(&df, 0);
    ww_i32(&df, 0);
    ww_rect(&df, 20.0, 120.0, 80.0, 80.0);
    ww_rect(&df, 0.0, 0.0, 0.0, 0.0);
    ww_radii(&df, 24.0, 24.0, 24.0, 24.0, 24.0, 24.0, 24.0, 24.0);
    ww_patch_i32(&df, s + 4, static_cast<int32_t>(df.len - s));
    ops += 1;
  }

  /* Op 5: ScaleDown in (140..220, 120..200) */
  {
    size_t s = df.len;
    ww_i32(&df, PRISM_LOCUS_OP_DRAW_IMAGE);
    ww_i32(&df, 0);
    ww_i32(&df, img_id);
    ww_i32(&df, PRISM_IMAGE_FIT_SCALE_DOWN);
    ww_i32(&df, 0);
    ww_i32(&df, 0);
    ww_rect(&df, 140.0, 120.0, 80.0, 80.0);
    ww_rect(&df, 0.0, 0.0, 0.0, 0.0);
    ww_radii(&df, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0);
    ww_patch_i32(&df, s + 4, static_cast<int32_t>(df.len - s));
    ops += 1;
  }

  /* Op 6: Unregistered ImageId (99999) in (260..340, 120..200) -> safe skip */
  {
    size_t s = df.len;
    ww_i32(&df, PRISM_LOCUS_OP_DRAW_IMAGE);
    ww_i32(&df, 0);
    ww_i32(&df, 99999);
    ww_i32(&df, PRISM_IMAGE_FIT_FILL);
    ww_i32(&df, 0);
    ww_i32(&df, 0);
    ww_rect(&df, 260.0, 120.0, 80.0, 80.0);
    ww_rect(&df, 0.0, 0.0, 0.0, 0.0);
    ww_radii(&df, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0);
    ww_patch_i32(&df, s + 4, static_cast<int32_t>(df.len - s));
    ops += 1;
  }

  CHECK_EQ_I32(ww_rasterize_df(host, &df, ops), PRISM_OK, "draw image rasterize ok");

  int32_t pw = 0, ph = 0;
  prism_windows_host_get_physical_size(host, &pw, &ph);
  std::vector<uint8_t> fb(static_cast<size_t>(pw) * static_cast<size_t>(ph) * 4U);
  CHECK_EQ_I32(prism_windows_host_read_pixels(host, fb.data(), fb.size()), PRISM_OK, "read image fb");

  uint8_t q_tl[4], q_tr[4], q_bl[4], q_br[4];
  sample_pixel(fb.data(), pw, ph, 35, 35, q_tl);
  sample_pixel(fb.data(), pw, ph, 85, 35, q_tr);
  sample_pixel(fb.data(), pw, ph, 35, 85, q_bl);
  sample_pixel(fb.data(), pw, ph, 85, 85, q_br);
  CHECK(color_near(q_tl, 255, 0, 0, 3), "DrawImage upright TL red");
  CHECK(color_near(q_tr, 0, 255, 0, 3), "DrawImage upright TR green");
  CHECK(color_near(q_bl, 0, 0, 255, 3), "DrawImage upright BL blue");
  CHECK(color_near(q_br, 255, 255, 0, 3), "DrawImage upright BR yellow");

  uint8_t crop_px[4];
  sample_pixel(fb.data(), pw, ph, 140, 40, crop_px);
  CHECK(color_near(crop_px, 0, 255, 0, 3), "source_rect crop TL is green");
  sample_pixel(fb.data(), pw, ph, 180, 80, crop_px);
  CHECK(color_near(crop_px, 0, 255, 0, 3), "source_rect crop BR is green");

  uint8_t c_bar[4], c_mid[4];
  sample_pixel(fb.data(), pw, ph, 235, 50, c_bar);
  CHECK(color_near(c_bar, 255, 255, 255, 0), "Contain left letterbox bar white");
  sample_pixel(fb.data(), pw, ph, 365, 50, c_bar);
  CHECK(color_near(c_bar, 255, 255, 255, 0), "Contain right letterbox bar white");
  sample_pixel(fb.data(), pw, ph, 285, 35, c_mid);
  CHECK(color_near(c_mid, 255, 0, 0, 3), "Contain centered TL quadrant red");

  uint8_t r_corner[4], r_in[4];
  sample_pixel(fb.data(), pw, ph, 22, 122, r_corner);
  sample_pixel(fb.data(), pw, ph, 45, 145, r_in);
  CHECK(color_near(r_corner, 255, 255, 255, 0), "DrawImage CornerRadii clips sharp corner to white");
  CHECK(color_near(r_in, 255, 0, 0, 3), "DrawImage CornerRadii interior drawn");

  uint8_t sd_out[4], sd_in[4];
  sample_pixel(fb.data(), pw, ph, 150, 130, sd_out);
  sample_pixel(fb.data(), pw, ph, 178, 158, sd_in);
  CHECK(color_near(sd_out, 255, 255, 255, 0), "ScaleDown outer margin white");
  CHECK(color_near(sd_in, 255, 0, 0, 3), "ScaleDown native centered pixel red");

  CHECK_EQ_I32(count_non_bg_pixels(fb.data(), pw, ph, 260, 120, 340, 200, 255, 255, 255), 0,
               "unregistered ImageId skipped with 0 pollution");

  /* Verify lazy ID2D1Bitmap caching (1 alloc across 5 draws) + device loss invalidation & re-upload */
  prism_windows_host_stats_t mid_st = prism_windows_host_get_stats(host);
  CHECK_EQ_I32(mid_st.image_bitmap_alloc_count, 1, "ID2D1Bitmap lazily cached once across 5 draws");
  CHECK_EQ_I32(mid_st.image_draw_calls, 5, "5 valid image draws counted");

  CHECK_EQ_I32(prism_windows_host_inject_device_removed(host), PRISM_OK, "inject device removed");
  CHECK_EQ_I32(prism_windows_host_global_d2d_bitmap_live_count(), 0,
               "device loss released all cached ID2D1Bitmaps while retaining RGBA8 source");
  CHECK_EQ_I32(static_cast<int32_t>(prism_windows_host_image_live_count(host)), 1,
               "RGBA8 source entry retained across device loss");
  CHECK_EQ_I32(prism_windows_host_recover_device(host), PRISM_OK, "recover device ok");
  CHECK_EQ_I32(ww_rasterize_df(host, &df, ops), PRISM_OK, "transparently re-uploaded & drew image post-recovery");
  CHECK_EQ_I32(prism_windows_host_read_pixels(host, fb.data(), fb.size()), PRISM_OK, "read post-recovery image fb");
  sample_pixel(fb.data(), pw, ph, 35, 35, q_tl);
  CHECK(color_near(q_tl, 255, 0, 0, 3), "post-recovery re-uploaded image TL still red");

  CHECK_EQ_I32(prism_windows_host_release_image(host, img_id), PRISM_OK, "explicit image release ok");
  CHECK_EQ_I32(static_cast<int32_t>(prism_windows_host_image_live_count(host)), 0, "image_live == 0 after release");
  CHECK_EQ_I32(prism_windows_host_global_d2d_bitmap_live_count(), 0, "d2d_bitmap_live == 0 after release");

  /* Second image with Cover overflow clip + automatic teardown on host destroy */
  CHECK_EQ_I32(
      prism_windows_host_register_image_rgba8_with_id(host, 77, 8, 8, img_rgba, 0),
      PRISM_OK,
      "register explicit id 77");
  win_wire_buf_t df2;
  ww_begin_df(&df2, 440.0, 240.0);
  {
    size_t s = df2.len;
    ww_i32(&df2, PRISM_LOCUS_OP_DRAW_IMAGE);
    ww_i32(&df2, 0);
    ww_i32(&df2, 77);
    ww_i32(&df2, PRISM_IMAGE_FIT_COVER);
    ww_i32(&df2, 0);
    ww_i32(&df2, 0);
    ww_rect(&df2, 60.0, 20.0, 40.0, 80.0);
    ww_rect(&df2, 0.0, 0.0, 0.0, 0.0);
    ww_radii(&df2, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0);
    ww_patch_i32(&df2, s + 4, static_cast<int32_t>(df2.len - s));
  }
  CHECK_EQ_I32(ww_rasterize_df(host, &df2, 1), PRISM_OK, "Cover overflow clip draw ok");
  CHECK_EQ_I32(prism_windows_host_read_pixels(host, fb.data(), fb.size()), PRISM_OK, "read Cover clip fb");
  CHECK_EQ_I32(count_non_bg_pixels(fb.data(), pw, ph, 30, 15, 59, 105, 255, 255, 255), 0,
               "Cover fit clips overflow cleanly on left");
  CHECK_EQ_I32(count_non_bg_pixels(fb.data(), pw, ph, 101, 15, 130, 105, 255, 255, 255), 0,
               "Cover fit clips overflow cleanly on right");

  prism_session_diagnostics_t diag = {};
  prism_windows_host_stats_t final_st = {};
  CHECK_EQ_I32(static_cast<int32_t>(prism_windows_host_destroy(host, &diag, &final_st)), 0, "image host clean");
  CHECK_EQ_I32(final_st.image_live_count, 0, "final image_live_count == 0");
  CHECK_EQ_I32(final_st.image_bitmap_alloc_count, final_st.image_bitmap_release_count, "ID2D1Bitmap alloc == release");
  CHECK_EQ_I32(prism_windows_host_global_image_live_count(), 0, "global image_live == 0");
  CHECK_EQ_I32(prism_windows_host_global_d2d_bitmap_live_count(), 0, "global d2d_bitmap_live == 0");
  std::printf("  [ok] m03_draw_image_and_pool (%s, bmp_alloc=%d bmp_rel=%d image_live=0)\n",
              label, final_st.image_bitmap_alloc_count, final_st.image_bitmap_release_count);
}

/* ---- Test 52-53: BlendMode Compositing via PushOpacityLayer (All 10 Modes) ---- */

static void test_m03_blend_modes_opacity_layer(
    prism_windows_backend_t backend,
    const char *label) {
  g_tests_run += 1;

  prism_windows_host_config_t cfg = prism_windows_host_default_config(PRISM_APP_KIND_COUNTER);
  cfg.logical_width = 520.0;
  cfg.logical_height = 200.0;
  cfg.scale_factor = 1.0;
  cfg.requested_backend = backend;

  prism_windows_host_t *host = prism_windows_host_create(&cfg);
  CHECK(host != nullptr, "blend host created");

  win_wire_buf_t df;
  ww_begin_df(&df, 520.0, 200.0);
  int32_t ops = 0;

  /* Row 1 (y=20..80): Normal, Multiply, Screen, PlusLighter, Darken, Lighten */
  const struct {
    double x, y;
    double bg_r, bg_g, bg_b;
    int32_t blend_mode;
    double fg_r, fg_g, fg_b;
  } cases[8] = {
      {20.0,  20.0, 0.0, 1.0, 1.0, PRISM_BLEND_MODE_NORMAL,       1.0, 0.0, 1.0}, /* -> (255, 0, 255) */
      {100.0, 20.0, 0.0, 1.0, 1.0, PRISM_BLEND_MODE_MULTIPLY,     1.0, 0.0, 1.0}, /* -> (0, 0, 255) */
      {180.0, 20.0, 0.6, 0.0, 0.0, PRISM_BLEND_MODE_SCREEN,       0.0, 0.0, 0.6}, /* -> (153, 0, 153) */
      {260.0, 20.0, 0.0, 0.4, 0.0, PRISM_BLEND_MODE_PLUS_LIGHTER, 0.4, 0.0, 0.0}, /* -> (102, 102, 0) */
      {340.0, 20.0, 0.8, 0.2, 0.5, PRISM_BLEND_MODE_DARKEN,       0.3, 0.7, 0.5}, /* -> (77, 51, 128) */
      {420.0, 20.0, 0.8, 0.2, 0.5, PRISM_BLEND_MODE_LIGHTEN,      0.3, 0.7, 0.5}, /* -> (204, 179, 128) */
      {20.0, 110.0, 0.25, 0.75, 0.5, PRISM_BLEND_MODE_OVERLAY,    0.5, 0.5, 0.5}, /* -> (64, 191, 128) */
      {100.0, 110.0, 0.0, 0.8, 0.0, PRISM_BLEND_MODE_CLEAR,       1.0, 0.0, 0.0}, /* -> (0, 0, 0, 0) */
  };

  for (int i = 0; i < 8; i++) {
    size_t s = df.len;
    ww_i32(&df, PRISM_LOCUS_OP_DRAW_RECT_FILL);
    ww_i32(&df, 0);
    ww_rect(&df, cases[i].x, cases[i].y, 60.0, 60.0);
    ww_paint_solid(&df, cases[i].bg_r, cases[i].bg_g, cases[i].bg_b, 1.0);
    ww_patch_i32(&df, s + 4, static_cast<int32_t>(df.len - s));
    ops += 1;

    s = df.len;
    ww_i32(&df, PRISM_LOCUS_OP_PUSH_OPACITY_LAYER);
    ww_i32(&df, 0);
    ww_f64(&df, 1.0);
    ww_rect(&df, cases[i].x, cases[i].y, 60.0, 60.0);
    ww_i32(&df, cases[i].blend_mode);
    ww_i32(&df, 0);
    ww_patch_i32(&df, s + 4, static_cast<int32_t>(df.len - s));
    ops += 1;

    s = df.len;
    ww_i32(&df, PRISM_LOCUS_OP_DRAW_RECT_FILL);
    ww_i32(&df, 0);
    ww_rect(&df, cases[i].x, cases[i].y, 60.0, 60.0);
    ww_paint_solid(&df, cases[i].fg_r, cases[i].fg_g, cases[i].fg_b, 1.0);
    ww_patch_i32(&df, s + 4, static_cast<int32_t>(df.len - s));
    ops += 1;

    ww_i32(&df, PRISM_LOCUS_OP_POP_OPACITY_LAYER);
    ww_i32(&df, 8);
    ops += 1;
  }

  /* Tile 9 & 10: SrcIn & DstIn exercise */
  const int32_t porter_modes[2] = {PRISM_BLEND_MODE_SRC_IN, PRISM_BLEND_MODE_DST_IN};
  for (int i = 0; i < 2; i++) {
    double tx = 180.0 + i * 80.0;
    size_t s = df.len;
    ww_i32(&df, PRISM_LOCUS_OP_DRAW_RECT_FILL);
    ww_i32(&df, 0);
    ww_rect(&df, tx, 110.0, 60.0, 60.0);
    ww_paint_solid(&df, 0.2, 0.4, 0.8, 1.0);
    ww_patch_i32(&df, s + 4, static_cast<int32_t>(df.len - s));
    ops += 1;

    s = df.len;
    ww_i32(&df, PRISM_LOCUS_OP_PUSH_OPACITY_LAYER);
    ww_i32(&df, 0);
    ww_f64(&df, 1.0);
    ww_rect(&df, tx, 110.0, 60.0, 60.0);
    ww_i32(&df, porter_modes[i]);
    ww_i32(&df, 0);
    ww_patch_i32(&df, s + 4, static_cast<int32_t>(df.len - s));
    ops += 1;

    s = df.len;
    ww_i32(&df, PRISM_LOCUS_OP_DRAW_RECT_FILL);
    ww_i32(&df, 0);
    ww_rect(&df, tx + 15.0, 125.0, 30.0, 30.0);
    ww_paint_solid(&df, 0.9, 0.1, 0.1, 1.0);
    ww_patch_i32(&df, s + 4, static_cast<int32_t>(df.len - s));
    ops += 1;

    ww_i32(&df, PRISM_LOCUS_OP_POP_OPACITY_LAYER);
    ww_i32(&df, 8);
    ops += 1;
  }

  CHECK_EQ_I32(ww_rasterize_df(host, &df, ops), PRISM_OK, "blend rasterize ok");

  int32_t pw = 0, ph = 0;
  prism_windows_host_get_physical_size(host, &pw, &ph);
  std::vector<uint8_t> fb(static_cast<size_t>(pw) * static_cast<size_t>(ph) * 4U);
  CHECK_EQ_I32(prism_windows_host_read_pixels(host, fb.data(), fb.size()), PRISM_OK, "read blend fb");

  uint8_t p_norm[4], p_mult[4], p_scr[4], p_add[4], p_dark[4], p_lite[4], p_ovl[4], p_clr[4];
  uint8_t p_srcin[4], p_dstin_in[4], p_dstin_out[4];
  sample_pixel(fb.data(), pw, ph, 50, 50, p_norm);
  sample_pixel(fb.data(), pw, ph, 130, 50, p_mult);
  sample_pixel(fb.data(), pw, ph, 210, 50, p_scr);
  sample_pixel(fb.data(), pw, ph, 290, 50, p_add);
  sample_pixel(fb.data(), pw, ph, 370, 50, p_dark);
  sample_pixel(fb.data(), pw, ph, 450, 50, p_lite);
  sample_pixel(fb.data(), pw, ph, 50, 140, p_ovl);
  sample_pixel(fb.data(), pw, ph, 130, 140, p_clr);
  sample_pixel(fb.data(), pw, ph, 210, 140, p_srcin);
  sample_pixel(fb.data(), pw, ph, 290, 140, p_dstin_in);
  sample_pixel(fb.data(), pw, ph, 265, 115, p_dstin_out);

  CHECK(color_near(p_norm, 255, 0, 255, 3), "Normal layer magenta");
  CHECK(color_near(p_mult, 0, 0, 255, 3), "Multiply(cyan, magenta) == pure blue");
  CHECK(color_near(p_scr, 153, 0, 153, 4), "Screen(red 0.6, blue 0.6) == (153, 0, 153)");
  CHECK(color_near(p_add, 102, 102, 0, 4), "PlusLighter(green 0.4, red 0.4) == (102, 102, 0)");
  CHECK(color_near(p_dark, 77, 51, 128, 4), "Darken takes per-channel min");
  CHECK(color_near(p_lite, 204, 179, 128, 4), "Lighten takes per-channel max");
  CHECK(color_near(p_ovl, 64, 191, 128, 5), "Overlay(0.25/0.75/0.5, 0.5)");
  CHECK(p_clr[0] == 0 && p_clr[1] == 0 && p_clr[2] == 0 && p_clr[3] == 0,
        "Clear mode erases backdrop to transparent (0,0,0,0)");
  CHECK(color_near(p_srcin, 230, 26, 26, 4), "SrcIn shows source where destination opaque");
  CHECK(color_near(p_dstin_in, 51, 102, 204, 4), "DstIn retains destination inside source mask");
  CHECK(p_dstin_out[3] == 0, "DstIn clears destination outside source mask");

  prism_session_diagnostics_t diag = {};
  prism_windows_host_stats_t st = {};
  CHECK_EQ_I32(static_cast<int32_t>(prism_windows_host_destroy(host, &diag, &st)), 0, "blend host clean");
  std::printf("  [ok] m03_blend_modes (%s, norm=(%u,%u,%u) mult=(%u,%u,%u) scr=(%u,%u,%u) add=(%u,%u,%u) clr_a=%u)\n",
              label, p_norm[0], p_norm[1], p_norm[2],
              p_mult[0], p_mult[1], p_mult[2],
              p_scr[0], p_scr[1], p_scr[2],
              p_add[0], p_add[1], p_add[2], p_clr[3]);
}

/* ---- Test 54: Cached ID2D1SolidColorBrush Reuse + DirectWrite System & CJK Locales (R-04 / D-06) ---- */

static void test_m03_solid_brush_cache_and_directwrite_locales(void) {
  g_tests_run += 1;

  prism_windows_host_config_t cfg = prism_windows_host_default_config(PRISM_APP_KIND_COUNTER);
  cfg.logical_width = 420.0;
  cfg.logical_height = 240.0;
  cfg.scale_factor = 1.0;
  cfg.requested_backend = PRISM_WINDOWS_BACKEND_D3D11_WARP;

  prism_windows_host_t *host = prism_windows_host_create(&cfg);
  CHECK(host != nullptr, "brush+locale host created");

  /* 1. Verify default DirectWrite locale is resolved from OS (non-empty) and usable */
  wchar_t def_loc[LOCALE_NAME_MAX_LENGTH] = {};
  int32_t def_len = prism_windows_host_get_text_locale(host, def_loc, LOCALE_NAME_MAX_LENGTH);
  CHECK(def_len > 0 && def_loc[0] != L'\0', "default DirectWrite locale resolved non-empty");
  CHECK_EQ_I32(prism_windows_host_render_frame(host), PRISM_OK, "frame 0 with default locale ok");
  wchar_t used_loc[LOCALE_NAME_MAX_LENGTH] = {};
  CHECK(prism_windows_host_get_last_used_text_locale(host, used_loc, LOCALE_NAME_MAX_LENGTH) > 0,
        "last used locale recorded on frame 0");
  CHECK(std::wcscmp(used_loc, def_loc) == 0, "CreateTextFormat used OS default locale (not hardcoded)");

  /* 2. Render 40 distinct-color solid ops in a single frame -> solid_brush_create_count MUST remain == 1 */
  win_wire_buf_t df;
  ww_begin_df(&df, 420.0, 240.0);
  int32_t ops = 0;
  for (int i = 0; i < 40; i++) {
    double x = 10.0 + static_cast<double>(i % 10) * 40.0;
    double y = 10.0 + static_cast<double>(i / 10) * 50.0;
    size_t s = df.len;
    ww_i32(&df, (i % 2 == 0) ? PRISM_LOCUS_OP_DRAW_RECT_FILL : PRISM_LOCUS_OP_DRAW_ROUNDED_RECT_FILL);
    ww_i32(&df, 0);
    if (i % 2 == 0) {
      ww_rect(&df, x, y, 30.0, 30.0);
    } else {
      ww_rrect(&df, x, y, 30.0, 30.0, 6.0);
    }
    ww_paint_solid(&df, static_cast<double>(i) / 40.0, 0.2, 1.0 - static_cast<double>(i) / 40.0, 1.0);
    ww_patch_i32(&df, s + 4, static_cast<int32_t>(df.len - s));
    ops += 1;
  }
  CHECK_EQ_I32(ww_rasterize_df(host, &df, ops), PRISM_OK, "40 solid ops rasterize ok");
  prism_windows_host_stats_t st1 = prism_windows_host_get_stats(host);
  CHECK_EQ_I32(st1.solid_brush_create_count, 1,
               "cached ID2D1SolidColorBrush created exactly ONCE across frame 0 + 40 multi-color solid ops");

  /* Device loss & recovery properly releases and recreates cached solid brush (total creates == 2, live == 1) */
  CHECK_EQ_I32(prism_windows_host_inject_device_removed(host), PRISM_OK, "inject device removed");
  CHECK_EQ_I32(prism_windows_host_global_solid_brush_live_count(), 0, "cached solid brush released on device loss");
  CHECK_EQ_I32(prism_windows_host_recover_device(host), PRISM_OK, "recover device ok");
  prism_windows_host_stats_t st2 = prism_windows_host_get_stats(host);
  CHECK_EQ_I32(st2.solid_brush_create_count, 2, "cached solid brush recreated once on recovery");
  CHECK_EQ_I32(st2.solid_brush_release_count, 1, "previous solid brush released cleanly");

  /* 3. DirectWrite CJK Locale switching (L"zh-CN", L"ja-JP") + restore default + pixel verification */
  prism_text_pool_t local_pool;
  prism_windows_text_engine_t local_eng;
  CHECK_EQ_I32(
      prism_text_pool_init(&local_pool, 1, prism_windows_text_destroy_callback, &local_eng),
      PRISM_OK,
      "local text pool init");
  CHECK_EQ_I32(prism_windows_text_engine_init(&local_eng, &local_pool), PRISM_OK, "local text engine init");

  const uint16_t u16_cjk[6] = {0x4E2DU, 0x6587U, 0x6D4BU, 0x8BD5U, 0x65E5U, 0x672CU}; /* 中文测试日本 */
  const uint16_t u16_font[8] = {'S', 'e', 'g', 'o', 'e', ' ', 'U', 'I'};
  prism_text_measure_params_t mp = {};
  mp.font_size = 18.0;
  mp.font_weight = 400;
  mp.font_style_tag = PRISM_FONT_STYLE_NORMAL;
  mp.wrap_mode_tag = PRISM_TEXT_WRAP_NO_WRAP;
  mp.avail_width_kind = PRISM_AVAIL_MAX_CONTENT;
  mp.line_height_kind = PRISM_LINE_HEIGHT_NORMAL;

  const wchar_t *cjk_locales[2] = {L"zh-CN", L"ja-JP"};
  for (int li = 0; li < 2; li++) {
    CHECK_EQ_I32(prism_windows_text_set_locale(&local_eng, cjk_locales[li]), PRISM_OK, "set CJK locale");
    wchar_t active_loc[LOCALE_NAME_MAX_LENGTH] = {};
    CHECK(prism_windows_text_get_locale(&local_eng, active_loc, LOCALE_NAME_MAX_LENGTH) > 0, "get locale");
    CHECK(std::wcscmp(active_loc, cjk_locales[li]) == 0, "active locale matches configured CJK locale");

    prism_text_measure_result_t mres = {};
    CHECK_EQ_I32(
        prism_windows_text_measure(&local_eng, u16_cjk, 6, u16_font, 8, &mp, &mres),
        PRISM_OK,
        "DirectWrite CJK measure ok");
    CHECK(mres.shaped_text_id >= PRISM_SHAPED_TEXT_ID_MIN, "valid CJK shaped_text_id");
    CHECK(mres.width > 30.0 && mres.height > 12.0, "CJK measured geometry positive");
    wchar_t last_loc[LOCALE_NAME_MAX_LENGTH] = {};
    CHECK(prism_windows_text_get_last_used_locale(&local_eng, last_loc, LOCALE_NAME_MAX_LENGTH) > 0,
          "get last used locale");
    CHECK(std::wcscmp(last_loc, cjk_locales[li]) == 0, "CreateTextFormat actually used configured CJK locale");

    CHECK_EQ_I32(prism_text_pool_release_layout(&local_pool, mres.shaped_text_id), PRISM_OK, "release CJK shaped");
  }

  /* Restore system default via nullptr on both engine and host */
  CHECK_EQ_I32(prism_windows_text_set_locale(&local_eng, nullptr), PRISM_OK, "restore default locale on engine");
  wchar_t restored_loc[LOCALE_NAME_MAX_LENGTH] = {};
  CHECK(prism_windows_text_get_locale(&local_eng, restored_loc, LOCALE_NAME_MAX_LENGTH) > 0, "get restored locale");
  CHECK(std::wcscmp(restored_loc, def_loc) == 0, "restored locale matches OS default");

  /* Also verify host-level locale switch + real Direct2D CJK pixel rendering on workspace */
  CHECK_EQ_I32(prism_windows_host_set_text_locale(host, L"zh-CN"), PRISM_OK, "host set zh-CN");
  CHECK_EQ_I32(prism_windows_host_get_text_locale(host, restored_loc, LOCALE_NAME_MAX_LENGTH), 5, "host locale len == 5");
  CHECK(std::wcscmp(restored_loc, L"zh-CN") == 0, "host locale == zh-CN");
  CHECK_EQ_I32(prism_windows_host_set_text_locale(host, L""), PRISM_OK, "host restore default via empty string");
  CHECK(prism_windows_host_get_text_locale(host, restored_loc, LOCALE_NAME_MAX_LENGTH) > 0 &&
            std::wcscmp(restored_loc, def_loc) == 0,
        "host empty string restored OS default locale");

  /* Real Direct2D offscreen pixel rasterization & readback under L"zh-CN" and L"ja-JP" */
  int32_t zh_dark_px = 0;
  int32_t ja_dark_px = 0;
  {
    prism_windows_host_config_t ws_cfg = prism_windows_host_default_config(PRISM_APP_KIND_WORKSPACE);
    ws_cfg.logical_width = 960.0;
    ws_cfg.logical_height = 640.0;
    ws_cfg.scale_factor = 1.0;
    ws_cfg.requested_backend = PRISM_WINDOWS_BACKEND_D3D11_WARP;
    prism_windows_host_t *ws = prism_windows_host_create(&ws_cfg);
    CHECK(ws != nullptr, "CJK pixel workspace host created");
    CHECK_EQ_I32(prism_windows_host_render_frame(ws), PRISM_OK, "CJK ws frame 0 ok");
    CHECK_EQ_I32(
        prism_windows_host_send_workspace_action(ws, PRISM_WORKSPACE_ACTION_FOCUS_EDITOR, 0, 0),
        PRISM_OK,
        "focus editor for CJK locale pixel draw");

    int32_t wpw = 0, wph = 0;
    prism_windows_host_get_physical_size(ws, &wpw, &wph);
    std::vector<uint8_t> wfb(static_cast<size_t>(wpw) * static_cast<size_t>(wph) * 4U);

    const uint16_t u16_zh[4] = {0x4E2DU, 0x6587U, 0x6D4BU, 0x8BD5U};                   /* 中文测试 */
    const uint16_t u16_ja[6] = {0x65E5U, 0x672CU, 0x8A9EU, 0x30C6U, 0x30B9U, 0x30C8U}; /* 日本語テスト */
    const struct {
      const wchar_t *loc;
      const uint16_t *text;
      int32_t len;
    } cjk_draw_cases[2] = {
        {L"zh-CN", u16_zh, 4},
        {L"ja-JP", u16_ja, 6},
    };

    for (int ci = 0; ci < 2; ci++) {
      CHECK_EQ_I32(prism_windows_host_set_text_locale(ws, cjk_draw_cases[ci].loc), PRISM_OK, "ws set CJK locale");
      CHECK_EQ_I32(prism_windows_host_send_win32_key_down(ws, 'A', PRISM_MODIFIER_CTRL, 0), PRISM_OK, "Ctrl+A");
      CHECK_EQ_I32(prism_windows_host_send_win32_key_down(ws, VK_BACK, 0, 0), PRISM_OK, "VK_BACK");
      for (int32_t k = 0; k < cjk_draw_cases[ci].len; k++) {
        CHECK_EQ_I32(prism_windows_host_send_win32_char(ws, cjk_draw_cases[ci].text[k], 0), PRISM_OK, "WM_CHAR CJK");
      }
      wchar_t ws_used[LOCALE_NAME_MAX_LENGTH] = {};
      CHECK(prism_windows_host_get_last_used_text_locale(ws, ws_used, LOCALE_NAME_MAX_LENGTH) > 0,
            "ws recorded last used CJK locale");
      CHECK(std::wcscmp(ws_used, cjk_draw_cases[ci].loc) == 0,
            "ws CreateTextFormat used active CJK locale for rendered editor text");

      prism_ime_rect_result_t r_cjk = {};
      CHECK_EQ_I32(
          prism_windows_host_query_ime_rect_for_range(ws, 0, cjk_draw_cases[ci].len, &r_cjk),
          PRISM_OK,
          "query CJK text world rect");
      CHECK(r_cjk.valid && r_cjk.world_rect.width > 16.0 && r_cjk.world_rect.height > 8.0,
            "CJK rendered text world rect positive");
      CHECK_EQ_I32(prism_windows_host_read_pixels(ws, wfb.data(), wfb.size()), PRISM_OK, "read CJK pixels");
      int32_t rx0 = static_cast<int32_t>(std::floor(r_cjk.world_rect.x)) - 2;
      int32_t ry0 = static_cast<int32_t>(std::floor(r_cjk.world_rect.y)) - 2;
      int32_t rx1 = static_cast<int32_t>(std::ceil(r_cjk.world_rect.x + r_cjk.world_rect.width)) + 2;
      int32_t ry1 = static_cast<int32_t>(std::ceil(r_cjk.world_rect.y + r_cjk.world_rect.height)) + 2;
      int32_t dark_px = count_dark_pixels(wfb.data(), wpw, wph, rx0, ry0, rx1, ry1);
      CHECK(dark_px > 20, "Direct2D rasterized visible non-background CJK glyph pixels under configured locale");
      if (ci == 0) zh_dark_px = dark_px;
      else ja_dark_px = dark_px;
    }

    prism_session_diagnostics_t ws_diag = {};
    prism_windows_host_stats_t ws_st = {};
    CHECK_EQ_I32(static_cast<int32_t>(prism_windows_host_destroy(ws, &ws_diag, &ws_st)), 0, "CJK ws clean");
    CHECK_EQ_I32(ws_st.dw_live_count, 0, "CJK ws dw_live == 0");
    CHECK_EQ_I32(ws_st.dw_nonzero_final_release_count, 0, "CJK ws dw_nonzero_final_release == 0");
    CHECK_EQ_I32(ws_st.solid_brush_create_count, ws_st.solid_brush_release_count, "CJK ws brush balanced");
  }

  CHECK_EQ_I32(static_cast<int32_t>(prism_text_pool_deinit(&local_pool)), 0, "local text pool leaked 0");
  CHECK_EQ_I32(local_eng.stats.dw_live_count, 0, "local engine dw_live == 0");
  CHECK_EQ_I32(local_eng.stats.dw_nonzero_final_release_count, 0, "local engine dw_nonzero_final_release == 0");
  prism_windows_text_engine_deinit(&local_eng);

  prism_session_diagnostics_t diag = {};
  prism_windows_host_stats_t final_st = {};
  CHECK_EQ_I32(static_cast<int32_t>(prism_windows_host_destroy(host, &diag, &final_st)), 0, "brush+locale host clean");
  CHECK_EQ_I32(final_st.solid_brush_create_count, final_st.solid_brush_release_count,
               "solid brush creates == releases");
  CHECK_EQ_I32(prism_windows_host_global_solid_brush_live_count(), 0, "global solid_brush_live == 0");
  CHECK_EQ_I32(final_st.dw_live_count, 0, "host dw_live == 0");
  CHECK_EQ_I32(final_st.dw_nonzero_final_release_count, 0, "host dw_nonzero_final_release == 0");
  std::printf("  [ok] m03_solid_brush_cache_and_directwrite_locales (creates=%d releases=%d default_loc=%ls zh_px=%d ja_px=%d dw_live=0)\n",
              final_st.solid_brush_create_count,
              final_st.solid_brush_release_count,
              def_loc,
              zh_dark_px,
              ja_dark_px);
}

/* ---- Test 55-56 (DEF-02 Regression): Nested BlendMode/Opacity Realloc & Unbalanced Clip Unwind ---- */

static void test_m03_def02_nested_blend_layers_and_unbalanced_clips(
    prism_windows_backend_t backend,
    const char *label) {
  g_tests_run += 1;

  prism_windows_host_config_t cfg = prism_windows_host_default_config(PRISM_APP_KIND_COUNTER);
  cfg.logical_width = 360.0;
  cfg.logical_height = 140.0;
  cfg.scale_factor = 1.0;
  cfg.requested_backend = backend;

  prism_windows_host_t *host = prism_windows_host_create(&cfg);
  CHECK(host != nullptr, "DEF-02 nested blend host created");

  int32_t pw = 0, ph = 0;
  prism_windows_host_get_physical_size(host, &pw, &ph);
  std::vector<uint8_t> fb(static_cast<size_t>(pw) * static_cast<size_t>(ph) * 4U);

  /*
   * Frame 1:
   * - Case A (x=20..80, y=20..80): Cyan backdrop + PushOpacityLayer(Multiply) -> PushOpacityLayer(Normal, a=0.5)
   *   -> DrawRectFill(Magenta) -> Pop -> Pop.
   *   Outer Multiply draws ZERO solid ops before inner Normal push, forcing opacity_stack reallocation while
   *   outer layer_solid_brush == nullptr (exact 5772aab DEF-02 UAF + COM leak trigger).
   *   Expected: 0.5*(0,1,1) + 0.5*(0,0,1) = (0, 128, 255).
   * - Case B (x=100..160, y=20..80): DarkRed(0.6,0,0) backdrop + PushOpacityLayer(Screen) -> DrawRectFill(Cyan on left)
   *   -> PushOpacityLayer(Multiply) -> 3x PushOpacityLayer(Normal, a=1.0) [depth=5, multiple reallocs]
   *   -> DrawRectFill(Magenta on left) -> 3x Pop -> Pop(Multiply)
   *   -> DrawRectFill(Green on right, outer continuation restoring parent_blend_idx) -> Pop(Screen).
   *   Expected left=(153, 0, 204), right=(153, 153, 0).
   * - Case C (x=180..240, y=20..80): Cyan backdrop + PushOpacityLayer(Multiply) -> PushClipRect(190,30,40,40)
   *   -> DrawRectFill(180,20,60,60, Magenta) -> PopOpacityLayer (INTENTIONALLY missing PopClip!).
   *   Expected clipped interior (210,50)=(0, 0, 255), unclipped exterior (183,23)=(0, 255, 255).
   */
  win_wire_buf_t df;
  ww_begin_df(&df, 360.0, 140.0);
  int32_t ops = 0;

  /* Case A */
  {
    size_t s = df.len;
    ww_i32(&df, PRISM_LOCUS_OP_DRAW_RECT_FILL);
    ww_i32(&df, 0);
    ww_rect(&df, 20.0, 20.0, 60.0, 60.0);
    ww_paint_solid(&df, 0.0, 1.0, 1.0, 1.0);
    ww_patch_i32(&df, s + 4, static_cast<int32_t>(df.len - s));
    ops += 1;

    s = df.len;
    ww_i32(&df, PRISM_LOCUS_OP_PUSH_OPACITY_LAYER);
    ww_i32(&df, 0);
    ww_f64(&df, 1.0);
    ww_rect(&df, 20.0, 20.0, 60.0, 60.0);
    ww_i32(&df, PRISM_BLEND_MODE_MULTIPLY);
    ww_i32(&df, 0);
    ww_patch_i32(&df, s + 4, static_cast<int32_t>(df.len - s));
    ops += 1;

    s = df.len;
    ww_i32(&df, PRISM_LOCUS_OP_PUSH_OPACITY_LAYER);
    ww_i32(&df, 0);
    ww_f64(&df, 0.5);
    ww_rect(&df, 20.0, 20.0, 60.0, 60.0);
    ww_i32(&df, PRISM_BLEND_MODE_NORMAL);
    ww_i32(&df, 0);
    ww_patch_i32(&df, s + 4, static_cast<int32_t>(df.len - s));
    ops += 1;

    s = df.len;
    ww_i32(&df, PRISM_LOCUS_OP_DRAW_RECT_FILL);
    ww_i32(&df, 0);
    ww_rect(&df, 20.0, 20.0, 60.0, 60.0);
    ww_paint_solid(&df, 1.0, 0.0, 1.0, 1.0);
    ww_patch_i32(&df, s + 4, static_cast<int32_t>(df.len - s));
    ops += 1;

    ww_i32(&df, PRISM_LOCUS_OP_POP_OPACITY_LAYER); ww_i32(&df, 8); ops += 1;
    ww_i32(&df, PRISM_LOCUS_OP_POP_OPACITY_LAYER); ww_i32(&df, 8); ops += 1;
  }

  /* Case B */
  {
    size_t s = df.len;
    ww_i32(&df, PRISM_LOCUS_OP_DRAW_RECT_FILL);
    ww_i32(&df, 0);
    ww_rect(&df, 100.0, 20.0, 60.0, 60.0);
    ww_paint_solid(&df, 0.6, 0.0, 0.0, 1.0);
    ww_patch_i32(&df, s + 4, static_cast<int32_t>(df.len - s));
    ops += 1;

    s = df.len;
    ww_i32(&df, PRISM_LOCUS_OP_PUSH_OPACITY_LAYER);
    ww_i32(&df, 0);
    ww_f64(&df, 1.0);
    ww_rect(&df, 100.0, 20.0, 60.0, 60.0);
    ww_i32(&df, PRISM_BLEND_MODE_SCREEN);
    ww_i32(&df, 0);
    ww_patch_i32(&df, s + 4, static_cast<int32_t>(df.len - s));
    ops += 1;

    s = df.len;
    ww_i32(&df, PRISM_LOCUS_OP_DRAW_RECT_FILL);
    ww_i32(&df, 0);
    ww_rect(&df, 100.0, 20.0, 30.0, 60.0);
    ww_paint_solid(&df, 0.0, 0.8, 0.8, 1.0);
    ww_patch_i32(&df, s + 4, static_cast<int32_t>(df.len - s));
    ops += 1;

    s = df.len;
    ww_i32(&df, PRISM_LOCUS_OP_PUSH_OPACITY_LAYER);
    ww_i32(&df, 0);
    ww_f64(&df, 1.0);
    ww_rect(&df, 100.0, 20.0, 30.0, 60.0);
    ww_i32(&df, PRISM_BLEND_MODE_MULTIPLY);
    ww_i32(&df, 0);
    ww_patch_i32(&df, s + 4, static_cast<int32_t>(df.len - s));
    ops += 1;

    /* Push 3 extra Normal layers (total opacity_stack depth = 5) to force multiple reallocations */
    for (int d = 0; d < 3; d++) {
      s = df.len;
      ww_i32(&df, PRISM_LOCUS_OP_PUSH_OPACITY_LAYER);
      ww_i32(&df, 0);
      ww_f64(&df, 1.0);
      ww_rect(&df, 100.0, 20.0, 30.0, 60.0);
      ww_i32(&df, PRISM_BLEND_MODE_NORMAL);
      ww_i32(&df, 0);
      ww_patch_i32(&df, s + 4, static_cast<int32_t>(df.len - s));
      ops += 1;
    }

    s = df.len;
    ww_i32(&df, PRISM_LOCUS_OP_DRAW_RECT_FILL);
    ww_i32(&df, 0);
    ww_rect(&df, 100.0, 20.0, 30.0, 60.0);
    ww_paint_solid(&df, 1.0, 0.0, 1.0, 1.0);
    ww_patch_i32(&df, s + 4, static_cast<int32_t>(df.len - s));
    ops += 1;

    for (int d = 0; d < 3; d++) {
      ww_i32(&df, PRISM_LOCUS_OP_POP_OPACITY_LAYER); ww_i32(&df, 8); ops += 1;
    }
    ww_i32(&df, PRISM_LOCUS_OP_POP_OPACITY_LAYER); ww_i32(&df, 8); ops += 1; /* Pop Multiply */

    /* Outer continuation draw on right half after inner blend pop */
    s = df.len;
    ww_i32(&df, PRISM_LOCUS_OP_DRAW_RECT_FILL);
    ww_i32(&df, 0);
    ww_rect(&df, 130.0, 20.0, 30.0, 60.0);
    ww_paint_solid(&df, 0.0, 0.6, 0.0, 1.0);
    ww_patch_i32(&df, s + 4, static_cast<int32_t>(df.len - s));
    ops += 1;

    ww_i32(&df, PRISM_LOCUS_OP_POP_OPACITY_LAYER); ww_i32(&df, 8); ops += 1; /* Pop Screen */
  }

  /* Frame 1 (Cases A + B): strictly wire-valid nested BlendMode+Normal and BlendMode+BlendMode */
  CHECK_EQ_I32(ww_rasterize_df(host, &df, ops), PRISM_OK, "DEF-02 nested blend Frame 1 rasterize ok");
  CHECK_EQ_I32(prism_windows_host_read_pixels(host, fb.data(), fb.size()), PRISM_OK, "read DEF-02 Frame 1 fb");

  uint8_t pa[4], pb_l[4], pb_r[4], pc_in[4], pc_out[4];
  sample_pixel(fb.data(), pw, ph, 50, 50, pa);
  sample_pixel(fb.data(), pw, ph, 115, 50, pb_l);
  sample_pixel(fb.data(), pw, ph, 145, 50, pb_r);

  CHECK(color_near(pa, 0, 128, 255, 6), "DEF-02 Case A: Multiply(Cyan, Normal(0.5, Magenta)) == (0,128,255)");
  CHECK(color_near(pb_l, 153, 0, 204, 6), "DEF-02 Case B left: Screen(0.6R, Multiply(0.8C, M)) == (153,0,204)");
  CHECK(color_near(pb_r, 153, 153, 0, 6), "DEF-02 Case B right: outer continuation Screen(0.6R, 0.6G) == (153,153,0)");

  /* Frame 2 (Case C): Unbalanced PushClipRect inside offscreen Multiply layer (missing PopClip before PopOpacityLayer).
   * First verify the strict wire decoder rejects it with PRISM_ERR_UNBALANCED_STACK, then invoke
   * rasterize_commit_to_backing directly to verify PopOpacityLayer unwinds layer_dc clips BEFORE
   * destroying layer_dc (preventing UAF on layer_dc) while preserving exact clipped Multiply output. */
  win_wire_buf_t df_c;
  ww_begin_df_rect(&df_c, 180.0, 20.0, 60.0, 60.0);
  int32_t ops_c = 0;
  {
    size_t s = df_c.len;
    ww_i32(&df_c, PRISM_LOCUS_OP_DRAW_RECT_FILL);
    ww_i32(&df_c, 0);
    ww_rect(&df_c, 180.0, 20.0, 60.0, 60.0);
    ww_paint_solid(&df_c, 0.0, 1.0, 1.0, 1.0);
    ww_patch_i32(&df_c, s + 4, static_cast<int32_t>(df_c.len - s));
    ops_c += 1;

    s = df_c.len;
    ww_i32(&df_c, PRISM_LOCUS_OP_PUSH_OPACITY_LAYER);
    ww_i32(&df_c, 0);
    ww_f64(&df_c, 1.0);
    ww_rect(&df_c, 180.0, 20.0, 60.0, 60.0);
    ww_i32(&df_c, PRISM_BLEND_MODE_MULTIPLY);
    ww_i32(&df_c, 0);
    ww_patch_i32(&df_c, s + 4, static_cast<int32_t>(df_c.len - s));
    ops_c += 1;

    s = df_c.len;
    ww_i32(&df_c, PRISM_LOCUS_OP_PUSH_CLIP_RECT);
    ww_i32(&df_c, 0);
    ww_rect(&df_c, 190.0, 30.0, 40.0, 40.0);
    ww_patch_i32(&df_c, s + 4, static_cast<int32_t>(df_c.len - s));
    ops_c += 1;

    s = df_c.len;
    ww_i32(&df_c, PRISM_LOCUS_OP_DRAW_RECT_FILL);
    ww_i32(&df_c, 0);
    ww_rect(&df_c, 180.0, 20.0, 60.0, 60.0);
    ww_paint_solid(&df_c, 1.0, 0.0, 1.0, 1.0);
    ww_patch_i32(&df_c, s + 4, static_cast<int32_t>(df_c.len - s));
    ops_c += 1;

    /* Deliberately omit PopClip before PopOpacityLayer! */
    ww_i32(&df_c, PRISM_LOCUS_OP_POP_OPACITY_LAYER); ww_i32(&df_c, 8); ops_c += 1;
  }
  CHECK_EQ_I32(ww_rasterize_df(host, &df_c, ops_c), PRISM_ERR_UNBALANCED_STACK,
               "DEF-02 Case C wire decoder rejects unbalanced clip inside blend layer");
  prism_frame_commit_view_t raw_c_view = {};
  raw_c_view.raw_bytes = df_c.data;
  raw_c_view.raw_len = df_c.len;
  raw_c_view.frame_seq = 2;
  raw_c_view.flags = PRISM_FRAME_FLAG_HAS_DAMAGE | PRISM_FRAME_FLAG_HAS_OPS;
  raw_c_view.display_frame_bytes = df_c.data;
  raw_c_view.display_frame_len = static_cast<int32_t>(df_c.len);
  raw_c_view.damage_count = 1;
  raw_c_view.command_count = ops_c;
  CHECK_EQ_I32(prism_windows_host_rasterize_commit_for_test(host, &raw_c_view), PRISM_OK,
               "DEF-02 Case C direct rasterize unwinds layer_dc clips before PopOpacityLayer");
  CHECK_EQ_I32(prism_windows_host_read_pixels(host, fb.data(), fb.size()), PRISM_OK, "read DEF-02 Frame 2 fb");
  sample_pixel(fb.data(), pw, ph, 210, 50, pc_in);
  sample_pixel(fb.data(), pw, ph, 183, 23, pc_out);
  CHECK(color_near(pc_in, 0, 0, 255, 4), "DEF-02 Case C clipped interior: Multiply(Cyan, Magenta) == Blue");
  CHECK(color_near(pc_out, 0, 255, 255, 4), "DEF-02 Case C outside clip: backdrop Cyan untouched");

  /* Frame 3 (Case D): Unbalanced PushOpacityLayer(Multiply) + PushClipRect left open at EOF.
   * First verify the strict wire decoder rejects unclosed stacks with PRISM_ERR_UNBALANCED_STACK,
   * then feed the raw view directly into rasterize_commit_to_backing to exercise EOF defensive unwind. */
  win_wire_buf_t df_unbal;
  ww_begin_df_rect(&df_unbal, 260.0, 20.0, 60.0, 60.0);
  int32_t ops2 = 0;
  {
    size_t s = df_unbal.len;
    ww_i32(&df_unbal, PRISM_LOCUS_OP_PUSH_OPACITY_LAYER);
    ww_i32(&df_unbal, 0);
    ww_f64(&df_unbal, 1.0);
    ww_rect(&df_unbal, 260.0, 20.0, 60.0, 60.0);
    ww_i32(&df_unbal, PRISM_BLEND_MODE_MULTIPLY);
    ww_i32(&df_unbal, 0);
    ww_patch_i32(&df_unbal, s + 4, static_cast<int32_t>(df_unbal.len - s));
    ops2 += 1;

    s = df_unbal.len;
    ww_i32(&df_unbal, PRISM_LOCUS_OP_PUSH_CLIP_RECT);
    ww_i32(&df_unbal, 0);
    ww_rect(&df_unbal, 270.0, 30.0, 40.0, 40.0);
    ww_patch_i32(&df_unbal, s + 4, static_cast<int32_t>(df_unbal.len - s));
    ops2 += 1;

    s = df_unbal.len;
    ww_i32(&df_unbal, PRISM_LOCUS_OP_DRAW_RECT_FILL);
    ww_i32(&df_unbal, 0);
    ww_rect(&df_unbal, 260.0, 20.0, 60.0, 60.0);
    ww_paint_solid(&df_unbal, 0.5, 0.5, 0.5, 1.0);
    ww_patch_i32(&df_unbal, s + 4, static_cast<int32_t>(df_unbal.len - s));
    ops2 += 1;
    /* Intentionally omit BOTH PopClip and PopOpacityLayer! */
  }
  CHECK_EQ_I32(ww_rasterize_df(host, &df_unbal, ops2), PRISM_ERR_UNBALANCED_STACK,
               "DEF-02 Case D wire decoder rejects unclosed stacks");
  prism_frame_commit_view_t raw_unbal_view = {};
  raw_unbal_view.raw_bytes = df_unbal.data;
  raw_unbal_view.raw_len = df_unbal.len;
  raw_unbal_view.frame_seq = 3;
  raw_unbal_view.flags = PRISM_FRAME_FLAG_HAS_DAMAGE | PRISM_FRAME_FLAG_HAS_OPS;
  raw_unbal_view.display_frame_bytes = df_unbal.data;
  raw_unbal_view.display_frame_len = static_cast<int32_t>(df_unbal.len);
  raw_unbal_view.damage_count = 1;
  raw_unbal_view.command_count = ops2;
  CHECK_EQ_I32(prism_windows_host_rasterize_commit_for_test(host, &raw_unbal_view), PRISM_OK,
               "DEF-02 Case D direct EOF defensive unwind ok");

  prism_session_diagnostics_t diag = {};
  prism_windows_host_stats_t final_st = {};
  CHECK_EQ_I32(static_cast<int32_t>(prism_windows_host_destroy(host, &diag, &final_st)), 0, "DEF-02 host clean");
  CHECK_EQ_I32(final_st.solid_brush_create_count, final_st.solid_brush_release_count,
               "DEF-02 all solid brushes (main + nested offscreen layers) balanced");
  CHECK_EQ_I32(prism_windows_host_global_solid_brush_live_count(), 0,
               "DEF-02 global solid_brush_live == 0 (zero leaked offscreen brushes)");
  std::printf("  [ok] m03_def02_nested_blend_unbalanced_clips (%s, a=(%u,%u,%u) b_l=(%u,%u,%u) b_r=(%u,%u,%u) brushes=%d/%d live=0)\n",
              label, pa[0], pa[1], pa[2], pb_l[0], pb_l[1], pb_l[2], pb_r[0], pb_r[1], pb_r[2],
              final_st.solid_brush_create_count, final_st.solid_brush_release_count);
}

/* ---- M-03.1 Dual-mode Onscreen Win32 Shell, DXGI Flip-Model / GDI Fallback, Middle/X-Buttons, VSync 100->1 & SetTimer ---- */

static void test_m03_windows_onscreen_shell_minmax_dark_mode_and_dxgi_present(void) {
  g_tests_run += 1;

  prism_windows_host_config_t cfg = prism_windows_host_onscreen_config(PRISM_APP_KIND_COUNTER);
  cfg.logical_width = 400.0;
  cfg.logical_height = 300.0;
  cfg.scale_factor = 1.0;
  cfg.requested_backend = PRISM_WINDOWS_BACKEND_AUTO;
  cfg.appearance = PRISM_WINDOWS_APPEARANCE_DARK;
  cfg.vsync_coalescing = 0;
  cfg.title_utf8 = "Prism Win32 Shell";
  cfg.min_logical_width = 260.0;
  cfg.min_logical_height = 180.0;
  cfg.max_logical_width = 640.0;
  cfg.max_logical_height = 480.0;
  cfg.caret_blink_interval_ms = 0;

  prism_windows_host_t *host = prism_windows_host_create(&cfg);
  CHECK(host != nullptr, "onscreen Windows host created");

  HWND hwnd = prism_windows_host_get_hwnd(host);
  CHECK(hwnd != nullptr, "onscreen HWND created");
  DWORD style = static_cast<DWORD>(GetWindowLongPtrW(hwnd, GWL_STYLE));
  CHECK((style & WS_VISIBLE) != 0, "onscreen HWND has WS_VISIBLE style");
  CHECK((style & WS_OVERLAPPEDWINDOW) == WS_OVERLAPPEDWINDOW, "onscreen HWND has WS_OVERLAPPEDWINDOW style");
  CHECK(IsWindowVisible(hwnd) != FALSE, "IsWindowVisible(hwnd) == TRUE");

  prism_windows_host_stats_t st = prism_windows_host_get_stats(host);
  CHECK_EQ_I32(static_cast<int32_t>(st.window_mode),
               static_cast<int32_t>(PRISM_WINDOWS_WINDOW_MODE_ONSCREEN),
               "window_mode == ONSCREEN");
  CHECK_EQ_I32(st.hwnd_is_visible, 1, "stats.hwnd_is_visible == 1");
  CHECK_EQ_I32(static_cast<int32_t>(st.active_appearance),
               static_cast<int32_t>(PRISM_WINDOWS_APPEARANCE_DARK),
               "initial appearance is DARK");
  if (st.dwm_dark_mode_applied == 1) {
    CHECK_EQ_I32(st.dwm_dark_mode_value, 1, "DWMWA_USE_IMMERSIVE_DARK_MODE value == 1");
  }

  /* Title get/set UTF-8 roundtrip */
  char title_buf[128];
  std::memset(title_buf, 0, sizeof(title_buf));
  CHECK_EQ_I32(prism_windows_host_get_title(host, title_buf, sizeof(title_buf)), PRISM_OK, "get initial title");
  CHECK(std::strcmp(title_buf, "Prism Win32 Shell") == 0, "initial title matches");
  CHECK_EQ_I32(prism_windows_host_set_title(host, "Prism Updated — Win32"), PRISM_OK, "set UTF-8 title");
  CHECK_EQ_I32(prism_windows_host_get_title(host, title_buf, sizeof(title_buf)), PRISM_OK, "get updated title");
  CHECK(std::strcmp(title_buf, "Prism Updated — Win32") == 0, "updated UTF-8 title matches");
  CHECK_EQ_I32(prism_windows_host_get_title(host, title_buf, 4), PRISM_ERR_BUFFER_TOO_SMALL, "small title buffer rejected");

  /* Appearance transitions & invalid value rejection */
  CHECK_EQ_I32(prism_windows_host_set_appearance(host, PRISM_WINDOWS_APPEARANCE_LIGHT), PRISM_OK, "set LIGHT appearance");
  st = prism_windows_host_get_stats(host);
  CHECK_EQ_I32(static_cast<int32_t>(st.active_appearance),
               static_cast<int32_t>(PRISM_WINDOWS_APPEARANCE_LIGHT),
               "appearance switched to LIGHT");
  if (st.dwm_dark_mode_applied == 1) {
    CHECK_EQ_I32(st.dwm_dark_mode_value, 0, "DWMWA_USE_IMMERSIVE_DARK_MODE value == 0 for LIGHT");
  }
  CHECK_EQ_I32(prism_windows_host_set_appearance(host, PRISM_WINDOWS_APPEARANCE_SYSTEM), PRISM_OK, "set SYSTEM appearance");
  CHECK_EQ_I32(prism_windows_host_set_appearance(host, PRISM_WINDOWS_APPEARANCE_DARK), PRISM_OK, "restore DARK appearance");
  CHECK_EQ_I32(
      prism_windows_host_set_appearance(host, static_cast<prism_windows_appearance_t>(99)),
      PRISM_ERR_INVALID_ARG,
      "invalid appearance rejected");

  /* Size constraints & WM_GETMINMAXINFO DPI scaling verification */
  double min_w = 0.0, min_h = 0.0, max_w = 0.0, max_h = 0.0;
  CHECK_EQ_I32(prism_windows_host_get_size_constraints(host, &min_w, &min_h, &max_w, &max_h), PRISM_OK, "get size constraints");
  CHECK(std::fabs(min_w - 260.0) < 1e-6 && std::fabs(min_h - 180.0) < 1e-6 &&
            std::fabs(max_w - 640.0) < 1e-6 && std::fabs(max_h - 480.0) < 1e-6,
        "size constraints match configured values");
  CHECK_EQ_I32(
      prism_windows_host_set_size_constraints(host, -5.0, 100.0, 500.0, 500.0),
      PRISM_ERR_INVALID_ARG,
      "negative size constraint rejected");
  CHECK_EQ_I32(
      prism_windows_host_set_size_constraints(host, 500.0, 400.0, 300.0, 200.0),
      PRISM_OK,
      "min>max sanitized cleanly");
  CHECK_EQ_I32(prism_windows_host_get_size_constraints(host, &min_w, &min_h, &max_w, &max_h), PRISM_OK, "get sanitized constraints");
  CHECK(std::fabs(max_w - 500.0) < 1e-6 && std::fabs(max_h - 400.0) < 1e-6, "min>max clamped max to min");
  CHECK_EQ_I32(
      prism_windows_host_set_size_constraints(host, 260.0, 180.0, 640.0, 480.0),
      PRISM_OK,
      "restore test size constraints");

  RECT win_rc = {}, cli_rc = {};
  CHECK(GetWindowRect(hwnd, &win_rc) && GetClientRect(hwnd, &cli_rc), "query window & client rects");
  int nc_w = static_cast<int>((win_rc.right - win_rc.left) - (cli_rc.right - cli_rc.left));
  int nc_h = static_cast<int>((win_rc.bottom - win_rc.top) - (cli_rc.bottom - cli_rc.top));
  MINMAXINFO mmi = {};
  (void)SendMessageW(hwnd, WM_GETMINMAXINFO, 0, reinterpret_cast<LPARAM>(&mmi));
  CHECK_EQ_I32(static_cast<int32_t>(mmi.ptMinTrackSize.x), 260 + nc_w, "WM_GETMINMAXINFO min.x @1x");
  CHECK_EQ_I32(static_cast<int32_t>(mmi.ptMinTrackSize.y), 180 + nc_h, "WM_GETMINMAXINFO min.y @1x");
  CHECK_EQ_I32(static_cast<int32_t>(mmi.ptMaxTrackSize.x), 640 + nc_w, "WM_GETMINMAXINFO max.x @1x");
  CHECK_EQ_I32(static_cast<int32_t>(mmi.ptMaxTrackSize.y), 480 + nc_h, "WM_GETMINMAXINFO max.y @1x");

  /* Frame 0 (full present) & Frame 1 (incremental dirty-rect Present1) */
  CHECK_EQ_I32(prism_windows_host_render_frame(host), PRISM_OK, "onscreen render frame 0");
  st = prism_windows_host_get_stats(host);
  if (st.dxgi_swapchain_active == 1) {
    CHECK_EQ_I32(st.dxgi_swapchain_live_count, 1, "dxgi swapchain live == 1");
    CHECK_EQ_I32(st.dxgi_present_frames, 1, "frame 0 DXGI Present1 count == 1");
    CHECK_EQ_I32(st.dxgi_present_full_frames, 1, "frame 0 used full Present1 (DirtyRectsCount == 0)");
    CHECK_EQ_I32(st.dxgi_present_dirty_rect_frames, 0, "frame 0 dirty-rect presents == 0");
  } else {
    CHECK(st.gdi_present_frames >= 1, "GDI fallback presented frame 0");
  }

  /* Hover inside Increment button (16..176, 56..96) -> incremental dirty-rect Present1 */
  CHECK_EQ_I32(prism_windows_host_send_win32_mouse_move(host, 80.0, 76.0, 0), PRISM_OK, "hover button for incremental frame");
  st = prism_windows_host_get_stats(host);
  if (st.dxgi_swapchain_active == 1) {
    CHECK_EQ_I32(st.dxgi_present_frames, 2, "frame 1 DXGI Present1 count == 2");
    CHECK_EQ_I32(st.dxgi_present_dirty_rect_frames, 1, "frame 1 used dirty-rect Present1");
    CHECK(st.dxgi_last_present_dirty_rects >= 1, "frame 1 passed >= 1 dirty RECT");
  }

  /* Live Resize clamps below min (100,80 -> 260,180) and above max (1200,900 -> 640,480) */
  CHECK_EQ_I32(prism_windows_host_begin_live_resize(host), PRISM_OK, "begin live resize");
  CHECK_EQ_I32(prism_windows_host_live_resize_to(host, 100.0, 80.0), PRISM_OK, "live resize below min");
  int32_t pw = 0, ph = 0;
  prism_windows_host_get_physical_size(host, &pw, &ph);
  CHECK_EQ_I32(pw, 260, "below-min width clamped to 260");
  CHECK_EQ_I32(ph, 180, "below-min height clamped to 180");

  CHECK_EQ_I32(prism_windows_host_live_resize_to(host, 1200.0, 900.0), PRISM_OK, "live resize above max");
  prism_windows_host_get_physical_size(host, &pw, &ph);
  CHECK_EQ_I32(pw, 640, "above-max width clamped to 640");
  CHECK_EQ_I32(ph, 480, "above-max height clamped to 480");
  CHECK_EQ_I32(prism_windows_host_end_live_resize(host), PRISM_OK, "end live resize");

  st = prism_windows_host_get_stats(host);
  CHECK(st.live_resize_sync_frames >= 2, "live resize synchronously rendered >= 2 frames");
  if (st.dxgi_swapchain_active == 1) {
    CHECK(st.dxgi_resize_buffers_count >= 2, "DXGI ResizeBuffers called on live resizes");
    CHECK(st.dxgi_present_full_frames >= 3, "first Present1 after each ResizeBuffers used full present");
  }

  /* Verify WM_GETMINMAXINFO rescales accurately after DPI change to 1.5x */
  CHECK_EQ_I32(prism_windows_host_trigger_dpi_changed(host, 1.5), PRISM_OK, "DPI change to 1.5x");
  RECT win_rc2 = {}, cli_rc2 = {};
  CHECK(GetWindowRect(hwnd, &win_rc2) && GetClientRect(hwnd, &cli_rc2), "query rects @1.5x");
  int nc_w2 = static_cast<int>((win_rc2.right - win_rc2.left) - (cli_rc2.right - cli_rc2.left));
  int nc_h2 = static_cast<int>((win_rc2.bottom - win_rc2.top) - (cli_rc2.bottom - cli_rc2.top));
  MINMAXINFO mmi2 = {};
  (void)SendMessageW(hwnd, WM_GETMINMAXINFO, 0, reinterpret_cast<LPARAM>(&mmi2));
  CHECK_EQ_I32(static_cast<int32_t>(mmi2.ptMinTrackSize.x), 390 + nc_w2, "WM_GETMINMAXINFO min.x @1.5x");
  CHECK_EQ_I32(static_cast<int32_t>(mmi2.ptMinTrackSize.y), 270 + nc_h2, "WM_GETMINMAXINFO min.y @1.5x");
  CHECK_EQ_I32(static_cast<int32_t>(mmi2.ptMaxTrackSize.x), 960 + nc_w2, "WM_GETMINMAXINFO max.x @1.5x");
  CHECK_EQ_I32(static_cast<int32_t>(mmi2.ptMaxTrackSize.y), 720 + nc_h2, "WM_GETMINMAXINFO max.y @1.5x");

  /* Onscreen device loss & recovery cleanly tears down & recreates DXGI swapchain */
  CHECK_EQ_I32(prism_windows_host_inject_device_removed(host), PRISM_OK, "onscreen inject device loss");
  CHECK_EQ_I32(prism_windows_host_global_swapchain_live_count(), 0, "swapchain released on device loss");
  CHECK_EQ_I32(prism_windows_host_recover_device(host), PRISM_OK, "onscreen device recovery");
  st = prism_windows_host_get_stats(host);
  if (st.active_backend != PRISM_WINDOWS_BACKEND_WIC && st.dxgi_swapchain_active == 1) {
    CHECK_EQ_I32(prism_windows_host_global_swapchain_live_count(), 1, "swapchain recreated after recovery");
  }

  prism_session_diagnostics_t final_diag = {};
  prism_windows_host_stats_t final_stats = {};
  CHECK_EQ_I32(static_cast<int32_t>(prism_windows_host_destroy(host, &final_diag, &final_stats)), 0, "onscreen shell leaked 0");
  CHECK_EQ_I32(final_diag.is_strictly_clean, 1, "onscreen shell strictly clean");
  CHECK_EQ_I32(final_stats.dw_live_count, 0, "onscreen shell dw_live == 0");
  CHECK_EQ_I32(prism_windows_host_global_swapchain_live_count(), 0, "swapchain_live == 0 after destroy");
  CHECK_EQ_I32(prism_windows_host_global_solid_brush_live_count(), 0, "solid_brush_live == 0 after destroy");
  std::printf(
      "  [ok] m03_windows_onscreen_shell (backend=%d dxgi=%d presents=%d full=%d dirty=%d resize_bufs=%d dwm_dark=%d)\n",
      static_cast<int>(final_stats.active_backend),
      st.dxgi_swapchain_active,
      final_stats.dxgi_present_frames,
      final_stats.dxgi_present_full_frames,
      final_stats.dxgi_present_dirty_rect_frames,
      final_stats.dxgi_resize_buffers_count,
      final_stats.dwm_dark_mode_applied);
}

static void test_m03_windows_onscreen_gdi_fallback_wic_orientation_and_wm_paint(void) {
  g_tests_run += 1;

  prism_windows_host_config_t cfg = prism_windows_host_onscreen_config(PRISM_APP_KIND_COUNTER);
  cfg.logical_width = 400.0;
  cfg.logical_height = 300.0;
  cfg.scale_factor = 1.0;
  cfg.requested_backend = PRISM_WINDOWS_BACKEND_WIC;
  cfg.vsync_coalescing = 0;
  cfg.title_utf8 = "Prism GDI Fallback";
  cfg.caret_blink_interval_ms = 0;

  prism_windows_host_t *host = prism_windows_host_create(&cfg);
  CHECK(host != nullptr, "onscreen WIC/GDI fallback host created");

  prism_windows_host_stats_t st = prism_windows_host_get_stats(host);
  CHECK_EQ_I32(static_cast<int32_t>(st.active_backend),
               static_cast<int32_t>(PRISM_WINDOWS_BACKEND_WIC),
               "active backend is WIC");
  CHECK_EQ_I32(st.dxgi_swapchain_active, 0, "no DXGI swapchain in WIC/GDI fallback mode");

  CHECK_EQ_I32(prism_windows_host_render_frame(host), PRISM_OK, "WIC/GDI fallback render frame 0");
  st = prism_windows_host_get_stats(host);
  CHECK(st.gdi_present_frames >= 1, "GDI fallback presented frame 0");

  HWND hwnd = prism_windows_host_get_hwnd(host);
  int32_t gdi_before_paint = st.gdi_present_frames;
  (void)InvalidateRect(hwnd, nullptr, FALSE);
  (void)SendMessageW(hwnd, WM_PAINT, 0, 0);
  st = prism_windows_host_get_stats(host);
  CHECK(st.wm_paint_count >= 1, "WM_PAINT handled in GDI fallback mode");
  CHECK(st.gdi_present_frames > gdi_before_paint, "WM_PAINT blitted backing via SetDIBitsToDevice");

  int32_t pw = 0, ph = 0;
  prism_windows_host_get_physical_size(host, &pw, &ph);
  CHECK_EQ_I32(pw, 400, "GDI fallback width == 400");
  CHECK_EQ_I32(ph, 300, "GDI fallback height == 300");

  size_t bytes = static_cast<size_t>(pw) * static_cast<size_t>(ph) * 4U;
  std::vector<uint8_t> backing(bytes, 0);
  std::vector<uint8_t> drawn(bytes, 0);
  CHECK_EQ_I32(prism_windows_host_read_pixels(host, backing.data(), backing.size()), PRISM_OK, "read backing pixels");
  CHECK_EQ_I32(prism_windows_host_capture_gdi_fallback_dib(host, drawn.data(), drawn.size()), PRISM_OK, "capture GDI DIB fallback");

  int32_t top_non_white = 0;
  int32_t bottom_non_white = 0;
  int32_t mismatched_rgb = 0;
  for (int32_t y = 0; y < ph; y++) {
    for (int32_t x = 0; x < pw; x++) {
      size_t off = (static_cast<size_t>(y) * static_cast<size_t>(pw) + static_cast<size_t>(x)) * 4U;
      int is_white = (drawn[off] == 255 && drawn[off + 1] == 255 && drawn[off + 2] == 255);
      if (y < 100 && !is_white) top_non_white += 1;
      if (y >= 220 && !is_white) bottom_non_white += 1;
      if (std::abs(static_cast<int>(drawn[off]) - static_cast<int>(backing[off])) > 1 ||
          std::abs(static_cast<int>(drawn[off + 1]) - static_cast<int>(backing[off + 1])) > 1 ||
          std::abs(static_cast<int>(drawn[off + 2]) - static_cast<int>(backing[off + 2])) > 1) {
        mismatched_rgb += 1;
      }
    }
  }
  CHECK(top_non_white > 100, "GDI top band has non-white UI pixels (upright top-down)");
  CHECK_EQ_I32(bottom_non_white, 0, "GDI bottom band is pure white (not inverted)");
  CHECK_EQ_I32(mismatched_rgb, 0, "GDI fallback DIB matches backing RGB pixels 1:1");

  /* Live Resize under WIC/GDI fallback synchronously redraws */
  CHECK_EQ_I32(prism_windows_host_begin_live_resize(host), PRISM_OK, "GDI begin live resize");
  CHECK_EQ_I32(prism_windows_host_live_resize_to(host, 460.0, 340.0), PRISM_OK, "GDI live resize");
  CHECK_EQ_I32(prism_windows_host_end_live_resize(host), PRISM_OK, "GDI end live resize");
  st = prism_windows_host_get_stats(host);
  CHECK(st.live_resize_sync_frames >= 1, "GDI live resize rendered synchronously");

  prism_session_diagnostics_t final_diag = {};
  prism_windows_host_stats_t final_stats = {};
  CHECK_EQ_I32(static_cast<int32_t>(prism_windows_host_destroy(host, &final_diag, &final_stats)), 0, "GDI fallback leaked 0");
  CHECK_EQ_I32(final_diag.is_strictly_clean, 1, "GDI fallback strictly clean");
  CHECK_EQ_I32(final_stats.dw_live_count, 0, "GDI fallback dw_live == 0");
  std::printf("  [ok] m03_windows_onscreen_gdi_fallback (gdi_presents=%d wm_paint=%d upright_parity=1)\n",
              final_stats.gdi_present_frames,
              final_stats.wm_paint_count);
}

static void test_m03_windows_middle_and_xbuttons_wndproc_mapping(void) {
  g_tests_run += 1;

  prism_windows_host_config_t cfg = prism_windows_host_default_config(PRISM_APP_KIND_COUNTER);
  prism_windows_host_t *host = prism_windows_host_create(&cfg);
  CHECK(host != nullptr, "middle/xbutton host created");
  CHECK_EQ_I32(prism_windows_host_render_frame(host), PRISM_OK, "middle/xbutton render frame 0");

  HWND hwnd = prism_windows_host_get_hwnd(host);
  CHECK(hwnd != nullptr, "middle/xbutton HWND created");

  /* Direct SendMessageW checks verifying WM_XBUTTON* return TRUE per Win32 spec */
  LPARAM lp = MAKELPARAM(80, 76);
  LRESULT lr_m_down = SendMessageW(hwnd, WM_MBUTTONDOWN, MK_MBUTTON, lp);
  LRESULT lr_m_up = SendMessageW(hwnd, WM_MBUTTONUP, 0, lp);
  CHECK_EQ_I32(static_cast<int32_t>(lr_m_down), 0, "WM_MBUTTONDOWN returns 0");
  CHECK_EQ_I32(static_cast<int32_t>(lr_m_up), 0, "WM_MBUTTONUP returns 0");

  LRESULT lr_x1_down = SendMessageW(hwnd, WM_XBUTTONDOWN, MAKEWPARAM(MK_XBUTTON1, XBUTTON1), lp);
  LRESULT lr_x1_up = SendMessageW(hwnd, WM_XBUTTONUP, MAKEWPARAM(0, XBUTTON1), lp);
  LRESULT lr_x2_down = SendMessageW(hwnd, WM_XBUTTONDOWN, MAKEWPARAM(MK_XBUTTON2 | MK_SHIFT, XBUTTON2), lp);
  LRESULT lr_x2_up = SendMessageW(hwnd, WM_XBUTTONUP, MAKEWPARAM(MK_SHIFT, XBUTTON2), lp);
  CHECK_EQ_I32(static_cast<int32_t>(lr_x1_down), TRUE, "WM_XBUTTONDOWN(XBUTTON1) returns TRUE");
  CHECK_EQ_I32(static_cast<int32_t>(lr_x1_up), TRUE, "WM_XBUTTONUP(XBUTTON1) returns TRUE");
  CHECK_EQ_I32(static_cast<int32_t>(lr_x2_down), TRUE, "WM_XBUTTONDOWN(XBUTTON2) returns TRUE");
  CHECK_EQ_I32(static_cast<int32_t>(lr_x2_up), TRUE, "WM_XBUTTONUP(XBUTTON2) returns TRUE");

  /* Also verify public send_win32_mouse_down/up helper mappings for MIDDLE/BACK/FORWARD */
  CHECK_EQ_I32(prism_windows_host_send_win32_mouse_down(host, 80.0, 76.0, PRISM_MOUSE_BUTTON_MIDDLE, 1, 0), PRISM_OK, "helper MIDDLE down");
  CHECK_EQ_I32(prism_windows_host_send_win32_mouse_up(host, 80.0, 76.0, PRISM_MOUSE_BUTTON_MIDDLE, 1, 0), PRISM_OK, "helper MIDDLE up");
  CHECK_EQ_I32(prism_windows_host_send_win32_mouse_down(host, 80.0, 76.0, PRISM_MOUSE_BUTTON_BACK, 1, 0), PRISM_OK, "helper BACK down");
  CHECK_EQ_I32(prism_windows_host_send_win32_mouse_up(host, 80.0, 76.0, PRISM_MOUSE_BUTTON_BACK, 1, 0), PRISM_OK, "helper BACK up");
  CHECK_EQ_I32(prism_windows_host_send_win32_mouse_down(host, 80.0, 76.0, PRISM_MOUSE_BUTTON_FORWARD, 1, PRISM_MODIFIER_CTRL), PRISM_OK, "helper FORWARD down");
  CHECK_EQ_I32(prism_windows_host_send_win32_mouse_up(host, 80.0, 76.0, PRISM_MOUSE_BUTTON_FORWARD, 1, PRISM_MODIFIER_CTRL), PRISM_OK, "helper FORWARD up");

  prism_windows_host_stats_t st = prism_windows_host_get_stats(host);
  CHECK_EQ_I32(st.wm_mbutton_events_handled, 4, "4 WM_MBUTTON* events handled");
  CHECK_EQ_I32(st.wm_xbutton_events_handled, 8, "8 WM_XBUTTON* events handled");
  CHECK_EQ_I32(st.win32_mouse_events_handled, 12, "12 total middle/xbutton mouse events handled");
  CHECK_EQ_I32(st.decode_errors + st.raster_errors, 0, "0 decode/raster errors on middle/xbuttons");

  prism_session_diagnostics_t final_diag = {};
  prism_windows_host_stats_t final_stats = {};
  CHECK_EQ_I32(static_cast<int32_t>(prism_windows_host_destroy(host, &final_diag, &final_stats)), 0, "middle/xbutton leaked 0");
  CHECK_EQ_I32(final_diag.is_strictly_clean, 1, "middle/xbutton strictly clean");
  std::printf("  [ok] m03_windows_middle_and_xbuttons (mbutton=%d xbutton=%d)\n",
              final_stats.wm_mbutton_events_handled,
              final_stats.wm_xbutton_events_handled);
}

static void test_m03_windows_vsync_100_mouse_move_coalescing_capture_and_live_resize(void) {
  g_tests_run += 1;

  prism_windows_host_config_t cfg = prism_windows_host_onscreen_config(PRISM_APP_KIND_COUNTER);
  cfg.logical_width = 400.0;
  cfg.logical_height = 300.0;
  cfg.scale_factor = 1.0;
  cfg.vsync_coalescing = 1;
  cfg.caret_blink_interval_ms = 0;

  prism_windows_host_t *host = prism_windows_host_create(&cfg);
  CHECK(host != nullptr, "vsync coalescing host created");
  CHECK_EQ_I32(prism_windows_host_render_frame(host), PRISM_OK, "render initial frame 0");

  prism_windows_host_stats_t st0 = prism_windows_host_get_stats(host);
  prism_frame_stats_t fst0 = {};
  CHECK_EQ_I32(prism_windows_host_get_frame_stats(host, &fst0), PRISM_OK, "frame stats 0");
  CHECK_EQ_I32(st0.vsync_coalescing_enabled, 1, "vsync_coalescing enabled");
  CHECK_EQ_I32(st0.commit_calls, 1, "initial commit_calls == 1");
  CHECK_EQ_I32(st0.backing_draw_count, 1, "initial backing_draw_count == 1");
  int32_t dxgi_presents0 = st0.dxgi_present_frames;

  /* Inject 100 consecutive high-frequency WM_MOUSEMOVE events ending INSIDE Increment button (16..176, 56..96). */
  for (int32_t i = 0; i < 100; i++) {
    double x = ((i % 2) == 0) ? 350.0 : (80.0 + static_cast<double>(i % 10));
    double y = ((i % 2) == 0) ? 250.0 : 76.0;
    CHECK_EQ_I32(
        prism_windows_host_send_win32_mouse_move(host, x, y, 0),
        PRISM_OK,
        "coalesced WM_MOUSEMOVE ok");
  }

  prism_windows_host_stats_t st_mid = prism_windows_host_get_stats(host);
  prism_frame_stats_t fst_mid = {};
  CHECK_EQ_I32(prism_windows_host_get_frame_stats(host, &fst_mid), PRISM_OK, "frame stats mid");
  CHECK_EQ_I32(st_mid.win32_mouse_events_handled, 100, "100 WM_MOUSEMOVE events handled");
  CHECK_EQ_I32(st_mid.coalesced_input_events, 100, "100 coalesced input events");
  CHECK_EQ_I32(st_mid.commit_calls, st0.commit_calls, "0 frame commits during 100 coalesced moves");
  CHECK_EQ_I32(st_mid.backing_draw_count, st0.backing_draw_count, "0 backing renders during 100 moves");
  CHECK_EQ_I32(fst_mid.frame_seq, fst0.frame_seq, "frame_seq unchanged during 100 moves");
  if (st_mid.dxgi_swapchain_active == 1) {
    CHECK_EQ_I32(st_mid.dxgi_present_frames, dxgi_presents0, "0 DXGI presents during 100 moves");
  }

  /* Single VSync tick commits & presents ALL 100 moves in exactly 1 frame. */
  int32_t rendered = 0;
  CHECK_EQ_I32(prism_windows_host_tick_vsync(host, &rendered), PRISM_OK, "tick_vsync ok");
  CHECK_EQ_I32(rendered, 1, "tick_vsync rendered 1 frame");

  prism_windows_host_stats_t st1 = prism_windows_host_get_stats(host);
  prism_frame_stats_t fst1 = {};
  CHECK_EQ_I32(prism_windows_host_get_frame_stats(host, &fst1), PRISM_OK, "frame stats 1");
  CHECK_EQ_I32(st1.commit_calls, st0.commit_calls + 1, "exactly 1 commit for 100 coalesced WM_MOUSEMOVE");
  CHECK_EQ_I32(st1.backing_draw_count, st0.backing_draw_count + 1, "exactly 1 backing draw for 100 moves");
  CHECK_EQ_I32(st1.vsync_frames_rendered, 1, "vsync_frames_rendered == 1");
  CHECK_EQ_I32(fst1.frame_seq, fst0.frame_seq + 1, "frame_seq incremented by 1");
  CHECK_EQ_I32(st1.current_cursor_kind, PRISM_CURSOR_POINTING_HAND, "final hover cursor is PointingHand");
  if (st1.dxgi_swapchain_active == 1) {
    CHECK_EQ_I32(st1.dxgi_present_frames, dxgi_presents0 + 1, "exactly 1 DXGI present for 100 moves");
  }

  /* Second idle VSync tick does not re-render. */
  rendered = 1;
  CHECK_EQ_I32(prism_windows_host_tick_vsync(host, &rendered), PRISM_OK, "idle tick_vsync ok");
  CHECK_EQ_I32(rendered, 0, "idle tick_vsync skipped rendering");
  CHECK_EQ_I32(prism_windows_host_get_stats(host).commit_calls, st1.commit_calls, "idle tick 0 commits");

  /* Live Resize while vsync_coalescing == 1 MUST still redraw & present synchronously and absorb needs_frame. */
  CHECK_EQ_I32(prism_windows_host_send_win32_mouse_move(host, 20.0, 20.0, 0), PRISM_OK, "queue pending move before live resize");
  int32_t commits_before_lr = prism_windows_host_get_stats(host).commit_calls;
  CHECK_EQ_I32(prism_windows_host_begin_live_resize(host), PRISM_OK, "begin live resize under vsync");
  CHECK_EQ_I32(prism_windows_host_live_resize_to(host, 520.0, 360.0), PRISM_OK, "live resize under vsync");
  CHECK_EQ_I32(prism_windows_host_end_live_resize(host), PRISM_OK, "end live resize under vsync");
  prism_windows_host_stats_t st_lr = prism_windows_host_get_stats(host);
  CHECK(st_lr.live_resize_sync_frames >= 1, "live resize synchronously rendered despite vsync_coalescing=1");
  CHECK(st_lr.commit_calls > commits_before_lr, "live resize committed immediately");
  rendered = 1;
  CHECK_EQ_I32(prism_windows_host_tick_vsync(host, &rendered), PRISM_OK, "post-live-resize tick_vsync");
  CHECK_EQ_I32(rendered, 0, "live resize absorbed pending needs_frame");

  /* Negative control: disabling vsync_coalescing restores per-event immediate commits (10/10). */
  CHECK_EQ_I32(prism_windows_host_set_vsync_coalescing(host, 0), PRISM_OK, "disable vsync coalescing");
  int32_t sync_commits_before = prism_windows_host_get_stats(host).commit_calls;
  for (int32_t i = 0; i < 10; i++) {
    double x = ((i % 2) == 0) ? 350.0 : 40.0;
    CHECK_EQ_I32(prism_windows_host_send_win32_mouse_move(host, x, 20.0, 0), PRISM_OK, "sync WM_MOUSEMOVE ok");
  }
  CHECK_EQ_I32(
      prism_windows_host_get_stats(host).commit_calls,
      sync_commits_before + 10,
      "negative control: vsync_coalescing=0 commits every event (10/10)");

  prism_session_diagnostics_t final_diag = {};
  prism_windows_host_stats_t final_stats = {};
  CHECK_EQ_I32(static_cast<int32_t>(prism_windows_host_destroy(host, &final_diag, &final_stats)), 0, "vsync coalescing leaked 0");
  CHECK_EQ_I32(final_diag.is_strictly_clean, 1, "vsync coalescing strictly clean");

  /* N-03: verify SetCapture/ReleaseCapture remain immediately synced during vsync_coalescing=1 drag */
  prism_windows_host_config_t ws_cfg = prism_windows_host_onscreen_config(PRISM_APP_KIND_WORKSPACE);
  ws_cfg.logical_width = 960.0;
  ws_cfg.logical_height = 600.0;
  ws_cfg.vsync_coalescing = 1;
  ws_cfg.caret_blink_interval_ms = 0;
  prism_windows_host_t *ws = prism_windows_host_create(&ws_cfg);
  CHECK(ws != nullptr, "workspace capture-under-vsync host created");
  CHECK_EQ_I32(prism_windows_host_render_frame(ws), PRISM_OK, "ws frame 0");
  int32_t ws_commits0 = prism_windows_host_get_stats(ws).commit_calls;

  CHECK_EQ_I32(prism_windows_host_send_win32_mouse_down(ws, 224.0, 200.0, PRISM_MOUSE_BUTTON_LEFT, 1, 0), PRISM_OK, "coalesced split down");
  prism_windows_host_stats_t wst = prism_windows_host_get_stats(ws);
  CHECK_EQ_I32(wst.commit_calls, ws_commits0, "coalesced split down deferred render");
  CHECK_EQ_I32(wst.has_pointer_capture, 1, "N-03: pointer capture synced immediately before VSync tick");
  CHECK(wst.set_capture_calls >= 1, "N-03: SetCapture invoked immediately on coalesced mouseDown");

  CHECK_EQ_I32(prism_windows_host_send_win32_mouse_move(ws, 300.0, 200.0, 0), PRISM_OK, "coalesced split drag");
  CHECK_EQ_I32(prism_windows_host_send_win32_mouse_up(ws, 300.0, 200.0, PRISM_MOUSE_BUTTON_LEFT, 1, 0), PRISM_OK, "coalesced split up");
  wst = prism_windows_host_get_stats(ws);
  CHECK_EQ_I32(wst.commit_calls, ws_commits0, "entire coalesced drag deferred until VSync tick");
  CHECK_EQ_I32(wst.has_pointer_capture, 0, "N-03: pointer capture cleared immediately on coalesced mouseUp");
  CHECK(wst.release_capture_calls >= 1, "N-03: ReleaseCapture invoked immediately on coalesced mouseUp");

  rendered = 0;
  CHECK_EQ_I32(prism_windows_host_tick_vsync(ws, &rendered), PRISM_OK, "ws drag VSync commit");
  CHECK_EQ_I32(rendered, 1, "ws drag rendered in 1 frame");
  CHECK_EQ_I32(prism_windows_host_get_stats(ws).commit_calls, ws_commits0 + 1, "ws drag committed exactly 1 frame");

  prism_session_diagnostics_t ws_diag = {};
  prism_windows_host_stats_t ws_final = {};
  CHECK_EQ_I32(static_cast<int32_t>(prism_windows_host_destroy(ws, &ws_diag, &ws_final)), 0, "ws capture test leaked 0");
  CHECK_EQ_I32(ws_diag.is_strictly_clean, 1, "ws capture test strictly clean");
  CHECK_EQ_I32(prism_windows_host_global_swapchain_live_count(), 0, "vsync test swapchain_live == 0");
  std::printf("  [ok] m03_windows_vsync_100_mouse_move_coalescing (100 moves -> 1 commit, capture_sync=1, live_resize_sync=%d)\n",
              final_stats.live_resize_sync_frames);
}

static void test_m03_windows_run_loop_getmessage_vsync_and_caret_blink_settimer(void) {
  g_tests_run += 1;

  prism_windows_host_config_t cfg = prism_windows_host_onscreen_config(PRISM_APP_KIND_WORKSPACE);
  cfg.logical_width = 900.0;
  cfg.logical_height = 600.0;
  cfg.scale_factor = 1.0;
  cfg.vsync_coalescing = 1;
  cfg.caret_blink_interval_ms = 50;

  prism_windows_host_t *host = prism_windows_host_create(&cfg);
  CHECK(host != nullptr, "run_loop workspace host created");
  CHECK_EQ_I32(prism_windows_host_render_frame(host), PRISM_OK, "workspace initial render");
  /* Focus editor so CaretBlinkTick produces real non-noop micro-damage frames (N-04). */
  CHECK_EQ_I32(
      prism_windows_host_send_workspace_action(host, PRISM_WORKSPACE_ACTION_FOCUS_EDITOR, 0, 0),
      PRISM_OK,
      "focus workspace editor");

  prism_windows_host_stats_t st_before = prism_windows_host_get_stats(host);
  CHECK_EQ_I32(st_before.caret_blink_timer_active, 1, "caret blink SetTimer active");
  CHECK_EQ_I32(st_before.caret_blink_interval_ms, 50, "caret blink interval == 50ms");

  /* Negative args rejected */
  CHECK_EQ_I32(prism_windows_host_run_loop(host, -1, 1000), PRISM_ERR_INVALID_ARG, "negative smoke frames rejected");
  CHECK_EQ_I32(prism_windows_host_run_loop(host, 1, -1), PRISM_ERR_INVALID_ARG, "negative timeout rejected");

  int32_t rc = prism_windows_host_run_loop(host, 3, 5000);
  prism_windows_host_stats_t st_after = prism_windows_host_get_stats(host);

  /* Verify WM_CLOSE cleanly requests close and exits immediately on re-entry */
  HWND hwnd = prism_windows_host_get_hwnd(host);
  (void)SendMessageW(hwnd, WM_CLOSE, 0, 0);
  int32_t close_req = prism_windows_host_get_stats(host).window_close_requested;
  int32_t close_rc = prism_windows_host_run_loop(host, 0, 1000);

  prism_session_diagnostics_t final_diag = {};
  prism_windows_host_stats_t final_stats = {};
  size_t leaked = prism_windows_host_destroy(host, &final_diag, &final_stats);

  CHECK_EQ_I32(rc, PRISM_OK, "prism_windows_host_run_loop completed cleanly");
  CHECK_EQ_I32(st_after.run_loop_timed_out, 0, "run_loop did not time out");
  CHECK(st_after.caret_blink_ticks >= 1, "SetTimer fired >= 1 CaretBlinkTick");
  CHECK(st_after.vsync_timer_ticks >= 1, "VSync SetTimer fired >= 1 tick");
  CHECK(st_after.vsync_ticks_fired >= 1, "VSync driver fired >= 1 tick");
  CHECK(st_after.vsync_frames_rendered >= 3, "Win32 GetMessageW loop rendered >= 3 coalesced frames");
  CHECK(st_after.commit_calls - st_before.commit_calls >= 3, "at least 3 commits during run_loop");
  CHECK(st_after.backing_draw_count - st_before.backing_draw_count >= 1,
        "focused editor blink produced >= 1 real non-noop micro-damage redraw");
  CHECK_EQ_I32(close_req, 1, "WM_CLOSE sets window_close_requested");
  CHECK_EQ_I32(close_rc, PRISM_OK, "run_loop exits immediately after WM_CLOSE");
  CHECK_EQ_I32(static_cast<int32_t>(leaked), 0, "run_loop leaked 0");
  CHECK_EQ_I32(final_stats.caret_blink_timer_active, 0, "caret blink timer killed on destroy");
  CHECK_EQ_I32(final_diag.is_strictly_clean, 1, "run_loop workspace strictly clean");
  CHECK_EQ_I32(final_stats.dw_live_count, 0, "run_loop dw_live == 0");
  CHECK_EQ_I32(final_stats.a11y_provider_live_count, 0, "run_loop a11y_live == 0");
  CHECK_EQ_I32(final_stats.menu_hmenu_live_count, 0, "run_loop menu_live == 0");
  CHECK_EQ_I32(prism_windows_host_global_swapchain_live_count(), 0, "run_loop swapchain_live == 0");
  std::printf("  [ok] m03_windows_run_loop_vsync_and_blink (vsync_ticks=%d blink_ticks=%d frames=%d draws=%d)\n",
              final_stats.vsync_timer_ticks,
              final_stats.caret_blink_ticks,
              final_stats.vsync_frames_rendered,
              st_after.backing_draw_count - st_before.backing_draw_count);
}

static void test_m03_windows_post_onscreen_headless_compatibility(void) {
  g_tests_run += 1;

  prism_windows_host_config_t cfg = prism_windows_host_default_config(PRISM_APP_KIND_COUNTER);
  prism_windows_host_t *host = prism_windows_host_create(&cfg);
  CHECK(host != nullptr, "headless host after onscreen tests created");

  prism_windows_host_stats_t st = prism_windows_host_get_stats(host);
  CHECK_EQ_I32(static_cast<int32_t>(st.window_mode),
               static_cast<int32_t>(PRISM_WINDOWS_WINDOW_MODE_HEADLESS),
               "default config HEADLESS");
  CHECK_EQ_I32(st.hwnd_is_visible, 0, "headless HWND stays invisible");
  CHECK_EQ_I32(st.dxgi_swapchain_active, 0, "headless has no DXGI swapchain");
  CHECK_EQ_I32(st.vsync_coalescing_enabled, 0, "headless vsync_coalescing == 0");
  CHECK_EQ_I32(st.caret_blink_timer_active, 0, "headless blink timer inactive");

  CHECK_EQ_I32(prism_windows_host_render_frame(host), PRISM_OK, "headless render 0");
  CHECK_EQ_I32(prism_windows_host_send_win32_mouse_move(host, 40.0, 20.0, 0), PRISM_OK, "headless sync move");
  CHECK_EQ_I32(prism_windows_host_get_stats(host).commit_calls, 2, "headless commits immediately");

  prism_session_diagnostics_t final_diag = {};
  prism_windows_host_stats_t final_stats = {};
  CHECK_EQ_I32(static_cast<int32_t>(prism_windows_host_destroy(host, &final_diag, &final_stats)), 0, "post-onscreen headless leaked 0");
  CHECK_EQ_I32(final_diag.is_strictly_clean, 1, "post-onscreen headless strictly clean");
  std::printf("  [ok] m03_windows_post_onscreen_headless_compatibility (visible=0 sync=1 clean=1)\n");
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
      sum += static_cast<double>(px[0]) * 0.299 +
             static_cast<double>(px[1]) * 0.587 +
             static_cast<double>(px[2]) * 0.114;
      count++;
    }
  }
  return count > 0 ? (sum / static_cast<double>(count)) : 0.0;
}

static void test_m01_windows_workspace_phase2_showcase_pixels_and_interactions(
    prism_windows_backend_t backend,
    const char *label) {
  g_tests_run += 1;
  prism_windows_host_config_t cfg = prism_windows_host_default_config(PRISM_APP_KIND_WORKSPACE);
  cfg.logical_width = 1000.0;
  cfg.logical_height = 600.0;
  cfg.scale_factor = 1.0;
  cfg.requested_backend = backend;

  prism_windows_host_t *host = prism_windows_host_create(&cfg);
  CHECK(host != nullptr, "workspace showcase host create");

  /* Register WORKSPACE_SHOWCASE_IMAGE_ID (1001) with vivid magenta 16x16 RGBA8 texture. */
  uint8_t img_rgba[16 * 16 * 4];
  for (int i = 0; i < 16 * 16; i++) {
    img_rgba[i * 4 + 0] = 236;
    img_rgba[i * 4 + 1] = 36;
    img_rgba[i * 4 + 2] = 164;
    img_rgba[i * 4 + 3] = 255;
  }
  CHECK_EQ_I32(
      prism_windows_host_register_image_rgba8_with_id(host, 1001, 16, 16, img_rgba, 16 * 4),
      PRISM_OK,
      "register WORKSPACE_SHOWCASE_IMAGE_ID=1001");
  CHECK_EQ_I32(static_cast<int32_t>(prism_windows_host_image_live_count(host)), 1, "image_live == 1 after register");

  CHECK_EQ_I32(prism_windows_host_render_frame(host), PRISM_OK, "workspace showcase frame 0");
  int32_t pw = 0, ph = 0;
  prism_windows_host_get_physical_size(host, &pw, &ph);
  CHECK_EQ_I32(pw, 1000, "workspace physical width 1000");
  CHECK_EQ_I32(ph, 600, "workspace physical height 600");
  size_t fb_bytes = static_cast<size_t>(pw) * static_cast<size_t>(ph) * 4U;
  uint8_t *fb_base = static_cast<uint8_t *>(std::malloc(fb_bytes));
  uint8_t *fb_overlay = static_cast<uint8_t *>(std::malloc(fb_bytes));
  CHECK(fb_base != nullptr && fb_overlay != nullptr, "alloc showcase pixel buffers");
  CHECK_EQ_I32(prism_windows_host_read_pixels(host, fb_base, fb_bytes), PRISM_OK, "read frame 0 pixels");

  /* 1. Linear gradient toolbar: left gap (324, 18) cool sky-blue vs right open (940, 18) warm peach. */
  uint8_t grad_l[4], grad_r[4];
  sample_pixel(fb_base, pw, ph, 324, 18, grad_l);
  sample_pixel(fb_base, pw, ph, 940, 18, grad_r);
  CHECK(static_cast<int>(grad_l[2]) - static_cast<int>(grad_l[0]) >= 12,
        "toolbar linear gradient left is cool blue");
  CHECK(static_cast<int>(grad_r[0]) - static_cast<int>(grad_r[2]) >= 18,
        "toolbar linear gradient right is warm peach");

  /* 2. Radial gradient badge (520..548, 4..32): bright gold center (534, 18) vs amber rim (545, 18). */
  uint8_t rad_c[4], rad_o[4];
  sample_pixel(fb_base, pw, ph, 534, 18, rad_c);
  sample_pixel(fb_base, pw, ph, 545, 18, rad_o);
  CHECK(rad_c[0] >= 225 && rad_c[1] >= 200 && rad_c[2] >= 90, "radial badge center is bright gold");
  CHECK(static_cast<int>(rad_o[0]) - static_cast<int>(rad_o[2]) >= 70 &&
            static_cast<int>(rad_c[1]) - static_cast<int>(rad_o[1]) >= 55,
        "radial badge outer ring transitions to darker amber");

  /* 3. Bezier vector icon (556..584, 4..32): Prism blue center (570, 18), outside corner (557, 5) uncolored. */
  uint8_t icon_c[4], icon_out[4];
  sample_pixel(fb_base, pw, ph, 570, 18, icon_c);
  sample_pixel(fb_base, pw, ph, 557, 5, icon_out);
  CHECK(icon_c[2] >= 180 && static_cast<int>(icon_c[2]) - static_cast<int>(icon_c[0]) >= 100,
        "bezier icon center is Prism blue");
  CHECK(icon_out[0] >= 200 && icon_out[1] >= 200, "bezier icon outer corner preserves toolbar gradient");

  /* 4. PushClipPath chart card (592..680, 4..32): emerald inside arch, zero bleed at corners outside arch. */
  uint8_t chart_in[4], chart_tl[4], chart_tr[4];
  sample_pixel(fb_base, pw, ph, 636, 29, chart_in);
  sample_pixel(fb_base, pw, ph, 595, 7, chart_tl);
  sample_pixel(fb_base, pw, ph, 677, 7, chart_tr);
  CHECK(chart_in[1] >= 140 && static_cast<int>(chart_in[1]) - static_cast<int>(chart_in[0]) >= 80,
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
  prism_windows_host_stats_t st0 = prism_windows_host_get_stats(host);
  CHECK(st0.image_draw_calls >= 1, "image_draw_calls >= 1");

  /* 6. Hover Tooltip on Modal button (276, 18): visible @layout text + blurred drop shadow + close cleanup. */
  CHECK_EQ_I32(prism_windows_host_send_win32_mouse_move(host, 276.0, 18.0, 0), PRISM_OK, "hover Modal button");
  CHECK(prism_windows_host_find_drawn_text_id_ascii(host, "Open confirm dialog (Cmd+Shift+M)") > 0,
        "Tooltip visible text drawn on hover");
  CHECK_EQ_I32(prism_windows_host_read_pixels(host, fb_overlay, fb_bytes), PRISM_OK, "read tooltip pixels");
  uint8_t tip_body[4];
  sample_pixel(fb_overlay, pw, ph, 450, 52, tip_body);
  CHECK(tip_body[0] <= 75 && tip_body[1] <= 80 && tip_body[2] <= 90,
        "Tooltip dark panel rasterized below Modal button");
  double tip_sh_before = avg_region_luminance(fb_base, pw, ph, 244, 68, 456, 75);
  double tip_sh_after = avg_region_luminance(fb_overlay, pw, ph, 244, 68, 456, 75);
  CHECK(tip_sh_after < tip_sh_before - 3.0, "Tooltip soft blurred BoxShadow darkens pixels below panel");

  /* Move away -> Tooltip closes and shaped text is retired. */
  CHECK_EQ_I32(prism_windows_host_send_win32_mouse_move(host, 10.0, 10.0, 0), PRISM_OK, "leave Modal button");
  CHECK(prism_windows_host_find_drawn_text_id_ascii(host, "Open confirm dialog (Cmd+Shift+M)") <= 0,
        "Tooltip text retired after hover leave");

  /* 7. Visible-text ContextMenu with soft blurred BoxShadow & close cleanup. */
  CHECK_EQ_I32(
      prism_windows_host_send_win32_mouse_down(host, 400.0, 140.0, PRISM_MOUSE_BUTTON_RIGHT, 1, 0),
      PRISM_OK,
      "right-click open ContextMenu");
  prism_workspace_snapshot_t snap = {};
  CHECK_EQ_I32(prism_windows_host_query_workspace_snapshot(host, &snap), PRISM_OK, "snap ctx open");
  CHECK_EQ_I32(snap.context_menu_open, 1, "context_menu_open == 1");
  int32_t pin_text_id = prism_windows_host_find_drawn_text_id_ascii(host, "Pin Active Row");
  CHECK(pin_text_id > 0, "menu drew Pin Active Row");
  CHECK(prism_windows_host_find_drawn_text_id_ascii(host, "Cmd+P") > 0, "menu drew Cmd+P");
  CHECK(prism_windows_host_find_drawn_text_id_ascii(host, "Open Confirm Dialog") > 0, "menu drew Open Confirm Dialog");
  CHECK(prism_windows_host_find_drawn_text_id_ascii(host, "Reset Split Pane") > 0, "menu drew Reset Split Pane");
  CHECK_EQ_I32(
      prism_windows_host_send_win32_mouse_up(host, 400.0, 140.0, PRISM_MOUSE_BUTTON_RIGHT, 1, 0),
      PRISM_OK,
      "right-click up ContextMenu");
  CHECK_EQ_I32(prism_windows_host_read_pixels(host, fb_overlay, fb_bytes), PRISM_OK, "read menu pixels");
  double menu_sh_before = avg_region_luminance(fb_base, pw, ph, 412, 244, 570, 253);
  double menu_sh_after = avg_region_luminance(fb_overlay, pw, ph, 412, 244, 570, 253);
  CHECK(menu_sh_after < menu_sh_before - 3.0, "ContextMenu soft blurred BoxShadow darkens pixels below panel");

  /* Click first item to close ContextMenu and verify text retirement. */
  CHECK_EQ_I32(
      prism_windows_host_send_win32_mouse_down(host, 420.0, 156.0, PRISM_MOUSE_BUTTON_LEFT, 1, 0),
      PRISM_OK,
      "click Pin Active Row down");
  CHECK(prism_windows_host_last_retired_contains(host, pin_text_id),
        "ContextMenu Pin Active Row shaped text retired on close");
  CHECK_EQ_I32(
      prism_windows_host_send_win32_mouse_up(host, 420.0, 156.0, PRISM_MOUSE_BUTTON_LEFT, 1, 0),
      PRISM_OK,
      "click Pin Active Row up");
  CHECK_EQ_I32(prism_windows_host_query_workspace_snapshot(host, &snap), PRISM_OK, "snap ctx closed");
  CHECK_EQ_I32(snap.context_menu_open, 0, "context_menu_open == 0");
  CHECK(prism_windows_host_find_drawn_text_id_ascii(host, "Pin Active Row") <= 0,
        "ContextMenu text retired after close");

  /* 8. Modal Confirm Dialog blurred shadow & visible text. */
  CHECK_EQ_I32(
      prism_windows_host_send_workspace_action(host, PRISM_WORKSPACE_ACTION_OPEN_MODAL, 0, 0),
      PRISM_OK,
      "open modal dialog");
  CHECK(prism_windows_host_find_drawn_text_id_ascii(host, "Confirm Dialog") > 0, "modal drew Confirm Dialog");
  CHECK(prism_windows_host_find_drawn_text_id_ascii(host, "Confirm") > 0, "modal drew Confirm");
  CHECK(prism_windows_host_find_drawn_text_id_ascii(host, "Cancel") > 0, "modal drew Cancel");
  CHECK_EQ_I32(prism_windows_host_read_pixels(host, fb_overlay, fb_bytes), PRISM_OK, "read modal pixels");
  double modal_scrim_lum = avg_region_luminance(fb_overlay, pw, ph, 70, 378, 170, 386);
  double modal_sh_lum = avg_region_luminance(fb_overlay, pw, ph, 360, 378, 640, 386);
  CHECK(modal_sh_lum < modal_scrim_lum - 3.0, "Modal soft blurred BoxShadow darkens scrim below dialog");
  CHECK_EQ_I32(
      prism_windows_host_send_workspace_action(host, PRISM_WORKSPACE_ACTION_CLOSE_MODAL, 0, 0),
      PRISM_OK,
      "close modal dialog");

  /* 9. Editor horizontal internal scroll, double-click word selection, and multi-line vertical scroll. */
  CHECK_EQ_I32(
      prism_windows_host_send_workspace_action(host, PRISM_WORKSPACE_ACTION_FOCUS_EDITOR, 0, 0),
      PRISM_OK,
      "focus editor row 0");
  CHECK_EQ_I32(prism_windows_host_send_win32_key_down(host, VK_END, 0, 0), PRISM_OK, "VK_END row 0");
  const char *long_tail = " alpha_word 0123456789abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ";
  uint16_t u16_tail[96];
  int32_t tail_len = static_cast<int32_t>(std::strlen(long_tail));
  for (int32_t i = 0; i < tail_len; i++) {
    u16_tail[i] = static_cast<uint16_t>(static_cast<unsigned char>(long_tail[i]));
  }
  prism_host_event_t ev_ins =
      prism_event_ime_insert_text(u16_tail, tail_len, PRISM_IME_NO_REPLACEMENT, 0);
  CHECK_EQ_I32(
      prism_windows_host_dispatch_event(host, &ev_ins),
      PRISM_OK,
      "insert long text for horizontal internal scroll");
  CHECK_EQ_I32(prism_windows_host_query_workspace_snapshot(host, &snap), PRISM_OK, "snap row 0 hscroll");
  prism_ime_rect_result_t ime_r = {};
  CHECK_EQ_I32(
      prism_windows_host_query_ime_rect_for_range(host, snap.editor_sel_end, 0, &ime_r),
      PRISM_OK,
      "query ime rect hscroll");
  CHECK(ime_r.valid == 1 && ime_r.world_rect.x >= 318.0 &&
            ime_r.world_rect.x + ime_r.world_rect.width <= 670.0,
        "row 0 horizontal internal scroll keeps caret inside editor box [318, 670]");

  /* Home + double-click "Hello" selects [0, 5]. */
  CHECK_EQ_I32(prism_windows_host_send_win32_key_down(host, VK_HOME, 0, 0), PRISM_OK, "VK_HOME row 0");
  CHECK_EQ_I32(prism_windows_host_query_ime_rect_for_range(host, 2, 0, &ime_r), PRISM_OK, "query Hello offset 2");
  double dbl_x = ime_r.world_rect.x + 2.0;
  double dbl_y = ime_r.world_rect.y + 6.0;
  CHECK_EQ_I32(
      prism_windows_host_send_win32_mouse_down(host, dbl_x, dbl_y, PRISM_MOUSE_BUTTON_LEFT, 2, 0),
      PRISM_OK,
      "double-click down Hello");
  CHECK_EQ_I32(
      prism_windows_host_send_win32_mouse_up(host, dbl_x, dbl_y, PRISM_MOUSE_BUTTON_LEFT, 2, 0),
      PRISM_OK,
      "double-click up Hello");
  CHECK_EQ_I32(prism_windows_host_query_workspace_snapshot(host, &snap), PRISM_OK, "snap post dbl-click");
  CHECK_EQ_I32(snap.editor_sel_start, 0, "double-click sel_start == 0");
  CHECK_EQ_I32(snap.editor_sel_end, 5, "double-click sel_end == 5");

  /* Multi-line editor row 2: Return inserts newline + vertical internal scroll keeps caret inside [136, 172]. */
  CHECK_EQ_I32(
      prism_windows_host_send_workspace_action(host, PRISM_WORKSPACE_ACTION_FOCUS_EDITOR, 2, 0),
      PRISM_OK,
      "focus multi-line editor row 2");
  CHECK_EQ_I32(prism_windows_host_query_workspace_snapshot(host, &snap), PRISM_OK, "snap row 2");
  CHECK_EQ_I32(snap.active_row_key, 2, "active_row_key == 2");
  int32_t row2_len_before = snap.editor_text_utf16_len;
  CHECK_EQ_I32(prism_windows_host_send_win32_key_down(host, VK_RETURN, 0, 0), PRISM_OK, "VK_RETURN row 2");
  const uint16_t u16_line4[5] = {'L', 'i', 'n', 'e', '4'};
  prism_host_event_t ev_line4 =
      prism_event_ime_insert_text(u16_line4, 5, PRISM_IME_NO_REPLACEMENT, 0);
  CHECK_EQ_I32(
      prism_windows_host_dispatch_event(host, &ev_line4),
      PRISM_OK,
      "insert Line4 in multi-line row 2");
  CHECK_EQ_I32(prism_windows_host_query_workspace_snapshot(host, &snap), PRISM_OK, "snap row 2 after newline");
  CHECK(snap.editor_text_utf16_len >= row2_len_before + 6, "multi-line row 2 inserted newline + Line4");
  CHECK_EQ_I32(
      prism_windows_host_query_ime_rect_for_range(host, snap.editor_sel_end, 0, &ime_r),
      PRISM_OK,
      "query ime rect vscroll");
  CHECK(ime_r.valid == 1 && ime_r.world_rect.y >= 136.0 &&
            ime_r.world_rect.y + ime_r.world_rect.height <= 172.0,
        "row 2 vertical internal scroll keeps caret inside editor box [136, 172]");

  /* 10. Destroy and verify 100% resource zeroing. */
  std::free(fb_base);
  std::free(fb_overlay);
  prism_session_diagnostics_t final_diag = {};
  prism_windows_host_stats_t final_stats = {};
  size_t leaked = prism_windows_host_destroy(host, &final_diag, &final_stats);
  CHECK_EQ_I32(static_cast<int32_t>(leaked), 0, "workspace showcase leaked == 0");
  CHECK_EQ_I32(final_diag.is_window_strictly_clean, 1, "workspace showcase window strictly clean");
  CHECK_EQ_I32(final_stats.dw_live_count, 0, "workspace showcase dw_live == 0");
  CHECK_EQ_I32(final_stats.dw_nonzero_final_release_count, 0, "workspace showcase dw_nonzero_final_release == 0");
  CHECK_EQ_I32(final_stats.image_live_count, 0, "workspace showcase image_live == 0");
  CHECK_EQ_I32(prism_windows_host_global_image_live_count(), 0, "global image_live == 0");
  CHECK_EQ_I32(prism_windows_host_global_d2d_bitmap_live_count(), 0, "global d2d_bitmap_live == 0");
  CHECK_EQ_I32(prism_windows_host_global_solid_brush_live_count(), 0, "global solid_brush_live == 0");
  CHECK_EQ_I32(final_stats.a11y_global_provider_live_count, 0, "a11y_live == 0");
  CHECK_EQ_I32(final_stats.menu_global_hmenu_live_count, 0, "hmenu_live == 0");
  CHECK_EQ_I32(final_stats.menu_global_haccel_live_count, 0, "haccel_live == 0");
  CHECK_EQ_I32(final_stats.dnd_drop_target_live_count, 0, "drop_target_live == 0");
  CHECK_EQ_I32(prism_bridge_runtime_is_clean(), 1, "runtime_clean == 1");
  std::printf(
      "  [ok] m01_windows_workspace_phase2_showcase_pixels_and_interactions[%s] (grad+radial+bezier+clippath+image+shadows+tooltip+menu+editor_hv_dblclick clean=1)\n",
      label);
}

/* ---- Prism v2 Hotfix M-01.1: P0-1 Real Win32 Multi-Click, P1-1 HiDPI Auto-Detect, P1-2 CSS Capsule Radii ---- */

static void pump_hwnd_posted_messages(HWND hwnd) {
  MSG m;
  while (PeekMessageW(&m, hwnd, 0, 0, PM_REMOVE)) {
    (void)TranslateMessage(&m);
    (void)DispatchMessageW(&m);
  }
}

static void test_hotfix_p0_1_win32_real_multiclick_word_line_and_resets(void) {
  g_tests_run += 1;

  prism_windows_host_config_t cfg = prism_windows_host_default_config(PRISM_APP_KIND_WORKSPACE);
  cfg.logical_width = 1000.0;
  cfg.logical_height = 600.0;
  cfg.scale_factor = 1.0;
  cfg.requested_backend = PRISM_WINDOWS_BACKEND_AUTO;

  prism_windows_host_t *host = prism_windows_host_create(&cfg);
  CHECK(host != nullptr, "P0-1 workspace host created");
  CHECK_EQ_I32(prism_windows_host_render_frame(host), PRISM_OK, "P0-1 render frame 0");

  HWND hwnd = prism_windows_host_get_hwnd(host);
  CHECK(hwnd != nullptr, "P0-1 HWND created");
  ULONG_PTR cls_style = static_cast<ULONG_PTR>(GetClassLongPtrW(hwnd, GCL_STYLE));
  CHECK((cls_style & CS_DBLCLKS) != 0, "P0-1 WNDCLASSEXW enables CS_DBLCLKS");

  /* Focus row 0 ("Hello") and append " world prism" -> "Hello world prism" (len 17). */
  CHECK_EQ_I32(
      prism_windows_host_send_workspace_action(host, PRISM_WORKSPACE_ACTION_FOCUS_EDITOR, 0, 0),
      PRISM_OK,
      "P0-1 focus editor row 0");
  CHECK_EQ_I32(prism_windows_host_send_win32_key_down(host, VK_END, 0, 0), PRISM_OK, "P0-1 VK_END");
  const uint16_t u16_tail[12] = {' ', 'w', 'o', 'r', 'l', 'd', ' ', 'p', 'r', 'i', 's', 'm'};
  prism_host_event_t ev_ins =
      prism_event_ime_insert_text(u16_tail, 12, PRISM_IME_NO_REPLACEMENT, 0);
  CHECK_EQ_I32(prism_windows_host_dispatch_event(host, &ev_ins), PRISM_OK, "P0-1 insert words");
  CHECK_EQ_I32(prism_windows_host_send_win32_key_down(host, VK_HOME, 0, 0), PRISM_OK, "P0-1 VK_HOME");

  prism_workspace_snapshot_t snap = {};
  CHECK_EQ_I32(prism_windows_host_query_workspace_snapshot(host, &snap), PRISM_OK, "P0-1 snap init");
  CHECK_EQ_I32(snap.editor_text_utf16_len, 17, "P0-1 row 0 text len == 17");

  prism_ime_rect_result_t ime_h = {};
  prism_ime_rect_result_t ime_far = {};
  CHECK_EQ_I32(prism_windows_host_query_ime_rect_for_range(host, 2, 0, &ime_h), PRISM_OK, "P0-1 ime Hello");
  CHECK_EQ_I32(prism_windows_host_query_ime_rect_for_range(host, 14, 0, &ime_far), PRISM_OK, "P0-1 ime prism");
  CHECK_EQ_I32(ime_h.valid, 1, "P0-1 ime_h valid");
  CHECK_EQ_I32(ime_far.valid, 1, "P0-1 ime_far valid");

  int16_t hx = static_cast<int16_t>(std::llround(ime_h.world_rect.x + 2.0));
  int16_t hy = static_cast<int16_t>(std::llround(ime_h.world_rect.y + 6.0));
  int16_t fx = static_cast<int16_t>(std::llround(ime_far.world_rect.x + 2.0));
  int16_t fy = static_cast<int16_t>(std::llround(ime_far.world_rect.y + 6.0));
  int cx_dbl = GetSystemMetrics(SM_CXDOUBLECLK);
  int half_cx = (cx_dbl > 0) ? (cx_dbl / 2) : 2;
  CHECK(std::abs(static_cast<int>(fx) - static_cast<int>(hx)) > half_cx,
        "P0-1 far point exceeds SM_CXDOUBLECLK/2");

  LPARAM lp_h = MAKELPARAM(static_cast<WORD>(hx), static_cast<WORD>(hy));
  LPARAM lp_far = MAKELPARAM(static_cast<WORD>(fx), static_cast<WORD>(fy));

  /* 1. Real SendMessageW sequence (no pending_win32_click_count stub): DOWN -> DBLCLK -> DOWN (1 -> 2 -> 3). */
  (void)SendMessageW(hwnd, WM_LBUTTONDOWN, MK_LBUTTON, lp_h);
  (void)SendMessageW(hwnd, WM_LBUTTONUP, 0, lp_h);
  CHECK_EQ_I32(prism_windows_host_query_workspace_snapshot(host, &snap), PRISM_OK, "P0-1 snap click 1");
  CHECK_EQ_I32(snap.editor_sel_start, snap.editor_sel_end, "P0-1 single click collapses caret");

  (void)SendMessageW(hwnd, WM_LBUTTONDBLCLK, MK_LBUTTON, lp_h);
  (void)SendMessageW(hwnd, WM_LBUTTONUP, 0, lp_h);
  CHECK_EQ_I32(prism_windows_host_query_workspace_snapshot(host, &snap), PRISM_OK, "P0-1 snap click 2");
  CHECK_EQ_I32(snap.editor_sel_start, 0, "P0-1 real WM_LBUTTONDBLCLK word sel_start == 0");
  CHECK_EQ_I32(snap.editor_sel_end, 5, "P0-1 real WM_LBUTTONDBLCLK word sel_end == 5 (Hello)");

  (void)SendMessageW(hwnd, WM_LBUTTONDOWN, MK_LBUTTON, lp_h);
  (void)SendMessageW(hwnd, WM_LBUTTONUP, 0, lp_h);
  CHECK_EQ_I32(prism_windows_host_query_workspace_snapshot(host, &snap), PRISM_OK, "P0-1 snap click 3");
  CHECK_EQ_I32(snap.editor_sel_start, 0, "P0-1 real triple-click line sel_start == 0");
  CHECK_EQ_I32(snap.editor_sel_end, 17, "P0-1 real triple-click line sel_end == 17 (full line)");

  /* 2. Displacement beyond SM_CXDOUBLECLK/2 resets click count back to 1. */
  (void)SendMessageW(hwnd, WM_KILLFOCUS, 0, 0);
  (void)SendMessageW(hwnd, WM_LBUTTONDOWN, MK_LBUTTON, lp_h);
  (void)SendMessageW(hwnd, WM_LBUTTONUP, 0, lp_h);
  (void)SendMessageW(hwnd, WM_LBUTTONDOWN, MK_LBUTTON, lp_far);
  (void)SendMessageW(hwnd, WM_LBUTTONUP, 0, lp_far);
  CHECK_EQ_I32(prism_windows_host_query_workspace_snapshot(host, &snap), PRISM_OK, "P0-1 snap displacement");
  CHECK_EQ_I32(snap.editor_sel_start, snap.editor_sel_end,
               "P0-1 displacement > SM_CXDOUBLECLK/2 resets click_count to 1");

  /* 3. Button switch (L -> M -> L) resets click count back to 1. */
  (void)SendMessageW(hwnd, WM_KILLFOCUS, 0, 0);
  (void)SendMessageW(hwnd, WM_LBUTTONDOWN, MK_LBUTTON, lp_h);
  (void)SendMessageW(hwnd, WM_LBUTTONUP, 0, lp_h);
  (void)SendMessageW(hwnd, WM_MBUTTONDOWN, MK_MBUTTON, lp_h);
  (void)SendMessageW(hwnd, WM_MBUTTONUP, 0, lp_h);
  (void)SendMessageW(hwnd, WM_LBUTTONDOWN, MK_LBUTTON, lp_h);
  (void)SendMessageW(hwnd, WM_LBUTTONUP, 0, lp_h);
  CHECK_EQ_I32(prism_windows_host_query_workspace_snapshot(host, &snap), PRISM_OK, "P0-1 snap button switch");
  CHECK_EQ_I32(snap.editor_sel_start, snap.editor_sel_end,
               "P0-1 button switch resets click_count to 1");

  /* 4. WM_KILLFOCUS resets click count back to 1 (negative & positive control at same coordinate). */
  (void)SendMessageW(hwnd, WM_KILLFOCUS, 0, 0);
  (void)SendMessageW(hwnd, WM_LBUTTONDOWN, MK_LBUTTON, lp_h);
  (void)SendMessageW(hwnd, WM_LBUTTONUP, 0, lp_h);
  (void)SendMessageW(hwnd, WM_KILLFOCUS, 0, 0);
  (void)SendMessageW(hwnd, WM_LBUTTONDOWN, MK_LBUTTON, lp_h);
  (void)SendMessageW(hwnd, WM_LBUTTONUP, 0, lp_h);
  CHECK_EQ_I32(prism_windows_host_query_workspace_snapshot(host, &snap), PRISM_OK, "P0-1 snap killfocus");
  CHECK_EQ_I32(snap.editor_sel_start, snap.editor_sel_end,
               "P0-1 WM_KILLFOCUS resets click_count to 1");
  /* Positive control immediately following without WM_KILLFOCUS increments to 2 and selects word. */
  (void)SendMessageW(hwnd, WM_LBUTTONDOWN, MK_LBUTTON, lp_h);
  (void)SendMessageW(hwnd, WM_LBUTTONUP, 0, lp_h);
  CHECK_EQ_I32(prism_windows_host_query_workspace_snapshot(host, &snap), PRISM_OK, "P0-1 snap post-kf positive");
  CHECK_EQ_I32(snap.editor_sel_start, 0, "P0-1 consecutive DOWN without killfocus selects word start");
  CHECK_EQ_I32(snap.editor_sel_end, 5, "P0-1 consecutive DOWN without killfocus selects word end");

  /* 5. Timeout (> GetDoubleClickTime()) via queued PostMessageW resets click count to 1. */
  UINT dbl_ms = GetDoubleClickTime();
  if (dbl_ms > 0U && dbl_ms <= 2000U) {
    pump_hwnd_posted_messages(hwnd);
    (void)SendMessageW(hwnd, WM_KILLFOCUS, 0, 0);
    CHECK(PostMessageW(hwnd, WM_LBUTTONDOWN, MK_LBUTTON, lp_h) != FALSE, "P0-1 post down 1");
    CHECK(PostMessageW(hwnd, WM_LBUTTONUP, 0, lp_h) != FALSE, "P0-1 post up 1");
    pump_hwnd_posted_messages(hwnd);
    Sleep(dbl_ms + 60U);
    CHECK(PostMessageW(hwnd, WM_LBUTTONDOWN, MK_LBUTTON, lp_h) != FALSE, "P0-1 post down after timeout");
    CHECK(PostMessageW(hwnd, WM_LBUTTONUP, 0, lp_h) != FALSE, "P0-1 post up after timeout");
    pump_hwnd_posted_messages(hwnd);
    CHECK_EQ_I32(prism_windows_host_query_workspace_snapshot(host, &snap), PRISM_OK, "P0-1 snap timeout");
    CHECK_EQ_I32(snap.editor_sel_start, snap.editor_sel_end,
                 "P0-1 timeout > GetDoubleClickTime() resets click_count to 1");
    /* Immediate second posted click within double-click window selects word. */
    CHECK(PostMessageW(hwnd, WM_LBUTTONDBLCLK, MK_LBUTTON, lp_h) != FALSE, "P0-1 post dblclk");
    CHECK(PostMessageW(hwnd, WM_LBUTTONUP, 0, lp_h) != FALSE, "P0-1 post dblclk up");
    pump_hwnd_posted_messages(hwnd);
    CHECK_EQ_I32(prism_windows_host_query_workspace_snapshot(host, &snap), PRISM_OK, "P0-1 snap post dblclk");
    CHECK_EQ_I32(snap.editor_sel_start, 0, "P0-1 queued dblclk selects word start");
    CHECK_EQ_I32(snap.editor_sel_end, 5, "P0-1 queued dblclk selects word end");
  }

  /* 6. Multi-line row 2 ("Item 2\nLine 2 notes\nLine 3 notes"): caret starts on visible line 3 ("Line 3 notes", [20, 32]). */
  CHECK_EQ_I32(
      prism_windows_host_send_workspace_action(host, PRISM_WORKSPACE_ACTION_FOCUS_EDITOR, 2, 0),
      PRISM_OK,
      "P0-1 focus multi-line row 2");
  prism_ime_rect_result_t ime_r2 = {};
  CHECK_EQ_I32(prism_windows_host_query_ime_rect_for_range(host, 22, 0, &ime_r2), PRISM_OK, "P0-1 ime row 2 line 3");
  CHECK_EQ_I32(ime_r2.valid, 1, "P0-1 ime_r2 valid");
  int16_t r2x = static_cast<int16_t>(std::llround(ime_r2.world_rect.x + 2.0));
  int16_t r2y = static_cast<int16_t>(std::llround(ime_r2.world_rect.y + 6.0));
  LPARAM lp_r2 = MAKELPARAM(static_cast<WORD>(r2x), static_cast<WORD>(r2y));
  (void)SendMessageW(hwnd, WM_KILLFOCUS, 0, 0);
  (void)SendMessageW(hwnd, WM_LBUTTONDOWN, MK_LBUTTON, lp_r2);
  (void)SendMessageW(hwnd, WM_LBUTTONUP, 0, lp_r2);
  (void)SendMessageW(hwnd, WM_LBUTTONDBLCLK, MK_LBUTTON, lp_r2);
  (void)SendMessageW(hwnd, WM_LBUTTONUP, 0, lp_r2);
  CHECK_EQ_I32(prism_windows_host_query_workspace_snapshot(host, &snap), PRISM_OK, "P0-1 snap row 2 dblclk");
  CHECK_EQ_I32(snap.editor_sel_start, 20, "P0-1 row 2 dblclk sel_start == 20 (Line)");
  CHECK_EQ_I32(snap.editor_sel_end, 24, "P0-1 row 2 dblclk sel_end == 24 (Line)");
  (void)SendMessageW(hwnd, WM_LBUTTONDOWN, MK_LBUTTON, lp_r2);
  (void)SendMessageW(hwnd, WM_LBUTTONUP, 0, lp_r2);
  CHECK_EQ_I32(prism_windows_host_query_workspace_snapshot(host, &snap), PRISM_OK, "P0-1 snap row 2 triple");
  CHECK_EQ_I32(snap.editor_sel_start, 20, "P0-1 row 2 triple sel_start == 20 (Line 3 only)");
  CHECK_EQ_I32(snap.editor_sel_end, 32, "P0-1 row 2 triple sel_end == 32 (Line 3 notes)");

  /* 7. Right/Middle/XButton DBLCLK routing & Win32 return codes. */
  prism_windows_host_stats_t st_before_aux = prism_windows_host_get_stats(host);
  LPARAM lp_neutral = MAKELPARAM(12, 12);
  CHECK_EQ_I32(static_cast<int32_t>(SendMessageW(hwnd, WM_RBUTTONDBLCLK, MK_RBUTTON, lp_neutral)), 0, "WM_RBUTTONDBLCLK returns 0");
  CHECK_EQ_I32(static_cast<int32_t>(SendMessageW(hwnd, WM_RBUTTONUP, 0, lp_neutral)), 0, "WM_RBUTTONUP returns 0");
  CHECK_EQ_I32(static_cast<int32_t>(SendMessageW(hwnd, WM_MBUTTONDBLCLK, MK_MBUTTON, lp_neutral)), 0, "WM_MBUTTONDBLCLK returns 0");
  CHECK_EQ_I32(static_cast<int32_t>(SendMessageW(hwnd, WM_MBUTTONUP, 0, lp_neutral)), 0, "WM_MBUTTONUP returns 0");
  CHECK_EQ_I32(static_cast<int32_t>(SendMessageW(hwnd, WM_XBUTTONDBLCLK, MAKEWPARAM(MK_XBUTTON1, XBUTTON1), lp_neutral)), TRUE, "WM_XBUTTONDBLCLK(X1) returns TRUE");
  CHECK_EQ_I32(static_cast<int32_t>(SendMessageW(hwnd, WM_XBUTTONUP, MAKEWPARAM(0, XBUTTON1), lp_neutral)), TRUE, "WM_XBUTTONUP(X1) returns TRUE");
  CHECK_EQ_I32(static_cast<int32_t>(SendMessageW(hwnd, WM_XBUTTONDBLCLK, MAKEWPARAM(MK_XBUTTON2, XBUTTON2), lp_neutral)), TRUE, "WM_XBUTTONDBLCLK(X2) returns TRUE");
  CHECK_EQ_I32(static_cast<int32_t>(SendMessageW(hwnd, WM_XBUTTONUP, MAKEWPARAM(0, XBUTTON2), lp_neutral)), TRUE, "WM_XBUTTONUP(X2) returns TRUE");

  prism_windows_host_stats_t st_after_aux = prism_windows_host_get_stats(host);
  CHECK_EQ_I32(st_after_aux.wm_mbutton_events_handled - st_before_aux.wm_mbutton_events_handled, 2,
               "P0-1 WM_MBUTTONDBLCLK + UP counted");
  CHECK_EQ_I32(st_after_aux.wm_xbutton_events_handled - st_before_aux.wm_xbutton_events_handled, 4,
               "P0-1 WM_XBUTTONDBLCLK(X1/X2) + UP counted");
  CHECK_EQ_I32(st_after_aux.decode_errors + st_after_aux.raster_errors, 0, "P0-1 zero decode/raster errors");

  prism_session_diagnostics_t final_diag = {};
  prism_windows_host_stats_t final_stats = {};
  CHECK_EQ_I32(static_cast<int32_t>(prism_windows_host_destroy(host, &final_diag, &final_stats)), 0, "P0-1 leaked == 0");
  CHECK_EQ_I32(final_diag.is_window_strictly_clean, 1, "P0-1 strictly clean");
  CHECK_EQ_I32(final_stats.dw_live_count, 0, "P0-1 dw_live == 0");
  std::printf("  [ok] hotfix_p0_1_win32_real_multiclick (CS_DBLCLKS=1, word+line+multiline+displacement+switch+killfocus+timeout+aux_dblclk=1)\n");
}

static void test_hotfix_p1_1_win32_onscreen_hidpi_auto_detect_and_override(void) {
  g_tests_run += 1;

  prism_windows_host_config_t def_cfg = prism_windows_host_default_config(PRISM_APP_KIND_COUNTER);
  prism_windows_host_config_t on_cfg = prism_windows_host_onscreen_config(PRISM_APP_KIND_COUNTER);
  CHECK(std::fabs(def_cfg.scale_factor - 1.0) < 1e-6, "P1-1 headless default scale_factor == 1.0");
  CHECK(std::fabs(on_cfg.scale_factor - 0.0) < 1e-6, "P1-1 onscreen default scale_factor == 0.0 (auto-detect)");

  /* 1. Auto-detect with scale_factor == 0.0 */
  on_cfg.logical_width = 400.0;
  on_cfg.logical_height = 300.0;
  on_cfg.vsync_coalescing = 0;
  on_cfg.caret_blink_interval_ms = 0;
  prism_windows_host_t *host_auto = prism_windows_host_create(&on_cfg);
  CHECK(host_auto != nullptr, "P1-1 onscreen auto-DPI host created");
  HWND hwnd_auto = prism_windows_host_get_hwnd(host_auto);
  CHECK(hwnd_auto != nullptr, "P1-1 auto-DPI HWND created");
  UINT win_dpi = GetDpiForWindow(hwnd_auto);
  double expected_scale = (win_dpi > 0U) ? (static_cast<double>(win_dpi) / 96.0) : 1.0;
  double actual_scale = prism_windows_host_get_scale_factor(host_auto);
  CHECK(actual_scale > 0.0 && std::fabs(actual_scale - expected_scale) < 1e-6,
        "P1-1 auto-detected scale_factor matches GetDpiForWindow/96.0");
  int32_t pw = 0, ph = 0;
  prism_windows_host_get_physical_size(host_auto, &pw, &ph);
  CHECK_EQ_I32(pw, static_cast<int32_t>(std::ceil(400.0 * expected_scale)), "P1-1 auto-DPI phys_width matches");
  CHECK_EQ_I32(ph, static_cast<int32_t>(std::ceil(300.0 * expected_scale)), "P1-1 auto-DPI phys_height matches");
  CHECK_EQ_I32(prism_windows_host_render_frame(host_auto), PRISM_OK, "P1-1 auto-DPI render frame 0 ok");
  prism_session_diagnostics_t diag1 = {};
  prism_windows_host_stats_t st1 = {};
  CHECK_EQ_I32(static_cast<int32_t>(prism_windows_host_destroy(host_auto, &diag1, &st1)), 0, "P1-1 auto-DPI leaked == 0");
  CHECK_EQ_I32(diag1.is_window_strictly_clean, 1, "P1-1 auto-DPI strictly clean");

  /* 2. Negative finite scale_factor (<= 0.0) also auto-detects */
  prism_windows_host_config_t neg_cfg = prism_windows_host_default_config(PRISM_APP_KIND_COUNTER);
  neg_cfg.scale_factor = -1.0;
  prism_windows_host_t *host_neg = prism_windows_host_create(&neg_cfg);
  CHECK(host_neg != nullptr, "P1-1 scale_factor=-1.0 auto-detect host created");
  UINT neg_dpi = GetDpiForWindow(prism_windows_host_get_hwnd(host_neg));
  double neg_expected = (neg_dpi > 0U) ? (static_cast<double>(neg_dpi) / 96.0) : 1.0;
  CHECK(std::fabs(prism_windows_host_get_scale_factor(host_neg) - neg_expected) < 1e-6,
        "P1-1 scale_factor=-1.0 resolved to GetDpiForWindow/96.0");
  CHECK_EQ_I32(prism_windows_host_render_frame(host_neg), PRISM_OK, "P1-1 neg auto-DPI render ok");
  prism_session_diagnostics_t diag2 = {};
  prism_windows_host_stats_t st2 = {};
  CHECK_EQ_I32(static_cast<int32_t>(prism_windows_host_destroy(host_neg, &diag2, &st2)), 0, "P1-1 neg leaked == 0");
  CHECK_EQ_I32(diag2.is_window_strictly_clean, 1, "P1-1 neg strictly clean");

  /* 3. Explicit scale_factor > 0.0 override is honored verbatim */
  prism_windows_host_config_t ov_cfg = prism_windows_host_onscreen_config(PRISM_APP_KIND_COUNTER);
  ov_cfg.logical_width = 320.0;
  ov_cfg.logical_height = 200.0;
  ov_cfg.scale_factor = 1.75;
  ov_cfg.vsync_coalescing = 0;
  ov_cfg.caret_blink_interval_ms = 0;
  prism_windows_host_t *host_ov = prism_windows_host_create(&ov_cfg);
  CHECK(host_ov != nullptr, "P1-1 explicit scale=1.75 host created");
  CHECK(std::fabs(prism_windows_host_get_scale_factor(host_ov) - 1.75) < 1e-6,
        "P1-1 explicit scale_factor=1.75 preserved without DPI clobber");
  prism_windows_host_get_physical_size(host_ov, &pw, &ph);
  CHECK_EQ_I32(pw, 560, "P1-1 explicit 1.75x phys_width == 560");
  CHECK_EQ_I32(ph, 350, "P1-1 explicit 1.75x phys_height == 350");
  CHECK_EQ_I32(prism_windows_host_render_frame(host_ov), PRISM_OK, "P1-1 explicit 1.75x render ok");
  prism_session_diagnostics_t diag3 = {};
  prism_windows_host_stats_t st3 = {};
  CHECK_EQ_I32(static_cast<int32_t>(prism_windows_host_destroy(host_ov, &diag3, &st3)), 0, "P1-1 override leaked == 0");
  CHECK_EQ_I32(diag3.is_window_strictly_clean, 1, "P1-1 override strictly clean");

  /* 4. Non-finite scale_factor (NaN / +Inf) is strictly rejected (N-01) */
  prism_windows_host_config_t bad_nan = prism_windows_host_onscreen_config(PRISM_APP_KIND_COUNTER);
  bad_nan.scale_factor = std::numeric_limits<double>::quiet_NaN();
  CHECK(prism_windows_host_create(&bad_nan) == nullptr, "P1-1 NaN scale_factor rejected");
  prism_windows_host_config_t bad_inf = prism_windows_host_onscreen_config(PRISM_APP_KIND_COUNTER);
  bad_inf.scale_factor = std::numeric_limits<double>::infinity();
  CHECK(prism_windows_host_create(&bad_inf) == nullptr, "P1-1 +Inf scale_factor rejected");
  CHECK_EQ_I32(prism_bridge_window_active_count(), 0, "P1-1 rejected creates leak 0 windows");
  CHECK_EQ_I32(prism_windows_host_global_swapchain_live_count(), 0, "P1-1 swapchain_live == 0");

  std::printf("  [ok] hotfix_p1_1_win32_onscreen_hidpi_auto_detect (auto=%.2fx override=1.75x nan_inf_rejected=1)\n",
              expected_scale);
}

static void test_hotfix_p1_2_win32_capsule_css_radii_and_zero_axis_pixels(
    prism_windows_backend_t backend,
    const char *label) {
  g_tests_run += 1;

  prism_windows_host_config_t cfg = prism_windows_host_default_config(PRISM_APP_KIND_COUNTER);
  cfg.logical_width = 400.0;
  cfg.logical_height = 260.0;
  cfg.scale_factor = 1.0;
  cfg.requested_backend = backend;

  prism_windows_host_t *host = prism_windows_host_create(&cfg);
  CHECK(host != nullptr, "P1-2 capsule host created");

  win_wire_buf_t df;
  ww_begin_df(&df, 400.0, 260.0);
  int32_t ops = 0;

  /* 1. Capsule Fill (20, 20, 120, 36, r=999): CSS proportional scaling -> eff=(18,18), NOT (60,18) ellipse. */
  {
    size_t s = df.len;
    ww_i32(&df, PRISM_LOCUS_OP_DRAW_ROUNDED_RECT_FILL);
    ww_i32(&df, 0);
    ww_rrect(&df, 20.0, 20.0, 120.0, 36.0, 999.0);
    ww_paint_solid(&df, 0.1, 0.3, 0.9, 1.0);
    ww_patch_i32(&df, s + 4, static_cast<int32_t>(df.len - s));
    ops += 1;
  }

  /* 2. Capsule Clip (200, 20, 120, 36, r=999) clipping full green rect (190, 10, 140, 56). */
  {
    size_t s = df.len;
    ww_i32(&df, PRISM_LOCUS_OP_PUSH_CLIP_ROUNDED_RECT);
    ww_i32(&df, 0);
    ww_rrect(&df, 200.0, 20.0, 120.0, 36.0, 999.0);
    ww_patch_i32(&df, s + 4, static_cast<int32_t>(df.len - s));
    ops += 1;
  }
  {
    size_t s = df.len;
    ww_i32(&df, PRISM_LOCUS_OP_DRAW_RECT_FILL);
    ww_i32(&df, 0);
    ww_rect(&df, 190.0, 10.0, 140.0, 56.0);
    ww_paint_solid(&df, 0.1, 0.7, 0.2, 1.0);
    ww_patch_i32(&df, s + 4, static_cast<int32_t>(df.len - s));
    ops += 1;
  }
  {
    ww_i32(&df, PRISM_LOCUS_OP_POP_CLIP);
    ww_i32(&df, 8);
    ops += 1;
  }

  /* 3a. Asymmetric sharp top / rounded bottom corners (20, 90, 120, 40): tl=tr=(0,0), br=bl=(14,14). */
  {
    size_t s = df.len;
    ww_i32(&df, PRISM_LOCUS_OP_DRAW_ROUNDED_RECT_FILL);
    ww_i32(&df, 0);
    ww_rect(&df, 20.0, 90.0, 120.0, 40.0);
    ww_radii(&df, 0.0, 0.0, 0.0, 0.0, 14.0, 14.0, 14.0, 14.0);
    ww_paint_solid(&df, 0.6, 0.1, 0.7, 1.0);
    ww_patch_i32(&df, s + 4, static_cast<int32_t>(df.len - s));
    ops += 1;
  }

  /* 3b. Asymmetric CSS proportional scaling (200, 90, 120, 36): tl=tr=(80,40), br=bl=(20,20) -> scale=0.6 -> tl=tr=(48,24), br=bl=(12,12). */
  {
    size_t s = df.len;
    ww_i32(&df, PRISM_LOCUS_OP_DRAW_ROUNDED_RECT_FILL);
    ww_i32(&df, 0);
    ww_rect(&df, 200.0, 90.0, 120.0, 36.0);
    ww_radii(&df, 80.0, 40.0, 80.0, 40.0, 20.0, 20.0, 20.0, 20.0);
    ww_paint_solid(&df, 0.6, 0.1, 0.7, 1.0);
    ww_patch_i32(&df, s + 4, static_cast<int32_t>(df.len - s));
    ops += 1;
  }

  /* 4. Capsule Fill + Center Stroke (20, 170, 120, 36, r=999, sw=4): stroke hugs straight edges & semicircular caps. */
  {
    size_t s = df.len;
    ww_i32(&df, PRISM_LOCUS_OP_DRAW_ROUNDED_RECT_FILL);
    ww_i32(&df, 0);
    ww_rrect(&df, 20.0, 170.0, 120.0, 36.0, 999.0);
    ww_paint_solid(&df, 0.1, 0.3, 0.9, 1.0);
    ww_patch_i32(&df, s + 4, static_cast<int32_t>(df.len - s));
    ops += 1;
  }
  {
    size_t s = df.len;
    ww_i32(&df, PRISM_LOCUS_OP_DRAW_ROUNDED_RECT_STROKE);
    ww_i32(&df, 0);
    ww_rrect(&df, 20.0, 170.0, 120.0, 36.0, 999.0);
    ww_stroke_hdr(&df, 4.0, 4.0, PRISM_STROKE_CAP_BUTT, PRISM_STROKE_JOIN_MITER, PRISM_STROKE_ALIGN_CENTER);
    ww_paint_solid(&df, 0.9, 0.1, 0.1, 1.0);
    ww_patch_i32(&df, s + 4, static_cast<int32_t>(df.len - s));
    ops += 1;
  }

  /* 5. Capsule Outer BoxShadow (200, 170, 120, 36, r=999, blur=0, spread=6): exclusion mask matches CSS capsule contour. */
  {
    size_t s = df.len;
    ww_i32(&df, PRISM_LOCUS_OP_DRAW_BOX_SHADOW);
    ww_i32(&df, 0);
    ww_rrect(&df, 200.0, 170.0, 120.0, 36.0, 999.0);
    ww_f64(&df, 0.0); /* offset.x */
    ww_f64(&df, 0.0); /* offset.y */
    ww_f64(&df, 0.0); /* blur_radius */
    ww_f64(&df, 6.0); /* spread_radius */
    ww_color(&df, 0.2, 0.2, 0.2, 1.0);
    ww_i32(&df, 0);   /* inset = 0 */
    ww_i32(&df, 0);
    ww_patch_i32(&df, s + 4, static_cast<int32_t>(df.len - s));
    ops += 1;
  }

  CHECK_EQ_I32(ww_rasterize_df(host, &df, ops), PRISM_OK, "P1-2 capsule rasterize ok");

  int32_t pw = 0, ph = 0;
  prism_windows_host_get_physical_size(host, &pw, &ph);
  std::vector<uint8_t> fb(static_cast<size_t>(pw) * static_cast<size_t>(ph) * 4U);
  CHECK_EQ_I32(prism_windows_host_read_pixels(host, fb.data(), fb.size()), PRISM_OK, "P1-2 read fb");

  uint8_t px[4];
  /* Shape 1: Capsule fill (20..140, 20..56), straight segment x in [38, 122], endcap radius 18 */
  sample_pixel(fb.data(), pw, ph, 45, 22, px); CHECK(color_near(px, 26, 77, 230, 4), "P1-2 capsule fill top-left straight edge inside");
  sample_pixel(fb.data(), pw, ph, 45, 54, px); CHECK(color_near(px, 26, 77, 230, 4), "P1-2 capsule fill bottom-left straight edge inside");
  sample_pixel(fb.data(), pw, ph, 115, 22, px); CHECK(color_near(px, 26, 77, 230, 4), "P1-2 capsule fill top-right straight edge inside");
  sample_pixel(fb.data(), pw, ph, 115, 54, px); CHECK(color_near(px, 26, 77, 230, 4), "P1-2 capsule fill bottom-right straight edge inside");
  sample_pixel(fb.data(), pw, ph, 25, 38, px); CHECK(color_near(px, 26, 77, 230, 4), "P1-2 capsule fill left semicircle cap inside");
  sample_pixel(fb.data(), pw, ph, 22, 22, px); CHECK(color_near(px, 255, 255, 255, 0), "P1-2 capsule fill top-left corner outside semicircle");
  sample_pixel(fb.data(), pw, ph, 137, 53, px); CHECK(color_near(px, 255, 255, 255, 0), "P1-2 capsule fill bottom-right corner outside semicircle");

  /* Shape 2: Capsule clip (200..320, 20..56) */
  sample_pixel(fb.data(), pw, ph, 225, 22, px); CHECK(color_near(px, 26, 179, 51, 4), "P1-2 capsule clip top straight edge inside");
  sample_pixel(fb.data(), pw, ph, 225, 54, px); CHECK(color_near(px, 26, 179, 51, 4), "P1-2 capsule clip bottom straight edge inside");
  sample_pixel(fb.data(), pw, ph, 205, 38, px); CHECK(color_near(px, 26, 179, 51, 4), "P1-2 capsule clip left semicircle inside");
  sample_pixel(fb.data(), pw, ph, 202, 22, px); CHECK(color_near(px, 255, 255, 255, 0), "P1-2 capsule clip corner outside semicircle");

  /* Shape 3a & 3b: Asymmetric sharp top / rounded bottom + asymmetric CSS proportional scaling */
  sample_pixel(fb.data(), pw, ph, 22, 92, px); CHECK(color_near(px, 153, 26, 179, 4), "P1-2 sharp top-left right angle filled");
  sample_pixel(fb.data(), pw, ph, 137, 92, px); CHECK(color_near(px, 153, 26, 179, 4), "P1-2 sharp top-right right angle filled");
  sample_pixel(fb.data(), pw, ph, 21, 128, px); CHECK(color_near(px, 255, 255, 255, 0), "P1-2 bottom-left stays rounded outside");
  sample_pixel(fb.data(), pw, ph, 138, 128, px); CHECK(color_near(px, 255, 255, 255, 0), "P1-2 bottom-right stays rounded outside");
  sample_pixel(fb.data(), pw, ph, 260, 92, px); CHECK(color_near(px, 153, 26, 179, 4), "P1-2 asymmetric CSS top straight segment [248,272] inside");
  sample_pixel(fb.data(), pw, ph, 260, 108, px); CHECK(color_near(px, 153, 26, 179, 4), "P1-2 asymmetric CSS center inside");
  sample_pixel(fb.data(), pw, ph, 212, 95, px); CHECK(color_near(px, 255, 255, 255, 0), "P1-2 asymmetric CSS tl=(48,24) outer corner white");
  sample_pixel(fb.data(), pw, ph, 203, 123, px); CHECK(color_near(px, 255, 255, 255, 0), "P1-2 asymmetric CSS bl=(12,12) outer corner white");

  /* Wire protocol parity: single-axis zero corner (20, 0) is rejected at wire decode boundary (while host compute_effective_corner_radii also converges rx<=0||ry<=0 defensively). */
  win_wire_buf_t df_zero;
  ww_begin_df(&df_zero, 400.0, 260.0);
  {
    size_t s = df_zero.len;
    ww_i32(&df_zero, PRISM_LOCUS_OP_DRAW_ROUNDED_RECT_FILL);
    ww_i32(&df_zero, 0);
    ww_rect(&df_zero, 20.0, 90.0, 120.0, 40.0);
    ww_radii(&df_zero, 20.0, 0.0, 0.0, 20.0, 14.0, 14.0, 14.0, 14.0);
    ww_paint_solid(&df_zero, 0.6, 0.1, 0.7, 1.0);
    ww_patch_i32(&df_zero, s + 4, static_cast<int32_t>(df_zero.len - s));
  }
  CHECK_EQ_I32(ww_rasterize_df(host, &df_zero, 1), PRISM_ERR_INVALID_VALUE,
               "P1-2 wire decoder rejects single-axis-zero corner cleanly");

  /* Shape 4: Capsule fill + Center stroke (20..140, 170..206, sw=4) */
  sample_pixel(fb.data(), pw, ph, 45, 170, px); CHECK(color_near(px, 230, 26, 26, 4), "P1-2 capsule center stroke sits on top straight edge");
  sample_pixel(fb.data(), pw, ph, 45, 206, px); CHECK(color_near(px, 230, 26, 26, 4), "P1-2 capsule center stroke sits on bottom straight edge");
  sample_pixel(fb.data(), pw, ph, 45, 176, px); CHECK(color_near(px, 26, 77, 230, 4), "P1-2 capsule fill directly beneath top straight stroke");
  sample_pixel(fb.data(), pw, ph, 20, 188, px); CHECK(color_near(px, 230, 26, 26, 4), "P1-2 capsule center stroke sits on left semicircle apex");
  sample_pixel(fb.data(), pw, ph, 21, 171, px); CHECK(color_near(px, 255, 255, 255, 0), "P1-2 capsule stroke+fill corner outside semicircle white");

  /* Shape 5: Capsule outer BoxShadow (200..320, 170..206, spread=6) */
  sample_pixel(fb.data(), pw, ph, 225, 167, px); CHECK(color_near(px, 51, 51, 51, 4), "P1-2 capsule shadow fills spread band above straight top edge");
  sample_pixel(fb.data(), pw, ph, 225, 173, px); CHECK(color_near(px, 255, 255, 255, 0), "P1-2 capsule shadow strictly excluded inside straight top edge (no ellipse bleed)");
  sample_pixel(fb.data(), pw, ph, 203, 173, px); CHECK(color_near(px, 51, 51, 51, 4), "P1-2 capsule shadow fills corner between r=18 box and r=24 spread");
  sample_pixel(fb.data(), pw, ph, 195, 165, px); CHECK(color_near(px, 255, 255, 255, 0), "P1-2 outside spread shadow stays white");

  prism_session_diagnostics_t diag = {};
  prism_windows_host_stats_t st = {};
  CHECK_EQ_I32(static_cast<int32_t>(prism_windows_host_destroy(host, &diag, &st)), 0, "P1-2 host leaked == 0");
  CHECK_EQ_I32(diag.is_window_strictly_clean, 1, "P1-2 host strictly clean");
  CHECK_EQ_I32(prism_windows_host_global_solid_brush_live_count(), 0, "P1-2 solid_brush_live == 0");
  std::printf("  [ok] hotfix_p1_2_win32_capsule_css_radii (%s, fill+clip+zero_axis+center_stroke+shadow_contour=1)\n",
              label);
}

/* ---- M-03.1 REQ-02/REQ-04/REQ-05/REQ-06/REQ-07 Windows native host closure tests ---- */

struct win_test_menu_action_spec_t {
  int32_t item_id;
  int32_t command_id;
  const char *title;
  int32_t key_tag;
  int32_t key_arg;
  int32_t modifiers;
};

static void write_u16_le_ascii_for_menu(uint8_t *dst, const char *ascii) {
  size_t n = std::strlen(ascii);
  for (size_t i = 0; i < n; i++) {
    uint16_t u = static_cast<uint16_t>(static_cast<unsigned char>(ascii[i]));
    dst[i * 2U + 0U] = static_cast<uint8_t>(u & 0xFFU);
    dst[i * 2U + 1U] = static_cast<uint8_t>((u >> 8) & 0xFFU);
  }
}

static size_t build_single_root_menu_update_for_win_test(
    uint8_t *buf,
    size_t cap,
    int32_t seq,
    int32_t root_id,
    const char *root_title,
    const win_test_menu_action_spec_t *actions,
    int32_t action_count) {
  int32_t root_title_len = static_cast<int32_t>(std::strlen(root_title));
  int32_t upserts_off = prism_menu_update_upserts_offset(1, 0);
  int32_t root_rec_bytes = prism_menu_node_record_aligned_bytes(action_count, root_title_len, 0);
  if (upserts_off < 0 || root_rec_bytes < 0) {
    return 0;
  }
  int64_t total = static_cast<int64_t>(upserts_off) + static_cast<int64_t>(root_rec_bytes);
  for (int32_t i = 0; i < action_count; i++) {
    int32_t tlen = static_cast<int32_t>(std::strlen(actions[i].title));
    int32_t rbytes = prism_menu_node_record_aligned_bytes(0, tlen, 0);
    if (rbytes < 0) {
      return 0;
    }
    total += static_cast<int64_t>(rbytes);
  }
  if (static_cast<size_t>(total) > cap) {
    return 0;
  }
  std::memset(buf, 0, static_cast<size_t>(total));

  write_u32_le(buf + 0, PRISM_MENU_UPDATE_MAGIC);
  write_i32_le(buf + 4, PRISM_PROTOCOL_VERSION);
  write_i32_le(buf + 8, static_cast<int32_t>(total));
  write_i32_le(buf + 12, seq);
  write_i32_le(buf + 16, PRISM_MENU_UPDATE_FLAG_FULL_RESET);
  write_i32_le(buf + 20, 1);
  write_i32_le(buf + 24, 0);
  write_i32_le(buf + 28, 1 + action_count);
  write_i32_le(buf + 32, root_id);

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
    write_i32_le(rp + static_cast<size_t>(i) * 4U, actions[i].item_id);
  }
  write_u16_le_ascii_for_menu(rp + static_cast<size_t>(action_count) * 4U, root_title);
  p += root_rec_bytes;

  for (int32_t i = 0; i < action_count; i++) {
    int32_t tlen = static_cast<int32_t>(std::strlen(actions[i].title));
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
    write_u16_le_ascii_for_menu(p + PRISM_MENU_NODE_HEADER_BYTES, actions[i].title);
    p += rbytes;
  }
  return static_cast<size_t>(total);
}

static void test_m03_1_req02_windows_altgr_processkey_and_vsync_pointer_move_capture(void) {
  g_tests_run += 1;

  /* Part A & B: AltGr printable WM_CHAR delivery + Ctrl/Meta control rejection + VK_PROCESSKEY filtering */
  prism_windows_host_config_t cfg = prism_windows_host_default_config(PRISM_APP_KIND_WORKSPACE);
  cfg.logical_width = 960.0;
  cfg.logical_height = 600.0;
  cfg.scale_factor = 1.0;

  prism_windows_host_t *host = prism_windows_host_create(&cfg);
  CHECK(host != nullptr, "req02: create workspace host");
  CHECK_EQ_I32(prism_windows_host_render_frame(host), PRISM_OK, "req02: frame 0 ok");
  CHECK_EQ_I32(
      prism_windows_host_send_workspace_action(host, PRISM_WORKSPACE_ACTION_FOCUS_EDITOR, 0, 0),
      PRISM_OK,
      "req02: focus editor");
  CHECK_EQ_I32(prism_windows_host_send_win32_key_down(host, VK_END, 0, 0), PRISM_OK, "req02: End");

  const int32_t kAltGr = PRISM_MODIFIER_CTRL | PRISM_MODIFIER_ALT;
  CHECK_EQ_I32(prism_windows_host_send_win32_char(host, static_cast<uint16_t>('@'), kAltGr),
               PRISM_OK, "req02: AltGr '@' ok");
  CHECK_EQ_I32(prism_windows_host_send_win32_char(host, 0x20ACU, kAltGr),
               PRISM_OK, "req02: AltGr '€' ok");
  CHECK_EQ_I32(
      prism_windows_host_send_win32_char(host, 0x00C9U, kAltGr | PRISM_MODIFIER_SHIFT),
      PRISM_OK, "req02: Shift+AltGr 'É' ok");
  CHECK_EQ_I32(prism_windows_host_send_win32_char(host, 0xD83DU, kAltGr),
               PRISM_OK, "req02: AltGr high surrogate ok");
  CHECK_EQ_I32(prism_windows_host_send_win32_char(host, 0xDE80U, kAltGr),
               PRISM_OK, "req02: AltGr low surrogate ok");

  prism_workspace_snapshot_t snap = {};
  CHECK_EQ_I32(prism_windows_host_query_workspace_snapshot(host, &snap), PRISM_OK, "req02: snap after AltGr");
  const uint16_t exp_altgr[10] = {'H', 'e', 'l', 'l', 'o', '@', 0x20ACU, 0x00C9U, 0xD83DU, 0xDE80U};
  CHECK(u16_equals_units(snap.editor_text_utf16, snap.editor_text_utf16_len, exp_altgr, 10),
        "req02: AltGr printable chars ('@', '€', 'É', 🚀) inserted cleanly");

  prism_windows_host_stats_t st_ag = prism_windows_host_get_stats(host);
  CHECK_EQ_I32(st_ag.wm_char_altgr_events_dispatched, 4, "req02: 4 AltGr char events dispatched");

  /* Negative controls: AltGr+control, Ctrl+Alt+Meta, pure Ctrl, pure Meta must all be blocked */
  CHECK_EQ_I32(prism_windows_host_send_win32_char(host, 0x0003U, kAltGr), PRISM_OK, "req02: AltGr+0x03 ignored");
  CHECK_EQ_I32(prism_windows_host_send_win32_char(host, 0x001BU, kAltGr), PRISM_OK, "req02: AltGr+0x1B ignored");
  CHECK_EQ_I32(prism_windows_host_send_win32_char(host, 0x007FU, kAltGr), PRISM_OK, "req02: AltGr+0x7F ignored");
  CHECK_EQ_I32(
      prism_windows_host_send_win32_char(host, static_cast<uint16_t>('@'), kAltGr | PRISM_MODIFIER_META),
      PRISM_OK, "req02: Ctrl+Alt+Meta '@' ignored");
  CHECK_EQ_I32(
      prism_windows_host_send_win32_char(host, static_cast<uint16_t>('@'), PRISM_MODIFIER_CTRL),
      PRISM_OK, "req02: pure Ctrl '@' ignored");
  CHECK_EQ_I32(
      prism_windows_host_send_win32_char(host, 0x0001U, PRISM_MODIFIER_CTRL),
      PRISM_OK, "req02: pure Ctrl+A control char ignored");
  CHECK_EQ_I32(
      prism_windows_host_send_win32_char(host, static_cast<uint16_t>('a'), PRISM_MODIFIER_META),
      PRISM_OK, "req02: pure Meta 'a' ignored");

  CHECK_EQ_I32(prism_windows_host_query_workspace_snapshot(host, &snap), PRISM_OK, "req02: snap after neg controls");
  CHECK(u16_equals_units(snap.editor_text_utf16, snap.editor_text_utf16_len, exp_altgr, 10),
        "req02: negative control WM_CHAR messages did not mutate editor");
  CHECK_EQ_I32(prism_windows_host_get_stats(host).wm_char_altgr_events_dispatched, 4,
               "req02: negative controls did not increment altgr dispatched count");

  /* Part B: VK_PROCESSKEY (0xE5) IME pseudo-key noise filtering */
  prism_windows_host_stats_t st_pre_pk = prism_windows_host_get_stats(host);
  HWND hwnd = prism_windows_host_get_hwnd(host);
  CHECK_EQ_I32(prism_windows_host_send_win32_key_down(host, VK_PROCESSKEY, 0, 0),
               PRISM_OK, "req02: VK_PROCESSKEY down filtered");
  CHECK_EQ_I32(prism_windows_host_send_win32_key_down(host, VK_PROCESSKEY, PRISM_MODIFIER_SHIFT, 1),
               PRISM_OK, "req02: VK_PROCESSKEY repeat filtered");
  CHECK_EQ_I32(prism_windows_host_send_win32_key_up(host, VK_PROCESSKEY, 0),
               PRISM_OK, "req02: VK_PROCESSKEY up filtered");
  (void)SendMessageW(hwnd, WM_SYSKEYDOWN, static_cast<WPARAM>(VK_PROCESSKEY), 1);

  prism_windows_host_stats_t st_post_pk = prism_windows_host_get_stats(host);
  CHECK_EQ_I32(st_post_pk.wm_keydown_processkey_filtered, st_pre_pk.wm_keydown_processkey_filtered + 4,
               "req02: 4 VK_PROCESSKEY messages filtered");
  CHECK_EQ_I32(st_post_pk.wm_key_events_handled, st_pre_pk.wm_key_events_handled,
               "req02: 0 VK_PROCESSKEY events dispatched to MoonBit");
  CHECK_EQ_I32(st_post_pk.commit_calls, st_pre_pk.commit_calls,
               "req02: VK_PROCESSKEY triggered 0 redundant frames");

  prism_session_diagnostics_t diag1 = {};
  prism_windows_host_stats_t final1 = {};
  CHECK_EQ_I32(static_cast<int32_t>(prism_windows_host_destroy(host, &diag1, &final1)), 0,
               "req02 part A/B leaked 0");
  CHECK_EQ_I32(diag1.is_strictly_clean, 1, "req02 part A/B strictly clean");

  /* Part C: vsync_coalescing=1 PointerMove capture sync (SetCapture & ReleaseCapture) + 100->1 coalescing */
  prism_windows_host_config_t vcfg = prism_windows_host_onscreen_config(PRISM_APP_KIND_WORKSPACE);
  vcfg.logical_width = 960.0;
  vcfg.logical_height = 600.0;
  vcfg.scale_factor = 1.0;
  vcfg.vsync_coalescing = 1;
  vcfg.caret_blink_interval_ms = 0;

  prism_windows_host_t *vhost = prism_windows_host_create(&vcfg);
  CHECK(vhost != nullptr, "req02: create vsync capture host");
  CHECK_EQ_I32(prism_windows_host_render_frame(vhost), PRISM_OK, "req02: vsync frame 0");
  uint64_t wh = prism_windows_host_get_window_handle(vhost);
  int32_t commits0 = prism_windows_host_get_stats(vhost).commit_calls;
  int32_t set_cap0 = prism_windows_host_get_stats(vhost).set_capture_calls;
  int32_t rel_cap0 = prism_windows_host_get_stats(vhost).release_capture_calls;

  /* Simulate MoonBit pointer capture transition observed on coalesced PointerMove */
  prism_host_event_t ev_down = prism_event_pointer_down(0, 224.0, 200.0, PRISM_MOUSE_BUTTON_LEFT, 1, 0);
  CHECK_EQ_I32(prism_bridge_window_dispatch_event_only(wh, &ev_down), PRISM_OK,
               "req02: raw split down acquires MoonBit capture");
  CHECK_EQ_I32(prism_windows_host_send_win32_mouse_move(vhost, 280.0, 200.0, 0), PRISM_OK,
               "req02: coalesced WM_MOUSEMOVE syncs SetCapture");
  prism_windows_host_stats_t vst1 = prism_windows_host_get_stats(vhost);
  CHECK_EQ_I32(vst1.commit_calls, commits0, "req02: PointerMove stayed VSync-coalesced");
  CHECK_EQ_I32(vst1.has_pointer_capture, 1, "req02: PointerMove synced has_pointer_capture == 1");
  CHECK_EQ_I32(vst1.set_capture_calls, set_cap0 + 1, "req02: PointerMove immediately called SetCapture");

  prism_host_event_t ev_up = prism_event_pointer_up(0, 280.0, 200.0, PRISM_MOUSE_BUTTON_LEFT, 1, 0);
  CHECK_EQ_I32(prism_bridge_window_dispatch_event_only(wh, &ev_up), PRISM_OK,
               "req02: raw split up releases MoonBit capture");
  CHECK_EQ_I32(prism_windows_host_send_win32_mouse_move(vhost, 290.0, 200.0, 0), PRISM_OK,
               "req02: coalesced WM_MOUSEMOVE syncs ReleaseCapture");
  prism_windows_host_stats_t vst2 = prism_windows_host_get_stats(vhost);
  CHECK_EQ_I32(vst2.commit_calls, commits0, "req02: PointerMove release stayed VSync-coalesced");
  CHECK_EQ_I32(vst2.has_pointer_capture, 0, "req02: PointerMove synced has_pointer_capture == 0");
  CHECK_EQ_I32(vst2.release_capture_calls, rel_cap0 + 1,
               "req02: PointerMove immediately called ReleaseCapture");

  /* Verify 100 consecutive WM_MOUSEMOVE events still coalesce to 1 commit with 0 extra capture calls */
  for (int32_t i = 0; i < 100; i++) {
    double x = 320.0 + static_cast<double>(i % 20);
    double y = 180.0 + static_cast<double>(i % 10);
    CHECK_EQ_I32(prism_windows_host_send_win32_mouse_move(vhost, x, y, 0), PRISM_OK,
                 "req02: coalesced burst move");
  }
  prism_windows_host_stats_t vst3 = prism_windows_host_get_stats(vhost);
  CHECK_EQ_I32(vst3.commit_calls, commits0, "req02: 100 moves produced 0 immediate commits");
  CHECK_EQ_I32(vst3.set_capture_calls, set_cap0 + 1, "req02: 0 spurious SetCapture in 100 moves");
  CHECK_EQ_I32(vst3.release_capture_calls, rel_cap0 + 1, "req02: 0 spurious ReleaseCapture in 100 moves");
  int32_t rendered = 0;
  CHECK_EQ_I32(prism_windows_host_tick_vsync(vhost, &rendered), PRISM_OK, "req02: tick_vsync ok");
  CHECK_EQ_I32(rendered, 1, "req02: 100 moves committed in 1 frame");
  CHECK_EQ_I32(prism_windows_host_get_stats(vhost).commit_calls, commits0 + 1, "req02: exactly +1 commit");

  prism_session_diagnostics_t diag2 = {};
  prism_windows_host_stats_t final2 = {};
  CHECK_EQ_I32(static_cast<int32_t>(prism_windows_host_destroy(vhost, &diag2, &final2)), 0,
               "req02 part C leaked 0");
  CHECK_EQ_I32(diag2.is_strictly_clean, 1, "req02 part C strictly clean");
  CHECK_EQ_I32(prism_windows_host_global_swapchain_live_count(), 0, "req02 swapchain_live == 0");

  std::printf(
      "  [ok] m03_1_req02_windows_altgr_processkey_and_vsync_pointer_move_capture "
      "(altgr=%d, processkey_filtered=%d, set_cap=%d, rel_cap=%d)\n",
      final1.wm_char_altgr_events_dispatched,
      final1.wm_keydown_processkey_filtered,
      final2.set_capture_calls,
      final2.release_capture_calls);
}

static void test_m03_1_req04_windows_vsync_ime_candidate_sync_after_render_frame(void) {
  g_tests_run += 1;

  prism_windows_host_config_t cfg = prism_windows_host_onscreen_config(PRISM_APP_KIND_WORKSPACE);
  cfg.logical_width = 960.0;
  cfg.logical_height = 600.0;
  cfg.scale_factor = 1.0;
  cfg.vsync_coalescing = 1;
  cfg.caret_blink_interval_ms = 0;

  prism_windows_host_t *host = prism_windows_host_create(&cfg);
  CHECK(host != nullptr, "req04: create vsync IME host");

  test_imm_harness imm;
  std::memset(&imm, 0, sizeof(imm));
  prism_win_imm_ops_t imm_ops = make_test_imm_ops(&imm);
  CHECK_EQ_I32(prism_windows_host_set_imm_ops(host, &imm_ops), PRISM_OK, "req04: install IMM ops");
  CHECK_EQ_I32(prism_windows_host_render_frame(host), PRISM_OK, "req04: frame 0");
  CHECK_EQ_I32(
      prism_windows_host_send_workspace_action(host, PRISM_WORKSPACE_ACTION_FOCUS_EDITOR, 0, 0),
      PRISM_OK, "req04: focus editor");
  CHECK_EQ_I32(prism_windows_host_send_win32_key_down(host, VK_END, 0, 0), PRISM_OK, "req04: End");
  int32_t rendered = 0;
  CHECK_EQ_I32(prism_windows_host_tick_vsync(host, &rendered), PRISM_OK, "req04: sync End");

  const uint16_t u16_short[2] = {0x4E2DU, 0x6587U}; /* 中文 */
  const uint16_t u16_long[8] = {
      0x4E2DU, 0x6587U, 0x62FCU, 0x97F3U, 0x6D4BU, 0x8BD5U, 0x8F93U, 0x5165U}; /* 中文拼音测试输入 */

  /* 1. Start composition under vsync_coalescing=1 and verify render_frame syncs ImmSetCandidateWindow */
  imm.comp_str = u16_short;
  imm.comp_len = 2;
  imm.cursor_pos = 2;
  CHECK_EQ_I32(prism_windows_host_send_win32_ime_start(host), PRISM_OK, "req04: IME start");
  CHECK_EQ_I32(prism_windows_host_send_win32_ime_composition(host, GCS_COMPSTR | GCS_CURSORPOS),
               PRISM_OK, "req04: coalesced short comp");
  int32_t cand_calls_before_t1 = imm.set_cand_calls;
  rendered = 0;
  CHECK_EQ_I32(prism_windows_host_tick_vsync(host, &rendered), PRISM_OK, "req04: tick 1");
  CHECK_EQ_I32(rendered, 1, "req04: tick 1 rendered");
  CHECK(imm.set_cand_calls > cand_calls_before_t1,
        "req04: render_frame synced ImmSetCandidateWindow after short composition layout");

  prism_interaction_state_t ist1 = {};
  prism_win_imm_candidate_record_t cand1 = {};
  CHECK_EQ_I32(prism_windows_host_query_interaction_state(host, &ist1), PRISM_OK, "req04: ist1");
  CHECK_EQ_I32(prism_windows_host_get_last_ime_candidate(host, &cand1), PRISM_OK, "req04: cand1");
  CHECK_EQ_I32(cand1.valid, 1, "req04: cand1 valid");
  int32_t exp1_x = static_cast<int32_t>(std::llround(ist1.ime_candidate_rect.x));
  int32_t exp1_y = static_cast<int32_t>(std::llround(ist1.ime_candidate_rect.y + ist1.ime_candidate_rect.height));
  CHECK(std::abs(cand1.pt_x - exp1_x) <= 1 && std::abs(cand1.pt_y - exp1_y) <= 1,
        "req04: cand1 matches post-layout ime_candidate_rect");

  /* 2. Extend composition string under vsync_coalescing=1 -> candidate caret X advances immediately on tick */
  imm.comp_str = u16_long;
  imm.comp_len = 8;
  imm.cursor_pos = 8;
  CHECK_EQ_I32(prism_windows_host_send_win32_ime_composition(host, GCS_COMPSTR | GCS_CURSORPOS),
               PRISM_OK, "req04: coalesced long comp");
  int32_t cand_calls_before_t2 = imm.set_cand_calls;
  rendered = 0;
  CHECK_EQ_I32(prism_windows_host_tick_vsync(host, &rendered), PRISM_OK, "req04: tick 2");
  CHECK_EQ_I32(rendered, 1, "req04: tick 2 rendered");
  CHECK(imm.set_cand_calls > cand_calls_before_t2,
        "req04: render_frame synced ImmSetCandidateWindow after extended composition");

  prism_interaction_state_t ist2 = {};
  prism_win_imm_candidate_record_t cand2 = {};
  CHECK_EQ_I32(prism_windows_host_query_interaction_state(host, &ist2), PRISM_OK, "req04: ist2");
  CHECK_EQ_I32(prism_windows_host_get_last_ime_candidate(host, &cand2), PRISM_OK, "req04: cand2");
  int32_t exp2_x = static_cast<int32_t>(std::llround(ist2.ime_candidate_rect.x));
  int32_t exp2_y = static_cast<int32_t>(std::llround(ist2.ime_candidate_rect.y + ist2.ime_candidate_rect.height));
  int32_t dx = cand2.pt_x - cand1.pt_x;
  CHECK(std::abs(cand2.pt_x - exp2_x) <= 1 && std::abs(cand2.pt_y - exp2_y) <= 1,
        "req04: cand2 matches post-layout extended ime_candidate_rect");
  CHECK(dx > 20, "req04: extended marked text immediately advanced candidate pt_x on VSync render");

  /* 3. Scroll +24px under vsync_coalescing=1 -> zero 1-frame lag after tick_vsync */
  CHECK_EQ_I32(prism_windows_host_send_win32_mouse_wheel(host, 400.0, 200.0, 0.0, 24.0, 0),
               PRISM_OK, "req04: coalesced wheel +24px");
  int32_t cand_calls_before_t3 = imm.set_cand_calls;
  rendered = 0;
  CHECK_EQ_I32(prism_windows_host_tick_vsync(host, &rendered), PRISM_OK, "req04: tick 3");
  CHECK_EQ_I32(rendered, 1, "req04: tick 3 rendered");
  CHECK(imm.set_cand_calls > cand_calls_before_t3,
        "req04: render_frame synced ImmSetCandidateWindow after coalesced scroll");

  prism_interaction_state_t ist3 = {};
  prism_win_imm_candidate_record_t cand3 = {};
  CHECK_EQ_I32(prism_windows_host_query_interaction_state(host, &ist3), PRISM_OK, "req04: ist3");
  CHECK_EQ_I32(prism_windows_host_get_last_ime_candidate(host, &cand3), PRISM_OK, "req04: cand3");
  int32_t exp3_y = static_cast<int32_t>(std::llround(ist3.ime_candidate_rect.y + ist3.ime_candidate_rect.height));
  int32_t dy = cand2.pt_y - cand3.pt_y;
  CHECK(std::abs(cand3.pt_y - exp3_y) <= 1, "req04: cand3 pt_y matches post-scroll layout");
  CHECK(dy >= 20 && dy <= 28, "req04: cand3 shifted upward ~24px with zero 1-frame lag");
  CHECK_EQ_I32(static_cast<int32_t>(imm.last_cand.ptCurrentPos.y), cand3.pt_y,
               "req04: harness recorded exact post-scroll ptCurrentPos.y");

  CHECK_EQ_I32(prism_windows_host_send_win32_ime_end(host), PRISM_OK, "req04: IME end");

  prism_session_diagnostics_t final_diag = {};
  prism_windows_host_stats_t final_stats = {};
  CHECK_EQ_I32(static_cast<int32_t>(prism_windows_host_destroy(host, &final_diag, &final_stats)), 0,
               "req04 leaked 0");
  CHECK_EQ_I32(final_diag.is_strictly_clean, 1, "req04 strictly clean");
  CHECK_EQ_I32(final_stats.dw_live_count, 0, "req04 dw_live == 0");
  CHECK_EQ_I32(prism_windows_host_global_swapchain_live_count(), 0, "req04 swapchain_live == 0");

  std::printf(
      "  [ok] m03_1_req04_windows_vsync_ime_candidate_sync_after_render_frame "
      "(cand_calls=%d, dx=%d, dy=%d)\n",
      imm.set_cand_calls,
      dx,
      dy);
}

static void test_m03_1_req05_windows_run_loop_device_loss_auto_recovery(
    prism_windows_backend_t backend,
    const char *label) {
  g_tests_run += 1;

  prism_windows_host_config_t cfg = prism_windows_host_onscreen_config(PRISM_APP_KIND_COUNTER);
  cfg.logical_width = 400.0;
  cfg.logical_height = 300.0;
  cfg.scale_factor = 1.0;
  cfg.requested_backend = backend;
  cfg.vsync_coalescing = 1;
  cfg.caret_blink_interval_ms = 0;

  prism_windows_host_t *host = prism_windows_host_create(&cfg);
  CHECK(host != nullptr, "req05: create host");
  CHECK_EQ_I32(prism_windows_host_render_frame(host), PRISM_OK, "req05: cold render 0");

  int32_t pw = 0, ph = 0;
  prism_windows_host_get_physical_size(host, &pw, &ph);
  const size_t px_bytes = static_cast<size_t>(pw) * static_cast<size_t>(ph) * 4U;
  std::vector<uint8_t> px_ref(px_bytes, 0);
  std::vector<uint8_t> px_cur(px_bytes, 0);
  CHECK_EQ_I32(prism_windows_host_read_pixels(host, px_ref.data(), px_ref.size()), PRISM_OK,
               "req05: read reference pixels");

  /* Phase 1: Entry auto-recovery inside prism_windows_host_run_loop */
  CHECK_EQ_I32(prism_windows_host_inject_device_removed(host), PRISM_OK, "req05: inject loss 1");
  CHECK_EQ_I32(prism_windows_host_send_win32_mouse_move(host, 5.0, 5.0, 0), PRISM_OK,
               "req05: mark dirty for entry recovery");
  CHECK_EQ_I32(prism_windows_host_run_loop(host, 1, 3000), PRISM_OK,
               "req05: run_loop entry auto-recovered DEVICE_LOST");

  prism_windows_host_stats_t st1 = prism_windows_host_get_stats(host);
  CHECK_EQ_I32(st1.run_loop_timed_out, 0, "req05: entry recovery did not time out");
  CHECK_EQ_I32(st1.device_auto_recovery_attempts, 1, "req05: entry attempts == 1");
  CHECK_EQ_I32(st1.device_auto_recovery_failures, 0, "req05: entry failures == 0");
  CHECK_EQ_I32(st1.device_recovery_count, 1, "req05: entry device_recovery_count == 1");
  CHECK_EQ_I32(st1.device_recovery_halted, 0, "req05: entry halted == 0");
  CHECK(st1.vsync_frames_rendered >= 1, "req05: entry recovery counted in vsync_frames_rendered");
  CHECK_EQ_I32(prism_windows_host_read_pixels(host, px_cur.data(), px_cur.size()), PRISM_OK,
               "req05: read pixels after entry recovery");
  CHECK_EQ_I32(count_differing_pixels(px_ref.data(), px_cur.data(), pw, ph, 0, 0, pw, ph), 0,
               "req05: entry recovery pixels byte-exact with cold render");

  /* Phase 2: Mid-loop VSync timer step auto-recovery */
  HWND hwnd = prism_windows_host_get_hwnd(host);
  int32_t vsync_before_mid = st1.vsync_frames_rendered;
  CHECK_EQ_I32(prism_windows_host_inject_device_removed(host), PRISM_OK, "req05: inject loss 2");
  CHECK_EQ_I32(prism_windows_host_send_win32_mouse_move(host, 5.0, 5.0, 0), PRISM_OK,
               "req05: mark dirty for mid-loop recovery");
  (void)SendMessageW(hwnd, WM_TIMER, static_cast<WPARAM>(1U), 0);

  prism_windows_host_stats_t st2 = prism_windows_host_get_stats(host);
  CHECK_EQ_I32(st2.device_auto_recovery_attempts, 2, "req05: mid-loop attempts == 2");
  CHECK_EQ_I32(st2.device_auto_recovery_failures, 0, "req05: mid-loop failures == 0");
  CHECK_EQ_I32(st2.device_recovery_count, 2, "req05: mid-loop device_recovery_count == 2");
  CHECK_EQ_I32(st2.device_recovery_halted, 0, "req05: mid-loop halted == 0");
  CHECK_EQ_I32(st2.vsync_frames_rendered, vsync_before_mid + 1,
               "req05: mid-loop recovery incremented vsync_frames_rendered");
  CHECK_EQ_I32(prism_windows_host_read_pixels(host, px_cur.data(), px_cur.size()), PRISM_OK,
               "req05: read pixels after mid-loop recovery");
  CHECK_EQ_I32(count_differing_pixels(px_ref.data(), px_cur.data(), pw, ph, 0, 0, pw, ph), 0,
               "req05: mid-loop recovery pixels byte-exact with cold render");

  /* Phase 3: Persistent failure stops after 3 consecutive failures (anti-infinite-loop guard) */
  CHECK_EQ_I32(prism_windows_host_set_fail_device_recovery_for_test(host, 1), PRISM_OK,
               "req05: arm forced recovery failure");
  CHECK_EQ_I32(prism_windows_host_inject_device_removed(host), PRISM_OK, "req05: inject persistent loss");
  for (int32_t i = 0; i < 5; i++) {
    CHECK_EQ_I32(prism_windows_host_send_win32_mouse_move(host, 5.0, 5.0, 0), PRISM_OK,
                 "req05: mark dirty under persistent failure");
    (void)SendMessageW(hwnd, WM_TIMER, static_cast<WPARAM>(1U), 0);
  }
  prism_windows_host_stats_t st3 = prism_windows_host_get_stats(host);
  CHECK_EQ_I32(st3.device_auto_recovery_attempts, 5, "req05: attempts capped at 2 + 3 == 5");
  CHECK_EQ_I32(st3.device_auto_recovery_failures, 3, "req05: failures capped at 3");
  CHECK_EQ_I32(st3.device_recovery_halted, 1, "req05: halted == 1 after 3 consecutive failures");
  CHECK_EQ_I32(st3.last_device_recovery_error, PRISM_ERR_WINDOWS_DEVICE_LOST,
               "req05: last_device_recovery_error recorded");
  CHECK_EQ_I32(st3.vsync_timer_active, 0, "req05: vsync timer disarmed while halted");

  /* Entering run_loop while halted returns error immediately without spinning or extra attempts */
  CHECK_EQ_I32(prism_windows_host_run_loop(host, 3, 500), PRISM_ERR_WINDOWS_DEVICE_LOST,
               "req05: run_loop fails fast while halted");
  prism_windows_host_stats_t st3b = prism_windows_host_get_stats(host);
  CHECK_EQ_I32(st3b.device_auto_recovery_attempts, 5, "req05: halted run_loop made 0 extra attempts");
  CHECK_EQ_I32(st3b.run_loop_timed_out, 0, "req05: halted run_loop did not spin until timeout");

  /* Phase 4: Manual recovery resets halt state and re-enables auto-recovery */
  CHECK_EQ_I32(prism_windows_host_set_fail_device_recovery_for_test(host, 0), PRISM_OK,
               "req05: disarm forced failure");
  CHECK_EQ_I32(prism_windows_host_recover_device(host), PRISM_OK, "req05: manual recover resets halt");
  prism_windows_host_stats_t st4 = prism_windows_host_get_stats(host);
  CHECK_EQ_I32(st4.device_recovery_halted, 0, "req05: halted cleared after manual recover");
  CHECK_EQ_I32(st4.last_device_recovery_error, PRISM_OK, "req05: last error cleared");

  CHECK_EQ_I32(prism_windows_host_inject_device_removed(host), PRISM_OK, "req05: inject post-reset loss");
  CHECK_EQ_I32(prism_windows_host_send_win32_mouse_move(host, 5.0, 5.0, 0), PRISM_OK,
               "req05: dirty post-reset");
  (void)SendMessageW(hwnd, WM_TIMER, static_cast<WPARAM>(1U), 0);
  prism_windows_host_stats_t st5 = prism_windows_host_get_stats(host);
  CHECK_EQ_I32(st5.device_auto_recovery_attempts, 6, "req05: post-reset auto-recovery ran");
  CHECK_EQ_I32(st5.device_recovery_halted, 0, "req05: post-reset remains healthy");

  prism_session_diagnostics_t final_diag = {};
  prism_windows_host_stats_t final_stats = {};
  CHECK_EQ_I32(static_cast<int32_t>(prism_windows_host_destroy(host, &final_diag, &final_stats)), 0,
               "req05 leaked 0");
  CHECK_EQ_I32(final_diag.is_strictly_clean, 1, "req05 strictly clean");
  CHECK_EQ_I32(prism_windows_host_global_solid_brush_live_count(), 0, "req05 solid_brush_live == 0");
  CHECK_EQ_I32(prism_windows_host_global_swapchain_live_count(), 0, "req05 swapchain_live == 0");

  std::printf(
      "  [ok] m03_1_req05_windows_run_loop_device_loss_auto_recovery "
      "(%s, attempts=%d, failures=%d, recoveries=%d)\n",
      label,
      final_stats.device_auto_recovery_attempts,
      final_stats.device_auto_recovery_failures,
      final_stats.device_recovery_count);
}

static void test_m03_1_req06_windows_focus_priority_standard_edit_shortcuts(void) {
  g_tests_run += 1;

  CHECK_EQ_I32(prism_windows_menu_live_hmenu_count(), 0, "req06: hmenu_live == 0 before test");
  CHECK_EQ_I32(prism_windows_menu_live_haccel_count(), 0, "req06: haccel_live == 0 before test");

  prism_windows_host_config_t cfg = prism_windows_host_default_config(PRISM_APP_KIND_WORKSPACE);
  cfg.logical_width = 1000.0;
  cfg.logical_height = 600.0;
  cfg.scale_factor = 1.0;

  prism_windows_host_t *host = prism_windows_host_create(&cfg);
  CHECK(host != nullptr, "req06: create host");
  CHECK_EQ_I32(prism_windows_host_render_frame(host), PRISM_OK, "req06: render 0");

  const win_test_menu_action_spec_t specs[11] = {
      {601, PRISM_WORKSPACE_CMD_NEW_ITEM, "Global Copy", PRISM_KEY_CODE_CHAR, 'c', PRISM_MODIFIER_CTRL},
      {602, PRISM_WORKSPACE_CMD_SAVE, "Global Paste", PRISM_KEY_CODE_CHAR, 'v', PRISM_MODIFIER_CTRL},
      {603, PRISM_WORKSPACE_CMD_EXPORT_CSV, "Global Cut", PRISM_KEY_CODE_CHAR, 'x', PRISM_MODIFIER_CTRL},
      {604, PRISM_WORKSPACE_CMD_RESET_SPLIT, "Global Undo", PRISM_KEY_CODE_CHAR, 'z', PRISM_MODIFIER_CTRL},
      {605, 3001, "Global Redo Shift+Z", PRISM_KEY_CODE_CHAR, 'z',
       PRISM_MODIFIER_CTRL | PRISM_MODIFIER_SHIFT},
      {606, 3002, "Global Redo Y", PRISM_KEY_CODE_CHAR, 'y', PRISM_MODIFIER_CTRL},
      {607, 3003, "Global Select All", PRISM_KEY_CODE_CHAR, 'a', PRISM_MODIFIER_CTRL},
      {608, PRISM_WORKSPACE_CMD_TOGGLE_AUTO_SAVE, "Global Save S", PRISM_KEY_CODE_CHAR, 's',
       PRISM_MODIFIER_CTRL},
      {609, 3005, "Global Shift+C", PRISM_KEY_CODE_CHAR, 'c',
       PRISM_MODIFIER_CTRL | PRISM_MODIFIER_SHIFT},
      {610, 3006, "Global Alt+C", PRISM_KEY_CODE_CHAR, 'c',
       PRISM_MODIFIER_CTRL | PRISM_MODIFIER_ALT},
      {611, 3007, "Global F13", PRISM_KEY_CODE_F, 13, PRISM_MODIFIER_CTRL},
  };
  uint8_t wire_buf[8192];
  size_t wire_len = build_single_root_menu_update_for_win_test(
      wire_buf, sizeof(wire_buf), 950, 450, "Edit", specs, 11);
  CHECK(wire_len > 0, "req06: menu wire built");
  CHECK_EQ_I32(
      prism_windows_host_apply_menu_update_for_test(host, wire_buf, static_cast<int32_t>(wire_len)),
      PRISM_OK, "req06: apply conflicting Edit menu");
  CHECK_EQ_I32(prism_windows_host_get_stats(host).menu_decode_errors, 0, "req06: 0 menu decode errors");
  CHECK(prism_windows_host_get_haccel(host) != nullptr, "req06: HACCEL built");

  /* Focus editor -> all 7 standard edit chords must bypass HACCEL while non-edit chords fire HACCEL */
  CHECK_EQ_I32(
      prism_windows_host_send_workspace_action(host, PRISM_WORKSPACE_ACTION_FOCUS_EDITOR, 0, 0),
      PRISM_OK, "req06: focus editor");
  prism_interaction_state_t ist = {};
  CHECK_EQ_I32(prism_windows_host_query_interaction_state(host, &ist), PRISM_OK, "req06: query ist");
  CHECK_EQ_I32(ist.has_focused_editor, 1, "req06: has_focused_editor == 1");

  /* Seed editor text to "HelloPrism" and clipboard to "OLD" */
  CHECK_EQ_I32(prism_windows_host_send_win32_key_down(host, 'A', PRISM_MODIFIER_CTRL, 0),
               PRISM_OK, "req06: seed select all");
  const uint16_t u16_seed[10] = {'H', 'e', 'l', 'l', 'o', 'P', 'r', 'i', 's', 'm'};
  for (int32_t i = 0; i < 10; i++) {
    CHECK_EQ_I32(prism_windows_host_send_win32_char(host, u16_seed[i], 0), PRISM_OK, "req06: seed char");
  }
  const uint16_t u16_old[3] = {'O', 'L', 'D'};
  CHECK_EQ_I32(prism_windows_host_clipboard_write_utf16(host, u16_old, 3), PRISM_OK, "req06: seed clip");

  int32_t menu_cmds0 = prism_windows_host_get_stats(host).menu_commands_dispatched;
  int32_t prio0 = prism_windows_host_get_stats(host).editor_priority_shortcuts_handled;

  /* 1. Direct translate_accelerator check for all 7 standard edit shortcuts + real editor mutations */
  CHECK_EQ_I32(prism_windows_host_translate_accelerator(host, 'A', PRISM_MODIFIER_CTRL), 0,
               "req06: Ctrl+A not hijacked by HACCEL");
  CHECK_EQ_I32(prism_windows_host_send_win32_key_down(host, 'A', PRISM_MODIFIER_CTRL, 0), PRISM_OK,
               "req06: editor Ctrl+A");
  CHECK_EQ_I32(prism_windows_host_query_interaction_state(host, &ist), PRISM_OK, "req06: ist after Ctrl+A");
  CHECK_EQ_I32(ist.selected_start, 0, "req06: Ctrl+A selected_start == 0");
  CHECK_EQ_I32(ist.selected_len, 10, "req06: Ctrl+A selected_len == 10");

  CHECK_EQ_I32(prism_windows_host_translate_accelerator(host, 'C', PRISM_MODIFIER_CTRL), 0,
               "req06: Ctrl+C not hijacked by HACCEL");
  CHECK_EQ_I32(prism_windows_host_send_win32_key_down(host, 'C', PRISM_MODIFIER_CTRL, 0), PRISM_OK,
               "req06: editor Ctrl+C");
  uint16_t cb_buf[32] = {};
  int32_t cb_len = 0;
  CHECK_EQ_I32(prism_windows_host_clipboard_read_utf16(host, cb_buf, 32, &cb_len), PRISM_OK, "req06: read cb");
  CHECK(u16_equals_ascii(cb_buf, cb_len, "HelloPrism"), "req06: Ctrl+C copied HelloPrism");

  CHECK_EQ_I32(prism_windows_host_translate_accelerator(host, 'X', PRISM_MODIFIER_CTRL), 0,
               "req06: Ctrl+X not hijacked by HACCEL");
  CHECK_EQ_I32(prism_windows_host_send_win32_key_down(host, 'X', PRISM_MODIFIER_CTRL, 0), PRISM_OK,
               "req06: editor Ctrl+X");
  prism_workspace_snapshot_t snap = {};
  CHECK_EQ_I32(prism_windows_host_query_workspace_snapshot(host, &snap), PRISM_OK, "req06: snap after Cut");
  CHECK_EQ_I32(snap.editor_text_utf16_len, 0, "req06: Ctrl+X cut all text");

  CHECK_EQ_I32(prism_windows_host_translate_accelerator(host, 'Z', PRISM_MODIFIER_CTRL), 0,
               "req06: Ctrl+Z not hijacked by HACCEL");
  CHECK_EQ_I32(prism_windows_host_send_win32_key_down(host, 'Z', PRISM_MODIFIER_CTRL, 0), PRISM_OK,
               "req06: editor Ctrl+Z");
  CHECK_EQ_I32(prism_windows_host_query_workspace_snapshot(host, &snap), PRISM_OK, "req06: snap after Undo");
  CHECK(u16_equals_ascii(snap.editor_text_utf16, snap.editor_text_utf16_len, "HelloPrism"),
        "req06: Ctrl+Z restored HelloPrism");

  CHECK_EQ_I32(prism_windows_host_translate_accelerator(host, 'Z', PRISM_MODIFIER_CTRL | PRISM_MODIFIER_SHIFT),
               0, "req06: Ctrl+Shift+Z not hijacked by HACCEL");
  CHECK_EQ_I32(prism_windows_host_send_win32_key_down(host, 'Z', PRISM_MODIFIER_CTRL | PRISM_MODIFIER_SHIFT, 0),
               PRISM_OK, "req06: editor Ctrl+Shift+Z");
  CHECK_EQ_I32(prism_windows_host_query_workspace_snapshot(host, &snap), PRISM_OK, "req06: snap after Redo1");
  CHECK_EQ_I32(snap.editor_text_utf16_len, 0, "req06: Ctrl+Shift+Z redid cut");

  CHECK_EQ_I32(prism_windows_host_send_win32_key_down(host, 'Z', PRISM_MODIFIER_CTRL, 0), PRISM_OK,
               "req06: undo before Ctrl+Y");
  CHECK_EQ_I32(prism_windows_host_translate_accelerator(host, 'Y', PRISM_MODIFIER_CTRL), 0,
               "req06: Ctrl+Y not hijacked by HACCEL");
  CHECK_EQ_I32(prism_windows_host_send_win32_key_down(host, 'Y', PRISM_MODIFIER_CTRL, 0), PRISM_OK,
               "req06: editor Ctrl+Y");
  CHECK_EQ_I32(prism_windows_host_query_workspace_snapshot(host, &snap), PRISM_OK, "req06: snap after Redo2");
  CHECK_EQ_I32(snap.editor_text_utf16_len, 0, "req06: Ctrl+Y redid cut");

  CHECK_EQ_I32(prism_windows_host_translate_accelerator(host, 'V', PRISM_MODIFIER_CTRL), 0,
               "req06: Ctrl+V not hijacked by HACCEL");
  CHECK_EQ_I32(prism_windows_host_send_win32_key_down(host, 'V', PRISM_MODIFIER_CTRL, 0), PRISM_OK,
               "req06: editor Ctrl+V");
  CHECK_EQ_I32(prism_windows_host_query_workspace_snapshot(host, &snap), PRISM_OK, "req06: snap after Paste");
  CHECK(u16_equals_ascii(snap.editor_text_utf16, snap.editor_text_utf16_len, "HelloPrism"),
        "req06: Ctrl+V pasted HelloPrism");

  CHECK_EQ_I32(prism_windows_host_get_stats(host).menu_commands_dispatched, menu_cmds0,
               "req06: 0 menu commands hijacked across all 7 edit shortcuts");
  CHECK_EQ_I32(prism_windows_host_get_stats(host).editor_priority_shortcuts_handled, prio0 + 7,
               "req06: 7 editor-priority shortcuts recorded");

  /* 2. Non-edit shortcuts (Ctrl+S, Ctrl+Shift+C, Ctrl+Alt+C, Ctrl+F13) still trigger HACCEL while editor focused */
  CHECK_EQ_I32(prism_windows_host_translate_accelerator(host, 'S', PRISM_MODIFIER_CTRL), 1,
               "req06: Ctrl+S triggers HACCEL even when editor focused");
  CHECK_EQ_I32(prism_windows_host_translate_accelerator(host, 'C', PRISM_MODIFIER_CTRL | PRISM_MODIFIER_SHIFT),
               1, "req06: Ctrl+Shift+C triggers HACCEL");
  CHECK_EQ_I32(prism_windows_host_translate_accelerator(host, 'C', PRISM_MODIFIER_CTRL | PRISM_MODIFIER_ALT),
               1, "req06: Ctrl+Alt+C triggers HACCEL");
  CHECK_EQ_I32(prism_windows_host_translate_accelerator(host, VK_F13, PRISM_MODIFIER_CTRL), 1,
               "req06: Ctrl+F13 triggers HACCEL");
  CHECK_EQ_I32(prism_windows_host_get_stats(host).menu_commands_dispatched, menu_cmds0 + 4,
               "req06: all 4 non-edit accelerators dispatched menu commands");

  /* 3. Live prism_windows_host_run_loop message pump bypasses TranslateAcceleratorW for Ctrl+A/C but keeps Ctrl+S */
  CHECK_EQ_I32(prism_windows_host_clipboard_write_utf16(host, u16_old, 3), PRISM_OK, "req06: reset clip OLD");
  int32_t cmds_pre_loop = prism_windows_host_get_stats(host).menu_commands_dispatched;
  int32_t prio_pre_loop = prism_windows_host_get_stats(host).editor_priority_shortcuts_handled;
  HWND hwnd = prism_windows_host_get_hwnd(host);
  BYTE saved_ks[256] = {};
  BYTE ctrl_ks[256] = {};
  BOOL has_saved = GetKeyboardState(saved_ks);
  if (has_saved) {
    std::memcpy(ctrl_ks, saved_ks, sizeof(ctrl_ks));
  }
  ctrl_ks[VK_CONTROL] = 0x80;
  ctrl_ks[VK_LCONTROL] = 0x80;
  ctrl_ks[VK_RCONTROL] = 0x00;
  ctrl_ks[VK_SHIFT] = 0x00;
  ctrl_ks[VK_LSHIFT] = 0x00;
  ctrl_ks[VK_RSHIFT] = 0x00;
  ctrl_ks[VK_MENU] = 0x00;
  ctrl_ks[VK_LMENU] = 0x00;
  ctrl_ks[VK_RMENU] = 0x00;
  ctrl_ks[VK_LWIN] = 0x00;
  ctrl_ks[VK_RWIN] = 0x00;
  (void)SetKeyboardState(ctrl_ks);
  (void)PostMessageW(hwnd, WM_KEYDOWN, static_cast<WPARAM>('A'), 1);
  (void)PostMessageW(hwnd, WM_KEYDOWN, static_cast<WPARAM>('C'), 1);
  (void)PostMessageW(hwnd, WM_KEYDOWN, static_cast<WPARAM>('S'), 1);
  (void)PostMessageW(hwnd, WM_CLOSE, 0, 0);
  int32_t loop_rc = prism_windows_host_run_loop(host, 0, 2000);
  if (has_saved) {
    (void)SetKeyboardState(saved_ks);
  }
  MSG drain = {};
  while (PeekMessageW(&drain, nullptr, 0, 0, PM_REMOVE)) {
    (void)DispatchMessageW(&drain);
  }
  CHECK_EQ_I32(loop_rc, PRISM_OK, "req06: run_loop message pump exited cleanly");
  CHECK_EQ_I32(prism_windows_host_clipboard_read_utf16(host, cb_buf, 32, &cb_len), PRISM_OK,
               "req06: read clip after run_loop");
  CHECK(u16_equals_ascii(cb_buf, cb_len, "HelloPrism"),
        "req06: run_loop routed Ctrl+A & Ctrl+C to focused editor");
  CHECK_EQ_I32(prism_windows_host_get_stats(host).menu_commands_dispatched, cmds_pre_loop + 1,
               "req06: run_loop fired ONLY Ctrl+S menu command (Ctrl+A/C bypassed HACCEL)");
  CHECK_EQ_I32(prism_windows_host_get_stats(host).editor_priority_shortcuts_handled, prio_pre_loop + 2,
               "req06: run_loop recorded 2 editor-priority bypasses (Ctrl+A, Ctrl+C)");

  /* 4. Unfocused editor (focus moved to non-editor via Tab) -> Ctrl+C fires global HACCEL normally */
  for (int32_t t = 0; t < 8; t++) {
    CHECK_EQ_I32(prism_windows_host_query_interaction_state(host, &ist), PRISM_OK, "req06: query ist tab");
    if (!ist.has_focused_editor) {
      break;
    }
    CHECK_EQ_I32(prism_windows_host_send_win32_key_down(host, VK_TAB, 0, 0), PRISM_OK, "req06: Tab off editor");
  }
  CHECK_EQ_I32(ist.has_focused_editor, 0, "req06: focus moved off editor");
  int32_t cmds_unfocused = prism_windows_host_get_stats(host).menu_commands_dispatched;
  CHECK_EQ_I32(prism_windows_host_translate_accelerator(host, 'C', PRISM_MODIFIER_CTRL), 1,
               "req06: unfocused editor lets Ctrl+C fire global HACCEL");
  CHECK_EQ_I32(prism_windows_host_get_stats(host).menu_commands_dispatched, cmds_unfocused + 1,
               "req06: unfocused Ctrl+C dispatched menu command");

  prism_session_diagnostics_t final_diag = {};
  prism_windows_host_stats_t final_stats = {};
  CHECK_EQ_I32(static_cast<int32_t>(prism_windows_host_destroy(host, &final_diag, &final_stats)), 0,
               "req06 leaked 0");
  CHECK_EQ_I32(final_diag.is_strictly_clean, 1, "req06 strictly clean");
  CHECK_EQ_I32(prism_windows_menu_live_hmenu_count(), 0, "req06 hmenu_live == 0");
  CHECK_EQ_I32(prism_windows_menu_live_haccel_count(), 0, "req06 haccel_live == 0");

  std::printf(
      "  [ok] m03_1_req06_windows_focus_priority_standard_edit_shortcuts "
      "(editor_prio=%d, menu_cmds=%d, hmenu_live=0, haccel_live=0)\n",
      final_stats.editor_priority_shortcuts_handled,
      final_stats.menu_commands_dispatched);
}

static void test_m03_1_req07_windows_idle_vsync_and_caret_blink_focus_gating(void) {
  g_tests_run += 1;

  prism_windows_host_config_t cfg = prism_windows_host_onscreen_config(PRISM_APP_KIND_WORKSPACE);
  cfg.logical_width = 900.0;
  cfg.logical_height = 600.0;
  cfg.scale_factor = 1.0;
  cfg.vsync_coalescing = 1;
  cfg.caret_blink_interval_ms = 40;

  prism_windows_host_t *host = prism_windows_host_create(&cfg);
  CHECK(host != nullptr, "req07: create workspace host");

  /* 1. Initial idle state: window_has_focus=1, has_focused_editor=0, blink & vsync timers OFF */
  prism_windows_host_stats_t st0 = prism_windows_host_get_stats(host);
  CHECK_EQ_I32(st0.window_has_focus, 1, "req07: explicit window_has_focus starts at 1");
  CHECK_EQ_I32(st0.has_focused_editor, 0, "req07: initial has_focused_editor == 0");
  CHECK_EQ_I32(st0.caret_blink_timer_active, 0, "req07: blink timer inactive without focused editor");
  CHECK_EQ_I32(st0.vsync_timer_active, 0, "req07: vsync timer inactive before loop");

  CHECK_EQ_I32(prism_windows_host_render_frame(host), PRISM_OK, "req07: render frame 0");
  /* Settle initial OS ShowWindow(SW_SHOW) synthesized mouse/paint messages once. */
  CHECK_EQ_I32(prism_windows_host_run_loop(host, 0, 50), PRISM_OK, "req07: settle initial ShowWindow");
  prism_windows_host_stats_t st_idle_pre = prism_windows_host_get_stats(host);
  CHECK_EQ_I32(st_idle_pre.caret_blink_timer_active, 0, "req07: blink still inactive after settle");
  CHECK_EQ_I32(st_idle_pre.vsync_timer_active, 0, "req07: vsync timer inactive when needs_frame==0");
  CHECK_EQ_I32(st_idle_pre.caret_blink_ticks, 0, "req07: 0 blink ticks during initial settle");

  /* Idle 200ms run_loop with NO focused editor & needs_frame==0 -> ZERO vsync/blink wakeups & 0 commits */
  CHECK_EQ_I32(prism_windows_host_run_loop(host, 0, 200), PRISM_OK, "req07: idle 200ms run_loop ok");
  prism_windows_host_stats_t st_idle_post = prism_windows_host_get_stats(host);
  CHECK_EQ_I32(st_idle_post.caret_blink_ticks, 0, "req07: 0 blink ticks during idle unfocused-editor window");
  CHECK_EQ_I32(st_idle_post.vsync_timer_ticks, st_idle_pre.vsync_timer_ticks,
               "req07: 0 idle 16ms VSync timer ticks when needs_frame==0");
  CHECK_EQ_I32(st_idle_post.vsync_ticks_fired, st_idle_pre.vsync_ticks_fired,
               "req07: 0 idle VSync ticks fired");
  CHECK_EQ_I32(st_idle_post.commit_calls, st_idle_pre.commit_calls, "req07: 0 redundant commits while idle");
  CHECK_EQ_I32(st_idle_post.backing_draw_count, st_idle_pre.backing_draw_count, "req07: 0 backing draws while idle");

  /* 2. FOCUS_EDITOR immediately enables caret_blink_timer_active == 1 before run_loop */
  CHECK_EQ_I32(
      prism_windows_host_send_workspace_action(host, PRISM_WORKSPACE_ACTION_FOCUS_EDITOR, 0, 0),
      PRISM_OK, "req07: focus editor");
  prism_windows_host_stats_t st_foc = prism_windows_host_get_stats(host);
  CHECK_EQ_I32(st_foc.has_focused_editor, 1, "req07: has_focused_editor == 1 after FOCUS_EDITOR");
  CHECK_EQ_I32(st_foc.caret_blink_timer_active, 1,
               "req07: caret_blink_timer_active == 1 immediately after FOCUS_EDITOR");

  CHECK_EQ_I32(prism_windows_host_run_loop(host, 3, 3000), PRISM_OK, "req07: focused smoke 3 frames ok");
  prism_windows_host_stats_t st_foc_after = prism_windows_host_get_stats(host);
  CHECK_EQ_I32(st_foc_after.run_loop_timed_out, 0, "req07: focused smoke did not time out");
  CHECK(st_foc_after.caret_blink_ticks >= 1, "req07: focused editor received blink ticks");
  CHECK(st_foc_after.vsync_timer_ticks >= 1, "req07: on-demand VSync timer fired for blink redraws");
  CHECK(st_foc_after.vsync_frames_rendered >= 3, "req07: rendered >= 3 frames");
  CHECK_EQ_I32(st_foc_after.vsync_timer_active, 0, "req07: vsync timer killed after loop exit");

  /* 3. WM_KILLFOCUS pauses caret blink timer -> 0 wakeups; WM_SETFOCUS resumes */
  CHECK_EQ_I32(prism_windows_host_send_win32_focus_change(host, 0), PRISM_OK, "req07: WM_KILLFOCUS");
  prism_windows_host_stats_t st_unfoc = prism_windows_host_get_stats(host);
  CHECK_EQ_I32(st_unfoc.window_has_focus, 0, "req07: window_has_focus == 0 on WM_KILLFOCUS");
  CHECK_EQ_I32(st_unfoc.has_focused_editor, 1, "req07: editor remains logically focused");
  CHECK_EQ_I32(st_unfoc.caret_blink_timer_active, 0, "req07: blink timer paused on WM_KILLFOCUS");

  CHECK_EQ_I32(prism_windows_host_run_loop(host, 0, 180), PRISM_OK, "req07: unfocused 180ms wait");
  prism_windows_host_stats_t st_unfoc_after = prism_windows_host_get_stats(host);
  CHECK_EQ_I32(st_unfoc_after.caret_blink_ticks, st_unfoc.caret_blink_ticks,
               "req07: 0 blink ticks while window unfocused");
  CHECK_EQ_I32(st_unfoc_after.vsync_timer_ticks, st_unfoc.vsync_timer_ticks,
               "req07: 0 idle VSync ticks while window unfocused");
  CHECK_EQ_I32(st_unfoc_after.commit_calls, st_unfoc.commit_calls,
               "req07: 0 commits while window unfocused");

  CHECK_EQ_I32(prism_windows_host_send_win32_focus_change(host, 1), PRISM_OK, "req07: WM_SETFOCUS");
  prism_windows_host_stats_t st_refoc = prism_windows_host_get_stats(host);
  CHECK_EQ_I32(st_refoc.window_has_focus, 1, "req07: window_has_focus == 1 on WM_SETFOCUS");
  CHECK_EQ_I32(st_refoc.caret_blink_timer_active, 1, "req07: blink timer resumed on WM_SETFOCUS");

  CHECK_EQ_I32(prism_windows_host_run_loop(host, 2, 3000), PRISM_OK, "req07: resumed smoke 2 frames ok");
  prism_windows_host_stats_t st_resumed = prism_windows_host_get_stats(host);
  CHECK_EQ_I32(st_resumed.run_loop_timed_out, 0, "req07: resumed loop did not time out");
  int32_t resumed_blinks = st_resumed.caret_blink_ticks - st_refoc.caret_blink_ticks;
  int32_t resumed_draws = st_resumed.backing_draw_count - st_refoc.backing_draw_count;
  CHECK(resumed_blinks >= 1, "req07: resumed editor received blink ticks");
  CHECK(resumed_draws >= 1, "req07: resumed editor produced real backing draws");

  /* 4. Focus leaves editor via Tab -> blink timer stops immediately & stays silent */
  prism_interaction_state_t ist = {};
  for (int32_t t = 0; t < 8; t++) {
    CHECK_EQ_I32(prism_windows_host_query_interaction_state(host, &ist), PRISM_OK, "req07: query ist tab");
    if (!ist.has_focused_editor) {
      break;
    }
    CHECK_EQ_I32(prism_windows_host_send_win32_key_down(host, VK_TAB, 0, 0), PRISM_OK, "req07: Tab off editor");
  }
  int32_t rendered = 0;
  CHECK_EQ_I32(prism_windows_host_tick_vsync(host, &rendered), PRISM_OK, "req07: flush Tab frame");
  prism_windows_host_stats_t st_blur = prism_windows_host_get_stats(host);
  CHECK_EQ_I32(st_blur.has_focused_editor, 0, "req07: has_focused_editor == 0 after Tab");
  CHECK_EQ_I32(st_blur.caret_blink_timer_active, 0, "req07: blink timer stopped when focus left editor");

  CHECK_EQ_I32(prism_windows_host_run_loop(host, 0, 150), PRISM_OK, "req07: post-blur 150ms idle wait");
  prism_windows_host_stats_t st_blur_after = prism_windows_host_get_stats(host);
  CHECK_EQ_I32(st_blur_after.caret_blink_ticks, st_blur.caret_blink_ticks,
               "req07: 0 blink ticks after leaving editor");
  CHECK_EQ_I32(st_blur_after.vsync_timer_ticks, st_blur.vsync_timer_ticks,
               "req07: 0 idle VSync ticks after leaving editor");
  CHECK_EQ_I32(st_blur_after.commit_calls, st_blur.commit_calls,
               "req07: 0 commits after leaving editor");

  prism_session_diagnostics_t final_diag = {};
  prism_windows_host_stats_t final_stats = {};
  CHECK_EQ_I32(static_cast<int32_t>(prism_windows_host_destroy(host, &final_diag, &final_stats)), 0,
               "req07 leaked 0");
  CHECK_EQ_I32(final_diag.is_strictly_clean, 1, "req07 strictly clean");
  CHECK_EQ_I32(final_stats.caret_blink_timer_active, 0, "req07 blink inactive on destroy");
  CHECK_EQ_I32(final_stats.vsync_timer_active, 0, "req07 vsync inactive on destroy");
  CHECK_EQ_I32(prism_windows_host_global_swapchain_live_count(), 0, "req07 swapchain_live == 0");

  std::printf(
      "  [ok] m03_1_req07_windows_idle_vsync_and_caret_blink_focus_gating "
      "(idle_vsync=0, idle_blink=0, resumed_blinks=%d, resumed_draws=%d)\n",
      resumed_blinks,
      resumed_draws);
}

/* 4x4 RGBA8 PNG: top 2 rows opaque cyan (20, 200, 230, 255), bottom 2 rows semi-transparent orange (200, 100, 50, 128). */
static const uint8_t kWinM012TestPng4x4[82] = {
    0x89U, 0x50U, 0x4EU, 0x47U, 0x0DU, 0x0AU, 0x1AU, 0x0AU, 0x00U, 0x00U, 0x00U, 0x0DU, 0x49U, 0x48U, 0x44U, 0x52U,
    0x00U, 0x00U, 0x00U, 0x04U, 0x00U, 0x00U, 0x00U, 0x04U, 0x08U, 0x06U, 0x00U, 0x00U, 0x00U, 0xA9U, 0xF1U, 0x9EU,
    0x7EU, 0x00U, 0x00U, 0x00U, 0x19U, 0x49U, 0x44U, 0x41U, 0x54U, 0x78U, 0xDAU, 0x63U, 0x10U, 0x39U, 0xF1U, 0xECU,
    0x3FU, 0x32U, 0x66U, 0xC0U, 0x10U, 0x38U, 0x91U, 0x62U, 0xD4U, 0x80U, 0x8CU, 0x31U, 0x04U, 0x00U, 0x5AU, 0xC3U,
    0x24U, 0xF9U, 0xBCU, 0x27U, 0xCEU, 0xB5U, 0x00U, 0x00U, 0x00U, 0x00U, 0x49U, 0x45U, 0x4EU, 0x44U, 0xAEU, 0x42U,
    0x60U, 0x82U,
};

/* 8x8 baseline JPEG: vivid blue (20, 110, 240). */
static const uint8_t kWinM012TestJpeg8x8[777] = {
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

static void test_m01_2_windows_wic_prmi_decode_update_scope_and_errors(
    prism_windows_backend_t backend,
    const char *label) {
  g_tests_run += 1;
  prism_windows_host_config_t cfg = prism_windows_host_default_config(PRISM_APP_KIND_COUNTER);
  cfg.use_image_probe = 1;
  cfg.logical_width = 320.0;
  cfg.logical_height = 180.0;
  cfg.scale_factor = 1.0;
  cfg.requested_backend = backend;

  prism_windows_host_t *host = prism_windows_host_create(&cfg);
  CHECK(host != nullptr, "win m01_2 image probe host created");
  uint64_t wh = prism_windows_host_get_window_handle(host);

  /* Frame 0: MoonBit PRMI delivers padded-stride RGBA8 (1001 red) & scoped (2002 green). */
  CHECK_EQ_I32(prism_windows_host_render_frame(host), PRISM_OK, "win image probe frame 0");
  int32_t pw = 0;
  int32_t ph = 0;
  prism_windows_host_get_physical_size(host, &pw, &ph);
  size_t fb_bytes = static_cast<size_t>(pw) * static_cast<size_t>(ph) * 4U;
  std::vector<uint8_t> fb(fb_bytes, 0U);
  CHECK_EQ_I32(prism_windows_host_read_pixels(host, fb.data(), fb_bytes), PRISM_OK, "win read f0 pixels");

  uint8_t px[4] = {};
  sample_pixel(fb.data(), pw, ph, 40, 40, px);
  CHECK(px[0] >= 225 && px[1] <= 35 && px[2] <= 55, "win slot 1 (1001 padded RGBA8) rendered red");
  sample_pixel(fb.data(), pw, ph, 120, 40, px);
  CHECK(px[0] <= 35 && px[1] >= 195 && px[2] <= 75, "win slot 2 (2002 scoped RGBA8) rendered green");
  sample_pixel(fb.data(), pw, ph, 200, 40, px);
  CHECK(px[0] >= 245 && px[1] >= 245 && px[2] >= 245, "win slot 3 (3003 unregistered) stays white");

  /* Register real PNG (opaque cyan top + semi-transparent orange bottom) via MoonBit -> PRMI -> WIC. */
  CHECK_EQ_I32(
      prism_bridge_window_register_image_encoded(
          wh, 3003, kWinM012TestPng4x4, sizeof(kWinM012TestPng4x4)),
      3003,
      "win register real PNG on 3003");
  CHECK_EQ_I32(prism_windows_host_render_frame(host), PRISM_OK, "win render PNG frame");
  uint8_t straight_top[4] = {};
  uint8_t straight_bot[4] = {};
  CHECK_EQ_I32(prism_windows_host_get_image_pixel_for_test(host, 3003, 1, 0, straight_top), PRISM_OK,
               "win read decoded straight RGBA8 top pixel");
  CHECK_EQ_I32(prism_windows_host_get_image_pixel_for_test(host, 3003, 1, 3, straight_bot), PRISM_OK,
               "win read decoded straight RGBA8 semi-transparent bottom pixel");
  CHECK(std::abs(static_cast<int>(straight_top[0]) - 20) <= 2 &&
            std::abs(static_cast<int>(straight_top[1]) - 200) <= 2 &&
            std::abs(static_cast<int>(straight_top[2]) - 230) <= 2 &&
            straight_top[3] == 255U,
        "WIC PNG top pixel decoded to exact straight RGBA8");
  CHECK(std::abs(static_cast<int>(straight_bot[0]) - 200) <= 2 &&
            std::abs(static_cast<int>(straight_bot[1]) - 100) <= 2 &&
            std::abs(static_cast<int>(straight_bot[2]) - 50) <= 2 &&
            std::abs(static_cast<int>(straight_bot[3]) - 128) <= 2,
        "WIC PNG semi-transparent pixel decoded to exact straight RGBA8");
  CHECK_EQ_I32(prism_windows_host_read_pixels(host, fb.data(), fb_bytes), PRISM_OK, "win read PNG pixels");
  sample_pixel(fb.data(), pw, ph, 200, 20, px);
  CHECK(px[0] <= 40 && px[1] >= 180 && px[2] >= 210, "win PNG top half rendered cyan");
  sample_pixel(fb.data(), pw, ph, 200, 56, px);
  CHECK(px[0] >= 210 && px[1] >= 160 && px[1] <= 195 && px[2] >= 135 && px[2] <= 170,
        "win PNG semi-transparent orange bottom half blended over white without dark-fringe");

  /* Atomic cross-source update 3003 -> real JPEG (vivid blue): old ID2D1Bitmap must be released. */
  prism_windows_host_stats_t st_before_jpg = prism_windows_host_get_stats(host);
  CHECK_EQ_I32(
      prism_bridge_window_update_image_encoded(
          wh, 3003, kWinM012TestJpeg8x8, sizeof(kWinM012TestJpeg8x8)),
      PRISM_OK,
      "win update 3003 to real JPEG");
  CHECK_EQ_I32(prism_windows_host_render_frame(host), PRISM_OK, "win render JPEG frame");
  prism_windows_host_stats_t st_after_jpg = prism_windows_host_get_stats(host);
  CHECK(st_after_jpg.image_bitmap_release_count > st_before_jpg.image_bitmap_release_count,
        "win atomic update released previous ID2D1Bitmap");
  CHECK_EQ_I32(prism_windows_host_read_pixels(host, fb.data(), fb_bytes), PRISM_OK, "win read JPEG pixels");
  sample_pixel(fb.data(), pw, ph, 200, 40, px);
  CHECK(px[0] <= 45 && px[1] >= 90 && px[1] <= 135 && px[2] >= 215,
        "WIC JPEG rendered vivid blue");

  /* Write real PNG to non-ASCII UTF-16 temp file and update 3003 via FilePath. */
  wchar_t tmp_dir[MAX_PATH] = {};
  DWORD tmp_len = GetTempPathW(MAX_PATH, tmp_dir);
  CHECK(tmp_len > 0U && tmp_len < MAX_PATH, "GetTempPathW ok");
  std::wstring tmp_file(tmp_dir, tmp_len);
  tmp_file += L"prism_\u56FE\u6807_";
  tmp_file += std::to_wstring(static_cast<unsigned long>(GetCurrentProcessId()));
  tmp_file += L"_";
  tmp_file += std::to_wstring(static_cast<int>(backend));
  tmp_file += L".png";
  HANDLE fh = CreateFileW(
      tmp_file.c_str(), GENERIC_WRITE, 0, nullptr, CREATE_ALWAYS, FILE_ATTRIBUTE_NORMAL, nullptr);
  CHECK(fh != INVALID_HANDLE_VALUE, "CreateFileW non-ASCII PNG temp file");
  DWORD written = 0;
  BOOL wok = WriteFile(
      fh, kWinM012TestPng4x4, static_cast<DWORD>(sizeof(kWinM012TestPng4x4)), &written, nullptr);
  CloseHandle(fh);
  CHECK(wok && written == static_cast<DWORD>(sizeof(kWinM012TestPng4x4)), "WriteFile PNG ok");

  std::vector<uint16_t> u16_path(tmp_file.size());
  for (size_t i = 0; i < tmp_file.size(); i++) {
    u16_path[i] = static_cast<uint16_t>(tmp_file[i]);
  }
  CHECK_EQ_I32(
      prism_bridge_window_update_image_file_utf16(
          wh, 3003, u16_path.data(), static_cast<int32_t>(u16_path.size())),
      PRISM_OK,
      "win update 3003 to non-ASCII FilePath");
  CHECK_EQ_I32(prism_windows_host_render_frame(host), PRISM_OK, "win render FilePath PNG frame");
  CHECK_EQ_I32(prism_windows_host_read_pixels(host, fb.data(), fb_bytes), PRISM_OK, "win read FilePath pixels");
  sample_pixel(fb.data(), pw, ph, 200, 20, px);
  CHECK(px[0] <= 40 && px[1] >= 180 && px[2] >= 210, "WIC FilePath PNG rendered cyan");
  DeleteFileW(tmp_file.c_str());

  /* Negative / error paths: corrupt PNG, corrupt JPEG, missing file, malformed PRMI packet. */
  prism_windows_host_stats_t st_err0 = prism_windows_host_get_stats(host);
  static const uint8_t kCorruptPng[16] = {
      0x89U, 0x50U, 0x4EU, 0x47U, 0x0DU, 0x0AU, 0x1AU, 0x0AU,
      0xDEU, 0xADU, 0xBEU, 0xEFU, 0x01U, 0x02U, 0x03U, 0x04U};
  static const uint8_t kCorruptJpg[12] = {
      0xFFU, 0xD8U, 0xFFU, 0xE0U, 0x00U, 0x02U, 0xBAU, 0xADU, 0xF0U, 0x0DU, 0x00U, 0x00U};
  CHECK_EQ_I32(
      prism_bridge_window_update_image_encoded(wh, 3003, kCorruptPng, sizeof(kCorruptPng)),
      PRISM_OK,
      "win enqueue corrupt PNG update");
  CHECK_EQ_I32(prism_windows_host_render_frame(host), PRISM_OK, "win render after corrupt PNG survives");
  CHECK_EQ_I32(
      prism_bridge_window_register_image_encoded(wh, 4004, kCorruptJpg, sizeof(kCorruptJpg)),
      4004,
      "win enqueue corrupt JPEG on 4004");
  uint16_t missing_path[24] = {
      'C', ':', '\\', 'n', 'o', 'n', 'e', 'x', 'i', 's', 't', '_', 'p', 'r', 'i', 's', 'm', '_', 0x56FEU, '.', 'p', 'n', 'g', 'x'};
  CHECK_EQ_I32(
      prism_bridge_window_register_image_file_utf16(wh, 4005, missing_path, 24),
      4005,
      "win enqueue missing file on 4005");
  CHECK_EQ_I32(prism_windows_host_render_frame(host), PRISM_OK, "win render after corrupt JPEG + missing file survives");
  uint8_t bad_prmi[16] = {0x50U, 0x52U, 0x4DU, 0x49U, 0};
  CHECK(prism_windows_host_apply_image_update_for_test(host, bad_prmi, static_cast<int32_t>(sizeof(bad_prmi))) < 0,
        "win truncated PRMI rejected cleanly");
  prism_windows_host_stats_t st_err1 = prism_windows_host_get_stats(host);
  CHECK(st_err1.image_decode_errors >= st_err0.image_decode_errors + 4,
        "win corrupt PNG + corrupt JPEG + missing file + malformed PRMI all incremented image_decode_errors");

  /* Idempotent removal of failed-to-decode IDs 4004 & 4005 (N-03). */
  CHECK_EQ_I32(prism_bridge_window_release_image(wh, 4004), 1, "win release failed 4004");
  CHECK_EQ_I32(prism_bridge_window_release_image(wh, 4005), 1, "win release failed 4005");
  CHECK_EQ_I32(prism_windows_host_render_frame(host), PRISM_OK, "win idempotent removal of undecoded IDs succeeds");

  /* Click toggle button at (80, 104) to unmount dynamic OwnerScope -> 2002 removed & erased. */
  CHECK_EQ_I32(prism_windows_host_send_win32_mouse_down(host, 80.0, 104.0, PRISM_MOUSE_BUTTON_LEFT, 1, 0),
               PRISM_OK, "win click down toggle scoped image");
  CHECK_EQ_I32(prism_windows_host_send_win32_mouse_up(host, 80.0, 104.0, PRISM_MOUSE_BUTTON_LEFT, 1, 0),
               PRISM_OK, "win click up toggle scoped image");
  CHECK_EQ_I32(static_cast<int32_t>(prism_windows_host_image_live_count(host)), 2,
               "win only 1001 and 3003 remain live after scope unmount of 2002");
  CHECK_EQ_I32(prism_windows_host_read_pixels(host, fb.data(), fb_bytes), PRISM_OK, "win read post-unmount pixels");
  sample_pixel(fb.data(), pw, ph, 120, 40, px);
  CHECK(px[0] >= 245 && px[1] >= 245 && px[2] >= 245, "win unmounted scoped image slot 2 erased back to white");

  prism_session_diagnostics_t final_diag = {};
  prism_windows_host_stats_t final_stats = {};
  CHECK_EQ_I32(static_cast<int32_t>(prism_windows_host_destroy(host, &final_diag, &final_stats)), 0,
               "win destroy image probe leaked 0");
  CHECK_EQ_I32(final_diag.is_strictly_clean, 1, "win image probe strictly clean");
  CHECK_EQ_I32(final_stats.image_live_count, 0, "win image_live_count == 0 after destroy");
  CHECK_EQ_I32(prism_windows_host_global_image_live_count(), 0, "win global image_live == 0");
  CHECK_EQ_I32(prism_windows_host_global_d2d_bitmap_live_count(), 0, "win global d2d_bitmap_live == 0");
  std::printf(
      "  [ok] m01_2_windows_wic_prmi_decode_update_scope_and_errors (%s, upserts=%d, errors=%d, bmp_rel=%d)\n",
      label,
      final_stats.image_wire_upserts_applied,
      final_stats.image_decode_errors,
      final_stats.image_bitmap_release_count);
}

static void test_m01_2_windows_workspace_zero_manual_preregister_icon(
    prism_windows_backend_t backend,
    const char *label) {
  g_tests_run += 1;
  prism_windows_host_config_t cfg = prism_windows_host_default_config(PRISM_APP_KIND_WORKSPACE);
  cfg.logical_width = 1000.0;
  cfg.logical_height = 600.0;
  cfg.scale_factor = 1.0;
  cfg.requested_backend = backend;

  prism_windows_host_t *host = prism_windows_host_create(&cfg);
  CHECK(host != nullptr, "win zero-prereg workspace host created");
  /* Deliberately DO NOT call prism_windows_host_register_image_rgba8_with_id(..., 1001, ...)! */
  CHECK_EQ_I32(static_cast<int32_t>(prism_windows_host_image_live_count(host)), 0,
               "win image_live == 0 before Frame 0");
  CHECK_EQ_I32(prism_windows_host_render_frame(host), PRISM_OK, "win workspace Frame 0 with MoonBit PRMI");
  CHECK_EQ_I32(static_cast<int32_t>(prism_windows_host_image_live_count(host)), 1,
               "win MoonBit auto-registered image 1001");

  prism_windows_host_stats_t st0 = prism_windows_host_get_stats(host);
  CHECK(st0.image_wire_upserts_applied >= 1, "win PRMI upsert applied on Frame 0");
  CHECK(st0.image_draw_calls >= 1 && st0.image_bitmap_alloc_count >= 1,
        "win workspace toolbar icon uploaded & rasterized without manual C registration");

  int32_t pw = 0;
  int32_t ph = 0;
  prism_windows_host_get_physical_size(host, &pw, &ph);
  size_t fb_bytes = static_cast<size_t>(pw) * static_cast<size_t>(ph) * 4U;
  std::vector<uint8_t> fb(fb_bytes, 0U);
  CHECK_EQ_I32(prism_windows_host_read_pixels(host, fb.data(), fb_bytes), PRISM_OK, "win read workspace f0 pixels");

  uint8_t center_px[4] = {};
  uint8_t outer_px[4] = {};
  sample_pixel(fb.data(), pw, ph, 702, 18, center_px);
  sample_pixel(fb.data(), pw, ph, 693, 9, outer_px);
  CHECK(center_px[0] >= 200 && center_px[1] <= 70 && center_px[2] >= 130,
        "win zero-prereg workspace icon center is vivid magenta");
  CHECK(outer_px[2] >= 150 && static_cast<int>(outer_px[2]) > static_cast<int>(outer_px[0]) + 20,
        "win zero-prereg workspace icon outer facet is indigo/violet (true MoonBit emblem)");

  prism_session_diagnostics_t final_diag = {};
  prism_windows_host_stats_t final_stats = {};
  CHECK_EQ_I32(static_cast<int32_t>(prism_windows_host_destroy(host, &final_diag, &final_stats)), 0,
               "win destroy zero-prereg ws");
  CHECK_EQ_I32(final_diag.is_strictly_clean, 1, "win zero-prereg ws strictly clean");
  CHECK_EQ_I32(final_stats.image_live_count, 0, "win zero-prereg ws image_live == 0");
  CHECK_EQ_I32(prism_windows_host_global_image_live_count(), 0, "win global image_live == 0");
  CHECK_EQ_I32(prism_windows_host_global_d2d_bitmap_live_count(), 0, "win global d2d_bitmap_live == 0");
  std::printf(
      "  [ok] m01_2_windows_workspace_zero_manual_preregister_icon (%s, center=(%u,%u,%u) outer=(%u,%u,%u))\n",
      label,
      static_cast<unsigned>(center_px[0]),
      static_cast<unsigned>(center_px[1]),
      static_cast<unsigned>(center_px[2]),
      static_cast<unsigned>(outer_px[0]),
      static_cast<unsigned>(outer_px[1]),
      static_cast<unsigned>(outer_px[2]));
}

/* ---- Q-03 M-02.2 (REQ-03 & REQ-04): Windows monotonic clock VSync, AltGr WM_CHAR suppression & external WindowConfig ---- */

static void test_m02_2_windows_monotonic_clock_tooltip_smooth_scroll_and_idle_convergence(void) {
  g_tests_run += 1;

  prism_windows_host_config_t cfg = prism_windows_host_onscreen_config(PRISM_APP_KIND_CUSTOM);
  cfg.use_clock_probe = 1;
  cfg.logical_width = 360.0;
  cfg.logical_height = 280.0;
  cfg.scale_factor = 1.0;
  cfg.vsync_coalescing = 1;
  cfg.caret_blink_interval_ms = 0;

  prism_windows_host_t *host = prism_windows_host_create(&cfg);
  CHECK(host != nullptr, "m02_2 win clock_probe host created");
  if (host == nullptr) return;

  CHECK_EQ_I32(prism_windows_host_set_clock_override_ms(host, 1, -1), PRISM_ERR_INVALID_ARG,
               "m02_2 win negative clock override rejected");
  CHECK_EQ_I32(prism_windows_host_set_clock_override_ms(host, 1, 0), PRISM_OK, "m02_2 win clock = 0");
  CHECK_EQ_I32(prism_windows_host_render_frame(host), PRISM_OK, "m02_2 win render frame 0");
  CHECK_EQ_I32(prism_windows_host_find_drawn_text_id_ascii(host, "CLOCK_PROBE_TOOLTIP_500MS"), 0,
               "m02_2 win tooltip absent at frame 0");
  CHECK_EQ_I32(prism_windows_host_get_stats(host).has_active_timers, 0, "m02_2 win initial timers == 0");

  /* REQ-04 Rule 1: 10s idle wakeup -> sync clock BEFORE WM_MOUSEMOVE prevents 16ms instant popup. */
  CHECK_EQ_I32(prism_windows_host_set_clock_override_ms(host, 1, 10000), PRISM_OK, "m02_2 win clock = 10000");
  CHECK_EQ_I32(prism_windows_host_send_win32_mouse_move(host, 60.0, 30.0, 0), PRISM_OK,
               "m02_2 win hover tooltip trigger after 10s idle");
  prism_windows_host_stats_t st_hover = prism_windows_host_get_stats(host);
  CHECK(st_hover.last_synced_clock_ms == 10000, "m02_2 win clock synced to 10000ms before hover dispatch");
  CHECK_EQ_I32(st_hover.has_active_timers, 1, "m02_2 win 500ms tooltip timer armed");

  int32_t rendered = 0;
  CHECK_EQ_I32(prism_windows_host_set_clock_override_ms(host, 1, 10016), PRISM_OK, "m02_2 win clock = 10016");
  CHECK_EQ_I32(prism_windows_host_tick_vsync(host, &rendered), PRISM_OK, "m02_2 win flush hover at 10016ms");
  CHECK_EQ_I32(rendered, 1, "m02_2 win hover frame rendered");
  CHECK_EQ_I32(prism_windows_host_find_drawn_text_id_ascii(host, "CLOCK_PROBE_TOOLTIP_500MS"), 0,
               "m02_2 win tooltip did NOT pop prematurely at 16ms after 10s idle");
  CHECK_EQ_I32(prism_windows_host_get_stats(host).has_active_timers, 1, "m02_2 win timer still active at 10016ms");

  /* 500ms waiting window: advance_clock returns 0 -> tick_vsync MUST skip render_frame_wire (0 commits). */
  prism_windows_host_stats_t st_wait0 = prism_windows_host_get_stats(host);
  int32_t wait_ticks = 0;
  for (int64_t t = 10032; t < 10500; t += 16) {
    CHECK_EQ_I32(prism_windows_host_set_clock_override_ms(host, 1, t), PRISM_OK, "m02_2 win set wait clock");
    rendered = -1;
    CHECK_EQ_I32(prism_windows_host_tick_vsync(host, &rendered), PRISM_OK, "m02_2 win wait tick ok");
    CHECK_EQ_I32(rendered, 0, "m02_2 win wait tick skipped render_frame_wire");
    wait_ticks += 1;
  }
  CHECK_EQ_I32(prism_windows_host_set_clock_override_ms(host, 1, 10499), PRISM_OK, "m02_2 win clock = 10499");
  CHECK_EQ_I32(prism_windows_host_tick_vsync(host, &rendered), PRISM_OK, "m02_2 win 10499ms tick ok");
  CHECK_EQ_I32(rendered, 0, "m02_2 win 10499ms still skipped render");
  wait_ticks += 1;

  prism_windows_host_stats_t st_wait1 = prism_windows_host_get_stats(host);
  CHECK_EQ_I32(st_wait1.commit_calls, st_wait0.commit_calls,
               "m02_2 win ZERO empty render_frame_wire commits during 500ms tooltip wait");
  CHECK(st_wait1.vsync_skipped_idle_ticks >= st_wait0.vsync_skipped_idle_ticks + wait_ticks,
        "m02_2 win all wait ticks accounted in vsync_skipped_idle_ticks");
  CHECK_EQ_I32(prism_windows_host_find_drawn_text_id_ascii(host, "CLOCK_PROBE_TOOLTIP_500MS"), 0,
               "m02_2 win tooltip still absent at 499ms");

  /* Exact 500ms deadline (10500ms): advance_clock returns 1 -> tooltip renders and timers converge to 0. */
  CHECK_EQ_I32(prism_windows_host_set_clock_override_ms(host, 1, 10500), PRISM_OK, "m02_2 win clock = 10500");
  CHECK_EQ_I32(prism_windows_host_tick_vsync(host, &rendered), PRISM_OK, "m02_2 win 10500ms deadline tick ok");
  CHECK_EQ_I32(rendered, 1, "m02_2 win 10500ms deadline rendered tooltip frame");
  CHECK(prism_windows_host_find_drawn_text_id_ascii(host, "CLOCK_PROBE_TOOLTIP_500MS") > 0,
        "m02_2 win CLOCK_PROBE_TOOLTIP_500MS rendered at exact 500ms");
  prism_windows_host_stats_t st_open = prism_windows_host_get_stats(host);
  CHECK_EQ_I32(st_open.commit_calls, st_wait0.commit_calls + 1, "m02_2 win exactly 1 commit on deadline");
  CHECK(st_open.clock_advance_changes >= 1, "m02_2 win clock_advance_changes >= 1");
  CHECK_EQ_I32(st_open.has_active_timers, 0, "m02_2 win timers converged to 0 after tooltip open");

  /* Leave trigger closes tooltip cleanly. */
  CHECK_EQ_I32(prism_windows_host_set_clock_override_ms(host, 1, 10520), PRISM_OK, "m02_2 win clock = 10520");
  CHECK_EQ_I32(prism_windows_host_send_win32_mouse_move(host, 320.0, 20.0, 0), PRISM_OK, "m02_2 win leave trigger");
  CHECK_EQ_I32(prism_windows_host_tick_vsync(host, &rendered), PRISM_OK, "m02_2 win flush leave");
  CHECK_EQ_I32(prism_windows_host_find_drawn_text_id_ascii(host, "CLOCK_PROBE_TOOLTIP_500MS"), 0,
               "m02_2 win tooltip closed after pointer leave");

  /* REQ-04 Rule 3 + smooth scroll convergence: click Grow Scroll Rows -> WM_MOUSEWHEEL -> smooth scroll -> 0Hz idle. */
  CHECK_EQ_I32(prism_windows_host_set_clock_override_ms(host, 1, 11000), PRISM_OK, "m02_2 win clock = 11000");
  CHECK_EQ_I32(prism_windows_host_send_win32_mouse_down(host, 80.0, 214.0, PRISM_MOUSE_BUTTON_LEFT, 1, 0),
               PRISM_OK, "m02_2 win click grow down");
  CHECK_EQ_I32(prism_windows_host_send_win32_mouse_up(host, 80.0, 214.0, PRISM_MOUSE_BUTTON_LEFT, 1, 0),
               PRISM_OK, "m02_2 win click grow up");
  CHECK_EQ_I32(prism_windows_host_tick_vsync(host, &rendered), PRISM_OK, "m02_2 win flush grow click");
  CHECK(prism_windows_host_find_drawn_text_id_ascii(host, "Shrink Scroll Rows") > 0,
        "m02_2 win Grow Scroll Rows toggled & synced ScrollView content size");

  CHECK_EQ_I32(prism_windows_host_set_clock_override_ms(host, 1, 11016), PRISM_OK, "m02_2 win clock = 11016");
  CHECK_EQ_I32(prism_windows_host_send_win32_mouse_wheel(host, 80.0, 140.0, 0.0, 40.0, 0),
               PRISM_OK, "m02_2 win wheel scroll over ScrollView");
  CHECK_EQ_I32(prism_windows_host_tick_vsync(host, &rendered), PRISM_OK, "m02_2 win flush wheel frame");
  CHECK_EQ_I32(prism_windows_host_get_stats(host).has_active_timers, 1,
               "m02_2 win smooth_scroll animation active after auto-size sync");

  int32_t smooth_frames = 0;
  int64_t smooth_t = 11032;
  while (prism_windows_host_get_stats(host).has_active_timers == 1 && smooth_frames < 64) {
    CHECK_EQ_I32(prism_windows_host_set_clock_override_ms(host, 1, smooth_t), PRISM_OK, "m02_2 win smooth clock");
    rendered = 0;
    CHECK_EQ_I32(prism_windows_host_tick_vsync(host, &rendered), PRISM_OK, "m02_2 win smooth tick");
    CHECK_EQ_I32(rendered, 1, "m02_2 win smooth step rendered frame");
    smooth_t += 16;
    smooth_frames += 1;
  }
  CHECK(smooth_frames > 0 && smooth_frames < 64, "m02_2 win smooth scroll converged in bounded steps");
  CHECK_EQ_I32(prism_windows_host_get_stats(host).has_active_timers, 0, "m02_2 win smooth scroll converged to 0");
  CHECK_EQ_I32(prism_windows_host_set_clock_override_ms(host, 1, smooth_t + 16), PRISM_OK,
               "m02_2 win post-scroll clock");
  CHECK_EQ_I32(prism_windows_host_tick_vsync(host, &rendered), PRISM_OK, "m02_2 win post-scroll idle tick");
  CHECK_EQ_I32(rendered, 0, "m02_2 win post-scroll idle tick skipped render");

  prism_session_diagnostics_t d1 = {};
  prism_windows_host_stats_t f1 = {};
  CHECK_EQ_I32(static_cast<int32_t>(prism_windows_host_destroy(host, &d1, &f1)), 0,
               "m02_2 win destroy deterministic clock host");
  CHECK_EQ_I32(d1.is_strictly_clean, 1, "m02_2 win deterministic clock host strictly clean");

  /* Part B: Real Win32 GetMessageW run_loop + real GetTickCount64() -> 500ms tooltip opens & converges to 0Hz idle. */
  prism_windows_host_t *live_host = prism_windows_host_create(&cfg);
  CHECK(live_host != nullptr, "m02_2 win live clock_probe host created");
  if (live_host != nullptr) {
    CHECK_EQ_I32(prism_windows_host_render_frame(live_host), PRISM_OK, "m02_2 win live frame 0");
    /* Settle initial ShowWindow once before hovering. */
    CHECK_EQ_I32(prism_windows_host_run_loop(live_host, 0, 40), PRISM_OK, "m02_2 win settle ShowWindow");
    /*
     * Use prism_windows_host_dispatch_event_only for the live GetMessageW loop hover so
     * headless CI (where the real OS cursor sits outside the HWND) does not immediately
     * receive a synthetic Win32 TrackMouseEvent(TME_LEAVE) WM_MOUSELEAVE cancelling hover.
     * Genuine SendMessageW WM_MOUSEMOVE was already verified in Part A above.
     */
    prism_host_event_t ev_live_hover = prism_event_pointer_move(0, 60.0, 30.0, 0);
    prism_host_event_t ev_live_leave = prism_event_pointer_move(0, 320.0, 20.0, 0);
    int32_t live_ok = 1;
    if (prism_windows_host_dispatch_event_only(live_host, &ev_live_hover) != PRISM_OK) {
      std::fprintf(stderr, "FAIL: m02_2 win live hover trigger failed\n");
      g_failures += 1;
      live_ok = 0;
    }
    if (live_ok && prism_windows_host_get_stats(live_host).has_active_timers != 1) {
      std::fprintf(stderr, "FAIL: m02_2 win live hover did not arm active timer\n");
      g_failures += 1;
      live_ok = 0;
    }
    if (live_ok && prism_windows_host_run_loop(live_host, 0, 900) != PRISM_OK) {
      std::fprintf(stderr, "FAIL: m02_2 win live 900ms run_loop failed\n");
      g_failures += 1;
      live_ok = 0;
    }
    if (live_ok) {
      prism_windows_host_stats_t st_live = prism_windows_host_get_stats(live_host);
      if (prism_windows_host_find_drawn_text_id_ascii(live_host, "CLOCK_PROBE_TOOLTIP_500MS") <= 0) {
        std::fprintf(
            stderr,
            "FAIL: m02_2 win live real-clock tooltip did not open in run_loop "
            "(vsync_ticks=%d skipped=%d clk_calls=%d clk_changes=%d timers=%d last_ms=%lld)\n",
            st_live.vsync_ticks_fired,
            st_live.vsync_skipped_idle_ticks,
            st_live.clock_advance_calls,
            st_live.clock_advance_changes,
            st_live.has_active_timers,
            static_cast<long long>(st_live.last_synced_clock_ms));
        g_failures += 1;
      }
      if (st_live.has_active_timers != 0) {
        std::fprintf(stderr, "FAIL: m02_2 win live timers expected 0, got %d\n", st_live.has_active_timers);
        g_failures += 1;
      }
      if (st_live.vsync_skipped_idle_ticks < 1) {
        std::fprintf(stderr, "FAIL: m02_2 win live VSync expected skipped_idle_ticks >= 1, got %d\n",
                     st_live.vsync_skipped_idle_ticks);
        g_failures += 1;
      }

      /* Leave trigger, flush, then run idle 150ms run_loop -> 0 VSync timer ticks, 0 commits (0Hz idle). */
      (void)prism_windows_host_dispatch_event_only(live_host, &ev_live_leave);
      (void)prism_windows_host_tick_vsync(live_host, &rendered);
      prism_windows_host_stats_t st_idle0 = prism_windows_host_get_stats(live_host);
      if (st_idle0.has_active_timers != 0) {
        std::fprintf(stderr, "FAIL: m02_2 win live timers != 0 before idle run_loop\n");
        g_failures += 1;
      }
      (void)prism_windows_host_run_loop(live_host, 0, 150);
      prism_windows_host_stats_t st_idle1 = prism_windows_host_get_stats(live_host);
      if (st_idle1.vsync_timer_ticks != st_idle0.vsync_timer_ticks ||
          st_idle1.vsync_ticks_fired != st_idle0.vsync_ticks_fired ||
          st_idle1.commit_calls != st_idle0.commit_calls) {
        std::fprintf(
            stderr,
            "FAIL: m02_2 win 0Hz idle violation (vsync_timer=%d->%d vsync_fired=%d->%d commits=%d->%d)\n",
            st_idle0.vsync_timer_ticks,
            st_idle1.vsync_timer_ticks,
            st_idle0.vsync_ticks_fired,
            st_idle1.vsync_ticks_fired,
            st_idle0.commit_calls,
            st_idle1.commit_calls);
        g_failures += 1;
      }
    }

    prism_session_diagnostics_t d2 = {};
    prism_windows_host_stats_t f2 = {};
    CHECK_EQ_I32(static_cast<int32_t>(prism_windows_host_destroy(live_host, &d2, &f2)), 0,
                 "m02_2 win destroy live clock host");
    CHECK_EQ_I32(d2.is_strictly_clean, 1, "m02_2 win live clock host strictly clean");
  }

  CHECK_EQ_I32(prism_windows_text_global_live_count(), 0, "m02_2 win clock dw_live == 0");
  CHECK_EQ_I32(prism_windows_host_global_image_live_count(), 0, "m02_2 win clock image_live == 0");
  CHECK_EQ_I32(prism_windows_host_global_d2d_bitmap_live_count(), 0, "m02_2 win clock d2d_bitmap_live == 0");
  CHECK_EQ_I32(prism_bridge_runtime_is_clean(), 1, "m02_2 win clock runtime_clean == 1");
  std::printf(
      "  [ok] m02_2_windows_monotonic_clock_tooltip_smooth_scroll_and_idle_convergence "
      "(wait_skipped=%d, smooth_frames=%d, idle_vsync=0)\n",
      wait_ticks,
      smooth_frames);
}

/* ---- M-02.1 (REQ-03, D-03, R-04): Windows ViewCtx user timers, Debouncer, scope unmount & 0Hz idle pump ---- */

static void test_m02_1_f03_windows_user_timers_debouncer_scope_unmount_and_idle_pump(void) {
  g_tests_run += 1;

  prism_windows_host_config_t cfg = prism_windows_host_default_config(PRISM_APP_KIND_CUSTOM);
  cfg.use_clock_probe = 1;
  cfg.logical_width = 360.0;
  cfg.logical_height = 340.0;
  cfg.scale_factor = 1.0;
  cfg.vsync_coalescing = 1;
  cfg.caret_blink_interval_ms = 0;

  prism_windows_host_t *host = prism_windows_host_create(&cfg);
  CHECK(host != nullptr, "m02_1 f03 win deterministic host created");
  if (host == nullptr) return;

  CHECK_EQ_I32(prism_windows_host_set_clock_override_ms(host, 1, 0), PRISM_OK, "m02_1 f03 win clock = 0");
  CHECK_EQ_I32(prism_windows_host_render_frame(host), PRISM_OK, "m02_1 f03 win frame 0");
  CHECK_EQ_I32(prism_windows_host_get_stats(host).has_active_timers, 0, "m02_1 f03 win initial timers == 0");

  int32_t rendered = 0;
  /* 1. Arm 200ms user timeout at t=10000 via event callback -> immediately wakes timer flag. */
  CHECK_EQ_I32(prism_windows_host_set_clock_override_ms(host, 1, 10000), PRISM_OK, "m02_1 f03 win clock = 10000");
  prism_host_event_t ev_to_arm = prism_event_menu_command(920, PRISM_MENU_COMMAND_SOURCE_PROGRAMMATIC);
  CHECK_EQ_I32(prism_windows_host_dispatch_event_only(host, &ev_to_arm), PRISM_OK, "m02_1 f03 win arm timeout");
  CHECK_EQ_I32(prism_windows_host_get_stats(host).has_active_timers, 1, "m02_1 f03 win timeout armed after event");
  CHECK_EQ_I32(prism_windows_host_tick_vsync(host, &rendered), PRISM_OK, "m02_1 f03 win flush arm timeout");
  CHECK_EQ_I32(rendered, 1, "m02_1 f03 win status row mounted");
  CHECK(prism_windows_host_find_drawn_text_id_ascii(host, "F03_TO=0 IV=0 DB=0 CHILD=0") > 0,
        "m02_1 f03 win initial status text rendered");

  /* Waiting window (10016..10199): 0 commits, skipped ticks accounted. */
  prism_windows_host_stats_t st_wait0 = prism_windows_host_get_stats(host);
  int32_t f03_wait_skipped = 0;
  for (int64_t t = 10016; t < 10200; t += 16) {
    CHECK_EQ_I32(prism_windows_host_set_clock_override_ms(host, 1, t), PRISM_OK, "m02_1 f03 win wait clock");
    rendered = -1;
    CHECK_EQ_I32(prism_windows_host_tick_vsync(host, &rendered), PRISM_OK, "m02_1 f03 win wait tick");
    CHECK_EQ_I32(rendered, 0, "m02_1 f03 win wait tick skipped render");
    f03_wait_skipped += 1;
  }
  CHECK_EQ_I32(prism_windows_host_set_clock_override_ms(host, 1, 10199), PRISM_OK, "m02_1 f03 win clock = 10199");
  CHECK_EQ_I32(prism_windows_host_tick_vsync(host, &rendered), PRISM_OK, "m02_1 f03 win 10199ms tick");
  CHECK_EQ_I32(rendered, 0, "m02_1 f03 win 10199ms skipped render");
  f03_wait_skipped += 1;
  CHECK_EQ_I32(prism_windows_host_get_stats(host).commit_calls, st_wait0.commit_calls,
               "m02_1 f03 win zero commits during timeout wait");

  /* Exact 200ms deadline (10200): fires once & stops pump (has_active_timers == 0). */
  CHECK_EQ_I32(prism_windows_host_set_clock_override_ms(host, 1, 10200), PRISM_OK, "m02_1 f03 win clock = 10200");
  CHECK_EQ_I32(prism_windows_host_tick_vsync(host, &rendered), PRISM_OK, "m02_1 f03 win deadline tick");
  CHECK_EQ_I32(rendered, 1, "m02_1 f03 win deadline rendered");
  CHECK(prism_windows_host_find_drawn_text_id_ascii(host, "F03_TO=1 IV=0 DB=0 CHILD=0") > 0,
        "m02_1 f03 win timeout incremented F03_TO=1");
  CHECK_EQ_I32(prism_windows_host_get_stats(host).has_active_timers, 0, "m02_1 f03 win timers == 0 after timeout");

  /* 2. Cancel timeout before deadline -> immediately has_active_timers == 0, never fires. */
  CHECK_EQ_I32(prism_windows_host_set_clock_override_ms(host, 1, 10300), PRISM_OK, "m02_1 f03 win clock = 10300");
  CHECK_EQ_I32(prism_windows_host_dispatch_event_only(host, &ev_to_arm), PRISM_OK,
               "m02_1 f03 win arm cancelable timeout");
  CHECK_EQ_I32(prism_windows_host_get_stats(host).has_active_timers, 1, "m02_1 f03 win cancelable timeout armed");
  prism_host_event_t ev_to_cancel = prism_event_menu_command(921, PRISM_MENU_COMMAND_SOURCE_PROGRAMMATIC);
  CHECK_EQ_I32(prism_windows_host_dispatch_event_only(host, &ev_to_cancel), PRISM_OK, "m02_1 f03 win cancel timeout");
  CHECK_EQ_I32(prism_windows_host_get_stats(host).has_active_timers, 0,
               "m02_1 f03 win cancel cleared active timers");
  CHECK_EQ_I32(prism_windows_host_tick_vsync(host, &rendered), PRISM_OK, "m02_1 f03 win flush cancel");
  CHECK_EQ_I32(prism_windows_host_set_clock_override_ms(host, 1, 10600), PRISM_OK, "m02_1 f03 win clock = 10600");
  CHECK_EQ_I32(prism_windows_host_tick_vsync(host, &rendered), PRISM_OK, "m02_1 f03 win past cancelled deadline");
  CHECK_EQ_I32(rendered, 0, "m02_1 f03 win cancelled timeout skipped render");

  /* 3. Interval (100ms): fires twice at 10700 and 10800, then cancel stops pump. */
  prism_host_event_t ev_iv_arm = prism_event_menu_command(922, PRISM_MENU_COMMAND_SOURCE_PROGRAMMATIC);
  prism_host_event_t ev_iv_cancel = prism_event_menu_command(923, PRISM_MENU_COMMAND_SOURCE_PROGRAMMATIC);
  CHECK_EQ_I32(prism_windows_host_dispatch_event_only(host, &ev_iv_arm), PRISM_OK, "m02_1 f03 win arm interval");
  CHECK_EQ_I32(prism_windows_host_get_stats(host).has_active_timers, 1, "m02_1 f03 win interval armed");
  CHECK_EQ_I32(prism_windows_host_tick_vsync(host, &rendered), PRISM_OK, "m02_1 f03 win flush interval arm");
  CHECK_EQ_I32(prism_windows_host_set_clock_override_ms(host, 1, 10700), PRISM_OK, "m02_1 f03 win clock = 10700");
  CHECK_EQ_I32(prism_windows_host_tick_vsync(host, &rendered), PRISM_OK, "m02_1 f03 win interval tick 1");
  CHECK_EQ_I32(rendered, 1, "m02_1 f03 win interval tick 1 rendered");
  CHECK(prism_windows_host_find_drawn_text_id_ascii(host, "F03_TO=1 IV=1 DB=0 CHILD=0") > 0, "m02_1 f03 win IV=1");
  CHECK_EQ_I32(prism_windows_host_get_stats(host).has_active_timers, 1, "m02_1 f03 win interval stays active");
  CHECK_EQ_I32(prism_windows_host_set_clock_override_ms(host, 1, 10800), PRISM_OK, "m02_1 f03 win clock = 10800");
  CHECK_EQ_I32(prism_windows_host_tick_vsync(host, &rendered), PRISM_OK, "m02_1 f03 win interval tick 2");
  CHECK_EQ_I32(rendered, 1, "m02_1 f03 win interval tick 2 rendered");
  CHECK(prism_windows_host_find_drawn_text_id_ascii(host, "F03_TO=1 IV=2 DB=0 CHILD=0") > 0, "m02_1 f03 win IV=2");
  CHECK_EQ_I32(prism_windows_host_dispatch_event_only(host, &ev_iv_cancel), PRISM_OK,
               "m02_1 f03 win cancel interval");
  CHECK_EQ_I32(prism_windows_host_get_stats(host).has_active_timers, 0,
               "m02_1 f03 win interval cancel stopped pump");
  CHECK_EQ_I32(prism_windows_host_tick_vsync(host, &rendered), PRISM_OK, "m02_1 f03 win flush interval cancel");
  CHECK_EQ_I32(prism_windows_host_set_clock_override_ms(host, 1, 11000), PRISM_OK, "m02_1 f03 win clock = 11000");
  CHECK_EQ_I32(prism_windows_host_tick_vsync(host, &rendered), PRISM_OK, "m02_1 f03 win post-cancel interval tick");
  CHECK_EQ_I32(rendered, 0, "m02_1 f03 win cancelled interval skipped render");

  /* 4. Debouncer (150ms): trigger at 11000, re-trigger at 11100 resets deadline to 11250; then cancel test. */
  prism_host_event_t ev_db_trig = prism_event_menu_command(924, PRISM_MENU_COMMAND_SOURCE_PROGRAMMATIC);
  prism_host_event_t ev_db_cancel = prism_event_menu_command(925, PRISM_MENU_COMMAND_SOURCE_PROGRAMMATIC);
  CHECK_EQ_I32(prism_windows_host_dispatch_event_only(host, &ev_db_trig), PRISM_OK,
               "m02_1 f03 win trigger debouncer 1");
  CHECK_EQ_I32(prism_windows_host_get_stats(host).has_active_timers, 1, "m02_1 f03 win debouncer armed");
  CHECK_EQ_I32(prism_windows_host_tick_vsync(host, &rendered), PRISM_OK, "m02_1 f03 win flush debouncer 1");
  CHECK_EQ_I32(prism_windows_host_set_clock_override_ms(host, 1, 11100), PRISM_OK, "m02_1 f03 win clock = 11100");
  CHECK_EQ_I32(prism_windows_host_dispatch_event_only(host, &ev_db_trig), PRISM_OK,
               "m02_1 f03 win retrigger debouncer");
  CHECK_EQ_I32(prism_windows_host_tick_vsync(host, &rendered), PRISM_OK, "m02_1 f03 win flush retrigger");
  CHECK_EQ_I32(prism_windows_host_set_clock_override_ms(host, 1, 11150), PRISM_OK,
               "m02_1 f03 win old deadline 11150");
  CHECK_EQ_I32(prism_windows_host_tick_vsync(host, &rendered), PRISM_OK, "m02_1 f03 win tick old deadline");
  CHECK_EQ_I32(rendered, 0, "m02_1 f03 win debouncer did not fire at old deadline");
  CHECK_EQ_I32(prism_windows_host_set_clock_override_ms(host, 1, 11250), PRISM_OK,
               "m02_1 f03 win reset deadline 11250");
  CHECK_EQ_I32(prism_windows_host_tick_vsync(host, &rendered), PRISM_OK, "m02_1 f03 win tick reset deadline");
  CHECK_EQ_I32(rendered, 1, "m02_1 f03 win debouncer fired at reset deadline");
  CHECK(prism_windows_host_find_drawn_text_id_ascii(host, "F03_TO=1 IV=2 DB=1 CHILD=0") > 0, "m02_1 f03 win DB=1");
  CHECK_EQ_I32(prism_windows_host_get_stats(host).has_active_timers, 0, "m02_1 f03 win debouncer converged to 0");
  CHECK_EQ_I32(prism_windows_host_dispatch_event_only(host, &ev_db_trig), PRISM_OK,
               "m02_1 f03 win trigger debouncer 2");
  CHECK_EQ_I32(prism_windows_host_get_stats(host).has_active_timers, 1, "m02_1 f03 win debouncer 2 armed");
  CHECK_EQ_I32(prism_windows_host_dispatch_event_only(host, &ev_db_cancel), PRISM_OK,
               "m02_1 f03 win cancel debouncer 2");
  CHECK_EQ_I32(prism_windows_host_get_stats(host).has_active_timers, 0,
               "m02_1 f03 win debouncer cancel stopped pump");
  CHECK_EQ_I32(prism_windows_host_tick_vsync(host, &rendered), PRISM_OK, "m02_1 f03 win flush debouncer cancel");

  /* 5. Dynamic child OwnerScope mount/unmount automatically cleans up child timeout/interval/debouncer. */
  prism_host_event_t ev_child_mount = prism_event_menu_command(926, PRISM_MENU_COMMAND_SOURCE_PROGRAMMATIC);
  prism_host_event_t ev_child_unmount = prism_event_menu_command(927, PRISM_MENU_COMMAND_SOURCE_PROGRAMMATIC);
  CHECK_EQ_I32(prism_windows_host_dispatch_event_only(host, &ev_child_mount), PRISM_OK,
               "m02_1 f03 win mount child timers");
  CHECK_EQ_I32(prism_windows_host_tick_vsync(host, &rendered), PRISM_OK,
               "m02_1 f03 win render mount child timers");
  CHECK_EQ_I32(prism_windows_host_get_stats(host).has_active_timers, 1,
               "m02_1 f03 win child timers active after mount");
  CHECK_EQ_I32(prism_windows_host_dispatch_event_only(host, &ev_child_unmount), PRISM_OK,
               "m02_1 f03 win unmount child timers");
  CHECK_EQ_I32(prism_windows_host_tick_vsync(host, &rendered), PRISM_OK,
               "m02_1 f03 win render unmount child timers");
  CHECK_EQ_I32(prism_windows_host_get_stats(host).has_active_timers, 0,
               "m02_1 f03 win child unmount cleared timers");
  CHECK_EQ_I32(prism_windows_host_set_clock_override_ms(host, 1, 12500), PRISM_OK, "m02_1 f03 win clock = 12500");
  CHECK_EQ_I32(prism_windows_host_tick_vsync(host, &rendered), PRISM_OK, "m02_1 f03 win tick after child unmount");
  CHECK_EQ_I32(rendered, 0, "m02_1 f03 win unmounted child timers never fired");

  /* Trigger a fresh 120ms timeout to redraw the status line and verify CHILD remained 0. */
  prism_host_event_t ev_verify_child = prism_event_menu_command(928, PRISM_MENU_COMMAND_SOURCE_PROGRAMMATIC);
  CHECK_EQ_I32(prism_windows_host_dispatch_event_only(host, &ev_verify_child), PRISM_OK,
               "m02_1 f03 win arm post-unmount verify timeout");
  CHECK_EQ_I32(prism_windows_host_tick_vsync(host, &rendered), PRISM_OK,
               "m02_1 f03 win flush post-unmount arm");
  CHECK_EQ_I32(prism_windows_host_set_clock_override_ms(host, 1, 12620), PRISM_OK, "m02_1 f03 win clock = 12620");
  CHECK_EQ_I32(prism_windows_host_tick_vsync(host, &rendered), PRISM_OK,
               "m02_1 f03 win fire post-unmount verify");
  CHECK_EQ_I32(rendered, 1, "m02_1 f03 win post-unmount verify rendered");
  CHECK(prism_windows_host_find_drawn_text_id_ascii(host, "F03_TO=2 IV=2 DB=1 CHILD=0") > 0,
        "m02_1 f03 win CHILD remained 0 after unmount and F03_TO=2");
  CHECK_EQ_I32(prism_windows_host_get_stats(host).has_active_timers, 0,
               "m02_1 f03 win timers converged to 0 after post-unmount verify");

  /* 6. Destroy host while a fresh user timer is still armed -> strictly clean teardown. */
  CHECK_EQ_I32(prism_windows_host_dispatch_event_only(host, &ev_to_arm), PRISM_OK,
               "m02_1 f03 win arm timer before destroy");
  CHECK_EQ_I32(prism_windows_host_get_stats(host).has_active_timers, 1,
               "m02_1 f03 win timer armed before destroy");
  prism_session_diagnostics_t d1 = {};
  prism_windows_host_stats_t f1 = {};
  CHECK_EQ_I32(static_cast<int32_t>(prism_windows_host_destroy(host, &d1, &f1)), 0,
               "m02_1 f03 win destroy armed host");
  CHECK_EQ_I32(d1.is_strictly_clean, 1, "m02_1 f03 win armed host strictly clean");

  /* Part B: Real Win32 GetMessageW run_loop + GetTickCount64 -> 120ms user timeout wakes, fires, and stops pump. */
  prism_windows_host_config_t live_cfg = prism_windows_host_onscreen_config(PRISM_APP_KIND_CUSTOM);
  live_cfg.use_clock_probe = 1;
  live_cfg.logical_width = 360.0;
  live_cfg.logical_height = 340.0;
  live_cfg.scale_factor = 1.0;
  live_cfg.vsync_coalescing = 1;
  live_cfg.caret_blink_interval_ms = 0;

  prism_windows_host_t *live_host = prism_windows_host_create(&live_cfg);
  CHECK(live_host != nullptr, "m02_1 f03 win live host created");
  if (live_host != nullptr) {
    CHECK_EQ_I32(prism_windows_host_render_frame(live_host), PRISM_OK, "m02_1 f03 win live frame 0");
    CHECK_EQ_I32(prism_windows_host_run_loop(live_host, 0, 40), PRISM_OK, "m02_1 f03 win settle ShowWindow");
    prism_host_event_t ev_live_to = prism_event_menu_command(928, PRISM_MENU_COMMAND_SOURCE_PROGRAMMATIC);
    CHECK_EQ_I32(prism_windows_host_dispatch_event_only(live_host, &ev_live_to), PRISM_OK,
                 "m02_1 f03 win live arm 120ms timeout");
    CHECK_EQ_I32(prism_windows_host_get_stats(live_host).has_active_timers, 1,
                 "m02_1 f03 win live timeout armed");
    CHECK_EQ_I32(prism_windows_host_run_loop(live_host, 0, 600), PRISM_OK,
                 "m02_1 f03 win live 600ms run_loop for 120ms user timeout");
    prism_windows_host_stats_t st_live = prism_windows_host_get_stats(live_host);
    CHECK(prism_windows_host_find_drawn_text_id_ascii(live_host, "F03_TO=1 IV=0 DB=0 CHILD=0") > 0,
          "m02_1 f03 win live user timeout fired and rendered in run_loop");
    CHECK_EQ_I32(st_live.has_active_timers, 0, "m02_1 f03 win live timers converged to 0");
    CHECK(st_live.vsync_skipped_idle_ticks >= 1,
          "m02_1 f03 win live loop skipped empty renders while waiting");

    prism_windows_host_stats_t st_idle0 = prism_windows_host_get_stats(live_host);
    CHECK_EQ_I32(prism_windows_host_run_loop(live_host, 0, 150), PRISM_OK,
                 "m02_1 f03 win live 150ms idle run_loop");
    prism_windows_host_stats_t st_idle1 = prism_windows_host_get_stats(live_host);
    CHECK_EQ_I32(st_idle1.vsync_timer_ticks, st_idle0.vsync_timer_ticks,
                 "m02_1 f03 win 0Hz idle: 0 vsync_timer_ticks");
    CHECK_EQ_I32(st_idle1.vsync_ticks_fired, st_idle0.vsync_ticks_fired,
                 "m02_1 f03 win 0Hz idle: 0 vsync_ticks_fired");
    CHECK_EQ_I32(st_idle1.commit_calls, st_idle0.commit_calls, "m02_1 f03 win 0Hz idle: 0 commits");

    prism_session_diagnostics_t d2 = {};
    prism_windows_host_stats_t f2 = {};
    CHECK_EQ_I32(static_cast<int32_t>(prism_windows_host_destroy(live_host, &d2, &f2)), 0,
                 "m02_1 f03 win destroy live host");
    CHECK_EQ_I32(d2.is_strictly_clean, 1, "m02_1 f03 win live host strictly clean");
  }

  CHECK_EQ_I32(prism_windows_text_global_live_count(), 0, "m02_1 f03 win dw_live == 0");
  CHECK_EQ_I32(prism_windows_host_global_image_live_count(), 0, "m02_1 f03 win image_live == 0");
  CHECK_EQ_I32(prism_bridge_runtime_is_clean(), 1, "m02_1 f03 win runtime_clean == 1");
  std::printf(
      "  [ok] m02_1_f03_windows_user_timers_debouncer_scope_unmount_and_idle_pump "
      "(wait_skipped=%d, idle_vsync=0)\n",
      f03_wait_skipped);
}

static void test_m02_2_windows_altgr_shortcut_suppresses_wm_char_and_unbound_passes_through(void) {
  g_tests_run += 1;

  prism_windows_host_config_t cfg = prism_windows_host_onscreen_config(PRISM_APP_KIND_CUSTOM);
  cfg.use_clock_probe = 1;
  cfg.logical_width = 360.0;
  cfg.logical_height = 280.0;
  cfg.scale_factor = 1.0;
  cfg.vsync_coalescing = 1;
  cfg.caret_blink_interval_ms = 0;

  prism_windows_host_t *host = prism_windows_host_create(&cfg);
  CHECK(host != nullptr, "m02_2 win altgr host created");
  if (host == nullptr) return;

  CHECK_EQ_I32(prism_windows_host_render_frame(host), PRISM_OK, "m02_2 win altgr frame 0");

  const int32_t kAltGr = PRISM_MODIFIER_CTRL | PRISM_MODIFIER_ALT;
  int32_t rendered = 0;
  prism_ime_substring_result_t sres = {};
  uint16_t u16_buf[64] = {};

  /* Verify editor starts focused and empty. */
  CHECK_EQ_I32(prism_windows_host_query_ime_substring(host, 0, 64, &sres, u16_buf, 64), PRISM_OK,
               "m02_2 win initial editor query");
  CHECK_EQ_I32(sres.valid, 1, "m02_2 win clock_probe editor initially focused");
  CHECK_EQ_I32(sres.utf16_len, 0, "m02_2 win editor initially empty");

  /* 1. Bound Ctrl+Alt+k shortcut consumed in WM_KEYDOWN -> paired WM_CHAR MUST be suppressed! */
  CHECK_EQ_I32(prism_windows_host_send_win32_key_down(host, static_cast<uint32_t>('K'), kAltGr, 0),
               PRISM_OK, "m02_2 win SendMessageW WM_KEYDOWN Ctrl+Alt+K");
  CHECK_EQ_I32(prism_windows_host_send_win32_char(host, static_cast<uint16_t>('@'), kAltGr),
               PRISM_OK, "m02_2 win paired WM_CHAR after bound Ctrl+Alt+K");
  CHECK_EQ_I32(prism_windows_host_tick_vsync(host, &rendered), PRISM_OK, "m02_2 win flush bound Ctrl+Alt+K");

  prism_windows_host_stats_t st1 = prism_windows_host_get_stats(host);
  CHECK_EQ_I32(st1.wm_char_altgr_suppressed_count, 1,
               "m02_2 win bound Ctrl+Alt+K suppressed paired WM_CHAR");
  CHECK_EQ_I32(st1.wm_char_altgr_events_dispatched, 0,
               "m02_2 win bound Ctrl+Alt+K dispatched 0 AltGr chars");
  CHECK(prism_windows_host_find_drawn_text_id_ascii(host, "ALTGR_SHORTCUT_HITS=1 MENU_HITS=0") > 0,
        "m02_2 win Ctrl+Alt+K triggered explicit shortcut handler");
  std::memset(&sres, 0, sizeof(sres));
  CHECK_EQ_I32(prism_windows_host_query_ime_substring(host, 0, 64, &sres, u16_buf, 64), PRISM_OK,
               "m02_2 win editor query after suppressed AltGr");
  CHECK_EQ_I32(sres.utf16_len, 0, "m02_2 win focused editor remained EMPTY after bound Ctrl+Alt+K + WM_CHAR");

  /* 2. Unbound Ctrl+Alt+q (AltGr '@') -> WM_CHAR passes through and inserts '@' into editor! */
  CHECK_EQ_I32(prism_windows_host_send_win32_key_down(host, static_cast<uint32_t>('Q'), kAltGr, 0),
               PRISM_OK, "m02_2 win SendMessageW WM_KEYDOWN unbound Ctrl+Alt+Q");
  CHECK_EQ_I32(prism_windows_host_send_win32_char(host, static_cast<uint16_t>('@'), kAltGr),
               PRISM_OK, "m02_2 win paired WM_CHAR('@') after unbound Ctrl+Alt+Q");
  CHECK_EQ_I32(prism_windows_host_tick_vsync(host, &rendered), PRISM_OK, "m02_2 win flush unbound Ctrl+Alt+Q");

  prism_windows_host_stats_t st2 = prism_windows_host_get_stats(host);
  CHECK_EQ_I32(st2.wm_char_altgr_suppressed_count, 1,
               "m02_2 win unbound Ctrl+Alt+Q did NOT suppress WM_CHAR");
  CHECK_EQ_I32(st2.wm_char_altgr_events_dispatched, 1,
               "m02_2 win unbound Ctrl+Alt+Q dispatched 1 AltGr WM_CHAR");
  std::memset(&sres, 0, sizeof(sres));
  CHECK_EQ_I32(prism_windows_host_query_ime_substring(host, 0, 64, &sres, u16_buf, 64), PRISM_OK,
               "m02_2 win editor query after unbound AltGr '@'");
  const uint16_t exp1[1] = {'@'};
  CHECK(u16_equals_units(u16_buf, sres.utf16_len, exp1, 1),
        "m02_2 win unbound AltGr inserted '@' cleanly");

  /* 3. Surrogate-pair WM_CHAR after bound Ctrl+Alt+K -> both high & low units suppressed cleanly. */
  CHECK_EQ_I32(prism_windows_host_send_win32_key_down(host, static_cast<uint32_t>('K'), kAltGr, 0),
               PRISM_OK, "m02_2 win bound Ctrl+Alt+K before surrogate WM_CHAR");
  CHECK_EQ_I32(prism_windows_host_send_win32_char(host, 0xD83DU, kAltGr),
               PRISM_OK, "m02_2 win suppressed high surrogate");
  CHECK_EQ_I32(prism_windows_host_send_win32_char(host, 0xDE80U, kAltGr),
               PRISM_OK, "m02_2 win suppressed low surrogate");
  CHECK_EQ_I32(prism_windows_host_tick_vsync(host, &rendered), PRISM_OK, "m02_2 win flush surrogate suppress");
  CHECK_EQ_I32(prism_windows_host_get_stats(host).wm_char_altgr_suppressed_count, 2,
               "m02_2 win surrogate pair suppressed cleanly as 1 char");
  std::memset(&sres, 0, sizeof(sres));
  CHECK_EQ_I32(prism_windows_host_query_ime_substring(host, 0, 64, &sres, u16_buf, 64), PRISM_OK,
               "m02_2 win editor query after suppressed surrogate");
  CHECK(u16_equals_units(u16_buf, sres.utf16_len, exp1, 1),
        "m02_2 win editor unaffected by suppressed surrogate WM_CHAR");

  /* 4. WM_KEYUP clears suppress_next_altgr_char when no WM_CHAR arrived -> subsequent 'a' inserts! */
  CHECK_EQ_I32(prism_windows_host_send_win32_key_down(host, static_cast<uint32_t>('K'), kAltGr, 0),
               PRISM_OK, "m02_2 win bound Ctrl+Alt+K (no WM_CHAR) before WM_KEYUP");
  CHECK_EQ_I32(prism_windows_host_send_win32_key_up(host, static_cast<uint32_t>('K'), kAltGr),
               PRISM_OK, "m02_2 win WM_KEYUP clears suppress flag");
  CHECK_EQ_I32(prism_windows_host_send_win32_char(host, static_cast<uint16_t>('a'), 0),
               PRISM_OK, "m02_2 win normal 'a' after WM_KEYUP");
  CHECK_EQ_I32(prism_windows_host_tick_vsync(host, &rendered), PRISM_OK, "m02_2 win flush 'a'");
  std::memset(&sres, 0, sizeof(sres));
  CHECK_EQ_I32(prism_windows_host_query_ime_substring(host, 0, 64, &sres, u16_buf, 64), PRISM_OK,
               "m02_2 win editor query after 'a'");
  const uint16_t exp2[2] = {'@', 'a'};
  CHECK(u16_equals_units(u16_buf, sres.utf16_len, exp2, 2),
        "m02_2 win WM_KEYUP cleared suppress flag so 'a' inserted");

  /* 5. WM_KILLFOCUS clears suppress_next_altgr_char -> subsequent 'b' after refocus inserts! */
  CHECK_EQ_I32(prism_windows_host_send_win32_key_down(host, static_cast<uint32_t>('K'), kAltGr, 0),
               PRISM_OK, "m02_2 win bound Ctrl+Alt+K before WM_KILLFOCUS");
  CHECK_EQ_I32(prism_windows_host_send_win32_focus_change(host, 0), PRISM_OK, "m02_2 win WM_KILLFOCUS");
  CHECK_EQ_I32(prism_windows_host_send_win32_focus_change(host, 1), PRISM_OK, "m02_2 win WM_SETFOCUS");
  CHECK_EQ_I32(prism_windows_host_send_win32_char(host, static_cast<uint16_t>('b'), 0),
               PRISM_OK, "m02_2 win normal 'b' after WM_KILLFOCUS");
  CHECK_EQ_I32(prism_windows_host_tick_vsync(host, &rendered), PRISM_OK, "m02_2 win flush 'b'");
  std::memset(&sres, 0, sizeof(sres));
  CHECK_EQ_I32(prism_windows_host_query_ime_substring(host, 0, 64, &sres, u16_buf, 64), PRISM_OK,
               "m02_2 win editor query after 'b'");
  const uint16_t exp3[3] = {'@', 'a', 'b'};
  CHECK(u16_equals_units(u16_buf, sres.utf16_len, exp3, 3),
        "m02_2 win WM_KILLFOCUS cleared suppress flag so 'b' inserted");

  /* 6. Non-AltGr WM_KEYDOWN clears suppress_next_altgr_char -> subsequent 'c' inserts! */
  CHECK_EQ_I32(prism_windows_host_send_win32_key_down(host, static_cast<uint32_t>('K'), kAltGr, 0),
               PRISM_OK, "m02_2 win bound Ctrl+Alt+K before non-AltGr WM_KEYDOWN");
  CHECK_EQ_I32(prism_windows_host_send_win32_key_down(host, static_cast<uint32_t>('C'), 0, 0),
               PRISM_OK, "m02_2 win non-AltGr WM_KEYDOWN 'C'");
  CHECK_EQ_I32(prism_windows_host_send_win32_char(host, static_cast<uint16_t>('c'), 0),
               PRISM_OK, "m02_2 win normal 'c' after non-AltGr keydown");
  CHECK_EQ_I32(prism_windows_host_tick_vsync(host, &rendered), PRISM_OK, "m02_2 win flush 'c'");
  std::memset(&sres, 0, sizeof(sres));
  CHECK_EQ_I32(prism_windows_host_query_ime_substring(host, 0, 64, &sres, u16_buf, 64), PRISM_OK,
               "m02_2 win editor query after 'c'");
  const uint16_t exp4[4] = {'@', 'a', 'b', 'c'};
  CHECK(u16_equals_units(u16_buf, sres.utf16_len, exp4, 4),
        "m02_2 win non-AltGr WM_KEYDOWN cleared suppress flag so 'c' inserted");

  prism_session_diagnostics_t diag = {};
  prism_windows_host_stats_t final_stats = {};
  CHECK_EQ_I32(static_cast<int32_t>(prism_windows_host_destroy(host, &diag, &final_stats)), 0,
               "m02_2 win destroy altgr host");
  CHECK_EQ_I32(diag.is_strictly_clean, 1, "m02_2 win altgr host strictly clean");
  CHECK_EQ_I32(prism_windows_text_global_live_count(), 0, "m02_2 win altgr dw_live == 0");
  CHECK_EQ_I32(prism_windows_host_global_image_live_count(), 0, "m02_2 win altgr image_live == 0");
  CHECK_EQ_I32(prism_windows_host_global_d2d_bitmap_live_count(), 0, "m02_2 win altgr d2d_bitmap_live == 0");
  CHECK_EQ_I32(prism_bridge_runtime_is_clean(), 1, "m02_2 win altgr runtime_clean == 1");
  std::printf(
      "  [ok] m02_2_windows_altgr_shortcut_suppresses_wm_char_and_unbound_passes_through "
      "(suppressed=%d, altgr_dispatched=%d, editor='@abc')\n",
      final_stats.wm_char_altgr_suppressed_count,
      final_stats.wm_char_altgr_events_dispatched);
}

static void test_m02_2_windows_external_root_and_initial_window_config_passthrough(void) {
  g_tests_run += 1;

  CHECK_EQ_I32(prism_bridge_probe_configure_external_app(1), PRISM_OK,
               "m02_2 win configure external probe mode 1");
  prism_initial_window_config_t init_cfg = {};
  CHECK_EQ_I32(prism_bridge_query_initial_window_config(&init_cfg), PRISM_OK,
               "m02_2 win query initial window config");
  CHECK_EQ_I32(init_cfg.has_config, 1, "m02_2 win has_config == 1");

  prism_windows_host_config_t cfg = prism_windows_host_onscreen_config(PRISM_APP_KIND_CUSTOM);
  prism_windows_host_apply_initial_window_config(&cfg, &init_cfg);

  prism_windows_host_t *host = prism_windows_host_create(&cfg);
  CHECK(host != nullptr, "m02_2 win external probe host created");
  if (host != nullptr) {
    CHECK_EQ_I32(prism_windows_host_render_frame(host), PRISM_OK, "m02_2 win external probe frame 0");
    CHECK(prism_windows_host_find_drawn_text_id_ascii(host, "EXTERNAL_PROBE_V1") > 0,
          "m02_2 win external registered root rendered EXTERNAL_PROBE_V1");

    char title_buf[256] = {};
    CHECK_EQ_I32(prism_windows_host_get_title(host, title_buf, sizeof(title_buf)), PRISM_OK,
                 "m02_2 win read applied title");
    CHECK(std::strcmp(title_buf, "Prism External Probe \xF0\x9F\x9A\x80") == 0,
          "m02_2 win Unicode UTF-8 title applied from WindowConfig");

    double mnw = 0.0, mnh = 0.0, mxw = 0.0, mxh = 0.0;
    CHECK_EQ_I32(prism_windows_host_get_size_constraints(host, &mnw, &mnh, &mxw, &mxh), PRISM_OK,
                 "m02_2 win read applied constraints");
    CHECK(mnw == 400.0 && mnh == 300.0 && mxw == 2560.0 && mxh == 1440.0,
          "m02_2 win min/max size constraints applied from WindowConfig");

    prism_windows_host_stats_t st = prism_windows_host_get_stats(host);
    CHECK_EQ_I32(static_cast<int32_t>(st.active_appearance),
                 static_cast<int32_t>(PRISM_WINDOWS_APPEARANCE_DARK),
                 "m02_2 win dark appearance applied from WindowConfig");
    CHECK_EQ_I32(st.vsync_coalescing_enabled, 1, "m02_2 win vsync_coalescing applied");
    CHECK_EQ_I32(st.caret_blink_interval_ms, 420, "m02_2 win caret_blink_ms == 420 applied");

    prism_workspace_snapshot_t ws_snap = {};
    CHECK_EQ_I32(prism_windows_host_query_workspace_snapshot(host, &ws_snap), PRISM_ERR_NOT_AVAILABLE,
                 "m02_2 win non-workspace external root has no workspace snapshot");

    /* N-04: Non-workspace external root smoke run_loop completes cleanly without FOCUS_EDITOR. */
    CHECK_EQ_I32(prism_windows_host_run_loop(host, 2, 3000), PRISM_OK,
                 "m02_2 win external root smoke run_loop ok");
    prism_windows_host_stats_t st_after = prism_windows_host_get_stats(host);
    CHECK_EQ_I32(st_after.run_loop_timed_out, 0, "m02_2 win external root smoke did not time out");
    CHECK(st_after.commit_calls - st.commit_calls >= 2,
          "m02_2 win external root rendered >= 2 smoke frames");

    prism_session_diagnostics_t d1 = {};
    prism_windows_host_stats_t f1 = {};
    CHECK_EQ_I32(static_cast<int32_t>(prism_windows_host_destroy(host, &d1, &f1)), 0,
                 "m02_2 win destroy external host");
    CHECK_EQ_I32(d1.is_strictly_clean, 1, "m02_2 win external host strictly clean");
  }

  /* CLI override precedence check: explicit overrides win over registered WindowConfig. */
  prism_windows_host_config_t cli_cfg = prism_windows_host_onscreen_config(PRISM_APP_KIND_CUSTOM);
  prism_windows_host_apply_initial_window_config(&cli_cfg, &init_cfg);
  cli_cfg.logical_width = 720.0;
  cli_cfg.logical_height = 480.0;
  cli_cfg.appearance = PRISM_WINDOWS_APPEARANCE_LIGHT;
  cli_cfg.title_utf8 = "CLI Override Title";
  cli_cfg.caret_blink_interval_ms = 0;

  prism_windows_host_t *cli_host = prism_windows_host_create(&cli_cfg);
  CHECK(cli_host != nullptr, "m02_2 win CLI override host created");
  if (cli_host != nullptr) {
    char title_buf[128] = {};
    CHECK_EQ_I32(prism_windows_host_get_title(cli_host, title_buf, sizeof(title_buf)), PRISM_OK,
                 "m02_2 win read CLI override title");
    CHECK(std::strcmp(title_buf, "CLI Override Title") == 0, "m02_2 win CLI title overrides WindowConfig");
    prism_windows_host_stats_t st_cli = prism_windows_host_get_stats(cli_host);
    CHECK_EQ_I32(static_cast<int32_t>(st_cli.active_appearance),
                 static_cast<int32_t>(PRISM_WINDOWS_APPEARANCE_LIGHT),
                 "m02_2 win CLI appearance overrides WindowConfig");
    CHECK_EQ_I32(st_cli.caret_blink_interval_ms, 0, "m02_2 win CLI blink_ms overrides WindowConfig");

    prism_session_diagnostics_t d2 = {};
    prism_windows_host_stats_t f2 = {};
    CHECK_EQ_I32(static_cast<int32_t>(prism_windows_host_destroy(cli_host, &d2, &f2)), 0,
                 "m02_2 win destroy CLI host");
    CHECK_EQ_I32(d2.is_strictly_clean, 1, "m02_2 win CLI host strictly clean");
  }

  CHECK_EQ_I32(prism_bridge_probe_configure_external_app(0), PRISM_OK,
               "m02_2 win restore default external app fixture");
  CHECK_EQ_I32(prism_windows_text_global_live_count(), 0, "m02_2 win external dw_live == 0");
  CHECK_EQ_I32(prism_windows_host_global_image_live_count(), 0, "m02_2 win external image_live == 0");
  CHECK_EQ_I32(prism_windows_host_global_d2d_bitmap_live_count(), 0,
               "m02_2 win external d2d_bitmap_live == 0");
  CHECK_EQ_I32(prism_bridge_runtime_is_clean(), 1, "m02_2 win external runtime_clean == 1");
  std::printf(
      "  [ok] m02_2_windows_external_root_and_initial_window_config_passthrough "
      "(title/dark/constraints/CLI-override/smoke=OK)\n");
}

/* ---- Test 82 (M-04 / D-05): Windows UIAutomation UIA_AutomationIdPropertyId roundtrip, UTF-16 update & teardown ---- */

static void win_test_wr_i32_le(uint8_t *p, int32_t v) {
  uint32_t u = static_cast<uint32_t>(v);
  p[0] = static_cast<uint8_t>(u & 0xFFU);
  p[1] = static_cast<uint8_t>((u >> 8) & 0xFFU);
  p[2] = static_cast<uint8_t>((u >> 16) & 0xFFU);
  p[3] = static_cast<uint8_t>((u >> 24) & 0xFFU);
}

static void win_test_wr_f64_le(uint8_t *p, double d) {
  uint64_t u = 0ULL;
  std::memcpy(&u, &d, sizeof(u));
  for (int i = 0; i < 8; i++) {
    p[i] = static_cast<uint8_t>((u >> (i * 8)) & 0xFFULL);
  }
}

static size_t win_build_prma_two_node_pkt(
    uint8_t *buf,
    size_t cap,
    int32_t seq,
    int32_t flags,
    int32_t child_state_flags,
    const uint16_t *child_id_u16,
    int32_t child_id_len) {
  int32_t root_aligned = prism_a11y_node_record_aligned_bytes_ex(1, 3, 0, 0);
  int32_t child_aligned = prism_a11y_node_record_aligned_bytes_ex(0, 3, 0, child_id_len);
  size_t total = static_cast<size_t>(PRISM_A11Y_UPDATE_HEADER_BYTES) +
                 static_cast<size_t>(root_aligned) +
                 static_cast<size_t>(child_aligned);
  if (root_aligned < PRISM_A11Y_NODE_HEADER_BYTES ||
      child_aligned < PRISM_A11Y_NODE_HEADER_BYTES ||
      total > cap) {
    return 0U;
  }
  std::memset(buf, 0, total);
  win_test_wr_i32_le(buf + 0, static_cast<int32_t>(PRISM_A11Y_UPDATE_MAGIC));
  win_test_wr_i32_le(buf + 4, PRISM_PROTOCOL_VERSION);
  win_test_wr_i32_le(buf + 8, static_cast<int32_t>(total));
  win_test_wr_i32_le(buf + 12, seq);
  win_test_wr_i32_le(buf + 16, 1); /* root_id */
  win_test_wr_i32_le(buf + 20, 0);
  win_test_wr_i32_le(buf + 24, 0);
  win_test_wr_i32_le(buf + 28, flags);
  win_test_wr_i32_le(buf + 32, 2); /* upsert_count */
  win_test_wr_i32_le(buf + 36, 0);

  uint8_t *r0 = buf + PRISM_A11Y_UPDATE_HEADER_BYTES;
  win_test_wr_i32_le(r0 + 0, 1);
  win_test_wr_i32_le(r0 + 4, 0);
  win_test_wr_i32_le(r0 + 8, PRISM_A11Y_ROLE_WINDOW);
  win_test_wr_i32_le(r0 + 32, -1);
  win_test_wr_i32_le(r0 + 40, -1);
  win_test_wr_i32_le(r0 + 44, -1);
  win_test_wr_i32_le(r0 + 48, 1);
  win_test_wr_i32_le(r0 + 52, 3);
  win_test_wr_i32_le(r0 + 56, 0);
  win_test_wr_i32_le(r0 + 60, 0);
  win_test_wr_f64_le(r0 + 64, 0.0);
  win_test_wr_f64_le(r0 + 72, 0.0);
  win_test_wr_f64_le(r0 + 80, 420.0);
  win_test_wr_f64_le(r0 + 88, 320.0);
  uint8_t *p0 = r0 + PRISM_A11Y_NODE_HEADER_BYTES;
  win_test_wr_i32_le(p0, 2);
  p0 += 4;
  const uint16_t win_name[3] = { 'W', 'i', 'n' };
  for (int i = 0; i < 3; i++) {
    p0[0] = static_cast<uint8_t>(win_name[i] & 0xFFU);
    p0[1] = static_cast<uint8_t>((win_name[i] >> 8) & 0xFFU);
    p0 += 2;
  }

  uint8_t *r1 = r0 + root_aligned;
  win_test_wr_i32_le(r1 + 0, 2);
  win_test_wr_i32_le(r1 + 4, 1);
  win_test_wr_i32_le(r1 + 8, PRISM_A11Y_ROLE_BUTTON);
  win_test_wr_i32_le(r1 + 12, child_state_flags);
  win_test_wr_i32_le(r1 + 16, PRISM_A11Y_ACTION_MASK_PRESS);
  win_test_wr_i32_le(r1 + 32, -1);
  win_test_wr_i32_le(r1 + 40, -1);
  win_test_wr_i32_le(r1 + 44, -1);
  win_test_wr_i32_le(r1 + 48, 0);
  win_test_wr_i32_le(r1 + 52, 3);
  win_test_wr_i32_le(r1 + 56, 0);
  win_test_wr_i32_le(r1 + 60, child_id_len);
  win_test_wr_f64_le(r1 + 64, 16.0);
  win_test_wr_f64_le(r1 + 72, 16.0);
  win_test_wr_f64_le(r1 + 80, 120.0);
  win_test_wr_f64_le(r1 + 88, 36.0);
  uint8_t *p1 = r1 + PRISM_A11Y_NODE_HEADER_BYTES;
  const uint16_t btn_name[3] = { 'B', 't', 'n' };
  for (int i = 0; i < 3; i++) {
    p1[0] = static_cast<uint8_t>(btn_name[i] & 0xFFU);
    p1[1] = static_cast<uint8_t>((btn_name[i] >> 8) & 0xFFU);
    p1 += 2;
  }
  for (int32_t i = 0; i < child_id_len; i++) {
    p1[0] = static_cast<uint8_t>(child_id_u16[i] & 0xFFU);
    p1[1] = static_cast<uint8_t>((child_id_u16[i] >> 8) & 0xFFU);
    p1 += 2;
  }
  return total;
}

static void test_m04_windows_a11y_automation_id_roundtrip_unicode_update_and_teardown(void) {
  g_tests_run += 1;

  CHECK_EQ_I32(prism_windows_a11y_live_provider_count(), 0, "m04 uia_live == 0 before test");

  prism_windows_host_config_t cfg = prism_windows_host_default_config(PRISM_APP_KIND_COUNTER);
  cfg.logical_width = 420.0;
  cfg.logical_height = 320.0;
  cfg.scale_factor = 1.0;

  prism_windows_host_t *host = prism_windows_host_create(&cfg);
  CHECK(host != nullptr, "m04 Windows Counter host created");
  if (host == nullptr) {
    return;
  }
  CHECK_EQ_I32(prism_windows_host_render_frame(host), PRISM_OK, "m04 render frame 0");

  {
    WinComPtr<IRawElementProviderFragmentRoot> root;
    CHECK(SUCCEEDED(prism_windows_host_get_a11y_root_provider(host, root.put())) && root,
          "m04 got UIA root provider");
    WinComPtr<IRawElementProviderFragment> rootFrag;
    CHECK(SUCCEEDED(root->QueryInterface(
              __uuidof(IRawElementProviderFragment), reinterpret_cast<void **>(rootFrag.put()))) &&
              rootFrag,
          "m04 root QI IRawElementProviderFragment");
    WinComPtr<IRawElementProviderSimple> rootSimple;
    CHECK(SUCCEEDED(root->QueryInterface(
              __uuidof(IRawElementProviderSimple), reinterpret_cast<void **>(rootSimple.put()))) &&
              rootSimple,
          "m04 root QI IRawElementProviderSimple");

    /* 1. Verify MoonBit-emitted a11y_id values via UIA_AutomationIdPropertyId */
    std::wstring aid;
    CHECK(uia_get_str_prop(rootSimple.get(), UIA_AutomationIdPropertyId, &aid) && aid.empty(),
          "m04 Window UIA_AutomationIdPropertyId == \"\"");

    WinComPtr<IRawElementProviderSimple> rootGrp =
        uia_find_recursive(rootFrag.get(), UIA_GroupControlTypeId, L"group", L"Counter App", 0);
    WinComPtr<IRawElementProviderSimple> cntGrp =
        uia_find_recursive(rootFrag.get(), UIA_GroupControlTypeId, L"group", L"Counter", 0);
    WinComPtr<IRawElementProviderSimple> incBtn =
        uia_find_recursive(rootFrag.get(), UIA_ButtonControlTypeId, L"button", L"Increment", 0);
    WinComPtr<IRawElementProviderSimple> themeBtn =
        uia_find_recursive(rootFrag.get(), UIA_ButtonControlTypeId, L"button", L"Theme", 0);
    CHECK(rootGrp && cntGrp && incBtn && themeBtn, "m04 found all Counter UIA providers");

    CHECK(uia_get_str_prop(rootGrp.get(), UIA_AutomationIdPropertyId, &aid) && aid == L"counter.root",
          "m04 Counter App AutomationId == counter.root");
    CHECK(uia_get_str_prop(cntGrp.get(), UIA_AutomationIdPropertyId, &aid) && aid == L"counter.value",
          "m04 Counter text AutomationId == counter.value");
    CHECK(uia_get_str_prop(incBtn.get(), UIA_AutomationIdPropertyId, &aid) && aid == L"counter.increment",
          "m04 Increment AutomationId == counter.increment");
    CHECK(uia_get_str_prop(themeBtn.get(), UIA_AutomationIdPropertyId, &aid) && aid.empty(),
          "m04 untagged Theme AutomationId == \"\"");

    /* 2. Dynamic incremental PRMA updates (ASCII -> CJK+Emoji+NUL -> empty -> hidden -> unavailable) */
    prism_windows_a11y_t *probe = prism_windows_a11y_create(host);
    CHECK(probe != nullptr, "m04 standalone prism_windows_a11y_t created");
    if (probe != nullptr) {
      uint64_t wh = prism_windows_host_get_window_handle(host);
      uint8_t pkt[512];

      const uint16_t id_ascii[8] = { 'b', 't', 'n', '.', 'i', 'n', 'i', 't' };
      size_t len1 = win_build_prma_two_node_pkt(
          pkt, sizeof(pkt), 1, PRISM_A11Y_UPDATE_FLAG_FULL_RESET, 0, id_ascii, 8);
      CHECK(len1 > 0U, "m04 built initial PRMA");
      prism_windows_a11y_on_update(probe, wh, pkt, static_cast<int32_t>(len1));

      WinComPtr<IRawElementProviderSimple> dynProv;
      CHECK(SUCCEEDED(prism_windows_a11y_get_provider_for_node_id(probe, 2, dynProv.put())) && dynProv,
            "m04 lookup dynamic UIA provider");
      CHECK(uia_get_str_prop(dynProv.get(), UIA_AutomationIdPropertyId, &aid) && aid == L"btn.init",
            "m04 initial AutomationId == btn.init");

      const uint16_t id_uni[9] = {
          'i', 'd', '-', 0x4E2DU, 0x6587U, 0xD83DU, 0xDE80U, 0x0000U, '!'
      };
      size_t len2 = win_build_prma_two_node_pkt(pkt, sizeof(pkt), 2, 0, 0, id_uni, 9);
      CHECK(len2 > 0U, "m04 built unicode PRMA");
      prism_windows_a11y_on_update(probe, wh, pkt, static_cast<int32_t>(len2));
      std::wstring exp_uni(reinterpret_cast<const wchar_t *>(id_uni), 9);
      CHECK(uia_get_str_prop(dynProv.get(), UIA_AutomationIdPropertyId, &aid) &&
                aid.size() == 9U && aid == exp_uni,
            "m04 dynamic CJK + Emoji surrogate + embedded NUL AutomationId exact");

      size_t len3 = win_build_prma_two_node_pkt(pkt, sizeof(pkt), 3, 0, 0, nullptr, 0);
      CHECK(len3 > 0U, "m04 built empty clear PRMA");
      prism_windows_a11y_on_update(probe, wh, pkt, static_cast<int32_t>(len3));
      CHECK(uia_get_str_prop(dynProv.get(), UIA_AutomationIdPropertyId, &aid) && aid.empty(),
            "m04 cleared AutomationId == \"\"");

      size_t len4 = win_build_prma_two_node_pkt(
          pkt, sizeof(pkt), 4, 0, PRISM_A11Y_STATE_HIDDEN, id_ascii, 8);
      CHECK(len4 > 0U, "m04 built hidden node PRMA");
      prism_windows_a11y_on_update(probe, wh, pkt, static_cast<int32_t>(len4));
      WinVariant hiddenVar;
      CHECK(dynProv->GetPropertyValue(UIA_AutomationIdPropertyId, &hiddenVar.v) ==
                UIA_E_ELEMENTNOTAVAILABLE,
            "m04 hidden provider returns UIA_E_ELEMENTNOTAVAILABLE");

      prism_windows_a11y_destroy(probe);
      WinVariant deadVar;
      CHECK(dynProv->GetPropertyValue(UIA_AutomationIdPropertyId, &deadVar.v) ==
                UIA_E_ELEMENTNOTAVAILABLE,
            "m04 destroyed provider returns UIA_E_ELEMENTNOTAVAILABLE");
    }

    /* 3. Unmounting dynamic subtree via ClearLastNode disconnects Increment provider -> unavailable */
    prism_host_event_t ev_clear = prism_event_clear_last_node();
    CHECK_EQ_I32(prism_windows_host_dispatch_event(host, &ev_clear), PRISM_OK, "m04 clear_last_node");
    WinVariant staleVar;
    CHECK(incBtn->GetPropertyValue(UIA_AutomationIdPropertyId, &staleVar.v) ==
              UIA_E_ELEMENTNOTAVAILABLE,
          "m04 removed Increment provider returns UIA_E_ELEMENTNOTAVAILABLE");
  }

  prism_session_diagnostics_t diag = {};
  prism_windows_host_stats_t fstats = {};
  CHECK_EQ_I32(static_cast<int32_t>(prism_windows_host_destroy(host, &diag, &fstats)), 0,
               "m04 destroy Windows Counter host");
  CHECK_EQ_I32(diag.is_strictly_clean, 1, "m04 Windows Counter host strictly clean");
  CHECK_EQ_I32(prism_windows_a11y_live_provider_count(), 0, "m04 uia_live == 0 after destroy");
  std::printf(
      "  [ok] m04_windows_a11y_automation_id_roundtrip_unicode_update_and_teardown "
      "(counter/unicode/clear/hidden/teardown=OK)\n");
}

static size_t win_build_prma_text_field_pkt(
    uint8_t *buf,
    size_t cap,
    int32_t seq,
    int32_t flags,
    int32_t child_state_flags) {
  size_t root_aligned = static_cast<size_t>(PRISM_A11Y_NODE_HEADER_BYTES) + 16U;
  size_t child_aligned = static_cast<size_t>(PRISM_A11Y_NODE_HEADER_BYTES) + 16U;
  size_t total = static_cast<size_t>(PRISM_A11Y_UPDATE_HEADER_BYTES) + root_aligned + child_aligned;
  if (total > cap) {
    return 0U;
  }
  std::memset(buf, 0, total);
  win_test_wr_i32_le(buf + 0, static_cast<int32_t>(PRISM_A11Y_UPDATE_MAGIC));
  win_test_wr_i32_le(buf + 4, PRISM_PROTOCOL_VERSION);
  win_test_wr_i32_le(buf + 8, static_cast<int32_t>(total));
  win_test_wr_i32_le(buf + 12, seq);
  win_test_wr_i32_le(buf + 16, 1);
  win_test_wr_i32_le(buf + 28, flags);
  win_test_wr_i32_le(buf + 32, 2);

  uint8_t *r0 = buf + PRISM_A11Y_UPDATE_HEADER_BYTES;
  win_test_wr_i32_le(r0 + 0, 1);
  win_test_wr_i32_le(r0 + 4, 0);
  win_test_wr_i32_le(r0 + 8, PRISM_A11Y_ROLE_WINDOW);
  win_test_wr_i32_le(r0 + 32, -1);
  win_test_wr_i32_le(r0 + 40, -1);
  win_test_wr_i32_le(r0 + 44, -1);
  win_test_wr_i32_le(r0 + 48, 1);
  win_test_wr_i32_le(r0 + 52, 3);
  win_test_wr_f64_le(r0 + 80, 420.0);
  win_test_wr_f64_le(r0 + 88, 320.0);
  uint8_t *p0 = r0 + PRISM_A11Y_NODE_HEADER_BYTES;
  win_test_wr_i32_le(p0, 2);
  p0 += 4;
  const uint16_t win_name[3] = { 'W', 'i', 'n' };
  for (int i = 0; i < 3; i++) {
    p0[0] = static_cast<uint8_t>(win_name[i] & 0xFFU);
    p0[1] = static_cast<uint8_t>((win_name[i] >> 8) & 0xFFU);
    p0 += 2;
  }

  uint8_t *r1 = r0 + root_aligned;
  win_test_wr_i32_le(r1 + 0, 2);
  win_test_wr_i32_le(r1 + 4, 1);
  win_test_wr_i32_le(r1 + 8, PRISM_A11Y_ROLE_TEXT_FIELD);
  win_test_wr_i32_le(r1 + 12, child_state_flags);
  win_test_wr_i32_le(r1 + 16, PRISM_A11Y_ACTION_MASK_FOCUS | PRISM_A11Y_ACTION_MASK_SET_VALUE);
  win_test_wr_i32_le(r1 + 32, -1);
  win_test_wr_i32_le(r1 + 40, -1);
  win_test_wr_i32_le(r1 + 44, -1);
  win_test_wr_i32_le(r1 + 48, 0);
  win_test_wr_i32_le(r1 + 52, 3); /* name_len */
  win_test_wr_i32_le(r1 + 56, 4); /* value_len */
  win_test_wr_i32_le(r1 + 60, 0);
  win_test_wr_f64_le(r1 + 64, 16.0);
  win_test_wr_f64_le(r1 + 72, 16.0);
  win_test_wr_f64_le(r1 + 80, 180.0);
  win_test_wr_f64_le(r1 + 88, 32.0);
  uint8_t *p1 = r1 + PRISM_A11Y_NODE_HEADER_BYTES;
  const uint16_t fld_name[3] = { 'P', 'w', 'd' };
  const uint16_t fld_val[4] = { 0x2022U, 0x2022U, 0x2022U, 0x2022U };
  for (int i = 0; i < 3; i++) {
    p1[0] = static_cast<uint8_t>(fld_name[i] & 0xFFU);
    p1[1] = static_cast<uint8_t>((fld_name[i] >> 8) & 0xFFU);
    p1 += 2;
  }
  for (int i = 0; i < 4; i++) {
    p1[0] = static_cast<uint8_t>(fld_val[i] & 0xFFU);
    p1[1] = static_cast<uint8_t>((fld_val[i] >> 8) & 0xFFU);
    p1 += 2;
  }
  return total;
}

static void test_m02_windows_a11y_is_password_property(void) {
  g_tests_run += 1;

  CHECK_EQ_I32(prism_windows_a11y_live_provider_count(), 0, "m02_sec uia_live == 0 before test");

  prism_windows_host_config_t cfg = prism_windows_host_default_config(PRISM_APP_KIND_COUNTER);
  cfg.logical_width = 420.0;
  cfg.logical_height = 320.0;
  cfg.scale_factor = 1.0;

  prism_windows_host_t *host = prism_windows_host_create(&cfg);
  CHECK(host != nullptr, "m02_sec Windows host created");
  if (host == nullptr) {
    return;
  }
  CHECK_EQ_I32(prism_windows_host_render_frame(host), PRISM_OK, "m02_sec render frame 0");

  {
    prism_windows_a11y_t *probe = prism_windows_a11y_create(host);
    CHECK(probe != nullptr, "m02_sec standalone prism_windows_a11y_t created");
    if (probe != nullptr) {
      uint64_t wh = prism_windows_host_get_window_handle(host);
      uint8_t pkt[512];

      /* 1. PRISM_A11Y_STATE_SECURE set -> UIA_IsPasswordPropertyId == true & masked value */
      size_t len1 = win_build_prma_text_field_pkt(
          pkt, sizeof(pkt), 1, PRISM_A11Y_UPDATE_FLAG_FULL_RESET, PRISM_A11Y_STATE_SECURE);
      CHECK(len1 > 0U, "m02_sec built secure PRMA");
      prism_windows_a11y_on_update(probe, wh, pkt, static_cast<int32_t>(len1));

      WinComPtr<IRawElementProviderSimple> prov;
      CHECK(SUCCEEDED(prism_windows_a11y_get_provider_for_node_id(probe, 2, prov.put())) && prov,
            "m02_sec lookup UIA provider for node 2");
      bool isPwd = false;
      CHECK(uia_get_bool_prop(prov.get(), UIA_IsPasswordPropertyId, &isPwd) && isPwd,
            "m02_sec PRISM_A11Y_STATE_SECURE -> UIA_IsPasswordPropertyId == true");

      WinComPtr<IUnknown> valUnk;
      WinComPtr<IValueProvider> valProv;
      CHECK(SUCCEEDED(prov->GetPatternProvider(UIA_ValuePatternId, valUnk.put())) && valUnk &&
                SUCCEEDED(valUnk->QueryInterface(
                    __uuidof(IValueProvider), reinterpret_cast<void **>(valProv.put()))) &&
                valProv,
            "m02_sec secure field exposes IValueProvider");
      WinBstr maskedVal;
      const wchar_t expBullets[5] = {
          static_cast<wchar_t>(0x2022U),
          static_cast<wchar_t>(0x2022U),
          static_cast<wchar_t>(0x2022U),
          static_cast<wchar_t>(0x2022U),
          L'\0'
      };
      CHECK(SUCCEEDED(valProv->get_Value(maskedVal.put())) && maskedVal.b != nullptr &&
                std::wcscmp(maskedVal.b, expBullets) == 0,
            "m02_sec IValueProvider::get_Value == masked bullets");
      valProv.reset();
      valUnk.reset();

      /* 2. Clearing PRISM_A11Y_STATE_SECURE -> UIA_IsPasswordPropertyId == false */
      size_t len2 = win_build_prma_text_field_pkt(pkt, sizeof(pkt), 2, 0, 0);
      CHECK(len2 > 0U, "m02_sec built non-secure PRMA");
      prism_windows_a11y_on_update(probe, wh, pkt, static_cast<int32_t>(len2));
      CHECK(uia_get_bool_prop(prov.get(), UIA_IsPasswordPropertyId, &isPwd) && !isPwd,
            "m02_sec cleared PRISM_A11Y_STATE_SECURE -> UIA_IsPasswordPropertyId == false");

      /* 3. Hidden node -> UIA_E_ELEMENTNOTAVAILABLE */
      size_t len3 = win_build_prma_text_field_pkt(
          pkt, sizeof(pkt), 3, 0, PRISM_A11Y_STATE_HIDDEN | PRISM_A11Y_STATE_SECURE);
      CHECK(len3 > 0U, "m02_sec built hidden secure PRMA");
      prism_windows_a11y_on_update(probe, wh, pkt, static_cast<int32_t>(len3));
      WinVariant hiddenVar;
      CHECK(prov->GetPropertyValue(UIA_IsPasswordPropertyId, &hiddenVar.v) ==
                UIA_E_ELEMENTNOTAVAILABLE,
            "m02_sec hidden secure provider returns UIA_E_ELEMENTNOTAVAILABLE");

      prism_windows_a11y_destroy(probe);
    }
  }

  prism_session_diagnostics_t diag = {};
  prism_windows_host_stats_t fstats = {};
  CHECK_EQ_I32(static_cast<int32_t>(prism_windows_host_destroy(host, &diag, &fstats)), 0,
               "m02_sec destroy Windows host");
  CHECK_EQ_I32(diag.is_strictly_clean, 1, "m02_sec Windows host strictly clean");
  CHECK_EQ_I32(prism_windows_a11y_live_provider_count(), 0, "m02_sec uia_live == 0 after destroy");
  std::printf(
      "  [ok] m02_windows_a11y_is_password_property "
      "(secure_true/masked_value/toggle_false/hidden/teardown=OK)\n");
}

static void test_m03_2_f04_windows_appearance_hot_switch_wm_settingchange_and_dedup(void) {
  g_tests_run += 1;

  CHECK_EQ_I32(prism_bridge_probe_configure_external_app(5), PRISM_OK,
               "m03_2 f04 win configure appearance_probe_root (mode 5)");

  /* Part A: Single-window HEADLESS + ONSCREEN appearance hot-switch & WM_SETTINGCHANGE sync. */
  prism_windows_host_config_t cfg = prism_windows_host_onscreen_config(PRISM_APP_KIND_CUSTOM);
  cfg.logical_width = 320.0;
  cfg.logical_height = 200.0;
  cfg.scale_factor = 1.0;
  cfg.vsync_coalescing = 0;
  cfg.caret_blink_interval_ms = 0;
  cfg.appearance = PRISM_WINDOWS_APPEARANCE_SYSTEM;

  prism_windows_host_t *host = prism_windows_host_create(&cfg);
  CHECK(host != nullptr, "m03_2 f04 win host created");
  if (host == nullptr) {
    (void)prism_bridge_probe_configure_external_app(0);
    return;
  }

  /* Force deterministic system Light (0) before Frame 0 via WM_SETTINGCHANGE if needed. */
  CHECK_EQ_I32(prism_windows_host_set_system_dark_override_for_test(host, 1, 0), PRISM_OK,
               "m03_2 f04 win override sys light");
  CHECK_EQ_I32(prism_windows_host_send_win32_setting_change(host, "ImmersiveColorSet"), PRISM_OK,
               "m03_2 f04 win sync initial light");
  CHECK_EQ_I32(prism_windows_host_render_frame(host), PRISM_OK, "m03_2 f04 win frame 0");
  CHECK(prism_windows_host_find_drawn_text_id_ascii(host, "F04_APP=SYS SYS=0 EFF=0 OK=0") > 0,
        "m03_2 f04 win initial Frame 0 synced to system Light");

  /* 1. OS switches to Dark via WM_SETTINGCHANGE("ImmersiveColorSet") -> SYS=1 EFF=1. */
  CHECK_EQ_I32(prism_windows_host_set_system_dark_override_for_test(host, 1, 1), PRISM_OK,
               "m03_2 f04 win override sys dark");
  CHECK_EQ_I32(prism_windows_host_send_win32_setting_change(host, "ImmersiveColorSet"), PRISM_OK,
               "m03_2 f04 win WM_SETTINGCHANGE Dark");
  CHECK(prism_windows_host_find_drawn_text_id_ascii(host, "F04_APP=SYS SYS=1 EFF=1 OK=0") > 0,
        "m03_2 f04 win WM_SETTINGCHANGE updated to Dark");
  prism_windows_host_stats_t st1 = prism_windows_host_get_stats(host);
  CHECK_EQ_I32(st1.system_appearance_is_dark, 1, "m03_2 f04 win sys dark == 1");
  int32_t sent_after_dark = st1.system_appearance_events_sent;
  int32_t sc_after_dark = st1.wm_settingchange_count;

  /* 2. Unrelated WM_SETTINGCHANGE("Environment") ignored; redundant ImmersiveColorSet deduplicated. */
  CHECK_EQ_I32(prism_windows_host_send_win32_setting_change(host, "Environment"), PRISM_OK,
               "m03_2 f04 win unrelated WM_SETTINGCHANGE");
  CHECK_EQ_I32(prism_windows_host_get_stats(host).wm_settingchange_count, sc_after_dark,
               "m03_2 f04 win unrelated WM_SETTINGCHANGE ignored");
  CHECK_EQ_I32(prism_windows_host_send_win32_setting_change(host, "ImmersiveColorSet"), PRISM_OK,
               "m03_2 f04 win redundant ImmersiveColorSet");
  CHECK_EQ_I32(prism_windows_host_get_stats(host).system_appearance_events_sent, sent_after_dark,
               "m03_2 f04 win redundant ImmersiveColorSet deduplicated");

  /* 3. MoonBit request_set_appearance(Light) via cmd 931 -> deferred lifecycle callback applies LIGHT
   *    WITHOUT polluting system_is_dark (SYS stays 1, EFF becomes 0). */
  prism_host_event_t ev_light = prism_event_menu_command(931, PRISM_MENU_COMMAND_SOURCE_PROGRAMMATIC);
  CHECK_EQ_I32(prism_windows_host_dispatch_event(host, &ev_light), PRISM_OK, "m03_2 f04 win cmd Light");
  prism_windows_host_stats_t st_light = prism_windows_host_get_stats(host);
  CHECK_EQ_I32(static_cast<int32_t>(st_light.active_appearance),
               static_cast<int32_t>(PRISM_WINDOWS_APPEARANCE_LIGHT),
               "m03_2 f04 win active_appearance == LIGHT");
  if (st_light.dwm_dark_mode_applied == 1) {
    CHECK_EQ_I32(st_light.dwm_dark_mode_value, 0, "m03_2 f04 win DWM dark mode == 0 on LIGHT");
  }
  CHECK_EQ_I32(st_light.system_appearance_is_dark, 1, "m03_2 f04 win Light override preserved sys dark");
  CHECK(prism_windows_host_find_drawn_text_id_ascii(host, "F04_APP=LIGHT SYS=1 EFF=0 OK=1") > 0,
        "m03_2 f04 win reactive text shows LIGHT override with SYS=1 EFF=0");

  /* 4. While overridden to Light, OS flips to Light (WM_SETTINGCHANGE) then Dark (no WM_SETTINGCHANGE yet),
   *    then MoonBit requests SYSTEM (cmd 930) -> deferred lifecycle switches back to SYSTEM and syncs OS Dark! */
  CHECK_EQ_I32(prism_windows_host_set_system_dark_override_for_test(host, 1, 0), PRISM_OK,
               "m03_2 f04 win background sys Light");
  CHECK_EQ_I32(prism_windows_host_send_win32_setting_change(host, "ImmersiveColorSet"), PRISM_OK,
               "m03_2 f04 win background WM_SETTINGCHANGE Light");
  CHECK(prism_windows_host_find_drawn_text_id_ascii(host, "F04_APP=LIGHT SYS=0 EFF=0 OK=1") > 0,
        "m03_2 f04 win background sys Light tracked while overridden");

  CHECK_EQ_I32(prism_windows_host_set_system_dark_override_for_test(host, 1, 1), PRISM_OK,
               "m03_2 f04 win background sys Dark");
  prism_host_event_t ev_sys = prism_event_menu_command(930, PRISM_MENU_COMMAND_SOURCE_PROGRAMMATIC);
  CHECK_EQ_I32(prism_windows_host_dispatch_event(host, &ev_sys), PRISM_OK, "m03_2 f04 win cmd System");
  prism_windows_host_stats_t st_sys = prism_windows_host_get_stats(host);
  CHECK_EQ_I32(static_cast<int32_t>(st_sys.active_appearance),
               static_cast<int32_t>(PRISM_WINDOWS_APPEARANCE_SYSTEM),
               "m03_2 f04 win active_appearance restored SYSTEM");
  if (st_sys.dwm_dark_mode_applied == 1) {
    CHECK_EQ_I32(st_sys.dwm_dark_mode_value, 1, "m03_2 f04 win DWM dark mode == 1 on SYSTEM Dark");
  }
  CHECK(prism_windows_host_find_drawn_text_id_ascii(host, "F04_APP=SYS SYS=1 EFF=1 OK=2") > 0,
        "m03_2 f04 win switching back to SYSTEM immediately synced OS Dark");

  /* Part B: Concurrent headless second window verifies HEADLESS initialization & multi-window isolation. */
  prism_windows_host_config_t hcfg = prism_windows_host_default_config(PRISM_APP_KIND_CUSTOM);
  hcfg.logical_width = 320.0;
  hcfg.logical_height = 200.0;
  hcfg.vsync_coalescing = 0;
  hcfg.appearance = PRISM_WINDOWS_APPEARANCE_SYSTEM;
  prism_windows_host_t *w2 = prism_windows_host_create(&hcfg);
  CHECK(w2 != nullptr, "m03_2 f04 win headless w2 created");
  if (w2 != nullptr) {
    CHECK_EQ_I32(prism_windows_host_set_system_dark_override_for_test(w2, 1, 0), PRISM_OK,
                 "m03_2 f04 win w2 sys light");
    CHECK_EQ_I32(prism_windows_host_send_win32_setting_change(w2, "ImmersiveColorSet"), PRISM_OK,
                 "m03_2 f04 win w2 sync light");
    CHECK_EQ_I32(prism_windows_host_render_frame(w2), PRISM_OK, "m03_2 f04 win w2 frame 0");
    prism_host_event_t ev_dark = prism_event_menu_command(932, PRISM_MENU_COMMAND_SOURCE_PROGRAMMATIC);
    CHECK_EQ_I32(prism_windows_host_dispatch_event(w2, &ev_dark), PRISM_OK, "m03_2 f04 win w2 cmd Dark");
    CHECK_EQ_I32(static_cast<int32_t>(prism_windows_host_get_stats(w2).active_appearance),
                 static_cast<int32_t>(PRISM_WINDOWS_APPEARANCE_DARK),
                 "m03_2 f04 win w2 switched to DARK");
    CHECK(prism_windows_host_find_drawn_text_id_ascii(w2, "F04_APP=DARK SYS=0 EFF=1 OK=1") > 0,
          "m03_2 f04 win w2 text DARK SYS=0 EFF=1");
    prism_session_diagnostics_t d2 = {};
    CHECK_EQ_I32(static_cast<int32_t>(prism_windows_host_destroy(w2, &d2, nullptr)), 0,
                 "m03_2 f04 win destroy w2 zero leaks");
    CHECK_EQ_I32(d2.is_window_strictly_clean, 1, "m03_2 f04 win w2 window strictly clean");
    CHECK_EQ_I32(d2.delta_clean, 0, "m03_2 f04 win shared delta still alive for host");
  }

  prism_session_diagnostics_t diag = {};
  CHECK_EQ_I32(static_cast<int32_t>(prism_windows_host_destroy(host, &diag, nullptr)), 0,
               "m03_2 f04 win destroy host zero leaks");
  CHECK_EQ_I32(diag.is_window_strictly_clean, 1, "m03_2 f04 win host window strictly clean");
  CHECK_EQ_I32(diag.is_strictly_clean, 1, "m03_2 f04 win host & runtime strictly clean");
  CHECK_EQ_I32(prism_bridge_probe_configure_external_app(0), PRISM_OK,
               "m03_2 f04 win reset external probe");
  CHECK_EQ_I32(prism_bridge_runtime_is_clean(), 1, "m03_2 f04 win shared runtime strictly clean");
  std::printf("  [ok] m03_2_f04_windows_appearance_hot_switch_wm_settingchange_and_dedup\n");
}

static void test_m01_windows_spawn_token_raise_window_and_readonly_editor_collab(void) {
  g_tests_run += 1;

  /* Part A: Pre-allocated WindowHandle + spawn_token & deferred OpenWindow/RaiseWindow (mode 11). */
  CHECK_EQ_I32(prism_bridge_probe_configure_external_app(11), PRISM_OK,
               "m01 win: configure mode 11");
  const uint64_t tok1 = 0xAABBCCDDEEFF0011ULL;
  const uint64_t tok2 = 0x1122334455667788ULL;

  prism_windows_host_config_t cfg1 = prism_windows_host_default_config(PRISM_APP_KIND_CUSTOM);
  cfg1.logical_width = 360.0;
  cfg1.logical_height = 200.0;
  cfg1.spawn_token = tok1;
  prism_windows_host_t *w1 = prism_windows_host_create(&cfg1);
  CHECK(w1 != nullptr, "m01 win: create w1");
  CHECK_EQ_I32(prism_windows_host_render_frame(w1), PRISM_OK, "m01 win: render w1");
  uint64_t h1 = prism_windows_host_get_window_handle(w1);
  CHECK(prism_window_handle_is_valid(h1), "m01 win: h1 valid");

  char exp1[128] = {};
  std::snprintf(exp1, sizeof(exp1), "MW_CTX H=%llu T=%llu",
                static_cast<unsigned long long>(h1), static_cast<unsigned long long>(tok1));
  CHECK(prism_windows_host_find_drawn_text_id_ascii(w1, exp1) > 0,
        "m01 win: w1 root(ctx) line 1 read exact pre-allocated h1 and tok1");

  prism_windows_host_config_t cfg2 = prism_windows_host_default_config(PRISM_APP_KIND_CUSTOM);
  cfg2.logical_width = 360.0;
  cfg2.logical_height = 200.0;
  cfg2.spawn_token = tok2;
  prism_windows_host_t *w2 = prism_windows_host_create(&cfg2);
  CHECK(w2 != nullptr, "m01 win: create w2");
  CHECK_EQ_I32(prism_windows_host_render_frame(w2), PRISM_OK, "m01 win: render w2");
  uint64_t h2 = prism_windows_host_get_window_handle(w2);
  CHECK(prism_window_handle_is_valid(h2) && h2 != h1, "m01 win: h2 valid and distinct");

  char exp2[128] = {};
  std::snprintf(exp2, sizeof(exp2), "MW_CTX H=%llu T=%llu",
                static_cast<unsigned long long>(h2), static_cast<unsigned long long>(tok2));
  CHECK(prism_windows_host_find_drawn_text_id_ascii(w2, exp2) > 0,
        "m01 win: w2 root(ctx) line 1 read exact pre-allocated h2 and tok2");

  /* Trigger deferred OpenWindow(spawn_token) and RaiseWindow(self) via menu commands 961 & 962. */
  prism_host_event_t ev_open = prism_event_menu_command(961, PRISM_MENU_COMMAND_SOURCE_PROGRAMMATIC);
  prism_host_event_t ev_raise = prism_event_menu_command(962, PRISM_MENU_COMMAND_SOURCE_PROGRAMMATIC);
  CHECK_EQ_I32(prism_windows_host_dispatch_event(w1, &ev_open), PRISM_OK, "m01 win: w1 cmd 961");
  CHECK_EQ_I32(prism_windows_host_dispatch_event(w2, &ev_raise), PRISM_OK, "m01 win: w2 cmd 962");
  prism_windows_host_stats_t st1 = prism_windows_host_get_stats(w1);
  prism_windows_host_stats_t st2 = prism_windows_host_get_stats(w2);
  CHECK_EQ_I32(st1.lifecycle_open_window_requests, 1, "m01 win: w1 recorded OpenWindow request");
  CHECK(st1.last_open_window_spawn_token == 0x1122334455667788ULL,
        "m01 win: w1 drained exact spawn_token");
  CHECK_EQ_I32(st2.lifecycle_raise_window_requests, 1, "m01 win: w2 recorded RaiseWindow request");
  CHECK(st2.last_raised_window_handle == h2, "m01 win: w2 drained exact target handle");
  CHECK_EQ_I32(st2.raise_window_calls, 1, "m01 win: w2 raise_window_calls == 1");
  CHECK_EQ_I32(st2.hwnd_is_visible, 0, "m01 win: headless RaiseWindow did not show hidden HWND");

  prism_session_diagnostics_t d1 = {};
  prism_session_diagnostics_t d2 = {};
  CHECK_EQ_I32(static_cast<int32_t>(prism_windows_host_destroy(w2, &d2, nullptr)), 0,
               "m01 win: destroy w2 zero leaks");
  CHECK_EQ_I32(d2.is_window_strictly_clean, 1, "m01 win: w2 strictly clean");
  CHECK_EQ_I32(static_cast<int32_t>(prism_windows_host_destroy(w1, &d1, nullptr)), 0,
               "m01 win: destroy w1 zero leaks");
  CHECK_EQ_I32(d1.is_strictly_clean, 1, "m01 win: w1 strictly clean");

  /* Part B: Read-only editor Ctrl+A/Ctrl+C HACCEL bypass vs mutating shortcuts fallthrough (mode 12, N-01). */
  CHECK_EQ_I32(prism_bridge_probe_configure_external_app(12), PRISM_OK,
               "m01 win ro: configure mode 12");
  prism_windows_host_config_t cfg_ro = prism_windows_host_default_config(PRISM_APP_KIND_CUSTOM);
  cfg_ro.logical_width = 480.0;
  cfg_ro.logical_height = 240.0;
  cfg_ro.caret_blink_interval_ms = 530;
  prism_windows_host_t *host = prism_windows_host_create(&cfg_ro);
  CHECK(host != nullptr, "m01 win ro: create host");
  CHECK_EQ_I32(prism_windows_host_render_frame(host), PRISM_OK, "m01 win ro: render frame 0");

  prism_interaction_state_t ist = {};
  CHECK_EQ_I32(prism_windows_host_query_interaction_state(host, &ist), PRISM_OK,
               "m01 win ro: query ist");
  CHECK_EQ_I32(ist.has_focused_editor, 0, "m01 win ro: has_focused_editor == 0");
  CHECK_EQ_I32(ist.has_focused_readonly_editor, 1, "m01 win ro: has_focused_readonly_editor == 1");
  CHECK_EQ_I32(prism_windows_host_get_stats(host).caret_blink_timer_active, 0,
               "m01 win ro: 530ms caret blink NOT active on read_only editor");

  /* Direct shortcut classification check: Ctrl+A/C bypass HACCEL, Ctrl+X/V/Z/Shift+Z/Y do NOT. */
  CHECK_EQ_I32(prism_windows_host_should_route_standard_edit_shortcut(host, 'A', PRISM_MODIFIER_CTRL),
               1, "m01 win ro: Ctrl+A bypasses Edit HACCEL on read_only");
  CHECK_EQ_I32(prism_windows_host_should_route_standard_edit_shortcut(host, 'C', PRISM_MODIFIER_CTRL),
               1, "m01 win ro: Ctrl+C bypasses Edit HACCEL on read_only");
  CHECK_EQ_I32(prism_windows_host_should_route_standard_edit_shortcut(host, 'X', PRISM_MODIFIER_CTRL),
               0, "m01 win ro: Ctrl+X does NOT bypass Edit HACCEL on read_only");
  CHECK_EQ_I32(prism_windows_host_should_route_standard_edit_shortcut(host, 'V', PRISM_MODIFIER_CTRL),
               0, "m01 win ro: Ctrl+V does NOT bypass Edit HACCEL on read_only");
  CHECK_EQ_I32(prism_windows_host_should_route_standard_edit_shortcut(host, 'Z', PRISM_MODIFIER_CTRL),
               0, "m01 win ro: Ctrl+Z does NOT bypass Edit HACCEL on read_only");
  CHECK_EQ_I32(prism_windows_host_should_route_standard_edit_shortcut(
                   host, 'Z', PRISM_MODIFIER_CTRL | PRISM_MODIFIER_SHIFT),
               0, "m01 win ro: Ctrl+Shift+Z does NOT bypass Edit HACCEL on read_only");
  CHECK_EQ_I32(prism_windows_host_should_route_standard_edit_shortcut(host, 'Y', PRISM_MODIFIER_CTRL),
               0, "m01 win ro: Ctrl+Y does NOT bypass Edit HACCEL on read_only");

  /* Real HACCEL translate_accelerator + editor key dispatch verification on read_only editor. */
  CHECK(prism_windows_host_get_haccel(host) != nullptr, "m01 win ro: Edit HACCEL present");
  CHECK_EQ_I32(prism_windows_host_translate_accelerator(host, 'A', PRISM_MODIFIER_CTRL), 0,
               "m01 win ro: translate_accelerator yields Ctrl+A to read_only editor");
  CHECK_EQ_I32(prism_windows_host_send_win32_key_down(host, 'A', PRISM_MODIFIER_CTRL, 0),
               PRISM_OK, "m01 win ro: editor Ctrl+A");
  CHECK_EQ_I32(prism_windows_host_translate_accelerator(host, 'C', PRISM_MODIFIER_CTRL), 0,
               "m01 win ro: translate_accelerator yields Ctrl+C to read_only editor");
  CHECK_EQ_I32(prism_windows_host_send_win32_key_down(host, 'C', PRISM_MODIFIER_CTRL, 0),
               PRISM_OK, "m01 win ro: editor Ctrl+C");

  uint16_t cb_buf[64] = {};
  int32_t cb_len = 0;
  CHECK_EQ_I32(prism_windows_host_clipboard_read_utf16(host, cb_buf, 64, &cb_len),
               PRISM_OK, "m01 win ro: read clipboard");
  CHECK(u16_equals_ascii(cb_buf, cb_len, "ReadOnly Copy Me"),
        "m01 win ro: Ctrl+A + Ctrl+C copied exact read_only text");

  /* Mutating shortcuts fire Edit HACCEL (not hijacked by read_only editor). */
  CHECK_EQ_I32(prism_windows_host_translate_accelerator(host, 'X', PRISM_MODIFIER_CTRL), 1,
               "m01 win ro: Ctrl+X triggers Edit HACCEL");
  CHECK_EQ_I32(prism_windows_host_translate_accelerator(host, 'V', PRISM_MODIFIER_CTRL), 1,
               "m01 win ro: Ctrl+V triggers Edit HACCEL");
  CHECK_EQ_I32(prism_windows_host_translate_accelerator(host, 'Z', PRISM_MODIFIER_CTRL), 1,
               "m01 win ro: Ctrl+Z triggers Edit HACCEL");
  CHECK_EQ_I32(prism_windows_host_translate_accelerator(
                   host, 'Z', PRISM_MODIFIER_CTRL | PRISM_MODIFIER_SHIFT),
               1, "m01 win ro: Ctrl+Shift+Z triggers Edit HACCEL");
  CHECK_EQ_I32(prism_windows_host_translate_accelerator(host, 'Y', PRISM_MODIFIER_CTRL), 1,
               "m01 win ro: Ctrl+Y triggers Edit HACCEL");
  CHECK(prism_windows_host_find_drawn_text_id_ascii(
            host, "RO_COLLAB ma=0 mc=0 mx=1 mv=1 mz=1 msz=1 my=1 sy=0 sx=0 sv=0 sz=0 ed=Editable") > 0,
        "m01 win ro: Edit HACCEL handled X/V/Z/Shift+Z/Y while editor handled A/C");

  prism_session_diagnostics_t d_ro = {};
  CHECK_EQ_I32(static_cast<int32_t>(prism_windows_host_destroy(host, &d_ro, nullptr)), 0,
               "m01 win ro: destroy host zero leaks");
  CHECK_EQ_I32(d_ro.is_strictly_clean, 1, "m01 win ro: host strictly clean");
  CHECK_EQ_I32(prism_bridge_probe_configure_external_app(0), PRISM_OK,
               "m01 win: reset mode 0");
  CHECK_EQ_I32(prism_bridge_runtime_is_clean(), 1, "m01 win: runtime strictly clean");
  std::printf("  [ok] m01_windows_spawn_token_raise_window_and_readonly_editor_collab\n");
}

/* ---- PRISM-P1-01 (M-01.1): Windows Run-Once first-frame lifecycle two-phase drain + title/close ---- */

static void test_m01_1_windows_run_once_first_frame_lifecycle_and_title_close(void) {
  g_tests_run += 1;

  /* Part A (mode 14): all 6 Windows-supported Run-Once requests with force_close=true. */
  CHECK_EQ_I32(prism_bridge_probe_configure_external_app(14), PRISM_OK,
               "m01_1 win A: configure mode 14");
  prism_windows_host_config_t cfg = prism_windows_host_default_config(PRISM_APP_KIND_CUSTOM);
  cfg.logical_width = 480.0;
  cfg.logical_height = 320.0;
  cfg.scale_factor = 1.0;
  cfg.title_utf8 = "WinInitialBeforeDrain";

  prism_windows_host_t *host = prism_windows_host_create(&cfg);
  CHECK(host != nullptr, "m01_1 win A: create host");
  uint64_t wh = prism_windows_host_get_window_handle(host);
  CHECK(prism_window_handle_is_valid(wh), "m01_1 win A: valid handle");

  /* Phase 2 must NOT execute prematurely during create. */
  prism_windows_host_stats_t st0 = prism_windows_host_get_stats(host);
  CHECK_EQ_I32(st0.lifecycle_drained_count, 0, "m01_1 win A: 0 drained before frame 0");
  CHECK_EQ_I32(st0.window_close_requested, 0, "m01_1 win A: close not requested before frame 0");
  CHECK_EQ_I32(st0.raise_window_calls, 0, "m01_1 win A: 0 raise calls before frame 0");
  char title_buf[128] = {};
  CHECK_EQ_I32(prism_windows_host_get_title(host, title_buf, sizeof(title_buf)), PRISM_OK,
               "m01_1 win A: get initial title");
  CHECK(std::strcmp(title_buf, "WinInitialBeforeDrain") == 0,
        "m01_1 win A: title unchanged before frame 0");

  /* Frame 0 commits and drains all 6 Windows lifecycle requests in Phase 2. */
  CHECK_EQ_I32(prism_windows_host_render_frame(host), PRISM_OK, "m01_1 win A: render frame 0");
  prism_windows_host_stats_t st1 = prism_windows_host_get_stats(host);
  CHECK_EQ_I32(st1.lifecycle_drained_count, 6, "m01_1 win A: all 6 lifecycle requests drained on frame 0");
  CHECK_EQ_I32(st1.lifecycle_set_title_requests, 1, "m01_1 win A: set_title_requests == 1");
  CHECK_EQ_I32(st1.lifecycle_set_title_applied, 1, "m01_1 win A: set_title_applied == 1");
  CHECK_EQ_I32(prism_windows_host_get_title(host, title_buf, sizeof(title_buf)), PRISM_OK,
               "m01_1 win A: get updated title");
  CHECK(std::strcmp(title_buf, "RunOnce Title \xE6\xA0\x87\xE9\xA2\x98 \xE2\x9C\xA8") == 0,
        "m01_1 win A: SetWindowTextW applied exact UTF-8 title");
  CHECK_EQ_I32(st1.lifecycle_appearance_requests, 1, "m01_1 win A: appearance_requests == 1");
  CHECK_EQ_I32(st1.active_appearance, PRISM_WINDOWS_APPEARANCE_DARK,
               "m01_1 win A: appearance applied Dark");
  CHECK_EQ_I32(st1.lifecycle_open_window_requests, 1, "m01_1 win A: open_window_requests == 1");
  CHECK(st1.last_open_window_spawn_token == 0xDEAD1234BEEF5678ULL,
        "m01_1 win A: exact spawn_token drained");
  CHECK_EQ_I32(st1.lifecycle_raise_window_requests, 1, "m01_1 win A: raise_window_requests == 1");
  CHECK(st1.last_raised_window_handle == wh, "m01_1 win A: raised self handle");
  CHECK_EQ_I32(st1.raise_window_calls, 1, "m01_1 win A: raise_window_calls == 1");
  CHECK_EQ_I32(st1.lifecycle_focus_native_slot_requests, 1, "m01_1 win A: focus_slot_requests == 1");
  CHECK_EQ_I32(st1.last_focused_native_slot_id, 1, "m01_1 win A: last_focused_native_slot_id == 1");
  CHECK_EQ_I32(st1.lifecycle_close_window_requests, 1, "m01_1 win A: close_window_requests == 1");
  CHECK_EQ_I32(st1.lifecycle_close_window_applied, 1, "m01_1 win A: close_window_applied == 1");
  CHECK_EQ_I32(st1.last_close_window_force, 1, "m01_1 win A: close_window force == 1");
  CHECK_EQ_I32(st1.window_close_requested, 1, "m01_1 win A: force close set window_close_requested == 1");

  /* Frame 1 must not replay any drained requests. */
  CHECK_EQ_I32(prism_windows_host_render_frame(host), PRISM_OK, "m01_1 win A: render frame 1");
  prism_windows_host_stats_t st2 = prism_windows_host_get_stats(host);
  CHECK_EQ_I32(st2.lifecycle_drained_count, 6, "m01_1 win A: zero duplicate drain on frame 1");
  CHECK_EQ_I32(st2.lifecycle_set_title_applied, 1, "m01_1 win A: set_title_applied still 1");
  CHECK_EQ_I32(st2.lifecycle_close_window_applied, 1, "m01_1 win A: close_window_applied still 1");

  /* Drain any posted WM_CLOSE before destroying so thread queue stays clean. */
  MSG msg = {};
  while (PeekMessageW(&msg, nullptr, WM_CLOSE, WM_CLOSE, PM_REMOVE)) {
    TranslateMessage(&msg);
    DispatchMessageW(&msg);
  }

  prism_session_diagnostics_t diag_a = {};
  CHECK_EQ_I32(static_cast<int32_t>(prism_windows_host_destroy(host, &diag_a, nullptr)), 0,
               "m01_1 win A: destroy 0 leaks");
  CHECK_EQ_I32(diag_a.is_strictly_clean, 1, "m01_1 win A: strictly clean");

  /* Part B (mode 15): polite close (force=false) defers via PostMessageW(hwnd, WM_CLOSE, 0, 0). */
  CHECK_EQ_I32(prism_bridge_probe_configure_external_app(15), PRISM_OK,
               "m01_1 win B: configure mode 15");
  prism_windows_host_t *host_b = prism_windows_host_create(&cfg);
  CHECK(host_b != nullptr, "m01_1 win B: create host_b");
  CHECK_EQ_I32(prism_windows_host_render_frame(host_b), PRISM_OK, "m01_1 win B: render frame 0");
  prism_windows_host_stats_t stb1 = prism_windows_host_get_stats(host_b);
  CHECK_EQ_I32(stb1.lifecycle_drained_count, 6, "m01_1 win B: all 6 drained");
  CHECK_EQ_I32(stb1.lifecycle_close_window_requests, 1, "m01_1 win B: close_window_requests == 1");
  CHECK_EQ_I32(stb1.lifecycle_close_window_applied, 1, "m01_1 win B: close_window_applied == 1");
  CHECK_EQ_I32(stb1.last_close_window_force, 0, "m01_1 win B: force == 0");
  CHECK_EQ_I32(stb1.window_close_requested, 0,
               "m01_1 win B: polite close waits for posted WM_CLOSE delivery");

  int32_t saw_wm_close = 0;
  while (PeekMessageW(&msg, nullptr, WM_CLOSE, WM_CLOSE, PM_REMOVE)) {
    saw_wm_close += 1;
    TranslateMessage(&msg);
    DispatchMessageW(&msg);
  }
  CHECK_EQ_I32(saw_wm_close, 1, "m01_1 win B: exactly 1 WM_CLOSE posted to HWND");
  CHECK_EQ_I32(prism_windows_host_get_stats(host_b).window_close_requested, 1,
               "m01_1 win B: WM_CLOSE delivery set window_close_requested == 1");

  prism_session_diagnostics_t diag_b = {};
  CHECK_EQ_I32(static_cast<int32_t>(prism_windows_host_destroy(host_b, &diag_b, nullptr)), 0,
               "m01_1 win B: destroy 0 leaks");
  CHECK_EQ_I32(diag_b.is_strictly_clean, 1, "m01_1 win B: strictly clean");
  CHECK_EQ_I32(prism_bridge_probe_configure_external_app(0), PRISM_OK,
               "m01_1 win: reset mode 0");
  CHECK_EQ_I32(prism_bridge_runtime_is_clean(), 1, "m01_1 win: runtime strictly clean");
  std::printf("  [ok] m01_1_windows_run_once_first_frame_lifecycle_and_title_close (6/6 drained once, force+polite WM_CLOSE=OK, leaks=0)\n");
}

/* ---- PRISM-P1-02 (M-01.1): Windows read_only & non-editor HIMC dynamic disassociation ---- */

struct m01_1_himc_mock_ctx {
  test_imm_harness base;
  int32_t disassoc_calls;
  int32_t restore_calls;
  int32_t notify_calls;
  int32_t event_seq;
  int32_t last_notify_seq;
  int32_t last_disassoc_seq;
  DWORD last_flags;
  DWORD last_notify_action;
  DWORD last_notify_index;
  DWORD last_notify_value;
  HIMC last_himc;
  HWND last_hwnd;
};

static HIMC m01_1_mock_get_ctx(void *user_data, HWND hwnd) {
  m01_1_himc_mock_ctx *c = static_cast<m01_1_himc_mock_ctx *>(user_data);
  return test_imm_get_context(&c->base, hwnd);
}

static BOOL m01_1_mock_rel_ctx(void *user_data, HWND hwnd, HIMC himc) {
  m01_1_himc_mock_ctx *c = static_cast<m01_1_himc_mock_ctx *>(user_data);
  return test_imm_release_context(&c->base, hwnd, himc);
}

static LONG m01_1_mock_get_comp(
    void *user_data,
    HIMC himc,
    DWORD index,
    LPVOID buf,
    DWORD buf_len) {
  m01_1_himc_mock_ctx *c = static_cast<m01_1_himc_mock_ctx *>(user_data);
  return test_imm_get_composition_string(&c->base, himc, index, buf, buf_len);
}

static BOOL m01_1_mock_set_cand(
    void *user_data,
    HIMC himc,
    LPCANDIDATEFORM candidate) {
  m01_1_himc_mock_ctx *c = static_cast<m01_1_himc_mock_ctx *>(user_data);
  return test_imm_set_candidate_window(&c->base, himc, candidate);
}

static BOOL m01_1_mock_associate_context_ex(
    void *user_data,
    HWND hwnd,
    HIMC himc,
    DWORD flags) {
  m01_1_himc_mock_ctx *c = static_cast<m01_1_himc_mock_ctx *>(user_data);
  if (c == nullptr) {
    return FALSE;
  }
  c->last_hwnd = hwnd;
  c->last_himc = himc;
  c->last_flags = flags;
  if (himc == nullptr && flags == 0) {
    c->event_seq += 1;
    c->last_disassoc_seq = c->event_seq;
    c->disassoc_calls += 1;
  } else if (himc == nullptr && (flags & IACE_DEFAULT) != 0) {
    c->restore_calls += 1;
  }
  return TRUE;
}

static BOOL m01_1_mock_notify_ime(
    void *user_data,
    HIMC himc,
    DWORD action,
    DWORD index,
    DWORD value) {
  (void)himc;
  m01_1_himc_mock_ctx *c = static_cast<m01_1_himc_mock_ctx *>(user_data);
  if (c == nullptr) {
    return FALSE;
  }
  c->event_seq += 1;
  c->last_notify_seq = c->event_seq;
  c->notify_calls += 1;
  c->last_notify_action = action;
  c->last_notify_index = index;
  c->last_notify_value = value;
  return TRUE;
}

static void test_m01_1_windows_readonly_and_non_editor_himc_disassociate(void) {
  g_tests_run += 1;

  CHECK_EQ_I32(prism_bridge_probe_configure_external_app(12), PRISM_OK,
               "m01_1 himc: configure mode 12");
  prism_windows_host_config_t cfg = prism_windows_host_default_config(PRISM_APP_KIND_CUSTOM);
  cfg.logical_width = 480.0;
  cfg.logical_height = 240.0;
  cfg.scale_factor = 1.0;

  prism_windows_host_t *host = prism_windows_host_create(&cfg);
  CHECK(host != nullptr, "m01_1 himc: create host");

  /* Mode 12 starts with read_only editor focused (has_focused_editor == 0) -> HIMC disassociated at create. */
  prism_windows_host_stats_t st0 = prism_windows_host_get_stats(host);
  CHECK_EQ_I32(st0.has_focused_editor, 0, "m01_1 himc: initial has_focused_editor == 0");
  CHECK_EQ_I32(st0.has_focused_readonly_editor, 1, "m01_1 himc: initial has_focused_readonly_editor == 1");
  CHECK_EQ_I32(st0.himc_disassociate_count, 1, "m01_1 himc: create disassociated HIMC once");
  CHECK_EQ_I32(st0.himc_restore_count, 0, "m01_1 himc: 0 restores initially");

  /* Install mock imm_ops with associate_context_ex recorder. */
  m01_1_himc_mock_ctx mock;
  std::memset(&mock, 0, sizeof(mock));
  static const uint16_t kCompStr[2] = {0x4E2D, 0x6587};
  mock.base.comp_str = kCompStr;
  mock.base.comp_len = 2;
  mock.base.cursor_pos = 2;
  prism_win_imm_ops_t ops;
  std::memset(&ops, 0, sizeof(ops));
  ops.user_data = &mock;
  ops.get_context = m01_1_mock_get_ctx;
  ops.release_context = m01_1_mock_rel_ctx;
  ops.get_composition_string = m01_1_mock_get_comp;
  ops.set_candidate_window = m01_1_mock_set_cand;
  ops.associate_context_ex = m01_1_mock_associate_context_ex;
  ops.notify_ime = m01_1_mock_notify_ime;
  CHECK_EQ_I32(prism_windows_host_set_imm_ops(host, &ops), PRISM_OK, "m01_1 himc: set mock imm_ops");

  /* Frame 0 on read_only stays idempotently disassociated. */
  CHECK_EQ_I32(prism_windows_host_render_frame(host), PRISM_OK, "m01_1 himc: frame 0");
  CHECK_EQ_I32(mock.disassoc_calls, 0, "m01_1 himc: frame 0 idempotent (no duplicate disassoc)");

  /* WM_IME_STARTCOMPOSITION & physical letter key on read_only must NOT start IME. */
  CHECK_EQ_I32(prism_windows_host_send_win32_ime_start(host), PRISM_OK, "m01_1 himc: ime_start on read_only");
  CHECK_EQ_I32(prism_windows_host_send_win32_key_down(host, 'A', 0, 0), PRISM_OK, "m01_1 himc: key A on read_only");
  CHECK_EQ_I32(prism_windows_host_send_win32_char(host, static_cast<uint16_t>('a'), 0), PRISM_OK,
               "m01_1 himc: char a on read_only");
  prism_windows_host_stats_t st_ro = prism_windows_host_get_stats(host);
  CHECK_EQ_I32(st_ro.ime_start_blocked_count, 1, "m01_1 himc: WM_IME_STARTCOMPOSITION blocked on read_only");
  CHECK_EQ_I32(st_ro.wm_ime_events_handled, 0, "m01_1 himc: 0 IME events handled on read_only");
  prism_interaction_state_t ist = {};
  CHECK_EQ_I32(prism_windows_host_query_interaction_state(host, &ist), PRISM_OK, "m01_1 himc: query ist ro");
  CHECK_EQ_I32(ist.has_marked_text, 0, "m01_1 himc: no marked text on read_only");

  /* Focus editable editor (cmd 971) -> restores HIMC with IACE_DEFAULT and allows IME composition. */
  prism_host_event_t ev_focus_ed = prism_event_menu_command(971, PRISM_MENU_COMMAND_SOURCE_PROGRAMMATIC);
  CHECK_EQ_I32(prism_windows_host_dispatch_event(host, &ev_focus_ed), PRISM_OK, "m01_1 himc: focus editable");
  CHECK_EQ_I32(mock.restore_calls, 1, "m01_1 himc: restore_calls == 1 on editable focus");
  CHECK(mock.last_himc == nullptr && mock.last_flags == IACE_DEFAULT,
        "m01_1 himc: restore passed (hwnd, nullptr, IACE_DEFAULT)");
  CHECK_EQ_I32(prism_windows_host_get_stats(host).himc_restore_count, 1, "m01_1 himc: stats restore == 1");
  CHECK_EQ_I32(prism_windows_host_send_win32_ime_start(host), PRISM_OK, "m01_1 himc: ime_start on editable");
  CHECK_EQ_I32(prism_windows_host_send_win32_ime_composition(host, GCS_COMPSTR | GCS_CURSORPOS), PRISM_OK,
               "m01_1 himc: ime_comp on editable");
  CHECK_EQ_I32(prism_windows_host_query_interaction_state(host, &ist), PRISM_OK, "m01_1 himc: query ist ed");
  CHECK_EQ_I32(ist.has_marked_text, 1, "m01_1 himc: editable editor accepted IME composition");
  prism_windows_host_stats_t st_ed = prism_windows_host_get_stats(host);
  CHECK_EQ_I32(st_ed.ime_start_blocked_count, 1, "m01_1 himc: blocked count unchanged on editable");
  CHECK(st_ed.wm_ime_events_handled >= 2, "m01_1 himc: editable handled IME events");

  /* Switch directly from composing editable editor -> read_only (cmd 970): cancels OS IME before disassociating HIMC. */
  prism_host_event_t ev_focus_ro = prism_event_menu_command(970, PRISM_MENU_COMMAND_SOURCE_PROGRAMMATIC);
  CHECK_EQ_I32(prism_windows_host_dispatch_event(host, &ev_focus_ro), PRISM_OK, "m01_1 himc: focus read_only");
  CHECK_EQ_I32(mock.notify_calls, 1, "m01_1 himc: composing editable -> read_only called notify_ime once");
  CHECK(mock.last_notify_action == NI_COMPOSITIONSTR &&
            mock.last_notify_index == CPS_CANCEL &&
            mock.last_notify_value == 0,
        "m01_1 himc: notify_ime passed (NI_COMPOSITIONSTR, CPS_CANCEL, 0)");
  CHECK(mock.last_notify_seq > 0 && mock.last_disassoc_seq > mock.last_notify_seq,
        "m01_1 himc: notify_ime executed strictly before HIMC disassociation");
  CHECK_EQ_I32(mock.disassoc_calls, 1, "m01_1 himc: disassoc_calls == 1 on switch to read_only");
  CHECK(mock.last_himc == nullptr && mock.last_flags == 0,
        "m01_1 himc: disassoc passed (hwnd, nullptr, 0)");
  CHECK_EQ_I32(prism_windows_host_get_stats(host).himc_disassociate_count, 2,
               "m01_1 himc: stats disassoc == 2");
  CHECK_EQ_I32(prism_windows_host_send_win32_ime_start(host), PRISM_OK,
               "m01_1 himc: ime_start blocked after return to read_only");
  CHECK_EQ_I32(prism_windows_host_get_stats(host).ime_start_blocked_count, 2,
               "m01_1 himc: blocked count == 2");

  /* Switch read_only -> non-editing blur (cmd 972) & WM_SETFOCUS: idempotent disassociation, IME still blocked. */
  prism_host_event_t ev_blur = prism_event_menu_command(972, PRISM_MENU_COMMAND_SOURCE_PROGRAMMATIC);
  CHECK_EQ_I32(prism_windows_host_dispatch_event(host, &ev_blur), PRISM_OK, "m01_1 himc: blur all");
  CHECK_EQ_I32(prism_windows_host_send_win32_focus_change(host, 1), PRISM_OK, "m01_1 himc: WM_SETFOCUS while blurred");
  CHECK_EQ_I32(mock.disassoc_calls, 1, "m01_1 himc: blur+WM_SETFOCUS idempotent (no duplicate disassoc)");
  CHECK_EQ_I32(prism_windows_host_send_win32_ime_start(host), PRISM_OK, "m01_1 himc: ime_start blocked on blur");
  CHECK_EQ_I32(prism_windows_host_get_stats(host).ime_start_blocked_count, 3,
               "m01_1 himc: blocked count == 3 on non-editing focus");

  /* Blur -> editable (restore) -> blur (disassoc) -> destroy restores IACE_DEFAULT before DestroyWindow. */
  CHECK_EQ_I32(prism_windows_host_dispatch_event(host, &ev_focus_ed), PRISM_OK, "m01_1 himc: blur -> editable");
  CHECK_EQ_I32(mock.restore_calls, 2, "m01_1 himc: restore_calls == 2");
  CHECK_EQ_I32(prism_windows_host_dispatch_event(host, &ev_blur), PRISM_OK, "m01_1 himc: editable -> blur");
  CHECK_EQ_I32(mock.disassoc_calls, 2, "m01_1 himc: disassoc_calls == 2");

  prism_session_diagnostics_t diag = {};
  prism_windows_host_stats_t final_stats = {};
  CHECK_EQ_I32(static_cast<int32_t>(prism_windows_host_destroy(host, &diag, &final_stats)), 0,
               "m01_1 himc: destroy 0 leaks");
  CHECK_EQ_I32(diag.is_strictly_clean, 1, "m01_1 himc: strictly clean");
  CHECK_EQ_I32(mock.restore_calls, 3, "m01_1 himc: destroy restored IACE_DEFAULT before DestroyWindow");
  CHECK(mock.last_himc == nullptr && mock.last_flags == IACE_DEFAULT,
        "m01_1 himc: final restore flags == IACE_DEFAULT");
  CHECK_EQ_I32(final_stats.himc_restore_count, 3, "m01_1 himc: final stats restore_count == 3");
  CHECK_EQ_I32(final_stats.himc_disassociate_count, 3, "m01_1 himc: final stats disassociate_count == 3");

  CHECK_EQ_I32(prism_bridge_probe_configure_external_app(0), PRISM_OK, "m01_1 himc: reset mode 0");
  CHECK_EQ_I32(prism_bridge_runtime_is_clean(), 1, "m01_1 himc: runtime strictly clean");
  std::printf("  [ok] m01_1_windows_readonly_and_non_editor_himc_disassociate (disassoc=%d restore=%d blocked=%d destroy_restore=OK)\n",
              final_stats.himc_disassociate_count,
              final_stats.himc_restore_count,
              final_stats.ime_start_blocked_count);
}

/* ---- M-02.1 (REQ-05, D-05): Dual keyless editable TextEditor direct-click OS IME cancel ---- */

struct m02_1_ime_switch_mock_ctx {
  test_imm_harness base;
  int32_t notify_calls;
  int32_t disassoc_calls;
  int32_t restore_calls;
  int32_t event_seq;
  int32_t last_notify_seq;
  int32_t last_disassoc_seq;
  DWORD last_action;
  DWORD last_index;
  DWORD last_value;
  HIMC last_notify_himc;
};

static HIMC m02_1_mock_get_ctx(void *user_data, HWND hwnd) {
  m02_1_ime_switch_mock_ctx *c = static_cast<m02_1_ime_switch_mock_ctx *>(user_data);
  return test_imm_get_context(&c->base, hwnd);
}

static BOOL m02_1_mock_rel_ctx(void *user_data, HWND hwnd, HIMC himc) {
  m02_1_ime_switch_mock_ctx *c = static_cast<m02_1_ime_switch_mock_ctx *>(user_data);
  return test_imm_release_context(&c->base, hwnd, himc);
}

static LONG m02_1_mock_get_comp(
    void *user_data,
    HIMC himc,
    DWORD index,
    LPVOID buf,
    DWORD buf_len) {
  m02_1_ime_switch_mock_ctx *c = static_cast<m02_1_ime_switch_mock_ctx *>(user_data);
  return test_imm_get_composition_string(&c->base, himc, index, buf, buf_len);
}

static BOOL m02_1_mock_set_cand(
    void *user_data,
    HIMC himc,
    LPCANDIDATEFORM candidate) {
  m02_1_ime_switch_mock_ctx *c = static_cast<m02_1_ime_switch_mock_ctx *>(user_data);
  return test_imm_set_candidate_window(&c->base, himc, candidate);
}

static BOOL m02_1_mock_notify_ime(
    void *user_data,
    HIMC himc,
    DWORD action,
    DWORD index,
    DWORD value) {
  m02_1_ime_switch_mock_ctx *c = static_cast<m02_1_ime_switch_mock_ctx *>(user_data);
  if (c == nullptr) {
    return FALSE;
  }
  c->event_seq += 1;
  c->last_notify_seq = c->event_seq;
  c->notify_calls += 1;
  c->last_notify_himc = himc;
  c->last_action = action;
  c->last_index = index;
  c->last_value = value;
  return TRUE;
}

static BOOL m02_1_mock_associate_context_ex(
    void *user_data,
    HWND hwnd,
    HIMC himc,
    DWORD flags) {
  (void)hwnd;
  m02_1_ime_switch_mock_ctx *c = static_cast<m02_1_ime_switch_mock_ctx *>(user_data);
  if (c == nullptr) {
    return FALSE;
  }
  if (himc == nullptr && flags == 0) {
    c->event_seq += 1;
    c->last_disassoc_seq = c->event_seq;
    c->disassoc_calls += 1;
  } else if (himc == nullptr && (flags & IACE_DEFAULT) != 0) {
    c->restore_calls += 1;
  }
  return TRUE;
}

static int win_utf16_starts_with_ascii(
    const uint16_t *buf,
    int32_t len,
    const char *prefix) {
  size_t plen = std::strlen(prefix);
  if (len < static_cast<int32_t>(plen)) {
    return 0;
  }
  for (size_t i = 0; i < plen; i++) {
    if (buf[i] != static_cast<uint16_t>(static_cast<unsigned char>(prefix[i]))) {
      return 0;
    }
  }
  return 1;
}

static void test_m02_1_req05_windows_dual_keyless_editors_direct_click_ime_cancel(void) {
  g_tests_run += 1;

  for (int mode = 0; mode < 2; mode++) {
    int vsync_mode = (mode == 1) ? 1 : 0;
    CHECK_EQ_I32(prism_bridge_probe_configure_external_app(16), PRISM_OK,
                 "m02_1_req05 win: configure mode 16");
    prism_windows_host_config_t cfg = prism_windows_host_default_config(PRISM_APP_KIND_CUSTOM);
    cfg.vsync_coalescing = vsync_mode;
    cfg.logical_width = 400.0;
    cfg.logical_height = 200.0;
    cfg.scale_factor = 1.0;

    prism_windows_host_t *host = prism_windows_host_create(&cfg);
    CHECK(host != nullptr, "m02_1_req05 win: create host");

    /* Verify backward compatibility: ops with notify_ime == nullptr still accepted. */
    m02_1_ime_switch_mock_ctx mock;
    std::memset(&mock, 0, sizeof(mock));
    static const uint16_t kCompStr[2] = {'n', 'i'};
    mock.base.comp_str = kCompStr;
    mock.base.comp_len = 2;
    mock.base.cursor_pos = 2;

    prism_win_imm_ops_t ops_compat;
    std::memset(&ops_compat, 0, sizeof(ops_compat));
    ops_compat.user_data = &mock;
    ops_compat.get_context = m02_1_mock_get_ctx;
    ops_compat.release_context = m02_1_mock_rel_ctx;
    ops_compat.get_composition_string = m02_1_mock_get_comp;
    ops_compat.set_candidate_window = m02_1_mock_set_cand;
    CHECK_EQ_I32(prism_windows_host_set_imm_ops(host, &ops_compat), PRISM_OK,
                 "m02_1_req05 win: set_imm_ops accepts NULL optional notify_ime");

    prism_win_imm_ops_t ops = ops_compat;
    ops.notify_ime = m02_1_mock_notify_ime;
    ops.associate_context_ex = m02_1_mock_associate_context_ex;
    CHECK_EQ_I32(prism_windows_host_set_imm_ops(host, &ops), PRISM_OK,
                 "m02_1_req05 win: set mock imm_ops with notify_ime");
    CHECK_EQ_I32(prism_windows_host_render_frame(host), PRISM_OK, "m02_1_req05 win: frame 0");

    /* 1. Click keyless Editor A at (40, 28) -> focused with synthetic key "__prism_editor_..." */
    prism_host_event_t down_a = prism_event_pointer_down(0, 40.0, 28.0, PRISM_MOUSE_BUTTON_LEFT, 1, 0);
    prism_host_event_t up_a = prism_event_pointer_up(0, 40.0, 28.0, PRISM_MOUSE_BUTTON_LEFT, 1, 0);
    CHECK_EQ_I32(prism_windows_host_dispatch_event(host, &down_a), PRISM_OK, "m02_1_req05 win: down A");
    CHECK_EQ_I32(prism_windows_host_dispatch_event(host, &up_a), PRISM_OK, "m02_1_req05 win: up A");

    prism_interaction_state_t ist_a = {};
    CHECK_EQ_I32(prism_windows_host_query_interaction_state(host, &ist_a), PRISM_OK,
                 "m02_1_req05 win: query ist A");
    CHECK_EQ_I32(ist_a.has_focused_editor, 1, "m02_1_req05 win: A focused");
    CHECK(win_utf16_starts_with_ascii(ist_a.focused_key_utf16, ist_a.focused_key_utf16_len, "__prism_editor_"),
          "m02_1_req05 win: A has synthetic editor key");

    /* 2. Start Win32 IMM32 composition in Editor A. */
    CHECK_EQ_I32(prism_windows_host_send_win32_ime_start(host), PRISM_OK,
                 "m02_1_req05 win: WM_IME_STARTCOMPOSITION in A");
    CHECK_EQ_I32(prism_windows_host_send_win32_ime_composition(host, GCS_COMPSTR | GCS_CURSORPOS), PRISM_OK,
                 "m02_1_req05 win: WM_IME_COMPOSITION in A");
    CHECK_EQ_I32(prism_windows_host_query_interaction_state(host, &ist_a), PRISM_OK,
                 "m02_1_req05 win: query ist A composing");
    CHECK_EQ_I32(ist_a.has_marked_text, 1, "m02_1_req05 win: A has_marked_text == 1");
    CHECK_EQ_I32(mock.notify_calls, 0, "m02_1_req05 win: 0 notify_ime calls before switch");

    /* 3. Directly click keyless Editor B at (40, 80) while A is composing -> must cancel OS IME via NI_COMPOSITIONSTR/CPS_CANCEL. */
    prism_host_event_t down_b = prism_event_pointer_down(0, 40.0, 80.0, PRISM_MOUSE_BUTTON_LEFT, 1, 0);
    prism_host_event_t up_b = prism_event_pointer_up(0, 40.0, 80.0, PRISM_MOUSE_BUTTON_LEFT, 1, 0);
    if (vsync_mode) {
      CHECK_EQ_I32(prism_windows_host_dispatch_event_only(host, &down_b), PRISM_OK, "m02_1_req05 win: down B vsync");
      CHECK_EQ_I32(prism_windows_host_dispatch_event_only(host, &up_b), PRISM_OK, "m02_1_req05 win: up B vsync");
    } else {
      CHECK_EQ_I32(prism_windows_host_dispatch_event(host, &down_b), PRISM_OK, "m02_1_req05 win: down B");
      CHECK_EQ_I32(prism_windows_host_dispatch_event(host, &up_b), PRISM_OK, "m02_1_req05 win: up B");
    }

    prism_interaction_state_t ist_b = {};
    CHECK_EQ_I32(prism_windows_host_query_interaction_state(host, &ist_b), PRISM_OK,
                 "m02_1_req05 win: query ist B");
    CHECK_EQ_I32(ist_b.has_focused_editor, 1, "m02_1_req05 win: B focused");
    CHECK(win_utf16_starts_with_ascii(ist_b.focused_key_utf16, ist_b.focused_key_utf16_len, "__prism_editor_"),
          "m02_1_req05 win: B has synthetic editor key");
    CHECK(ist_a.focused_key_utf16_len != ist_b.focused_key_utf16_len ||
              std::memcmp(ist_a.focused_key_utf16, ist_b.focused_key_utf16,
                          static_cast<size_t>(ist_b.focused_key_utf16_len) * sizeof(uint16_t)) != 0,
          "m02_1_req05 win: A and B have distinct synthetic editor keys");
    CHECK_EQ_I32(ist_b.has_marked_text, 0, "m02_1_req05 win: B has_marked_text == 0");
    CHECK_EQ_I32(mock.notify_calls, 1,
                 "m02_1_req05 win: direct click A(composing)->B invoked notify_ime once");
    CHECK(mock.last_notify_himc != nullptr &&
              mock.last_action == NI_COMPOSITIONSTR &&
              mock.last_index == CPS_CANCEL &&
              mock.last_value == 0,
          "m02_1_req05 win: notify_ime passed (himc, NI_COMPOSITIONSTR, CPS_CANCEL, 0)");
    CHECK_EQ_I32(prism_windows_host_get_stats(host).ime_editor_switch_cancel_count, 1,
                 "m02_1_req05 win: stats.ime_editor_switch_cancel_count == 1");

    /* 4. Subsequent text input in B does not contain A's preedit 'ni'. */
    CHECK_EQ_I32(prism_windows_host_send_win32_char(host, static_cast<uint16_t>('X'), 0), PRISM_OK,
                 "m02_1_req05 win: WM_CHAR 'X' in B");
    prism_host_event_t ev_sync_title = prism_event_menu_command(976, PRISM_MENU_COMMAND_SOURCE_PROGRAMMATIC);
    CHECK_EQ_I32(prism_windows_host_dispatch_event(host, &ev_sync_title), PRISM_OK,
                 "m02_1_req05 win: sync texts to title");
    char title_buf[128];
    std::memset(title_buf, 0, sizeof(title_buf));
    CHECK_EQ_I32(prism_windows_host_get_title(host, title_buf, sizeof(title_buf)), PRISM_OK,
                 "m02_1_req05 win: get title");
    const char *b_part = std::strstr(title_buf, "|B=");
    CHECK(b_part != nullptr && std::strstr(b_part, "ni") == nullptr &&
              std::strstr(b_part, "X") != nullptr,
          "m02_1_req05 win: B received 'X' without A's preedit 'ni'");

    /* 5. Non-composing switch B -> A must NOT invoke notify_ime. */
    CHECK_EQ_I32(prism_windows_host_dispatch_event(host, &down_a), PRISM_OK, "m02_1_req05 win: down A non-composing");
    CHECK_EQ_I32(prism_windows_host_dispatch_event(host, &up_a), PRISM_OK, "m02_1_req05 win: up A non-composing");
    CHECK_EQ_I32(mock.notify_calls, 1, "m02_1_req05 win: non-composing B->A did not call notify_ime");

    /* 6. Composing in A -> Blur (1->0) must immediately cancel OS IME (1->2) before HIMC disassociation and clear tracking so subsequent 0->1 focus B stays at 2. */
    CHECK_EQ_I32(prism_windows_host_send_win32_ime_start(host), PRISM_OK, "m02_1_req05 win: start comp A before blur");
    CHECK_EQ_I32(prism_windows_host_send_win32_ime_composition(host, GCS_COMPSTR | GCS_CURSORPOS), PRISM_OK,
                 "m02_1_req05 win: comp A before blur");
    prism_host_event_t ev_blur = prism_event_menu_command(975, PRISM_MENU_COMMAND_SOURCE_PROGRAMMATIC);
    CHECK_EQ_I32(prism_windows_host_dispatch_event(host, &ev_blur), PRISM_OK, "m02_1_req05 win: blur A");
    prism_interaction_state_t ist_blur = {};
    CHECK_EQ_I32(prism_windows_host_query_interaction_state(host, &ist_blur), PRISM_OK,
                 "m02_1_req05 win: query blur");
    CHECK_EQ_I32(ist_blur.has_focused_editor, 0, "m02_1_req05 win: blur has_focused_editor == 0");
    CHECK_EQ_I32(ist_blur.focused_key_utf16_len, 0, "m02_1_req05 win: blur focused_key_utf16_len == 0");
    CHECK_EQ_I32(mock.notify_calls, 2,
                 "m02_1_req05 win: active IME blur (1->0) immediately invoked notify_ime (1->2)");
    CHECK(mock.last_notify_himc != nullptr &&
              mock.last_action == NI_COMPOSITIONSTR &&
              mock.last_index == CPS_CANCEL &&
              mock.last_value == 0,
          "m02_1_req05 win: blur notify_ime passed (himc, NI_COMPOSITIONSTR, CPS_CANCEL, 0)");
    CHECK(mock.last_notify_seq > 0 && mock.last_disassoc_seq > mock.last_notify_seq,
          "m02_1_req05 win: blur notify_ime ran strictly before HIMC disassociation");
    CHECK_EQ_I32(prism_windows_host_get_stats(host).ime_editor_switch_cancel_count, 2,
                 "m02_1_req05 win: stats cancel count incremented to 2 on active IME blur (1->0)");
    CHECK_EQ_I32(prism_windows_host_dispatch_event(host, &down_b), PRISM_OK, "m02_1_req05 win: focus B after blur");
    CHECK_EQ_I32(prism_windows_host_dispatch_event(host, &up_b), PRISM_OK, "m02_1_req05 win: up B after blur");
    CHECK_EQ_I32(mock.notify_calls, 2,
                 "m02_1_req05 win: blur (1->0) cleared tracking so 0->1 focus B kept notify_calls at 2");
    CHECK_EQ_I32(prism_windows_host_get_stats(host).ime_editor_switch_cancel_count, 2,
                 "m02_1_req05 win: stats cancel count stayed 2 after blur->B");

    prism_session_diagnostics_t diag = {};
    prism_windows_host_stats_t final_stats = {};
    CHECK_EQ_I32(static_cast<int32_t>(prism_windows_host_destroy(host, &diag, &final_stats)), 0,
                 "m02_1_req05 win: destroy 0 leaks");
    CHECK_EQ_I32(diag.is_strictly_clean, 1, "m02_1_req05 win: strictly clean");
    CHECK_EQ_I32(prism_bridge_probe_configure_external_app(0), PRISM_OK, "m02_1_req05 win: reset mode 0");
  }
  CHECK_EQ_I32(prism_bridge_runtime_is_clean(), 1, "m02_1_req05 win: runtime strictly clean");
  std::printf("  [ok] m02_1_req05_windows_dual_keyless_editors_direct_click_ime_cancel (sync+vsync switch=1 blur=2 refocus=2 non_comp=0 leaks=0)\n");
}

static void test_req01_windows_single_editor_panel_blank_blur_ime_cancel(void) {
  g_tests_run += 1;

  for (int mode = 0; mode < 2; mode++) {
    int vsync_mode = (mode == 1) ? 1 : 0;
    CHECK_EQ_I32(prism_bridge_probe_configure_external_app(17), PRISM_OK,
                 "req01_blur_panel win: configure mode 17");
    prism_windows_host_config_t cfg = prism_windows_host_default_config(PRISM_APP_KIND_CUSTOM);
    cfg.vsync_coalescing = vsync_mode;
    cfg.logical_width = 400.0;
    cfg.logical_height = 200.0;
    cfg.scale_factor = 1.0;

    prism_windows_host_t *host = prism_windows_host_create(&cfg);
    CHECK(host != nullptr, "req01_blur_panel win: create host");

    m02_1_ime_switch_mock_ctx mock;
    std::memset(&mock, 0, sizeof(mock));
    static const uint16_t kCompStr[2] = {'n', 'i'};
    mock.base.comp_str = kCompStr;
    mock.base.comp_len = 2;
    mock.base.cursor_pos = 2;

    prism_win_imm_ops_t ops;
    std::memset(&ops, 0, sizeof(ops));
    ops.user_data = &mock;
    ops.get_context = m02_1_mock_get_ctx;
    ops.release_context = m02_1_mock_rel_ctx;
    ops.get_composition_string = m02_1_mock_get_comp;
    ops.set_candidate_window = m02_1_mock_set_cand;
    ops.notify_ime = m02_1_mock_notify_ime;
    ops.associate_context_ex = m02_1_mock_associate_context_ex;
    CHECK_EQ_I32(prism_windows_host_set_imm_ops(host, &ops), PRISM_OK,
                 "req01_blur_panel win: set mock imm_ops");
    CHECK_EQ_I32(prism_windows_host_render_frame(host), PRISM_OK, "req01_blur_panel win: frame 0");

    /* 1. Click single editable editor at (40, 28). */
    prism_host_event_t down_ed = prism_event_pointer_down(0, 40.0, 28.0, PRISM_MOUSE_BUTTON_LEFT, 1, 0);
    prism_host_event_t up_ed = prism_event_pointer_up(0, 40.0, 28.0, PRISM_MOUSE_BUTTON_LEFT, 1, 0);
    CHECK_EQ_I32(prism_windows_host_dispatch_event(host, &down_ed), PRISM_OK, "req01_blur_panel win: down editor");
    CHECK_EQ_I32(prism_windows_host_dispatch_event(host, &up_ed), PRISM_OK, "req01_blur_panel win: up editor");

    prism_interaction_state_t ist_ed = {};
    CHECK_EQ_I32(prism_windows_host_query_interaction_state(host, &ist_ed), PRISM_OK,
                 "req01_blur_panel win: query editor");
    CHECK_EQ_I32(ist_ed.has_focused_editor, 1, "req01_blur_panel win: editor focused");

    /* 2. Start IMM32 composition ('ni') inside the editor. */
    CHECK_EQ_I32(prism_windows_host_send_win32_ime_start(host), PRISM_OK,
                 "req01_blur_panel win: WM_IME_STARTCOMPOSITION");
    CHECK_EQ_I32(prism_windows_host_send_win32_ime_composition(host, GCS_COMPSTR | GCS_CURSORPOS), PRISM_OK,
                 "req01_blur_panel win: WM_IME_COMPOSITION");
    CHECK_EQ_I32(prism_windows_host_query_interaction_state(host, &ist_ed), PRISM_OK,
                 "req01_blur_panel win: query composing");
    CHECK_EQ_I32(ist_ed.has_marked_text, 1, "req01_blur_panel win: has_marked_text == 1");
    CHECK_EQ_I32(mock.notify_calls, 0, "req01_blur_panel win: 0 notify_ime calls before blur");

    /* 3. Click blank region of focusable(true) panel at (40, 120) -> 1->0 blur cancels OS IME before HIMC disassociation. */
    prism_host_event_t down_blank = prism_event_pointer_down(0, 40.0, 120.0, PRISM_MOUSE_BUTTON_LEFT, 1, 0);
    prism_host_event_t up_blank = prism_event_pointer_up(0, 40.0, 120.0, PRISM_MOUSE_BUTTON_LEFT, 1, 0);
    if (vsync_mode) {
      CHECK_EQ_I32(prism_windows_host_dispatch_event_only(host, &down_blank), PRISM_OK,
                   "req01_blur_panel win: down blank vsync");
      CHECK_EQ_I32(prism_windows_host_dispatch_event_only(host, &up_blank), PRISM_OK,
                   "req01_blur_panel win: up blank vsync");
    } else {
      CHECK_EQ_I32(prism_windows_host_dispatch_event(host, &down_blank), PRISM_OK,
                   "req01_blur_panel win: down blank");
      CHECK_EQ_I32(prism_windows_host_dispatch_event(host, &up_blank), PRISM_OK,
                   "req01_blur_panel win: up blank");
    }

    prism_interaction_state_t ist_blank = {};
    CHECK_EQ_I32(prism_windows_host_query_interaction_state(host, &ist_blank), PRISM_OK,
                 "req01_blur_panel win: query blurred");
    CHECK_EQ_I32(ist_blank.has_focused_editor, 0, "req01_blur_panel win: has_focused_editor == 0");
    CHECK_EQ_I32(ist_blank.has_marked_text, 0, "req01_blur_panel win: has_marked_text == 0");
    CHECK_EQ_I32(mock.notify_calls, 1,
                 "req01_blur_panel win: clicking focusable panel blank invoked notify_ime once");
    CHECK(mock.last_notify_himc != nullptr &&
              mock.last_action == NI_COMPOSITIONSTR &&
              mock.last_index == CPS_CANCEL &&
              mock.last_value == 0,
          "req01_blur_panel win: notify_ime passed (himc, NI_COMPOSITIONSTR, CPS_CANCEL, 0)");
    CHECK(mock.last_notify_seq > 0 && mock.last_disassoc_seq > mock.last_notify_seq,
          "req01_blur_panel win: notify_ime executed strictly before HIMC disassociation");
    CHECK_EQ_I32(prism_windows_host_get_stats(host).ime_editor_switch_cancel_count, 1,
                 "req01_blur_panel win: stats cancel count == 1");

    /* 4. Click back into the editor (0->1) -> must NOT misfire notify_ime. */
    CHECK_EQ_I32(prism_windows_host_dispatch_event(host, &down_ed), PRISM_OK,
                 "req01_blur_panel win: refocus down editor");
    CHECK_EQ_I32(prism_windows_host_dispatch_event(host, &up_ed), PRISM_OK,
                 "req01_blur_panel win: refocus up editor");
    CHECK_EQ_I32(mock.notify_calls, 1,
                 "req01_blur_panel win: refocus 0->1 did not misfire notify_ime");
    CHECK_EQ_I32(prism_windows_host_get_stats(host).ime_editor_switch_cancel_count, 1,
                 "req01_blur_panel win: stats cancel count stayed 1 on refocus 0->1");

    /* 5. Type ordinary char 'Z' -> zero residual preedit 'ni'. */
    CHECK_EQ_I32(prism_windows_host_send_win32_char(host, static_cast<uint16_t>('Z'), 0), PRISM_OK,
                 "req01_blur_panel win: WM_CHAR 'Z'");
    prism_host_event_t ev_sync_title = prism_event_menu_command(976, PRISM_MENU_COMMAND_SOURCE_PROGRAMMATIC);
    CHECK_EQ_I32(prism_windows_host_dispatch_event(host, &ev_sync_title), PRISM_OK,
                 "req01_blur_panel win: sync text to title");
    char title_buf[128];
    std::memset(title_buf, 0, sizeof(title_buf));
    CHECK_EQ_I32(prism_windows_host_get_title(host, title_buf, sizeof(title_buf)), PRISM_OK,
                 "req01_blur_panel win: get title");
    CHECK(std::strstr(title_buf, "T=") != nullptr &&
              std::strstr(title_buf, "Z") != nullptr &&
              std::strstr(title_buf, "ni") == nullptr,
          "req01_blur_panel win: ordinary input 'Z' committed with zero residual preedit 'ni'");

    /* 6. Non-composing blur to panel blank -> must NOT invoke notify_ime. */
    CHECK_EQ_I32(prism_windows_host_dispatch_event(host, &down_blank), PRISM_OK,
                 "req01_blur_panel win: non-composing down blank");
    CHECK_EQ_I32(prism_windows_host_dispatch_event(host, &up_blank), PRISM_OK,
                 "req01_blur_panel win: non-composing up blank");
    CHECK_EQ_I32(mock.notify_calls, 1,
                 "req01_blur_panel win: non-composing blur did not call notify_ime");
    CHECK_EQ_I32(prism_windows_host_get_stats(host).ime_editor_switch_cancel_count, 1,
                 "req01_blur_panel win: non-composing blur kept stats cancel count == 1");

    prism_session_diagnostics_t diag = {};
    prism_windows_host_stats_t final_stats = {};
    CHECK_EQ_I32(static_cast<int32_t>(prism_windows_host_destroy(host, &diag, &final_stats)), 0,
                 "req01_blur_panel win: destroy 0 leaks");
    CHECK_EQ_I32(diag.is_strictly_clean, 1, "req01_blur_panel win: strictly clean");
    CHECK_EQ_I32(prism_bridge_probe_configure_external_app(0), PRISM_OK, "req01_blur_panel win: reset mode 0");
  }
  CHECK_EQ_I32(prism_bridge_runtime_is_clean(), 1, "req01_blur_panel win: runtime strictly clean");
  std::printf("  [ok] req01_windows_single_editor_panel_blank_blur_ime_cancel (sync+vsync blur=1 before_himc=OK refocus=1 residual_preedit=0 non_comp=0 leaks=0)\n");
}

static void test_req01_windows_same_editor_non_ime_cancel_and_no_misfire(void) {
  g_tests_run += 1;

  for (int mode = 0; mode < 2; mode++) {
    int vsync_mode = (mode == 1) ? 1 : 0;
    CHECK_EQ_I32(prism_bridge_probe_configure_external_app(17), PRISM_OK,
                 "req01_same_ed win: configure mode 17");
    prism_windows_host_config_t cfg = prism_windows_host_default_config(PRISM_APP_KIND_CUSTOM);
    cfg.vsync_coalescing = vsync_mode;
    cfg.logical_width = 400.0;
    cfg.logical_height = 200.0;
    cfg.scale_factor = 1.0;

    prism_windows_host_t *host = prism_windows_host_create(&cfg);
    CHECK(host != nullptr, "req01_same_ed win: create host");

    m02_1_ime_switch_mock_ctx mock;
    std::memset(&mock, 0, sizeof(mock));
    static const uint16_t kCompNi[2] = {'n', 'i'};
    static const uint16_t kCompHao[3] = {'h', 'a', 'o'};
    static const uint16_t kResCommit[1] = {0x4F60};
    static const uint16_t kResClause[1] = {'Q'};
    mock.base.comp_str = kCompNi;
    mock.base.comp_len = 2;
    mock.base.cursor_pos = 2;

    prism_win_imm_ops_t ops;
    std::memset(&ops, 0, sizeof(ops));
    ops.user_data = &mock;
    ops.get_context = m02_1_mock_get_ctx;
    ops.release_context = m02_1_mock_rel_ctx;
    ops.get_composition_string = m02_1_mock_get_comp;
    ops.set_candidate_window = m02_1_mock_set_cand;
    ops.notify_ime = m02_1_mock_notify_ime;
    ops.associate_context_ex = m02_1_mock_associate_context_ex;
    CHECK_EQ_I32(prism_windows_host_set_imm_ops(host, &ops), PRISM_OK,
                 "req01_same_ed win: set mock imm_ops");
    CHECK_EQ_I32(prism_windows_host_render_frame(host), PRISM_OK, "req01_same_ed win: frame 0");

    /* 1. Focus the single editable TextEditor at (16, 28). */
    prism_host_event_t down_left = prism_event_pointer_down(0, 16.0, 28.0, PRISM_MOUSE_BUTTON_LEFT, 1, 0);
    prism_host_event_t up_left = prism_event_pointer_up(0, 16.0, 28.0, PRISM_MOUSE_BUTTON_LEFT, 1, 0);
    CHECK_EQ_I32(prism_windows_host_dispatch_event(host, &down_left), PRISM_OK, "req01_same_ed win: down left");
    CHECK_EQ_I32(prism_windows_host_dispatch_event(host, &up_left), PRISM_OK, "req01_same_ed win: up left");

    prism_interaction_state_t ist = {};
    CHECK_EQ_I32(prism_windows_host_query_interaction_state(host, &ist), PRISM_OK,
                 "req01_same_ed win: query focus");
    CHECK_EQ_I32(ist.has_focused_editor, 1, "req01_same_ed win: editor focused");

    /* 2. Negative A: WM_IME_STARTCOMPOSITION interleaved with WM_MOUSEMOVE + render_frame before first GCS_COMPSTR -> 0 misfire. */
    CHECK_EQ_I32(prism_windows_host_send_win32_ime_start(host), PRISM_OK,
                 "req01_same_ed win: WM_IME_STARTCOMPOSITION");
    CHECK_EQ_I32(prism_windows_host_send_win32_mouse_move(host, 60.0, 28.0, 0), PRISM_OK,
                 "req01_same_ed win: interleaved WM_MOUSEMOVE");
    CHECK_EQ_I32(prism_windows_host_render_frame(host), PRISM_OK,
                 "req01_same_ed win: interleaved render_frame");
    CHECK_EQ_I32(mock.notify_calls, 0,
                 "req01_same_ed win: interleaved mouse move + render_frame before first GCS_COMPSTR must NOT cancel IME");
    CHECK_EQ_I32(prism_windows_host_get_stats(host).ime_editor_switch_cancel_count, 0,
                 "req01_same_ed win: stats cancel count == 0 before first GCS_COMPSTR");

    /* Now deliver first GCS_COMPSTR ('ni'). */
    CHECK_EQ_I32(prism_windows_host_send_win32_ime_composition(host, GCS_COMPSTR | GCS_CURSORPOS), PRISM_OK,
                 "req01_same_ed win: first GCS_COMPSTR ('ni')");
    ist = {};
    CHECK_EQ_I32(prism_windows_host_query_interaction_state(host, &ist), PRISM_OK,
                 "req01_same_ed win: query composing");
    CHECK_EQ_I32(ist.has_marked_text, 1, "req01_same_ed win: has_marked_text == 1");
    CHECK_EQ_I32(mock.notify_calls, 0, "req01_same_ed win: 0 notify_ime calls after first GCS_COMPSTR");

    /* 3. Positive: same-editor PointerDown at another offset (96, 28) ends active marked text -> +1 CPS_CANCEL. */
    prism_host_event_t down_other = prism_event_pointer_down(0, 96.0, 28.0, PRISM_MOUSE_BUTTON_LEFT, 1, 0);
    prism_host_event_t up_other = prism_event_pointer_up(0, 96.0, 28.0, PRISM_MOUSE_BUTTON_LEFT, 1, 0);
    if (vsync_mode) {
      CHECK_EQ_I32(prism_windows_host_dispatch_event_only(host, &down_other), PRISM_OK, "req01_same_ed win: down other vsync");
      CHECK_EQ_I32(prism_windows_host_dispatch_event_only(host, &up_other), PRISM_OK, "req01_same_ed win: up other vsync");
    } else {
      CHECK_EQ_I32(prism_windows_host_dispatch_event(host, &down_other), PRISM_OK, "req01_same_ed win: down other");
      CHECK_EQ_I32(prism_windows_host_dispatch_event(host, &up_other), PRISM_OK, "req01_same_ed win: up other");
    }
    ist = {};
    CHECK_EQ_I32(prism_windows_host_query_interaction_state(host, &ist), PRISM_OK,
                 "req01_same_ed win: query after same-editor click");
    CHECK_EQ_I32(ist.has_focused_editor, 1, "req01_same_ed win: same editor remained focused");
    CHECK_EQ_I32(ist.has_marked_text, 0, "req01_same_ed win: has_marked_text == 0");
    CHECK_EQ_I32(mock.notify_calls, 1,
                 "req01_same_ed win: same-editor click during active IME invoked notify_ime once");
    CHECK(mock.last_notify_himc != nullptr &&
              mock.last_action == NI_COMPOSITIONSTR &&
              mock.last_index == CPS_CANCEL &&
              mock.last_value == 0,
          "req01_same_ed win: notify_ime passed (himc, NI_COMPOSITIONSTR, CPS_CANCEL, 0)");
    CHECK_EQ_I32(prism_windows_host_get_stats(host).ime_editor_switch_cancel_count, 1,
                 "req01_same_ed win: stats cancel count == 1");

    /* Verify non-composing click in same editor stays at 1 and text solidified 'ni'. */
    CHECK_EQ_I32(prism_windows_host_dispatch_event(host, &down_left), PRISM_OK, "req01_same_ed win: non-comp down");
    CHECK_EQ_I32(prism_windows_host_dispatch_event(host, &up_left), PRISM_OK, "req01_same_ed win: non-comp up");
    CHECK_EQ_I32(mock.notify_calls, 1, "req01_same_ed win: non-composing same-editor click kept notify_calls == 1");

    prism_host_event_t ev_sync_title = prism_event_menu_command(976, PRISM_MENU_COMMAND_SOURCE_PROGRAMMATIC);
    CHECK_EQ_I32(prism_windows_host_dispatch_event(host, &ev_sync_title), PRISM_OK, "req01_same_ed win: sync title");
    char title_buf[128];
    std::memset(title_buf, 0, sizeof(title_buf));
    CHECK_EQ_I32(prism_windows_host_get_title(host, title_buf, sizeof(title_buf)), PRISM_OK, "req01_same_ed win: get title");
    CHECK(std::strstr(title_buf, "ni") != nullptr, "req01_same_ed win: same-editor click solidified 'ni'");

    /* 4. Negative B: OS IME normal GCS_RESULTSTR commit + WM_IME_ENDCOMPOSITION -> 0 misfire. */
    mock.base.comp_str = kCompNi;
    mock.base.comp_len = 2;
    mock.base.cursor_pos = 2;
    mock.base.result_str = nullptr;
    mock.base.result_len = 0;
    CHECK_EQ_I32(prism_windows_host_send_win32_ime_start(host), PRISM_OK, "req01_same_ed win: start before commit");
    CHECK_EQ_I32(prism_windows_host_send_win32_ime_composition(host, GCS_COMPSTR | GCS_CURSORPOS), PRISM_OK,
                 "req01_same_ed win: comp before commit");
    mock.base.result_str = kResCommit;
    mock.base.result_len = 1;
    mock.base.comp_len = 0;
    CHECK_EQ_I32(prism_windows_host_send_win32_ime_composition(host, GCS_RESULTSTR), PRISM_OK,
                 "req01_same_ed win: GCS_RESULTSTR commit");
    CHECK_EQ_I32(prism_windows_host_send_win32_ime_end(host), PRISM_OK,
                 "req01_same_ed win: WM_IME_ENDCOMPOSITION after commit");
    ist = {};
    CHECK_EQ_I32(prism_windows_host_query_interaction_state(host, &ist), PRISM_OK, "req01_same_ed win: query after commit");
    CHECK_EQ_I32(ist.has_marked_text, 0, "req01_same_ed win: has_marked_text == 0 after commit");
    CHECK_EQ_I32(mock.notify_calls, 1, "req01_same_ed win: GCS_RESULTSTR commit must NOT call notify_ime");
    CHECK_EQ_I32(prism_windows_host_get_stats(host).ime_editor_switch_cancel_count, 1,
                 "req01_same_ed win: stats stayed 1 after GCS_RESULTSTR");

    /* 5. Negative C: OS IME clause commit + continued composition (GCS_RESULTSTR | GCS_COMPSTR) -> 0 misfire,
     *    and subsequent same-editor non-IME click still cancels the continued clause (+1 -> 2). */
    mock.base.comp_str = kCompNi;
    mock.base.comp_len = 2;
    mock.base.cursor_pos = 2;
    mock.base.result_str = nullptr;
    mock.base.result_len = 0;
    CHECK_EQ_I32(prism_windows_host_send_win32_ime_start(host), PRISM_OK, "req01_same_ed win: start before clause");
    CHECK_EQ_I32(prism_windows_host_send_win32_ime_composition(host, GCS_COMPSTR | GCS_CURSORPOS), PRISM_OK,
                 "req01_same_ed win: comp before clause");
    mock.base.result_str = kResClause;
    mock.base.result_len = 1;
    mock.base.comp_str = kCompHao;
    mock.base.comp_len = 3;
    mock.base.cursor_pos = 3;
    CHECK_EQ_I32(prism_windows_host_send_win32_ime_composition(
                     host, GCS_RESULTSTR | GCS_COMPSTR | GCS_CURSORPOS),
                 PRISM_OK,
                 "req01_same_ed win: GCS_RESULTSTR | GCS_COMPSTR clause continuation");
    ist = {};
    CHECK_EQ_I32(prism_windows_host_query_interaction_state(host, &ist), PRISM_OK, "req01_same_ed win: query after clause");
    CHECK_EQ_I32(ist.has_marked_text, 1, "req01_same_ed win: continued clause kept has_marked_text == 1");
    CHECK_EQ_I32(mock.notify_calls, 1,
                 "req01_same_ed win: GCS_RESULTSTR | GCS_COMPSTR must NOT call notify_ime");

    if (vsync_mode) {
      CHECK_EQ_I32(prism_windows_host_dispatch_event_only(host, &down_other), PRISM_OK, "req01_same_ed win: cancel continued clause down vsync");
      CHECK_EQ_I32(prism_windows_host_dispatch_event_only(host, &up_other), PRISM_OK, "req01_same_ed win: cancel continued clause up vsync");
    } else {
      CHECK_EQ_I32(prism_windows_host_dispatch_event(host, &down_other), PRISM_OK, "req01_same_ed win: cancel continued clause down");
      CHECK_EQ_I32(prism_windows_host_dispatch_event(host, &up_other), PRISM_OK, "req01_same_ed win: cancel continued clause up");
    }
    ist = {};
    CHECK_EQ_I32(prism_windows_host_query_interaction_state(host, &ist), PRISM_OK, "req01_same_ed win: query after clause cancel");
    CHECK_EQ_I32(ist.has_marked_text, 0, "req01_same_ed win: same-editor click cleared continued clause");
    CHECK_EQ_I32(mock.notify_calls, 2, "req01_same_ed win: cancelling continued clause incremented notify_calls to 2");
    CHECK_EQ_I32(prism_windows_host_get_stats(host).ime_editor_switch_cancel_count, 2,
                 "req01_same_ed win: stats cancel count == 2");

    /* 6. Negative D: direct wire PRISM_EVENT_TAG_IME_* events -> 0 misfire. */
    mock.base.comp_str = kCompNi;
    mock.base.comp_len = 2;
    mock.base.cursor_pos = 2;
    mock.base.result_str = nullptr;
    mock.base.result_len = 0;
    CHECK_EQ_I32(prism_windows_host_send_win32_ime_start(host), PRISM_OK, "req01_same_ed win: start before wire ime");
    CHECK_EQ_I32(prism_windows_host_send_win32_ime_composition(host, GCS_COMPSTR | GCS_CURSORPOS), PRISM_OK,
                 "req01_same_ed win: comp before wire ime");
    static const uint16_t kWireW[1] = {'W'};
    prism_host_event_t ev_wire_ins = prism_event_ime_insert_text(kWireW, 1, PRISM_IME_NO_REPLACEMENT, 0);
    if (vsync_mode) {
      CHECK_EQ_I32(prism_windows_host_dispatch_event_only(host, &ev_wire_ins), PRISM_OK, "req01_same_ed win: direct wire insert vsync");
    } else {
      CHECK_EQ_I32(prism_windows_host_dispatch_event(host, &ev_wire_ins), PRISM_OK, "req01_same_ed win: direct wire insert");
    }
    ist = {};
    CHECK_EQ_I32(prism_windows_host_query_interaction_state(host, &ist), PRISM_OK, "req01_same_ed win: query after wire insert");
    CHECK_EQ_I32(ist.has_marked_text, 0, "req01_same_ed win: direct wire insert ended marked text");
    CHECK_EQ_I32(mock.notify_calls, 2, "req01_same_ed win: direct wire IME_INSERT_TEXT must NOT call notify_ime");

    CHECK_EQ_I32(prism_windows_host_send_win32_ime_composition(host, GCS_COMPSTR | GCS_CURSORPOS), PRISM_OK,
                 "req01_same_ed win: comp before wire cancel");
    prism_host_event_t ev_wire_cancel = prism_event_ime_cancel_composition();
    if (vsync_mode) {
      CHECK_EQ_I32(prism_windows_host_dispatch_event_only(host, &ev_wire_cancel), PRISM_OK, "req01_same_ed win: direct wire cancel vsync");
    } else {
      CHECK_EQ_I32(prism_windows_host_dispatch_event(host, &ev_wire_cancel), PRISM_OK, "req01_same_ed win: direct wire cancel");
    }
    ist = {};
    CHECK_EQ_I32(prism_windows_host_query_interaction_state(host, &ist), PRISM_OK, "req01_same_ed win: query after wire cancel");
    CHECK_EQ_I32(ist.has_marked_text, 0, "req01_same_ed win: direct wire cancel ended marked text");
    CHECK_EQ_I32(mock.notify_calls, 2, "req01_same_ed win: direct wire IME_CANCEL_COMPOSITION must NOT call notify_ime");
    CHECK_EQ_I32(prism_windows_host_get_stats(host).ime_editor_switch_cancel_count, 2,
                 "req01_same_ed win: final stats cancel count stayed 2");

    prism_session_diagnostics_t diag = {};
    prism_windows_host_stats_t final_stats = {};
    CHECK_EQ_I32(static_cast<int32_t>(prism_windows_host_destroy(host, &diag, &final_stats)), 0,
                 "req01_same_ed win: destroy 0 leaks");
    CHECK_EQ_I32(diag.is_strictly_clean, 1, "req01_same_ed win: strictly clean");
    CHECK_EQ_I32(prism_bridge_probe_configure_external_app(0), PRISM_OK, "req01_same_ed win: reset mode 0");
  }
  CHECK_EQ_I32(prism_bridge_runtime_is_clean(), 1, "req01_same_ed win: runtime strictly clean");
  std::printf("  [ok] req01_windows_same_editor_non_ime_cancel_and_no_misfire (sync+vsync pos=2 interleave=0 result=0 clause=0 wire=0 leaks=0)\n");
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
  /* Q-02 Multi-window, Per-Monitor DPI v2, Live Resize, 1.0x->2.0x->1.25x seam & Core Goal 3 all 6 scenarios */
  test_multiwindow_concurrent_hwnd_isolation_and_aba_stale_handles();
  test_live_resize_dpi_hot_switch_50_5px_seam_and_micro_damage(PRISM_WINDOWS_BACKEND_AUTO, "AUTO");
  test_live_resize_dpi_hot_switch_50_5px_seam_and_micro_damage(PRISM_WINDOWS_BACKEND_D3D11_WARP, "D3D11-WARP");
  test_goal3_shared_text_aba_and_user_tag_zero_remeasure_windows();
  test_goal3_frame_rejection_and_click_resync_windows();
  test_goal3_device_removed_recovery_cold_render_byte_exact(PRISM_WINDOWS_BACKEND_AUTO, "AUTO");
  test_goal3_device_removed_recovery_cold_render_byte_exact(PRISM_WINDOWS_BACKEND_D3D11_WARP, "D3D11-WARP");
  test_goal3_async_gpu_in_flight_early_close_deferred_release();
  /* Q-05 M-03.1 DirectWrite zero-reshape queries, Win32 IMM32/CF_UNICODETEXT/Keyboard/Wheel/Capture/Cursors & 4K blink */
  test_m03_1_directwrite_zero_reshape_layout_queries();
  test_m03_1_win32_keys_ctrl_control_chars_and_surrogate_wm_char();
  test_m03_1_workspace_deterministic_replay_parity();
  test_m03_1_ime_pixels_scroll_dpi_reorder_offscreen_emoji_clipboard_undo(PRISM_WINDOWS_BACKEND_AUTO, "AUTO");
  test_m03_1_ime_pixels_scroll_dpi_reorder_offscreen_emoji_clipboard_undo(PRISM_WINDOWS_BACKEND_D3D11_WARP, "D3D11-WARP");
  test_m03_1_4k_caret_blink_micro_damage_and_zero_remeasure();
  test_m03_1_cross_edge_split_drag_capture_focustrap_wheel_cursor_menu_and_leave();
  test_m03_1_default_imm32_path_and_all_five_hcursors();
  /* Q-06 M-03.1 Windows UIAutomation Server-Side Provider, WM_GETOBJECT, DPI coords, 5 actions, 100k bound, modal & 0 COM leak */
  test_m03_1_windows_uia_counter_wm_getobject_coords_actions_focus_and_zero_com_leak();
  test_m03_1_windows_uia_workspace_all_13_roles_5_actions_100k_bound_dpi_scroll_modal_and_zero_com_leak();
  test_m03_1_windows_uia_multiwindow_isolation_and_full_reset();
  /* Q-07 M-03.1 Windows HMENU/HACCEL/WM_COMMAND & COM IDropTarget + OLE/UIA STA coexistence (R-04, R-05) */
  test_m03_1_windows_hmenu_accels_wm_command_modal_dpi_and_rebuilds();
  test_m03_1_windows_menu_multiwindow_isolation_and_close_path();
  test_m03_1_windows_com_idrop_target_rounded_clip_scroll_pixels_payloads_and_modal(PRISM_WINDOWS_BACKEND_AUTO, "AUTO");
  test_m03_1_windows_com_idrop_target_rounded_clip_scroll_pixels_payloads_and_modal(PRISM_WINDOWS_BACKEND_D3D11_WARP, "D3D11-WARP");
  /* Q-08 M-02.1 200-round full-stack 8-stage Windows endurance, COM/DW/GDI & GetProcessMemoryInfo */
  test_m02_windows_endurance_200_rounds_and_memory_steady_state();
  /* Lossless @locus M-03 Windows custom root, first-frame platform, full 17-op rasterizer, brush cache & Locales */
  test_custom_app_root_entry_windows();
  test_m03_first_frame_platform_windows_probe();
  test_m03_gradients_linear_and_radial_fill_and_stroke(PRISM_WINDOWS_BACKEND_AUTO, "AUTO");
  test_m03_gradients_linear_and_radial_fill_and_stroke(PRISM_WINDOWS_BACKEND_D3D11_WARP, "D3D11-WARP");
  test_m03_vector_path_fill_rules_curves_and_clip_path(PRISM_WINDOWS_BACKEND_AUTO, "AUTO");
  test_m03_vector_path_fill_rules_curves_and_clip_path(PRISM_WINDOWS_BACKEND_D3D11_WARP, "D3D11-WARP");
  test_m03_box_shadow_outer_and_inset(PRISM_WINDOWS_BACKEND_AUTO, 1.0, "AUTO@1x");
  test_m03_box_shadow_outer_and_inset(PRISM_WINDOWS_BACKEND_AUTO, 2.0, "AUTO@2x");
  test_m03_box_shadow_outer_and_inset(PRISM_WINDOWS_BACKEND_D3D11_WARP, 1.0, "D3D11-WARP@1x");
  test_m03_box_shadow_outer_and_inset(PRISM_WINDOWS_BACKEND_D3D11_WARP, 2.0, "D3D11-WARP@2x");
  test_m03_box_shadow_outer_and_inset(PRISM_WINDOWS_BACKEND_WIC, 1.0, "WIC@1x");
  test_m03_def01_partial_damage_distant_and_transformed_shadows(PRISM_WINDOWS_BACKEND_AUTO, 1.0, "AUTO@1x");
  test_m03_def01_partial_damage_distant_and_transformed_shadows(PRISM_WINDOWS_BACKEND_AUTO, 2.0, "AUTO@2x");
  test_m03_def01_partial_damage_distant_and_transformed_shadows(PRISM_WINDOWS_BACKEND_D3D11_WARP, 1.0, "D3D11-WARP@1x");
  test_m03_def01_partial_damage_distant_and_transformed_shadows(PRISM_WINDOWS_BACKEND_D3D11_WARP, 2.0, "D3D11-WARP@2x");
  test_m03_stroke_alignment_center_inside_outside(PRISM_WINDOWS_BACKEND_AUTO, "AUTO");
  test_m03_stroke_alignment_center_inside_outside(PRISM_WINDOWS_BACKEND_D3D11_WARP, "D3D11-WARP");
  test_m03_draw_image_fits_crop_radii_device_loss_and_pool_lifecycle(PRISM_WINDOWS_BACKEND_AUTO, "AUTO");
  test_m03_draw_image_fits_crop_radii_device_loss_and_pool_lifecycle(PRISM_WINDOWS_BACKEND_D3D11_WARP, "D3D11-WARP");
  test_m03_blend_modes_opacity_layer(PRISM_WINDOWS_BACKEND_AUTO, "AUTO");
  test_m03_blend_modes_opacity_layer(PRISM_WINDOWS_BACKEND_D3D11_WARP, "D3D11-WARP");
  test_m03_solid_brush_cache_and_directwrite_locales();
  test_m03_def02_nested_blend_layers_and_unbalanced_clips(PRISM_WINDOWS_BACKEND_AUTO, "AUTO");
  test_m03_def02_nested_blend_layers_and_unbalanced_clips(PRISM_WINDOWS_BACKEND_D3D11_WARP, "D3D11-WARP");
  /* Onscreen VSync M-03.1 Dual-mode Win32 shell, DXGI Flip-Model / GDI fallback, Middle/X-buttons, 100->1 VSync & SetTimer */
  test_m03_windows_onscreen_shell_minmax_dark_mode_and_dxgi_present();
  test_m03_windows_onscreen_gdi_fallback_wic_orientation_and_wm_paint();
  test_m03_windows_middle_and_xbuttons_wndproc_mapping();
  test_m03_windows_vsync_100_mouse_move_coalescing_capture_and_live_resize();
  test_m03_windows_run_loop_getmessage_vsync_and_caret_blink_settimer();
  test_m03_windows_post_onscreen_headless_compatibility();
  /* Phase 2 Q-04 M-01.1: Flagship workspace showcase full-primitive pixel readback & interactions */
  test_m01_windows_workspace_phase2_showcase_pixels_and_interactions(PRISM_WINDOWS_BACKEND_AUTO, "AUTO");
  test_m01_windows_workspace_phase2_showcase_pixels_and_interactions(PRISM_WINDOWS_BACKEND_D3D11_WARP, "D3D11-WARP");
  /* Prism v2 Hotfix M-01.1: P0-1 real Win32 multi-click, P1-1 HiDPI auto-detect, P1-2 CSS capsule radii */
  test_hotfix_p0_1_win32_real_multiclick_word_line_and_resets();
  test_hotfix_p1_1_win32_onscreen_hidpi_auto_detect_and_override();
  test_hotfix_p1_2_win32_capsule_css_radii_and_zero_axis_pixels(PRISM_WINDOWS_BACKEND_AUTO, "AUTO");
  test_hotfix_p1_2_win32_capsule_css_radii_and_zero_axis_pixels(PRISM_WINDOWS_BACKEND_D3D11_WARP, "D3D11-WARP");
  /* M-03.1 REQ-02/REQ-04/REQ-05/REQ-06/REQ-07 Windows IME/AltGr/GPU auto-recovery/editor-priority shortcuts/idle timers */
  test_m03_1_req02_windows_altgr_processkey_and_vsync_pointer_move_capture();
  test_m03_1_req04_windows_vsync_ime_candidate_sync_after_render_frame();
  test_m03_1_req05_windows_run_loop_device_loss_auto_recovery(PRISM_WINDOWS_BACKEND_AUTO, "AUTO");
  test_m03_1_req05_windows_run_loop_device_loss_auto_recovery(PRISM_WINDOWS_BACKEND_D3D11_WARP, "D3D11-WARP");
  test_m03_1_req06_windows_focus_priority_standard_edit_shortcuts();
  test_m03_1_req07_windows_idle_vsync_and_caret_blink_focus_gating();
  /* Q-03 M-01.2 (REQ-02): Windows WIC PRMI decode/update/scope/errors & zero-C-preregister workspace icon */
  test_m01_2_windows_wic_prmi_decode_update_scope_and_errors(PRISM_WINDOWS_BACKEND_AUTO, "AUTO");
  test_m01_2_windows_wic_prmi_decode_update_scope_and_errors(PRISM_WINDOWS_BACKEND_WIC, "WIC");
  test_m01_2_windows_workspace_zero_manual_preregister_icon(PRISM_WINDOWS_BACKEND_AUTO, "AUTO");
  test_m01_2_windows_workspace_zero_manual_preregister_icon(PRISM_WINDOWS_BACKEND_WIC, "WIC");
  /* Q-03 M-02.2 (REQ-03 & REQ-04): Windows monotonic clock VSync, AltGr WM_CHAR suppression & external WindowConfig */
  test_m02_2_windows_monotonic_clock_tooltip_smooth_scroll_and_idle_convergence();
  test_m02_2_windows_altgr_shortcut_suppresses_wm_char_and_unbound_passes_through();
  test_m02_2_windows_external_root_and_initial_window_config_passthrough();
  /* M-04 (R-05 / D-05): Windows UIAutomation UIA_AutomationIdPropertyId end-to-end, UTF-16 & teardown */
  test_m04_windows_a11y_automation_id_roundtrip_unicode_update_and_teardown();
  /* M-02.1 (REQ-03, D-03, R-04): Windows ViewCtx user timers, Debouncer, scope unmount cleanup & 0Hz idle pump */
  test_m02_1_f03_windows_user_timers_debouncer_scope_unmount_and_idle_pump();
  /* M-03.2 (REQ-04, D-04, R-05): Windows appearance hot-switch, WM_SETTINGCHANGE sync & dedup */
  test_m03_2_f04_windows_appearance_hot_switch_wm_settingchange_and_dedup();

  /* M-02.1 (REQ-04, D-06): Windows UIA_IsPasswordPropertyId mapping & dynamic toggle */
  test_m02_windows_a11y_is_password_property();
  /* M-01 (REQ-01/REQ-02, D-01/D-02, N-01): Windows pre-allocated handle/spawn_token, RaiseWindow & read_only Ctrl+A/C HACCEL collab */
  test_m01_windows_spawn_token_raise_window_and_readonly_editor_collab();
  /* PRISM-P1-01 & PRISM-P1-02 (M-01.1): Run-Once first-frame lifecycle drain + title/close & read_only/non-editor HIMC disassociation */
  test_m01_1_windows_run_once_first_frame_lifecycle_and_title_close();
  test_m01_1_windows_readonly_and_non_editor_himc_disassociate();
  /* M-02.1 (REQ-05, D-05): Dual keyless editable TextEditor direct-click OS IME cancel */
  test_m02_1_req05_windows_dual_keyless_editors_direct_click_ime_cancel();
  /* M-02.1 (REQ-01, D-01): Active IME 1->0 panel-blank blur OS IME cancel before HIMC disassociation */
  test_req01_windows_single_editor_panel_blank_blur_ime_cancel();
  /* M-02 (REQ-01, D-02): Same-editor non-IME cancel + interleave/result/clause/wire no-misfire */
  test_req01_windows_same_editor_non_ime_cancel_and_no_misfire();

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
  if (prism_bridge_window_active_count() != 0) {
    std::fprintf(stderr, "FAIL: leaked active windows = %d\n", prism_bridge_window_active_count());
    g_failures += 1;
  }
  if (prism_bridge_runtime_is_clean() != 1) {
    std::fprintf(stderr, "FAIL: shared DesktopRuntime not clean at exit\n");
    g_failures += 1;
  }
  prism_window_router_stats_t rstats = prism_bridge_window_get_router_stats();
  if (rstats.registered_windows != 0) {
    std::fprintf(stderr, "FAIL: leaked router registrations = %lld\n",
                 static_cast<long long>(rstats.registered_windows));
    g_failures += 1;
  }
  int32_t final_hmenu_live = prism_windows_menu_live_hmenu_count();
  if (final_hmenu_live != 0) {
    std::fprintf(stderr, "FAIL: leaked Win32 HMENU handles = %d\n", final_hmenu_live);
    g_failures += 1;
  }
  int32_t final_haccel_live = prism_windows_menu_live_haccel_count();
  if (final_haccel_live != 0) {
    std::fprintf(stderr, "FAIL: leaked Win32 HACCEL tables = %d\n", final_haccel_live);
    g_failures += 1;
  }
  int32_t final_drop_target_live = prism_windows_dnd_live_drop_target_count();
  if (final_drop_target_live != 0) {
    std::fprintf(stderr, "FAIL: leaked COM IDropTarget objects = %d\n", final_drop_target_live);
    g_failures += 1;
  }
  int32_t final_uia_live = prism_windows_a11y_live_provider_count();
  if (final_uia_live != 0) {
    std::fprintf(stderr, "FAIL: leaked Windows UIAutomation COM providers = %d\n", final_uia_live);
    g_failures += 1;
  }
  int32_t final_dw_live = prism_windows_text_global_live_count();
  if (final_dw_live != 0) {
    std::fprintf(stderr, "FAIL: leaked DirectWrite layouts = %d\n", final_dw_live);
    g_failures += 1;
  }
  int32_t final_image_live =
      prism_windows_host_global_image_live_count() + prism_windows_host_global_d2d_bitmap_live_count();
  if (final_image_live != 0) {
    std::fprintf(stderr, "FAIL: leaked Windows image pool / ID2D1Bitmap objects = %d\n", final_image_live);
    g_failures += 1;
  }
  int32_t final_solid_brush_live = prism_windows_host_global_solid_brush_live_count();
  if (final_solid_brush_live != 0) {
    std::fprintf(stderr, "FAIL: leaked cached ID2D1SolidColorBrush objects = %d\n", final_solid_brush_live);
    g_failures += 1;
  }
  int32_t final_swapchain_live = prism_windows_host_global_swapchain_live_count();
  if (final_swapchain_live != 0) {
    std::fprintf(stderr, "FAIL: leaked DXGI IDXGISwapChain1 objects = %d\n", final_swapchain_live);
    g_failures += 1;
  }

  if (g_failures != 0) {
    std::fprintf(
        stderr,
        "WINDOWS_HOST_FAIL failures=%d tests=%d hmenu_live=%d haccel_live=%d drop_target_live=%d uia_live=%d dw_live=%d image_live=%d solid_brush_live=%d swapchain_live=%d\n",
        g_failures,
        g_tests_run,
        final_hmenu_live,
        final_haccel_live,
        final_drop_target_live,
        final_uia_live,
        final_dw_live,
        final_image_live,
        final_solid_brush_live,
        final_swapchain_live);
    return 1;
  }
  std::printf(
      "WINDOWS_HOST_PASS tests=%d moonbit_init=%lld bytes_rc=%lld/%lld active_sessions=%d active_windows=%d hmenu_live=%d haccel_live=%d drop_target_live=%d uia_live=%d dw_live=%d image_live=%d solid_brush_live=%d swapchain_live=%d runtime_clean=%d\n",
      g_tests_run,
      static_cast<long long>(rc.moonbit_init_calls),
      static_cast<long long>(rc.bytes_alloc_count),
      static_cast<long long>(rc.bytes_decref_count),
      prism_bridge_active_session_count(),
      prism_bridge_window_active_count(),
      final_hmenu_live,
      final_haccel_live,
      final_drop_target_live,
      final_uia_live,
      final_dw_live,
      final_image_live,
      final_solid_brush_live,
      final_swapchain_live,
      prism_bridge_runtime_is_clean());
  return 0;
}
