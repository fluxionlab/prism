#include "prism_windows_host.h"
#include "prism_windows_a11y.h"
#include "prism_windows_dnd.h"
#include "prism_windows_menu.h"
#include "prism_windows_text.h"

#ifndef WINVER
#define WINVER 0x0A00
#endif
#ifndef _WIN32_WINNT
#define _WIN32_WINNT 0x0A00
#endif
#ifndef WIN32_LEAN_AND_MEAN
#define WIN32_LEAN_AND_MEAN
#endif
#ifndef NOMINMAX
#define NOMINMAX
#endif
#ifndef UNICODE
#define UNICODE
#endif
#ifndef _UNICODE
#define _UNICODE
#endif
#include <windows.h>
#include <windowsx.h>
#include <dwmapi.h>
#include <imm.h>
#include <objbase.h>
#include <d2d1_1.h>
#include <d2d1_1helper.h>
#include <d2d1effects.h>
#include <d3d11.h>
#include <dxgi1_2.h>
#include <wincodec.h>

#include <cmath>
#include <cstdlib>
#include <cstring>
#include <string>
#include <vector>

#ifndef DWMWA_USE_IMMERSIVE_DARK_MODE
#define DWMWA_USE_IMMERSIVE_DARK_MODE 20
#endif
#ifndef DWMWA_USE_IMMERSIVE_DARK_MODE_BEFORE_20H1
#define DWMWA_USE_IMMERSIVE_DARK_MODE_BEFORE_20H1 19
#endif
#ifndef VK_PROCESSKEY
#define VK_PROCESSKEY 0xE5
#endif

static const double kPrismWinWheelPixelsPerNotch = 60.0;
static const int32_t kPrismWinMaxConsecutiveDeviceRecoveryFailures = 3;
static const UINT_PTR kPrismWinTimerVsync = 1;
static const UINT_PTR kPrismWinTimerCaretBlink = 2;
static const UINT_PTR kPrismWinTimerSmokeTimeout = 3;

static const wchar_t kPrismWinClassName[] = L"PrismWindowsSpineHostClass";
static ATOM g_prism_wnd_class_atom = 0;
static int32_t g_dpi_awareness_attempted = 0;
static int32_t g_dpi_awareness_enabled = 0;
static volatile LONG g_prism_win_image_live = 0;
static volatile LONG g_prism_win_d2d_bitmap_live = 0;
static volatile LONG g_prism_win_solid_brush_live = 0;
static volatile LONG g_prism_win_swapchain_live = 0;

template <typename T>
static void win_safe_release(T *&ptr) {
  if (ptr != nullptr) {
    ptr->Release();
    ptr = nullptr;
  }
}

enum prism_win_clip_kind {
  PRISM_WIN_CLIP_NONE = 0,
  PRISM_WIN_CLIP_AXIS_ALIGNED = 1,
  PRISM_WIN_CLIP_LAYER = 2
};

struct prism_windows_host {
  uint64_t window_handle;
  int32_t session_closed;
  int32_t session_destroyed;
  int32_t com_initialized;
  int32_t in_programmatic_resize;
  int32_t device_valid;
  HRESULT last_device_hr;
  int32_t defer_frame_commit;
  int32_t async_gpu_flight_mode;
  double logical_width;
  double logical_height;
  double scale_factor;
  int32_t phys_width;
  int32_t phys_height;
  uint8_t bg_r;
  uint8_t bg_g;
  uint8_t bg_b;
  uint8_t bg_a;
  prism_windows_backend_t requested_backend;
  prism_windows_backend_t active_backend;

  /* Win32 headless/offscreen HWND & system cursor */
  HWND hwnd;
  HCURSOR current_hcursor;
  int32_t pending_win32_modifiers;
  int32_t pending_win32_click_count;
  int32_t last_click_button;
  int32_t last_click_count;
  DWORD last_click_time_ms;
  int32_t last_click_phys_x;
  int32_t last_click_phys_y;
  int32_t has_last_click;
  int32_t last_win32_event_rc;
  int32_t mouse_tracking_active;
  int32_t os_capture_active;
  int32_t in_programmatic_release_capture;
  int32_t in_capture_changed;
  int32_t ime_composing;
  int32_t ime_marked_active;
  int32_t in_os_ime_message;
  int32_t ime_context_disabled;
  uint16_t last_focused_editor_key_utf16[PRISM_INTERACTION_KEY_MAX_UTF16];
  int32_t last_focused_editor_key_len;
  int32_t suppress_next_space_char;
  uint16_t pending_high_surrogate;

  /* Injectable thin IMM32 ops table (default: real imm32.lib) & last CANDIDATEFORM */
  prism_win_imm_ops_t imm_ops;
  prism_win_imm_candidate_record_t last_ime_candidate;

  /* Bounded fallback clipboard buffer (used only if OS OpenClipboard fails all retries) */
  uint16_t *fallback_clip_utf16;
  int32_t fallback_clip_len;
  int32_t fallback_clip_cap;

  /* Direct2D / D3D11 (HW or WARP) / WIC persistent backing surface & DXGI Flip-Model swapchain */
  ID2D1Factory1 *d2d_factory;
  ID3D11Device *d3d_device;
  ID3D11DeviceContext *d3d_context;
  ID2D1Device *d2d_device;
  ID2D1DeviceContext *d2d_dc;
  ID2D1DeviceContext *scratch_dc;
  ID2D1SolidColorBrush *solid_brush;
  ID2D1SolidColorBrush *scratch_solid_brush;
  ID3D11Texture2D *backing_tex;
  ID3D11Texture2D *staging_tex;
  ID2D1Bitmap1 *backing_bitmap;
  IDXGISwapChain1 *dxgi_swapchain;
  int32_t dxgi_swapchain_w;
  int32_t dxgi_swapchain_h;
  int32_t dxgi_needs_full_present;

  IWICImagingFactory *wic_factory;
  IWICBitmap *wic_bitmap;
  ID2D1RenderTarget *wic_rt;

  /* Dual-mode onscreen shell, size constraints, VSync coalescing & Win32 message loop state (D-04) */
  prism_windows_window_mode_t window_mode;
  prism_windows_appearance_t appearance;
  int32_t vsync_coalescing;
  double min_logical_width;
  double min_logical_height;
  double max_logical_width;
  double max_logical_height;
  int32_t caret_blink_interval_ms;
  int32_t caret_blink_timer_interval_ms;
  int32_t caret_blink_timer_active;
  int32_t window_has_focus;
  int32_t has_focused_editor;
  int32_t vsync_timer_active;
  int32_t smoke_timeout_timer_active;
  int32_t needs_frame;
  int32_t in_live_resize;
  int32_t in_run_loop;
  int32_t run_loop_shown_once;
  int32_t run_loop_exit_requested;
  int32_t window_close_requested;
  int32_t run_loop_timed_out;
  int32_t smoke_target_frames;
  int32_t run_loop_start_commit_calls;
  int32_t run_loop_start_backing_draws;
  int32_t run_loop_start_blink_ticks;
  int32_t in_device_recovery;
  int32_t consecutive_device_recovery_failures;
  int32_t fail_device_recovery_for_test;

  /* Monotonic millisecond clock, active timer/animation & AltGr suppression state (REQ-04, D-04) */
  int32_t use_clock_override;
  int64_t clock_override_ms;
  uint64_t clock_base_ms;
  int64_t last_synced_clock_ms;
  int32_t has_active_timers;
  int32_t suppress_next_altgr_char;

  /* Four-party shared text pool + DirectWrite shaper */
  prism_text_pool_t text_pool;
  prism_windows_text_engine_t text_engine;

  /* Shared RGBA8 image registry & lazy ID2D1Bitmap cache (M-03) */
  prism_image_pool_t image_pool;
  int32_t image_pool_initialized;
  uint64_t image_device_generation;

  /* Q-06 Windows UIAutomation Server-Side Provider tree */
  prism_windows_a11y_t *a11y;

  /* Q-07 Windows native HMENU/HACCEL & COM IDropTarget */
  prism_windows_menu_t *menu;
  prism_windows_dnd_t *dnd;

  /* Two-phase staged candidate (copied out of borrowed callback bytes, N-02) */
  int32_t has_staged_commit;
  prism_staged_candidate_t staged_commit;
  uint8_t *staged_commit_bytes;
  size_t staged_commit_len;

  /* Queued async GPU flight tickets for deferred IUnknown::Release testing */
  prism_gpu_flight_ticket_t *gpu_flights;
  size_t gpu_flight_count;
  size_t gpu_flight_cap;

  /* Dynamic snapshot of last commit's acquired/retired/drawn IDs (N-03: no fixed 64 cap) */
  int32_t *last_acq_ids;
  int32_t last_acq_count;
  int32_t last_acq_cap;
  int32_t *last_ret_ids;
  int32_t last_ret_count;
  int32_t last_ret_cap;
  int32_t *last_drawn_ids;
  int32_t last_drawn_count;
  int32_t last_drawn_cap;

  /* Cached final diagnostics captured on Close / destroy */
  int32_t has_cached_final_diag;
  prism_session_diagnostics_t cached_final_diag;

  /* System appearance sync & deferred lifecycle state (M-03.2 F-04, M-01 REQ-02) */
  int32_t has_sent_system_dark;
  int32_t last_sent_system_dark;
  int32_t use_system_dark_override;
  int32_t system_dark_override;
  int32_t has_pending_appearance;
  prism_windows_appearance_t pending_appearance;
  int32_t in_lifecycle_drain;
  struct prism_win_deferred_lifecycle_item *lifecycle_queue;
  size_t lifecycle_queue_count;
  size_t lifecycle_queue_cap;

  /* Telemetry */
  prism_windows_host_stats_t stats;
};

enum prism_win_deferred_lifecycle_kind {
  kPrismWinDeferredOpenWindow = 1,
  kPrismWinDeferredRaiseWindow = 2,
  kPrismWinDeferredFocusNativeSlot = 3,
  kPrismWinDeferredSetWindowTitle = 4,
  kPrismWinDeferredCloseWindow = 5
};

struct prism_win_deferred_lifecycle_item {
  int32_t kind;
  int32_t app_kind;
  double width;
  double height;
  uint32_t flags;
  uint64_t spawn_token;
  uint64_t target_window_handle;
  int32_t slot_id;
  wchar_t *title_wide;
  int32_t force_close;
};

static prism_windows_host_t **g_live_win_hosts = nullptr;
static size_t g_live_win_host_count = 0;
static size_t g_live_win_host_cap = 0;

static void win_register_live_host(prism_windows_host_t *host) {
  if (host == nullptr) {
    return;
  }
  for (size_t i = 0; i < g_live_win_host_count; i++) {
    if (g_live_win_hosts[i] == host) {
      return;
    }
  }
  if (g_live_win_host_count == g_live_win_host_cap) {
    size_t next_cap = (g_live_win_host_cap == 0U) ? 8U : (g_live_win_host_cap * 2U);
    prism_windows_host_t **next = static_cast<prism_windows_host_t **>(
        std::realloc(g_live_win_hosts, next_cap * sizeof(prism_windows_host_t *)));
    if (next == nullptr) {
      return;
    }
    g_live_win_hosts = next;
    g_live_win_host_cap = next_cap;
  }
  g_live_win_hosts[g_live_win_host_count++] = host;
}

static void win_unregister_live_host(prism_windows_host_t *host) {
  if (host == nullptr || g_live_win_hosts == nullptr) {
    return;
  }
  for (size_t i = 0; i < g_live_win_host_count; i++) {
    if (g_live_win_hosts[i] == host) {
      if (i + 1U < g_live_win_host_count) {
        g_live_win_hosts[i] = g_live_win_hosts[g_live_win_host_count - 1U];
      }
      g_live_win_host_count -= 1U;
      break;
    }
  }
  if (g_live_win_host_count == 0U) {
    std::free(g_live_win_hosts);
    g_live_win_hosts = nullptr;
    g_live_win_host_cap = 0U;
  }
}

static prism_windows_host_t *win_find_live_host_by_handle(uint64_t handle) {
  if (!prism_window_handle_is_valid(handle) || g_live_win_hosts == nullptr) {
    return nullptr;
  }
  for (size_t i = 0; i < g_live_win_host_count; i++) {
    prism_windows_host_t *h = g_live_win_hosts[i];
    if (h != nullptr && !h->session_closed && !h->session_destroyed &&
        h->window_handle == handle) {
      return h;
    }
  }
  return nullptr;
}

static int32_t win_enqueue_deferred_lifecycle(
    prism_windows_host_t *host,
    const prism_win_deferred_lifecycle_item *item) {
  if (host == nullptr || item == nullptr) {
    return PRISM_ERR_INVALID_ARG;
  }
  if (host->lifecycle_queue_count == host->lifecycle_queue_cap) {
    size_t next_cap = (host->lifecycle_queue_cap == 0U) ? 8U : (host->lifecycle_queue_cap * 2U);
    if (next_cap < host->lifecycle_queue_cap) {
      return PRISM_ERR_OUT_OF_MEMORY;
    }
    prism_win_deferred_lifecycle_item *next = static_cast<prism_win_deferred_lifecycle_item *>(
        std::realloc(
            host->lifecycle_queue,
            next_cap * sizeof(prism_win_deferred_lifecycle_item)));
    if (next == nullptr) {
      return PRISM_ERR_OUT_OF_MEMORY;
    }
    host->lifecycle_queue = next;
    host->lifecycle_queue_cap = next_cap;
  }
  host->lifecycle_queue[host->lifecycle_queue_count++] = *item;
  return PRISM_OK;
}

static int32_t win_handle_live_size_or_scale_change(
    prism_windows_host_t *host,
    double new_w,
    double new_h,
    double new_scale);

static void win_sync_post_dispatch_state(
    prism_windows_host_t *host,
    int32_t is_direct_ime_event);
static void win_update_ime_candidate_window(prism_windows_host_t *host);
static int32_t win_dispatch_input_event(
    prism_windows_host_t *host,
    const prism_host_event_t *event);
static int32_t win_blit_backing_to_hdc(prism_windows_host_t *host, HDC hdc);
static int32_t win_present_onscreen(
    prism_windows_host_t *host,
    const prism_frame_commit_view_t *commit);
static void win_release_dxgi_swapchain(prism_windows_host_t *host);
static void win_create_dxgi_swapchain(prism_windows_host_t *host);
static void win_resize_dxgi_swapchain(prism_windows_host_t *host, int32_t pw, int32_t ph);
static void win_sync_caret_blink_timer(prism_windows_host_t *host);
static void win_sync_ime_context(prism_windows_host_t *host);
static void win_reset_focused_editor_tracking(prism_windows_host_t *host);
static int32_t win_is_ime_event_tag(int32_t tag);
static void win_apply_focused_editor_state(
    prism_windows_host_t *host,
    const prism_interaction_state_t *ist,
    int32_t is_direct_ime_event);
static void win_sync_focused_editor_and_blink(prism_windows_host_t *host);
static int32_t win_apply_window_title_wide(
    prism_windows_host_t *host,
    const wchar_t *title_w);
static int64_t win_current_clock_ms(const prism_windows_host_t *host);
static int32_t win_sync_clock_now(prism_windows_host_t *host);
static void win_refresh_active_timers(prism_windows_host_t *host);
static int32_t win_smoke_expects_blink(const prism_windows_host_t *host);
static void win_sync_vsync_timer(prism_windows_host_t *host);
static int32_t win_tick_vsync_with_recovery(
    prism_windows_host_t *host,
    int32_t *out_rendered);
static void win_kill_run_loop_timers(prism_windows_host_t *host, int32_t include_blink);
static void win_stop_run_loop(prism_windows_host_t *host);
static void win_check_smoke_exit(prism_windows_host_t *host);
static void win_run_loop_vsync_step(prism_windows_host_t *host);
static void win_apply_appearance(
    prism_windows_host_t *host,
    prism_windows_appearance_t appearance);
static void win_sync_system_appearance(prism_windows_host_t *host);
static void win_drain_pending_lifecycle(prism_windows_host_t *host);
static void teardown_graphics_device_and_backing(prism_windows_host_t *host);

struct PrismWinOsImeMessageGuard {
  prism_windows_host_t *host;
  explicit PrismWinOsImeMessageGuard(prism_windows_host_t *h) : host(h) {
    if (host != nullptr) {
      host->in_os_ime_message += 1;
    }
  }
  ~PrismWinOsImeMessageGuard() {
    if (host != nullptr) {
      host->in_os_ime_message -= 1;
    }
  }
  PrismWinOsImeMessageGuard(const PrismWinOsImeMessageGuard &) = delete;
  PrismWinOsImeMessageGuard &operator=(const PrismWinOsImeMessageGuard &) = delete;
};

static void sanitize_win_constraints(
    double min_w,
    double min_h,
    double max_w,
    double max_h,
    double *out_min_w,
    double *out_min_h,
    double *out_max_w,
    double *out_max_h) {
  double mnw = (std::isfinite(min_w) && min_w > 0.0) ? min_w : 1.0;
  double mnh = (std::isfinite(min_h) && min_h > 0.0) ? min_h : 1.0;
  double mxw = (std::isfinite(max_w) && max_w > 0.0) ? max_w : 16384.0;
  double mxh = (std::isfinite(max_h) && max_h > 0.0) ? max_h : 16384.0;
  if (mnw < 1.0) mnw = 1.0;
  if (mnw > 16384.0) mnw = 16384.0;
  if (mnh < 1.0) mnh = 1.0;
  if (mnh > 16384.0) mnh = 16384.0;
  if (mxw < 1.0) mxw = 1.0;
  if (mxw > 16384.0) mxw = 16384.0;
  if (mxh < 1.0) mxh = 1.0;
  if (mxh > 16384.0) mxh = 16384.0;
  if (mxw < mnw) mxw = mnw;
  if (mxh < mnh) mxh = mnh;
  *out_min_w = mnw;
  *out_min_h = mnh;
  *out_max_w = mxw;
  *out_max_h = mxh;
}

static bool win_utf8_to_wide(const char *utf8, std::wstring *out_wide) {
  if (out_wide == nullptr || utf8 == nullptr) {
    return false;
  }
  out_wide->clear();
  if (utf8[0] == '\0') {
    return true;
  }
  int needed = MultiByteToWideChar(CP_UTF8, MB_ERR_INVALID_CHARS, utf8, -1, nullptr, 0);
  if (needed <= 0) {
    return false;
  }
  std::wstring buf(static_cast<size_t>(needed), L'\0');
  int written = MultiByteToWideChar(CP_UTF8, MB_ERR_INVALID_CHARS, utf8, -1, &buf[0], needed);
  if (written <= 0) {
    return false;
  }
  if (!buf.empty() && buf.back() == L'\0') {
    buf.pop_back();
  }
  *out_wide = std::move(buf);
  return true;
}

static bool win_wide_to_utf8(const wchar_t *wide, int wide_len, std::string *out_utf8) {
  if (out_utf8 == nullptr) {
    return false;
  }
  out_utf8->clear();
  if (wide == nullptr || wide_len <= 0) {
    return true;
  }
  int needed = WideCharToMultiByte(
      CP_UTF8, 0, wide, wide_len, nullptr, 0, nullptr, nullptr);
  if (needed <= 0) {
    return false;
  }
  std::string buf(static_cast<size_t>(needed), '\0');
  int written = WideCharToMultiByte(
      CP_UTF8, 0, wide, wide_len, &buf[0], needed, nullptr, nullptr);
  if (written <= 0) {
    return false;
  }
  *out_utf8 = std::move(buf);
  return true;
}

static int win_ensure_i32_cap(int32_t **buf, int32_t *cap, int32_t needed) {
  if (needed <= *cap) {
    return 1;
  }
  int32_t next_cap = (*cap > 0) ? *cap : 64;
  while (next_cap < needed) {
    if (next_cap > 1073741823) {
      next_cap = needed;
      break;
    }
    next_cap *= 2;
  }
  int32_t *next = static_cast<int32_t *>(
      std::realloc(*buf, static_cast<size_t>(next_cap) * sizeof(int32_t)));
  if (next == nullptr) {
    return 0;
  }
  *buf = next;
  *cap = next_cap;
  return 1;
}

/* ---- Default production IMM32 thin-layer bindings (imm32.lib, D-06) ---- */

static HIMC win_default_imm_get_context(void *user_data, HWND hwnd) {
  (void)user_data;
  return ImmGetContext(hwnd);
}

static BOOL win_default_imm_release_context(void *user_data, HWND hwnd, HIMC himc) {
  (void)user_data;
  return ImmReleaseContext(hwnd, himc);
}

static LONG win_default_imm_get_composition_string(
    void *user_data,
    HIMC himc,
    DWORD index,
    LPVOID buf,
    DWORD buf_len) {
  (void)user_data;
  return ImmGetCompositionStringW(himc, index, buf, buf_len);
}

static BOOL win_default_imm_set_candidate_window(
    void *user_data,
    HIMC himc,
    LPCANDIDATEFORM candidate) {
  (void)user_data;
  return ImmSetCandidateWindow(himc, candidate);
}

static BOOL win_default_imm_associate_context_ex(
    void *user_data,
    HWND hwnd,
    HIMC himc,
    DWORD flags) {
  (void)user_data;
  return ImmAssociateContextEx(hwnd, himc, flags);
}

static BOOL win_default_imm_notify_ime(
    void *user_data,
    HIMC himc,
    DWORD action,
    DWORD index,
    DWORD value) {
  (void)user_data;
  return ImmNotifyIME(himc, action, index, value);
}

static void win_reset_default_imm_ops(prism_windows_host_t *host) {
  if (host == nullptr) {
    return;
  }
  host->imm_ops.user_data = nullptr;
  host->imm_ops.get_context = win_default_imm_get_context;
  host->imm_ops.release_context = win_default_imm_release_context;
  host->imm_ops.get_composition_string = win_default_imm_get_composition_string;
  host->imm_ops.set_candidate_window = win_default_imm_set_candidate_window;
  host->imm_ops.associate_context_ex = win_default_imm_associate_context_ex;
  host->imm_ops.notify_ime = win_default_imm_notify_ime;
}

/* ---- Per-Monitor DPI v2 process setup (D-06) ---- */

static void ensure_per_monitor_dpi_awareness_v2(void) {
  if (g_dpi_awareness_attempted) {
    return;
  }
  g_dpi_awareness_attempted = 1;
  BOOL ok = SetProcessDpiAwarenessContext(DPI_AWARENESS_CONTEXT_PER_MONITOR_AWARE_V2);
  if (ok) {
    g_dpi_awareness_enabled = 1;
  } else {
    DWORD err = GetLastError();
    if (err == ERROR_ACCESS_DENIED) {
      g_dpi_awareness_enabled = 1;
    }
  }
}

/* ---- Win32 cursor mapping & WndProc ---- */

static HCURSOR hcursor_for_kind(int32_t cursor_kind) {
  LPCWSTR res = IDC_ARROW;
  switch (cursor_kind) {
    case PRISM_CURSOR_POINTING_HAND:
      res = IDC_HAND;
      break;
    case PRISM_CURSOR_IBEAM:
      res = IDC_IBEAM;
      break;
    case PRISM_CURSOR_RESIZE_EW:
      res = IDC_SIZEWE;
      break;
    case PRISM_CURSOR_RESIZE_NS:
      res = IDC_SIZENS;
      break;
    case PRISM_CURSOR_ARROW:
    default:
      res = IDC_ARROW;
      break;
  }
  return LoadCursorW(nullptr, res);
}

static int32_t modifiers_from_win32_wparam(WPARAM wparam, int32_t extra_mods) {
  int32_t mods = extra_mods & PRISM_MODIFIERS_VALID_MASK;
  if ((wparam & MK_SHIFT) != 0) mods |= PRISM_MODIFIER_SHIFT;
  if ((wparam & MK_CONTROL) != 0) mods |= PRISM_MODIFIER_CTRL;
  return mods;
}

static WPARAM win32_wparam_from_modifiers(int32_t modifiers) {
  WPARAM wp = 0;
  if ((modifiers & PRISM_MODIFIER_SHIFT) != 0) wp |= MK_SHIFT;
  if ((modifiers & PRISM_MODIFIER_CTRL) != 0) wp |= MK_CONTROL;
  return wp;
}

static int32_t win_query_key_modifiers(const prism_windows_host_t *host) {
  int32_t mods = (host != nullptr) ? (host->pending_win32_modifiers & PRISM_MODIFIERS_VALID_MASK) : 0;
  if ((GetKeyState(VK_SHIFT) & 0x8000) != 0) mods |= PRISM_MODIFIER_SHIFT;
  if ((GetKeyState(VK_CONTROL) & 0x8000) != 0) mods |= PRISM_MODIFIER_CTRL;
  if ((GetKeyState(VK_MENU) & 0x8000) != 0) mods |= PRISM_MODIFIER_ALT;
  if (((GetKeyState(VK_LWIN) | GetKeyState(VK_RWIN)) & 0x8000) != 0) mods |= PRISM_MODIFIER_META;
  return mods;
}

static void win_map_vk_to_key_code(
    WPARAM vk,
    int32_t *out_tag,
    int32_t *out_arg) {
  switch (vk) {
    case VK_TAB: *out_tag = PRISM_KEY_CODE_TAB; *out_arg = 0; return;
    case VK_RETURN: *out_tag = PRISM_KEY_CODE_ENTER; *out_arg = 0; return;
    case VK_ESCAPE: *out_tag = PRISM_KEY_CODE_ESCAPE; *out_arg = 0; return;
    case VK_SPACE: *out_tag = PRISM_KEY_CODE_SPACE; *out_arg = 0; return;
    case VK_BACK: *out_tag = PRISM_KEY_CODE_BACKSPACE; *out_arg = 0; return;
    case VK_DELETE: *out_tag = PRISM_KEY_CODE_DELETE; *out_arg = 0; return;
    case VK_UP: *out_tag = PRISM_KEY_CODE_ARROW_UP; *out_arg = 0; return;
    case VK_DOWN: *out_tag = PRISM_KEY_CODE_ARROW_DOWN; *out_arg = 0; return;
    case VK_LEFT: *out_tag = PRISM_KEY_CODE_ARROW_LEFT; *out_arg = 0; return;
    case VK_RIGHT: *out_tag = PRISM_KEY_CODE_ARROW_RIGHT; *out_arg = 0; return;
    case VK_HOME: *out_tag = PRISM_KEY_CODE_HOME; *out_arg = 0; return;
    case VK_END: *out_tag = PRISM_KEY_CODE_END; *out_arg = 0; return;
    case VK_PRIOR: *out_tag = PRISM_KEY_CODE_PAGE_UP; *out_arg = 0; return;
    case VK_NEXT: *out_tag = PRISM_KEY_CODE_PAGE_DOWN; *out_arg = 0; return;
    case VK_OEM_MINUS: *out_tag = PRISM_KEY_CODE_CHAR; *out_arg = '-'; return;
    case VK_OEM_PLUS: *out_tag = PRISM_KEY_CODE_CHAR; *out_arg = '='; return;
    case VK_OEM_4: *out_tag = PRISM_KEY_CODE_CHAR; *out_arg = '['; return;
    case VK_OEM_6: *out_tag = PRISM_KEY_CODE_CHAR; *out_arg = ']'; return;
    case VK_OEM_COMMA: *out_tag = PRISM_KEY_CODE_CHAR; *out_arg = ','; return;
    case VK_OEM_PERIOD: *out_tag = PRISM_KEY_CODE_CHAR; *out_arg = '.'; return;
    case VK_OEM_2: *out_tag = PRISM_KEY_CODE_CHAR; *out_arg = '/'; return;
    case VK_OEM_1: *out_tag = PRISM_KEY_CODE_CHAR; *out_arg = ';'; return;
    case VK_OEM_7: *out_tag = PRISM_KEY_CODE_CHAR; *out_arg = '\''; return;
    case VK_OEM_5: *out_tag = PRISM_KEY_CODE_CHAR; *out_arg = '\\'; return;
    case VK_OEM_3: *out_tag = PRISM_KEY_CODE_CHAR; *out_arg = '`'; return;
    default: break;
  }
  if (vk >= VK_F1 && vk <= VK_F24) {
    *out_tag = PRISM_KEY_CODE_F;
    *out_arg = static_cast<int32_t>(vk - VK_F1 + 1);
    return;
  }
  if (vk >= static_cast<WPARAM>('A') && vk <= static_cast<WPARAM>('Z')) {
    *out_tag = PRISM_KEY_CODE_CHAR;
    *out_arg = static_cast<int32_t>(vk - static_cast<WPARAM>('A') + static_cast<WPARAM>('a'));
    return;
  }
  if (vk >= static_cast<WPARAM>('0') && vk <= static_cast<WPARAM>('9')) {
    *out_tag = PRISM_KEY_CODE_CHAR;
    *out_arg = static_cast<int32_t>(vk);
    return;
  }
  *out_tag = PRISM_KEY_CODE_NAMED;
  *out_arg = 0;
}

enum PrismWindowsStandardEditShortcutKind {
  kPrismWinEditShortcutNone = 0,
  kPrismWinEditShortcutReadOnlyAllowed = 1, /* Ctrl+A, Ctrl+C */
  kPrismWinEditShortcutMutating = 2         /* Ctrl+X, Ctrl+V, Ctrl+Z, Ctrl+Shift+Z, Ctrl+Y */
};

static PrismWindowsStandardEditShortcutKind win_classify_standard_edit_shortcut(
    uint32_t vk,
    int32_t modifiers) {
  if ((modifiers & PRISM_MODIFIER_CTRL) == 0 ||
      (modifiers & (PRISM_MODIFIER_ALT | PRISM_MODIFIER_META)) != 0) {
    return kPrismWinEditShortcutNone;
  }
  const int32_t has_shift = ((modifiers & PRISM_MODIFIER_SHIFT) != 0) ? 1 : 0;
  if (has_shift) {
    return (vk == static_cast<uint32_t>('Z')) ? kPrismWinEditShortcutMutating
                                              : kPrismWinEditShortcutNone;
  }
  switch (vk) {
    case 'A':
    case 'C':
      return kPrismWinEditShortcutReadOnlyAllowed;
    case 'V':
    case 'X':
    case 'Z':
    case 'Y':
      return kPrismWinEditShortcutMutating;
    default:
      return kPrismWinEditShortcutNone;
  }
}

int32_t prism_windows_is_standard_edit_shortcut(uint32_t vk, int32_t modifiers) {
  return (win_classify_standard_edit_shortcut(vk, modifiers) != kPrismWinEditShortcutNone) ? 1 : 0;
}

int32_t prism_windows_host_should_route_standard_edit_shortcut(
    const prism_windows_host_t *host,
    uint32_t vk,
    int32_t modifiers) {
  if (host == nullptr || host->session_closed || host->session_destroyed ||
      host->window_handle == PRISM_INVALID_WINDOW_HANDLE) {
    return 0;
  }
  PrismWindowsStandardEditShortcutKind kind =
      win_classify_standard_edit_shortcut(vk, modifiers);
  if (kind == kPrismWinEditShortcutNone) {
    return 0;
  }
  prism_interaction_state_t ist;
  std::memset(&ist, 0, sizeof(ist));
  if (prism_bridge_window_query_interaction_state(host->window_handle, &ist) != PRISM_OK) {
    return 0;
  }
  if (kind == kPrismWinEditShortcutReadOnlyAllowed) {
    return (ist.has_focused_editor != 0 || ist.has_focused_readonly_editor != 0) ? 1 : 0;
  }
  return (ist.has_focused_editor != 0) ? 1 : 0;
}

void prism_windows_host_note_editor_priority_shortcut(prism_windows_host_t *host) {
  if (host != nullptr) {
    host->stats.editor_priority_shortcuts_handled += 1;
  }
}

static void win_update_ime_candidate_window_with_state(
    prism_windows_host_t *host,
    const prism_interaction_state_t *ist) {
  if (host == nullptr || host->hwnd == nullptr || ist == nullptr) {
    return;
  }
  if (!ist->ime_candidate_valid) {
    return;
  }
  double x = ist->ime_candidate_rect.x;
  double y = ist->ime_candidate_rect.y;
  double w = ist->ime_candidate_rect.width;
  double h = ist->ime_candidate_rect.height;
  if (!std::isfinite(x) || !std::isfinite(y) || !std::isfinite(w) || !std::isfinite(h)) {
    return;
  }
  double scale = (host->scale_factor > 0.0) ? host->scale_factor : 1.0;
  LONG px_x = static_cast<LONG>(std::llround(x * scale));
  LONG px_y = static_cast<LONG>(std::llround(y * scale));
  LONG px_r = static_cast<LONG>(std::llround((x + w) * scale));
  LONG px_b = static_cast<LONG>(std::llround((y + h) * scale));

  CANDIDATEFORM cf = {};
  cf.dwIndex = 0;
  cf.dwStyle = CFS_EXCLUDE;
  cf.ptCurrentPos.x = px_x;
  cf.ptCurrentPos.y = px_b;
  cf.rcArea.left = px_x;
  cf.rcArea.top = px_y;
  cf.rcArea.right = px_r;
  cf.rcArea.bottom = px_b;

  if (host->imm_ops.get_context == nullptr ||
      host->imm_ops.set_candidate_window == nullptr ||
      host->imm_ops.release_context == nullptr) {
    return;
  }
  HIMC himc = host->imm_ops.get_context(host->imm_ops.user_data, host->hwnd);
  if (himc != nullptr) {
    BOOL ok = host->imm_ops.set_candidate_window(host->imm_ops.user_data, himc, &cf);
    (void)host->imm_ops.release_context(host->imm_ops.user_data, host->hwnd, himc);
    if (ok) {
      host->last_ime_candidate.valid = 1;
      host->last_ime_candidate.index = static_cast<int32_t>(cf.dwIndex);
      host->last_ime_candidate.style = static_cast<int32_t>(cf.dwStyle);
      host->last_ime_candidate.pt_x = static_cast<int32_t>(cf.ptCurrentPos.x);
      host->last_ime_candidate.pt_y = static_cast<int32_t>(cf.ptCurrentPos.y);
      host->last_ime_candidate.rc_left = static_cast<int32_t>(cf.rcArea.left);
      host->last_ime_candidate.rc_top = static_cast<int32_t>(cf.rcArea.top);
      host->last_ime_candidate.rc_right = static_cast<int32_t>(cf.rcArea.right);
      host->last_ime_candidate.rc_bottom = static_cast<int32_t>(cf.rcArea.bottom);
      host->stats.ime_candidate_updates += 1;
    }
  }
}

static void win_update_ime_candidate_window(prism_windows_host_t *host) {
  if (host == nullptr || host->session_closed || host->session_destroyed ||
      host->window_handle == PRISM_INVALID_WINDOW_HANDLE) {
    return;
  }
  prism_interaction_state_t ist;
  std::memset(&ist, 0, sizeof(ist));
  if (prism_bridge_window_query_interaction_state(host->window_handle, &ist) == PRISM_OK) {
    win_update_ime_candidate_window_with_state(host, &ist);
  }
}

static int32_t win_read_imm_utf16_string(
    prism_windows_host_t *host,
    HIMC himc,
    DWORD index,
    std::vector<uint16_t> &out_units,
    int32_t *out_has_data) {
  out_units.clear();
  *out_has_data = 0;
  if (host == nullptr || himc == nullptr || host->imm_ops.get_composition_string == nullptr) {
    return PRISM_ERR_INVALID_ARG;
  }
  LONG byte_len = host->imm_ops.get_composition_string(
      host->imm_ops.user_data, himc, index, nullptr, 0);
  if (byte_len < 0) {
    return PRISM_OK;
  }
  *out_has_data = 1;
  if (byte_len == 0) {
    return PRISM_OK;
  }
  int32_t unit_len = static_cast<int32_t>(byte_len / 2);
  if (unit_len <= 0 || unit_len > PRISM_HOST_EVENT_MAX_UTF16_LEN) {
    return PRISM_ERR_LENGTH_MISMATCH;
  }
  out_units.resize(static_cast<size_t>(unit_len), 0);
  LONG copied = host->imm_ops.get_composition_string(
      host->imm_ops.user_data,
      himc,
      index,
      out_units.data(),
      static_cast<DWORD>(unit_len * 2));
  if (copied < 0) {
    out_units.clear();
    *out_has_data = 0;
    return PRISM_OK;
  }
  int32_t actual_units = static_cast<int32_t>(copied / 2);
  if (actual_units < unit_len) {
    out_units.resize(static_cast<size_t>(actual_units));
  }
  return PRISM_OK;
}

static void get_hwnd_nonclient_delta(HWND hwnd, int *out_nc_w, int *out_nc_h) {
  RECT win_rc = {};
  RECT cli_rc = {};
  if (hwnd != nullptr && GetWindowRect(hwnd, &win_rc) && GetClientRect(hwnd, &cli_rc)) {
    int nc_w = static_cast<int>((win_rc.right - win_rc.left) - (cli_rc.right - cli_rc.left));
    int nc_h = static_cast<int>((win_rc.bottom - win_rc.top) - (cli_rc.bottom - cli_rc.top));
    if (nc_w < 0) nc_w = 0;
    if (nc_h < 0) nc_h = 0;
    *out_nc_w = nc_w;
    *out_nc_h = nc_h;
    return;
  }
  RECT r = {0, 0, 100, 100};
  DWORD style = (hwnd != nullptr) ? static_cast<DWORD>(GetWindowLongPtrW(hwnd, GWL_STYLE))
                                  : WS_OVERLAPPEDWINDOW;
  DWORD ex_style = (hwnd != nullptr) ? static_cast<DWORD>(GetWindowLongPtrW(hwnd, GWL_EXSTYLE)) : 0;
  BOOL has_menu = (hwnd != nullptr && GetMenu(hwnd) != nullptr) ? TRUE : FALSE;
  UINT dpi = (hwnd != nullptr) ? GetDpiForWindow(hwnd) : 96;
  if (dpi == 0) dpi = 96;
  if (!AdjustWindowRectExForDpi(&r, style, has_menu, ex_style, dpi)) {
    (void)AdjustWindowRectEx(&r, style, has_menu, ex_style);
  }
  *out_nc_w = static_cast<int>((r.right - r.left) - 100);
  *out_nc_h = static_cast<int>((r.bottom - r.top) - 100);
}

static void win_compute_track_limits_px(
    const prism_windows_host_t *host,
    HWND hwnd,
    int *out_min_w,
    int *out_min_h,
    int *out_max_w,
    int *out_max_h) {
  double scale = (host != nullptr && host->scale_factor > 0.0) ? host->scale_factor : 1.0;
  int nc_w = 0;
  int nc_h = 0;
  get_hwnd_nonclient_delta(hwnd, &nc_w, &nc_h);
  double min_lw = (host != nullptr && host->min_logical_width > 0.0) ? host->min_logical_width : 1.0;
  double min_lh = (host != nullptr && host->min_logical_height > 0.0) ? host->min_logical_height : 1.0;
  double max_lw = (host != nullptr && host->max_logical_width > 0.0) ? host->max_logical_width : 16384.0;
  double max_lh = (host != nullptr && host->max_logical_height > 0.0) ? host->max_logical_height : 16384.0;
  if (max_lw < min_lw) max_lw = min_lw;
  if (max_lh < min_lh) max_lh = min_lh;
  int min_pw = static_cast<int>(std::ceil(min_lw * scale)) + nc_w;
  int min_ph = static_cast<int>(std::ceil(min_lh * scale)) + nc_h;
  int max_pw = static_cast<int>(std::ceil(max_lw * scale)) + nc_w;
  int max_ph = static_cast<int>(std::ceil(max_lh * scale)) + nc_h;
  if (min_pw < 1) min_pw = 1;
  if (min_ph < 1) min_ph = 1;
  if (max_pw < min_pw) max_pw = min_pw;
  if (max_ph < min_ph) max_ph = min_ph;
  *out_min_w = min_pw;
  *out_min_h = min_ph;
  *out_max_w = max_pw;
  *out_max_h = max_ph;
}

static void win_reset_click_tracking(prism_windows_host_t *host) {
  if (host == nullptr) {
    return;
  }
  host->has_last_click = 0;
  host->last_click_button = 0;
  host->last_click_count = 0;
  host->last_click_time_ms = 0;
  host->last_click_phys_x = 0;
  host->last_click_phys_y = 0;
}

static int32_t win_resolve_down_click_count(
    prism_windows_host_t *host,
    int32_t button,
    int32_t phys_x,
    int32_t phys_y,
    int32_t is_dblclk) {
  if (host == nullptr) {
    return is_dblclk ? 2 : 1;
  }
  if (host->pending_win32_click_count > 0) {
    /* Preserve legacy test helper override without polluting real multi-click state. */
    win_reset_click_tracking(host);
    return host->pending_win32_click_count;
  }
  DWORD now = static_cast<DWORD>(GetMessageTime());
  UINT dbl_ms = GetDoubleClickTime();
  int cx = GetSystemMetrics(SM_CXDOUBLECLK);
  int cy = GetSystemMetrics(SM_CYDOUBLECLK);
  int half_cx = (cx > 0) ? (cx / 2) : 2;
  int half_cy = (cy > 0) ? (cy / 2) : 2;

  int32_t clicks = 1;
  if (host->has_last_click && host->last_click_button == button) {
    DWORD dt = static_cast<DWORD>(now - host->last_click_time_ms);
    int dx = std::abs(static_cast<int>(phys_x - host->last_click_phys_x));
    int dy = std::abs(static_cast<int>(phys_y - host->last_click_phys_y));
    if (dt <= static_cast<DWORD>(dbl_ms) && dx <= half_cx && dy <= half_cy) {
      clicks = host->last_click_count + 1;
    }
  }
  if (is_dblclk && clicks < 2) {
    clicks = 2;
  }
  host->has_last_click = 1;
  host->last_click_button = button;
  host->last_click_count = clicks;
  host->last_click_time_ms = now;
  host->last_click_phys_x = phys_x;
  host->last_click_phys_y = phys_y;
  return clicks;
}

static int32_t win_resolve_up_click_count(
    prism_windows_host_t *host,
    int32_t button) {
  if (host == nullptr) {
    return 1;
  }
  if (host->pending_win32_click_count > 0) {
    return host->pending_win32_click_count;
  }
  if (host->has_last_click && host->last_click_button == button &&
      host->last_click_count > 0) {
    return host->last_click_count;
  }
  return 1;
}

static LRESULT CALLBACK prism_win_wndproc(
    HWND hwnd,
    UINT msg,
    WPARAM wparam,
    LPARAM lparam) {
  if (msg == WM_NCCREATE) {
    const CREATESTRUCTW *cs = reinterpret_cast<const CREATESTRUCTW *>(lparam);
    if (cs != nullptr && cs->lpCreateParams != nullptr) {
      SetWindowLongPtrW(
          hwnd,
          GWLP_USERDATA,
          reinterpret_cast<LONG_PTR>(cs->lpCreateParams));
    }
    return DefWindowProcW(hwnd, msg, wparam, lparam);
  }

  if (msg == WM_GETMINMAXINFO) {
    MINMAXINFO *mmi = reinterpret_cast<MINMAXINFO *>(lparam);
    /* N-03: WM_GETMINMAXINFO fires before WM_NCCREATE while GWLP_USERDATA is still NULL. */
    prism_windows_host_t *mmi_host =
        reinterpret_cast<prism_windows_host_t *>(GetWindowLongPtrW(hwnd, GWLP_USERDATA));
    if (mmi != nullptr) {
      if (mmi_host != nullptr) {
        mmi_host->stats.wm_getminmaxinfo_count += 1;
        int min_pw = 1;
        int min_ph = 1;
        int max_pw = 16384;
        int max_ph = 16384;
        win_compute_track_limits_px(mmi_host, hwnd, &min_pw, &min_ph, &max_pw, &max_ph);
        mmi->ptMinTrackSize.x = min_pw;
        mmi->ptMinTrackSize.y = min_ph;
        mmi->ptMaxTrackSize.x = max_pw;
        mmi->ptMaxTrackSize.y = max_ph;
      } else {
        mmi->ptMinTrackSize.x = 1;
        mmi->ptMinTrackSize.y = 1;
        mmi->ptMaxTrackSize.x = 16384;
        mmi->ptMaxTrackSize.y = 16384;
      }
    }
    return 0;
  }

  prism_windows_host_t *host =
      reinterpret_cast<prism_windows_host_t *>(GetWindowLongPtrW(hwnd, GWLP_USERDATA));
  if (host == nullptr) {
    return DefWindowProcW(hwnd, msg, wparam, lparam);
  }

  switch (msg) {
    case WM_CLOSE:
      host->window_close_requested = 1;
      host->stats.window_close_requested = 1;
      win_kill_run_loop_timers(host, 1);
      if (host->in_run_loop) {
        win_stop_run_loop(host);
      }
      return 0;

    case WM_SETTINGCHANGE: {
      const wchar_t *section = reinterpret_cast<const wchar_t *>(lparam);
      int match_immersive = 0;
      if (section == nullptr) {
        match_immersive = 1;
      } else {
        static const char kImmersive[] = "ImmersiveColorSet";
        size_t i = 0;
        match_immersive = 1;
        for (; kImmersive[i] != '\0'; i++) {
          wchar_t wc = section[i];
          if (wc == L'\0') {
            match_immersive = 0;
            break;
          }
          wchar_t lo_w = (wc >= L'A' && wc <= L'Z') ? static_cast<wchar_t>(wc + 32) : wc;
          char c = kImmersive[i];
          wchar_t lo_c = (c >= 'A' && c <= 'Z')
                             ? static_cast<wchar_t>(c + 32)
                             : static_cast<wchar_t>(c);
          if (lo_w != lo_c) {
            match_immersive = 0;
            break;
          }
        }
        if (match_immersive && section[i] != L'\0') {
          match_immersive = 0;
        }
      }
      if (match_immersive) {
        host->stats.wm_settingchange_count += 1;
        if (!host->session_closed && !host->session_destroyed &&
            host->window_handle != PRISM_INVALID_WINDOW_HANDLE) {
          if (host->appearance == PRISM_WINDOWS_APPEARANCE_SYSTEM) {
            win_apply_appearance(host, PRISM_WINDOWS_APPEARANCE_SYSTEM);
          }
          win_sync_system_appearance(host);
        }
      }
      return 0;
    }

    case WM_ERASEBKGND:
      if (host->window_mode == PRISM_WINDOWS_WINDOW_MODE_ONSCREEN) {
        return 1;
      }
      break;

    case WM_PAINT: {
      host->stats.wm_paint_count += 1;
      PAINTSTRUCT ps = {};
      HDC hdc = BeginPaint(hwnd, &ps);
      if (hdc != nullptr && host->window_mode == PRISM_WINDOWS_WINDOW_MODE_ONSCREEN &&
          host->dxgi_swapchain == nullptr && host->device_valid) {
        (void)win_blit_backing_to_hdc(host, hdc);
      }
      EndPaint(hwnd, &ps);
      return 0;
    }

    case WM_TIMER:
      if (wparam == kPrismWinTimerVsync) {
        host->stats.vsync_timer_ticks += 1;
        win_run_loop_vsync_step(host);
        return 0;
      }
      if (wparam == kPrismWinTimerCaretBlink) {
        if (!host->session_closed && !host->session_destroyed &&
            host->window_handle != PRISM_INVALID_WINDOW_HANDLE) {
          if (!host->window_has_focus || !host->has_focused_editor ||
              host->caret_blink_interval_ms <= 0) {
            win_sync_caret_blink_timer(host);
            return 0;
          }
          prism_interaction_state_t ist;
          std::memset(&ist, 0, sizeof(ist));
          if (prism_bridge_window_query_interaction_state(host->window_handle, &ist) == PRISM_OK) {
            win_apply_focused_editor_state(host, &ist, 0);
            if (!host->has_focused_editor) {
              win_sync_caret_blink_timer(host);
              win_sync_ime_context(host);
              return 0;
            }
          }
          host->stats.caret_blink_ticks += 1;
          prism_host_event_t ev = prism_event_caret_blink_tick();
          host->last_win32_event_rc = win_dispatch_input_event(host, &ev);
          win_check_smoke_exit(host);
        }
        return 0;
      }
      if (wparam == kPrismWinTimerSmokeTimeout) {
        host->run_loop_timed_out = 1;
        host->stats.run_loop_timed_out = 1;
        win_stop_run_loop(host);
        return 0;
      }
      break;

    case WM_GETOBJECT:
      if (static_cast<long>(lparam) == static_cast<long>(UiaRootObjectId) &&
          host->a11y != nullptr && !host->session_closed && !host->session_destroyed) {
        int32_t prev_getobj = prism_windows_a11y_get_stats(host->a11y).wm_getobject_count;
        LRESULT uia_lr = prism_windows_a11y_handle_wm_getobject(host->a11y, hwnd, wparam, lparam);
        if (prism_windows_a11y_get_stats(host->a11y).wm_getobject_count > prev_getobj) {
          return uia_lr;
        }
      }
      break;

    case WM_COMMAND:
      if (lparam == 0 && host->menu != nullptr) {
        int32_t cmd_id = static_cast<int32_t>(LOWORD(wparam));
        int32_t source = (HIWORD(wparam) == 1)
                             ? PRISM_MENU_COMMAND_SOURCE_ACCELERATOR
                             : PRISM_MENU_COMMAND_SOURCE_MENU;
        int32_t handled = 0;
        host->last_win32_event_rc =
            prism_windows_menu_handle_wm_command(host->menu, cmd_id, source, &handled);
        if (handled) {
          return 0;
        }
      }
      break;

    case WM_SETCURSOR:
      if (LOWORD(lparam) == HTCLIENT && host->current_hcursor != nullptr) {
        SetCursor(host->current_hcursor);
        host->stats.wm_setcursor_handled += 1;
        return TRUE;
      }
      break;

    case WM_ENTERSIZEMOVE:
      host->in_live_resize = 1;
      host->stats.wm_entersizemove_count += 1;
      return 0;

    case WM_EXITSIZEMOVE:
      host->in_live_resize = 0;
      host->stats.wm_exitsizemove_count += 1;
      return 0;

    case WM_SIZING: {
      host->stats.wm_sizing_count += 1;
      RECT *r = reinterpret_cast<RECT *>(lparam);
      if (r != nullptr) {
        int min_pw = 1;
        int min_ph = 1;
        int max_pw = 16384;
        int max_ph = 16384;
        win_compute_track_limits_px(host, hwnd, &min_pw, &min_ph, &max_pw, &max_ph);
        int cur_w = static_cast<int>(r->right - r->left);
        int cur_h = static_cast<int>(r->bottom - r->top);
        int clamped_w = cur_w;
        int clamped_h = cur_h;
        if (clamped_w < min_pw) clamped_w = min_pw;
        if (clamped_w > max_pw) clamped_w = max_pw;
        if (clamped_h < min_ph) clamped_h = min_ph;
        if (clamped_h > max_ph) clamped_h = max_ph;
        if (clamped_w != cur_w) {
          if (wparam == WMSZ_LEFT || wparam == WMSZ_TOPLEFT || wparam == WMSZ_BOTTOMLEFT) {
            r->left = r->right - clamped_w;
          } else {
            r->right = r->left + clamped_w;
          }
        }
        if (clamped_h != cur_h) {
          if (wparam == WMSZ_TOP || wparam == WMSZ_TOPLEFT || wparam == WMSZ_TOPRIGHT) {
            r->top = r->bottom - clamped_h;
          } else {
            r->bottom = r->top + clamped_h;
          }
        }
      }
      return TRUE;
    }

    case WM_SIZE: {
      if (wparam == SIZE_MINIMIZED) {
        return 0;
      }
      int cw = static_cast<int>(LOWORD(lparam));
      int ch = static_cast<int>(HIWORD(lparam));
      if (cw <= 0 || ch <= 0) {
        return 0;
      }
      if (!host->in_programmatic_resize) {
        host->stats.wm_size_count += 1;
        double scale = (host->scale_factor > 0.0) ? host->scale_factor : 1.0;
        double new_lw = static_cast<double>(cw) / scale;
        double new_lh = static_cast<double>(ch) / scale;
        host->last_win32_event_rc =
            win_handle_live_size_or_scale_change(host, new_lw, new_lh, scale);
      }
      return 0;
    }

    case WM_DPICHANGED: {
      host->stats.wm_dpichanged_count += 1;
      if (host->session_closed || host->session_destroyed ||
          host->window_handle == PRISM_INVALID_WINDOW_HANDLE) {
        host->last_win32_event_rc = PRISM_ERR_STALE_WINDOW;
        return 0;
      }
      UINT dpi_y = HIWORD(wparam);
      UINT dpi_x = LOWORD(wparam);
      UINT dpi = (dpi_y > 0) ? dpi_y : dpi_x;
      if (dpi == 0) {
        host->last_win32_event_rc = PRISM_ERR_INVALID_VALUE;
        return 0;
      }
      double new_scale = static_cast<double>(dpi) / 96.0;
      double target_lw = host->logical_width;
      double target_lh = host->logical_height;
      const RECT *suggested = reinterpret_cast<const RECT *>(lparam);
      if (suggested != nullptr) {
        int sug_w = static_cast<int>(suggested->right - suggested->left);
        int sug_h = static_cast<int>(suggested->bottom - suggested->top);
        if (sug_w > 0 && sug_h > 0) {
          /* N-03 reentrancy guard: SetWindowPos synchronously emits WM_SIZE. */
          host->in_programmatic_resize = 1;
          (void)SetWindowPos(
              hwnd,
              nullptr,
              suggested->left,
              suggested->top,
              sug_w,
              sug_h,
              SWP_NOZORDER | SWP_NOACTIVATE);
          host->in_programmatic_resize = 0;
          RECT cli_rc = {};
          if (GetClientRect(hwnd, &cli_rc)) {
            int cw = static_cast<int>(cli_rc.right - cli_rc.left);
            int ch = static_cast<int>(cli_rc.bottom - cli_rc.top);
            if (cw > 0 && ch > 0) {
              target_lw = static_cast<double>(cw) / new_scale;
              target_lh = static_cast<double>(ch) / new_scale;
            }
          }
        }
      }
      host->last_win32_event_rc =
          win_handle_live_size_or_scale_change(host, target_lw, target_lh, new_scale);
      return 0;
    }

    case WM_MOUSEMOVE: {
      if (!host->mouse_tracking_active) {
        TRACKMOUSEEVENT tme = {};
        tme.cbSize = sizeof(tme);
        tme.dwFlags = TME_LEAVE;
        tme.hwndTrack = hwnd;
        if (TrackMouseEvent(&tme)) {
          host->mouse_tracking_active = 1;
          host->stats.track_mouse_event_calls += 1;
        }
      }
      double scale = (host->scale_factor > 0.0) ? host->scale_factor : 1.0;
      double lx = static_cast<double>(GET_X_LPARAM(lparam)) / scale;
      double ly = static_cast<double>(GET_Y_LPARAM(lparam)) / scale;
      int32_t mods = modifiers_from_win32_wparam(wparam, host->pending_win32_modifiers);
      prism_host_event_t ev = prism_event_pointer_move(0, lx, ly, mods);
      host->stats.win32_mouse_events_handled += 1;
      host->last_win32_event_rc = win_dispatch_input_event(host, &ev);
      return 0;
    }

    case WM_LBUTTONDOWN:
    case WM_LBUTTONDBLCLK:
    case WM_RBUTTONDOWN:
    case WM_RBUTTONDBLCLK:
    case WM_MBUTTONDOWN:
    case WM_MBUTTONDBLCLK: {
      double scale = (host->scale_factor > 0.0) ? host->scale_factor : 1.0;
      int32_t px = static_cast<int32_t>(GET_X_LPARAM(lparam));
      int32_t py = static_cast<int32_t>(GET_Y_LPARAM(lparam));
      double lx = static_cast<double>(px) / scale;
      double ly = static_cast<double>(py) / scale;
      int32_t mods = modifiers_from_win32_wparam(wparam, host->pending_win32_modifiers);
      int32_t is_dblclk = (msg == WM_LBUTTONDBLCLK ||
                           msg == WM_RBUTTONDBLCLK ||
                           msg == WM_MBUTTONDBLCLK) ? 1 : 0;
      int32_t btn = PRISM_MOUSE_BUTTON_LEFT;
      if (msg == WM_RBUTTONDOWN || msg == WM_RBUTTONDBLCLK) {
        btn = PRISM_MOUSE_BUTTON_RIGHT;
      } else if (msg == WM_MBUTTONDOWN || msg == WM_MBUTTONDBLCLK) {
        btn = PRISM_MOUSE_BUTTON_MIDDLE;
        host->stats.wm_mbutton_events_handled += 1;
      }
      int32_t clicks = win_resolve_down_click_count(host, btn, px, py, is_dblclk);
      prism_host_event_t ev = prism_event_pointer_down(0, lx, ly, btn, clicks, mods);
      host->stats.win32_mouse_events_handled += 1;
      host->last_win32_event_rc = win_dispatch_input_event(host, &ev);
      return 0;
    }

    case WM_LBUTTONUP:
    case WM_RBUTTONUP:
    case WM_MBUTTONUP: {
      double scale = (host->scale_factor > 0.0) ? host->scale_factor : 1.0;
      double lx = static_cast<double>(GET_X_LPARAM(lparam)) / scale;
      double ly = static_cast<double>(GET_Y_LPARAM(lparam)) / scale;
      int32_t mods = modifiers_from_win32_wparam(wparam, host->pending_win32_modifiers);
      int32_t btn = PRISM_MOUSE_BUTTON_LEFT;
      if (msg == WM_RBUTTONUP) {
        btn = PRISM_MOUSE_BUTTON_RIGHT;
      } else if (msg == WM_MBUTTONUP) {
        btn = PRISM_MOUSE_BUTTON_MIDDLE;
        host->stats.wm_mbutton_events_handled += 1;
      }
      int32_t clicks = win_resolve_up_click_count(host, btn);
      prism_host_event_t ev = prism_event_pointer_up(0, lx, ly, btn, clicks, mods);
      host->stats.win32_mouse_events_handled += 1;
      host->last_win32_event_rc = win_dispatch_input_event(host, &ev);
      return 0;
    }

    case WM_XBUTTONDOWN:
    case WM_XBUTTONDBLCLK:
    case WM_XBUTTONUP: {
      double scale = (host->scale_factor > 0.0) ? host->scale_factor : 1.0;
      int32_t px = static_cast<int32_t>(GET_X_LPARAM(lparam));
      int32_t py = static_cast<int32_t>(GET_Y_LPARAM(lparam));
      double lx = static_cast<double>(px) / scale;
      double ly = static_cast<double>(py) / scale;
      int32_t mods = modifiers_from_win32_wparam(LOWORD(wparam), host->pending_win32_modifiers);
      WORD xb = GET_XBUTTON_WPARAM(wparam);
      int32_t btn = (xb == XBUTTON2) ? PRISM_MOUSE_BUTTON_FORWARD : PRISM_MOUSE_BUTTON_BACK;
      int32_t is_down = (msg == WM_XBUTTONDOWN || msg == WM_XBUTTONDBLCLK) ? 1 : 0;
      int32_t is_dblclk = (msg == WM_XBUTTONDBLCLK) ? 1 : 0;
      int32_t clicks = is_down
                           ? win_resolve_down_click_count(host, btn, px, py, is_dblclk)
                           : win_resolve_up_click_count(host, btn);
      prism_host_event_t ev = is_down
                                  ? prism_event_pointer_down(0, lx, ly, btn, clicks, mods)
                                  : prism_event_pointer_up(0, lx, ly, btn, clicks, mods);
      host->stats.win32_mouse_events_handled += 1;
      host->stats.wm_xbutton_events_handled += 1;
      host->last_win32_event_rc = win_dispatch_input_event(host, &ev);
      return TRUE;
    }

    case WM_SETFOCUS: {
      host->window_has_focus = 1;
      host->stats.window_has_focus = 1;
      if (win_sync_clock_now(host) == 1) {
        host->needs_frame = 1;
      }
      win_refresh_active_timers(host);
      win_sync_focused_editor_and_blink(host);
      win_sync_vsync_timer(host);
      break;
    }

    case WM_KILLFOCUS: {
      win_reset_click_tracking(host);
      host->suppress_next_altgr_char = 0;
      host->suppress_next_space_char = 0;
      host->window_has_focus = 0;
      host->stats.window_has_focus = 0;
      if (win_sync_clock_now(host) == 1) {
        host->needs_frame = 1;
      }
      win_refresh_active_timers(host);
      win_sync_focused_editor_and_blink(host);
      win_sync_vsync_timer(host);
      break;
    }

    case WM_CANCELMODE: {
      win_reset_click_tracking(host);
      host->suppress_next_altgr_char = 0;
      host->suppress_next_space_char = 0;
      break;
    }

    case WM_MOUSELEAVE: {
      host->mouse_tracking_active = 0;
      host->stats.wm_mouseleave_count += 1;
      prism_host_event_t ev = prism_event_pointer_leave_viewport(0);
      host->stats.win32_mouse_events_handled += 1;
      host->last_win32_event_rc = win_dispatch_input_event(host, &ev);
      return 0;
    }

    case WM_CAPTURECHANGED: {
      host->stats.wm_capturechanged_count += 1;
      if (reinterpret_cast<HWND>(lparam) != hwnd && !host->in_programmatic_release_capture) {
        win_reset_click_tracking(host);
        int32_t ptr_id = (host->stats.captured_pointer_id >= 0)
                             ? host->stats.captured_pointer_id
                             : 0;
        int32_t had_capture = (host->os_capture_active || host->stats.has_pointer_capture) ? 1 : 0;
        host->os_capture_active = 0;
        if (had_capture && !host->session_closed && !host->session_destroyed &&
            host->window_handle != PRISM_INVALID_WINDOW_HANDLE) {
          host->in_capture_changed = 1;
          prism_host_event_t ev = prism_event_pointer_cancel(ptr_id);
          host->last_win32_event_rc = win_dispatch_input_event(host, &ev);
          host->in_capture_changed = 0;
        } else {
          host->last_win32_event_rc = PRISM_OK;
        }
      }
      return 0;
    }

    case WM_MOUSEWHEEL:
    case WM_MOUSEHWHEEL: {
      POINT pt = {GET_X_LPARAM(lparam), GET_Y_LPARAM(lparam)};
      (void)ScreenToClient(hwnd, &pt);
      double scale = (host->scale_factor > 0.0) ? host->scale_factor : 1.0;
      double lx = static_cast<double>(pt.x) / scale;
      double ly = static_cast<double>(pt.y) / scale;
      short wd = GET_WHEEL_DELTA_WPARAM(wparam);
      double step = (static_cast<double>(wd) / static_cast<double>(WHEEL_DELTA)) *
                    kPrismWinWheelPixelsPerNotch;
      double dx = (msg == WM_MOUSEHWHEEL) ? step : 0.0;
      double dy = (msg == WM_MOUSEWHEEL) ? (-step) : 0.0;
      int32_t mods = modifiers_from_win32_wparam(LOWORD(wparam), host->pending_win32_modifiers);
      prism_host_event_t ev = prism_event_pointer_wheel(0, lx, ly, dx, dy, mods);
      host->stats.wm_wheel_events_handled += 1;
      host->last_win32_event_rc = win_dispatch_input_event(host, &ev);
      return 0;
    }

    case WM_KEYDOWN:
    case WM_SYSKEYDOWN:
    case WM_KEYUP:
    case WM_SYSKEYUP: {
      /* REQ-02: Filter IME composition VK_PROCESSKEY (0xE5) pseudo-key noise. */
      if (wparam == VK_PROCESSKEY) {
        host->stats.wm_keydown_processkey_filtered += 1;
        host->last_win32_event_rc = PRISM_OK;
        return 0;
      }
      int32_t mods = win_query_key_modifiers(host);
      int32_t key_kind = PRISM_KEY_KIND_DOWN;
      if (msg == WM_KEYUP || msg == WM_SYSKEYUP) {
        key_kind = PRISM_KEY_KIND_UP;
      } else if ((lparam & (1L << 30)) != 0) {
        key_kind = PRISM_KEY_KIND_REPEAT;
      }
      int32_t tag = PRISM_KEY_CODE_NAMED;
      int32_t arg = 0;
      win_map_vk_to_key_code(wparam, &tag, &arg);
      if (key_kind == PRISM_KEY_KIND_UP) {
        if (wparam == VK_SPACE) {
          host->suppress_next_space_char = 0;
        }
        host->suppress_next_altgr_char = 0;
      } else if (wparam == VK_SPACE &&
                 (mods & (PRISM_MODIFIER_CTRL | PRISM_MODIFIER_ALT | PRISM_MODIFIER_META)) == 0) {
        host->suppress_next_space_char = 1;
        host->suppress_next_altgr_char = 0;
      } else {
        if (wparam != VK_SPACE) {
          host->suppress_next_space_char = 0;
        }
        host->suppress_next_altgr_char = 0;
      }
      prism_host_event_t ev = prism_event_key(key_kind, tag, arg, mods, nullptr, 0);
      host->stats.wm_key_events_handled += 1;
      host->last_win32_event_rc = win_dispatch_input_event(host, &ev);
      /*
       * REQ-04 Rule 2: If an AltGr (CTRL+ALT without META) WM_KEYDOWN/WM_SYSKEYDOWN
       * was consumed by an explicitly registered shortcut (FocusManager or MenuBar),
       * suppress the paired WM_CHAR so the focused editor does not insert a duplicate
       * character. Unbound AltGr chords leave suppress_next_altgr_char == 0.
       */
      const int32_t is_altgr_down =
          (key_kind != PRISM_KEY_KIND_UP) &&
          ((mods & (PRISM_MODIFIER_CTRL | PRISM_MODIFIER_ALT)) ==
           (PRISM_MODIFIER_CTRL | PRISM_MODIFIER_ALT)) &&
          ((mods & PRISM_MODIFIER_META) == 0);
      if (is_altgr_down && host->last_win32_event_rc == PRISM_OK &&
          !host->session_closed && !host->session_destroyed &&
          host->window_handle != PRISM_INVALID_WINDOW_HANDLE) {
        if (prism_bridge_window_last_key_handled(host->window_handle) == 1) {
          host->suppress_next_altgr_char = 1;
        }
      }
      return 0;
    }

    case WM_CHAR: {
      uint16_t u16 = static_cast<uint16_t>(wparam & 0xFFFFU);
      int32_t mods = win_query_key_modifiers(host);
      host->stats.wm_char_events_handled += 1;
      if (host->suppress_next_altgr_char) {
        if (u16 >= 0xD800U && u16 <= 0xDBFFU) {
          host->pending_high_surrogate = 0;
          host->last_win32_event_rc = PRISM_OK;
          return 0;
        }
        host->suppress_next_altgr_char = 0;
        host->pending_high_surrogate = 0;
        host->stats.wm_char_altgr_suppressed_count += 1;
        host->last_win32_event_rc = PRISM_OK;
        return 0;
      }
      /*
       * REQ-02 (AltGr): On international Windows keyboards, AltGr is encoded as
       * CTRL + ALT (without META) and TranslateMessage delivers the printable
       * character via WM_CHAR. Allow AltGr printable characters while still
       * blocking ASCII control codes and non-AltGr Ctrl/Meta shortcut chords.
       * Strip synthetic CTRL|ALT on AltGr WM_CHAR events so the text character
       * reaches focused editors cleanly without colliding with shortcut filters.
       */
      const int32_t is_altgr =
          ((mods & (PRISM_MODIFIER_CTRL | PRISM_MODIFIER_ALT)) ==
           (PRISM_MODIFIER_CTRL | PRISM_MODIFIER_ALT)) &&
          ((mods & PRISM_MODIFIER_META) == 0);
      const int32_t has_disallowed_shortcut_mod =
          ((mods & PRISM_MODIFIER_META) != 0) ||
          (((mods & PRISM_MODIFIER_CTRL) != 0) && !is_altgr);
      if (has_disallowed_shortcut_mod || u16 < 0x0020U || u16 == 0x007FU) {
        host->pending_high_surrogate = 0;
        host->last_win32_event_rc = PRISM_OK;
        return 0;
      }
      const int32_t dispatch_mods =
          is_altgr ? (mods & ~(PRISM_MODIFIER_CTRL | PRISM_MODIFIER_ALT)) : mods;
      if (u16 >= 0xD800U && u16 <= 0xDBFFU) {
        host->pending_high_surrogate = u16;
        host->last_win32_event_rc = PRISM_OK;
        return 0;
      }
      if (u16 >= 0xDC00U && u16 <= 0xDFFFU) {
        if (host->pending_high_surrogate != 0) {
          uint16_t pair[2] = {host->pending_high_surrogate, u16};
          int32_t cp = 0x10000 +
                       ((static_cast<int32_t>(pair[0]) - 0xD800) << 10) +
                       (static_cast<int32_t>(pair[1]) - 0xDC00);
          host->pending_high_surrogate = 0;
          if (is_altgr) {
            host->stats.wm_char_altgr_events_dispatched += 1;
          }
          prism_host_event_t ev = prism_event_key(
              PRISM_KEY_KIND_DOWN, PRISM_KEY_CODE_CHAR, cp, dispatch_mods, pair, 2);
          host->last_win32_event_rc = win_dispatch_input_event(host, &ev);
        } else {
          host->last_win32_event_rc = PRISM_OK;
        }
        return 0;
      }
      host->pending_high_surrogate = 0;
      if (u16 == static_cast<uint16_t>(' ') && host->suppress_next_space_char) {
        host->suppress_next_space_char = 0;
        host->last_win32_event_rc = PRISM_OK;
        return 0;
      }
      if (is_altgr) {
        host->stats.wm_char_altgr_events_dispatched += 1;
      }
      prism_host_event_t ev = prism_event_key(
          PRISM_KEY_KIND_DOWN,
          PRISM_KEY_CODE_CHAR,
          static_cast<int32_t>(u16),
          dispatch_mods,
          &u16,
          1);
      host->last_win32_event_rc = win_dispatch_input_event(host, &ev);
      return 0;
    }

    case WM_IME_STARTCOMPOSITION: {
      PrismWinOsImeMessageGuard ime_guard(host);
      win_sync_focused_editor_and_blink(host);
      if (!host->has_focused_editor) {
        host->ime_composing = 0;
        host->ime_marked_active = 0;
        host->stats.ime_start_blocked_count += 1;
        host->last_win32_event_rc = PRISM_OK;
        return 0;
      }
      host->ime_composing = 1;
      host->stats.wm_ime_events_handled += 1;
      win_update_ime_candidate_window(host);
      host->last_win32_event_rc = PRISM_OK;
      return 0;
    }

    case WM_IME_COMPOSITION: {
      PrismWinOsImeMessageGuard ime_guard(host);
      if (!host->has_focused_editor) {
        host->ime_composing = 0;
        host->ime_marked_active = 0;
        host->last_win32_event_rc = PRISM_OK;
        return 0;
      }
      host->stats.wm_ime_events_handled += 1;
      int32_t rc = PRISM_OK;
      std::vector<uint16_t> result_units;
      int32_t has_result = 0;
      std::vector<uint16_t> comp_units;
      int32_t has_comp = 0;
      int32_t has_cursor_pos = 0;
      int32_t cursor_pos = 0;

      if (host->imm_ops.get_context != nullptr &&
          host->imm_ops.release_context != nullptr &&
          host->imm_ops.get_composition_string != nullptr) {
        HIMC himc = host->imm_ops.get_context(host->imm_ops.user_data, hwnd);
        if (himc != nullptr) {
          if ((lparam & GCS_RESULTSTR) != 0) {
            int32_t rrc = win_read_imm_utf16_string(
                host, himc, GCS_RESULTSTR, result_units, &has_result);
            if (rrc != PRISM_OK && rc == PRISM_OK) rc = rrc;
          }
          if ((lparam & GCS_COMPSTR) != 0) {
            int32_t crc = win_read_imm_utf16_string(
                host, himc, GCS_COMPSTR, comp_units, &has_comp);
            if (crc != PRISM_OK && rc == PRISM_OK) rc = crc;
          }
          if ((lparam & GCS_CURSORPOS) != 0) {
            LONG cpos = host->imm_ops.get_composition_string(
                host->imm_ops.user_data, himc, GCS_CURSORPOS, nullptr, 0);
            if (cpos >= 0) {
              has_cursor_pos = 1;
              cursor_pos = static_cast<int32_t>(cpos & 0xFFFF);
            }
          }
          (void)host->imm_ops.release_context(host->imm_ops.user_data, hwnd, himc);
        }
      }

      if (rc == PRISM_OK && has_result && !result_units.empty()) {
        if (!has_comp || comp_units.empty()) {
          host->ime_composing = 0;
        }
        prism_host_event_t ev = prism_event_ime_insert_text(
            result_units.data(),
            static_cast<int32_t>(result_units.size()),
            PRISM_IME_NO_REPLACEMENT,
            0);
        rc = win_dispatch_input_event(host, &ev);
      }

      if (rc == PRISM_OK && ((lparam & GCS_COMPSTR) != 0)) {
        if (has_comp && !comp_units.empty()) {
          host->ime_composing = 1;
          int32_t clen = static_cast<int32_t>(comp_units.size());
          int32_t cpos = has_cursor_pos ? cursor_pos : clen;
          if (cpos < 0) cpos = 0;
          if (cpos > clen) cpos = clen;
          prism_host_event_t ev = prism_event_ime_update_composition(
              comp_units.data(), clen, cpos);
          rc = win_dispatch_input_event(host, &ev);
        } else {
          host->ime_composing = 0;
          prism_host_event_t ev = prism_event_ime_cancel_composition();
          rc = win_dispatch_input_event(host, &ev);
        }
      } else if (rc == PRISM_OK && lparam == 0) {
        host->ime_composing = 0;
        prism_host_event_t ev = prism_event_ime_cancel_composition();
        rc = win_dispatch_input_event(host, &ev);
      }

      host->last_win32_event_rc = rc;
      return 0;
    }

    case WM_IME_ENDCOMPOSITION: {
      PrismWinOsImeMessageGuard ime_guard(host);
      host->ime_composing = 0;
      host->ime_marked_active = 0;
      host->stats.wm_ime_events_handled += 1;
      int32_t rc = PRISM_OK;
      if (!host->session_closed && !host->session_destroyed &&
          host->window_handle != PRISM_INVALID_WINDOW_HANDLE) {
        prism_interaction_state_t ist;
        std::memset(&ist, 0, sizeof(ist));
        if (prism_bridge_window_query_interaction_state(host->window_handle, &ist) == PRISM_OK &&
            ist.has_marked_text) {
          prism_host_event_t ev = prism_event_ime_cancel_composition();
          rc = win_dispatch_input_event(host, &ev);
        }
      }
      host->last_win32_event_rc = rc;
      return 0;
    }

    default:
      break;
  }

  return DefWindowProcW(hwnd, msg, wparam, lparam);
}

static int32_t ensure_win32_window_class(void) {
  if (g_prism_wnd_class_atom != 0) {
    return PRISM_OK;
  }
  WNDCLASSEXW wc = {};
  wc.cbSize = sizeof(wc);
  wc.style = CS_HREDRAW | CS_VREDRAW | CS_DBLCLKS;
  wc.lpfnWndProc = prism_win_wndproc;
  wc.hInstance = GetModuleHandleW(nullptr);
  wc.hCursor = LoadCursorW(nullptr, IDC_ARROW);
  wc.lpszClassName = kPrismWinClassName;
  ATOM atom = RegisterClassExW(&wc);
  if (atom == 0) {
    DWORD err = GetLastError();
    if (err != ERROR_CLASS_ALREADY_EXISTS) {
      return PRISM_ERR_OUT_OF_MEMORY;
    }
    atom = 1;
  }
  g_prism_wnd_class_atom = atom;
  return PRISM_OK;
}

static HWND create_host_hwnd(
    prism_windows_host_t *host,
    int32_t phys_w,
    int32_t phys_h,
    const char *title_utf8) {
  if (ensure_win32_window_class() != PRISM_OK) {
    return nullptr;
  }
  const bool is_onscreen = (host->window_mode == PRISM_WINDOWS_WINDOW_MODE_ONSCREEN);
  DWORD style = is_onscreen ? (WS_OVERLAPPEDWINDOW | WS_VISIBLE) : WS_OVERLAPPEDWINDOW;
  RECT r = {0, 0, phys_w, phys_h};
  UINT dpi = static_cast<UINT>(std::llround(
      ((host->scale_factor > 0.0) ? host->scale_factor : 1.0) * 96.0));
  if (dpi == 0) dpi = 96;
  if (!AdjustWindowRectExForDpi(&r, style, FALSE, 0, dpi)) {
    (void)AdjustWindowRectEx(&r, style, FALSE, 0);
  }
  int win_w = static_cast<int>(r.right - r.left);
  int win_h = static_cast<int>(r.bottom - r.top);
  if (win_w < 1) win_w = 1;
  if (win_h < 1) win_h = 1;

  std::wstring title_w;
  if (title_utf8 != nullptr && title_utf8[0] != '\0' && win_utf8_to_wide(title_utf8, &title_w)) {
    /* Converted user title */
  } else {
    title_w = is_onscreen ? L"Prism" : L"Prism Headless Host";
  }

  host->in_programmatic_resize = 1;
  HWND hwnd = CreateWindowExW(
      0,
      kPrismWinClassName,
      title_w.c_str(),
      style,
      CW_USEDEFAULT,
      CW_USEDEFAULT,
      win_w,
      win_h,
      nullptr,
      nullptr,
      GetModuleHandleW(nullptr),
      host);
  host->in_programmatic_resize = 0;
  if (hwnd != nullptr && is_onscreen) {
    (void)ShowWindow(hwnd, SW_SHOWNOACTIVATE);
  }
  return hwnd;
}

/* ---- Direct3D11 (HW / WARP) + Direct2D 1.1 + WIC backing surface ---- */

static void win_image_native_destroy_callback(
    void *ctx,
    int32_t image_id,
    void *native_obj) {
  (void)image_id;
  prism_windows_host_t *host = static_cast<prism_windows_host_t *>(ctx);
  ID2D1Bitmap *bmp = static_cast<ID2D1Bitmap *>(native_obj);
  if (bmp != nullptr) {
    bmp->Release();
    if (host != nullptr) {
      host->stats.image_bitmap_release_count += 1;
    }
    InterlockedDecrement(&g_prism_win_d2d_bitmap_live);
  }
}

static HRESULT win_create_tracked_solid_brush(
    prism_windows_host_t *host,
    ID2D1RenderTarget *rt,
    const D2D1_COLOR_F &color,
    ID2D1SolidColorBrush **out_brush) {
  if (out_brush == nullptr || rt == nullptr) {
    return E_INVALIDARG;
  }
  *out_brush = nullptr;
  HRESULT hr = rt->CreateSolidColorBrush(color, out_brush);
  if (SUCCEEDED(hr) && *out_brush != nullptr) {
    if (host != nullptr) {
      host->stats.solid_brush_create_count += 1;
    }
    InterlockedIncrement(&g_prism_win_solid_brush_live);
  } else {
    *out_brush = nullptr;
  }
  return hr;
}

static void win_release_tracked_solid_brush(
    prism_windows_host_t *host,
    ID2D1SolidColorBrush *&brush) {
  if (brush != nullptr) {
    brush->Release();
    brush = nullptr;
    if (host != nullptr) {
      host->stats.solid_brush_release_count += 1;
    }
    InterlockedDecrement(&g_prism_win_solid_brush_live);
  }
}

static void release_cached_solid_brushes(prism_windows_host_t *host) {
  if (host == nullptr) {
    return;
  }
  win_release_tracked_solid_brush(host, host->solid_brush);
  win_release_tracked_solid_brush(host, host->scratch_solid_brush);
}

static ID2D1SolidColorBrush *acquire_cached_solid_brush(
    prism_windows_host_t *host,
    ID2D1RenderTarget *rt,
    ID2D1SolidColorBrush **slot_override,
    const D2D1_COLOR_F &color) {
  if (host == nullptr || rt == nullptr) {
    return nullptr;
  }
  ID2D1SolidColorBrush **slot = (slot_override != nullptr) ? slot_override : &host->solid_brush;
  if (*slot == nullptr) {
    if (FAILED(win_create_tracked_solid_brush(host, rt, color, slot)) || *slot == nullptr) {
      return nullptr;
    }
  } else {
    (*slot)->SetColor(color);
  }
  return *slot;
}

static ID2D1SolidColorBrush *acquire_scratch_solid_brush(
    prism_windows_host_t *host,
    const D2D1_COLOR_F &color) {
  if (host == nullptr || host->scratch_dc == nullptr) {
    return nullptr;
  }
  if (host->scratch_solid_brush == nullptr) {
    if (FAILED(win_create_tracked_solid_brush(
            host, host->scratch_dc, color, &host->scratch_solid_brush)) ||
        host->scratch_solid_brush == nullptr) {
      return nullptr;
    }
  } else {
    host->scratch_solid_brush->SetColor(color);
  }
  return host->scratch_solid_brush;
}

static ID2D1RenderTarget *active_render_target(prism_windows_host_t *host) {
  if (host->d2d_dc != nullptr) {
    return host->d2d_dc;
  }
  return host->wic_rt;
}

static void win_release_dxgi_swapchain(prism_windows_host_t *host) {
  if (host == nullptr) {
    return;
  }
  if (host->dxgi_swapchain != nullptr) {
    host->dxgi_swapchain->Release();
    host->dxgi_swapchain = nullptr;
    InterlockedDecrement(&g_prism_win_swapchain_live);
  }
  host->dxgi_swapchain_w = 0;
  host->dxgi_swapchain_h = 0;
  host->dxgi_needs_full_present = 1;
  host->stats.dxgi_swapchain_active = 0;
}

static void win_create_dxgi_swapchain(prism_windows_host_t *host) {
  if (host == nullptr || host->window_mode != PRISM_WINDOWS_WINDOW_MODE_ONSCREEN ||
      host->hwnd == nullptr || host->d3d_device == nullptr || host->d3d_context == nullptr ||
      host->phys_width <= 0 || host->phys_height <= 0) {
    return;
  }
  win_release_dxgi_swapchain(host);

  IDXGIDevice *dxgi_dev = nullptr;
  HRESULT hr = host->d3d_device->QueryInterface(
      __uuidof(IDXGIDevice), reinterpret_cast<void **>(&dxgi_dev));
  if (FAILED(hr) || dxgi_dev == nullptr) {
    return;
  }
  IDXGIAdapter *adapter = nullptr;
  hr = dxgi_dev->GetAdapter(&adapter);
  win_safe_release(dxgi_dev);
  if (FAILED(hr) || adapter == nullptr) {
    return;
  }
  IDXGIFactory2 *factory2 = nullptr;
  hr = adapter->GetParent(__uuidof(IDXGIFactory2), reinterpret_cast<void **>(&factory2));
  win_safe_release(adapter);
  if (FAILED(hr) || factory2 == nullptr) {
    return;
  }

  DXGI_SWAP_CHAIN_DESC1 sc_desc = {};
  sc_desc.Width = static_cast<UINT>(host->phys_width);
  sc_desc.Height = static_cast<UINT>(host->phys_height);
  sc_desc.Format = DXGI_FORMAT_B8G8R8A8_UNORM;
  sc_desc.Stereo = FALSE;
  sc_desc.SampleDesc.Count = 1;
  sc_desc.SampleDesc.Quality = 0;
  sc_desc.BufferUsage = DXGI_USAGE_RENDER_TARGET_OUTPUT;
  sc_desc.BufferCount = 2;
  sc_desc.Scaling = DXGI_SCALING_STRETCH;
  sc_desc.SwapEffect = DXGI_SWAP_EFFECT_FLIP_SEQUENTIAL;
  sc_desc.AlphaMode = DXGI_ALPHA_MODE_IGNORE;
  sc_desc.Flags = 0;

  IDXGISwapChain1 *swapchain = nullptr;
  hr = factory2->CreateSwapChainForHwnd(
      host->d3d_device,
      host->hwnd,
      &sc_desc,
      nullptr,
      nullptr,
      &swapchain);
  if (SUCCEEDED(hr) && swapchain != nullptr) {
    (void)factory2->MakeWindowAssociation(host->hwnd, DXGI_MWA_NO_ALT_ENTER);
    host->dxgi_swapchain = swapchain;
    host->dxgi_swapchain_w = host->phys_width;
    host->dxgi_swapchain_h = host->phys_height;
    host->dxgi_needs_full_present = 1;
    host->stats.dxgi_swapchain_active = 1;
    InterlockedIncrement(&g_prism_win_swapchain_live);
  }
  win_safe_release(factory2);
}

static void win_resize_dxgi_swapchain(prism_windows_host_t *host, int32_t pw, int32_t ph) {
  if (host == nullptr || host->dxgi_swapchain == nullptr || pw <= 0 || ph <= 0) {
    return;
  }
  if (host->dxgi_swapchain_w == pw && host->dxgi_swapchain_h == ph) {
    return;
  }
  if (host->d3d_context != nullptr) {
    host->d3d_context->Flush();
  }
  HRESULT hr = host->dxgi_swapchain->ResizeBuffers(
      2,
      static_cast<UINT>(pw),
      static_cast<UINT>(ph),
      DXGI_FORMAT_B8G8R8A8_UNORM,
      0);
  if (SUCCEEDED(hr)) {
    host->dxgi_swapchain_w = pw;
    host->dxgi_swapchain_h = ph;
    host->dxgi_needs_full_present = 1;
    host->stats.dxgi_resize_buffers_count += 1;
  } else {
    win_release_dxgi_swapchain(host);
    if (hr != DXGI_ERROR_DEVICE_REMOVED && hr != DXGI_ERROR_DEVICE_RESET) {
      host->phys_width = pw;
      host->phys_height = ph;
      win_create_dxgi_swapchain(host);
    }
  }
}

static int32_t win_blit_backing_to_hdc(prism_windows_host_t *host, HDC hdc) {
  if (host == nullptr || hdc == nullptr || !host->device_valid ||
      host->phys_width <= 0 || host->phys_height <= 0) {
    return PRISM_ERR_INVALID_ARG;
  }
  const int32_t pw = host->phys_width;
  const int32_t ph = host->phys_height;
  const size_t row_bytes = static_cast<size_t>(pw) * 4U;

  BITMAPINFO bmi = {};
  bmi.bmiHeader.biSize = sizeof(BITMAPINFOHEADER);
  bmi.bmiHeader.biWidth = pw;
  bmi.bmiHeader.biHeight = -ph; /* Negative height = top-down DIB matching backing origin */
  bmi.bmiHeader.biPlanes = 1;
  bmi.bmiHeader.biBitCount = 32;
  bmi.bmiHeader.biCompression = BI_RGB;

  if (host->wic_bitmap != nullptr) {
    WICRect lock_rect = {0, 0, pw, ph};
    IWICBitmapLock *lock = nullptr;
    HRESULT hr = host->wic_bitmap->Lock(&lock_rect, WICBitmapLockRead, &lock);
    if (FAILED(hr) || lock == nullptr) {
      return PRISM_ERR_INVALID_VALUE;
    }
    UINT stride = 0;
    UINT buf_size = 0;
    BYTE *data = nullptr;
    hr = lock->GetStride(&stride);
    if (SUCCEEDED(hr)) {
      hr = lock->GetDataPointer(&buf_size, &data);
    }
    int32_t rc = PRISM_ERR_INVALID_VALUE;
    if (SUCCEEDED(hr) && data != nullptr) {
      if (static_cast<size_t>(stride) == row_bytes) {
        int lines = SetDIBitsToDevice(
            hdc,
            0,
            0,
            static_cast<DWORD>(pw),
            static_cast<DWORD>(ph),
            0,
            0,
            0,
            static_cast<UINT>(ph),
            data,
            &bmi,
            DIB_RGB_COLORS);
        rc = (lines > 0) ? PRISM_OK : PRISM_ERR_INVALID_VALUE;
      } else {
        std::vector<uint8_t> packed(row_bytes * static_cast<size_t>(ph));
        for (int32_t y = 0; y < ph; y++) {
          std::memcpy(
              packed.data() + static_cast<size_t>(y) * row_bytes,
              data + static_cast<size_t>(y) * static_cast<size_t>(stride),
              row_bytes);
        }
        int lines = SetDIBitsToDevice(
            hdc,
            0,
            0,
            static_cast<DWORD>(pw),
            static_cast<DWORD>(ph),
            0,
            0,
            0,
            static_cast<UINT>(ph),
            packed.data(),
            &bmi,
            DIB_RGB_COLORS);
        rc = (lines > 0) ? PRISM_OK : PRISM_ERR_INVALID_VALUE;
      }
    }
    win_safe_release(lock);
    if (rc == PRISM_OK) {
      host->stats.gdi_present_frames += 1;
    }
    return rc;
  }

  if (host->d3d_context != nullptr && host->backing_tex != nullptr && host->staging_tex != nullptr) {
    host->d3d_context->CopyResource(host->staging_tex, host->backing_tex);
    D3D11_MAPPED_SUBRESOURCE mapped = {};
    HRESULT hr = host->d3d_context->Map(host->staging_tex, 0, D3D11_MAP_READ, 0, &mapped);
    if (FAILED(hr) || mapped.pData == nullptr) {
      return PRISM_ERR_INVALID_VALUE;
    }
    int lines = 0;
    if (static_cast<size_t>(mapped.RowPitch) == row_bytes) {
      lines = SetDIBitsToDevice(
          hdc,
          0,
          0,
          static_cast<DWORD>(pw),
          static_cast<DWORD>(ph),
          0,
          0,
          0,
          static_cast<UINT>(ph),
          mapped.pData,
          &bmi,
          DIB_RGB_COLORS);
    } else {
      std::vector<uint8_t> packed(row_bytes * static_cast<size_t>(ph));
      const uint8_t *src = static_cast<const uint8_t *>(mapped.pData);
      for (int32_t y = 0; y < ph; y++) {
        std::memcpy(
            packed.data() + static_cast<size_t>(y) * row_bytes,
            src + static_cast<size_t>(y) * static_cast<size_t>(mapped.RowPitch),
            row_bytes);
      }
      lines = SetDIBitsToDevice(
          hdc,
          0,
          0,
          static_cast<DWORD>(pw),
          static_cast<DWORD>(ph),
          0,
          0,
          0,
          static_cast<UINT>(ph),
          packed.data(),
          &bmi,
          DIB_RGB_COLORS);
    }
    host->d3d_context->Unmap(host->staging_tex, 0);
    if (lines > 0) {
      host->stats.gdi_present_frames += 1;
      return PRISM_OK;
    }
    return PRISM_ERR_INVALID_VALUE;
  }

  return PRISM_ERR_NOT_AVAILABLE;
}

static int32_t win_present_onscreen(
    prism_windows_host_t *host,
    const prism_frame_commit_view_t *commit) {
  if (host == nullptr || host->window_mode != PRISM_WINDOWS_WINDOW_MODE_ONSCREEN ||
      host->hwnd == nullptr || !host->device_valid) {
    return PRISM_OK;
  }

  if (host->dxgi_swapchain != nullptr && host->d3d_context != nullptr &&
      host->backing_tex != nullptr) {
    if (host->dxgi_swapchain_w != host->phys_width ||
        host->dxgi_swapchain_h != host->phys_height) {
      win_resize_dxgi_swapchain(host, host->phys_width, host->phys_height);
    }
    if (host->dxgi_swapchain != nullptr) {
      ID3D11Texture2D *back_buf = nullptr;
      HRESULT hr = host->dxgi_swapchain->GetBuffer(
          0, __uuidof(ID3D11Texture2D), reinterpret_cast<void **>(&back_buf));
      if (SUCCEEDED(hr) && back_buf != nullptr) {
        host->d3d_context->CopyResource(back_buf, host->backing_tex);
        win_safe_release(back_buf);

        std::vector<RECT> dirty_rects;
        if (!host->dxgi_needs_full_present && commit != nullptr && commit->damage_count > 0) {
          double scale = (host->scale_factor > 0.0) ? host->scale_factor : 1.0;
          dirty_rects.reserve(static_cast<size_t>(commit->damage_count));
          for (int32_t i = 0; i < commit->damage_count; i++) {
            prism_rect_t dr;
            if (prism_locus_damage_rect(commit, i, &dr) != PRISM_OK) {
              continue;
            }
            if (dr.width <= 0.0 || dr.height <= 0.0) {
              continue;
            }
            LONG x0 = static_cast<LONG>(std::floor(dr.x * scale));
            LONG y0 = static_cast<LONG>(std::floor(dr.y * scale));
            LONG x1 = static_cast<LONG>(std::ceil((dr.x + dr.width) * scale));
            LONG y1 = static_cast<LONG>(std::ceil((dr.y + dr.height) * scale));
            if (x0 < 0) x0 = 0;
            if (y0 < 0) y0 = 0;
            if (x1 > static_cast<LONG>(host->dxgi_swapchain_w)) {
              x1 = static_cast<LONG>(host->dxgi_swapchain_w);
            }
            if (y1 > static_cast<LONG>(host->dxgi_swapchain_h)) {
              y1 = static_cast<LONG>(host->dxgi_swapchain_h);
            }
            if (x1 > x0 && y1 > y0) {
              RECT rc = {x0, y0, x1, y1};
              dirty_rects.push_back(rc);
            }
          }
        }

        DXGI_PRESENT_PARAMETERS params = {};
        if (!host->dxgi_needs_full_present && !dirty_rects.empty()) {
          params.DirtyRectsCount = static_cast<UINT>(dirty_rects.size());
          params.pDirtyRects = dirty_rects.data();
        } else {
          params.DirtyRectsCount = 0;
          params.pDirtyRects = nullptr;
        }
        params.pScrollRect = nullptr;
        params.pScrollOffset = nullptr;

        UINT sync_interval =
            (host->in_live_resize || !host->in_run_loop || host->smoke_target_frames > 0) ? 0U : 1U;
        hr = host->dxgi_swapchain->Present1(sync_interval, 0, &params);
        if (hr == DXGI_ERROR_INVALID_CALL && params.DirtyRectsCount > 0) {
          /* Defensive fallback: retry full-frame Present1 if dirty-rect hint rejected. */
          params.DirtyRectsCount = 0;
          params.pDirtyRects = nullptr;
          hr = host->dxgi_swapchain->Present1(sync_interval, 0, &params);
        }
        if (hr == DXGI_ERROR_DEVICE_REMOVED || hr == DXGI_ERROR_DEVICE_RESET) {
          host->last_device_hr = hr;
          teardown_graphics_device_and_backing(host);
          host->stats.device_loss_count += 1;
          return PRISM_ERR_WINDOWS_DEVICE_LOST;
        }
        if (SUCCEEDED(hr)) {
          host->stats.dxgi_present_frames += 1;
          if (params.DirtyRectsCount == 0) {
            host->stats.dxgi_present_full_frames += 1;
            host->stats.dxgi_last_present_dirty_rects = 0;
            host->dxgi_needs_full_present = 0;
          } else {
            host->stats.dxgi_present_dirty_rect_frames += 1;
            host->stats.dxgi_last_present_dirty_rects = static_cast<int32_t>(params.DirtyRectsCount);
          }
          (void)ValidateRect(host->hwnd, nullptr);
          return PRISM_OK;
        }
      } else if (hr == DXGI_ERROR_DEVICE_REMOVED || hr == DXGI_ERROR_DEVICE_RESET) {
        host->last_device_hr = hr;
        teardown_graphics_device_and_backing(host);
        host->stats.device_loss_count += 1;
        return PRISM_ERR_WINDOWS_DEVICE_LOST;
      }
    }
  }

  /* GDI fallback presentation (WIC software backend or unavailable DXGI swapchain). */
  HDC hdc = GetDC(host->hwnd);
  if (hdc != nullptr) {
    (void)win_blit_backing_to_hdc(host, hdc);
    (void)ReleaseDC(host->hwnd, hdc);
    (void)ValidateRect(host->hwnd, nullptr);
  }
  return PRISM_OK;
}

static int32_t win_detect_system_is_dark(const prism_windows_host_t *host) {
  if (host != nullptr && host->use_system_dark_override) {
    return host->system_dark_override ? 1 : 0;
  }
  DWORD apps_use_light = 1;
  DWORD cb = sizeof(apps_use_light);
  LSTATUS st = RegGetValueW(
      HKEY_CURRENT_USER,
      L"Software\\Microsoft\\Windows\\CurrentVersion\\Themes\\Personalize",
      L"AppsUseLightTheme",
      RRF_RT_REG_DWORD,
      nullptr,
      &apps_use_light,
      &cb);
  if (st == ERROR_SUCCESS && apps_use_light == 0) {
    return 1;
  }
  return 0;
}

static void win_sync_system_appearance(prism_windows_host_t *host) {
  if (host == nullptr || host->session_closed || host->session_destroyed ||
      host->window_handle == PRISM_INVALID_WINDOW_HANDLE) {
    return;
  }
  int32_t is_dark = win_detect_system_is_dark(host);
  if (host->has_sent_system_dark && host->last_sent_system_dark == is_dark) {
    return;
  }
  host->has_sent_system_dark = 1;
  host->last_sent_system_dark = is_dark;
  host->stats.system_appearance_is_dark = is_dark;
  host->stats.system_appearance_events_sent += 1;
  prism_host_event_t ev = prism_event_system_appearance_changed(is_dark);
  if (host->stats.commit_calls == 0) {
    (void)prism_bridge_window_dispatch_event_only(host->window_handle, &ev);
  } else {
    (void)win_dispatch_input_event(host, &ev);
  }
}

static void win_drain_pending_lifecycle(prism_windows_host_t *host) {
  if (host == nullptr || host->session_closed || host->session_destroyed ||
      host->in_lifecycle_drain) {
    return;
  }
  host->in_lifecycle_drain = 1;
  int safety_rounds = 0;
  while ((host->has_pending_appearance || host->lifecycle_queue_count > 0U) &&
         !host->session_closed && !host->session_destroyed &&
         safety_rounds < 8) {
    safety_rounds += 1;
    while (host->has_pending_appearance &&
           !host->session_closed && !host->session_destroyed) {
      prism_windows_appearance_t next_app = host->pending_appearance;
      host->has_pending_appearance = 0;
      win_apply_appearance(host, next_app);
      if (next_app == PRISM_WINDOWS_APPEARANCE_SYSTEM) {
        win_sync_system_appearance(host);
      }
      host->stats.lifecycle_drained_count += 1;
    }
    if (host->lifecycle_queue_count > 0U) {
      prism_win_deferred_lifecycle_item *items = host->lifecycle_queue;
      size_t count = host->lifecycle_queue_count;
      host->lifecycle_queue = nullptr;
      host->lifecycle_queue_count = 0U;
      host->lifecycle_queue_cap = 0U;
      for (size_t i = 0; i < count; i++) {
        if (host->session_closed || host->session_destroyed) {
          break;
        }
        const prism_win_deferred_lifecycle_item *it = &items[i];
        switch (it->kind) {
          case kPrismWinDeferredOpenWindow:
            host->stats.last_open_window_spawn_token = it->spawn_token;
            break;
          case kPrismWinDeferredRaiseWindow: {
            host->stats.last_raised_window_handle = it->target_window_handle;
            prism_windows_host_t *target = win_find_live_host_by_handle(it->target_window_handle);
            if (target == nullptr && it->target_window_handle == host->window_handle) {
              target = host;
            }
            if (target != nullptr && target->hwnd != nullptr &&
                !target->session_closed && !target->session_destroyed) {
              target->stats.raise_window_calls += 1;
              if (target->window_mode == PRISM_WINDOWS_WINDOW_MODE_ONSCREEN) {
                (void)BringWindowToTop(target->hwnd);
                (void)SetForegroundWindow(target->hwnd);
              }
            }
            break;
          }
          case kPrismWinDeferredFocusNativeSlot:
            host->stats.last_focused_native_slot_id = it->slot_id;
            break;
          case kPrismWinDeferredSetWindowTitle: {
            const wchar_t *wtitle = (it->title_wide != nullptr) ? it->title_wide : L"";
            if (host->hwnd != nullptr) {
              if (win_apply_window_title_wide(host, wtitle) == PRISM_OK) {
                host->stats.lifecycle_set_title_applied += 1;
              }
            }
            break;
          }
          case kPrismWinDeferredCloseWindow: {
            host->stats.last_close_window_force = it->force_close;
            host->stats.lifecycle_close_window_applied += 1;
            if (it->force_close != 0) {
              (void)prism_windows_host_request_close(host);
              if (host->hwnd != nullptr) {
                (void)PostMessageW(host->hwnd, WM_CLOSE, 0, 0);
              }
            } else if (host->hwnd != nullptr) {
              (void)PostMessageW(host->hwnd, WM_CLOSE, 0, 0);
            } else {
              (void)prism_windows_host_request_close(host);
            }
            break;
          }
          default:
            break;
        }
        host->stats.lifecycle_drained_count += 1;
      }
      for (size_t i = 0; i < count; i++) {
        std::free(items[i].title_wide);
        items[i].title_wide = nullptr;
      }
      std::free(items);
    }
  }
  host->in_lifecycle_drain = 0;
}

static void win_apply_appearance(
    prism_windows_host_t *host,
    prism_windows_appearance_t appearance) {
  if (host == nullptr) {
    return;
  }
  host->appearance = appearance;
  host->stats.active_appearance = appearance;
  if (host->hwnd == nullptr) {
    return;
  }
  BOOL use_dark = FALSE;
  if (appearance == PRISM_WINDOWS_APPEARANCE_DARK) {
    use_dark = TRUE;
  } else if (appearance == PRISM_WINDOWS_APPEARANCE_SYSTEM) {
    use_dark = win_detect_system_is_dark(host) ? TRUE : FALSE;
  }
  HRESULT hr = DwmSetWindowAttribute(
      host->hwnd,
      DWMWA_USE_IMMERSIVE_DARK_MODE,
      &use_dark,
      sizeof(use_dark));
  if (FAILED(hr)) {
    hr = DwmSetWindowAttribute(
        host->hwnd,
        DWMWA_USE_IMMERSIVE_DARK_MODE_BEFORE_20H1,
        &use_dark,
        sizeof(use_dark));
  }
  host->stats.dwm_dark_mode_hr = static_cast<int32_t>(hr);
  host->stats.dwm_dark_mode_applied = SUCCEEDED(hr) ? 1 : 0;
  host->stats.dwm_dark_mode_value = use_dark ? 1 : 0;
}

static void win_sync_caret_blink_timer(prism_windows_host_t *host) {
  if (host == nullptr) {
    return;
  }
  host->stats.caret_blink_interval_ms = host->caret_blink_interval_ms;
  host->stats.window_has_focus = host->window_has_focus;
  host->stats.has_focused_editor = host->has_focused_editor;
  int32_t should_run =
      (host->caret_blink_interval_ms > 0 &&
       host->window_has_focus != 0 &&
       host->has_focused_editor != 0 &&
       host->hwnd != nullptr &&
       !host->session_closed &&
       !host->session_destroyed &&
       !host->window_close_requested)
          ? 1
          : 0;
  if (!should_run) {
    if (host->caret_blink_timer_active && host->hwnd != nullptr) {
      (void)KillTimer(host->hwnd, kPrismWinTimerCaretBlink);
    }
    host->caret_blink_timer_active = 0;
    host->caret_blink_timer_interval_ms = 0;
    host->stats.caret_blink_timer_active = 0;
    return;
  }
  if (host->caret_blink_timer_active &&
      host->caret_blink_timer_interval_ms == host->caret_blink_interval_ms) {
    host->stats.caret_blink_timer_active = 1;
    return;
  }
  if (host->caret_blink_timer_active && host->hwnd != nullptr) {
    (void)KillTimer(host->hwnd, kPrismWinTimerCaretBlink);
  }
  host->caret_blink_timer_active = 0;
  host->caret_blink_timer_interval_ms = 0;
  host->stats.caret_blink_timer_active = 0;
  UINT elapse = static_cast<UINT>(host->caret_blink_interval_ms);
  if (elapse < 10U) elapse = 10U;
  if (SetTimer(host->hwnd, kPrismWinTimerCaretBlink, elapse, nullptr) != 0) {
    host->caret_blink_timer_active = 1;
    host->caret_blink_timer_interval_ms = host->caret_blink_interval_ms;
    host->stats.caret_blink_timer_active = 1;
  }
}

static void win_sync_ime_context(prism_windows_host_t *host) {
  if (host == nullptr) {
    return;
  }
  if (!host->has_focused_editor) {
    host->ime_composing = 0;
    host->ime_marked_active = 0;
  }
  if (host->hwnd == nullptr) {
    return;
  }
  if (!host->has_focused_editor) {
    if (!host->ime_context_disabled) {
      if (host->imm_ops.associate_context_ex != nullptr) {
        (void)host->imm_ops.associate_context_ex(
            host->imm_ops.user_data, host->hwnd, nullptr, 0);
      } else {
        (void)ImmAssociateContextEx(host->hwnd, nullptr, 0);
      }
      host->ime_context_disabled = 1;
      host->stats.himc_disassociate_count += 1;
    }
  } else {
    if (host->ime_context_disabled) {
      if (host->imm_ops.associate_context_ex != nullptr) {
        (void)host->imm_ops.associate_context_ex(
            host->imm_ops.user_data, host->hwnd, nullptr, IACE_DEFAULT);
      } else {
        (void)ImmAssociateContextEx(host->hwnd, nullptr, IACE_DEFAULT);
      }
      host->ime_context_disabled = 0;
      host->stats.himc_restore_count += 1;
    }
  }
}

static int32_t win_clamp_focused_key_len(int32_t len) {
  if (len < 0) return 0;
  if (len > PRISM_INTERACTION_KEY_MAX_UTF16) return PRISM_INTERACTION_KEY_MAX_UTF16;
  return len;
}

static void win_reset_focused_editor_tracking(prism_windows_host_t *host) {
  if (host == nullptr) {
    return;
  }
  host->has_focused_editor = 0;
  host->last_focused_editor_key_len = 0;
  host->ime_composing = 0;
  host->ime_marked_active = 0;
}

static void win_cancel_os_ime_composition(prism_windows_host_t *host) {
  if (host == nullptr) {
    return;
  }
  host->ime_composing = 0;
  host->ime_marked_active = 0;
  if (host->hwnd == nullptr) {
    return;
  }
  if (host->imm_ops.get_context != nullptr &&
      host->imm_ops.release_context != nullptr) {
    HIMC himc = host->imm_ops.get_context(host->imm_ops.user_data, host->hwnd);
    if (himc != nullptr) {
      if (host->imm_ops.notify_ime != nullptr) {
        (void)host->imm_ops.notify_ime(
            host->imm_ops.user_data, himc, NI_COMPOSITIONSTR, CPS_CANCEL, 0);
      } else {
        (void)ImmNotifyIME(himc, NI_COMPOSITIONSTR, CPS_CANCEL, 0);
      }
      (void)host->imm_ops.release_context(host->imm_ops.user_data, host->hwnd, himc);
      host->stats.ime_editor_switch_cancel_count += 1;
    }
  }
}

static int32_t win_is_ime_event_tag(int32_t tag) {
  switch (tag) {
    case PRISM_EVENT_TAG_IME_SET_MARKED_TEXT:
    case PRISM_EVENT_TAG_IME_UPDATE_COMPOSITION:
    case PRISM_EVENT_TAG_IME_UNMARK_TEXT:
    case PRISM_EVENT_TAG_IME_CANCEL_COMPOSITION:
    case PRISM_EVENT_TAG_IME_INSERT_TEXT:
      return 1;
    default:
      return 0;
  }
}

static void win_apply_focused_editor_state(
    prism_windows_host_t *host,
    const prism_interaction_state_t *ist,
    int32_t is_direct_ime_event) {
  if (host == nullptr || ist == nullptr) {
    return;
  }
  int32_t prev_has_ed = host->has_focused_editor;
  int32_t prev_composing = host->ime_composing;
  int32_t prev_marked_active = host->ime_marked_active;
  int32_t next_has_ed = (ist->has_focused_editor != 0) ? 1 : 0;
  int32_t next_key_len =
      next_has_ed ? win_clamp_focused_key_len(ist->focused_key_utf16_len) : 0;
  int32_t editor_switched = 0;
  if (prev_has_ed && next_has_ed &&
      host->last_focused_editor_key_len > 0 && next_key_len > 0) {
    if (host->last_focused_editor_key_len != next_key_len ||
        std::memcmp(
            host->last_focused_editor_key_utf16,
            ist->focused_key_utf16,
            static_cast<size_t>(next_key_len) * sizeof(uint16_t)) != 0) {
      editor_switched = 1;
    }
  }

  host->has_focused_editor = next_has_ed;
  host->stats.has_focused_readonly_editor =
      (ist->has_focused_readonly_editor != 0) ? 1 : 0;
  if (next_has_ed) {
    host->last_focused_editor_key_len = next_key_len;
    if (next_key_len > 0) {
      std::memcpy(
          host->last_focused_editor_key_utf16,
          ist->focused_key_utf16,
          static_cast<size_t>(next_key_len) * sizeof(uint16_t));
    }
    host->ime_marked_active = (ist->has_marked_text != 0) ? 1 : 0;
  } else {
    host->last_focused_editor_key_len = 0;
    host->ime_composing = 0;
    host->ime_marked_active = 0;
  }

  int32_t blurred_editable_editor = (prev_has_ed && !next_has_ed) ? 1 : 0;
  int32_t same_editor_non_ime_end =
      (prev_marked_active == 1 && prev_has_ed && next_has_ed && !editor_switched &&
       ist->has_marked_text == 0 && !host->in_os_ime_message && !is_direct_ime_event)
          ? 1
          : 0;
  if (((editor_switched || blurred_editable_editor) &&
       (prev_composing || prev_marked_active)) ||
      same_editor_non_ime_end) {
    win_cancel_os_ime_composition(host);
  }
}

static void win_sync_focused_editor_and_blink(prism_windows_host_t *host) {
  if (host == nullptr) {
    return;
  }
  if (host->session_closed || host->session_destroyed ||
      host->window_handle == PRISM_INVALID_WINDOW_HANDLE) {
    win_reset_focused_editor_tracking(host);
    win_sync_caret_blink_timer(host);
    win_sync_ime_context(host);
    return;
  }
  prism_interaction_state_t ist;
  std::memset(&ist, 0, sizeof(ist));
  if (prism_bridge_window_query_interaction_state(host->window_handle, &ist) == PRISM_OK) {
    win_apply_focused_editor_state(host, &ist, 0);
  }
  win_sync_caret_blink_timer(host);
  win_sync_ime_context(host);
}

static int64_t win_current_clock_ms(const prism_windows_host_t *host) {
  if (host == nullptr) {
    return 0;
  }
  if (host->use_clock_override) {
    return (host->clock_override_ms >= 0) ? host->clock_override_ms : 0;
  }
  uint64_t now_ms = static_cast<uint64_t>(GetTickCount64());
  if (now_ms <= host->clock_base_ms) {
    return 0;
  }
  return static_cast<int64_t>(now_ms - host->clock_base_ms);
}

static int32_t win_sync_clock_now(prism_windows_host_t *host) {
  if (host == nullptr || host->session_closed || host->session_destroyed ||
      host->window_handle == PRISM_INVALID_WINDOW_HANDLE) {
    return 0;
  }
  int64_t now_ms = win_current_clock_ms(host);
  int32_t rc = prism_bridge_window_advance_clock(host->window_handle, now_ms);
  if (rc >= 0) {
    host->stats.clock_advance_calls += 1;
    host->last_synced_clock_ms = now_ms;
    host->stats.last_synced_clock_ms = now_ms;
    if (rc == 1) {
      host->stats.clock_advance_changes += 1;
    }
  }
  return rc;
}

static void win_refresh_active_timers(prism_windows_host_t *host) {
  if (host == nullptr) {
    return;
  }
  if (host->session_closed || host->session_destroyed ||
      host->window_handle == PRISM_INVALID_WINDOW_HANDLE) {
    host->has_active_timers = 0;
    host->stats.has_active_timers = 0;
    return;
  }
  int32_t rc = prism_bridge_window_has_active_timers(host->window_handle);
  if (rc >= 0) {
    host->has_active_timers = (rc != 0) ? 1 : 0;
    host->stats.has_active_timers = host->has_active_timers;
  }
}

static int32_t win_smoke_expects_blink(const prism_windows_host_t *host) {
  if (host == nullptr) {
    return 0;
  }
  return (host->caret_blink_interval_ms > 0 &&
          host->has_focused_editor != 0 &&
          host->window_has_focus != 0)
             ? 1
             : 0;
}

static int32_t win_needs_vsync_timer(const prism_windows_host_t *host) {
  if (host == nullptr || !host->in_run_loop || host->hwnd == nullptr ||
      host->session_closed || host->session_destroyed ||
      host->window_close_requested || host->stats.device_recovery_halted) {
    return 0;
  }
  if (host->needs_frame != 0 || host->has_active_timers != 0) {
    return 1;
  }
  if (host->smoke_target_frames > 0 && !win_smoke_expects_blink(host)) {
    int32_t frames_done = host->stats.commit_calls - host->run_loop_start_commit_calls;
    if (frames_done < host->smoke_target_frames) {
      return 1;
    }
  }
  return 0;
}

static void win_sync_vsync_timer(prism_windows_host_t *host) {
  if (host == nullptr) {
    return;
  }
  int32_t want = win_needs_vsync_timer(host);
  if (!want) {
    if (host->vsync_timer_active) {
      if (host->hwnd != nullptr) {
        (void)KillTimer(host->hwnd, kPrismWinTimerVsync);
      }
      host->vsync_timer_active = 0;
    }
    host->stats.vsync_timer_active = 0;
    return;
  }
  if (!host->vsync_timer_active && host->hwnd != nullptr) {
    if (SetTimer(host->hwnd, kPrismWinTimerVsync, 16U, nullptr) != 0) {
      host->vsync_timer_active = 1;
    }
  }
  host->stats.vsync_timer_active = host->vsync_timer_active;
}

static void win_kill_run_loop_timers(prism_windows_host_t *host, int32_t include_blink) {
  if (host == nullptr) {
    return;
  }
  if (host->vsync_timer_active) {
    if (host->hwnd != nullptr) {
      (void)KillTimer(host->hwnd, kPrismWinTimerVsync);
    }
    host->vsync_timer_active = 0;
  }
  host->stats.vsync_timer_active = 0;
  if (host->smoke_timeout_timer_active) {
    if (host->hwnd != nullptr) {
      (void)KillTimer(host->hwnd, kPrismWinTimerSmokeTimeout);
    }
    host->smoke_timeout_timer_active = 0;
  }
  if (include_blink) {
    if (host->caret_blink_timer_active && host->hwnd != nullptr) {
      (void)KillTimer(host->hwnd, kPrismWinTimerCaretBlink);
    }
    host->caret_blink_timer_active = 0;
    host->caret_blink_timer_interval_ms = 0;
    host->stats.caret_blink_timer_active = 0;
  }
}

static void win_stop_run_loop(prism_windows_host_t *host) {
  if (host == nullptr) {
    return;
  }
  host->run_loop_exit_requested = 1;
  if (host->hwnd != nullptr) {
    (void)PostMessageW(host->hwnd, WM_NULL, 0, 0);
  }
}

static void win_check_smoke_exit(prism_windows_host_t *host) {
  if (host == nullptr || !host->in_run_loop) {
    return;
  }
  if (host->window_close_requested || host->session_closed || host->session_destroyed) {
    win_stop_run_loop(host);
    return;
  }
  if (host->smoke_target_frames > 0) {
    int32_t frames_done = host->stats.commit_calls - host->run_loop_start_commit_calls;
    int32_t draws_done = host->stats.backing_draw_count - host->run_loop_start_backing_draws;
    int32_t blinks_done = host->stats.caret_blink_ticks - host->run_loop_start_blink_ticks;
    int32_t min_total_draws =
        (win_smoke_expects_blink(host) && host->smoke_target_frames >= 3) ? 3 : 1;
    int blink_ok = (!win_smoke_expects_blink(host) ||
                    (blinks_done >= 1 && draws_done >= 1 &&
                     host->stats.backing_draw_count >= min_total_draws));
    if (frames_done >= host->smoke_target_frames && blink_ok) {
      win_stop_run_loop(host);
    }
  }
}

static int32_t win_tick_vsync_with_recovery(
    prism_windows_host_t *host,
    int32_t *out_rendered) {
  if (out_rendered != nullptr) {
    *out_rendered = 0;
  }
  if (host == nullptr || host->session_closed || host->session_destroyed ||
      host->window_handle == PRISM_INVALID_WINDOW_HANDLE) {
    return PRISM_ERR_INVALID_ARG;
  }
  if (host->stats.device_recovery_halted) {
    host->needs_frame = 0;
    return (host->stats.last_device_recovery_error != PRISM_OK)
               ? host->stats.last_device_recovery_error
               : PRISM_ERR_WINDOWS_DEVICE_LOST;
  }
  int32_t rendered = 0;
  int32_t rc = prism_windows_host_tick_vsync(host, &rendered);
  if (rc == PRISM_OK) {
    if (rendered) {
      host->consecutive_device_recovery_failures = 0;
      host->stats.last_device_recovery_error = PRISM_OK;
    }
    if (out_rendered != nullptr) {
      *out_rendered = rendered;
    }
    return PRISM_OK;
  }
  if (rc != PRISM_ERR_WINDOWS_DEVICE_LOST) {
    return rc;
  }

  /* Anti-recursion and consecutive failure cap guard (REQ-05, D-04). */
  if (host->in_device_recovery ||
      host->consecutive_device_recovery_failures >=
          kPrismWinMaxConsecutiveDeviceRecoveryFailures) {
    host->needs_frame = 0;
    host->stats.device_recovery_halted = 1;
    host->stats.last_device_recovery_error = rc;
    return rc;
  }

  host->in_device_recovery = 1;
  host->stats.device_auto_recovery_attempts += 1;
  int32_t rec_rc = prism_windows_host_recover_device(host);
  host->in_device_recovery = 0;

  if (rec_rc == PRISM_OK) {
    host->consecutive_device_recovery_failures = 0;
    host->stats.device_recovery_halted = 0;
    host->stats.last_device_recovery_error = PRISM_OK;
    host->needs_frame = 0;
    host->stats.vsync_frames_rendered += 1;
    win_refresh_active_timers(host);
    if (out_rendered != nullptr) {
      *out_rendered = 1;
    }
    return PRISM_OK;
  }

  host->consecutive_device_recovery_failures += 1;
  host->stats.device_auto_recovery_failures += 1;
  host->stats.last_device_recovery_error = rec_rc;
  host->needs_frame = 0;
  if (host->consecutive_device_recovery_failures >=
      kPrismWinMaxConsecutiveDeviceRecoveryFailures) {
    host->stats.device_recovery_halted = 1;
  }
  return rec_rc;
}

static void win_run_loop_vsync_step(prism_windows_host_t *host) {
  if (host == nullptr || host->session_closed || host->session_destroyed) {
    if (host != nullptr && host->in_run_loop) {
      win_stop_run_loop(host);
    }
    return;
  }
  if (host->window_close_requested) {
    win_stop_run_loop(host);
    return;
  }
  if (host->smoke_target_frames > 0 && !win_smoke_expects_blink(host) &&
      !host->stats.device_recovery_halted) {
    int32_t frames_done = host->stats.commit_calls - host->run_loop_start_commit_calls;
    if (frames_done < host->smoke_target_frames && !host->needs_frame) {
      host->needs_frame = 1;
    }
  }
  int32_t rendered = 0;
  (void)win_tick_vsync_with_recovery(host, &rendered);
  win_sync_vsync_timer(host);
  win_check_smoke_exit(host);
}

static int32_t win_dispatch_input_event(
    prism_windows_host_t *host,
    const prism_host_event_t *event) {
  if (host == nullptr || event == nullptr) {
    return PRISM_ERR_INVALID_ARG;
  }
  if (host->vsync_coalescing && event->tag != PRISM_EVENT_TAG_CLOSE) {
    return prism_windows_host_dispatch_event_only(host, event);
  }
  return prism_windows_host_dispatch_event(host, event);
}

static void teardown_graphics_device_and_backing(prism_windows_host_t *host) {
  if (host == nullptr) {
    return;
  }
  win_release_dxgi_swapchain(host);
  if (host->image_pool_initialized) {
    prism_image_pool_invalidate_all_native(&host->image_pool);
    host->image_device_generation += 1;
  }
  release_cached_solid_brushes(host);
  if (host->scratch_dc != nullptr) {
    host->scratch_dc->SetTarget(nullptr);
  }
  if (host->d2d_dc != nullptr) {
    host->d2d_dc->SetTarget(nullptr);
  }
  win_safe_release(host->backing_bitmap);
  win_safe_release(host->staging_tex);
  win_safe_release(host->backing_tex);
  win_safe_release(host->scratch_dc);
  win_safe_release(host->d2d_dc);
  win_safe_release(host->d2d_device);
  if (host->d3d_context != nullptr) {
    /* Force D3D11/WARP deferred destruction queue to drain immediately on teardown (OOS-01). */
    host->d3d_context->ClearState();
    host->d3d_context->Flush();
  }
  win_safe_release(host->d3d_context);
  win_safe_release(host->d3d_device);

  win_safe_release(host->wic_rt);
  win_safe_release(host->wic_bitmap);
  win_safe_release(host->wic_factory);

  win_safe_release(host->d2d_factory);
  host->device_valid = 0;
}

static int32_t create_d3d11_device_with_driver(
    D3D_DRIVER_TYPE driver_type,
    ID3D11Device **out_dev,
    ID3D11DeviceContext **out_ctx) {
  const D3D_FEATURE_LEVEL levels_full[] = {
      D3D_FEATURE_LEVEL_11_1,
      D3D_FEATURE_LEVEL_11_0,
      D3D_FEATURE_LEVEL_10_1,
      D3D_FEATURE_LEVEL_10_0,
  };
  D3D_FEATURE_LEVEL actual = D3D_FEATURE_LEVEL_11_0;
  HRESULT hr = D3D11CreateDevice(
      nullptr,
      driver_type,
      nullptr,
      D3D11_CREATE_DEVICE_BGRA_SUPPORT,
      levels_full,
      static_cast<UINT>(sizeof(levels_full) / sizeof(levels_full[0])),
      D3D11_SDK_VERSION,
      out_dev,
      &actual,
      out_ctx);
  if (hr == E_INVALIDARG) {
    hr = D3D11CreateDevice(
        nullptr,
        driver_type,
        nullptr,
        D3D11_CREATE_DEVICE_BGRA_SUPPORT,
        levels_full + 1,
        static_cast<UINT>((sizeof(levels_full) / sizeof(levels_full[0])) - 1),
        D3D11_SDK_VERSION,
        out_dev,
        &actual,
        out_ctx);
  }
  return (SUCCEEDED(hr) && *out_dev != nullptr && *out_ctx != nullptr)
             ? PRISM_OK
             : PRISM_ERR_OUT_OF_MEMORY;
}

static int32_t init_graphics_device(prism_windows_host_t *host) {
  D2D1_FACTORY_OPTIONS opts = {};
  HRESULT hr = D2D1CreateFactory(
      D2D1_FACTORY_TYPE_SINGLE_THREADED,
      __uuidof(ID2D1Factory1),
      &opts,
      reinterpret_cast<void **>(&host->d2d_factory));
  if (FAILED(hr) || host->d2d_factory == nullptr) {
    return PRISM_ERR_OUT_OF_MEMORY;
  }

  if (host->requested_backend != PRISM_WINDOWS_BACKEND_WIC) {
    D3D_DRIVER_TYPE candidates[2];
    int32_t candidate_count = 0;
    if (host->requested_backend == PRISM_WINDOWS_BACKEND_D3D11_HW) {
      candidates[candidate_count++] = D3D_DRIVER_TYPE_HARDWARE;
    } else if (host->requested_backend == PRISM_WINDOWS_BACKEND_D3D11_WARP) {
      candidates[candidate_count++] = D3D_DRIVER_TYPE_WARP;
    } else {
      candidates[candidate_count++] = D3D_DRIVER_TYPE_HARDWARE;
      candidates[candidate_count++] = D3D_DRIVER_TYPE_WARP;
    }

    for (int32_t i = 0; i < candidate_count; i++) {
      ID3D11Device *dev = nullptr;
      ID3D11DeviceContext *ctx = nullptr;
      if (create_d3d11_device_with_driver(candidates[i], &dev, &ctx) != PRISM_OK) {
        continue;
      }
      IDXGIDevice *dxgi_dev = nullptr;
      hr = dev->QueryInterface(__uuidof(IDXGIDevice), reinterpret_cast<void **>(&dxgi_dev));
      if (FAILED(hr) || dxgi_dev == nullptr) {
        win_safe_release(ctx);
        win_safe_release(dev);
        continue;
      }
      ID2D1Device *d2d_dev = nullptr;
      hr = host->d2d_factory->CreateDevice(dxgi_dev, &d2d_dev);
      win_safe_release(dxgi_dev);
      if (FAILED(hr) || d2d_dev == nullptr) {
        win_safe_release(ctx);
        win_safe_release(dev);
        continue;
      }
      ID2D1DeviceContext *d2d_dc = nullptr;
      hr = d2d_dev->CreateDeviceContext(D2D1_DEVICE_CONTEXT_OPTIONS_NONE, &d2d_dc);
      if (FAILED(hr) || d2d_dc == nullptr) {
        win_safe_release(d2d_dev);
        win_safe_release(ctx);
        win_safe_release(dev);
        continue;
      }
      ID2D1DeviceContext *scratch_dc = nullptr;
      hr = d2d_dev->CreateDeviceContext(D2D1_DEVICE_CONTEXT_OPTIONS_NONE, &scratch_dc);
      if (FAILED(hr) || scratch_dc == nullptr) {
        win_safe_release(d2d_dc);
        win_safe_release(d2d_dev);
        win_safe_release(ctx);
        win_safe_release(dev);
        continue;
      }

      host->d3d_device = dev;
      host->d3d_context = ctx;
      host->d2d_device = d2d_dev;
      host->d2d_dc = d2d_dc;
      host->scratch_dc = scratch_dc;
      host->active_backend = (candidates[i] == D3D_DRIVER_TYPE_HARDWARE)
                                 ? PRISM_WINDOWS_BACKEND_D3D11_HW
                                 : PRISM_WINDOWS_BACKEND_D3D11_WARP;
      host->stats.active_backend = host->active_backend;
      return PRISM_OK;
    }

    if (host->requested_backend == PRISM_WINDOWS_BACKEND_D3D11_HW ||
        host->requested_backend == PRISM_WINDOWS_BACKEND_D3D11_WARP) {
      return PRISM_ERR_OUT_OF_MEMORY;
    }
  }

  /* Fallback: IWICBitmap software render target. */
  hr = CoCreateInstance(
      CLSID_WICImagingFactory,
      nullptr,
      CLSCTX_INPROC_SERVER,
      __uuidof(IWICImagingFactory),
      reinterpret_cast<void **>(&host->wic_factory));
  if (FAILED(hr) || host->wic_factory == nullptr) {
    return PRISM_ERR_OUT_OF_MEMORY;
  }
  host->active_backend = PRISM_WINDOWS_BACKEND_WIC;
  host->stats.active_backend = host->active_backend;
  return PRISM_OK;
}

static void initialize_backing_with_bg(prism_windows_host_t *host) {
  ID2D1RenderTarget *rt = active_render_target(host);
  if (rt == nullptr) {
    return;
  }
  D2D1_COLOR_F bg = D2D1::ColorF(
      static_cast<FLOAT>(host->bg_r) / 255.0f,
      static_cast<FLOAT>(host->bg_g) / 255.0f,
      static_cast<FLOAT>(host->bg_b) / 255.0f,
      static_cast<FLOAT>(host->bg_a) / 255.0f);
  rt->BeginDraw();
  rt->SetTransform(D2D1::Matrix3x2F::Identity());
  /* Initial full-surface allocation clear ONLY (incremental frames NEVER call Clear). */
  rt->Clear(bg);
  (void)rt->EndDraw();
}

static int32_t allocate_backing_surface(
    prism_windows_host_t *host,
    double logical_w,
    double logical_h,
    double scale) {
  if (logical_w <= 0.0 || logical_h <= 0.0 || scale <= 0.0 ||
      !std::isfinite(logical_w) || !std::isfinite(logical_h) || !std::isfinite(scale)) {
    return PRISM_ERR_INVALID_ARG;
  }
  int32_t pw = static_cast<int32_t>(std::ceil(logical_w * scale));
  int32_t ph = static_cast<int32_t>(std::ceil(logical_h * scale));
  if (pw < 1) pw = 1;
  if (ph < 1) ph = 1;

  FLOAT dpi = static_cast<FLOAT>(96.0 * scale);

  if (host->d2d_dc != nullptr && host->d3d_device != nullptr) {
    D3D11_TEXTURE2D_DESC desc = {};
    desc.Width = static_cast<UINT>(pw);
    desc.Height = static_cast<UINT>(ph);
    desc.MipLevels = 1;
    desc.ArraySize = 1;
    desc.Format = DXGI_FORMAT_B8G8R8A8_UNORM;
    desc.SampleDesc.Count = 1;
    desc.SampleDesc.Quality = 0;
    desc.Usage = D3D11_USAGE_DEFAULT;
    desc.BindFlags = D3D11_BIND_RENDER_TARGET | D3D11_BIND_SHADER_RESOURCE;

    ID3D11Texture2D *new_tex = nullptr;
    HRESULT hr = host->d3d_device->CreateTexture2D(&desc, nullptr, &new_tex);
    if (FAILED(hr) || new_tex == nullptr) {
      return PRISM_ERR_OUT_OF_MEMORY;
    }

    D3D11_TEXTURE2D_DESC stage_desc = desc;
    stage_desc.Usage = D3D11_USAGE_STAGING;
    stage_desc.BindFlags = 0;
    stage_desc.CPUAccessFlags = D3D11_CPU_ACCESS_READ;

    ID3D11Texture2D *new_staging = nullptr;
    hr = host->d3d_device->CreateTexture2D(&stage_desc, nullptr, &new_staging);
    if (FAILED(hr) || new_staging == nullptr) {
      win_safe_release(new_tex);
      return PRISM_ERR_OUT_OF_MEMORY;
    }

    IDXGISurface *dxgi_surface = nullptr;
    hr = new_tex->QueryInterface(__uuidof(IDXGISurface), reinterpret_cast<void **>(&dxgi_surface));
    if (FAILED(hr) || dxgi_surface == nullptr) {
      win_safe_release(new_staging);
      win_safe_release(new_tex);
      return PRISM_ERR_OUT_OF_MEMORY;
    }

    D2D1_BITMAP_PROPERTIES1 bp = D2D1::BitmapProperties1(
        D2D1_BITMAP_OPTIONS_TARGET,
        D2D1::PixelFormat(DXGI_FORMAT_B8G8R8A8_UNORM, D2D1_ALPHA_MODE_PREMULTIPLIED),
        dpi,
        dpi);
    ID2D1Bitmap1 *new_bitmap = nullptr;
    hr = host->d2d_dc->CreateBitmapFromDxgiSurface(dxgi_surface, &bp, &new_bitmap);
    win_safe_release(dxgi_surface);
    if (FAILED(hr) || new_bitmap == nullptr) {
      win_safe_release(new_staging);
      win_safe_release(new_tex);
      return PRISM_ERR_OUT_OF_MEMORY;
    }

    host->d2d_dc->SetTarget(nullptr);
    win_safe_release(host->backing_bitmap);
    win_safe_release(host->staging_tex);
    win_safe_release(host->backing_tex);
    if (host->d3d_context != nullptr) {
      /* Drain deferred destruction of replaced backing/staging textures (e.g., 4K -> 1000x600). */
      host->d3d_context->Flush();
    }

    host->backing_tex = new_tex;
    host->staging_tex = new_staging;
    host->backing_bitmap = new_bitmap;
    host->d2d_dc->SetTarget(host->backing_bitmap);
    host->d2d_dc->SetDpi(dpi, dpi);
    host->d2d_dc->SetTextAntialiasMode(D2D1_TEXT_ANTIALIAS_MODE_GRAYSCALE);
    if (host->scratch_dc != nullptr) {
      host->scratch_dc->SetDpi(dpi, dpi);
      host->scratch_dc->SetTextAntialiasMode(D2D1_TEXT_ANTIALIAS_MODE_GRAYSCALE);
    }
    if (host->dxgi_swapchain != nullptr) {
      win_resize_dxgi_swapchain(host, pw, ph);
    }
  } else if (host->wic_factory != nullptr && host->d2d_factory != nullptr) {
    IWICBitmap *new_wic_bmp = nullptr;
    HRESULT hr = host->wic_factory->CreateBitmap(
        static_cast<UINT>(pw),
        static_cast<UINT>(ph),
        GUID_WICPixelFormat32bppPBGRA,
        WICBitmapCacheOnLoad,
        &new_wic_bmp);
    if (FAILED(hr) || new_wic_bmp == nullptr) {
      return PRISM_ERR_OUT_OF_MEMORY;
    }

    D2D1_RENDER_TARGET_PROPERTIES rt_props = D2D1::RenderTargetProperties(
        D2D1_RENDER_TARGET_TYPE_SOFTWARE,
        D2D1::PixelFormat(DXGI_FORMAT_B8G8R8A8_UNORM, D2D1_ALPHA_MODE_PREMULTIPLIED),
        dpi,
        dpi);
    ID2D1RenderTarget *new_wic_rt = nullptr;
    hr = host->d2d_factory->CreateWicBitmapRenderTarget(new_wic_bmp, rt_props, &new_wic_rt);
    if (FAILED(hr) || new_wic_rt == nullptr) {
      win_safe_release(new_wic_bmp);
      return PRISM_ERR_OUT_OF_MEMORY;
    }
    new_wic_rt->SetTextAntialiasMode(D2D1_TEXT_ANTIALIAS_MODE_GRAYSCALE);

    /* Release render-target-bound cached solid brush & image bitmaps before swapping WIC RT. */
    if (host->image_pool_initialized) {
      prism_image_pool_invalidate_all_native(&host->image_pool);
      host->image_device_generation += 1;
    }
    release_cached_solid_brushes(host);

    win_safe_release(host->wic_rt);
    win_safe_release(host->wic_bitmap);
    host->wic_bitmap = new_wic_bmp;
    host->wic_rt = new_wic_rt;
  } else {
    return PRISM_ERR_INVALID_VALUE;
  }

  host->logical_width = logical_w;
  host->logical_height = logical_h;
  host->scale_factor = scale;
  host->phys_width = pw;
  host->phys_height = ph;
  host->device_valid = 1;
  host->last_device_hr = S_OK;

  initialize_backing_with_bg(host);
  return PRISM_OK;
}

/* ---- Direct2D geometry & style helpers ---- */

static double corner_edge_scale_ratio(double edge_len, double r1, double r2) {
  double sum = r1 + r2;
  if (!(sum > edge_len) || !(sum > 0.0)) {
    return 1.0;
  }
  double ratio = edge_len / sum;
  return (std::isfinite(ratio) && ratio > 0.0) ? ratio : 0.0;
}

static prism_corner_radii_t compute_effective_corner_radii(const prism_rounded_rect_t *rr) {
  prism_corner_radii_t out = {};
  if (rr == nullptr || !(rr->rect.width > 0.0) || !(rr->rect.height > 0.0) ||
      !std::isfinite(rr->rect.width) || !std::isfinite(rr->rect.height)) {
    return out;
  }
  double w = rr->rect.width;
  double h = rr->rect.height;
  double tlx = (std::isfinite(rr->radii.top_left.x) && rr->radii.top_left.x > 0.0)
                   ? rr->radii.top_left.x
                   : 0.0;
  double tly = (std::isfinite(rr->radii.top_left.y) && rr->radii.top_left.y > 0.0)
                   ? rr->radii.top_left.y
                   : 0.0;
  double trx = (std::isfinite(rr->radii.top_right.x) && rr->radii.top_right.x > 0.0)
                   ? rr->radii.top_right.x
                   : 0.0;
  double try_ = (std::isfinite(rr->radii.top_right.y) && rr->radii.top_right.y > 0.0)
                    ? rr->radii.top_right.y
                    : 0.0;
  double brx = (std::isfinite(rr->radii.bottom_right.x) && rr->radii.bottom_right.x > 0.0)
                   ? rr->radii.bottom_right.x
                   : 0.0;
  double bry = (std::isfinite(rr->radii.bottom_right.y) && rr->radii.bottom_right.y > 0.0)
                   ? rr->radii.bottom_right.y
                   : 0.0;
  double blx = (std::isfinite(rr->radii.bottom_left.x) && rr->radii.bottom_left.x > 0.0)
                   ? rr->radii.bottom_left.x
                   : 0.0;
  double bly = (std::isfinite(rr->radii.bottom_left.y) && rr->radii.bottom_left.y > 0.0)
                   ? rr->radii.bottom_left.y
                   : 0.0;

  if (tlx <= 0.0 || tly <= 0.0) { tlx = 0.0; tly = 0.0; }
  if (trx <= 0.0 || try_ <= 0.0) { trx = 0.0; try_ = 0.0; }
  if (brx <= 0.0 || bry <= 0.0) { brx = 0.0; bry = 0.0; }
  if (blx <= 0.0 || bly <= 0.0) { blx = 0.0; bly = 0.0; }

  double scale = 1.0;
  double r_top = corner_edge_scale_ratio(w, tlx, trx);
  if (r_top < scale) scale = r_top;
  double r_bottom = corner_edge_scale_ratio(w, blx, brx);
  if (r_bottom < scale) scale = r_bottom;
  double r_left = corner_edge_scale_ratio(h, tly, bly);
  if (r_left < scale) scale = r_left;
  double r_right = corner_edge_scale_ratio(h, try_, bry);
  if (r_right < scale) scale = r_right;
  if (!(scale > 0.0) || !std::isfinite(scale)) {
    return out;
  }

  out.top_left.x = std::fmin(tlx * scale, w);
  out.top_left.y = std::fmin(tly * scale, h);
  out.top_right.x = std::fmin(trx * scale, w);
  out.top_right.y = std::fmin(try_ * scale, h);
  out.bottom_right.x = std::fmin(brx * scale, w);
  out.bottom_right.y = std::fmin(bry * scale, h);
  out.bottom_left.x = std::fmin(blx * scale, w);
  out.bottom_left.y = std::fmin(bly * scale, h);
  return out;
}

static bool corner_radii_is_uniform(const prism_corner_radii_t *r) {
  if (r == nullptr) {
    return true;
  }
  const double rx = r->top_left.x;
  const double ry = r->top_left.y;
  return r->top_right.x == rx && r->top_right.y == ry &&
         r->bottom_right.x == rx && r->bottom_right.y == ry &&
         r->bottom_left.x == rx && r->bottom_left.y == ry;
}

static ID2D1Geometry *create_rounded_rect_geometry(
    ID2D1Factory1 *factory,
    const prism_rounded_rect_t *rr) {
  if (factory == nullptr || rr == nullptr || rr->rect.width <= 0.0 || rr->rect.height <= 0.0) {
    return nullptr;
  }
  double x = rr->rect.x;
  double y = rr->rect.y;
  double w = rr->rect.width;
  double h = rr->rect.height;
  prism_corner_radii_t eff = compute_effective_corner_radii(rr);

  if (corner_radii_is_uniform(&eff)) {
    ID2D1RoundedRectangleGeometry *geom = nullptr;
    HRESULT hr = factory->CreateRoundedRectangleGeometry(
        D2D1::RoundedRect(
            D2D1::RectF(
                static_cast<FLOAT>(x),
                static_cast<FLOAT>(y),
                static_cast<FLOAT>(x + w),
                static_cast<FLOAT>(y + h)),
            static_cast<FLOAT>(eff.top_left.x),
            static_cast<FLOAT>(eff.top_left.y)),
        &geom);
    return SUCCEEDED(hr) ? geom : nullptr;
  }

  double tlx = eff.top_left.x;
  double tly = eff.top_left.y;
  double trx = eff.top_right.x;
  double try_ = eff.top_right.y;
  double brx = eff.bottom_right.x;
  double bry = eff.bottom_right.y;
  double blx = eff.bottom_left.x;
  double bly = eff.bottom_left.y;

  const double k = 0.5522847498307936;
  ID2D1PathGeometry *path = nullptr;
  if (FAILED(factory->CreatePathGeometry(&path)) || path == nullptr) {
    return nullptr;
  }
  ID2D1GeometrySink *sink = nullptr;
  if (FAILED(path->Open(&sink)) || sink == nullptr) {
    win_safe_release(path);
    return nullptr;
  }
  sink->SetFillMode(D2D1_FILL_MODE_WINDING);
  sink->BeginFigure(
      D2D1::Point2F(static_cast<FLOAT>(x + tlx), static_cast<FLOAT>(y)),
      D2D1_FIGURE_BEGIN_FILLED);
  sink->AddLine(D2D1::Point2F(static_cast<FLOAT>(x + w - trx), static_cast<FLOAT>(y)));
  if (trx > 0.0 && try_ > 0.0) {
    sink->AddBezier(D2D1::BezierSegment(
        D2D1::Point2F(static_cast<FLOAT>(x + w - trx * (1.0 - k)), static_cast<FLOAT>(y)),
        D2D1::Point2F(static_cast<FLOAT>(x + w), static_cast<FLOAT>(y + try_ * (1.0 - k))),
        D2D1::Point2F(static_cast<FLOAT>(x + w), static_cast<FLOAT>(y + try_))));
  }
  sink->AddLine(D2D1::Point2F(static_cast<FLOAT>(x + w), static_cast<FLOAT>(y + h - bry)));
  if (brx > 0.0 && bry > 0.0) {
    sink->AddBezier(D2D1::BezierSegment(
        D2D1::Point2F(static_cast<FLOAT>(x + w), static_cast<FLOAT>(y + h - bry * (1.0 - k))),
        D2D1::Point2F(static_cast<FLOAT>(x + w - brx * (1.0 - k)), static_cast<FLOAT>(y + h)),
        D2D1::Point2F(static_cast<FLOAT>(x + w - brx), static_cast<FLOAT>(y + h))));
  }
  sink->AddLine(D2D1::Point2F(static_cast<FLOAT>(x + blx), static_cast<FLOAT>(y + h)));
  if (blx > 0.0 && bly > 0.0) {
    sink->AddBezier(D2D1::BezierSegment(
        D2D1::Point2F(static_cast<FLOAT>(x + blx * (1.0 - k)), static_cast<FLOAT>(y + h)),
        D2D1::Point2F(static_cast<FLOAT>(x), static_cast<FLOAT>(y + h - bly * (1.0 - k))),
        D2D1::Point2F(static_cast<FLOAT>(x), static_cast<FLOAT>(y + h - bly))));
  }
  sink->AddLine(D2D1::Point2F(static_cast<FLOAT>(x), static_cast<FLOAT>(y + tly)));
  if (tlx > 0.0 && tly > 0.0) {
    sink->AddBezier(D2D1::BezierSegment(
        D2D1::Point2F(static_cast<FLOAT>(x), static_cast<FLOAT>(y + tly * (1.0 - k))),
        D2D1::Point2F(static_cast<FLOAT>(x + tlx * (1.0 - k)), static_cast<FLOAT>(y)),
        D2D1::Point2F(static_cast<FLOAT>(x + tlx), static_cast<FLOAT>(y))));
  }
  sink->EndFigure(D2D1_FIGURE_END_CLOSED);
  HRESULT hr = sink->Close();
  win_safe_release(sink);
  if (FAILED(hr)) {
    win_safe_release(path);
    return nullptr;
  }
  return path;
}

static ID2D1StrokeStyle *create_stroke_style(
    ID2D1Factory1 *factory,
    const prism_locus_op_t *op) {
  D2D1_CAP_STYLE cap = D2D1_CAP_STYLE_FLAT;
  if (op->stroke_cap == 1) cap = D2D1_CAP_STYLE_ROUND;
  else if (op->stroke_cap == 2) cap = D2D1_CAP_STYLE_SQUARE;

  D2D1_LINE_JOIN join = D2D1_LINE_JOIN_MITER;
  if (op->stroke_join == 1) join = D2D1_LINE_JOIN_ROUND;
  else if (op->stroke_join == 2) join = D2D1_LINE_JOIN_BEVEL;

  D2D1_STROKE_STYLE_PROPERTIES props = D2D1::StrokeStyleProperties(
      cap,
      cap,
      cap,
      join,
      static_cast<FLOAT>(op->stroke_miter_limit > 0.0 ? op->stroke_miter_limit : 10.0),
      D2D1_DASH_STYLE_SOLID,
      0.0f);
  ID2D1StrokeStyle *style = nullptr;
  HRESULT hr = factory->CreateStrokeStyle(props, nullptr, 0, &style);
  return SUCCEEDED(hr) ? style : nullptr;
}

static void push_rt_layer(
    ID2D1DeviceContext *dc,
    ID2D1RenderTarget *rt,
    const D2D1_RECT_F &bounds,
    ID2D1Geometry *mask_geom,
    D2D1_ANTIALIAS_MODE mask_aa,
    FLOAT opacity,
    D2D1_LAYER_OPTIONS1 opts1) {
  if (dc != nullptr) {
    D2D1_LAYER_PARAMETERS1 lp = D2D1::LayerParameters1(
        bounds,
        mask_geom,
        mask_aa,
        D2D1::IdentityMatrix(),
        opacity,
        nullptr,
        opts1);
    dc->PushLayer(lp, nullptr);
  } else {
    D2D1_LAYER_PARAMETERS lp = D2D1::LayerParameters(
        bounds,
        mask_geom,
        mask_aa,
        D2D1::IdentityMatrix(),
        opacity,
        nullptr,
        D2D1_LAYER_OPTIONS_NONE);
    rt->PushLayer(lp, nullptr);
  }
}

static void push_host_layer(
    prism_windows_host_t *host,
    ID2D1RenderTarget *rt,
    const D2D1_RECT_F &bounds,
    ID2D1Geometry *mask_geom,
    D2D1_ANTIALIAS_MODE mask_aa,
    FLOAT opacity,
    D2D1_LAYER_OPTIONS1 opts1) {
  ID2D1DeviceContext *dc = (rt == host->d2d_dc) ? host->d2d_dc : nullptr;
  push_rt_layer(dc, rt, bounds, mask_geom, mask_aa, opacity, opts1);
}

static bool corner_radii_has_any_radius(const prism_corner_radii_t *r) {
  if (r == nullptr) {
    return false;
  }
  return (r->top_left.x > 0.0 && r->top_left.y > 0.0) ||
         (r->top_right.x > 0.0 && r->top_right.y > 0.0) ||
         (r->bottom_right.x > 0.0 && r->bottom_right.y > 0.0) ||
         (r->bottom_left.x > 0.0 && r->bottom_left.y > 0.0);
}

static prism_vec2_t adjust_corner_radius(prism_vec2_t c, double delta) {
  prism_vec2_t out = {0.0, 0.0};
  if (delta >= 0.0) {
    if (c.x > 0.0 && c.y > 0.0) {
      out.x = c.x + delta;
      out.y = c.y + delta;
    }
  } else {
    double nx = c.x + delta;
    double ny = c.y + delta;
    if (nx > 0.0 && ny > 0.0) {
      out.x = nx;
      out.y = ny;
    }
  }
  return out;
}

static bool inflate_rounded_rect(
    const prism_rounded_rect_t *rr,
    double delta,
    prism_rounded_rect_t *out) {
  if (rr == nullptr || out == nullptr || rr->rect.width <= 0.0 || rr->rect.height <= 0.0) {
    return false;
  }
  double nw = rr->rect.width + 2.0 * delta;
  double nh = rr->rect.height + 2.0 * delta;
  if (!(nw > 0.0) || !(nh > 0.0) || !std::isfinite(nw) || !std::isfinite(nh)) {
    return false;
  }
  prism_corner_radii_t eff = compute_effective_corner_radii(rr);
  out->rect.x = rr->rect.x - delta;
  out->rect.y = rr->rect.y - delta;
  out->rect.width = nw;
  out->rect.height = nh;
  out->radii.top_left = adjust_corner_radius(eff.top_left, delta);
  out->radii.top_right = adjust_corner_radius(eff.top_right, delta);
  out->radii.bottom_right = adjust_corner_radius(eff.bottom_right, delta);
  out->radii.bottom_left = adjust_corner_radius(eff.bottom_left, delta);
  return true;
}

static ID2D1PathGeometry *create_path_geometry_from_op(
    ID2D1Factory1 *factory,
    const prism_locus_op_t *op,
    bool *out_has_closed_subpath,
    bool *out_is_empty) {
  if (out_has_closed_subpath != nullptr) *out_has_closed_subpath = false;
  if (out_is_empty != nullptr) *out_is_empty = true;
  if (factory == nullptr || op == nullptr || op->path_command_count <= 0 ||
      op->path_commands_le_bytes == nullptr) {
    return nullptr;
  }
  ID2D1PathGeometry *path = nullptr;
  if (FAILED(factory->CreatePathGeometry(&path)) || path == nullptr) {
    return nullptr;
  }
  ID2D1GeometrySink *sink = nullptr;
  if (FAILED(path->Open(&sink)) || sink == nullptr) {
    win_safe_release(path);
    return nullptr;
  }
  sink->SetFillMode(
      (op->path_fill_rule == PRISM_FILL_RULE_EVEN_ODD)
          ? D2D1_FILL_MODE_ALTERNATE
          : D2D1_FILL_MODE_WINDING);

  prism_locus_path_cursor_t pcur;
  prism_locus_path_cursor_init(&pcur, op);
  prism_locus_path_cmd_t cmd;
  bool in_figure = false;
  bool has_cursor = false;
  bool has_closed = false;
  bool any_figure = false;
  prism_vec2_t current = {0.0, 0.0};
  prism_vec2_t fig_start = {0.0, 0.0};
  int32_t step = 0;

  while ((step = prism_locus_path_next_cmd(&pcur, &cmd)) == 1) {
    switch (cmd.tag) {
      case PRISM_PATH_CMD_MOVE_TO:
        if (in_figure) {
          sink->EndFigure(D2D1_FIGURE_END_OPEN);
          in_figure = false;
        }
        sink->BeginFigure(
            D2D1::Point2F(static_cast<FLOAT>(cmd.p0.x), static_cast<FLOAT>(cmd.p0.y)),
            D2D1_FIGURE_BEGIN_FILLED);
        in_figure = true;
        any_figure = true;
        current = cmd.p0;
        fig_start = cmd.p0;
        has_cursor = true;
        break;

      case PRISM_PATH_CMD_LINE_TO:
        if (!in_figure) {
          if (has_cursor) {
            sink->BeginFigure(
                D2D1::Point2F(static_cast<FLOAT>(current.x), static_cast<FLOAT>(current.y)),
                D2D1_FIGURE_BEGIN_FILLED);
            sink->AddLine(
                D2D1::Point2F(static_cast<FLOAT>(cmd.p0.x), static_cast<FLOAT>(cmd.p0.y)));
            fig_start = current;
            current = cmd.p0;
            in_figure = true;
            any_figure = true;
          } else {
            sink->BeginFigure(
                D2D1::Point2F(static_cast<FLOAT>(cmd.p0.x), static_cast<FLOAT>(cmd.p0.y)),
                D2D1_FIGURE_BEGIN_FILLED);
            fig_start = cmd.p0;
            current = cmd.p0;
            in_figure = true;
            any_figure = true;
            has_cursor = true;
          }
        } else {
          sink->AddLine(
              D2D1::Point2F(static_cast<FLOAT>(cmd.p0.x), static_cast<FLOAT>(cmd.p0.y)));
          current = cmd.p0;
        }
        break;

      case PRISM_PATH_CMD_QUAD_TO:
        if (!in_figure) {
          prism_vec2_t st = has_cursor ? current : prism_vec2_t{0.0, 0.0};
          sink->BeginFigure(
              D2D1::Point2F(static_cast<FLOAT>(st.x), static_cast<FLOAT>(st.y)),
              D2D1_FIGURE_BEGIN_FILLED);
          fig_start = st;
          current = st;
          in_figure = true;
          any_figure = true;
          has_cursor = true;
        }
        sink->AddQuadraticBezier(D2D1::QuadraticBezierSegment(
            D2D1::Point2F(static_cast<FLOAT>(cmd.p0.x), static_cast<FLOAT>(cmd.p0.y)),
            D2D1::Point2F(static_cast<FLOAT>(cmd.p1.x), static_cast<FLOAT>(cmd.p1.y))));
        current = cmd.p1;
        break;

      case PRISM_PATH_CMD_CUBIC_TO:
        if (!in_figure) {
          prism_vec2_t st = has_cursor ? current : prism_vec2_t{0.0, 0.0};
          sink->BeginFigure(
              D2D1::Point2F(static_cast<FLOAT>(st.x), static_cast<FLOAT>(st.y)),
              D2D1_FIGURE_BEGIN_FILLED);
          fig_start = st;
          current = st;
          in_figure = true;
          any_figure = true;
          has_cursor = true;
        }
        sink->AddBezier(D2D1::BezierSegment(
            D2D1::Point2F(static_cast<FLOAT>(cmd.p0.x), static_cast<FLOAT>(cmd.p0.y)),
            D2D1::Point2F(static_cast<FLOAT>(cmd.p1.x), static_cast<FLOAT>(cmd.p1.y)),
            D2D1::Point2F(static_cast<FLOAT>(cmd.p2.x), static_cast<FLOAT>(cmd.p2.y))));
        current = cmd.p2;
        break;

      case PRISM_PATH_CMD_CLOSE:
        if (in_figure) {
          sink->EndFigure(D2D1_FIGURE_END_CLOSED);
          in_figure = false;
          current = fig_start;
          has_closed = true;
        }
        break;

      default:
        break;
    }
  }
  if (in_figure) {
    sink->EndFigure(D2D1_FIGURE_END_OPEN);
  }
  HRESULT close_hr = sink->Close();
  win_safe_release(sink);
  if (step < 0 || FAILED(close_hr)) {
    win_safe_release(path);
    return nullptr;
  }
  if (out_has_closed_subpath != nullptr) *out_has_closed_subpath = has_closed;
  if (out_is_empty != nullptr) *out_is_empty = !any_figure;
  return path;
}

static ID2D1PathGeometry *create_excluded_geometry(
    ID2D1Factory1 *factory,
    const D2D1_RECT_F &outer_rect,
    ID2D1Geometry *inner_geom) {
  if (factory == nullptr || inner_geom == nullptr) {
    return nullptr;
  }
  ID2D1RectangleGeometry *outer_geom = nullptr;
  if (FAILED(factory->CreateRectangleGeometry(outer_rect, &outer_geom)) || outer_geom == nullptr) {
    return nullptr;
  }
  ID2D1PathGeometry *result = nullptr;
  if (FAILED(factory->CreatePathGeometry(&result)) || result == nullptr) {
    win_safe_release(outer_geom);
    return nullptr;
  }
  ID2D1GeometrySink *sink = nullptr;
  if (FAILED(result->Open(&sink)) || sink == nullptr) {
    win_safe_release(result);
    win_safe_release(outer_geom);
    return nullptr;
  }
  HRESULT hr = outer_geom->CombineWithGeometry(
      inner_geom, D2D1_COMBINE_MODE_EXCLUDE, nullptr, sink);
  HRESULT close_hr = sink->Close();
  win_safe_release(sink);
  win_safe_release(outer_geom);
  if (FAILED(hr) || FAILED(close_hr)) {
    win_safe_release(result);
    return nullptr;
  }
  return result;
}

static ID2D1Brush *acquire_paint_brush(
    prism_windows_host_t *host,
    ID2D1RenderTarget *rt,
    ID2D1SolidColorBrush **solid_slot_override,
    const prism_locus_op_t *op,
    bool *out_should_release) {
  if (out_should_release != nullptr) *out_should_release = false;
  if (host == nullptr || rt == nullptr || op == nullptr || op->paint_kind == PRISM_PAINT_NONE) {
    return nullptr;
  }
  if (op->paint_kind == PRISM_PAINT_SOLID) {
    if (op->color.a <= 0.0) {
      return nullptr;
    }
    return acquire_cached_solid_brush(
        host,
        rt,
        solid_slot_override,
        D2D1::ColorF(
            static_cast<FLOAT>(op->color.r),
            static_cast<FLOAT>(op->color.g),
            static_cast<FLOAT>(op->color.b),
            static_cast<FLOAT>(op->color.a)));
  }

  if (op->paint_kind == PRISM_PAINT_LINEAR_GRADIENT ||
      op->paint_kind == PRISM_PAINT_RADIAL_GRADIENT) {
    if (op->gradient_stop_count <= 0 || op->gradient_stops_le_bytes == nullptr) {
      return nullptr;
    }
    if (op->paint_kind == PRISM_PAINT_RADIAL_GRADIENT && op->gradient_radius <= 0.0) {
      return nullptr;
    }

    int32_t raw_n = op->gradient_stop_count;
    std::vector<D2D1_GRADIENT_STOP> stops;
    stops.reserve(static_cast<size_t>(raw_n == 1 ? 2 : raw_n));
    bool has_visible = false;

    if (raw_n == 1) {
      double off0 = 0.0;
      prism_color_t c0 = {};
      if (prism_locus_op_gradient_stop(op, 0, &off0, &c0) != PRISM_OK) {
        return nullptr;
      }
      if (c0.a > 0.0) has_visible = true;
      D2D1_COLOR_F dc = D2D1::ColorF(
          static_cast<FLOAT>(c0.r),
          static_cast<FLOAT>(c0.g),
          static_cast<FLOAT>(c0.b),
          static_cast<FLOAT>(c0.a));
      stops.push_back(D2D1::GradientStop(0.0f, dc));
      stops.push_back(D2D1::GradientStop(1.0f, dc));
    } else {
      for (int32_t i = 0; i < raw_n; i++) {
        double off = 0.0;
        prism_color_t c = {};
        if (prism_locus_op_gradient_stop(op, i, &off, &c) != PRISM_OK) {
          return nullptr;
        }
        if (off < 0.0) off = 0.0;
        else if (off > 1.0) off = 1.0;
        if (c.a > 0.0) has_visible = true;
        stops.push_back(D2D1::GradientStop(
            static_cast<FLOAT>(off),
            D2D1::ColorF(
                static_cast<FLOAT>(c.r),
                static_cast<FLOAT>(c.g),
                static_cast<FLOAT>(c.b),
                static_cast<FLOAT>(c.a))));
      }
    }
    if (!has_visible || stops.empty()) {
      return nullptr;
    }

    ID2D1GradientStopCollection *stop_coll = nullptr;
    HRESULT hr = rt->CreateGradientStopCollection(
        stops.data(),
        static_cast<UINT32>(stops.size()),
        D2D1_GAMMA_2_2,
        D2D1_EXTEND_MODE_CLAMP,
        &stop_coll);
    if (FAILED(hr) || stop_coll == nullptr) {
      return nullptr;
    }

    ID2D1Brush *grad_brush = nullptr;
    if (op->paint_kind == PRISM_PAINT_LINEAR_GRADIENT) {
      ID2D1LinearGradientBrush *lb = nullptr;
      D2D1_LINEAR_GRADIENT_BRUSH_PROPERTIES props = D2D1::LinearGradientBrushProperties(
          D2D1::Point2F(
              static_cast<FLOAT>(op->gradient_start.x),
              static_cast<FLOAT>(op->gradient_start.y)),
          D2D1::Point2F(
              static_cast<FLOAT>(op->gradient_end.x),
              static_cast<FLOAT>(op->gradient_end.y)));
      hr = rt->CreateLinearGradientBrush(props, stop_coll, &lb);
      if (SUCCEEDED(hr) && lb != nullptr) {
        grad_brush = lb;
      }
    } else {
      ID2D1RadialGradientBrush *rb = nullptr;
      FLOAT rad = static_cast<FLOAT>(op->gradient_radius);
      D2D1_RADIAL_GRADIENT_BRUSH_PROPERTIES props = D2D1::RadialGradientBrushProperties(
          D2D1::Point2F(
              static_cast<FLOAT>(op->gradient_center.x),
              static_cast<FLOAT>(op->gradient_center.y)),
          D2D1::Point2F(0.0f, 0.0f),
          rad,
          rad);
      hr = rt->CreateRadialGradientBrush(props, stop_coll, &rb);
      if (SUCCEEDED(hr) && rb != nullptr) {
        grad_brush = rb;
      }
    }
    win_safe_release(stop_coll);
    if (grad_brush != nullptr && out_should_release != nullptr) {
      *out_should_release = true;
    }
    return grad_brush;
  }
  return nullptr;
}

static void draw_rect_fill_win(
    prism_windows_host_t *host,
    ID2D1RenderTarget *rt,
    ID2D1SolidColorBrush **solid_slot,
    const prism_locus_op_t *op) {
  if (op->rect.width <= 0.0 || op->rect.height <= 0.0) {
    return;
  }
  bool should_release = false;
  ID2D1Brush *brush = acquire_paint_brush(host, rt, solid_slot, op, &should_release);
  if (brush == nullptr) {
    return;
  }
  /*
   * D-06: Use D2D1_ANTIALIAS_MODE_ALIASED for pixel-snapped axis-aligned
   * solid rectangles so adjacent fractional-DPI boxes (e.g. 50.5px @ 1.25x)
   * never produce 1px antialiased subpixel background seams.
   */
  D2D1_MATRIX_3X2_F cur_xf;
  rt->GetTransform(&cur_xf);
  bool axis_aligned = (cur_xf._12 == 0.0f && cur_xf._21 == 0.0f);
  D2D1_ANTIALIAS_MODE prev_aa = rt->GetAntialiasMode();
  if (axis_aligned && op->paint_kind == PRISM_PAINT_SOLID) {
    rt->SetAntialiasMode(D2D1_ANTIALIAS_MODE_ALIASED);
  }
  rt->FillRectangle(
      D2D1::RectF(
          static_cast<FLOAT>(op->rect.x),
          static_cast<FLOAT>(op->rect.y),
          static_cast<FLOAT>(op->rect.x + op->rect.width),
          static_cast<FLOAT>(op->rect.y + op->rect.height)),
      brush);
  if (axis_aligned && op->paint_kind == PRISM_PAINT_SOLID) {
    rt->SetAntialiasMode(prev_aa);
  }
  if (should_release) {
    brush->Release();
  }
}

static void draw_rect_stroke_aligned_win(
    prism_windows_host_t *host,
    ID2D1RenderTarget *rt,
    ID2D1SolidColorBrush **solid_slot,
    const prism_locus_op_t *op) {
  double w = op->rect.width;
  double h = op->rect.height;
  double sw = op->stroke_width;
  if (w <= 0.0 || h <= 0.0 || sw <= 0.0) {
    return;
  }
  bool should_release = false;
  ID2D1Brush *brush = acquire_paint_brush(host, rt, solid_slot, op, &should_release);
  if (brush == nullptr) {
    return;
  }
  if (op->stroke_alignment == PRISM_STROKE_ALIGN_INSIDE) {
    if (sw * 2.0 >= w || sw * 2.0 >= h) {
      rt->FillRectangle(
          D2D1::RectF(
              static_cast<FLOAT>(op->rect.x),
              static_cast<FLOAT>(op->rect.y),
              static_cast<FLOAT>(op->rect.x + w),
              static_cast<FLOAT>(op->rect.y + h)),
          brush);
    } else {
      double half = sw * 0.5;
      ID2D1StrokeStyle *style = create_stroke_style(host->d2d_factory, op);
      rt->DrawRectangle(
          D2D1::RectF(
              static_cast<FLOAT>(op->rect.x + half),
              static_cast<FLOAT>(op->rect.y + half),
              static_cast<FLOAT>(op->rect.x + w - half),
              static_cast<FLOAT>(op->rect.y + h - half)),
          brush,
          static_cast<FLOAT>(sw),
          style);
      win_safe_release(style);
    }
  } else if (op->stroke_alignment == PRISM_STROKE_ALIGN_OUTSIDE) {
    double half = sw * 0.5;
    ID2D1StrokeStyle *style = create_stroke_style(host->d2d_factory, op);
    rt->DrawRectangle(
        D2D1::RectF(
            static_cast<FLOAT>(op->rect.x - half),
            static_cast<FLOAT>(op->rect.y - half),
            static_cast<FLOAT>(op->rect.x + w + half),
            static_cast<FLOAT>(op->rect.y + h + half)),
        brush,
        static_cast<FLOAT>(sw),
        style);
    win_safe_release(style);
  } else {
    ID2D1StrokeStyle *style = create_stroke_style(host->d2d_factory, op);
    rt->DrawRectangle(
        D2D1::RectF(
            static_cast<FLOAT>(op->rect.x),
            static_cast<FLOAT>(op->rect.y),
            static_cast<FLOAT>(op->rect.x + w),
            static_cast<FLOAT>(op->rect.y + h)),
        brush,
        static_cast<FLOAT>(sw),
        style);
    win_safe_release(style);
  }
  if (should_release) {
    brush->Release();
  }
}

static void draw_rounded_rect_fill_win(
    prism_windows_host_t *host,
    ID2D1RenderTarget *rt,
    ID2D1SolidColorBrush **solid_slot,
    const prism_locus_op_t *op) {
  if (op->rounded_rect.rect.width <= 0.0 || op->rounded_rect.rect.height <= 0.0) {
    return;
  }
  bool should_release = false;
  ID2D1Brush *brush = acquire_paint_brush(host, rt, solid_slot, op, &should_release);
  if (brush == nullptr) {
    return;
  }
  prism_corner_radii_t eff = compute_effective_corner_radii(&op->rounded_rect);
  if (corner_radii_is_uniform(&eff)) {
    rt->FillRoundedRectangle(
        D2D1::RoundedRect(
            D2D1::RectF(
                static_cast<FLOAT>(op->rounded_rect.rect.x),
                static_cast<FLOAT>(op->rounded_rect.rect.y),
                static_cast<FLOAT>(op->rounded_rect.rect.x + op->rounded_rect.rect.width),
                static_cast<FLOAT>(op->rounded_rect.rect.y + op->rounded_rect.rect.height)),
            static_cast<FLOAT>(eff.top_left.x),
            static_cast<FLOAT>(eff.top_left.y)),
        brush);
  } else {
    ID2D1Geometry *geom = create_rounded_rect_geometry(host->d2d_factory, &op->rounded_rect);
    if (geom != nullptr) {
      rt->FillGeometry(geom, brush);
      win_safe_release(geom);
    }
  }
  if (should_release) {
    brush->Release();
  }
}

static void draw_rounded_rect_stroke_aligned_win(
    prism_windows_host_t *host,
    ID2D1DeviceContext *dc,
    ID2D1RenderTarget *rt,
    ID2D1SolidColorBrush **solid_slot,
    const prism_locus_op_t *op) {
  double w = op->rounded_rect.rect.width;
  double h = op->rounded_rect.rect.height;
  double sw = op->stroke_width;
  if (w <= 0.0 || h <= 0.0 || sw <= 0.0) {
    return;
  }
  bool should_release = false;
  ID2D1Brush *brush = acquire_paint_brush(host, rt, solid_slot, op, &should_release);
  if (brush == nullptr) {
    return;
  }
  ID2D1StrokeStyle *style = create_stroke_style(host->d2d_factory, op);

  if (op->stroke_alignment == PRISM_STROKE_ALIGN_INSIDE) {
    ID2D1Geometry *orig = create_rounded_rect_geometry(host->d2d_factory, &op->rounded_rect);
    if (orig != nullptr) {
      if (sw * 2.0 >= w || sw * 2.0 >= h) {
        rt->FillGeometry(orig, brush);
      } else {
        D2D1_RECT_F cb = D2D1::RectF(
            static_cast<FLOAT>(op->rounded_rect.rect.x),
            static_cast<FLOAT>(op->rounded_rect.rect.y),
            static_cast<FLOAT>(op->rounded_rect.rect.x + w),
            static_cast<FLOAT>(op->rounded_rect.rect.y + h));
        push_rt_layer(
            dc,
            rt,
            cb,
            orig,
            D2D1_ANTIALIAS_MODE_PER_PRIMITIVE,
            1.0f,
            D2D1_LAYER_OPTIONS1_NONE);
        rt->DrawGeometry(orig, brush, static_cast<FLOAT>(sw * 2.0), style);
        rt->PopLayer();
      }
      win_safe_release(orig);
    }
  } else if (op->stroke_alignment == PRISM_STROKE_ALIGN_OUTSIDE) {
    prism_rounded_rect_t out_rr = {};
    if (inflate_rounded_rect(&op->rounded_rect, sw * 0.5, &out_rr)) {
      ID2D1Geometry *geom = create_rounded_rect_geometry(host->d2d_factory, &out_rr);
      if (geom != nullptr) {
        rt->DrawGeometry(geom, brush, static_cast<FLOAT>(sw), style);
        win_safe_release(geom);
      }
    }
  } else {
    prism_corner_radii_t eff = compute_effective_corner_radii(&op->rounded_rect);
    if (corner_radii_is_uniform(&eff)) {
      rt->DrawRoundedRectangle(
          D2D1::RoundedRect(
              D2D1::RectF(
                  static_cast<FLOAT>(op->rounded_rect.rect.x),
                  static_cast<FLOAT>(op->rounded_rect.rect.y),
                  static_cast<FLOAT>(op->rounded_rect.rect.x + w),
                  static_cast<FLOAT>(op->rounded_rect.rect.y + h)),
              static_cast<FLOAT>(eff.top_left.x),
              static_cast<FLOAT>(eff.top_left.y)),
          brush,
          static_cast<FLOAT>(sw),
          style);
    } else {
      ID2D1Geometry *geom = create_rounded_rect_geometry(host->d2d_factory, &op->rounded_rect);
      if (geom != nullptr) {
        rt->DrawGeometry(geom, brush, static_cast<FLOAT>(sw), style);
        win_safe_release(geom);
      }
    }
  }

  win_safe_release(style);
  if (should_release) {
    brush->Release();
  }
}

static void draw_path_fill_win(
    prism_windows_host_t *host,
    ID2D1RenderTarget *rt,
    ID2D1SolidColorBrush **solid_slot,
    const prism_locus_op_t *op) {
  bool has_closed = false;
  bool is_empty = true;
  ID2D1PathGeometry *path =
      create_path_geometry_from_op(host->d2d_factory, op, &has_closed, &is_empty);
  (void)has_closed;
  if (path == nullptr || is_empty) {
    win_safe_release(path);
    return;
  }
  bool should_release = false;
  ID2D1Brush *brush = acquire_paint_brush(host, rt, solid_slot, op, &should_release);
  if (brush != nullptr) {
    rt->FillGeometry(path, brush);
    if (should_release) {
      brush->Release();
    }
  }
  win_safe_release(path);
}

static void draw_path_stroke_aligned_win(
    prism_windows_host_t *host,
    ID2D1DeviceContext *dc,
    ID2D1RenderTarget *rt,
    ID2D1SolidColorBrush **solid_slot,
    const prism_locus_op_t *op) {
  double sw = op->stroke_width;
  if (sw <= 0.0) {
    return;
  }
  bool has_closed = false;
  bool is_empty = true;
  ID2D1PathGeometry *path =
      create_path_geometry_from_op(host->d2d_factory, op, &has_closed, &is_empty);
  if (path == nullptr || is_empty) {
    win_safe_release(path);
    return;
  }
  bool should_release = false;
  ID2D1Brush *brush = acquire_paint_brush(host, rt, solid_slot, op, &should_release);
  if (brush == nullptr) {
    win_safe_release(path);
    return;
  }
  ID2D1StrokeStyle *style = create_stroke_style(host->d2d_factory, op);

  /* Per @locus StrokeStyle::effective_path_outset, open paths fall back to Center alignment. */
  int32_t eff_align = has_closed ? op->stroke_alignment : PRISM_STROKE_ALIGN_CENTER;
  if (eff_align == PRISM_STROKE_ALIGN_INSIDE) {
    D2D1_RECT_F pb = D2D1::InfiniteRect();
    (void)path->GetBounds(nullptr, &pb);
    push_rt_layer(
        dc,
        rt,
        pb,
        path,
        D2D1_ANTIALIAS_MODE_PER_PRIMITIVE,
        1.0f,
        D2D1_LAYER_OPTIONS1_NONE);
    rt->DrawGeometry(path, brush, static_cast<FLOAT>(sw * 2.0), style);
    rt->PopLayer();
  } else if (eff_align == PRISM_STROKE_ALIGN_OUTSIDE) {
    D2D1_RECT_F pb = {};
    if (SUCCEEDED(path->GetBounds(nullptr, &pb))) {
      double miter = (op->stroke_miter_limit > 1.0) ? op->stroke_miter_limit : 4.0;
      FLOAT pad = static_cast<FLOAT>(sw * (miter + 2.0) + 16.0);
      D2D1_RECT_F outer_r = D2D1::RectF(
          pb.left - pad, pb.top - pad, pb.right + pad, pb.bottom + pad);
      ID2D1PathGeometry *outside_mask =
          create_excluded_geometry(host->d2d_factory, outer_r, path);
      if (outside_mask != nullptr) {
        push_rt_layer(
            dc,
            rt,
            outer_r,
            outside_mask,
            D2D1_ANTIALIAS_MODE_PER_PRIMITIVE,
            1.0f,
            D2D1_LAYER_OPTIONS1_NONE);
        rt->DrawGeometry(path, brush, static_cast<FLOAT>(sw * 2.0), style);
        rt->PopLayer();
        win_safe_release(outside_mask);
      } else {
        rt->DrawGeometry(path, brush, static_cast<FLOAT>(sw), style);
      }
    } else {
      rt->DrawGeometry(path, brush, static_cast<FLOAT>(sw), style);
    }
  } else {
    rt->DrawGeometry(path, brush, static_cast<FLOAT>(sw), style);
  }

  win_safe_release(style);
  if (should_release) {
    brush->Release();
  }
  win_safe_release(path);
}

/*
 * Deterministic CPU separable Gaussian blur fallback (used on WIC software RT
 * or if CLSID_D2D1GaussianBlur is unavailable under R-03 fallback branch).
 */
static void draw_blurred_geometry_cpu_fallback(
    prism_windows_host_t *host,
    ID2D1RenderTarget *rt,
    ID2D1Geometry *geom,
    const D2D1_RECT_F &ink_rect,
    const prism_color_t &color,
    double sigma_dip) {
  if (host == nullptr || rt == nullptr || geom == nullptr || host->d2d_factory == nullptr) {
    return;
  }
  double w_dip = static_cast<double>(ink_rect.right) - static_cast<double>(ink_rect.left);
  double h_dip = static_cast<double>(ink_rect.bottom) - static_cast<double>(ink_rect.top);
  if (!(w_dip > 0.0) || !(h_dip > 0.0) || !std::isfinite(w_dip) || !std::isfinite(h_dip)) {
    return;
  }
  double scale = (host->scale_factor > 0.0) ? host->scale_factor : 1.0;
  int32_t bw = static_cast<int32_t>(std::ceil(w_dip * scale));
  int32_t bh = static_cast<int32_t>(std::ceil(h_dip * scale));
  if (bw < 1 || bh < 1 || bw > 4096 || bh > 4096) {
    return;
  }

  IWICImagingFactory *wic_fac = host->wic_factory;
  IWICImagingFactory *temp_wic_fac = nullptr;
  if (wic_fac == nullptr) {
    if (FAILED(CoCreateInstance(
            CLSID_WICImagingFactory,
            nullptr,
            CLSCTX_INPROC_SERVER,
            __uuidof(IWICImagingFactory),
            reinterpret_cast<void **>(&temp_wic_fac))) ||
        temp_wic_fac == nullptr) {
      return;
    }
    wic_fac = temp_wic_fac;
  }

  IWICBitmap *mask_bmp = nullptr;
  HRESULT hr = wic_fac->CreateBitmap(
      static_cast<UINT>(bw),
      static_cast<UINT>(bh),
      GUID_WICPixelFormat32bppPBGRA,
      WICBitmapCacheOnLoad,
      &mask_bmp);
  if (FAILED(hr) || mask_bmp == nullptr) {
    win_safe_release(temp_wic_fac);
    return;
  }

  FLOAT dpi = static_cast<FLOAT>(96.0 * scale);
  D2D1_RENDER_TARGET_PROPERTIES rt_props = D2D1::RenderTargetProperties(
      D2D1_RENDER_TARGET_TYPE_SOFTWARE,
      D2D1::PixelFormat(DXGI_FORMAT_B8G8R8A8_UNORM, D2D1_ALPHA_MODE_PREMULTIPLIED),
      dpi,
      dpi);
  ID2D1RenderTarget *mask_rt = nullptr;
  hr = host->d2d_factory->CreateWicBitmapRenderTarget(mask_bmp, rt_props, &mask_rt);
  if (FAILED(hr) || mask_rt == nullptr) {
    win_safe_release(mask_bmp);
    win_safe_release(temp_wic_fac);
    return;
  }

  ID2D1SolidColorBrush *white_br = nullptr;
  hr = win_create_tracked_solid_brush(
      host, mask_rt, D2D1::ColorF(1.0f, 1.0f, 1.0f, 1.0f), &white_br);
  if (SUCCEEDED(hr) && white_br != nullptr) {
    mask_rt->BeginDraw();
    mask_rt->SetTransform(D2D1::Matrix3x2F::Identity());
    mask_rt->Clear(D2D1::ColorF(0.0f, 0.0f, 0.0f, 0.0f));
    mask_rt->SetTransform(D2D1::Matrix3x2F::Translation(-ink_rect.left, -ink_rect.top));
    mask_rt->FillGeometry(geom, white_br);
    hr = mask_rt->EndDraw();
    win_release_tracked_solid_brush(host, white_br);
  }
  win_safe_release(mask_rt);
  if (FAILED(hr)) {
    win_safe_release(mask_bmp);
    win_safe_release(temp_wic_fac);
    return;
  }

  size_t npix = static_cast<size_t>(bw) * static_cast<size_t>(bh);
  std::vector<float> alpha_in(npix, 0.0f);
  WICRect lock_r = {0, 0, bw, bh};
  IWICBitmapLock *lock = nullptr;
  if (SUCCEEDED(mask_bmp->Lock(&lock_r, WICBitmapLockRead, &lock)) && lock != nullptr) {
    UINT stride = 0;
    UINT buf_sz = 0;
    BYTE *data = nullptr;
    if (SUCCEEDED(lock->GetStride(&stride)) &&
        SUCCEEDED(lock->GetDataPointer(&buf_sz, &data)) &&
        data != nullptr) {
      for (int32_t y = 0; y < bh; y++) {
        const uint8_t *row = data + static_cast<size_t>(y) * static_cast<size_t>(stride);
        for (int32_t x = 0; x < bw; x++) {
          alpha_in[static_cast<size_t>(y) * static_cast<size_t>(bw) + static_cast<size_t>(x)] =
              static_cast<float>(row[static_cast<size_t>(x) * 4U + 3U]) / 255.0f;
        }
      }
    }
    win_safe_release(lock);
  }
  win_safe_release(mask_bmp);
  win_safe_release(temp_wic_fac);

  double sigma_px = sigma_dip * scale;
  int32_t radius = static_cast<int32_t>(std::ceil(sigma_px * 3.0));
  if (radius < 1) radius = 1;
  if (radius > 96) radius = 96;
  std::vector<float> kernel(static_cast<size_t>(2 * radius + 1), 0.0f);
  double ksum = 0.0;
  for (int32_t k = -radius; k <= radius; k++) {
    double v = std::exp(-0.5 * (static_cast<double>(k) * static_cast<double>(k)) /
                        (sigma_px * sigma_px));
    kernel[static_cast<size_t>(k + radius)] = static_cast<float>(v);
    ksum += v;
  }
  if (ksum > 0.0) {
    for (float &kv : kernel) {
      kv = static_cast<float>(static_cast<double>(kv) / ksum);
    }
  }

  std::vector<float> temp(npix, 0.0f);
  std::vector<float> blurred(npix, 0.0f);
  for (int32_t y = 0; y < bh; y++) {
    size_t row_off = static_cast<size_t>(y) * static_cast<size_t>(bw);
    for (int32_t x = 0; x < bw; x++) {
      float acc = 0.0f;
      for (int32_t k = -radius; k <= radius; k++) {
        int32_t sx = x + k;
        if (sx >= 0 && sx < bw) {
          acc += alpha_in[row_off + static_cast<size_t>(sx)] *
                 kernel[static_cast<size_t>(k + radius)];
        }
      }
      temp[row_off + static_cast<size_t>(x)] = acc;
    }
  }
  for (int32_t y = 0; y < bh; y++) {
    size_t row_off = static_cast<size_t>(y) * static_cast<size_t>(bw);
    for (int32_t x = 0; x < bw; x++) {
      float acc = 0.0f;
      for (int32_t k = -radius; k <= radius; k++) {
        int32_t sy = y + k;
        if (sy >= 0 && sy < bh) {
          acc += temp[static_cast<size_t>(sy) * static_cast<size_t>(bw) + static_cast<size_t>(x)] *
                 kernel[static_cast<size_t>(k + radius)];
        }
      }
      blurred[row_off + static_cast<size_t>(x)] = acc;
    }
  }

  std::vector<uint8_t> bgra(npix * 4U, 0);
  for (size_t i = 0; i < npix; i++) {
    double a = static_cast<double>(blurred[i]) * color.a;
    if (a < 0.0) a = 0.0;
    if (a > 1.0) a = 1.0;
    uint8_t pa = static_cast<uint8_t>(std::llround(a * 255.0));
    uint8_t pr = static_cast<uint8_t>(std::llround(std::fmin(std::fmax(color.r, 0.0), 1.0) * a * 255.0));
    uint8_t pg = static_cast<uint8_t>(std::llround(std::fmin(std::fmax(color.g, 0.0), 1.0) * a * 255.0));
    uint8_t pb = static_cast<uint8_t>(std::llround(std::fmin(std::fmax(color.b, 0.0), 1.0) * a * 255.0));
    bgra[i * 4U + 0U] = pb;
    bgra[i * 4U + 1U] = pg;
    bgra[i * 4U + 2U] = pr;
    bgra[i * 4U + 3U] = pa;
  }

  ID2D1Bitmap *d2d_bmp = nullptr;
  D2D1_BITMAP_PROPERTIES bp = D2D1::BitmapProperties(
      D2D1::PixelFormat(DXGI_FORMAT_B8G8R8A8_UNORM, D2D1_ALPHA_MODE_PREMULTIPLIED),
      dpi,
      dpi);
  if (SUCCEEDED(rt->CreateBitmap(
          D2D1::SizeU(static_cast<UINT32>(bw), static_cast<UINT32>(bh)),
          bgra.data(),
          static_cast<UINT32>(bw * 4),
          bp,
          &d2d_bmp)) &&
      d2d_bmp != nullptr) {
    D2D1_RECT_F dst = D2D1::RectF(
        ink_rect.left,
        ink_rect.top,
        ink_rect.left + static_cast<FLOAT>(static_cast<double>(bw) / scale),
        ink_rect.top + static_cast<FLOAT>(static_cast<double>(bh) / scale));
    rt->DrawBitmap(d2d_bmp, dst, 1.0f, D2D1_BITMAP_INTERPOLATION_MODE_LINEAR);
    win_safe_release(d2d_bmp);
  }
}

static bool shadow_local_rect_intersects_world_bounds(
    ID2D1RenderTarget *rt,
    const D2D1_RECT_F &local_ink,
    const D2D1_RECT_F &world_clip) {
  D2D1_MATRIX_3X2_F xf_raw;
  rt->GetTransform(&xf_raw);
  D2D1::Matrix3x2F xf(
      xf_raw._11, xf_raw._12, xf_raw._21, xf_raw._22, xf_raw._31, xf_raw._32);
  D2D1_POINT_2F corners[4] = {
      xf.TransformPoint(D2D1::Point2F(local_ink.left, local_ink.top)),
      xf.TransformPoint(D2D1::Point2F(local_ink.right, local_ink.top)),
      xf.TransformPoint(D2D1::Point2F(local_ink.right, local_ink.bottom)),
      xf.TransformPoint(D2D1::Point2F(local_ink.left, local_ink.bottom)),
  };
  FLOAT wx0 = corners[0].x;
  FLOAT wy0 = corners[0].y;
  FLOAT wx1 = corners[0].x;
  FLOAT wy1 = corners[0].y;
  for (int i = 1; i < 4; i++) {
    if (corners[i].x < wx0) wx0 = corners[i].x;
    if (corners[i].y < wy0) wy0 = corners[i].y;
    if (corners[i].x > wx1) wx1 = corners[i].x;
    if (corners[i].y > wy1) wy1 = corners[i].y;
  }
  return !(wx1 <= world_clip.left || wx0 >= world_clip.right ||
           wy1 <= world_clip.top || wy0 >= world_clip.bottom);
}

static void draw_blurred_geometry_d2d_or_fallback(
    prism_windows_host_t *host,
    ID2D1DeviceContext *dc,
    ID2D1RenderTarget *rt,
    ID2D1Geometry *geom,
    const D2D1_RECT_F &ink_rect,
    const prism_color_t &color,
    double blur_radius) {
  double sigma = blur_radius * 0.5;
  if (dc != nullptr && host->scratch_dc != nullptr) {
    D2D1_COLOR_F sc = D2D1::ColorF(
        static_cast<FLOAT>(color.r),
        static_cast<FLOAT>(color.g),
        static_cast<FLOAT>(color.b),
        static_cast<FLOAT>(color.a));
    ID2D1SolidColorBrush *sbrush = acquire_scratch_solid_brush(host, sc);
    ID2D1CommandList *cmd_list = nullptr;
    if (sbrush != nullptr &&
        SUCCEEDED(host->scratch_dc->CreateCommandList(&cmd_list)) &&
        cmd_list != nullptr) {
      FLOAT dpi = static_cast<FLOAT>(96.0 * ((host->scale_factor > 0.0) ? host->scale_factor : 1.0));
      host->scratch_dc->SetDpi(dpi, dpi);
      host->scratch_dc->SetTarget(cmd_list);
      host->scratch_dc->BeginDraw();
      host->scratch_dc->SetTransform(D2D1::Matrix3x2F::Identity());
      host->scratch_dc->FillGeometry(geom, sbrush);
      HRESULT end_hr = host->scratch_dc->EndDraw();
      host->scratch_dc->SetTarget(nullptr);
      HRESULT close_hr = cmd_list->Close();
      if (SUCCEEDED(end_hr) && SUCCEEDED(close_hr)) {
        ID2D1Effect *blur_eff = nullptr;
        if (SUCCEEDED(dc->CreateEffect(CLSID_D2D1GaussianBlur, &blur_eff)) &&
            blur_eff != nullptr) {
          blur_eff->SetInput(0, cmd_list);
          (void)blur_eff->SetValue(
              D2D1_GAUSSIANBLUR_PROP_STANDARD_DEVIATION, static_cast<FLOAT>(sigma));
          (void)blur_eff->SetValue(
              D2D1_GAUSSIANBLUR_PROP_BORDER_MODE, D2D1_BORDER_MODE_SOFT);
          (void)blur_eff->SetValue(
              D2D1_GAUSSIANBLUR_PROP_OPTIMIZATION,
              D2D1_GAUSSIANBLUR_OPTIMIZATION_BALANCED);
          ID2D1Image *blur_out = nullptr;
          blur_eff->GetOutput(&blur_out);
          if (blur_out != nullptr) {
            dc->DrawImage(
                blur_out,
                nullptr,
                nullptr,
                D2D1_INTERPOLATION_MODE_LINEAR,
                D2D1_COMPOSITE_MODE_SOURCE_OVER);
            win_safe_release(blur_out);
          }
          blur_eff->SetInput(0, nullptr);
          win_safe_release(blur_eff);
          win_safe_release(cmd_list);
          return;
        }
      }
      win_safe_release(cmd_list);
    }
  }
  draw_blurred_geometry_cpu_fallback(host, rt, geom, ink_rect, color, sigma);
}

static void draw_box_shadow_win(
    prism_windows_host_t *host,
    ID2D1DeviceContext *dc,
    ID2D1RenderTarget *rt,
    ID2D1SolidColorBrush **solid_slot,
    const prism_locus_op_t *op,
    const D2D1_RECT_F &union_bounds) {
  if (host == nullptr || rt == nullptr || op == nullptr || op->color.a <= 0.0 ||
      op->rounded_rect.rect.width <= 0.0 || op->rounded_rect.rect.height <= 0.0) {
    return;
  }

  double blur = (op->shadow_blur_radius > 0.0) ? op->shadow_blur_radius : 0.0;
  D2D1_COLOR_F scolor = D2D1::ColorF(
      static_cast<FLOAT>(op->color.r),
      static_cast<FLOAT>(op->color.g),
      static_cast<FLOAT>(op->color.b),
      static_cast<FLOAT>(op->color.a));

  if (!op->shadow_inset) {
    prism_rounded_rect_t caster_rr = {};
    if (!inflate_rounded_rect(&op->rounded_rect, op->shadow_spread_radius, &caster_rr)) {
      return;
    }
    caster_rr.rect.x += op->shadow_offset.x;
    caster_rr.rect.y += op->shadow_offset.y;

    double blur_pad = std::ceil(blur * 3.0) + 4.0;
    D2D1_RECT_F ink_rect = D2D1::RectF(
        static_cast<FLOAT>(caster_rr.rect.x - blur_pad),
        static_cast<FLOAT>(caster_rr.rect.y - blur_pad),
        static_cast<FLOAT>(caster_rr.rect.x + caster_rr.rect.width + blur_pad),
        static_cast<FLOAT>(caster_rr.rect.y + caster_rr.rect.height + blur_pad));
    /* DEF-01 culling: skip shadows whose transformed ink bounds are completely disjoint from damage. */
    if (!shadow_local_rect_intersects_world_bounds(rt, ink_rect, union_bounds)) {
      return;
    }

    ID2D1Geometry *box_geom = create_rounded_rect_geometry(host->d2d_factory, &op->rounded_rect);
    ID2D1Geometry *caster_geom = create_rounded_rect_geometry(host->d2d_factory, &caster_rr);
    if (box_geom == nullptr || caster_geom == nullptr) {
      win_safe_release(box_geom);
      win_safe_release(caster_geom);
      return;
    }

    D2D1_RECT_F mask_bounds = D2D1::RectF(
        static_cast<FLOAT>(std::fmin(static_cast<double>(ink_rect.left), op->rounded_rect.rect.x) - 4.0),
        static_cast<FLOAT>(std::fmin(static_cast<double>(ink_rect.top), op->rounded_rect.rect.y) - 4.0),
        static_cast<FLOAT>(std::fmax(
            static_cast<double>(ink_rect.right),
            op->rounded_rect.rect.x + op->rounded_rect.rect.width) + 4.0),
        static_cast<FLOAT>(std::fmax(
            static_cast<double>(ink_rect.bottom),
            op->rounded_rect.rect.y + op->rounded_rect.rect.height) + 4.0));
    ID2D1PathGeometry *exclude_geom =
        create_excluded_geometry(host->d2d_factory, mask_bounds, box_geom);
    if (exclude_geom != nullptr) {
      push_rt_layer(
          dc,
          rt,
          mask_bounds,
          exclude_geom,
          D2D1_ANTIALIAS_MODE_PER_PRIMITIVE,
          1.0f,
          D2D1_LAYER_OPTIONS1_NONE);
      if (blur <= 0.0) {
        ID2D1SolidColorBrush *br = acquire_cached_solid_brush(host, rt, solid_slot, scolor);
        if (br != nullptr) {
          rt->FillGeometry(caster_geom, br);
        }
      } else {
        draw_blurred_geometry_d2d_or_fallback(host, dc, rt, caster_geom, ink_rect, op->color, blur);
      }
      rt->PopLayer();
      win_safe_release(exclude_geom);
    }

    win_safe_release(caster_geom);
    win_safe_release(box_geom);
  } else {
    /* Inset shadow: strictly clipped inside op->rounded_rect (zero exterior pollution). */
    D2D1_RECT_F box_bounds = D2D1::RectF(
        static_cast<FLOAT>(op->rounded_rect.rect.x),
        static_cast<FLOAT>(op->rounded_rect.rect.y),
        static_cast<FLOAT>(op->rounded_rect.rect.x + op->rounded_rect.rect.width),
        static_cast<FLOAT>(op->rounded_rect.rect.y + op->rounded_rect.rect.height));
    D2D1_RECT_F cull_rect = D2D1::RectF(
        box_bounds.left - 2.0f, box_bounds.top - 2.0f,
        box_bounds.right + 2.0f, box_bounds.bottom + 2.0f);
    if (!shadow_local_rect_intersects_world_bounds(rt, cull_rect, union_bounds)) {
      return;
    }

    ID2D1Geometry *box_geom = create_rounded_rect_geometry(host->d2d_factory, &op->rounded_rect);
    if (box_geom == nullptr) {
      return;
    }

    push_rt_layer(
        dc,
        rt,
        box_bounds,
        box_geom,
        D2D1_ANTIALIAS_MODE_PER_PRIMITIVE,
        1.0f,
        D2D1_LAYER_OPTIONS1_NONE);

    prism_rounded_rect_t hole_rr = {};
    if (!inflate_rounded_rect(&op->rounded_rect, -op->shadow_spread_radius, &hole_rr)) {
      ID2D1SolidColorBrush *br = acquire_cached_solid_brush(host, rt, solid_slot, scolor);
      if (br != nullptr) {
        rt->FillGeometry(box_geom, br);
      }
      rt->PopLayer();
      win_safe_release(box_geom);
      return;
    }
    hole_rr.rect.x += op->shadow_offset.x;
    hole_rr.rect.y += op->shadow_offset.y;

    ID2D1Geometry *hole_geom = create_rounded_rect_geometry(host->d2d_factory, &hole_rr);
    if (hole_geom != nullptr) {
      double pad = std::ceil(blur * 3.0) + std::fabs(op->shadow_offset.x) +
                   std::fabs(op->shadow_offset.y) + std::fabs(op->shadow_spread_radius) + 16.0;
      D2D1_RECT_F outer_frame = D2D1::RectF(
          static_cast<FLOAT>(op->rounded_rect.rect.x - pad),
          static_cast<FLOAT>(op->rounded_rect.rect.y - pad),
          static_cast<FLOAT>(op->rounded_rect.rect.x + op->rounded_rect.rect.width + pad),
          static_cast<FLOAT>(op->rounded_rect.rect.y + op->rounded_rect.rect.height + pad));
      ID2D1PathGeometry *ring_geom =
          create_excluded_geometry(host->d2d_factory, outer_frame, hole_geom);
      if (ring_geom != nullptr) {
        if (blur <= 0.0) {
          ID2D1SolidColorBrush *br = acquire_cached_solid_brush(host, rt, solid_slot, scolor);
          if (br != nullptr) {
            rt->FillGeometry(ring_geom, br);
          }
        } else {
          draw_blurred_geometry_d2d_or_fallback(
              host, dc, rt, ring_geom, outer_frame, op->color, blur);
        }
        win_safe_release(ring_geom);
      }
      win_safe_release(hole_geom);
    }

    rt->PopLayer();
    win_safe_release(box_geom);
  }
}

static int32_t draw_image_win(
    prism_windows_host_t *host,
    ID2D1DeviceContext *dc,
    ID2D1RenderTarget *rt,
    const prism_locus_op_t *op) {
  if (host == nullptr || rt == nullptr || op == nullptr ||
      op->rect.width <= 0.0 || op->rect.height <= 0.0 ||
      op->image_id < PRISM_IMAGE_ID_MIN || !host->image_pool_initialized) {
    return PRISM_OK;
  }
  const prism_image_view_t *iv = prism_image_pool_get(&host->image_pool, op->image_id);
  if (iv == nullptr || iv->width <= 0 || iv->height <= 0 || iv->rgba8_pixels == nullptr) {
    /* Unregistered image IDs skip safely without crashing or polluting pixels. */
    return PRISM_OK;
  }

  int32_t img_w = iv->width;
  int32_t img_h = iv->height;
  ID2D1Bitmap *bmp = nullptr;
  if (iv->native_handle != nullptr && iv->native_generation == host->image_device_generation) {
    bmp = static_cast<ID2D1Bitmap *>(iv->native_handle);
  } else {
    ID2D1RenderTarget *upload_rt = (host->d2d_dc != nullptr) ? static_cast<ID2D1RenderTarget *>(host->d2d_dc) : rt;
    size_t npix = static_cast<size_t>(img_w) * static_cast<size_t>(img_h);
    std::vector<uint8_t> bgra(npix * 4U);
    for (size_t i = 0; i < npix; i++) {
      uint32_t r = iv->rgba8_pixels[i * 4U + 0U];
      uint32_t g = iv->rgba8_pixels[i * 4U + 1U];
      uint32_t b = iv->rgba8_pixels[i * 4U + 2U];
      uint32_t a = iv->rgba8_pixels[i * 4U + 3U];
      bgra[i * 4U + 0U] = static_cast<uint8_t>((b * a + 127U) / 255U);
      bgra[i * 4U + 1U] = static_cast<uint8_t>((g * a + 127U) / 255U);
      bgra[i * 4U + 2U] = static_cast<uint8_t>((r * a + 127U) / 255U);
      bgra[i * 4U + 3U] = static_cast<uint8_t>(a);
    }
    D2D1_BITMAP_PROPERTIES bp = D2D1::BitmapProperties(
        D2D1::PixelFormat(DXGI_FORMAT_B8G8R8A8_UNORM, D2D1_ALPHA_MODE_PREMULTIPLIED),
        96.0f,
        96.0f);
    HRESULT hr = upload_rt->CreateBitmap(
        D2D1::SizeU(static_cast<UINT32>(img_w), static_cast<UINT32>(img_h)),
        bgra.data(),
        static_cast<UINT32>(img_w * 4),
        bp,
        &bmp);
    if (FAILED(hr) || bmp == nullptr) {
      return PRISM_ERR_OUT_OF_MEMORY;
    }
    InterlockedIncrement(&g_prism_win_d2d_bitmap_live);
    host->stats.image_bitmap_alloc_count += 1;
    int32_t set_rc = prism_image_pool_set_native(
        &host->image_pool, op->image_id, bmp, host->image_device_generation);
    if (set_rc != PRISM_OK) {
      bmp->Release();
      InterlockedDecrement(&g_prism_win_d2d_bitmap_live);
      host->stats.image_bitmap_release_count += 1;
      return set_rc;
    }
  }

  double sx = 0.0;
  double sy = 0.0;
  double sw = static_cast<double>(img_w);
  double sh = static_cast<double>(img_h);
  if (op->has_source_rect) {
    double x0 = std::fmax(0.0, std::fmin(static_cast<double>(img_w), op->source_rect.x));
    double y0 = std::fmax(0.0, std::fmin(static_cast<double>(img_h), op->source_rect.y));
    double x1 = std::fmax(
        x0, std::fmin(static_cast<double>(img_w), op->source_rect.x + op->source_rect.width));
    double y1 = std::fmax(
        y0, std::fmin(static_cast<double>(img_h), op->source_rect.y + op->source_rect.height));
    sx = x0;
    sy = y0;
    sw = x1 - x0;
    sh = y1 - y0;
    if (sw <= 0.0 || sh <= 0.0) {
      return PRISM_OK;
    }
  }

  double rx = op->rect.x;
  double ry = op->rect.y;
  double rw = op->rect.width;
  double rh = op->rect.height;
  double dx = rx;
  double dy = ry;
  double dw = rw;
  double dh = rh;

  switch (op->image_fit) {
    case PRISM_IMAGE_FIT_CONTAIN: {
      double s = std::fmin(rw / sw, rh / sh);
      dw = sw * s;
      dh = sh * s;
      dx = rx + (rw - dw) * 0.5;
      dy = ry + (rh - dh) * 0.5;
      break;
    }
    case PRISM_IMAGE_FIT_COVER: {
      double s = std::fmax(rw / sw, rh / sh);
      dw = sw * s;
      dh = sh * s;
      dx = rx + (rw - dw) * 0.5;
      dy = ry + (rh - dh) * 0.5;
      break;
    }
    case PRISM_IMAGE_FIT_SCALE_DOWN: {
      double s = std::fmin(1.0, std::fmin(rw / sw, rh / sh));
      dw = sw * s;
      dh = sh * s;
      dx = rx + (rw - dw) * 0.5;
      dy = ry + (rh - dh) * 0.5;
      break;
    }
    case PRISM_IMAGE_FIT_NONE:
      dw = sw;
      dh = sh;
      dx = rx + (rw - dw) * 0.5;
      dy = ry + (rh - dh) * 0.5;
      break;
    case PRISM_IMAGE_FIT_FILL:
    default:
      break;
  }

  D2D1_RECT_F src_rect = D2D1::RectF(
      static_cast<FLOAT>(sx),
      static_cast<FLOAT>(sy),
      static_cast<FLOAT>(sx + sw),
      static_cast<FLOAT>(sy + sh));
  D2D1_RECT_F dst_rect = D2D1::RectF(
      static_cast<FLOAT>(dx),
      static_cast<FLOAT>(dy),
      static_cast<FLOAT>(dx + dw),
      static_cast<FLOAT>(dy + dh));

  if (corner_radii_has_any_radius(&op->image_radii)) {
    prism_rounded_rect_t rr = {};
    rr.rect = op->rect;
    rr.radii = op->image_radii;
    ID2D1Geometry *clip_geom = create_rounded_rect_geometry(host->d2d_factory, &rr);
    if (clip_geom != nullptr) {
      D2D1_RECT_F cb = D2D1::RectF(
          static_cast<FLOAT>(rx),
          static_cast<FLOAT>(ry),
          static_cast<FLOAT>(rx + rw),
          static_cast<FLOAT>(ry + rh));
      push_rt_layer(
          dc,
          rt,
          cb,
          clip_geom,
          D2D1_ANTIALIAS_MODE_PER_PRIMITIVE,
          1.0f,
          D2D1_LAYER_OPTIONS1_NONE);
      rt->DrawBitmap(bmp, dst_rect, 1.0f, D2D1_BITMAP_INTERPOLATION_MODE_LINEAR, &src_rect);
      rt->PopLayer();
      win_safe_release(clip_geom);
    }
  } else {
    rt->PushAxisAlignedClip(
        D2D1::RectF(
            static_cast<FLOAT>(rx),
            static_cast<FLOAT>(ry),
            static_cast<FLOAT>(rx + rw),
            static_cast<FLOAT>(ry + rh)),
        D2D1_ANTIALIAS_MODE_PER_PRIMITIVE);
    rt->DrawBitmap(bmp, dst_rect, 1.0f, D2D1_BITMAP_INTERPOLATION_MODE_LINEAR, &src_rect);
    rt->PopAxisAlignedClip();
  }

  host->stats.image_draw_calls += 1;
  return PRISM_OK;
}

/* ---- Offscreen BlendMode layer helpers (D-04, kept outside rasterize_commit_to_backing for N-03) ---- */

struct prism_win_transform_entry {
  D2D1_MATRIX_3X2_F mat;
  ID2D1RenderTarget *owner_rt;
};

struct prism_win_clip_entry {
  prism_win_clip_kind kind;
  ID2D1RenderTarget *owner_rt;
};

struct prism_win_opacity_entry {
  bool is_blend_offscreen;
  int32_t blend_mode;
  bool has_bounds_clip;
  D2D1_RECT_F bounds_rect;
  ID2D1RenderTarget *parent_rt;
  ID2D1DeviceContext *parent_dc;
  ID2D1Bitmap1 *parent_bmp;
  int32_t parent_blend_idx;
  size_t clip_depth_at_push;
  ID2D1DeviceContext *layer_dc;
  ID2D1Bitmap1 *layer_bmp;
  ID2D1SolidColorBrush *layer_solid_brush;
  bool pushed_opacity_layer;
  D2D1_MATRIX_3X2_F saved_parent_xf;
};

static ID2D1SolidColorBrush **win_resolve_active_solid_slot(
    std::vector<prism_win_opacity_entry> &opacity_stack,
    int32_t active_blend_idx) {
  if (active_blend_idx >= 0 &&
      static_cast<size_t>(active_blend_idx) < opacity_stack.size()) {
    return &opacity_stack[static_cast<size_t>(active_blend_idx)].layer_solid_brush;
  }
  return nullptr;
}

static void win_unwind_clips_for_rt(
    std::vector<prism_win_clip_entry> &clip_stack,
    ID2D1RenderTarget *target_rt) {
  if (target_rt == nullptr) {
    return;
  }
  for (size_t i = clip_stack.size(); i > 0; i--) {
    if (clip_stack[i - 1].owner_rt == target_rt) {
      prism_win_clip_kind k = clip_stack[i - 1].kind;
      if (k == PRISM_WIN_CLIP_AXIS_ALIGNED) {
        target_rt->PopAxisAlignedClip();
      } else if (k == PRISM_WIN_CLIP_LAYER) {
        target_rt->PopLayer();
      }
      clip_stack.erase(clip_stack.begin() + static_cast<ptrdiff_t>(i - 1));
    }
  }
}

static void win_unwind_clips_above_depth(
    std::vector<prism_win_clip_entry> &clip_stack,
    ID2D1RenderTarget *target_rt,
    size_t min_depth) {
  if (target_rt == nullptr) {
    return;
  }
  while (clip_stack.size() > min_depth && clip_stack.back().owner_rt == target_rt) {
    prism_win_clip_kind k = clip_stack.back().kind;
    clip_stack.pop_back();
    if (k == PRISM_WIN_CLIP_AXIS_ALIGNED) {
      target_rt->PopAxisAlignedClip();
    } else if (k == PRISM_WIN_CLIP_LAYER) {
      target_rt->PopLayer();
    }
  }
}

static void win_discard_transforms_for_rt(
    std::vector<prism_win_transform_entry> &transform_stack,
    ID2D1RenderTarget *target_rt) {
  if (target_rt == nullptr) {
    return;
  }
  for (size_t i = transform_stack.size(); i > 0; i--) {
    if (transform_stack[i - 1].owner_rt == target_rt) {
      transform_stack.erase(transform_stack.begin() + static_cast<ptrdiff_t>(i - 1));
    }
  }
}

static bool win_commit_has_non_normal_blend(const prism_frame_commit_view_t *commit) {
  if (commit == nullptr || !prism_frame_commit_has_ops(commit)) {
    return false;
  }
  prism_locus_op_cursor_t cur;
  prism_locus_op_cursor_init(&cur, commit);
  prism_locus_op_t op;
  while (prism_locus_next_op(&cur, &op) == 1) {
    if (op.opcode == PRISM_LOCUS_OP_PUSH_OPACITY_LAYER &&
        op.blend_mode != PRISM_BLEND_MODE_NORMAL) {
      return true;
    }
  }
  return false;
}

static bool win_begin_blend_layer(
    prism_windows_host_t *host,
    ID2D1DeviceContext *parent_dc,
    ID2D1Bitmap1 *parent_bmp,
    int32_t parent_blend_idx,
    size_t clip_depth_at_push,
    const prism_locus_op_t *op,
    prism_win_opacity_entry *out_entry) {
  if (host == nullptr || host->d2d_device == nullptr || parent_dc == nullptr ||
      parent_bmp == nullptr || op == nullptr || out_entry == nullptr) {
    return false;
  }
  std::memset(out_entry, 0, sizeof(*out_entry));

  ID2D1DeviceContext *layer_dc = nullptr;
  if (FAILED(host->d2d_device->CreateDeviceContext(
          D2D1_DEVICE_CONTEXT_OPTIONS_NONE, &layer_dc)) ||
      layer_dc == nullptr) {
    return false;
  }

  FLOAT dpi = static_cast<FLOAT>(96.0 * ((host->scale_factor > 0.0) ? host->scale_factor : 1.0));
  D2D1_BITMAP_PROPERTIES1 bp = D2D1::BitmapProperties1(
      D2D1_BITMAP_OPTIONS_TARGET,
      D2D1::PixelFormat(DXGI_FORMAT_B8G8R8A8_UNORM, D2D1_ALPHA_MODE_PREMULTIPLIED),
      dpi,
      dpi);
  ID2D1Bitmap1 *layer_bmp = nullptr;
  if (FAILED(layer_dc->CreateBitmap(
          D2D1::SizeU(
              static_cast<UINT32>(host->phys_width), static_cast<UINT32>(host->phys_height)),
          nullptr,
          0,
          bp,
          &layer_bmp)) ||
      layer_bmp == nullptr) {
    win_safe_release(layer_dc);
    return false;
  }

  D2D1_MATRIX_3X2_F parent_xf;
  parent_dc->GetTransform(&parent_xf);

  layer_dc->SetTarget(layer_bmp);
  layer_dc->SetDpi(dpi, dpi);
  layer_dc->SetTextAntialiasMode(D2D1_TEXT_ANTIALIAS_MODE_GRAYSCALE);
  layer_dc->BeginDraw();
  layer_dc->SetTransform(D2D1::Matrix3x2F::Identity());
  /* Clearing a freshly created offscreen blend layer (NOT the persistent backing surface). */
  layer_dc->Clear(D2D1::ColorF(0.0f, 0.0f, 0.0f, 0.0f));
  layer_dc->SetTransform(parent_xf);

  bool has_bounds = (op->rect.width > 0.0 && op->rect.height > 0.0);
  D2D1_RECT_F bounds = has_bounds
                           ? D2D1::RectF(
                                 static_cast<FLOAT>(op->rect.x),
                                 static_cast<FLOAT>(op->rect.y),
                                 static_cast<FLOAT>(op->rect.x + op->rect.width),
                                 static_cast<FLOAT>(op->rect.y + op->rect.height))
                           : D2D1::InfiniteRect();
  if (has_bounds) {
    layer_dc->PushAxisAlignedClip(bounds, D2D1_ANTIALIAS_MODE_PER_PRIMITIVE);
  }
  bool pushed_op = false;
  if (op->opacity < 1.0) {
    push_rt_layer(
        layer_dc,
        layer_dc,
        bounds,
        nullptr,
        D2D1_ANTIALIAS_MODE_PER_PRIMITIVE,
        static_cast<FLOAT>(op->opacity),
        D2D1_LAYER_OPTIONS1_NONE);
    pushed_op = true;
  }

  out_entry->is_blend_offscreen = true;
  out_entry->blend_mode = op->blend_mode;
  out_entry->has_bounds_clip = has_bounds;
  out_entry->bounds_rect = bounds;
  out_entry->parent_rt = parent_dc;
  out_entry->parent_dc = parent_dc;
  out_entry->parent_bmp = parent_bmp;
  out_entry->parent_blend_idx = parent_blend_idx;
  out_entry->clip_depth_at_push = clip_depth_at_push;
  out_entry->layer_dc = layer_dc;
  out_entry->layer_bmp = layer_bmp;
  out_entry->layer_solid_brush = nullptr;
  out_entry->pushed_opacity_layer = pushed_op;
  out_entry->saved_parent_xf = parent_xf;
  return true;
}

static void win_end_blend_layer(
    prism_windows_host_t *host,
    prism_win_opacity_entry *entry,
    bool do_composite) {
  if (entry == nullptr || !entry->is_blend_offscreen) {
    return;
  }
  if (entry->layer_dc != nullptr) {
    if (entry->pushed_opacity_layer) {
      entry->layer_dc->PopLayer();
    }
    if (entry->has_bounds_clip) {
      entry->layer_dc->PopAxisAlignedClip();
    }
    (void)entry->layer_dc->EndDraw();
    entry->layer_dc->SetTarget(nullptr);
  }
  win_release_tracked_solid_brush(host, entry->layer_solid_brush);
  win_safe_release(entry->layer_dc);

  if (do_composite && host != nullptr && entry->parent_dc != nullptr &&
      entry->parent_bmp != nullptr && entry->layer_bmp != nullptr) {
    (void)entry->parent_dc->Flush();

    FLOAT dpi = static_cast<FLOAT>(96.0 * ((host->scale_factor > 0.0) ? host->scale_factor : 1.0));
    D2D1_BITMAP_PROPERTIES1 snap_bp = D2D1::BitmapProperties1(
        D2D1_BITMAP_OPTIONS_NONE,
        D2D1::PixelFormat(DXGI_FORMAT_B8G8R8A8_UNORM, D2D1_ALPHA_MODE_PREMULTIPLIED),
        dpi,
        dpi);
    ID2D1Bitmap1 *backdrop_bmp = nullptr;
    if (SUCCEEDED(entry->parent_dc->CreateBitmap(
            D2D1::SizeU(
                static_cast<UINT32>(host->phys_width), static_cast<UINT32>(host->phys_height)),
            nullptr,
            0,
            snap_bp,
            &backdrop_bmp)) &&
        backdrop_bmp != nullptr) {
      if (SUCCEEDED(backdrop_bmp->CopyFromBitmap(nullptr, entry->parent_bmp, nullptr))) {
        ID2D1Effect *eff = nullptr;
        bool use_blend = false;
        D2D1_BLEND_MODE d2d_bm = D2D1_BLEND_MODE_MULTIPLY;
        D2D1_COMPOSITE_MODE d2d_cm = D2D1_COMPOSITE_MODE_SOURCE_OVER;

        switch (entry->blend_mode) {
          case PRISM_BLEND_MODE_MULTIPLY:
            use_blend = true; d2d_bm = D2D1_BLEND_MODE_MULTIPLY; break;
          case PRISM_BLEND_MODE_SCREEN:
            use_blend = true; d2d_bm = D2D1_BLEND_MODE_SCREEN; break;
          case PRISM_BLEND_MODE_OVERLAY:
            use_blend = true; d2d_bm = D2D1_BLEND_MODE_OVERLAY; break;
          case PRISM_BLEND_MODE_DARKEN:
            use_blend = true; d2d_bm = D2D1_BLEND_MODE_DARKEN; break;
          case PRISM_BLEND_MODE_LIGHTEN:
            use_blend = true; d2d_bm = D2D1_BLEND_MODE_LIGHTEN; break;
          case PRISM_BLEND_MODE_PLUS_LIGHTER:
            use_blend = false; d2d_cm = D2D1_COMPOSITE_MODE_PLUS; break;
          case PRISM_BLEND_MODE_SRC_IN:
            use_blend = false; d2d_cm = D2D1_COMPOSITE_MODE_SOURCE_IN; break;
          case PRISM_BLEND_MODE_DST_IN:
            use_blend = false; d2d_cm = D2D1_COMPOSITE_MODE_DESTINATION_IN; break;
          case PRISM_BLEND_MODE_CLEAR:
            use_blend = false; d2d_cm = D2D1_COMPOSITE_MODE_DESTINATION_OUT; break;
          default:
            use_blend = false; d2d_cm = D2D1_COMPOSITE_MODE_SOURCE_OVER; break;
        }

        HRESULT ehr = use_blend
                          ? entry->parent_dc->CreateEffect(CLSID_D2D1Blend, &eff)
                          : entry->parent_dc->CreateEffect(CLSID_D2D1Composite, &eff);
        if (SUCCEEDED(ehr) && eff != nullptr) {
          /* Input 0 = Destination (backdrop), Input 1 = Source (layer). */
          eff->SetInput(0, backdrop_bmp);
          eff->SetInput(1, entry->layer_bmp);
          if (use_blend) {
            (void)eff->SetValue(D2D1_BLEND_PROP_MODE, d2d_bm);
          } else {
            (void)eff->SetValue(D2D1_COMPOSITE_PROP_MODE, d2d_cm);
          }

          D2D1_MATRIX_3X2_F cur_parent_xf;
          entry->parent_dc->GetTransform(&cur_parent_xf);
          entry->parent_dc->SetTransform(entry->saved_parent_xf);
          if (entry->has_bounds_clip) {
            entry->parent_dc->PushAxisAlignedClip(
                entry->bounds_rect, D2D1_ANTIALIAS_MODE_PER_PRIMITIVE);
          }
          entry->parent_dc->SetTransform(D2D1::Matrix3x2F::Identity());
          ID2D1Image *eff_out = nullptr;
          eff->GetOutput(&eff_out);
          if (eff_out != nullptr) {
            entry->parent_dc->DrawImage(
                eff_out,
                nullptr,
                nullptr,
                D2D1_INTERPOLATION_MODE_NEAREST_NEIGHBOR,
                D2D1_COMPOSITE_MODE_SOURCE_COPY);
            win_safe_release(eff_out);
          }
          if (entry->has_bounds_clip) {
            entry->parent_dc->PopAxisAlignedClip();
          }
          entry->parent_dc->SetTransform(cur_parent_xf);

          eff->SetInput(0, nullptr);
          eff->SetInput(1, nullptr);
          win_safe_release(eff);
        }
      }
      win_safe_release(backdrop_bmp);
    }
  }
  win_safe_release(entry->layer_bmp);
}

/* ---- Single-pass non-overlapping union-clipped persistent backing rasterizer (D-06 / N-03) ---- */

static int32_t rasterize_commit_to_backing(
    prism_windows_host_t *host,
    const prism_frame_commit_view_t *commit) {
  if (!host->device_valid) {
    return PRISM_ERR_WINDOWS_DEVICE_LOST;
  }
  if (prism_frame_commit_is_noop(commit)) {
    host->stats.skipped_noop_frames += 1;
    return PRISM_OK;
  }

  ID2D1RenderTarget *rt = active_render_target(host);
  if (rt == nullptr || host->d2d_factory == nullptr) {
    return PRISM_ERR_WINDOWS_DEVICE_LOST;
  }

  host->stats.backing_draw_count += 1;
  if (prism_frame_commit_has_damage(commit) && !prism_frame_commit_has_ops(commit)) {
    host->stats.clear_only_frames += 1;
  }

  int32_t dcount = commit->damage_count;
  if (dcount <= 0) {
    return PRISM_OK;
  }

  /* Build non-overlapping union geometry group (D2D1_FILL_MODE_WINDING) of all damage_rects. */
  std::vector<ID2D1Geometry *> rect_geoms;
  rect_geoms.reserve(static_cast<size_t>(dcount));
  double bbox_min_x = host->logical_width;
  double bbox_min_y = host->logical_height;
  double bbox_max_x = 0.0;
  double bbox_max_y = 0.0;

  for (int32_t i = 0; i < dcount; i++) {
    prism_rect_t r;
    int32_t rc = prism_locus_damage_rect(commit, i, &r);
    if (rc != PRISM_OK) {
      for (ID2D1Geometry *g : rect_geoms) {
        g->Release();
      }
      host->stats.raster_errors += 1;
      return rc;
    }
    if (r.width <= 0.0 || r.height <= 0.0) {
      continue;
    }
    double x0 = r.x;
    double y0 = r.y;
    double x1 = r.x + r.width;
    double y1 = r.y + r.height;
    if (x0 < bbox_min_x) bbox_min_x = x0;
    if (y0 < bbox_min_y) bbox_min_y = y0;
    if (x1 > bbox_max_x) bbox_max_x = x1;
    if (y1 > bbox_max_y) bbox_max_y = y1;

    ID2D1RectangleGeometry *rg = nullptr;
    HRESULT hr = host->d2d_factory->CreateRectangleGeometry(
        D2D1::RectF(
            static_cast<FLOAT>(x0),
            static_cast<FLOAT>(y0),
            static_cast<FLOAT>(x1),
            static_cast<FLOAT>(y1)),
        &rg);
    if (FAILED(hr) || rg == nullptr) {
      for (ID2D1Geometry *g : rect_geoms) {
        g->Release();
      }
      host->stats.raster_errors += 1;
      return PRISM_ERR_OUT_OF_MEMORY;
    }
    rect_geoms.push_back(rg);
  }

  if (rect_geoms.empty()) {
    return PRISM_OK;
  }

  if (bbox_min_x < 0.0) bbox_min_x = 0.0;
  if (bbox_min_y < 0.0) bbox_min_y = 0.0;
  if (bbox_max_x > host->logical_width) bbox_max_x = host->logical_width;
  if (bbox_max_y > host->logical_height) bbox_max_y = host->logical_height;
  if (bbox_max_x <= bbox_min_x || bbox_max_y <= bbox_min_y) {
    for (ID2D1Geometry *g : rect_geoms) {
      g->Release();
    }
    return PRISM_OK;
  }

  ID2D1GeometryGroup *union_geom = nullptr;
  HRESULT hr = host->d2d_factory->CreateGeometryGroup(
      D2D1_FILL_MODE_WINDING,
      rect_geoms.data(),
      static_cast<UINT32>(rect_geoms.size()),
      &union_geom);
  for (ID2D1Geometry *g : rect_geoms) {
    g->Release();
  }
  rect_geoms.clear();
  if (FAILED(hr) || union_geom == nullptr) {
    host->stats.raster_errors += 1;
    return PRISM_ERR_OUT_OF_MEMORY;
  }

  D2D1_COLOR_F bg_color = D2D1::ColorF(
      static_cast<FLOAT>(host->bg_r) / 255.0f,
      static_cast<FLOAT>(host->bg_g) / 255.0f,
      static_cast<FLOAT>(host->bg_b) / 255.0f,
      static_cast<FLOAT>(host->bg_a) / 255.0f);
  ID2D1SolidColorBrush *bg_brush = acquire_cached_solid_brush(host, rt, nullptr, bg_color);
  if (bg_brush == nullptr) {
    win_safe_release(union_geom);
    if (host->d3d_device != nullptr && host->d3d_device->GetDeviceRemovedReason() != S_OK) {
      host->last_device_hr = DXGI_ERROR_DEVICE_REMOVED;
      teardown_graphics_device_and_backing(host);
      host->stats.device_loss_count += 1;
      return PRISM_ERR_WINDOWS_DEVICE_LOST;
    }
    host->stats.raster_errors += 1;
    return PRISM_ERR_OUT_OF_MEMORY;
  }

  D2D1_RECT_F union_bounds = D2D1::RectF(
      static_cast<FLOAT>(bbox_min_x),
      static_cast<FLOAT>(bbox_min_y),
      static_cast<FLOAT>(bbox_max_x),
      static_cast<FLOAT>(bbox_max_y));

  /*
   * When the commit contains non-Normal BlendModes on D2D 1.1 DeviceContext,
   * render onto a readable staging target (`work_bmp`) initialized from `backing_bitmap`
   * so blend layers can snapshot the exact up-to-date backdrop without an outer
   * `PushLayer` blocking `CopyFromBitmap`, then copy `work_bmp` back clipped strictly
   * to `union_geom`.
   */
  bool use_blend_work_bmp =
      (host->d2d_dc != nullptr && host->backing_bitmap != nullptr &&
       win_commit_has_non_normal_blend(commit));
  ID2D1Bitmap1 *work_bmp = nullptr;
  if (use_blend_work_bmp) {
    FLOAT dpi = static_cast<FLOAT>(96.0 * ((host->scale_factor > 0.0) ? host->scale_factor : 1.0));
    D2D1_BITMAP_PROPERTIES1 wbp = D2D1::BitmapProperties1(
        D2D1_BITMAP_OPTIONS_TARGET,
        D2D1::PixelFormat(DXGI_FORMAT_B8G8R8A8_UNORM, D2D1_ALPHA_MODE_PREMULTIPLIED),
        dpi,
        dpi);
    if (SUCCEEDED(host->d2d_dc->CreateBitmap(
            D2D1::SizeU(
                static_cast<UINT32>(host->phys_width), static_cast<UINT32>(host->phys_height)),
            nullptr,
            0,
            wbp,
            &work_bmp)) &&
        work_bmp != nullptr) {
      if (SUCCEEDED(work_bmp->CopyFromBitmap(nullptr, host->backing_bitmap, nullptr))) {
        host->d2d_dc->SetTarget(work_bmp);
      } else {
        win_safe_release(work_bmp);
        use_blend_work_bmp = false;
      }
    } else {
      win_safe_release(work_bmp);
      use_blend_work_bmp = false;
    }
  }

  rt->BeginDraw();
  rt->SetTransform(D2D1::Matrix3x2F::Identity());
  rt->SetAntialiasMode(D2D1_ANTIALIAS_MODE_PER_PRIMITIVE);

  /*
   * D-06 / N-03: NEVER call ID2D1RenderTarget::Clear() in incremental frames
   * because Clear() ignores PushLayer and clip regions. Instead, clip ONCE to
   * the non-overlapping WINDING union geometry group and fill ONLY union_geom
   * with bg_brush before replaying RenderOps ONCE in topological order.
   */
  bool pushed_union_layer = false;
  if (use_blend_work_bmp) {
    host->d2d_dc->SetPrimitiveBlend(D2D1_PRIMITIVE_BLEND_COPY);
    host->d2d_dc->SetAntialiasMode(D2D1_ANTIALIAS_MODE_ALIASED);
    host->d2d_dc->FillGeometry(union_geom, bg_brush);
    host->d2d_dc->SetPrimitiveBlend(D2D1_PRIMITIVE_BLEND_SOURCE_OVER);
    host->d2d_dc->SetAntialiasMode(D2D1_ANTIALIAS_MODE_PER_PRIMITIVE);
  } else if (host->bg_a < 255 && host->d2d_dc != nullptr) {
    host->d2d_dc->SetPrimitiveBlend(D2D1_PRIMITIVE_BLEND_COPY);
    host->d2d_dc->SetAntialiasMode(D2D1_ANTIALIAS_MODE_ALIASED);
    host->d2d_dc->FillGeometry(union_geom, bg_brush);
    host->d2d_dc->SetPrimitiveBlend(D2D1_PRIMITIVE_BLEND_SOURCE_OVER);
    host->d2d_dc->SetAntialiasMode(D2D1_ANTIALIAS_MODE_PER_PRIMITIVE);
    push_host_layer(
        host,
        rt,
        union_bounds,
        union_geom,
        D2D1_ANTIALIAS_MODE_ALIASED,
        1.0f,
        D2D1_LAYER_OPTIONS1_INITIALIZE_FROM_BACKGROUND);
    pushed_union_layer = true;
  } else {
    push_host_layer(
        host,
        rt,
        union_bounds,
        union_geom,
        D2D1_ANTIALIAS_MODE_ALIASED,
        1.0f,
        D2D1_LAYER_OPTIONS1_NONE);
    pushed_union_layer = true;
    rt->SetAntialiasMode(D2D1_ANTIALIAS_MODE_ALIASED);
    rt->FillGeometry(union_geom, bg_brush);
    rt->SetAntialiasMode(D2D1_ANTIALIAS_MODE_PER_PRIMITIVE);
  }

  int32_t raster_rc = PRISM_OK;
  ID2D1RenderTarget *cur_rt = rt;
  ID2D1DeviceContext *cur_dc = host->d2d_dc;
  ID2D1Bitmap1 *cur_target_bmp = use_blend_work_bmp ? work_bmp : host->backing_bitmap;
  int32_t active_blend_idx = -1;

  std::vector<prism_win_transform_entry> transform_stack;
  std::vector<prism_win_clip_entry> clip_stack;
  std::vector<prism_win_opacity_entry> opacity_stack;

  if (prism_frame_commit_has_ops(commit)) {
    prism_locus_op_cursor_t cur;
    prism_locus_op_cursor_init(&cur, commit);
    prism_locus_op_t op;
    for (;;) {
      int32_t step = prism_locus_next_op(&cur, &op);
      if (step != 1) {
        if (step < 0 && raster_rc == PRISM_OK) {
          raster_rc = step;
        }
        break;
      }

      switch (op.opcode) {
        case PRISM_LOCUS_OP_PUSH_TRANSFORM: {
          D2D1_MATRIX_3X2_F prev;
          cur_rt->GetTransform(&prev);
          transform_stack.push_back(prism_win_transform_entry{prev, cur_rt});
          D2D1::Matrix3x2F local(
              static_cast<FLOAT>(op.transform.a),
              static_cast<FLOAT>(op.transform.b),
              static_cast<FLOAT>(op.transform.c),
              static_cast<FLOAT>(op.transform.d),
              static_cast<FLOAT>(op.transform.e),
              static_cast<FLOAT>(op.transform.f));
          D2D1::Matrix3x2F prev_mat(
              prev._11, prev._12, prev._21, prev._22, prev._31, prev._32);
          D2D1::Matrix3x2F combined;
          combined.SetProduct(local, prev_mat);
          cur_rt->SetTransform(combined);
          break;
        }

        case PRISM_LOCUS_OP_POP_TRANSFORM:
          if (!transform_stack.empty() && transform_stack.back().owner_rt == cur_rt) {
            D2D1_MATRIX_3X2_F prev = transform_stack.back().mat;
            transform_stack.pop_back();
            cur_rt->SetTransform(prev);
          }
          break;

        case PRISM_LOCUS_OP_PUSH_CLIP_RECT:
          cur_rt->PushAxisAlignedClip(
              D2D1::RectF(
                  static_cast<FLOAT>(op.rect.x),
                  static_cast<FLOAT>(op.rect.y),
                  static_cast<FLOAT>(op.rect.x + op.rect.width),
                  static_cast<FLOAT>(op.rect.y + op.rect.height)),
              D2D1_ANTIALIAS_MODE_PER_PRIMITIVE);
          clip_stack.push_back(prism_win_clip_entry{PRISM_WIN_CLIP_AXIS_ALIGNED, cur_rt});
          break;

        case PRISM_LOCUS_OP_PUSH_CLIP_ROUNDED_RECT: {
          ID2D1Geometry *rr_geom = create_rounded_rect_geometry(host->d2d_factory, &op.rounded_rect);
          if (rr_geom != nullptr) {
            D2D1_RECT_F cb = D2D1::RectF(
                static_cast<FLOAT>(op.rounded_rect.rect.x),
                static_cast<FLOAT>(op.rounded_rect.rect.y),
                static_cast<FLOAT>(op.rounded_rect.rect.x + op.rounded_rect.rect.width),
                static_cast<FLOAT>(op.rounded_rect.rect.y + op.rounded_rect.rect.height));
            push_rt_layer(
                cur_dc,
                cur_rt,
                cb,
                rr_geom,
                D2D1_ANTIALIAS_MODE_PER_PRIMITIVE,
                1.0f,
                D2D1_LAYER_OPTIONS1_NONE);
            win_safe_release(rr_geom);
            clip_stack.push_back(prism_win_clip_entry{PRISM_WIN_CLIP_LAYER, cur_rt});
          } else {
            cur_rt->PushAxisAlignedClip(
                D2D1::RectF(0.0f, 0.0f, 0.0f, 0.0f), D2D1_ANTIALIAS_MODE_ALIASED);
            clip_stack.push_back(prism_win_clip_entry{PRISM_WIN_CLIP_AXIS_ALIGNED, cur_rt});
          }
          break;
        }

        case PRISM_LOCUS_OP_PUSH_CLIP_PATH: {
          host->stats.clip_path_calls += 1;
          bool has_closed = false;
          bool is_empty = true;
          ID2D1PathGeometry *pgeom =
              create_path_geometry_from_op(host->d2d_factory, &op, &has_closed, &is_empty);
          (void)has_closed;
          if (pgeom != nullptr && !is_empty) {
            D2D1_RECT_F pb = D2D1::InfiniteRect();
            (void)pgeom->GetBounds(nullptr, &pb);
            push_rt_layer(
                cur_dc,
                cur_rt,
                pb,
                pgeom,
                D2D1_ANTIALIAS_MODE_PER_PRIMITIVE,
                1.0f,
                D2D1_LAYER_OPTIONS1_NONE);
            win_safe_release(pgeom);
            clip_stack.push_back(prism_win_clip_entry{PRISM_WIN_CLIP_LAYER, cur_rt});
          } else {
            win_safe_release(pgeom);
            /* Empty clip path clips out 100% of enclosed draws. */
            cur_rt->PushAxisAlignedClip(
                D2D1::RectF(0.0f, 0.0f, 0.0f, 0.0f), D2D1_ANTIALIAS_MODE_ALIASED);
            clip_stack.push_back(prism_win_clip_entry{PRISM_WIN_CLIP_AXIS_ALIGNED, cur_rt});
          }
          break;
        }

        case PRISM_LOCUS_OP_POP_CLIP:
          if (!clip_stack.empty() && clip_stack.back().owner_rt == cur_rt) {
            prism_win_clip_entry ce = clip_stack.back();
            clip_stack.pop_back();
            if (ce.kind == PRISM_WIN_CLIP_AXIS_ALIGNED) {
              cur_rt->PopAxisAlignedClip();
            } else if (ce.kind == PRISM_WIN_CLIP_LAYER) {
              cur_rt->PopLayer();
            }
          }
          break;

        case PRISM_LOCUS_OP_PUSH_OPACITY_LAYER: {
          if (op.blend_mode != PRISM_BLEND_MODE_NORMAL && cur_dc != nullptr &&
              cur_target_bmp != nullptr && use_blend_work_bmp) {
            prism_win_opacity_entry entry;
            if (win_begin_blend_layer(
                    host, cur_dc, cur_target_bmp, active_blend_idx, clip_stack.size(), &op, &entry)) {
              opacity_stack.push_back(entry);
              active_blend_idx = static_cast<int32_t>(opacity_stack.size() - 1);
              cur_rt = opacity_stack.back().layer_dc;
              cur_dc = opacity_stack.back().layer_dc;
              cur_target_bmp = opacity_stack.back().layer_bmp;
              break;
            }
          }
          D2D1_RECT_F ob = (op.rect.width > 0.0 && op.rect.height > 0.0)
                               ? D2D1::RectF(
                                     static_cast<FLOAT>(op.rect.x),
                                     static_cast<FLOAT>(op.rect.y),
                                     static_cast<FLOAT>(op.rect.x + op.rect.width),
                                     static_cast<FLOAT>(op.rect.y + op.rect.height))
                               : D2D1::InfiniteRect();
          push_rt_layer(
              cur_dc,
              cur_rt,
              ob,
              nullptr,
              D2D1_ANTIALIAS_MODE_PER_PRIMITIVE,
              static_cast<FLOAT>(op.opacity),
              D2D1_LAYER_OPTIONS1_NONE);
          prism_win_opacity_entry norm = {};
          norm.is_blend_offscreen = false;
          norm.parent_rt = cur_rt;
          norm.parent_blend_idx = active_blend_idx;
          norm.clip_depth_at_push = clip_stack.size();
          opacity_stack.push_back(norm);
          break;
        }

        case PRISM_LOCUS_OP_POP_OPACITY_LAYER:
          if (!opacity_stack.empty()) {
            prism_win_opacity_entry entry = opacity_stack.back();
            opacity_stack.pop_back();
            if (entry.is_blend_offscreen) {
              win_unwind_clips_for_rt(clip_stack, entry.layer_dc);
              win_discard_transforms_for_rt(transform_stack, entry.layer_dc);
              win_end_blend_layer(host, &entry, true);
              cur_rt = entry.parent_rt;
              cur_dc = entry.parent_dc;
              cur_target_bmp = entry.parent_bmp;
              active_blend_idx = entry.parent_blend_idx;
            } else if (entry.parent_rt != nullptr) {
              win_unwind_clips_above_depth(clip_stack, entry.parent_rt, entry.clip_depth_at_push);
              entry.parent_rt->PopLayer();
            }
          }
          break;

        case PRISM_LOCUS_OP_DRAW_RECT_FILL:
          if (op.paint_kind == PRISM_PAINT_LINEAR_GRADIENT ||
              op.paint_kind == PRISM_PAINT_RADIAL_GRADIENT) {
            host->stats.gradient_draw_calls += 1;
          }
          draw_rect_fill_win(
              host, cur_rt, win_resolve_active_solid_slot(opacity_stack, active_blend_idx), &op);
          break;

        case PRISM_LOCUS_OP_DRAW_RECT_STROKE:
          if (op.paint_kind == PRISM_PAINT_LINEAR_GRADIENT ||
              op.paint_kind == PRISM_PAINT_RADIAL_GRADIENT) {
            host->stats.gradient_draw_calls += 1;
          }
          draw_rect_stroke_aligned_win(
              host, cur_rt, win_resolve_active_solid_slot(opacity_stack, active_blend_idx), &op);
          break;

        case PRISM_LOCUS_OP_DRAW_ROUNDED_RECT_FILL:
          if (op.paint_kind == PRISM_PAINT_LINEAR_GRADIENT ||
              op.paint_kind == PRISM_PAINT_RADIAL_GRADIENT) {
            host->stats.gradient_draw_calls += 1;
          }
          draw_rounded_rect_fill_win(
              host, cur_rt, win_resolve_active_solid_slot(opacity_stack, active_blend_idx), &op);
          break;

        case PRISM_LOCUS_OP_DRAW_ROUNDED_RECT_STROKE:
          if (op.paint_kind == PRISM_PAINT_LINEAR_GRADIENT ||
              op.paint_kind == PRISM_PAINT_RADIAL_GRADIENT) {
            host->stats.gradient_draw_calls += 1;
          }
          draw_rounded_rect_stroke_aligned_win(
              host, cur_dc, cur_rt, win_resolve_active_solid_slot(opacity_stack, active_blend_idx), &op);
          break;

        case PRISM_LOCUS_OP_DRAW_BOX_SHADOW:
          host->stats.box_shadow_draw_calls += 1;
          draw_box_shadow_win(
              host,
              cur_dc,
              cur_rt,
              win_resolve_active_solid_slot(opacity_stack, active_blend_idx),
              &op,
              union_bounds);
          break;

        case PRISM_LOCUS_OP_DRAW_PATH_FILL:
          host->stats.path_draw_calls += 1;
          if (op.paint_kind == PRISM_PAINT_LINEAR_GRADIENT ||
              op.paint_kind == PRISM_PAINT_RADIAL_GRADIENT) {
            host->stats.gradient_draw_calls += 1;
          }
          draw_path_fill_win(
              host, cur_rt, win_resolve_active_solid_slot(opacity_stack, active_blend_idx), &op);
          break;

        case PRISM_LOCUS_OP_DRAW_PATH_STROKE:
          host->stats.path_draw_calls += 1;
          if (op.paint_kind == PRISM_PAINT_LINEAR_GRADIENT ||
              op.paint_kind == PRISM_PAINT_RADIAL_GRADIENT) {
            host->stats.gradient_draw_calls += 1;
          }
          draw_path_stroke_aligned_win(
              host, cur_dc, cur_rt, win_resolve_active_solid_slot(opacity_stack, active_blend_idx), &op);
          break;

        case PRISM_LOCUS_OP_DRAW_TEXT_RUN: {
          ID2D1SolidColorBrush *txt_br = acquire_cached_solid_brush(
              host,
              cur_rt,
              win_resolve_active_solid_slot(opacity_stack, active_blend_idx),
              D2D1::ColorF(
                  static_cast<FLOAT>(op.color.r),
                  static_cast<FLOAT>(op.color.g),
                  static_cast<FLOAT>(op.color.b),
                  static_cast<FLOAT>(op.color.a)));
          int32_t trc = prism_windows_text_draw_with_brush(&host->text_engine, cur_rt, txt_br, &op);
          if (trc != PRISM_OK && raster_rc == PRISM_OK) {
            raster_rc = trc;
          }
          break;
        }

        case PRISM_LOCUS_OP_DRAW_IMAGE: {
          int32_t irc = draw_image_win(host, cur_dc, cur_rt, &op);
          if (irc != PRISM_OK && raster_rc == PRISM_OK) {
            raster_rc = irc;
          }
          break;
        }

        default:
          break;
      }
    }
  }

  /* Unwind any unbalanced inner stacks defensively in LIFO order before closing the frame. */
  while (!opacity_stack.empty()) {
    prism_win_opacity_entry entry = opacity_stack.back();
    opacity_stack.pop_back();
    if (entry.is_blend_offscreen) {
      win_unwind_clips_for_rt(clip_stack, entry.layer_dc);
      win_discard_transforms_for_rt(transform_stack, entry.layer_dc);
      win_end_blend_layer(host, &entry, false);
    } else if (entry.parent_rt != nullptr) {
      win_unwind_clips_above_depth(clip_stack, entry.parent_rt, entry.clip_depth_at_push);
      entry.parent_rt->PopLayer();
    }
  }
  win_unwind_clips_for_rt(clip_stack, rt);

  if (pushed_union_layer) {
    rt->PopLayer(); /* Pop the single non-overlapping union clip layer */
  }
  HRESULT end_hr = rt->EndDraw();

  if (use_blend_work_bmp && work_bmp != nullptr) {
    host->d2d_dc->SetTarget(host->backing_bitmap);
    if (SUCCEEDED(end_hr)) {
      ID2D1SolidColorBrush *zero_br = acquire_cached_solid_brush(
          host, host->d2d_dc, nullptr, D2D1::ColorF(0.0f, 0.0f, 0.0f, 0.0f));
      host->d2d_dc->BeginDraw();
      host->d2d_dc->SetTransform(D2D1::Matrix3x2F::Identity());
      if (zero_br != nullptr) {
        host->d2d_dc->SetPrimitiveBlend(D2D1_PRIMITIVE_BLEND_COPY);
        host->d2d_dc->SetAntialiasMode(D2D1_ANTIALIAS_MODE_ALIASED);
        host->d2d_dc->FillGeometry(union_geom, zero_br);
        host->d2d_dc->SetPrimitiveBlend(D2D1_PRIMITIVE_BLEND_SOURCE_OVER);
        host->d2d_dc->SetAntialiasMode(D2D1_ANTIALIAS_MODE_PER_PRIMITIVE);
      }
      push_host_layer(
          host,
          host->d2d_dc,
          union_bounds,
          union_geom,
          D2D1_ANTIALIAS_MODE_ALIASED,
          1.0f,
          D2D1_LAYER_OPTIONS1_NONE);
      host->d2d_dc->DrawImage(
          work_bmp,
          nullptr,
          nullptr,
          D2D1_INTERPOLATION_MODE_NEAREST_NEIGHBOR,
          D2D1_COMPOSITE_MODE_SOURCE_OVER);
      host->d2d_dc->PopLayer();
      end_hr = host->d2d_dc->EndDraw();
    }
    win_safe_release(work_bmp);
  }

  win_safe_release(union_geom);

  if (end_hr == D2DERR_RECREATE_TARGET ||
      end_hr == DXGI_ERROR_DEVICE_REMOVED ||
      end_hr == DXGI_ERROR_DEVICE_RESET ||
      (FAILED(end_hr) && host->d3d_device != nullptr &&
       host->d3d_device->GetDeviceRemovedReason() != S_OK)) {
    host->last_device_hr = (end_hr == D2DERR_RECREATE_TARGET) ? end_hr : DXGI_ERROR_DEVICE_REMOVED;
    teardown_graphics_device_and_backing(host);
    host->stats.device_loss_count += 1;
    return PRISM_ERR_WINDOWS_DEVICE_LOST;
  }
  if (FAILED(end_hr) && raster_rc == PRISM_OK) {
    raster_rc = PRISM_ERR_INVALID_VALUE;
  }
  if (raster_rc == PRISM_OK && host->window_mode == PRISM_WINDOWS_WINDOW_MODE_ONSCREEN) {
    int32_t present_rc = win_present_onscreen(host, commit);
    if (present_rc == PRISM_ERR_WINDOWS_DEVICE_LOST) {
      return present_rc;
    }
    if (present_rc != PRISM_OK) {
      raster_rc = present_rc;
    }
  }
  if (raster_rc != PRISM_OK) {
    host->stats.raster_errors += 1;
  }
  return raster_rc;
}

/* ---- C11 vtable callbacks bridged via multi-window router (D-04, N-02: NO reentrant bridge calls) ---- */

static int32_t win_window_measure_text(
    void *user_data,
    uint64_t window_handle,
    const uint16_t *text_utf16,
    int32_t text_utf16_len,
    const uint16_t *font_family_utf16,
    int32_t font_family_utf16_len,
    const prism_text_measure_params_t *params,
    prism_text_measure_result_t *out_result) {
  prism_windows_host_t *host = static_cast<prism_windows_host_t *>(user_data);
  if (host == nullptr) {
    return PRISM_ERR_INVALID_ARG;
  }
  if (host->window_handle != PRISM_INVALID_WINDOW_HANDLE &&
      window_handle != host->window_handle) {
    host->stats.wrong_handle_callbacks += 1;
    return PRISM_ERR_STALE_WINDOW;
  }
  return prism_windows_text_measure(
      &host->text_engine,
      text_utf16,
      text_utf16_len,
      font_family_utf16,
      font_family_utf16_len,
      params,
      out_result);
}

static void win_window_release_layout_text(
    void *user_data,
    uint64_t window_handle,
    int32_t shaped_text_id) {
  prism_windows_host_t *host = static_cast<prism_windows_host_t *>(user_data);
  if (host == nullptr) {
    return;
  }
  if (host->window_handle != PRISM_INVALID_WINDOW_HANDLE &&
      window_handle != host->window_handle) {
    host->stats.wrong_handle_callbacks += 1;
    return;
  }
  (void)prism_text_pool_release_layout(&host->text_pool, shaped_text_id);
}

/* ---- Q-05 Synchronous TextLayoutQuery & Win32 CF_UNICODETEXT clipboard callbacks (D-03, D-06) ---- */

static int32_t win_window_caret_rect(
    void *user_data,
    uint64_t window_handle,
    int32_t shaped_text_id,
    int32_t utf16_offset,
    int32_t *out_valid,
    prism_rect_t *out_rect) {
  prism_windows_host_t *host = static_cast<prism_windows_host_t *>(user_data);
  if (host == nullptr) {
    return PRISM_ERR_INVALID_ARG;
  }
  if (host->window_handle != PRISM_INVALID_WINDOW_HANDLE &&
      window_handle != host->window_handle) {
    host->stats.wrong_handle_callbacks += 1;
    return PRISM_ERR_STALE_WINDOW;
  }
  return prism_windows_text_caret_rect(
      &host->text_engine, shaped_text_id, utf16_offset, out_valid, out_rect);
}

static int32_t win_window_selection_rects(
    void *user_data,
    uint64_t window_handle,
    int32_t shaped_text_id,
    int32_t start_utf16,
    int32_t end_utf16,
    prism_rect_t *out_rects,
    int32_t max_rects,
    int32_t *out_count) {
  prism_windows_host_t *host = static_cast<prism_windows_host_t *>(user_data);
  if (host == nullptr) {
    return PRISM_ERR_INVALID_ARG;
  }
  if (host->window_handle != PRISM_INVALID_WINDOW_HANDLE &&
      window_handle != host->window_handle) {
    host->stats.wrong_handle_callbacks += 1;
    return PRISM_ERR_STALE_WINDOW;
  }
  return prism_windows_text_selection_rects(
      &host->text_engine,
      shaped_text_id,
      start_utf16,
      end_utf16,
      out_rects,
      max_rects,
      out_count);
}

static int32_t win_window_hit_test_point(
    void *user_data,
    uint64_t window_handle,
    int32_t shaped_text_id,
    double local_x,
    double local_y,
    int32_t *out_valid,
    prism_text_hit_result_t *out_hit) {
  prism_windows_host_t *host = static_cast<prism_windows_host_t *>(user_data);
  if (host == nullptr) {
    return PRISM_ERR_INVALID_ARG;
  }
  if (host->window_handle != PRISM_INVALID_WINDOW_HANDLE &&
      window_handle != host->window_handle) {
    host->stats.wrong_handle_callbacks += 1;
    return PRISM_ERR_STALE_WINDOW;
  }
  return prism_windows_text_hit_test_point(
      &host->text_engine, shaped_text_id, local_x, local_y, out_valid, out_hit);
}

static BOOL win_open_clipboard_with_retry(HWND hwnd) {
  for (int attempt = 0; attempt < 8; attempt++) {
    if (OpenClipboard(hwnd)) {
      return TRUE;
    }
    Sleep(2);
  }
  return FALSE;
}

static int32_t win_clipboard_write_internal(
    prism_windows_host_t *host,
    const uint16_t *text_utf16,
    int32_t text_utf16_len) {
  if (host == nullptr || text_utf16_len < 0 ||
      (text_utf16_len > 0 && text_utf16 == nullptr) ||
      text_utf16_len > PRISM_HOST_EVENT_MAX_UTF16_LEN) {
    return PRISM_ERR_INVALID_ARG;
  }
  host->stats.clipboard_write_calls += 1;

  if (win_open_clipboard_with_retry(host->hwnd)) {
    if (!EmptyClipboard()) {
      CloseClipboard();
    } else {
      size_t alloc_bytes = (static_cast<size_t>(text_utf16_len) + 1U) * sizeof(uint16_t);
      HGLOBAL hmem = GlobalAlloc(GMEM_MOVEABLE, alloc_bytes);
      if (hmem == nullptr) {
        CloseClipboard();
        return PRISM_ERR_OUT_OF_MEMORY;
      }
      uint16_t *dst = static_cast<uint16_t *>(GlobalLock(hmem));
      if (dst == nullptr) {
        GlobalFree(hmem);
        CloseClipboard();
        return PRISM_ERR_OUT_OF_MEMORY;
      }
      if (text_utf16_len > 0) {
        std::memcpy(dst, text_utf16, static_cast<size_t>(text_utf16_len) * sizeof(uint16_t));
      }
      dst[text_utf16_len] = 0;
      GlobalUnlock(hmem);
      if (SetClipboardData(CF_UNICODETEXT, hmem) == nullptr) {
        GlobalFree(hmem);
        CloseClipboard();
      } else {
        CloseClipboard();
        host->stats.win32_clipboard_os_ops += 1;
        return PRISM_OK;
      }
    }
  }

  /* Bounded fallback ONLY when headless OS clipboard could not be opened after retries (R-06). */
  if (text_utf16_len > host->fallback_clip_cap) {
    uint16_t *next = static_cast<uint16_t *>(
        std::realloc(host->fallback_clip_utf16, static_cast<size_t>(text_utf16_len) * sizeof(uint16_t)));
    if (next == nullptr) {
      return PRISM_ERR_OUT_OF_MEMORY;
    }
    host->fallback_clip_utf16 = next;
    host->fallback_clip_cap = text_utf16_len;
  }
  if (text_utf16_len > 0) {
    std::memcpy(
        host->fallback_clip_utf16,
        text_utf16,
        static_cast<size_t>(text_utf16_len) * sizeof(uint16_t));
  }
  host->fallback_clip_len = text_utf16_len;
  host->stats.clipboard_fallback_ops += 1;
  return PRISM_OK;
}

static int32_t win_clipboard_read_internal(
    prism_windows_host_t *host,
    uint16_t *out_utf16,
    int32_t out_cap,
    int32_t *out_len) {
  if (host == nullptr || out_len == nullptr || out_cap < 0 ||
      (out_cap > 0 && out_utf16 == nullptr)) {
    return PRISM_ERR_INVALID_ARG;
  }
  *out_len = 0;
  host->stats.clipboard_read_calls += 1;

  if (win_open_clipboard_with_retry(host->hwnd)) {
    if (!IsClipboardFormatAvailable(CF_UNICODETEXT)) {
      CloseClipboard();
      host->stats.win32_clipboard_os_ops += 1;
      *out_len = 0;
      return PRISM_OK;
    }
    HANDLE hdata = GetClipboardData(CF_UNICODETEXT);
    if (hdata == nullptr) {
      CloseClipboard();
      host->stats.win32_clipboard_os_ops += 1;
      *out_len = 0;
      return PRISM_OK;
    }
    size_t max_units = GlobalSize(hdata) / sizeof(uint16_t);
    const uint16_t *src = static_cast<const uint16_t *>(GlobalLock(hdata));
    if (src == nullptr) {
      CloseClipboard();
      return PRISM_ERR_NOT_AVAILABLE;
    }
    size_t slen = 0;
    while (slen < max_units && src[slen] != 0) {
      slen += 1;
    }
    if (slen > static_cast<size_t>(PRISM_HOST_EVENT_MAX_UTF16_LEN)) {
      slen = static_cast<size_t>(PRISM_HOST_EVENT_MAX_UTF16_LEN);
    }
    int32_t len32 = static_cast<int32_t>(slen);
    *out_len = len32;
    if (len32 > out_cap) {
      GlobalUnlock(hdata);
      CloseClipboard();
      return PRISM_ERR_BUFFER_TOO_SMALL;
    }
    if (len32 > 0) {
      std::memcpy(out_utf16, src, static_cast<size_t>(len32) * sizeof(uint16_t));
    }
    GlobalUnlock(hdata);
    CloseClipboard();
    host->stats.win32_clipboard_os_ops += 1;
    return PRISM_OK;
  }

  /* Bounded fallback read when OS clipboard lock could not be acquired after retries. */
  host->stats.clipboard_fallback_ops += 1;
  *out_len = host->fallback_clip_len;
  if (host->fallback_clip_len > out_cap) {
    return PRISM_ERR_BUFFER_TOO_SMALL;
  }
  if (host->fallback_clip_len > 0 && host->fallback_clip_utf16 != nullptr) {
    std::memcpy(
        out_utf16,
        host->fallback_clip_utf16,
        static_cast<size_t>(host->fallback_clip_len) * sizeof(uint16_t));
  }
  return PRISM_OK;
}

static int32_t win_window_clipboard_write_utf16(
    void *user_data,
    uint64_t window_handle,
    const uint16_t *text_utf16,
    int32_t text_utf16_len) {
  prism_windows_host_t *host = static_cast<prism_windows_host_t *>(user_data);
  if (host == nullptr) {
    return PRISM_ERR_INVALID_ARG;
  }
  if (host->window_handle != PRISM_INVALID_WINDOW_HANDLE &&
      window_handle != host->window_handle) {
    host->stats.wrong_handle_callbacks += 1;
    return PRISM_ERR_STALE_WINDOW;
  }
  return win_clipboard_write_internal(host, text_utf16, text_utf16_len);
}

static int32_t win_window_clipboard_read_utf16(
    void *user_data,
    uint64_t window_handle,
    uint16_t *out_utf16,
    int32_t out_cap,
    int32_t *out_len) {
  prism_windows_host_t *host = static_cast<prism_windows_host_t *>(user_data);
  if (host == nullptr) {
    return PRISM_ERR_INVALID_ARG;
  }
  if (host->window_handle != PRISM_INVALID_WINDOW_HANDLE &&
      window_handle != host->window_handle) {
    host->stats.wrong_handle_callbacks += 1;
    return PRISM_ERR_STALE_WINDOW;
  }
  return win_clipboard_read_internal(host, out_utf16, out_cap, out_len);
}

static void win_window_on_a11y_update(
    void *user_data,
    uint64_t window_handle,
    const uint8_t *update_bytes,
    int32_t update_len) {
  prism_windows_host_t *host = static_cast<prism_windows_host_t *>(user_data);
  if (host == nullptr || host->a11y == nullptr) {
    return;
  }
  prism_windows_a11y_on_update(host->a11y, window_handle, update_bytes, update_len);
}

static void win_window_on_menu_update(
    void *user_data,
    uint64_t window_handle,
    const uint8_t *update_bytes,
    int32_t update_len) {
  prism_windows_host_t *host = static_cast<prism_windows_host_t *>(user_data);
  if (host == nullptr || host->menu == nullptr) {
    return;
  }
  prism_windows_menu_on_update(host->menu, window_handle, update_bytes, update_len);
}

static int32_t win_decode_wic_frame_to_straight_rgba8(
    IWICImagingFactory *wic_fac,
    IWICBitmapDecoder *decoder,
    int32_t *out_w,
    int32_t *out_h,
    std::vector<uint8_t> *out_rgba) {
  if (wic_fac == nullptr || decoder == nullptr ||
      out_w == nullptr || out_h == nullptr || out_rgba == nullptr) {
    return PRISM_ERR_INVALID_ARG;
  }
  *out_w = 0;
  *out_h = 0;
  out_rgba->clear();

  UINT frame_count = 0;
  HRESULT hr = decoder->GetFrameCount(&frame_count);
  if (FAILED(hr) || frame_count < 1U) {
    return PRISM_ERR_INVALID_VALUE;
  }
  IWICBitmapFrameDecode *frame = nullptr;
  hr = decoder->GetFrame(0U, &frame);
  if (FAILED(hr) || frame == nullptr) {
    return PRISM_ERR_INVALID_VALUE;
  }
  UINT w = 0U;
  UINT h = 0U;
  hr = frame->GetSize(&w, &h);
  if (FAILED(hr) || w < 1U || h < 1U ||
      w > static_cast<UINT>(PRISM_IMAGE_MAX_DIMENSION) ||
      h > static_cast<UINT>(PRISM_IMAGE_MAX_DIMENSION)) {
    win_safe_release(frame);
    return PRISM_ERR_INVALID_VALUE;
  }
  int64_t total_bytes64 = static_cast<int64_t>(w) * static_cast<int64_t>(h) * 4LL;
  if (total_bytes64 <= 0LL || total_bytes64 > static_cast<int64_t>(PRISM_IMAGE_MAX_PAYLOAD_BYTES)) {
    win_safe_release(frame);
    return PRISM_ERR_INVALID_VALUE;
  }

  IWICFormatConverter *conv = nullptr;
  hr = wic_fac->CreateFormatConverter(&conv);
  if (FAILED(hr) || conv == nullptr) {
    win_safe_release(frame);
    return PRISM_ERR_OUT_OF_MEMORY;
  }
  hr = conv->Initialize(
      frame,
      GUID_WICPixelFormat32bppRGBA,
      WICBitmapDitherTypeNone,
      nullptr,
      0.0,
      WICBitmapPaletteTypeCustom);
  if (FAILED(hr)) {
    win_safe_release(conv);
    win_safe_release(frame);
    return PRISM_ERR_INVALID_VALUE;
  }
  out_rgba->resize(static_cast<size_t>(total_bytes64));
  hr = conv->CopyPixels(
      nullptr,
      static_cast<UINT>(w * 4U),
      static_cast<UINT>(total_bytes64),
      out_rgba->data());
  win_safe_release(conv);
  win_safe_release(frame);
  if (FAILED(hr)) {
    out_rgba->clear();
    return PRISM_ERR_INVALID_VALUE;
  }
  *out_w = static_cast<int32_t>(w);
  *out_h = static_cast<int32_t>(h);
  return PRISM_OK;
}

static int32_t win_apply_image_update_wire(
    prism_windows_host_t *host,
    const uint8_t *update_bytes,
    int32_t update_len) {
  if (host == nullptr || !host->image_pool_initialized) {
    return PRISM_ERR_INVALID_ARG;
  }
  host->stats.image_update_calls += 1;
  if (update_bytes == nullptr || update_len <= 0) {
    host->stats.image_decode_errors += 1;
    return PRISM_ERR_INVALID_ARG;
  }
  prism_image_update_view_t view;
  int32_t err_off = -1;
  int32_t rc = prism_decode_image_update(
      update_bytes, static_cast<size_t>(update_len), &view, &err_off);
  if (rc != PRISM_OK) {
    host->stats.image_decode_errors += 1;
    return rc;
  }
  if (prism_image_update_is_full_reset(&view)) {
    size_t before = prism_image_pool_live_count(&host->image_pool);
    prism_image_pool_clear(&host->image_pool);
    if (before > 0U) {
      InterlockedExchangeAdd(&g_prism_win_image_live, -static_cast<LONG>(before));
    }
    host->stats.image_wire_full_resets += 1;
  }
  for (int32_t i = 0; i < view.remove_count; i++) {
    int32_t rid = prism_image_update_removed_id(&view, i);
    if (prism_image_pool_is_live(&host->image_pool, rid)) {
      if (prism_image_pool_release(&host->image_pool, rid) == PRISM_OK) {
        InterlockedDecrement(&g_prism_win_image_live);
        host->stats.image_wire_removals_applied += 1;
      }
    }
  }

  IWICImagingFactory *wic_fac = host->wic_factory;
  IWICImagingFactory *temp_wic_fac = nullptr;
  int32_t last_err = PRISM_OK;
  prism_image_upsert_cursor_t cur;
  prism_image_upsert_record_view_t rec;
  prism_image_upsert_cursor_init(&cur, &view);
  while (prism_image_upsert_next(&cur, &rec) == 1) {
    size_t before = prism_image_pool_live_count(&host->image_pool);
    int32_t upsert_rc = PRISM_ERR_INVALID_VALUE;
    if (rec.source_kind == PRISM_IMAGE_SOURCE_RGBA8) {
      upsert_rc = prism_image_pool_upsert_rgba8_with_id(
          &host->image_pool,
          rec.image_id,
          rec.width,
          rec.height,
          rec.payload_bytes,
          rec.stride);
    } else if (rec.source_kind == PRISM_IMAGE_SOURCE_ENCODED_BYTES ||
               rec.source_kind == PRISM_IMAGE_SOURCE_FILE_PATH) {
      if (wic_fac == nullptr) {
        HRESULT fac_hr = CoCreateInstance(
            CLSID_WICImagingFactory,
            nullptr,
            CLSCTX_INPROC_SERVER,
            __uuidof(IWICImagingFactory),
            reinterpret_cast<void **>(&temp_wic_fac));
        if (SUCCEEDED(fac_hr) && temp_wic_fac != nullptr) {
          wic_fac = temp_wic_fac;
        }
      }
      if (wic_fac != nullptr) {
        if (rec.source_kind == PRISM_IMAGE_SOURCE_ENCODED_BYTES) {
          IWICStream *stream = nullptr;
          HRESULT hr = wic_fac->CreateStream(&stream);
          if (SUCCEEDED(hr) && stream != nullptr) {
            hr = stream->InitializeFromMemory(
                const_cast<WICInProcPointer>(rec.payload_bytes),
                static_cast<DWORD>(rec.payload_len));
            if (SUCCEEDED(hr)) {
              IWICBitmapDecoder *decoder = nullptr;
              hr = wic_fac->CreateDecoderFromStream(
                  stream, nullptr, WICDecodeMetadataCacheOnDemand, &decoder);
              if (SUCCEEDED(hr) && decoder != nullptr) {
                int32_t dec_w = 0;
                int32_t dec_h = 0;
                std::vector<uint8_t> dec_rgba;
                upsert_rc = win_decode_wic_frame_to_straight_rgba8(
                    wic_fac, decoder, &dec_w, &dec_h, &dec_rgba);
                win_safe_release(decoder);
                if (upsert_rc == PRISM_OK && !dec_rgba.empty()) {
                  upsert_rc = prism_image_pool_upsert_rgba8_with_id(
                      &host->image_pool,
                      rec.image_id,
                      dec_w,
                      dec_h,
                      dec_rgba.data(),
                      dec_w * 4);
                }
              }
            }
            win_safe_release(stream);
          }
        } else {
          int32_t u16_len = rec.payload_len / 2;
          std::wstring wpath(static_cast<size_t>(u16_len), L'\0');
          for (int32_t u = 0; u < u16_len; u++) {
            const uint8_t *p = rec.payload_bytes + static_cast<size_t>(u) * 2U;
            wpath[static_cast<size_t>(u)] = static_cast<wchar_t>(
                static_cast<uint16_t>(p[0]) | (static_cast<uint16_t>(p[1]) << 8));
          }
          IWICBitmapDecoder *decoder = nullptr;
          HRESULT hr = wic_fac->CreateDecoderFromFilename(
              wpath.c_str(),
              nullptr,
              GENERIC_READ,
              WICDecodeMetadataCacheOnDemand,
              &decoder);
          if (SUCCEEDED(hr) && decoder != nullptr) {
            int32_t dec_w = 0;
            int32_t dec_h = 0;
            std::vector<uint8_t> dec_rgba;
            upsert_rc = win_decode_wic_frame_to_straight_rgba8(
                wic_fac, decoder, &dec_w, &dec_h, &dec_rgba);
            win_safe_release(decoder);
            if (upsert_rc == PRISM_OK && !dec_rgba.empty()) {
              upsert_rc = prism_image_pool_upsert_rgba8_with_id(
                  &host->image_pool,
                  rec.image_id,
                  dec_w,
                  dec_h,
                  dec_rgba.data(),
                  dec_w * 4);
            }
          }
        }
      }
    }

    if (upsert_rc == PRISM_OK) {
      size_t after = prism_image_pool_live_count(&host->image_pool);
      LONG delta = static_cast<LONG>(static_cast<intptr_t>(after) - static_cast<intptr_t>(before));
      if (delta != 0L) {
        InterlockedExchangeAdd(&g_prism_win_image_live, delta);
      }
      host->stats.image_wire_upserts_applied += 1;
    } else {
      host->stats.image_decode_errors += 1;
      last_err = upsert_rc;
    }
  }
  win_safe_release(temp_wic_fac);
  return last_err;
}

static void win_window_on_image_update(
    void *user_data,
    uint64_t window_handle,
    const uint8_t *update_bytes,
    int32_t update_len) {
  (void)window_handle;
  prism_windows_host_t *host = static_cast<prism_windows_host_t *>(user_data);
  if (host == nullptr) {
    return;
  }
  (void)win_apply_image_update_wire(host, update_bytes, update_len);
}

static int32_t win_pool_rasterize_adapter(
    void *rasterize_ctx,
    const prism_frame_commit_view_t *commit) {
  prism_windows_host_t *host = static_cast<prism_windows_host_t *>(rasterize_ctx);
  return rasterize_commit_to_backing(host, commit);
}

static void win_apply_cursor(prism_windows_host_t *host, int32_t cursor_kind) {
  HCURSOR target = hcursor_for_kind(cursor_kind);
  if (cursor_kind != host->stats.current_cursor_kind || host->current_hcursor != target) {
    host->stats.cursor_change_count += 1;
  }
  host->stats.current_cursor_kind = cursor_kind;
  host->current_hcursor = target;
  if (target != nullptr) {
    SetCursor(target);
  }
  if (host->hwnd != nullptr) {
    (void)SendMessageW(
        host->hwnd,
        WM_SETCURSOR,
        reinterpret_cast<WPARAM>(host->hwnd),
        MAKELPARAM(HTCLIENT, WM_MOUSEMOVE));
  }
  host->stats.hcursor_matches_kind =
      (target != nullptr && host->current_hcursor == target) ? 1 : 0;
}

static void win_clear_staged_buffer(prism_windows_host_t *host) {
  std::free(host->staged_commit_bytes);
  host->staged_commit_bytes = nullptr;
  host->staged_commit_len = 0;
}

static void win_window_on_frame_commit(
    void *user_data,
    uint64_t window_handle,
    const uint8_t *commit_bytes,
    int32_t commit_len) {
  prism_windows_host_t *host = static_cast<prism_windows_host_t *>(user_data);
  if (host == nullptr) {
    return;
  }
  if (host->window_handle != PRISM_INVALID_WINDOW_HANDLE &&
      window_handle != host->window_handle) {
    host->stats.wrong_handle_callbacks += 1;
    return;
  }
  host->stats.commit_calls += 1;

  /* Cancel any previously superseded unconfirmed candidate before staging the new one. */
  if (host->has_staged_commit) {
    (void)prism_text_pool_cancel_candidate(&host->text_pool, &host->staged_commit);
    host->has_staged_commit = 0;
    win_clear_staged_buffer(host);
  }

  if (commit_bytes == nullptr || commit_len <= 0) {
    host->stats.decode_errors += 1;
    return;
  }

  prism_frame_commit_view_t view;
  int32_t err_off = 0;
  int32_t rc = prism_decode_frame_commit(
      commit_bytes, static_cast<size_t>(commit_len), &view, &err_off);
  if (rc != PRISM_OK) {
    host->stats.decode_errors += 1;
    return;
  }

  /* Copy borrowed commit wire bytes so we never retain a borrowed pointer across callbacks. */
  uint8_t *copy = static_cast<uint8_t *>(std::malloc(static_cast<size_t>(commit_len)));
  if (copy == nullptr) {
    host->stats.raster_errors += 1;
    return;
  }
  std::memcpy(copy, commit_bytes, static_cast<size_t>(commit_len));

  prism_frame_commit_view_t owned_view;
  if (prism_decode_frame_commit(
          copy, static_cast<size_t>(commit_len), &owned_view, &err_off) != PRISM_OK) {
    std::free(copy);
    host->stats.decode_errors += 1;
    return;
  }

  host->stats.last_frame_seq = owned_view.frame_seq;
  host->stats.last_flags = owned_view.flags;
  host->stats.last_damage_count = owned_view.damage_count;
  host->stats.last_command_count = owned_view.command_count;
  host->stats.last_acquired_count = owned_view.scene_acquired_count;
  host->stats.last_retired_count = owned_view.scene_retired_count;

  double area = 0.0;
  for (int32_t i = 0; i < owned_view.damage_count; i++) {
    prism_rect_t r;
    if (prism_locus_damage_rect(&owned_view, i, &r) == PRISM_OK) {
      area += r.width * r.height;
    }
  }
  host->stats.last_damage_area = area;

  /* Dynamically snapshot acquired & retired IDs without fixed 64 cap (N-03). */
  int32_t acq_n = owned_view.scene_acquired_count;
  if (acq_n > 0 && win_ensure_i32_cap(&host->last_acq_ids, &host->last_acq_cap, acq_n)) {
    host->last_acq_count = acq_n;
    for (int32_t i = 0; i < acq_n; i++) {
      host->last_acq_ids[i] = prism_frame_commit_acquired_id(&owned_view, i);
    }
  } else {
    host->last_acq_count = 0;
  }

  int32_t ret_n = owned_view.scene_retired_count;
  if (ret_n > 0 && win_ensure_i32_cap(&host->last_ret_ids, &host->last_ret_cap, ret_n)) {
    host->last_ret_count = ret_n;
    for (int32_t i = 0; i < ret_n; i++) {
      host->last_ret_ids[i] = prism_frame_commit_retired_id(&owned_view, i);
    }
  } else {
    host->last_ret_count = 0;
  }

  /* Stage candidate in four-party pool (increments candidate_held; does NOT alter scene_held). */
  int32_t stage_rc = prism_text_pool_stage_candidate(
      &host->text_pool, &owned_view, &host->staged_commit);
  if (stage_rc != PRISM_OK) {
    (void)prism_text_pool_cancel_candidate(&host->text_pool, &host->staged_commit);
    std::free(copy);
    host->stats.raster_errors += 1;
    return;
  }

  int32_t drawn_n = static_cast<int32_t>(host->staged_commit.drawn_count);
  if (drawn_n > 0 && win_ensure_i32_cap(&host->last_drawn_ids, &host->last_drawn_cap, drawn_n)) {
    host->last_drawn_count = drawn_n;
    for (int32_t i = 0; i < drawn_n; i++) {
      host->last_drawn_ids[i] = host->staged_commit.drawn_ids[i];
    }
  } else {
    host->last_drawn_count = 0;
  }

  host->staged_commit_bytes = copy;
  host->staged_commit_len = static_cast<size_t>(commit_len);
  host->has_staged_commit = 1;
}

static int32_t push_gpu_flight_ticket(
    prism_windows_host_t *host,
    const prism_gpu_flight_ticket_t *ticket) {
  if (ticket->drawn_count == 0) {
    std::free(ticket->drawn_ids);
    return PRISM_OK;
  }
  if (host->gpu_flight_count == host->gpu_flight_cap) {
    size_t next_cap = (host->gpu_flight_cap == 0) ? 4 : (host->gpu_flight_cap * 2);
    prism_gpu_flight_ticket_t *next = static_cast<prism_gpu_flight_ticket_t *>(
        std::malloc(next_cap * sizeof(prism_gpu_flight_ticket_t)));
    if (next == nullptr) {
      return PRISM_ERR_OUT_OF_MEMORY;
    }
    if (host->gpu_flight_count > 0 && host->gpu_flights != nullptr) {
      std::memcpy(
          next,
          host->gpu_flights,
          host->gpu_flight_count * sizeof(prism_gpu_flight_ticket_t));
    }
    std::free(host->gpu_flights);
    host->gpu_flights = next;
    host->gpu_flight_cap = next_cap;
  }
  host->gpu_flights[host->gpu_flight_count++] = *ticket;
  return PRISM_OK;
}

static int32_t apply_teardown_staged(prism_windows_host_t *host) {
  if (host == nullptr || !host->has_staged_commit) {
    return PRISM_OK;
  }
  int32_t rc = prism_text_pool_commit_candidate_sync(
      &host->text_pool, &host->staged_commit, nullptr, nullptr, nullptr);
  host->has_staged_commit = 0;
  win_clear_staged_buffer(host);
  return rc;
}

static int32_t win_window_request_set_window_appearance(
    void *user_data,
    uint64_t window_handle,
    int32_t appearance_tag) {
  prism_windows_host_t *host = static_cast<prism_windows_host_t *>(user_data);
  if (host == nullptr) {
    return PRISM_ERR_INVALID_ARG;
  }
  if (host->window_handle != PRISM_INVALID_WINDOW_HANDLE &&
      window_handle != host->window_handle) {
    host->stats.wrong_handle_callbacks += 1;
    return PRISM_ERR_STALE_WINDOW;
  }
  if (host->session_closed || host->session_destroyed) {
    return PRISM_ERR_STALE_WINDOW;
  }
  if (appearance_tag != PRISM_WINDOW_APPEARANCE_SYSTEM &&
      appearance_tag != PRISM_WINDOW_APPEARANCE_LIGHT &&
      appearance_tag != PRISM_WINDOW_APPEARANCE_DARK) {
    return PRISM_ERR_INVALID_ARG;
  }
  host->pending_appearance = static_cast<prism_windows_appearance_t>(appearance_tag);
  host->has_pending_appearance = 1;
  host->stats.lifecycle_appearance_requests += 1;
  return PRISM_OK;
}

static int32_t win_window_request_open_window_with_token(
    void *user_data,
    uint64_t window_handle,
    int32_t app_kind,
    double width,
    double height,
    const uint16_t *title_utf16,
    int32_t title_utf16_len,
    uint32_t flags,
    uint64_t spawn_token) {
  (void)title_utf16;
  (void)title_utf16_len;
  prism_windows_host_t *host = static_cast<prism_windows_host_t *>(user_data);
  if (host == nullptr) {
    return PRISM_ERR_INVALID_ARG;
  }
  if (host->window_handle != PRISM_INVALID_WINDOW_HANDLE &&
      window_handle != host->window_handle) {
    host->stats.wrong_handle_callbacks += 1;
    return PRISM_ERR_STALE_WINDOW;
  }
  if (host->session_closed || host->session_destroyed) {
    return PRISM_ERR_STALE_WINDOW;
  }
  prism_win_deferred_lifecycle_item item;
  std::memset(&item, 0, sizeof(item));
  item.kind = kPrismWinDeferredOpenWindow;
  item.app_kind = app_kind;
  item.width = width;
  item.height = height;
  item.flags = flags;
  item.spawn_token = spawn_token;
  int32_t rc = win_enqueue_deferred_lifecycle(host, &item);
  if (rc == PRISM_OK) {
    host->stats.lifecycle_open_window_requests += 1;
  }
  return rc;
}

static int32_t win_window_request_open_window(
    void *user_data,
    uint64_t window_handle,
    int32_t app_kind,
    double width,
    double height,
    const uint16_t *title_utf16,
    int32_t title_utf16_len,
    uint32_t flags) {
  return win_window_request_open_window_with_token(
      user_data, window_handle, app_kind, width, height, title_utf16, title_utf16_len, flags, 0ULL);
}

static int32_t win_window_request_raise_window(
    void *user_data,
    uint64_t window_handle,
    uint64_t target_window_handle) {
  prism_windows_host_t *host = static_cast<prism_windows_host_t *>(user_data);
  if (host == nullptr) {
    return PRISM_ERR_INVALID_ARG;
  }
  if (host->window_handle != PRISM_INVALID_WINDOW_HANDLE &&
      window_handle != host->window_handle) {
    host->stats.wrong_handle_callbacks += 1;
    return PRISM_ERR_STALE_WINDOW;
  }
  if (host->session_closed || host->session_destroyed) {
    return PRISM_ERR_STALE_WINDOW;
  }
  if (!prism_window_handle_is_valid(target_window_handle)) {
    return PRISM_ERR_INVALID_ARG;
  }
  prism_win_deferred_lifecycle_item item;
  std::memset(&item, 0, sizeof(item));
  item.kind = kPrismWinDeferredRaiseWindow;
  item.target_window_handle = target_window_handle;
  int32_t rc = win_enqueue_deferred_lifecycle(host, &item);
  if (rc == PRISM_OK) {
    host->stats.lifecycle_raise_window_requests += 1;
  }
  return rc;
}

static int32_t win_window_request_focus_native_slot(
    void *user_data,
    uint64_t window_handle,
    int32_t slot_id) {
  prism_windows_host_t *host = static_cast<prism_windows_host_t *>(user_data);
  if (host == nullptr) {
    return PRISM_ERR_INVALID_ARG;
  }
  if (host->window_handle != PRISM_INVALID_WINDOW_HANDLE &&
      window_handle != host->window_handle) {
    host->stats.wrong_handle_callbacks += 1;
    return PRISM_ERR_STALE_WINDOW;
  }
  if (host->session_closed || host->session_destroyed) {
    return PRISM_ERR_STALE_WINDOW;
  }
  if (slot_id < 1) {
    return PRISM_ERR_INVALID_ARG;
  }
  prism_win_deferred_lifecycle_item item;
  std::memset(&item, 0, sizeof(item));
  item.kind = kPrismWinDeferredFocusNativeSlot;
  item.slot_id = slot_id;
  int32_t rc = win_enqueue_deferred_lifecycle(host, &item);
  if (rc == PRISM_OK) {
    host->stats.lifecycle_focus_native_slot_requests += 1;
  }
  return rc;
}

static int32_t win_window_request_set_window_title(
    void *user_data,
    uint64_t window_handle,
    const uint16_t *title_utf16,
    int32_t title_utf16_len) {
  prism_windows_host_t *host = static_cast<prism_windows_host_t *>(user_data);
  if (host == nullptr) {
    return PRISM_ERR_INVALID_ARG;
  }
  if (host->window_handle != PRISM_INVALID_WINDOW_HANDLE &&
      window_handle != host->window_handle) {
    host->stats.wrong_handle_callbacks += 1;
    return PRISM_ERR_STALE_WINDOW;
  }
  if (host->session_closed || host->session_destroyed) {
    return PRISM_ERR_STALE_WINDOW;
  }
  if (title_utf16_len < 0 || (title_utf16_len > 0 && title_utf16 == nullptr)) {
    return PRISM_ERR_INVALID_ARG;
  }
  size_t u16_count = static_cast<size_t>(title_utf16_len);
  wchar_t *wide = static_cast<wchar_t *>(
      std::malloc((u16_count + 1U) * sizeof(wchar_t)));
  if (wide == nullptr) {
    return PRISM_ERR_OUT_OF_MEMORY;
  }
  for (size_t i = 0; i < u16_count; i++) {
    wide[i] = static_cast<wchar_t>(title_utf16[i]);
  }
  wide[u16_count] = L'\0';
  prism_win_deferred_lifecycle_item item;
  std::memset(&item, 0, sizeof(item));
  item.kind = kPrismWinDeferredSetWindowTitle;
  item.title_wide = wide;
  int32_t rc = win_enqueue_deferred_lifecycle(host, &item);
  if (rc != PRISM_OK) {
    std::free(wide);
    return rc;
  }
  host->stats.lifecycle_set_title_requests += 1;
  return PRISM_OK;
}

static int32_t win_window_request_close_window(
    void *user_data,
    uint64_t window_handle,
    int32_t force) {
  prism_windows_host_t *host = static_cast<prism_windows_host_t *>(user_data);
  if (host == nullptr) {
    return PRISM_ERR_INVALID_ARG;
  }
  if (host->window_handle != PRISM_INVALID_WINDOW_HANDLE &&
      window_handle != host->window_handle) {
    host->stats.wrong_handle_callbacks += 1;
    return PRISM_ERR_STALE_WINDOW;
  }
  if (host->session_closed || host->session_destroyed) {
    return PRISM_ERR_STALE_WINDOW;
  }
  prism_win_deferred_lifecycle_item item;
  std::memset(&item, 0, sizeof(item));
  item.kind = kPrismWinDeferredCloseWindow;
  item.force_close = (force != 0) ? 1 : 0;
  int32_t rc = win_enqueue_deferred_lifecycle(host, &item);
  if (rc == PRISM_OK) {
    host->stats.lifecycle_close_window_requests += 1;
  }
  return rc;
}

static void win_sync_post_dispatch_state(
    prism_windows_host_t *host,
    int32_t is_direct_ime_event) {
  if (host == nullptr || host->session_closed || host->session_destroyed ||
      host->window_handle == PRISM_INVALID_WINDOW_HANDLE) {
    return;
  }
  prism_interaction_state_t ist;
  std::memset(&ist, 0, sizeof(ist));
  if (prism_bridge_window_query_interaction_state(host->window_handle, &ist) != PRISM_OK) {
    return;
  }
  win_apply_focused_editor_state(host, &ist, is_direct_ime_event);
  win_sync_caret_blink_timer(host);
  win_sync_ime_context(host);
  host->stats.has_pointer_capture = ist.has_pointer_capture;
  host->stats.captured_pointer_id = ist.captured_pointer_id;

  /* Synchronize OS pointer capture strictly OUTSIDE in_host_callback to prevent reentrancy (D-03). */
  if (host->hwnd != nullptr && !host->in_capture_changed) {
    if (ist.has_pointer_capture != 0 && !host->os_capture_active) {
      (void)SetCapture(host->hwnd);
      host->os_capture_active = 1;
      host->stats.set_capture_calls += 1;
    } else if (ist.has_pointer_capture == 0 && host->os_capture_active) {
      host->in_programmatic_release_capture = 1;
      if (GetCapture() == host->hwnd) {
        (void)ReleaseCapture();
      }
      host->os_capture_active = 0;
      host->in_programmatic_release_capture = 0;
      host->stats.release_capture_calls += 1;
    }
  }

  /* Keep IMM32 candidate window synced to physical-DPI coordinates on scroll, reorder & DPI switch. */
  if (host->has_focused_editor && (host->ime_composing || ist.has_marked_text)) {
    win_update_ime_candidate_window_with_state(host, &ist);
  }
  win_refresh_active_timers(host);
  win_drain_pending_lifecycle(host);
}

static int32_t win_handle_live_size_or_scale_change(
    prism_windows_host_t *host,
    double new_w,
    double new_h,
    double new_scale) {
  if (host == nullptr || host->session_closed || host->session_destroyed ||
      host->window_handle == PRISM_INVALID_WINDOW_HANDLE) {
    return PRISM_ERR_STALE_WINDOW;
  }
  if (new_w <= 0.0 || new_h <= 0.0 || new_scale <= 0.0 ||
      !std::isfinite(new_w) || !std::isfinite(new_h) || !std::isfinite(new_scale)) {
    return PRISM_ERR_INVALID_ARG;
  }
  if (std::fabs(new_w - host->logical_width) <= 1e-6 &&
      std::fabs(new_h - host->logical_height) <= 1e-6 &&
      std::fabs(new_scale - host->scale_factor) <= 1e-6) {
    return PRISM_OK;
  }

  host->in_programmatic_resize = 1;
  host->needs_frame = 0;
  win_sync_vsync_timer(host);
  int32_t brc = allocate_backing_surface(host, new_w, new_h, new_scale);
  if (brc != PRISM_OK) {
    host->in_programmatic_resize = 0;
    return brc;
  }

  (void)win_sync_clock_now(host);
  prism_host_event_t ev = prism_event_resize(new_w, new_h, new_scale);
  int32_t rc = prism_bridge_window_dispatch_event(host->window_handle, &ev);
  if (rc == PRISM_OK && !host->defer_frame_commit) {
    rc = prism_windows_host_commit_pending_frame(host);
  }
  host->in_programmatic_resize = 0;
  if (rc == PRISM_OK) {
    host->stats.live_resize_sync_frames += 1;
    win_sync_post_dispatch_state(host, 0);
    win_sync_vsync_timer(host);
    prism_windows_a11y_flush_notifications(host->a11y);
    prism_windows_menu_flush(host->menu);
  }
  return rc;
}

/* ---- Public C API ---- */

prism_windows_host_config_t prism_windows_host_default_config(int32_t app_kind) {
  prism_windows_host_config_t cfg;
  std::memset(&cfg, 0, sizeof(cfg));
  cfg.app_kind = app_kind;
  cfg.use_utf16_probe = 0;
  cfg.use_platform_probe = 0;
  cfg.use_image_probe = 0;
  cfg.use_clock_probe = 0;
  cfg.logical_width = 400.0;
  cfg.logical_height = 300.0;
  cfg.scale_factor = 1.0;
  cfg.requested_backend = PRISM_WINDOWS_BACKEND_AUTO;
  cfg.bg_r = 255;
  cfg.bg_g = 255;
  cfg.bg_b = 255;
  cfg.bg_a = 255;
  cfg.window_mode = PRISM_WINDOWS_WINDOW_MODE_HEADLESS;
  cfg.appearance = PRISM_WINDOWS_APPEARANCE_SYSTEM;
  cfg.vsync_coalescing = 0;
  cfg.title_utf8 = nullptr;
  cfg.min_logical_width = 1.0;
  cfg.min_logical_height = 1.0;
  cfg.max_logical_width = 16384.0;
  cfg.max_logical_height = 16384.0;
  cfg.caret_blink_interval_ms = 0;
  return cfg;
}

prism_windows_host_config_t prism_windows_host_onscreen_config(int32_t app_kind) {
  prism_windows_host_config_t cfg = prism_windows_host_default_config(app_kind);
  cfg.logical_width = 1024.0;
  cfg.logical_height = 680.0;
  cfg.scale_factor = 0.0; /* Auto-detect native monitor DPI in Onscreen mode (D-02) */
  cfg.window_mode = PRISM_WINDOWS_WINDOW_MODE_ONSCREEN;
  cfg.appearance = PRISM_WINDOWS_APPEARANCE_SYSTEM;
  cfg.vsync_coalescing = 1;
  cfg.title_utf8 = "Prism";
  cfg.min_logical_width = 320.0;
  cfg.min_logical_height = 240.0;
  cfg.max_logical_width = 16384.0;
  cfg.max_logical_height = 16384.0;
  cfg.caret_blink_interval_ms = 530;
  return cfg;
}

void prism_windows_host_apply_initial_window_config(
    prism_windows_host_config_t *cfg,
    const prism_initial_window_config_t *init_cfg) {
  if (cfg == nullptr || init_cfg == nullptr || init_cfg->has_config == 0) {
    return;
  }
  if (std::isfinite(init_cfg->width) && init_cfg->width >= 64.0 && init_cfg->width <= 16384.0) {
    cfg->logical_width = init_cfg->width;
  }
  if (std::isfinite(init_cfg->height) && init_cfg->height >= 64.0 && init_cfg->height <= 16384.0) {
    cfg->logical_height = init_cfg->height;
  }
  if (std::isfinite(init_cfg->min_width) && init_cfg->min_width > 0.0 &&
      init_cfg->min_width <= 16384.0) {
    cfg->min_logical_width = init_cfg->min_width;
  }
  if (std::isfinite(init_cfg->min_height) && init_cfg->min_height > 0.0 &&
      init_cfg->min_height <= 16384.0) {
    cfg->min_logical_height = init_cfg->min_height;
  }
  if (std::isfinite(init_cfg->max_width) && init_cfg->max_width > 0.0 &&
      init_cfg->max_width <= 16384.0) {
    cfg->max_logical_width = init_cfg->max_width;
  }
  if (std::isfinite(init_cfg->max_height) && init_cfg->max_height > 0.0 &&
      init_cfg->max_height <= 16384.0) {
    cfg->max_logical_height = init_cfg->max_height;
  }
  if (init_cfg->appearance == PRISM_WINDOW_APPEARANCE_LIGHT) {
    cfg->appearance = PRISM_WINDOWS_APPEARANCE_LIGHT;
  } else if (init_cfg->appearance == PRISM_WINDOW_APPEARANCE_DARK) {
    cfg->appearance = PRISM_WINDOWS_APPEARANCE_DARK;
  } else if (init_cfg->appearance == PRISM_WINDOW_APPEARANCE_SYSTEM) {
    cfg->appearance = PRISM_WINDOWS_APPEARANCE_SYSTEM;
  }
  cfg->vsync_coalescing = (init_cfg->vsync_coalescing != 0) ? 1 : 0;
  if (init_cfg->caret_blink_ms >= 0 && init_cfg->caret_blink_ms <= 60000) {
    cfg->caret_blink_interval_ms = init_cfg->caret_blink_ms;
  }
  if (init_cfg->title_utf8_len > 0 && init_cfg->title_utf8[0] != '\0') {
    cfg->title_utf8 = init_cfg->title_utf8;
  }
}

int32_t prism_windows_host_set_clock_override_ms(
    prism_windows_host_t *host,
    int32_t enabled,
    int64_t now_ms) {
  if (host == nullptr) {
    return PRISM_ERR_INVALID_ARG;
  }
  if (enabled != 0 && now_ms < 0) {
    return PRISM_ERR_INVALID_ARG;
  }
  host->use_clock_override = (enabled != 0) ? 1 : 0;
  host->clock_override_ms = (enabled != 0) ? now_ms : 0;
  return PRISM_OK;
}

prism_windows_host_t *prism_windows_host_create(const prism_windows_host_config_t *config) {
  if (config == nullptr) {
    return nullptr;
  }
  ensure_per_monitor_dpi_awareness_v2();
  prism_bridge_runtime_init();

  prism_windows_host_t *host =
      static_cast<prism_windows_host_t *>(std::calloc(1, sizeof(prism_windows_host_t)));
  if (host == nullptr) {
    return nullptr;
  }
  host->window_handle = PRISM_INVALID_WINDOW_HANDLE;
  host->last_device_hr = S_OK;
  host->dxgi_needs_full_present = 1;
  host->stats.captured_pointer_id = -1;
  host->stats.dpi_awareness_v2_attempted = g_dpi_awareness_attempted;
  host->stats.dpi_awareness_v2_enabled = g_dpi_awareness_enabled;
  win_reset_default_imm_ops(host);

  HRESULT com_hr = CoInitializeEx(nullptr, COINIT_APARTMENTTHREADED);
  if (com_hr == S_OK || com_hr == S_FALSE) {
    host->com_initialized = 1;
  } else if (com_hr != RPC_E_CHANGED_MODE) {
    std::free(host);
    return nullptr;
  }

  host->bg_r = config->bg_r;
  host->bg_g = config->bg_g;
  host->bg_b = config->bg_b;
  host->bg_a = config->bg_a;
  host->requested_backend = config->requested_backend;
  host->window_mode = (config->window_mode == PRISM_WINDOWS_WINDOW_MODE_ONSCREEN)
                          ? PRISM_WINDOWS_WINDOW_MODE_ONSCREEN
                          : PRISM_WINDOWS_WINDOW_MODE_HEADLESS;
  host->appearance = (config->appearance == PRISM_WINDOWS_APPEARANCE_LIGHT ||
                      config->appearance == PRISM_WINDOWS_APPEARANCE_DARK)
                         ? config->appearance
                         : PRISM_WINDOWS_APPEARANCE_SYSTEM;
  host->vsync_coalescing = (config->vsync_coalescing != 0) ? 1 : 0;
  host->caret_blink_interval_ms =
      (config->caret_blink_interval_ms > 0) ? config->caret_blink_interval_ms : 0;
  host->caret_blink_timer_interval_ms = 0;
  host->window_has_focus = 1;
  win_reset_focused_editor_tracking(host);
  host->clock_base_ms = static_cast<uint64_t>(GetTickCount64());
  host->use_clock_override = 0;
  host->clock_override_ms = 0;
  host->last_synced_clock_ms = 0;
  host->has_active_timers = 0;
  host->suppress_next_altgr_char = 0;
  sanitize_win_constraints(
      config->min_logical_width,
      config->min_logical_height,
      config->max_logical_width,
      config->max_logical_height,
      &host->min_logical_width,
      &host->min_logical_height,
      &host->max_logical_width,
      &host->max_logical_height);
  host->stats.window_mode = host->window_mode;
  host->stats.active_appearance = host->appearance;
  host->stats.vsync_coalescing_enabled = host->vsync_coalescing;
  host->stats.caret_blink_interval_ms = host->caret_blink_interval_ms;

  if (prism_text_pool_init(
          &host->text_pool, 1, prism_windows_text_destroy_callback, &host->text_engine) != PRISM_OK) {
    prism_windows_host_destroy(host, nullptr, nullptr);
    return nullptr;
  }
  if (prism_image_pool_init(
          &host->image_pool, 1, win_image_native_destroy_callback, host) != PRISM_OK) {
    prism_windows_host_destroy(host, nullptr, nullptr);
    return nullptr;
  }
  host->image_pool_initialized = 1;
  host->image_device_generation = 1;
  if (prism_windows_text_engine_init(&host->text_engine, &host->text_pool) != PRISM_OK) {
    prism_windows_host_destroy(host, nullptr, nullptr);
    return nullptr;
  }
  if (init_graphics_device(host) != PRISM_OK) {
    prism_windows_host_destroy(host, nullptr, nullptr);
    return nullptr;
  }
  const bool auto_scale =
      std::isfinite(config->scale_factor) && config->scale_factor <= 0.0;
  double initial_scale = config->scale_factor;
  if (auto_scale) {
    UINT sys_dpi = GetDpiForSystem();
    initial_scale = (sys_dpi > 0U) ? (static_cast<double>(sys_dpi) / 96.0) : 1.0;
  }
  if (allocate_backing_surface(
          host, config->logical_width, config->logical_height, initial_scale) != PRISM_OK) {
    prism_windows_host_destroy(host, nullptr, nullptr);
    return nullptr;
  }

  host->hwnd = create_host_hwnd(host, host->phys_width, host->phys_height, config->title_utf8);
  if (host->hwnd == nullptr) {
    prism_windows_host_destroy(host, nullptr, nullptr);
    return nullptr;
  }
  if (auto_scale) {
    UINT win_dpi = GetDpiForWindow(host->hwnd);
    double resolved_scale =
        (win_dpi > 0U) ? (static_cast<double>(win_dpi) / 96.0) : initial_scale;
    if (std::isfinite(resolved_scale) && resolved_scale > 0.0 &&
        std::fabs(resolved_scale - host->scale_factor) > 1e-6) {
      if (allocate_backing_surface(
              host, config->logical_width, config->logical_height, resolved_scale) != PRISM_OK) {
        prism_windows_host_destroy(host, nullptr, nullptr);
        return nullptr;
      }
      DWORD style = static_cast<DWORD>(GetWindowLongPtrW(host->hwnd, GWL_STYLE));
      DWORD ex_style = static_cast<DWORD>(GetWindowLongPtrW(host->hwnd, GWL_EXSTYLE));
      BOOL has_menu = (GetMenu(host->hwnd) != nullptr) ? TRUE : FALSE;
      RECT adj = {0, 0, host->phys_width, host->phys_height};
      if (!AdjustWindowRectExForDpi(&adj, style, has_menu, ex_style, win_dpi)) {
        (void)AdjustWindowRectEx(&adj, style, has_menu, ex_style);
      }
      int win_w = static_cast<int>(adj.right - adj.left);
      int win_h = static_cast<int>(adj.bottom - adj.top);
      if (win_w < 1) win_w = 1;
      if (win_h < 1) win_h = 1;
      host->in_programmatic_resize = 1;
      (void)SetWindowPos(
          host->hwnd,
          nullptr,
          0,
          0,
          win_w,
          win_h,
          SWP_NOMOVE | SWP_NOZORDER | SWP_NOACTIVATE);
      host->in_programmatic_resize = 0;
    }
  }
  host->stats.hwnd_created = 1;
  host->stats.hwnd_is_visible = IsWindowVisible(host->hwnd) ? 1 : 0;
  host->window_has_focus = 1;
  host->stats.window_has_focus = 1;

  win_apply_appearance(host, host->appearance);
  if (host->window_mode == PRISM_WINDOWS_WINDOW_MODE_ONSCREEN) {
    win_create_dxgi_swapchain(host);
  }

  host->a11y = prism_windows_a11y_create(host);
  if (host->a11y == nullptr) {
    prism_windows_host_destroy(host, nullptr, nullptr);
    return nullptr;
  }

  host->menu = prism_windows_menu_create(host);
  if (host->menu == nullptr) {
    prism_windows_host_destroy(host, nullptr, nullptr);
    return nullptr;
  }

  host->dnd = prism_windows_dnd_create(host);
  if (host->dnd == nullptr) {
    prism_windows_host_destroy(host, nullptr, nullptr);
    return nullptr;
  }

  win_apply_cursor(host, PRISM_CURSOR_ARROW);
  host->stats.cursor_change_count = 0;

  /* Register per-window generational callbacks via shared multi-window router (D-04). */
  prism_window_callbacks_t cbs;
  std::memset(&cbs, 0, sizeof(cbs));
  cbs.user_data = host;
  cbs.measure_text = win_window_measure_text;
  cbs.release_layout_text = win_window_release_layout_text;
  cbs.on_frame_commit = win_window_on_frame_commit;

  uint64_t handle = PRISM_INVALID_WINDOW_HANDLE;
  int32_t create_rc;
  if (config->use_utf16_probe) {
    create_rc = prism_bridge_window_create_utf16_probe(
        config->logical_width, config->logical_height, host->scale_factor, &cbs, &handle);
  } else if (config->use_image_probe) {
    create_rc = prism_bridge_window_create_image_probe(
        config->logical_width, config->logical_height, host->scale_factor, &cbs, &handle);
  } else if (config->use_clock_probe) {
    create_rc = prism_bridge_window_create_clock_probe_with_platform(
        config->logical_width,
        config->logical_height,
        host->scale_factor,
        PRISM_PLATFORM_WINDOWS,
        &cbs,
        &handle);
  } else if (config->use_platform_probe) {
    create_rc = prism_bridge_window_create_platform_probe_with_platform(
        config->logical_width,
        config->logical_height,
        host->scale_factor,
        PRISM_PLATFORM_WINDOWS,
        &cbs,
        &handle);
  } else if (config->app_kind == PRISM_APP_KIND_CUSTOM) {
    create_rc = prism_bridge_window_create_app_with_token(
        config->logical_width,
        config->logical_height,
        host->scale_factor,
        PRISM_PLATFORM_WINDOWS,
        config->spawn_token,
        &cbs,
        &handle);
  } else {
    create_rc = prism_bridge_window_create_with_token(
        config->app_kind,
        config->logical_width,
        config->logical_height,
        host->scale_factor,
        PRISM_PLATFORM_WINDOWS,
        config->spawn_token,
        &cbs,
        &handle);
  }
  if (create_rc != PRISM_OK || handle == PRISM_INVALID_WINDOW_HANDLE) {
    host->session_destroyed = 1;
    prism_windows_host_destroy(host, nullptr, nullptr);
    return nullptr;
  }
  host->window_handle = handle;

  prism_window_interaction_callbacks_t icbs;
  std::memset(&icbs, 0, sizeof(icbs));
  icbs.user_data = host;
  icbs.caret_rect = win_window_caret_rect;
  icbs.selection_rects = win_window_selection_rects;
  icbs.hit_test_point = win_window_hit_test_point;
  icbs.clipboard_write_utf16 = win_window_clipboard_write_utf16;
  icbs.clipboard_read_utf16 = win_window_clipboard_read_utf16;
  if (prism_bridge_window_set_interaction_callbacks(handle, &icbs) != PRISM_OK ||
      prism_bridge_window_set_platform(handle, PRISM_PLATFORM_WINDOWS) != PRISM_OK) {
    prism_windows_host_destroy(host, nullptr, nullptr);
    return nullptr;
  }

  prism_window_a11y_callbacks_t acbs;
  std::memset(&acbs, 0, sizeof(acbs));
  acbs.user_data = host;
  acbs.on_a11y_update = win_window_on_a11y_update;
  if (prism_bridge_window_set_a11y_callbacks(handle, &acbs) != PRISM_OK) {
    prism_windows_host_destroy(host, nullptr, nullptr);
    return nullptr;
  }

  prism_window_shell_callbacks_t scbs;
  std::memset(&scbs, 0, sizeof(scbs));
  scbs.user_data = host;
  scbs.on_menu_update = win_window_on_menu_update;
  if (prism_bridge_window_set_shell_callbacks(handle, &scbs) != PRISM_OK) {
    prism_windows_host_destroy(host, nullptr, nullptr);
    return nullptr;
  }

  prism_window_image_callbacks_t imgcbs;
  std::memset(&imgcbs, 0, sizeof(imgcbs));
  imgcbs.user_data = host;
  imgcbs.on_image_update = win_window_on_image_update;
  if (prism_bridge_window_set_image_callbacks(handle, &imgcbs) != PRISM_OK) {
    prism_windows_host_destroy(host, nullptr, nullptr);
    return nullptr;
  }

  prism_window_lifecycle_callbacks_t lcbs;
  std::memset(&lcbs, 0, sizeof(lcbs));
  lcbs.user_data = host;
  lcbs.request_open_window = win_window_request_open_window;
  lcbs.request_set_window_title = win_window_request_set_window_title;
  lcbs.request_close_window = win_window_request_close_window;
  lcbs.request_set_window_appearance = win_window_request_set_window_appearance;
  lcbs.request_open_window_with_token = win_window_request_open_window_with_token;
  lcbs.request_raise_window = win_window_request_raise_window;
  lcbs.request_focus_native_slot = win_window_request_focus_native_slot;
  if (prism_bridge_window_set_lifecycle_callbacks(handle, &lcbs) != PRISM_OK) {
    prism_windows_host_destroy(host, nullptr, nullptr);
    return nullptr;
  }

  win_register_live_host(host);
  win_sync_focused_editor_and_blink(host);
  win_refresh_active_timers(host);
  win_sync_system_appearance(host);
  return host;
}

uint64_t prism_windows_host_get_window_handle(const prism_windows_host_t *host) {
  return (host != nullptr) ? host->window_handle : PRISM_INVALID_WINDOW_HANDLE;
}

double prism_windows_host_get_scale_factor(const prism_windows_host_t *host) {
  return (host != nullptr) ? host->scale_factor : 0.0;
}

void prism_windows_host_set_defer_commit(prism_windows_host_t *host, int32_t defer) {
  if (host != nullptr) {
    host->defer_frame_commit = (defer != 0) ? 1 : 0;
  }
}

void prism_windows_host_set_async_gpu_flight(prism_windows_host_t *host, int32_t enabled) {
  if (host != nullptr) {
    host->async_gpu_flight_mode = (enabled != 0) ? 1 : 0;
  }
}

int32_t prism_windows_host_commit_pending_frame(prism_windows_host_t *host) {
  if (host == nullptr || host->window_handle == PRISM_INVALID_WINDOW_HANDLE) {
    return PRISM_ERR_INVALID_ARG;
  }
  if (!host->has_staged_commit || host->staged_commit_bytes == nullptr) {
    return PRISM_ERR_NO_PENDING_COMMIT;
  }

  prism_frame_commit_view_t view;
  int32_t err_off = 0;
  int32_t dec_rc = prism_decode_frame_commit(
      host->staged_commit_bytes, host->staged_commit_len, &view, &err_off);
  int32_t frame_seq = host->staged_commit.frame_seq;
  if (dec_rc != PRISM_OK) {
    host->stats.decode_errors += 1;
    (void)prism_text_pool_cancel_candidate(&host->text_pool, &host->staged_commit);
    host->has_staged_commit = 0;
    win_clear_staged_buffer(host);
    (void)prism_bridge_window_reject_frame(host->window_handle, frame_seq);
    host->stats.rejected_frames += 1;
    return dec_rc;
  }

  prism_gpu_flight_ticket_t ticket;
  std::memset(&ticket, 0, sizeof(ticket));
  prism_gpu_flight_ticket_t *ticket_ptr = host->async_gpu_flight_mode ? &ticket : nullptr;

  int32_t commit_rc = prism_text_pool_commit_candidate_async(
      &host->text_pool,
      &host->staged_commit,
      &view,
      win_pool_rasterize_adapter,
      host,
      ticket_ptr);
  host->has_staged_commit = 0;
  win_clear_staged_buffer(host);

  if (commit_rc != PRISM_OK) {
    if (commit_rc == PRISM_ERR_WINDOWS_DEVICE_LOST) {
      host->stats.device_loss_rejects += 1;
    } else {
      host->stats.raster_errors += 1;
    }
    /* Rollback already preserved scene_held; explicitly reject frame so MoonBit keeps baseline. */
    (void)prism_bridge_window_reject_frame(host->window_handle, frame_seq);
    host->stats.rejected_frames += 1;
    return commit_rc;
  }

  if (ticket_ptr != nullptr) {
    int32_t qrc = push_gpu_flight_ticket(host, &ticket);
    if (qrc != PRISM_OK) {
      (void)prism_text_pool_finish_gpu_flight(&host->text_pool, &ticket);
      return qrc;
    }
  }

  win_apply_cursor(host, view.cursor_kind);

  if (host->session_closed || host->session_destroyed) {
    return PRISM_OK;
  }
  return prism_bridge_window_ack_frame(host->window_handle, frame_seq);
}

int32_t prism_windows_host_reject_pending_frame(prism_windows_host_t *host) {
  if (host == nullptr || host->window_handle == PRISM_INVALID_WINDOW_HANDLE) {
    return PRISM_ERR_INVALID_ARG;
  }
  if (!host->has_staged_commit) {
    return PRISM_ERR_NO_PENDING_COMMIT;
  }
  int32_t frame_seq = host->staged_commit.frame_seq;
  int32_t cancel_rc = prism_text_pool_cancel_candidate(&host->text_pool, &host->staged_commit);
  host->has_staged_commit = 0;
  win_clear_staged_buffer(host);
  int32_t rej_rc = prism_bridge_window_reject_frame(host->window_handle, frame_seq);
  if (rej_rc == PRISM_OK) {
    host->stats.rejected_frames += 1;
  }
  return (rej_rc != PRISM_OK) ? rej_rc : cancel_rc;
}

int32_t prism_windows_host_finish_gpu_flights(prism_windows_host_t *host) {
  if (host == nullptr) {
    return PRISM_ERR_INVALID_ARG;
  }
  int32_t first_err = PRISM_OK;
  for (size_t i = 0; i < host->gpu_flight_count; i++) {
    int32_t rc = prism_text_pool_finish_gpu_flight(&host->text_pool, &host->gpu_flights[i]);
    if (rc != PRISM_OK && first_err == PRISM_OK) {
      first_err = rc;
    }
  }
  host->gpu_flight_count = 0;
  return first_err;
}

int32_t prism_windows_host_inject_device_removed(prism_windows_host_t *host) {
  if (host == nullptr) {
    return PRISM_ERR_INVALID_ARG;
  }
  teardown_graphics_device_and_backing(host);
  host->last_device_hr = DXGI_ERROR_DEVICE_REMOVED;
  host->stats.device_loss_count += 1;
  return PRISM_OK;
}

int32_t prism_windows_host_recover_device(prism_windows_host_t *host) {
  if (host == nullptr || host->window_handle == PRISM_INVALID_WINDOW_HANDLE) {
    return PRISM_ERR_INVALID_ARG;
  }
  /* Cancel any lingering unconfirmed staged commit on host side before recovery. */
  if (host->has_staged_commit) {
    (void)prism_text_pool_cancel_candidate(&host->text_pool, &host->staged_commit);
    host->has_staged_commit = 0;
    win_clear_staged_buffer(host);
  }
  if (host->fail_device_recovery_for_test) {
    return PRISM_ERR_WINDOWS_DEVICE_LOST;
  }

  int32_t sl_rc = prism_bridge_window_surface_lost(host->window_handle);
  if (sl_rc != PRISM_OK) {
    return sl_rc;
  }

  teardown_graphics_device_and_backing(host);
  int32_t dev_rc = init_graphics_device(host);
  if (dev_rc != PRISM_OK) {
    return dev_rc;
  }
  int32_t alloc_rc = allocate_backing_surface(
      host, host->logical_width, host->logical_height, host->scale_factor);
  if (alloc_rc != PRISM_OK) {
    return alloc_rc;
  }
  if (host->window_mode == PRISM_WINDOWS_WINDOW_MODE_ONSCREEN && host->hwnd != nullptr) {
    win_create_dxgi_swapchain(host);
  }

  int32_t render_rc = prism_bridge_window_render_frame(host->window_handle);
  if (render_rc != PRISM_OK) {
    return render_rc;
  }

  int32_t commit_rc = prism_windows_host_commit_pending_frame(host);
  if (commit_rc != PRISM_OK) {
    return commit_rc;
  }

  host->consecutive_device_recovery_failures = 0;
  host->stats.device_recovery_halted = 0;
  host->stats.last_device_recovery_error = PRISM_OK;
  host->needs_frame = 0;
  host->stats.device_recovery_count += 1;
  win_sync_post_dispatch_state(host, 0);
  win_sync_vsync_timer(host);
  prism_windows_a11y_flush_notifications(host->a11y);
  prism_windows_menu_flush(host->menu);
  return PRISM_OK;
}

int32_t prism_windows_host_set_fail_device_recovery_for_test(
    prism_windows_host_t *host,
    int32_t fail_enabled) {
  if (host == nullptr) {
    return PRISM_ERR_INVALID_ARG;
  }
  host->fail_device_recovery_for_test = (fail_enabled != 0) ? 1 : 0;
  return PRISM_OK;
}

int32_t prism_windows_host_begin_live_resize(prism_windows_host_t *host) {
  if (host == nullptr || host->hwnd == nullptr) {
    return PRISM_ERR_INVALID_ARG;
  }
  (void)SendMessageW(host->hwnd, WM_ENTERSIZEMOVE, 0, 0);
  return PRISM_OK;
}

int32_t prism_windows_host_live_resize_to(
    prism_windows_host_t *host,
    double logical_width,
    double logical_height) {
  if (host == nullptr || host->hwnd == nullptr) {
    return PRISM_ERR_INVALID_ARG;
  }
  if (logical_width <= 0.0 || logical_height <= 0.0 ||
      !std::isfinite(logical_width) || !std::isfinite(logical_height)) {
    return PRISM_ERR_INVALID_ARG;
  }
  double scale = (host->scale_factor > 0.0) ? host->scale_factor : 1.0;
  int target_pw = static_cast<int>(std::ceil(logical_width * scale));
  int target_ph = static_cast<int>(std::ceil(logical_height * scale));
  if (target_pw < 1) target_pw = 1;
  if (target_ph < 1) target_ph = 1;

  int nc_w = 0;
  int nc_h = 0;
  get_hwnd_nonclient_delta(host->hwnd, &nc_w, &nc_h);
  RECT cur_win = {};
  (void)GetWindowRect(host->hwnd, &cur_win);
  RECT proposed;
  proposed.left = cur_win.left;
  proposed.top = cur_win.top;
  proposed.right = proposed.left + target_pw + nc_w;
  proposed.bottom = proposed.top + target_ph + nc_h;

  host->last_win32_event_rc = PRISM_OK;
  (void)SendMessageW(
      host->hwnd,
      WM_SIZING,
      WMSZ_BOTTOMRIGHT,
      reinterpret_cast<LPARAM>(&proposed));

  /* Intentionally NOT setting in_programmatic_resize so SetWindowPos synchronously runs WM_SIZE. */
  (void)SetWindowPos(
      host->hwnd,
      nullptr,
      0,
      0,
      static_cast<int>(proposed.right - proposed.left),
      static_cast<int>(proposed.bottom - proposed.top),
      SWP_NOMOVE | SWP_NOZORDER | SWP_NOACTIVATE);
  return host->last_win32_event_rc;
}

int32_t prism_windows_host_end_live_resize(prism_windows_host_t *host) {
  if (host == nullptr || host->hwnd == nullptr) {
    return PRISM_ERR_INVALID_ARG;
  }
  (void)SendMessageW(host->hwnd, WM_EXITSIZEMOVE, 0, 0);
  return PRISM_OK;
}

int32_t prism_windows_host_trigger_dpi_changed(
    prism_windows_host_t *host,
    double new_scale_factor) {
  if (host == nullptr || host->hwnd == nullptr) {
    return PRISM_ERR_INVALID_ARG;
  }
  if (new_scale_factor <= 0.0 || !std::isfinite(new_scale_factor)) {
    return PRISM_ERR_INVALID_ARG;
  }
  UINT dpi = static_cast<UINT>(std::llround(new_scale_factor * 96.0));
  if (dpi == 0) {
    return PRISM_ERR_INVALID_VALUE;
  }
  double effective_scale = static_cast<double>(dpi) / 96.0;
  int target_pw = static_cast<int>(std::ceil(host->logical_width * effective_scale));
  int target_ph = static_cast<int>(std::ceil(host->logical_height * effective_scale));
  if (target_pw < 1) target_pw = 1;
  if (target_ph < 1) target_ph = 1;

  int nc_w = 0;
  int nc_h = 0;
  get_hwnd_nonclient_delta(host->hwnd, &nc_w, &nc_h);
  RECT cur_win = {};
  (void)GetWindowRect(host->hwnd, &cur_win);
  RECT suggested;
  suggested.left = cur_win.left;
  suggested.top = cur_win.top;
  suggested.right = suggested.left + target_pw + nc_w;
  suggested.bottom = suggested.top + target_ph + nc_h;

  host->last_win32_event_rc = PRISM_OK;
  (void)SendMessageW(
      host->hwnd,
      WM_DPICHANGED,
      MAKEWPARAM(dpi, dpi),
      reinterpret_cast<LPARAM>(&suggested));
  return host->last_win32_event_rc;
}

int32_t prism_windows_host_render_frame(prism_windows_host_t *host) {
  if (host == nullptr || host->window_handle == PRISM_INVALID_WINDOW_HANDLE) {
    return PRISM_ERR_INVALID_ARG;
  }
  host->needs_frame = 0;
  int32_t rc = prism_bridge_window_render_frame(host->window_handle);
  if (rc == PRISM_OK && !host->defer_frame_commit) {
    rc = prism_windows_host_commit_pending_frame(host);
  }
  if (rc == PRISM_OK) {
    /* REQ-04 & REQ-07: sync IME candidate window post-layout, focus/blink & idle VSync timer. */
    win_sync_post_dispatch_state(host, 0);
    win_sync_vsync_timer(host);
    prism_windows_a11y_flush_notifications(host->a11y);
    prism_windows_menu_flush(host->menu);
  }
  return rc;
}

int32_t prism_windows_host_dispatch_event(
    prism_windows_host_t *host,
    const prism_host_event_t *event) {
  if (host == nullptr || event == nullptr || host->window_handle == PRISM_INVALID_WINDOW_HANDLE) {
    return PRISM_ERR_INVALID_ARG;
  }
  if (event->tag == PRISM_EVENT_TAG_RESIZE && !host->session_closed && !host->session_destroyed) {
    if (event->f0 > 0.0 && event->f1 > 0.0 && event->f2 > 0.0 &&
        std::isfinite(event->f0) && std::isfinite(event->f1) && std::isfinite(event->f2)) {
      host->in_programmatic_resize = 1;
      int32_t brc = allocate_backing_surface(host, event->f0, event->f1, event->f2);
      if (brc != PRISM_OK) {
        host->in_programmatic_resize = 0;
        return brc;
      }
      if (host->hwnd != nullptr) {
        int nc_w = 0;
        int nc_h = 0;
        get_hwnd_nonclient_delta(host->hwnd, &nc_w, &nc_h);
        (void)SetWindowPos(
            host->hwnd,
            nullptr,
            0,
            0,
            host->phys_width + nc_w,
            host->phys_height + nc_h,
            SWP_NOMOVE | SWP_NOZORDER | SWP_NOACTIVATE);
      }
      host->in_programmatic_resize = 0;
    }
  } else if (event->tag == PRISM_EVENT_TAG_SURFACE_LOST &&
             !host->session_closed && !host->session_destroyed &&
             !host->device_valid) {
    teardown_graphics_device_and_backing(host);
    int32_t drc = init_graphics_device(host);
    if (drc != PRISM_OK) {
      return drc;
    }
    int32_t brc = allocate_backing_surface(
        host, host->logical_width, host->logical_height, host->scale_factor);
    if (brc != PRISM_OK) {
      return brc;
    }
    if (host->window_mode == PRISM_WINDOWS_WINDOW_MODE_ONSCREEN && host->hwnd != nullptr) {
      win_create_dxgi_swapchain(host);
    }
    host->stats.device_recovery_count += 1;
  }

  /* REQ-04 Rule 1: Sync monotonic clock BEFORE dispatching any non-close input event. */
  if (!host->session_closed && !host->session_destroyed &&
      event->tag != PRISM_EVENT_TAG_CLOSE) {
    (void)win_sync_clock_now(host);
  }

  int32_t rc = prism_bridge_window_dispatch_event(host->window_handle, event);
  if (rc == PRISM_OK && event->tag == PRISM_EVENT_TAG_CLOSE) {
    host->session_closed = 1;
    host->session_destroyed = 1;
    host->has_active_timers = 0;
    host->stats.has_active_timers = 0;
    host->suppress_next_altgr_char = 0;
    host->suppress_next_space_char = 0;
    win_kill_run_loop_timers(host, 1);
    prism_windows_a11y_teardown_tree(host->a11y);
    prism_windows_menu_teardown(host->menu);
    prism_windows_dnd_revoke(host->dnd);
    (void)apply_teardown_staged(host);
    if (prism_bridge_window_get_diagnostics(host->window_handle, &host->cached_final_diag) ==
        PRISM_OK) {
      host->has_cached_final_diag = 1;
    }
    return PRISM_OK;
  }
  if (rc == PRISM_OK && !host->defer_frame_commit) {
    rc = prism_windows_host_commit_pending_frame(host);
  }
  if (rc == PRISM_OK) {
    win_sync_post_dispatch_state(host, win_is_ime_event_tag(event->tag));
    win_sync_vsync_timer(host);
    prism_windows_a11y_flush_notifications(host->a11y);
    prism_windows_menu_flush(host->menu);
  }
  return rc;
}

int32_t prism_windows_host_dispatch_event_only(
    prism_windows_host_t *host,
    const prism_host_event_t *event) {
  if (host == nullptr || event == nullptr || host->window_handle == PRISM_INVALID_WINDOW_HANDLE) {
    return PRISM_ERR_INVALID_ARG;
  }
  if (event->tag == PRISM_EVENT_TAG_CLOSE) {
    return prism_windows_host_dispatch_event(host, event);
  }
  /* REQ-04 Rule 1: Sync monotonic clock BEFORE dispatching any coalesced input event. */
  if (!host->session_closed && !host->session_destroyed) {
    (void)win_sync_clock_now(host);
  }
  int32_t rc = prism_bridge_window_dispatch_event_only(host->window_handle, event);
  if (rc == PRISM_OK && !host->session_closed && !host->session_destroyed) {
    host->needs_frame = 1;
    host->stats.coalesced_input_events += 1;
    /* REQ-02 & REQ-07: keep SetCapture/ReleaseCapture, focus/blink & IMM32 synced on ALL coalesced inputs. */
    win_sync_post_dispatch_state(host, win_is_ime_event_tag(event->tag));
    win_sync_vsync_timer(host);
  }
  return rc;
}

static int32_t win_apply_window_title_wide(
    prism_windows_host_t *host,
    const wchar_t *title_w) {
  if (host == nullptr || title_w == nullptr || host->hwnd == nullptr) {
    return PRISM_ERR_INVALID_ARG;
  }
  return SetWindowTextW(host->hwnd, title_w) ? PRISM_OK : PRISM_ERR_NOT_AVAILABLE;
}

int32_t prism_windows_host_set_title(prism_windows_host_t *host, const char *title_utf8) {
  if (host == nullptr || title_utf8 == nullptr || host->hwnd == nullptr) {
    return PRISM_ERR_INVALID_ARG;
  }
  std::wstring title_w;
  if (!win_utf8_to_wide(title_utf8, &title_w)) {
    return PRISM_ERR_INVALID_ARG;
  }
  return win_apply_window_title_wide(host, title_w.c_str());
}

int32_t prism_windows_host_get_title(
    const prism_windows_host_t *host,
    char *out_utf8,
    size_t out_cap) {
  if (host == nullptr || host->hwnd == nullptr || out_utf8 == nullptr || out_cap == 0) {
    return PRISM_ERR_INVALID_ARG;
  }
  int wlen = GetWindowTextLengthW(host->hwnd);
  if (wlen <= 0) {
    out_utf8[0] = '\0';
    return PRISM_OK;
  }
  std::wstring wbuf(static_cast<size_t>(wlen) + 1U, L'\0');
  int copied = GetWindowTextW(host->hwnd, &wbuf[0], wlen + 1);
  if (copied < 0) {
    copied = 0;
  }
  std::string utf8;
  if (!win_wide_to_utf8(wbuf.data(), copied, &utf8)) {
    return PRISM_ERR_INVALID_VALUE;
  }
  if (utf8.size() + 1U > out_cap) {
    return PRISM_ERR_BUFFER_TOO_SMALL;
  }
  std::memcpy(out_utf8, utf8.c_str(), utf8.size() + 1U);
  return PRISM_OK;
}

int32_t prism_windows_host_set_size_constraints(
    prism_windows_host_t *host,
    double min_logical_width,
    double min_logical_height,
    double max_logical_width,
    double max_logical_height) {
  if (host == nullptr || host->hwnd == nullptr) {
    return PRISM_ERR_INVALID_ARG;
  }
  if (!std::isfinite(min_logical_width) || !std::isfinite(min_logical_height) ||
      !std::isfinite(max_logical_width) || !std::isfinite(max_logical_height) ||
      min_logical_width <= 0.0 || min_logical_height <= 0.0 ||
      max_logical_width <= 0.0 || max_logical_height <= 0.0) {
    return PRISM_ERR_INVALID_ARG;
  }
  sanitize_win_constraints(
      min_logical_width,
      min_logical_height,
      max_logical_width,
      max_logical_height,
      &host->min_logical_width,
      &host->min_logical_height,
      &host->max_logical_width,
      &host->max_logical_height);
  return PRISM_OK;
}

int32_t prism_windows_host_get_size_constraints(
    const prism_windows_host_t *host,
    double *out_min_w,
    double *out_min_h,
    double *out_max_w,
    double *out_max_h) {
  if (host == nullptr) {
    return PRISM_ERR_INVALID_ARG;
  }
  if (out_min_w != nullptr) *out_min_w = host->min_logical_width;
  if (out_min_h != nullptr) *out_min_h = host->min_logical_height;
  if (out_max_w != nullptr) *out_max_w = host->max_logical_width;
  if (out_max_h != nullptr) *out_max_h = host->max_logical_height;
  return PRISM_OK;
}

int32_t prism_windows_host_set_appearance(
    prism_windows_host_t *host,
    prism_windows_appearance_t appearance) {
  if (host == nullptr || host->hwnd == nullptr) {
    return PRISM_ERR_INVALID_ARG;
  }
  if (appearance != PRISM_WINDOWS_APPEARANCE_SYSTEM &&
      appearance != PRISM_WINDOWS_APPEARANCE_LIGHT &&
      appearance != PRISM_WINDOWS_APPEARANCE_DARK) {
    return PRISM_ERR_INVALID_ARG;
  }
  win_apply_appearance(host, appearance);
  if (appearance == PRISM_WINDOWS_APPEARANCE_SYSTEM) {
    win_sync_system_appearance(host);
  }
  return PRISM_OK;
}

int32_t prism_windows_host_set_system_dark_override_for_test(
    prism_windows_host_t *host,
    int32_t enabled,
    int32_t is_dark) {
  if (host == nullptr) {
    return PRISM_ERR_INVALID_ARG;
  }
  host->use_system_dark_override = (enabled != 0) ? 1 : 0;
  host->system_dark_override = (is_dark != 0) ? 1 : 0;
  return PRISM_OK;
}

int32_t prism_windows_host_send_win32_setting_change(
    prism_windows_host_t *host,
    const char *section_ascii) {
  if (host == nullptr || host->hwnd == nullptr) {
    return PRISM_ERR_INVALID_ARG;
  }
  if (section_ascii == nullptr) {
    (void)SendMessageW(host->hwnd, WM_SETTINGCHANGE, 0, 0);
    return PRISM_OK;
  }
  std::wstring section_w;
  if (!win_utf8_to_wide(section_ascii, &section_w)) {
    return PRISM_ERR_INVALID_ARG;
  }
  (void)SendMessageW(
      host->hwnd,
      WM_SETTINGCHANGE,
      0,
      reinterpret_cast<LPARAM>(section_w.c_str()));
  return PRISM_OK;
}

int32_t prism_windows_host_set_vsync_coalescing(
    prism_windows_host_t *host,
    int32_t enabled) {
  if (host == nullptr) {
    return PRISM_ERR_INVALID_ARG;
  }
  host->vsync_coalescing = (enabled != 0) ? 1 : 0;
  host->stats.vsync_coalescing_enabled = host->vsync_coalescing;
  return PRISM_OK;
}

int32_t prism_windows_host_set_caret_blink_interval_ms(
    prism_windows_host_t *host,
    int32_t interval_ms) {
  if (host == nullptr || interval_ms < 0) {
    return PRISM_ERR_INVALID_ARG;
  }
  host->caret_blink_interval_ms = interval_ms;
  win_sync_focused_editor_and_blink(host);
  return PRISM_OK;
}

int32_t prism_windows_host_tick_vsync(
    prism_windows_host_t *host,
    int32_t *out_rendered) {
  if (out_rendered != nullptr) {
    *out_rendered = 0;
  }
  if (host == nullptr || host->session_closed || host->session_destroyed ||
      host->window_handle == PRISM_INVALID_WINDOW_HANDLE) {
    return PRISM_ERR_INVALID_ARG;
  }
  host->stats.vsync_ticks_fired += 1;
  /* REQ-04 Rule 1: Advance monotonic clock first; skip render_frame_wire when unchanged & clean. */
  int32_t clk_rc = win_sync_clock_now(host);
  if (clk_rc < 0) {
    return clk_rc;
  }
  if (clk_rc == 1) {
    host->needs_frame = 1;
  }
  win_refresh_active_timers(host);
  if (!host->needs_frame) {
    win_sync_vsync_timer(host);
    host->stats.vsync_skipped_idle_ticks += 1;
    return PRISM_OK;
  }
  host->needs_frame = 0;
  int32_t rc = prism_windows_host_render_frame(host);
  if (rc == PRISM_OK) {
    host->stats.vsync_frames_rendered += 1;
    if (out_rendered != nullptr) {
      *out_rendered = 1;
    }
  }
  return rc;
}

int32_t prism_windows_host_request_close(prism_windows_host_t *host) {
  if (host == nullptr) {
    return PRISM_ERR_INVALID_ARG;
  }
  host->window_close_requested = 1;
  host->stats.window_close_requested = 1;
  win_kill_run_loop_timers(host, 1);
  if (host->in_run_loop) {
    win_stop_run_loop(host);
  }
  return PRISM_OK;
}

int32_t prism_windows_host_run_loop(
    prism_windows_host_t *host,
    int32_t smoke_exit_after_frames,
    int32_t timeout_ms) {
  if (host == nullptr || host->session_closed || host->session_destroyed ||
      host->hwnd == nullptr) {
    return PRISM_ERR_INVALID_ARG;
  }
  if (smoke_exit_after_frames < 0 || timeout_ms < 0) {
    return PRISM_ERR_INVALID_ARG;
  }
  if (host->in_run_loop) {
    return PRISM_ERR_REENTRANCY;
  }

  host->in_run_loop = 1;
  host->run_loop_exit_requested = 0;
  host->run_loop_timed_out = 0;
  host->stats.run_loop_timed_out = 0;
  host->smoke_target_frames = smoke_exit_after_frames;
  host->run_loop_start_commit_calls = host->stats.commit_calls;
  host->run_loop_start_backing_draws = host->stats.backing_draw_count;
  host->run_loop_start_blink_ticks = host->stats.caret_blink_ticks;

  if (host->stats.device_recovery_halted &&
      (host->stats.commit_calls == 0 || host->needs_frame || smoke_exit_after_frames > 0)) {
    int32_t err = (host->stats.last_device_recovery_error != PRISM_OK)
                      ? host->stats.last_device_recovery_error
                      : PRISM_ERR_WINDOWS_DEVICE_LOST;
    host->needs_frame = 0;
    host->in_run_loop = 0;
    host->smoke_target_frames = 0;
    return err;
  }

  if (host->stats.commit_calls == 0 || host->needs_frame) {
    host->needs_frame = 1;
    int32_t rendered = 0;
    int32_t rc = win_tick_vsync_with_recovery(host, &rendered);
    if (rc != PRISM_OK) {
      host->in_run_loop = 0;
      host->smoke_target_frames = 0;
      return rc;
    }
  }

  if (host->window_mode == PRISM_WINDOWS_WINDOW_MODE_ONSCREEN && smoke_exit_after_frames == 0 &&
      !host->run_loop_shown_once) {
    host->run_loop_shown_once = 1;
    (void)ShowWindow(host->hwnd, host->window_has_focus ? SW_SHOW : SW_SHOWNOACTIVATE);
    (void)UpdateWindow(host->hwnd);
  }

  win_sync_focused_editor_and_blink(host);
  win_refresh_active_timers(host);
  win_sync_vsync_timer(host);

  if (timeout_ms > 0) {
    UINT to_ms = static_cast<UINT>(timeout_ms);
    if (to_ms < 10U) to_ms = 10U;
    if (SetTimer(host->hwnd, kPrismWinTimerSmokeTimeout, to_ms, nullptr) != 0) {
      host->smoke_timeout_timer_active = 1;
    }
  }

  int already_done = 0;
  if (host->window_close_requested) {
    already_done = 1;
  } else if (smoke_exit_after_frames > 0) {
    int32_t frames_done = host->stats.commit_calls - host->run_loop_start_commit_calls;
    int32_t draws_done = host->stats.backing_draw_count - host->run_loop_start_backing_draws;
    int32_t blinks_done = host->stats.caret_blink_ticks - host->run_loop_start_blink_ticks;
    int32_t min_total_draws =
        (win_smoke_expects_blink(host) && smoke_exit_after_frames >= 3) ? 3 : 1;
    int blink_ok = (!win_smoke_expects_blink(host) ||
                    (blinks_done >= 1 && draws_done >= 1 &&
                     host->stats.backing_draw_count >= min_total_draws));
    if (frames_done >= smoke_exit_after_frames && blink_ok) {
      already_done = 1;
    }
  }

  if (!already_done) {
    MSG msg;
    while (!host->run_loop_exit_requested) {
      BOOL gm = GetMessageW(&msg, nullptr, 0, 0);
      if (gm <= 0) {
        break;
      }
      HACCEL haccel = (host->menu != nullptr) ? prism_windows_menu_get_haccel(host->menu) : nullptr;
      int32_t bypass_accel_for_editor = 0;
      if (haccel != nullptr && host->hwnd != nullptr &&
          (msg.message == WM_KEYDOWN || msg.message == WM_SYSKEYDOWN)) {
        int32_t msg_mods = win_query_key_modifiers(host);
        if (prism_windows_host_should_route_standard_edit_shortcut(
                host, static_cast<uint32_t>(msg.wParam), msg_mods)) {
          bypass_accel_for_editor = 1;
          host->stats.editor_priority_shortcuts_handled += 1;
        }
      }
      if (!bypass_accel_for_editor && haccel != nullptr && host->hwnd != nullptr &&
          TranslateAcceleratorW(host->hwnd, haccel, &msg)) {
        continue;
      }
      (void)TranslateMessage(&msg);
      (void)DispatchMessageW(&msg);
    }
  }

  win_kill_run_loop_timers(host, 0);
  host->in_run_loop = 0;
  host->smoke_target_frames = 0;
  return PRISM_OK;
}

int32_t prism_windows_host_send_win32_mouse_move(
    prism_windows_host_t *host,
    double logical_x,
    double logical_y,
    int32_t modifiers) {
  if (host == nullptr || host->hwnd == nullptr) {
    return PRISM_ERR_INVALID_ARG;
  }
  int16_t px = static_cast<int16_t>(std::llround(logical_x * host->scale_factor));
  int16_t py = static_cast<int16_t>(std::llround(logical_y * host->scale_factor));
  host->pending_win32_modifiers = modifiers;
  host->last_win32_event_rc = PRISM_ERR_INVALID_ARG;
  (void)SendMessageW(
      host->hwnd,
      WM_MOUSEMOVE,
      win32_wparam_from_modifiers(modifiers),
      MAKELPARAM(static_cast<WORD>(px), static_cast<WORD>(py)));
  host->pending_win32_modifiers = 0;
  return host->last_win32_event_rc;
}

int32_t prism_windows_host_send_win32_mouse_down(
    prism_windows_host_t *host,
    double logical_x,
    double logical_y,
    int32_t button,
    int32_t click_count,
    int32_t modifiers) {
  if (host == nullptr || host->hwnd == nullptr) {
    return PRISM_ERR_INVALID_ARG;
  }
  int16_t px = static_cast<int16_t>(std::llround(logical_x * host->scale_factor));
  int16_t py = static_cast<int16_t>(std::llround(logical_y * host->scale_factor));
  WORD ks = static_cast<WORD>(win32_wparam_from_modifiers(modifiers));
  UINT msg = WM_LBUTTONDOWN;
  WPARAM wp = static_cast<WPARAM>(ks | MK_LBUTTON);
  if (button == PRISM_MOUSE_BUTTON_RIGHT) {
    msg = WM_RBUTTONDOWN;
    wp = static_cast<WPARAM>(ks | MK_RBUTTON);
  } else if (button == PRISM_MOUSE_BUTTON_MIDDLE) {
    msg = WM_MBUTTONDOWN;
    wp = static_cast<WPARAM>(ks | MK_MBUTTON);
  } else if (button == PRISM_MOUSE_BUTTON_BACK) {
    msg = WM_XBUTTONDOWN;
    wp = MAKEWPARAM(static_cast<WORD>(ks | MK_XBUTTON1), XBUTTON1);
  } else if (button == PRISM_MOUSE_BUTTON_FORWARD) {
    msg = WM_XBUTTONDOWN;
    wp = MAKEWPARAM(static_cast<WORD>(ks | MK_XBUTTON2), XBUTTON2);
  }
  host->pending_win32_modifiers = modifiers;
  host->pending_win32_click_count = (click_count > 0) ? click_count : 1;
  host->last_win32_event_rc = PRISM_ERR_INVALID_ARG;
  (void)SendMessageW(
      host->hwnd,
      msg,
      wp,
      MAKELPARAM(static_cast<WORD>(px), static_cast<WORD>(py)));
  host->pending_win32_modifiers = 0;
  host->pending_win32_click_count = 0;
  return host->last_win32_event_rc;
}

int32_t prism_windows_host_send_win32_mouse_up(
    prism_windows_host_t *host,
    double logical_x,
    double logical_y,
    int32_t button,
    int32_t click_count,
    int32_t modifiers) {
  if (host == nullptr || host->hwnd == nullptr) {
    return PRISM_ERR_INVALID_ARG;
  }
  int16_t px = static_cast<int16_t>(std::llround(logical_x * host->scale_factor));
  int16_t py = static_cast<int16_t>(std::llround(logical_y * host->scale_factor));
  WORD ks = static_cast<WORD>(win32_wparam_from_modifiers(modifiers));
  UINT msg = WM_LBUTTONUP;
  WPARAM wp = static_cast<WPARAM>(ks);
  if (button == PRISM_MOUSE_BUTTON_RIGHT) {
    msg = WM_RBUTTONUP;
  } else if (button == PRISM_MOUSE_BUTTON_MIDDLE) {
    msg = WM_MBUTTONUP;
  } else if (button == PRISM_MOUSE_BUTTON_BACK) {
    msg = WM_XBUTTONUP;
    wp = MAKEWPARAM(ks, XBUTTON1);
  } else if (button == PRISM_MOUSE_BUTTON_FORWARD) {
    msg = WM_XBUTTONUP;
    wp = MAKEWPARAM(ks, XBUTTON2);
  }
  host->pending_win32_modifiers = modifiers;
  host->pending_win32_click_count = (click_count > 0) ? click_count : 1;
  host->last_win32_event_rc = PRISM_ERR_INVALID_ARG;
  (void)SendMessageW(
      host->hwnd,
      msg,
      wp,
      MAKELPARAM(static_cast<WORD>(px), static_cast<WORD>(py)));
  host->pending_win32_modifiers = 0;
  host->pending_win32_click_count = 0;
  return host->last_win32_event_rc;
}

int32_t prism_windows_host_send_win32_mouse_leave(prism_windows_host_t *host) {
  if (host == nullptr || host->hwnd == nullptr) {
    return PRISM_ERR_INVALID_ARG;
  }
  host->last_win32_event_rc = PRISM_ERR_INVALID_ARG;
  (void)SendMessageW(host->hwnd, WM_MOUSELEAVE, 0, 0);
  return host->last_win32_event_rc;
}

int32_t prism_windows_host_send_win32_mouse_wheel(
    prism_windows_host_t *host,
    double logical_x,
    double logical_y,
    double logical_delta_x,
    double logical_delta_y,
    int32_t modifiers) {
  if (host == nullptr || host->hwnd == nullptr) {
    return PRISM_ERR_INVALID_ARG;
  }
  if (!std::isfinite(logical_x) || !std::isfinite(logical_y) ||
      !std::isfinite(logical_delta_x) || !std::isfinite(logical_delta_y)) {
    return PRISM_ERR_NON_FINITE_FLOAT;
  }
  POINT pt;
  pt.x = static_cast<LONG>(std::llround(logical_x * host->scale_factor));
  pt.y = static_cast<LONG>(std::llround(logical_y * host->scale_factor));
  (void)ClientToScreen(host->hwnd, &pt);
  LPARAM lp = MAKELPARAM(
      static_cast<WORD>(static_cast<int16_t>(pt.x)),
      static_cast<WORD>(static_cast<int16_t>(pt.y)));
  WORD ks = static_cast<WORD>(win32_wparam_from_modifiers(modifiers));

  int32_t rc = PRISM_OK;
  if (std::fabs(logical_delta_y) > 1e-9) {
    short wdy = static_cast<short>(
        std::llround((-logical_delta_y / kPrismWinWheelPixelsPerNotch) *
                     static_cast<double>(WHEEL_DELTA)));
    host->pending_win32_modifiers = modifiers;
    host->last_win32_event_rc = PRISM_ERR_INVALID_ARG;
    (void)SendMessageW(
        host->hwnd,
        WM_MOUSEWHEEL,
        MAKEWPARAM(ks, static_cast<WORD>(wdy)),
        lp);
    host->pending_win32_modifiers = 0;
    rc = host->last_win32_event_rc;
  }
  if (rc == PRISM_OK && std::fabs(logical_delta_x) > 1e-9) {
    short wdx = static_cast<short>(
        std::llround((logical_delta_x / kPrismWinWheelPixelsPerNotch) *
                     static_cast<double>(WHEEL_DELTA)));
    host->pending_win32_modifiers = modifiers;
    host->last_win32_event_rc = PRISM_ERR_INVALID_ARG;
    (void)SendMessageW(
        host->hwnd,
        WM_MOUSEHWHEEL,
        MAKEWPARAM(ks, static_cast<WORD>(wdx)),
        lp);
    host->pending_win32_modifiers = 0;
    rc = host->last_win32_event_rc;
  }
  return rc;
}

int32_t prism_windows_host_send_win32_key_down(
    prism_windows_host_t *host,
    uint32_t vk,
    int32_t modifiers,
    int32_t is_repeat) {
  if (host == nullptr || host->hwnd == nullptr) {
    return PRISM_ERR_INVALID_ARG;
  }
  LPARAM lp = is_repeat ? static_cast<LPARAM>((1L << 30) | 1L) : static_cast<LPARAM>(1L);
  host->pending_win32_modifiers = modifiers;
  host->last_win32_event_rc = PRISM_ERR_INVALID_ARG;
  (void)SendMessageW(host->hwnd, WM_KEYDOWN, static_cast<WPARAM>(vk), lp);
  host->pending_win32_modifiers = 0;
  return host->last_win32_event_rc;
}

int32_t prism_windows_host_send_win32_key_up(
    prism_windows_host_t *host,
    uint32_t vk,
    int32_t modifiers) {
  if (host == nullptr || host->hwnd == nullptr) {
    return PRISM_ERR_INVALID_ARG;
  }
  LPARAM lp = static_cast<LPARAM>((1UL << 31) | (1UL << 30) | 1UL);
  host->pending_win32_modifiers = modifiers;
  host->last_win32_event_rc = PRISM_ERR_INVALID_ARG;
  (void)SendMessageW(host->hwnd, WM_KEYUP, static_cast<WPARAM>(vk), lp);
  host->pending_win32_modifiers = 0;
  return host->last_win32_event_rc;
}

int32_t prism_windows_host_send_win32_char(
    prism_windows_host_t *host,
    uint16_t utf16_unit,
    int32_t modifiers) {
  if (host == nullptr || host->hwnd == nullptr) {
    return PRISM_ERR_INVALID_ARG;
  }
  host->pending_win32_modifiers = modifiers;
  host->last_win32_event_rc = PRISM_ERR_INVALID_ARG;
  (void)SendMessageW(host->hwnd, WM_CHAR, static_cast<WPARAM>(utf16_unit), 1);
  host->pending_win32_modifiers = 0;
  return host->last_win32_event_rc;
}

int32_t prism_windows_host_send_win32_capture_changed(prism_windows_host_t *host) {
  if (host == nullptr || host->hwnd == nullptr) {
    return PRISM_ERR_INVALID_ARG;
  }
  host->last_win32_event_rc = PRISM_OK;
  (void)SendMessageW(host->hwnd, WM_CAPTURECHANGED, 0, 0);
  return host->last_win32_event_rc;
}

int32_t prism_windows_host_send_win32_ime_start(prism_windows_host_t *host) {
  if (host == nullptr || host->hwnd == nullptr) {
    return PRISM_ERR_INVALID_ARG;
  }
  host->last_win32_event_rc = PRISM_OK;
  (void)SendMessageW(host->hwnd, WM_IME_STARTCOMPOSITION, 0, 0);
  return host->last_win32_event_rc;
}

int32_t prism_windows_host_send_win32_ime_composition(
    prism_windows_host_t *host,
    uint32_t gcs_flags) {
  if (host == nullptr || host->hwnd == nullptr) {
    return PRISM_ERR_INVALID_ARG;
  }
  host->last_win32_event_rc = PRISM_ERR_INVALID_ARG;
  (void)SendMessageW(
      host->hwnd, WM_IME_COMPOSITION, 0, static_cast<LPARAM>(gcs_flags));
  return host->last_win32_event_rc;
}

int32_t prism_windows_host_send_win32_ime_end(prism_windows_host_t *host) {
  if (host == nullptr || host->hwnd == nullptr) {
    return PRISM_ERR_INVALID_ARG;
  }
  host->last_win32_event_rc = PRISM_OK;
  (void)SendMessageW(host->hwnd, WM_IME_ENDCOMPOSITION, 0, 0);
  return host->last_win32_event_rc;
}

int32_t prism_windows_host_send_caret_blink_tick(prism_windows_host_t *host) {
  if (host == nullptr) {
    return PRISM_ERR_INVALID_ARG;
  }
  prism_host_event_t ev = prism_event_caret_blink_tick();
  return prism_windows_host_dispatch_event(host, &ev);
}

int32_t prism_windows_host_send_workspace_action(
    prism_windows_host_t *host,
    int32_t action,
    int32_t arg0,
    int32_t arg1) {
  if (host == nullptr) {
    return PRISM_ERR_INVALID_ARG;
  }
  prism_host_event_t ev = prism_event_workspace_action(action, arg0, arg1);
  return prism_windows_host_dispatch_event(host, &ev);
}

int32_t prism_windows_host_send_win32_focus_change(
    prism_windows_host_t *host,
    int32_t focused) {
  if (host == nullptr || host->hwnd == nullptr) {
    return PRISM_ERR_INVALID_ARG;
  }
  (void)SendMessageW(host->hwnd, focused ? WM_SETFOCUS : WM_KILLFOCUS, 0, 0);
  return PRISM_OK;
}

int32_t prism_windows_host_apply_menu_update_for_test(
    prism_windows_host_t *host,
    const uint8_t *update_bytes,
    int32_t update_len) {
  if (host == nullptr || host->menu == nullptr || update_bytes == nullptr || update_len <= 0) {
    return PRISM_ERR_INVALID_ARG;
  }
  if (host->session_closed || host->session_destroyed ||
      host->window_handle == PRISM_INVALID_WINDOW_HANDLE) {
    return PRISM_ERR_STALE_WINDOW;
  }
  prism_windows_menu_on_update(host->menu, host->window_handle, update_bytes, update_len);
  prism_windows_menu_flush(host->menu);
  return PRISM_OK;
}

int32_t prism_windows_host_set_imm_ops(
    prism_windows_host_t *host,
    const prism_win_imm_ops_t *ops) {
  if (host == nullptr) {
    return PRISM_ERR_INVALID_ARG;
  }
  if (ops == nullptr) {
    win_reset_default_imm_ops(host);
    return PRISM_OK;
  }
  if (ops->get_context == nullptr || ops->release_context == nullptr ||
      ops->get_composition_string == nullptr || ops->set_candidate_window == nullptr) {
    return PRISM_ERR_INVALID_ARG;
  }
  host->imm_ops = *ops;
  if (host->imm_ops.associate_context_ex == nullptr) {
    host->imm_ops.associate_context_ex = win_default_imm_associate_context_ex;
  }
  if (host->imm_ops.notify_ime == nullptr) {
    host->imm_ops.notify_ime = win_default_imm_notify_ime;
  }
  return PRISM_OK;
}

int32_t prism_windows_host_get_last_ime_candidate(
    const prism_windows_host_t *host,
    prism_win_imm_candidate_record_t *out_rec) {
  if (host == nullptr || out_rec == nullptr) {
    return PRISM_ERR_INVALID_ARG;
  }
  *out_rec = host->last_ime_candidate;
  return PRISM_OK;
}

int32_t prism_windows_host_clipboard_write_utf16(
    prism_windows_host_t *host,
    const uint16_t *text_utf16,
    int32_t text_utf16_len) {
  return win_clipboard_write_internal(host, text_utf16, text_utf16_len);
}

int32_t prism_windows_host_clipboard_read_utf16(
    prism_windows_host_t *host,
    uint16_t *out_utf16,
    int32_t out_cap,
    int32_t *out_len) {
  return win_clipboard_read_internal(host, out_utf16, out_cap, out_len);
}

int32_t prism_windows_host_query_interaction_state(
    const prism_windows_host_t *host,
    prism_interaction_state_t *out_state) {
  if (host == nullptr || out_state == nullptr ||
      host->window_handle == PRISM_INVALID_WINDOW_HANDLE) {
    return PRISM_ERR_INVALID_ARG;
  }
  return prism_bridge_window_query_interaction_state(host->window_handle, out_state);
}

int32_t prism_windows_host_query_ime_rect_for_range(
    const prism_windows_host_t *host,
    int32_t start,
    int32_t len,
    prism_ime_rect_result_t *out_rect) {
  if (host == nullptr || out_rect == nullptr ||
      host->window_handle == PRISM_INVALID_WINDOW_HANDLE) {
    return PRISM_ERR_INVALID_ARG;
  }
  return prism_bridge_window_query_ime_rect_for_range(
      host->window_handle, start, len, out_rect);
}

int32_t prism_windows_host_query_ime_substring(
    const prism_windows_host_t *host,
    int32_t start,
    int32_t len,
    prism_ime_substring_result_t *out_res,
    uint16_t *out_utf16,
    int32_t out_cap) {
  if (host == nullptr || out_res == nullptr ||
      host->window_handle == PRISM_INVALID_WINDOW_HANDLE) {
    return PRISM_ERR_INVALID_ARG;
  }
  return prism_bridge_window_query_ime_substring(
      host->window_handle, start, len, out_res, out_utf16, out_cap);
}

int32_t prism_windows_host_query_workspace_snapshot(
    const prism_windows_host_t *host,
    prism_workspace_snapshot_t *out_snap) {
  if (host == nullptr || out_snap == nullptr ||
      host->window_handle == PRISM_INVALID_WINDOW_HANDLE) {
    return PRISM_ERR_INVALID_ARG;
  }
  return prism_bridge_window_query_workspace_snapshot(host->window_handle, out_snap);
}

int32_t prism_windows_host_get_diagnostics(
    const prism_windows_host_t *host,
    prism_session_diagnostics_t *out_diag) {
  if (host == nullptr || out_diag == nullptr || host->window_handle == PRISM_INVALID_WINDOW_HANDLE) {
    return PRISM_ERR_INVALID_ARG;
  }
  int32_t rc = prism_bridge_window_get_diagnostics(host->window_handle, out_diag);
  if (rc != PRISM_OK && host->has_cached_final_diag) {
    *out_diag = host->cached_final_diag;
    return PRISM_OK;
  }
  return rc;
}

int32_t prism_windows_host_get_frame_stats(
    const prism_windows_host_t *host,
    prism_frame_stats_t *out_stats) {
  if (host == nullptr || out_stats == nullptr || host->window_handle == PRISM_INVALID_WINDOW_HANDLE) {
    return PRISM_ERR_INVALID_ARG;
  }
  return prism_bridge_window_get_last_stats(host->window_handle, out_stats);
}

prism_windows_host_stats_t prism_windows_host_get_stats(const prism_windows_host_t *host) {
  prism_windows_host_stats_t st;
  std::memset(&st, 0, sizeof(st));
  if (host == nullptr) {
    return st;
  }
  st = host->stats;
  st.dw_measure_calls = host->text_engine.stats.measure_calls;
  st.dw_alloc_count = host->text_engine.stats.dw_alloc_count;
  st.dw_release_count = host->text_engine.stats.dw_release_count;
  st.dw_live_count = host->text_engine.stats.dw_live_count;
  st.dw_nonzero_final_release_count = host->text_engine.stats.dw_nonzero_final_release_count;
  st.dw_draw_calls = host->text_engine.stats.draw_calls;
  st.dw_caret_rect_calls = host->text_engine.stats.caret_rect_calls;
  st.dw_selection_rects_calls = host->text_engine.stats.selection_rects_calls;
  st.dw_hit_test_calls = host->text_engine.stats.hit_test_calls;
  st.pool_active_count = static_cast<int32_t>(host->text_pool.active_count);
  st.pool_violation_count = host->text_pool.violation_count;
  st.active_backend = host->active_backend;
  st.active_gpu_flights = static_cast<int32_t>(host->gpu_flight_count);
  st.has_staged_commit = host->has_staged_commit;
  prism_windows_a11y_stats_t ast = prism_windows_a11y_get_stats(host->a11y);
  st.a11y_update_calls = ast.update_calls;
  st.a11y_decode_errors = ast.decode_errors;
  st.a11y_live_node_count = ast.live_node_count;
  st.a11y_exposed_node_count = ast.exposed_node_count;
  st.a11y_provider_live_count = ast.provider_live_count;
  st.a11y_global_provider_live_count = prism_windows_a11y_live_provider_count();
  st.a11y_wm_getobject_count = ast.wm_getobject_count;
  st.a11y_focus_notifications_posted = ast.focus_notifications_posted;
  st.a11y_actions_dispatched = ast.actions_dispatched;
  st.a11y_actions_rejected = ast.actions_rejected;
  st.a11y_reentrancy_errors = ast.reentrancy_errors;
  prism_windows_menu_stats_t mst = prism_windows_menu_get_stats(host->menu);
  st.menu_update_calls = mst.update_calls;
  st.menu_decode_errors = mst.decode_errors;
  st.menu_live_node_count = mst.live_node_count;
  st.menu_hmenu_live_count = mst.hmenu_live_count;
  st.menu_global_hmenu_live_count = prism_windows_menu_live_hmenu_count();
  st.menu_haccel_live_count = mst.haccel_live_count;
  st.menu_global_haccel_live_count = prism_windows_menu_live_haccel_count();
  st.menu_hmenu_create_count = mst.hmenu_create_count;
  st.menu_full_rebuild_count = mst.full_rebuild_count;
  st.menu_incremental_sync_count = mst.incremental_sync_count;
  st.menu_commands_dispatched = mst.commands_dispatched;
  st.menu_commands_rejected = mst.commands_rejected;
  st.menu_reentrancy_errors = mst.reentrancy_errors;
  st.menu_attached_to_hwnd = mst.attached_to_hwnd;
  prism_windows_dnd_stats_t dst = prism_windows_dnd_get_stats(host->dnd);
  st.dnd_ole_init_hr = dst.ole_init_hr;
  st.dnd_ole_register_hr = dst.ole_register_hr;
  st.dnd_ole_revoke_hr = dst.ole_revoke_hr;
  st.dnd_registered_with_ole = dst.registered_with_ole;
  st.dnd_drag_enter_count = dst.drag_enter_count;
  st.dnd_drag_over_count = dst.drag_over_count;
  st.dnd_drag_leave_count = dst.drag_leave_count;
  st.dnd_drop_count = dst.drop_count;
  st.dnd_drop_target_live_count = prism_windows_dnd_live_drop_target_count();
  st.image_live_count =
      host->image_pool_initialized ? static_cast<int32_t>(prism_image_pool_live_count(&host->image_pool)) : 0;
  st.window_mode = host->window_mode;
  st.active_appearance = host->appearance;
  st.hwnd_is_visible = (host->hwnd != nullptr && IsWindowVisible(host->hwnd)) ? 1 : 0;
  st.dxgi_swapchain_active = (host->dxgi_swapchain != nullptr) ? 1 : 0;
  st.dxgi_swapchain_live_count = prism_windows_host_global_swapchain_live_count();
  st.vsync_coalescing_enabled = host->vsync_coalescing;
  st.caret_blink_interval_ms = host->caret_blink_interval_ms;
  st.caret_blink_timer_active = host->caret_blink_timer_active;
  st.vsync_timer_active = host->vsync_timer_active;
  st.window_has_focus = host->window_has_focus;
  st.has_focused_editor = host->has_focused_editor;
  st.has_active_timers = host->has_active_timers;
  st.last_synced_clock_ms = host->last_synced_clock_ms;
  st.window_close_requested = host->window_close_requested;
  st.run_loop_timed_out = host->run_loop_timed_out;
  return st;
}

int32_t prism_windows_host_set_text_locale(
    prism_windows_host_t *host,
    const wchar_t *locale_utf16) {
  if (host == nullptr) {
    return PRISM_ERR_INVALID_ARG;
  }
  return prism_windows_text_set_locale(&host->text_engine, locale_utf16);
}

int32_t prism_windows_host_get_text_locale(
    const prism_windows_host_t *host,
    wchar_t *out_buf,
    int32_t out_cap) {
  if (host == nullptr) {
    return PRISM_ERR_INVALID_ARG;
  }
  return prism_windows_text_get_locale(&host->text_engine, out_buf, out_cap);
}

int32_t prism_windows_host_get_last_used_text_locale(
    const prism_windows_host_t *host,
    wchar_t *out_buf,
    int32_t out_cap) {
  if (host == nullptr) {
    return PRISM_ERR_INVALID_ARG;
  }
  return prism_windows_text_get_last_used_locale(&host->text_engine, out_buf, out_cap);
}

int32_t prism_windows_host_register_image_rgba8(
    prism_windows_host_t *host,
    int32_t width,
    int32_t height,
    const uint8_t *rgba8_pixels,
    int32_t stride_bytes,
    int32_t *out_image_id) {
  if (host == nullptr || !host->image_pool_initialized) {
    return PRISM_ERR_INVALID_ARG;
  }
  int32_t rc = prism_image_pool_register_rgba8(
      &host->image_pool, width, height, rgba8_pixels, stride_bytes, out_image_id);
  if (rc == PRISM_OK) {
    InterlockedIncrement(&g_prism_win_image_live);
  }
  return rc;
}

int32_t prism_windows_host_register_image_rgba8_with_id(
    prism_windows_host_t *host,
    int32_t image_id,
    int32_t width,
    int32_t height,
    const uint8_t *rgba8_pixels,
    int32_t stride_bytes) {
  if (host == nullptr || !host->image_pool_initialized) {
    return PRISM_ERR_INVALID_ARG;
  }
  int32_t rc = prism_image_pool_register_rgba8_with_id(
      &host->image_pool, image_id, width, height, rgba8_pixels, stride_bytes);
  if (rc == PRISM_OK) {
    InterlockedIncrement(&g_prism_win_image_live);
  }
  return rc;
}

int32_t prism_windows_host_release_image(
    prism_windows_host_t *host,
    int32_t image_id) {
  if (host == nullptr || !host->image_pool_initialized) {
    return PRISM_ERR_INVALID_ARG;
  }
  int was_live = prism_image_pool_is_live(&host->image_pool, image_id);
  int32_t rc = prism_image_pool_release(&host->image_pool, image_id);
  if (rc == PRISM_OK && was_live) {
    InterlockedDecrement(&g_prism_win_image_live);
  }
  return rc;
}

size_t prism_windows_host_image_live_count(const prism_windows_host_t *host) {
  if (host == nullptr || !host->image_pool_initialized) {
    return 0;
  }
  return prism_image_pool_live_count(&host->image_pool);
}

int32_t prism_windows_host_global_image_live_count(void) {
  return static_cast<int32_t>(InterlockedCompareExchange(&g_prism_win_image_live, 0, 0));
}

int32_t prism_windows_host_global_d2d_bitmap_live_count(void) {
  return static_cast<int32_t>(InterlockedCompareExchange(&g_prism_win_d2d_bitmap_live, 0, 0));
}

int32_t prism_windows_host_apply_image_update_for_test(
    prism_windows_host_t *host,
    const uint8_t *update_bytes,
    int32_t update_len) {
  if (host == nullptr) {
    return PRISM_ERR_INVALID_ARG;
  }
  return win_apply_image_update_wire(host, update_bytes, update_len);
}

int32_t prism_windows_host_get_image_pixel_for_test(
    const prism_windows_host_t *host,
    int32_t image_id,
    int32_t x,
    int32_t y,
    uint8_t out_rgba[4]) {
  if (host == nullptr || !host->image_pool_initialized || out_rgba == nullptr ||
      image_id < PRISM_IMAGE_ID_MIN || x < 0 || y < 0) {
    return PRISM_ERR_INVALID_ARG;
  }
  const prism_image_view_t *iv = prism_image_pool_get(&host->image_pool, image_id);
  if (iv == nullptr || iv->rgba8_pixels == nullptr || x >= iv->width || y >= iv->height) {
    return PRISM_ERR_NOT_AVAILABLE;
  }
  const uint8_t *px =
      iv->rgba8_pixels + static_cast<size_t>(y) * static_cast<size_t>(iv->stride_bytes) +
      static_cast<size_t>(x) * 4U;
  out_rgba[0] = px[0];
  out_rgba[1] = px[1];
  out_rgba[2] = px[2];
  out_rgba[3] = px[3];
  return PRISM_OK;
}

int32_t prism_windows_host_global_solid_brush_live_count(void) {
  return static_cast<int32_t>(InterlockedCompareExchange(&g_prism_win_solid_brush_live, 0, 0));
}

int32_t prism_windows_host_global_swapchain_live_count(void) {
  return static_cast<int32_t>(InterlockedCompareExchange(&g_prism_win_swapchain_live, 0, 0));
}

HWND prism_windows_host_get_hwnd(const prism_windows_host_t *host) {
  return (host != nullptr) ? host->hwnd : nullptr;
}

int32_t prism_windows_host_is_closed_or_destroyed(const prism_windows_host_t *host) {
  if (host == nullptr) {
    return 1;
  }
  return (host->session_closed || host->session_destroyed) ? 1 : 0;
}

void prism_windows_host_note_wrong_handle_callback(prism_windows_host_t *host) {
  if (host != nullptr) {
    host->stats.wrong_handle_callbacks += 1;
  }
}

HRESULT prism_windows_host_get_a11y_root_provider(
    prism_windows_host_t *host,
    IRawElementProviderFragmentRoot **out_root) {
  if (host == nullptr) {
    if (out_root != nullptr) *out_root = nullptr;
    return E_INVALIDARG;
  }
  return prism_windows_a11y_get_root_provider(host->a11y, out_root);
}

HRESULT prism_windows_host_get_a11y_provider_for_node_id(
    prism_windows_host_t *host,
    int32_t node_id,
    IRawElementProviderSimple **out_provider) {
  if (host == nullptr) {
    if (out_provider != nullptr) *out_provider = nullptr;
    return E_INVALIDARG;
  }
  return prism_windows_a11y_get_provider_for_node_id(host->a11y, node_id, out_provider);
}

const prism_a11y_tree_t *prism_windows_host_get_a11y_tree(const prism_windows_host_t *host) {
  return (host != nullptr) ? prism_windows_a11y_get_tree(host->a11y) : nullptr;
}

void prism_windows_host_set_a11y_focus_observer(
    prism_windows_host_t *host,
    prism_windows_a11y_focus_observer_fn observer,
    void *ctx) {
  if (host != nullptr) {
    prism_windows_a11y_set_focus_observer(host->a11y, observer, ctx);
  }
}

int32_t prism_windows_host_get_a11y_focus_notification_count(const prism_windows_host_t *host) {
  return (host != nullptr) ? prism_windows_a11y_get_focus_notification_count(host->a11y) : 0;
}

int32_t prism_windows_host_get_a11y_focus_notification(
    const prism_windows_host_t *host,
    int32_t index,
    prism_windows_a11y_focus_notif_t *out_notif) {
  if (host == nullptr) {
    return PRISM_ERR_INVALID_ARG;
  }
  return prism_windows_a11y_get_focus_notification(host->a11y, index, out_notif);
}

void prism_windows_host_clear_a11y_focus_notifications(prism_windows_host_t *host) {
  if (host != nullptr) {
    prism_windows_a11y_clear_focus_notifications(host->a11y);
  }
}

int32_t prism_windows_host_a11y_request_full_reset(prism_windows_host_t *host) {
  if (host == nullptr || host->window_handle == PRISM_INVALID_WINDOW_HANDLE) {
    return PRISM_ERR_INVALID_ARG;
  }
  return prism_bridge_window_request_a11y_full_reset(host->window_handle);
}

/* ---- Q-07 Host-level Win32 HMENU/HACCEL & COM IDropTarget helpers ---- */

int32_t prism_windows_host_attach_hmenu(prism_windows_host_t *host, HMENU hmenu) {
  if (host == nullptr || host->hwnd == nullptr) {
    return PRISM_ERR_INVALID_ARG;
  }
  if (GetMenu(host->hwnd) == hmenu) {
    return PRISM_OK;
  }
  host->in_programmatic_resize = 1;
  BOOL set_ok = SetMenu(host->hwnd, hmenu);
  if (set_ok) {
    DWORD style = static_cast<DWORD>(GetWindowLongPtrW(host->hwnd, GWL_STYLE));
    DWORD ex_style = static_cast<DWORD>(GetWindowLongPtrW(host->hwnd, GWL_EXSTYLE));
    UINT dpi = GetDpiForWindow(host->hwnd);
    if (dpi == 0) {
      dpi = static_cast<UINT>(std::llround(
          ((host->scale_factor > 0.0) ? host->scale_factor : 1.0) * 96.0));
      if (dpi == 0) dpi = 96;
    }
    RECT adj = {0, 0, host->phys_width, host->phys_height};
    BOOL adj_ok = AdjustWindowRectExForDpi(
        &adj, style, (hmenu != nullptr) ? TRUE : FALSE, ex_style, dpi);
    if (!adj_ok) {
      adj_ok = AdjustWindowRectEx(&adj, style, (hmenu != nullptr) ? TRUE : FALSE, ex_style);
    }
    if (adj_ok) {
      int target_w = static_cast<int>(adj.right - adj.left);
      int target_h = static_cast<int>(adj.bottom - adj.top);
      if (target_w > 0 && target_h > 0) {
        (void)SetWindowPos(
            host->hwnd,
            nullptr,
            0,
            0,
            target_w,
            target_h,
            SWP_NOMOVE | SWP_NOZORDER | SWP_NOACTIVATE);
      }
    }
    /* Compensate outer frame so physical client area stays exact (phys_width, phys_height) (R-05). */
    for (int pass = 0; pass < 2; pass++) {
      RECT win_rc = {};
      RECT cli_rc = {};
      if (!GetWindowRect(host->hwnd, &win_rc) || !GetClientRect(host->hwnd, &cli_rc)) {
        break;
      }
      int cur_cw = static_cast<int>(cli_rc.right - cli_rc.left);
      int cur_ch = static_cast<int>(cli_rc.bottom - cli_rc.top);
      if (cur_cw == host->phys_width && cur_ch == host->phys_height) {
        break;
      }
      int nc_w = static_cast<int>((win_rc.right - win_rc.left) - cur_cw);
      int nc_h = static_cast<int>((win_rc.bottom - win_rc.top) - cur_ch);
      if (nc_w < 0) nc_w = 0;
      if (nc_h < 0) nc_h = 0;
      (void)SetWindowPos(
          host->hwnd,
          nullptr,
          0,
          0,
          host->phys_width + nc_w,
          host->phys_height + nc_h,
          SWP_NOMOVE | SWP_NOZORDER | SWP_NOACTIVATE);
    }
  }
  host->in_programmatic_resize = 0;
  return set_ok ? PRISM_OK : PRISM_ERR_NOT_AVAILABLE;
}

HMENU prism_windows_host_get_hmenu(const prism_windows_host_t *host) {
  return (host != nullptr) ? prism_windows_menu_get_hmenu(host->menu) : nullptr;
}

HACCEL prism_windows_host_get_haccel(const prism_windows_host_t *host) {
  return (host != nullptr) ? prism_windows_menu_get_haccel(host->menu) : nullptr;
}

HMENU prism_windows_host_get_submenu_for_id(
    const prism_windows_host_t *host,
    int32_t item_id) {
  return (host != nullptr) ? prism_windows_menu_get_submenu_for_id(host->menu, item_id) : nullptr;
}

int32_t prism_windows_host_find_hmenu_item_by_id(
    const prism_windows_host_t *host,
    int32_t item_id,
    HMENU *out_parent,
    UINT *out_pos) {
  if (host == nullptr) {
    if (out_parent != nullptr) *out_parent = nullptr;
    if (out_pos != nullptr) *out_pos = 0;
    return 0;
  }
  return prism_windows_menu_find_hmenu_item_by_id(host->menu, item_id, out_parent, out_pos);
}

int32_t prism_windows_host_find_hmenu_item_by_command(
    const prism_windows_host_t *host,
    int32_t command_id,
    HMENU *out_parent,
    UINT *out_pos) {
  if (host == nullptr) {
    if (out_parent != nullptr) *out_parent = nullptr;
    if (out_pos != nullptr) *out_pos = 0;
    return 0;
  }
  return prism_windows_menu_find_hmenu_item_by_command(
      host->menu, command_id, out_parent, out_pos);
}

int32_t prism_windows_host_send_win32_menu_command(
    prism_windows_host_t *host,
    int32_t command_id,
    int32_t is_accelerator) {
  if (host == nullptr || host->hwnd == nullptr || command_id < 0 || command_id > 0xFFFF) {
    return PRISM_ERR_INVALID_ARG;
  }
  host->last_win32_event_rc = PRISM_OK;
  WORD notify = (is_accelerator != 0) ? 1U : 0U;
  (void)SendMessageW(
      host->hwnd,
      WM_COMMAND,
      MAKEWPARAM(static_cast<WORD>(command_id), notify),
      0);
  return host->last_win32_event_rc;
}

int32_t prism_windows_host_translate_accelerator(
    prism_windows_host_t *host,
    uint32_t vk,
    int32_t modifiers) {
  if (host == nullptr) {
    return 0;
  }
  return prism_windows_menu_translate_accelerator(host->menu, vk, modifiers);
}

const prism_menu_tree_t *prism_windows_host_get_menu_tree(const prism_windows_host_t *host) {
  return (host != nullptr) ? prism_windows_menu_get_tree(host->menu) : nullptr;
}

int32_t prism_windows_host_menu_request_full_reset(prism_windows_host_t *host) {
  if (host == nullptr || host->window_handle == PRISM_INVALID_WINDOW_HANDLE) {
    return PRISM_ERR_INVALID_ARG;
  }
  return prism_bridge_window_request_menu_full_reset(host->window_handle);
}

HRESULT prism_windows_host_get_drop_target(
    prism_windows_host_t *host,
    IDropTarget **out_target) {
  if (host == nullptr) {
    if (out_target != nullptr) *out_target = nullptr;
    return E_INVALIDARG;
  }
  return prism_windows_dnd_get_drop_target(host->dnd, out_target);
}

int32_t prism_windows_host_query_drag_feedback(
    const prism_windows_host_t *host,
    prism_drag_feedback_t *out_feedback) {
  if (host == nullptr || out_feedback == nullptr ||
      host->window_handle == PRISM_INVALID_WINDOW_HANDLE) {
    return PRISM_ERR_INVALID_ARG;
  }
  return prism_bridge_window_query_drag_feedback(host->window_handle, out_feedback);
}

int32_t prism_windows_host_read_dropped_path(
    int32_t index,
    uint16_t *out_utf16,
    int32_t out_cap,
    int32_t *out_len) {
  return prism_bridge_window_read_dropped_path(index, out_utf16, out_cap, out_len);
}

void prism_windows_host_get_physical_size(
    const prism_windows_host_t *host,
    int32_t *out_width,
    int32_t *out_height) {
  if (out_width != nullptr) *out_width = (host != nullptr) ? host->phys_width : 0;
  if (out_height != nullptr) *out_height = (host != nullptr) ? host->phys_height : 0;
}

static void swizzle_bgra_to_rgba_rows(
    const uint8_t *src,
    size_t src_stride,
    uint8_t *dst_rgba,
    int32_t width,
    int32_t height) {
  for (int32_t y = 0; y < height; y++) {
    const uint8_t *srow = src + static_cast<size_t>(y) * src_stride;
    uint8_t *drow = dst_rgba + static_cast<size_t>(y) * static_cast<size_t>(width) * 4U;
    for (int32_t x = 0; x < width; x++) {
      const uint8_t *sp = srow + static_cast<size_t>(x) * 4U;
      uint8_t *dp = drow + static_cast<size_t>(x) * 4U;
      dp[0] = sp[2]; /* R */
      dp[1] = sp[1]; /* G */
      dp[2] = sp[0]; /* B */
      dp[3] = sp[3]; /* A */
    }
  }
}

int32_t prism_windows_host_read_pixels(
    const prism_windows_host_t *host,
    uint8_t *out_rgba,
    size_t out_bytes) {
  if (host == nullptr || out_rgba == nullptr || host->phys_width <= 0 || host->phys_height <= 0) {
    return PRISM_ERR_INVALID_ARG;
  }
  if (!host->device_valid) {
    return PRISM_ERR_WINDOWS_DEVICE_LOST;
  }
  size_t needed = static_cast<size_t>(host->phys_width) * static_cast<size_t>(host->phys_height) * 4U;
  if (out_bytes < needed) {
    return PRISM_ERR_LENGTH_MISMATCH;
  }

  if (host->d3d_context != nullptr && host->backing_tex != nullptr && host->staging_tex != nullptr) {
    host->d3d_context->CopyResource(host->staging_tex, host->backing_tex);
    D3D11_MAPPED_SUBRESOURCE mapped = {};
    HRESULT hr = host->d3d_context->Map(host->staging_tex, 0, D3D11_MAP_READ, 0, &mapped);
    if (FAILED(hr) || mapped.pData == nullptr) {
      return PRISM_ERR_INVALID_VALUE;
    }
    swizzle_bgra_to_rgba_rows(
        static_cast<const uint8_t *>(mapped.pData),
        static_cast<size_t>(mapped.RowPitch),
        out_rgba,
        host->phys_width,
        host->phys_height);
    host->d3d_context->Unmap(host->staging_tex, 0);
    return PRISM_OK;
  }

  if (host->wic_bitmap != nullptr) {
    WICRect lock_rect = {0, 0, host->phys_width, host->phys_height};
    IWICBitmapLock *lock = nullptr;
    HRESULT hr = host->wic_bitmap->Lock(&lock_rect, WICBitmapLockRead, &lock);
    if (FAILED(hr) || lock == nullptr) {
      return PRISM_ERR_INVALID_VALUE;
    }
    UINT stride = 0;
    UINT buf_size = 0;
    BYTE *data = nullptr;
    hr = lock->GetStride(&stride);
    if (SUCCEEDED(hr)) {
      hr = lock->GetDataPointer(&buf_size, &data);
    }
    if (SUCCEEDED(hr) && data != nullptr) {
      swizzle_bgra_to_rgba_rows(data, static_cast<size_t>(stride), out_rgba, host->phys_width, host->phys_height);
    }
    win_safe_release(lock);
    return SUCCEEDED(hr) ? PRISM_OK : PRISM_ERR_INVALID_VALUE;
  }

  return PRISM_ERR_INVALID_VALUE;
}

int32_t prism_windows_host_capture_gdi_fallback_dib(
    prism_windows_host_t *host,
    uint8_t *out_rgba,
    size_t out_bytes) {
  if (host == nullptr || out_rgba == nullptr || host->phys_width <= 0 || host->phys_height <= 0) {
    return PRISM_ERR_INVALID_ARG;
  }
  if (!host->device_valid) {
    return PRISM_ERR_WINDOWS_DEVICE_LOST;
  }
  const int32_t pw = host->phys_width;
  const int32_t ph = host->phys_height;
  const size_t needed = static_cast<size_t>(pw) * static_cast<size_t>(ph) * 4U;
  if (out_bytes < needed) {
    return PRISM_ERR_BUFFER_TOO_SMALL;
  }

  HDC mem_dc = CreateCompatibleDC(nullptr);
  if (mem_dc == nullptr) {
    return PRISM_ERR_OUT_OF_MEMORY;
  }
  BITMAPINFO bmi = {};
  bmi.bmiHeader.biSize = sizeof(BITMAPINFOHEADER);
  bmi.bmiHeader.biWidth = pw;
  bmi.bmiHeader.biHeight = -ph; /* top-down 32bpp DIB section */
  bmi.bmiHeader.biPlanes = 1;
  bmi.bmiHeader.biBitCount = 32;
  bmi.bmiHeader.biCompression = BI_RGB;

  void *dib_bits = nullptr;
  HBITMAP hbmp = CreateDIBSection(mem_dc, &bmi, DIB_RGB_COLORS, &dib_bits, nullptr, 0);
  if (hbmp == nullptr || dib_bits == nullptr) {
    if (hbmp != nullptr) {
      (void)DeleteObject(hbmp);
    }
    (void)DeleteDC(mem_dc);
    return PRISM_ERR_OUT_OF_MEMORY;
  }

  HGDIOBJ old_obj = SelectObject(mem_dc, hbmp);
  int32_t rc = win_blit_backing_to_hdc(host, mem_dc);
  (void)GdiFlush();
  if (rc == PRISM_OK) {
    swizzle_bgra_to_rgba_rows(
        static_cast<const uint8_t *>(dib_bits),
        static_cast<size_t>(pw) * 4U,
        out_rgba,
        pw,
        ph);
  }
  (void)SelectObject(mem_dc, old_obj);
  (void)DeleteObject(hbmp);
  (void)DeleteDC(mem_dc);
  return rc;
}

int32_t prism_windows_host_rasterize_commit_for_test(
    prism_windows_host_t *host,
    const prism_frame_commit_view_t *commit) {
  if (host == nullptr || commit == nullptr) {
    return PRISM_ERR_INVALID_ARG;
  }
  return rasterize_commit_to_backing(host, commit);
}

int32_t prism_windows_host_find_drawn_text_id_ascii(
    const prism_windows_host_t *host,
    const char *ascii) {
  if (host == nullptr || ascii == nullptr) {
    return 0;
  }
  for (int32_t i = 0; i < host->last_drawn_count; i++) {
    int32_t id = host->last_drawn_ids[i];
    const prism_windows_shaped_text_t *shaped =
        static_cast<const prism_windows_shaped_text_t *>(
            prism_text_pool_get(&host->text_pool, id));
    if (prism_windows_text_equals_ascii(shaped, ascii)) {
      return id;
    }
  }
  return 0;
}

int prism_windows_host_last_retired_contains(
    const prism_windows_host_t *host,
    int32_t shaped_text_id) {
  if (host == nullptr || shaped_text_id < PRISM_SHAPED_TEXT_ID_MIN) {
    return 0;
  }
  for (int32_t i = 0; i < host->last_ret_count; i++) {
    if (host->last_ret_ids[i] == shaped_text_id) {
      return 1;
    }
  }
  return 0;
}

int prism_windows_host_last_acquired_contains(
    const prism_windows_host_t *host,
    int32_t shaped_text_id) {
  if (host == nullptr || shaped_text_id < PRISM_SHAPED_TEXT_ID_MIN) {
    return 0;
  }
  for (int32_t i = 0; i < host->last_acq_count; i++) {
    if (host->last_acq_ids[i] == shaped_text_id) {
      return 1;
    }
  }
  return 0;
}

int prism_windows_host_get_text_holders(
    const prism_windows_host_t *host,
    int32_t shaped_text_id,
    prism_text_holder_counts_t *out_counts) {
  if (host == nullptr) {
    return 0;
  }
  return prism_text_pool_get_holders(&host->text_pool, shaped_text_id, out_counts);
}

int32_t prism_windows_host_close_window(
    prism_windows_host_t *host,
    prism_session_diagnostics_t *out_diag) {
  if (host == nullptr) {
    return PRISM_ERR_INVALID_ARG;
  }
  int32_t rc = PRISM_OK;
  if (!host->session_destroyed && host->window_handle != PRISM_INVALID_WINDOW_HANDLE) {
    host->session_closed = 1;
    host->session_destroyed = 1;
    rc = prism_bridge_window_destroy(host->window_handle);
    (void)apply_teardown_staged(host);
    if (prism_bridge_window_get_diagnostics(host->window_handle, &host->cached_final_diag) ==
        PRISM_OK) {
      host->has_cached_final_diag = 1;
    }
  }
  if (out_diag != nullptr) {
    if (host->has_cached_final_diag) {
      *out_diag = host->cached_final_diag;
    } else if (host->window_handle != PRISM_INVALID_WINDOW_HANDLE) {
      (void)prism_bridge_window_get_diagnostics(host->window_handle, out_diag);
    }
  }
  host->has_active_timers = 0;
  host->stats.has_active_timers = 0;
  win_reset_focused_editor_tracking(host);
  host->suppress_next_altgr_char = 0;
  host->suppress_next_space_char = 0;
  if (host->a11y != nullptr) {
    prism_windows_a11y_teardown_tree(host->a11y);
  }
  if (host->menu != nullptr) {
    prism_windows_menu_teardown(host->menu);
  }
  if (host->dnd != nullptr) {
    prism_windows_dnd_revoke(host->dnd);
  }
  if (host->hwnd != nullptr) {
    win_kill_run_loop_timers(host, 1);
    if (host->ime_context_disabled) {
      if (host->imm_ops.associate_context_ex != nullptr) {
        (void)host->imm_ops.associate_context_ex(
            host->imm_ops.user_data, host->hwnd, nullptr, IACE_DEFAULT);
      } else {
        (void)ImmAssociateContextEx(host->hwnd, nullptr, IACE_DEFAULT);
      }
      host->ime_context_disabled = 0;
      host->stats.himc_restore_count += 1;
    }
    if (host->os_capture_active) {
      host->in_programmatic_release_capture = 1;
      if (GetCapture() == host->hwnd) {
        (void)ReleaseCapture();
      }
      host->os_capture_active = 0;
      host->in_programmatic_release_capture = 0;
    }
    SetWindowLongPtrW(host->hwnd, GWLP_USERDATA, 0);
    (void)DestroyWindow(host->hwnd);
    host->hwnd = nullptr;
    host->mouse_tracking_active = 0;
    host->stats.hwnd_is_visible = 0;
  } else {
    win_kill_run_loop_timers(host, 1);
  }
  teardown_graphics_device_and_backing(host);
  return rc;
}

size_t prism_windows_host_destroy(
    prism_windows_host_t *host,
    prism_session_diagnostics_t *out_final_diag,
    prism_windows_host_stats_t *out_final_stats) {
  if (host == nullptr) {
    return 0;
  }

  win_unregister_live_host(host);
  for (size_t i = 0; i < host->lifecycle_queue_count; i++) {
    std::free(host->lifecycle_queue[i].title_wide);
    host->lifecycle_queue[i].title_wide = nullptr;
  }
  std::free(host->lifecycle_queue);
  host->lifecycle_queue = nullptr;
  host->lifecycle_queue_count = 0U;
  host->lifecycle_queue_cap = 0U;

  (void)prism_windows_host_close_window(host, out_final_diag);
  (void)prism_windows_host_finish_gpu_flights(host);
  std::free(host->gpu_flights);
  host->gpu_flights = nullptr;
  host->gpu_flight_cap = 0;

  std::free(host->last_acq_ids);
  host->last_acq_ids = nullptr;
  host->last_acq_count = 0;
  host->last_acq_cap = 0;
  std::free(host->last_ret_ids);
  host->last_ret_ids = nullptr;
  host->last_ret_count = 0;
  host->last_ret_cap = 0;
  std::free(host->last_drawn_ids);
  host->last_drawn_ids = nullptr;
  host->last_drawn_count = 0;
  host->last_drawn_cap = 0;
  std::free(host->fallback_clip_utf16);
  host->fallback_clip_utf16 = nullptr;
  host->fallback_clip_len = 0;
  host->fallback_clip_cap = 0;

  if (host->has_staged_commit) {
    (void)prism_text_pool_cancel_candidate(&host->text_pool, &host->staged_commit);
    host->has_staged_commit = 0;
  }
  win_clear_staged_buffer(host);

  if (host->image_pool_initialized) {
    size_t rem_images = prism_image_pool_live_count(&host->image_pool);
    prism_image_pool_clear(&host->image_pool);
    for (size_t i = 0; i < rem_images; i++) {
      InterlockedDecrement(&g_prism_win_image_live);
    }
  }

  if (out_final_stats != nullptr) {
    *out_final_stats = prism_windows_host_get_stats(host);
  }

  if (host->a11y != nullptr) {
    prism_windows_a11y_destroy(host->a11y);
    host->a11y = nullptr;
  }
  if (host->menu != nullptr) {
    prism_windows_menu_destroy(host->menu);
    host->menu = nullptr;
  }
  if (host->dnd != nullptr) {
    prism_windows_dnd_destroy(host->dnd);
    host->dnd = nullptr;
  }

  if (host->image_pool_initialized) {
    (void)prism_image_pool_deinit(&host->image_pool);
    host->image_pool_initialized = 0;
  }

  size_t leaked = prism_text_pool_deinit(&host->text_pool);
  prism_windows_text_engine_deinit(&host->text_engine);

  int32_t should_uninit_com = host->com_initialized;
  std::free(host);
  if (should_uninit_com) {
    CoUninitialize();
  }
  return leaked;
}
