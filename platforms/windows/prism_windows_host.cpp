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
#include <imm.h>
#include <objbase.h>
#include <d2d1_1.h>
#include <d2d1_1helper.h>
#include <d3d11.h>
#include <dxgi1_2.h>
#include <wincodec.h>

#include <cmath>
#include <cstdlib>
#include <cstring>
#include <vector>

static const double kPrismWinWheelPixelsPerNotch = 60.0;

static const wchar_t kPrismWinClassName[] = L"PrismWindowsSpineHostClass";
static ATOM g_prism_wnd_class_atom = 0;
static int32_t g_dpi_awareness_attempted = 0;
static int32_t g_dpi_awareness_enabled = 0;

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
  int32_t last_win32_event_rc;
  int32_t mouse_tracking_active;
  int32_t os_capture_active;
  int32_t in_programmatic_release_capture;
  int32_t in_capture_changed;
  int32_t ime_composing;
  int32_t suppress_next_space_char;
  uint16_t pending_high_surrogate;

  /* Injectable thin IMM32 ops table (default: real imm32.lib) & last CANDIDATEFORM */
  prism_win_imm_ops_t imm_ops;
  prism_win_imm_candidate_record_t last_ime_candidate;

  /* Bounded fallback clipboard buffer (used only if OS OpenClipboard fails all retries) */
  uint16_t *fallback_clip_utf16;
  int32_t fallback_clip_len;
  int32_t fallback_clip_cap;

  /* Direct2D / D3D11 (HW or WARP) / WIC persistent backing surface */
  ID2D1Factory1 *d2d_factory;
  ID3D11Device *d3d_device;
  ID3D11DeviceContext *d3d_context;
  ID2D1Device *d2d_device;
  ID2D1DeviceContext *d2d_dc;
  ID3D11Texture2D *backing_tex;
  ID3D11Texture2D *staging_tex;
  ID2D1Bitmap1 *backing_bitmap;

  IWICImagingFactory *wic_factory;
  IWICBitmap *wic_bitmap;
  ID2D1RenderTarget *wic_rt;

  /* Four-party shared text pool + DirectWrite shaper */
  prism_text_pool_t text_pool;
  prism_windows_text_engine_t text_engine;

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

  /* Telemetry */
  prism_windows_host_stats_t stats;
};

static int32_t win_handle_live_size_or_scale_change(
    prism_windows_host_t *host,
    double new_w,
    double new_h,
    double new_scale);

static void win_sync_post_dispatch_state(prism_windows_host_t *host);
static void win_update_ime_candidate_window(prism_windows_host_t *host);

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

static void win_reset_default_imm_ops(prism_windows_host_t *host) {
  if (host == nullptr) {
    return;
  }
  host->imm_ops.user_data = nullptr;
  host->imm_ops.get_context = win_default_imm_get_context;
  host->imm_ops.release_context = win_default_imm_release_context;
  host->imm_ops.get_composition_string = win_default_imm_get_composition_string;
  host->imm_ops.set_candidate_window = win_default_imm_set_candidate_window;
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
  if (vk >= VK_F1 && vk <= VK_F12) {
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
    if (mmi != nullptr) {
      mmi->ptMinTrackSize.x = 1;
      mmi->ptMinTrackSize.y = 1;
      mmi->ptMaxTrackSize.x = 16384;
      mmi->ptMaxTrackSize.y = 16384;
    }
    return 0;
  }

  prism_windows_host_t *host =
      reinterpret_cast<prism_windows_host_t *>(GetWindowLongPtrW(hwnd, GWLP_USERDATA));
  if (host == nullptr) {
    return DefWindowProcW(hwnd, msg, wparam, lparam);
  }

  switch (msg) {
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
      host->stats.wm_entersizemove_count += 1;
      return 0;

    case WM_EXITSIZEMOVE:
      host->stats.wm_exitsizemove_count += 1;
      return 0;

    case WM_SIZING:
      host->stats.wm_sizing_count += 1;
      return TRUE;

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
      host->last_win32_event_rc = prism_windows_host_dispatch_event(host, &ev);
      return 0;
    }

    case WM_LBUTTONDOWN:
    case WM_RBUTTONDOWN: {
      double scale = (host->scale_factor > 0.0) ? host->scale_factor : 1.0;
      double lx = static_cast<double>(GET_X_LPARAM(lparam)) / scale;
      double ly = static_cast<double>(GET_Y_LPARAM(lparam)) / scale;
      int32_t mods = modifiers_from_win32_wparam(wparam, host->pending_win32_modifiers);
      int32_t btn = (msg == WM_RBUTTONDOWN) ? PRISM_MOUSE_BUTTON_RIGHT : PRISM_MOUSE_BUTTON_LEFT;
      int32_t clicks = (host->pending_win32_click_count > 0) ? host->pending_win32_click_count : 1;
      prism_host_event_t ev = prism_event_pointer_down(0, lx, ly, btn, clicks, mods);
      host->stats.win32_mouse_events_handled += 1;
      host->last_win32_event_rc = prism_windows_host_dispatch_event(host, &ev);
      return 0;
    }

    case WM_LBUTTONUP:
    case WM_RBUTTONUP: {
      double scale = (host->scale_factor > 0.0) ? host->scale_factor : 1.0;
      double lx = static_cast<double>(GET_X_LPARAM(lparam)) / scale;
      double ly = static_cast<double>(GET_Y_LPARAM(lparam)) / scale;
      int32_t mods = modifiers_from_win32_wparam(wparam, host->pending_win32_modifiers);
      int32_t btn = (msg == WM_RBUTTONUP) ? PRISM_MOUSE_BUTTON_RIGHT : PRISM_MOUSE_BUTTON_LEFT;
      int32_t clicks = (host->pending_win32_click_count > 0) ? host->pending_win32_click_count : 1;
      prism_host_event_t ev = prism_event_pointer_up(0, lx, ly, btn, clicks, mods);
      host->stats.win32_mouse_events_handled += 1;
      host->last_win32_event_rc = prism_windows_host_dispatch_event(host, &ev);
      return 0;
    }

    case WM_MOUSELEAVE: {
      host->mouse_tracking_active = 0;
      host->stats.wm_mouseleave_count += 1;
      prism_host_event_t ev = prism_event_pointer_leave_viewport(0);
      host->stats.win32_mouse_events_handled += 1;
      host->last_win32_event_rc = prism_windows_host_dispatch_event(host, &ev);
      return 0;
    }

    case WM_CAPTURECHANGED: {
      host->stats.wm_capturechanged_count += 1;
      if (reinterpret_cast<HWND>(lparam) != hwnd && !host->in_programmatic_release_capture) {
        int32_t ptr_id = (host->stats.captured_pointer_id >= 0)
                             ? host->stats.captured_pointer_id
                             : 0;
        int32_t had_capture = (host->os_capture_active || host->stats.has_pointer_capture) ? 1 : 0;
        host->os_capture_active = 0;
        if (had_capture && !host->session_closed && !host->session_destroyed &&
            host->window_handle != PRISM_INVALID_WINDOW_HANDLE) {
          host->in_capture_changed = 1;
          prism_host_event_t ev = prism_event_pointer_cancel(ptr_id);
          host->last_win32_event_rc = prism_windows_host_dispatch_event(host, &ev);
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
      host->last_win32_event_rc = prism_windows_host_dispatch_event(host, &ev);
      return 0;
    }

    case WM_KEYDOWN:
    case WM_SYSKEYDOWN:
    case WM_KEYUP:
    case WM_SYSKEYUP: {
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
      } else if (wparam == VK_SPACE &&
                 (mods & (PRISM_MODIFIER_CTRL | PRISM_MODIFIER_ALT | PRISM_MODIFIER_META)) == 0) {
        host->suppress_next_space_char = 1;
      } else if (wparam != VK_SPACE) {
        host->suppress_next_space_char = 0;
      }
      prism_host_event_t ev = prism_event_key(key_kind, tag, arg, mods, nullptr, 0);
      host->stats.wm_key_events_handled += 1;
      host->last_win32_event_rc = prism_windows_host_dispatch_event(host, &ev);
      return 0;
    }

    case WM_CHAR: {
      uint16_t u16 = static_cast<uint16_t>(wparam & 0xFFFFU);
      int32_t mods = win_query_key_modifiers(host);
      host->stats.wm_char_events_handled += 1;
      /* Ignore ASCII control codes (e.g. Ctrl+C=0x03, Ctrl+H=0x08, Tab/Enter/Esc) & shortcut chords. */
      if ((mods & (PRISM_MODIFIER_CTRL | PRISM_MODIFIER_META)) != 0 ||
          u16 < 0x0020U || u16 == 0x007FU) {
        host->pending_high_surrogate = 0;
        host->last_win32_event_rc = PRISM_OK;
        return 0;
      }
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
          prism_host_event_t ev = prism_event_key(
              PRISM_KEY_KIND_DOWN, PRISM_KEY_CODE_CHAR, cp, mods, pair, 2);
          host->last_win32_event_rc = prism_windows_host_dispatch_event(host, &ev);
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
      prism_host_event_t ev = prism_event_key(
          PRISM_KEY_KIND_DOWN,
          PRISM_KEY_CODE_CHAR,
          static_cast<int32_t>(u16),
          mods,
          &u16,
          1);
      host->last_win32_event_rc = prism_windows_host_dispatch_event(host, &ev);
      return 0;
    }

    case WM_IME_STARTCOMPOSITION: {
      host->ime_composing = 1;
      host->stats.wm_ime_events_handled += 1;
      win_update_ime_candidate_window(host);
      host->last_win32_event_rc = PRISM_OK;
      return 0;
    }

    case WM_IME_COMPOSITION: {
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
        rc = prism_windows_host_dispatch_event(host, &ev);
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
          rc = prism_windows_host_dispatch_event(host, &ev);
        } else {
          host->ime_composing = 0;
          prism_host_event_t ev = prism_event_ime_cancel_composition();
          rc = prism_windows_host_dispatch_event(host, &ev);
        }
      } else if (rc == PRISM_OK && lparam == 0) {
        host->ime_composing = 0;
        prism_host_event_t ev = prism_event_ime_cancel_composition();
        rc = prism_windows_host_dispatch_event(host, &ev);
      }

      host->last_win32_event_rc = rc;
      return 0;
    }

    case WM_IME_ENDCOMPOSITION: {
      host->ime_composing = 0;
      host->stats.wm_ime_events_handled += 1;
      int32_t rc = PRISM_OK;
      if (!host->session_closed && !host->session_destroyed &&
          host->window_handle != PRISM_INVALID_WINDOW_HANDLE) {
        prism_interaction_state_t ist;
        std::memset(&ist, 0, sizeof(ist));
        if (prism_bridge_window_query_interaction_state(host->window_handle, &ist) == PRISM_OK &&
            ist.has_marked_text) {
          prism_host_event_t ev = prism_event_ime_cancel_composition();
          rc = prism_windows_host_dispatch_event(host, &ev);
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
  wc.style = CS_HREDRAW | CS_VREDRAW;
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

static HWND create_headless_hwnd(prism_windows_host_t *host, int32_t phys_w, int32_t phys_h) {
  if (ensure_win32_window_class() != PRISM_OK) {
    return nullptr;
  }
  RECT r = {0, 0, phys_w, phys_h};
  DWORD style = WS_OVERLAPPEDWINDOW;
  (void)AdjustWindowRectEx(&r, style, FALSE, 0);
  int win_w = static_cast<int>(r.right - r.left);
  int win_h = static_cast<int>(r.bottom - r.top);
  if (win_w < 1) win_w = 1;
  if (win_h < 1) win_h = 1;

  /* Created hidden/offscreen (no WS_VISIBLE, no ShowWindow, no blocking message loop). */
  host->in_programmatic_resize = 1;
  HWND hwnd = CreateWindowExW(
      0,
      kPrismWinClassName,
      L"Prism Headless Host",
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
  return hwnd;
}

/* ---- Direct3D11 (HW / WARP) + Direct2D 1.1 + WIC backing surface ---- */

static ID2D1RenderTarget *active_render_target(prism_windows_host_t *host) {
  if (host->d2d_dc != nullptr) {
    return host->d2d_dc;
  }
  return host->wic_rt;
}

static void teardown_graphics_device_and_backing(prism_windows_host_t *host) {
  if (host == nullptr) {
    return;
  }
  if (host->d2d_dc != nullptr) {
    host->d2d_dc->SetTarget(nullptr);
  }
  win_safe_release(host->backing_bitmap);
  win_safe_release(host->staging_tex);
  win_safe_release(host->backing_tex);
  win_safe_release(host->d2d_dc);
  win_safe_release(host->d2d_device);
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

      host->d3d_device = dev;
      host->d3d_context = ctx;
      host->d2d_device = d2d_dev;
      host->d2d_dc = d2d_dc;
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
        D2D1_BITMAP_OPTIONS_TARGET | D2D1_BITMAP_OPTIONS_CANNOT_DRAW,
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

    host->backing_tex = new_tex;
    host->staging_tex = new_staging;
    host->backing_bitmap = new_bitmap;
    host->d2d_dc->SetTarget(host->backing_bitmap);
    host->d2d_dc->SetDpi(dpi, dpi);
    host->d2d_dc->SetTextAntialiasMode(D2D1_TEXT_ANTIALIAS_MODE_GRAYSCALE);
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

static bool rounded_rect_is_uniform(const prism_rounded_rect_t *rr) {
  const double rx = rr->radii.top_left.x;
  const double ry = rr->radii.top_left.y;
  return rr->radii.top_right.x == rx && rr->radii.top_right.y == ry &&
         rr->radii.bottom_right.x == rx && rr->radii.bottom_right.y == ry &&
         rr->radii.bottom_left.x == rx && rr->radii.bottom_left.y == ry;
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
  double half_w = w * 0.5;
  double half_h = h * 0.5;

  if (rounded_rect_is_uniform(rr)) {
    double rx = std::fmin(std::fmax(rr->radii.top_left.x, 0.0), half_w);
    double ry = std::fmin(std::fmax(rr->radii.top_left.y, 0.0), half_h);
    ID2D1RoundedRectangleGeometry *geom = nullptr;
    HRESULT hr = factory->CreateRoundedRectangleGeometry(
        D2D1::RoundedRect(
            D2D1::RectF(
                static_cast<FLOAT>(x),
                static_cast<FLOAT>(y),
                static_cast<FLOAT>(x + w),
                static_cast<FLOAT>(y + h)),
            static_cast<FLOAT>(rx),
            static_cast<FLOAT>(ry)),
        &geom);
    return SUCCEEDED(hr) ? geom : nullptr;
  }

  double tlx = std::fmin(std::fmax(rr->radii.top_left.x, 0.0), half_w);
  double tly = std::fmin(std::fmax(rr->radii.top_left.y, 0.0), half_h);
  double trx = std::fmin(std::fmax(rr->radii.top_right.x, 0.0), half_w);
  double try_ = std::fmin(std::fmax(rr->radii.top_right.y, 0.0), half_h);
  double brx = std::fmin(std::fmax(rr->radii.bottom_right.x, 0.0), half_w);
  double bry = std::fmin(std::fmax(rr->radii.bottom_right.y, 0.0), half_h);
  double blx = std::fmin(std::fmax(rr->radii.bottom_left.x, 0.0), half_w);
  double bly = std::fmin(std::fmax(rr->radii.bottom_left.y, 0.0), half_h);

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
  if (trx > 0.0 || try_ > 0.0) {
    sink->AddBezier(D2D1::BezierSegment(
        D2D1::Point2F(static_cast<FLOAT>(x + w - trx * (1.0 - k)), static_cast<FLOAT>(y)),
        D2D1::Point2F(static_cast<FLOAT>(x + w), static_cast<FLOAT>(y + try_ * (1.0 - k))),
        D2D1::Point2F(static_cast<FLOAT>(x + w), static_cast<FLOAT>(y + try_))));
  }
  sink->AddLine(D2D1::Point2F(static_cast<FLOAT>(x + w), static_cast<FLOAT>(y + h - bry)));
  if (brx > 0.0 || bry > 0.0) {
    sink->AddBezier(D2D1::BezierSegment(
        D2D1::Point2F(static_cast<FLOAT>(x + w), static_cast<FLOAT>(y + h - bry * (1.0 - k))),
        D2D1::Point2F(static_cast<FLOAT>(x + w - brx * (1.0 - k)), static_cast<FLOAT>(y + h)),
        D2D1::Point2F(static_cast<FLOAT>(x + w - brx), static_cast<FLOAT>(y + h))));
  }
  sink->AddLine(D2D1::Point2F(static_cast<FLOAT>(x + blx), static_cast<FLOAT>(y + h)));
  if (blx > 0.0 || bly > 0.0) {
    sink->AddBezier(D2D1::BezierSegment(
        D2D1::Point2F(static_cast<FLOAT>(x + blx * (1.0 - k)), static_cast<FLOAT>(y + h)),
        D2D1::Point2F(static_cast<FLOAT>(x), static_cast<FLOAT>(y + h - bly * (1.0 - k))),
        D2D1::Point2F(static_cast<FLOAT>(x), static_cast<FLOAT>(y + h - bly))));
  }
  sink->AddLine(D2D1::Point2F(static_cast<FLOAT>(x), static_cast<FLOAT>(y + tly)));
  if (tlx > 0.0 || tly > 0.0) {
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

static void push_host_layer(
    prism_windows_host_t *host,
    ID2D1RenderTarget *rt,
    const D2D1_RECT_F &bounds,
    ID2D1Geometry *mask_geom,
    D2D1_ANTIALIAS_MODE mask_aa,
    FLOAT opacity,
    D2D1_LAYER_OPTIONS1 opts1) {
  if (host->d2d_dc != nullptr) {
    D2D1_LAYER_PARAMETERS1 lp = D2D1::LayerParameters1(
        bounds,
        mask_geom,
        mask_aa,
        D2D1::IdentityMatrix(),
        opacity,
        nullptr,
        opts1);
    host->d2d_dc->PushLayer(lp, nullptr);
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

  ID2D1SolidColorBrush *bg_brush = nullptr;
  hr = rt->CreateSolidColorBrush(
      D2D1::ColorF(
          static_cast<FLOAT>(host->bg_r) / 255.0f,
          static_cast<FLOAT>(host->bg_g) / 255.0f,
          static_cast<FLOAT>(host->bg_b) / 255.0f,
          static_cast<FLOAT>(host->bg_a) / 255.0f),
      &bg_brush);
  if (FAILED(hr) || bg_brush == nullptr) {
    win_safe_release(union_geom);
    if (hr == D2DERR_RECREATE_TARGET || hr == DXGI_ERROR_DEVICE_REMOVED ||
        hr == DXGI_ERROR_DEVICE_RESET) {
      host->last_device_hr = hr;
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

  rt->BeginDraw();
  rt->SetTransform(D2D1::Matrix3x2F::Identity());
  rt->SetAntialiasMode(D2D1_ANTIALIAS_MODE_PER_PRIMITIVE);

  /*
   * D-06 / N-03: NEVER call ID2D1RenderTarget::Clear() in incremental frames
   * because Clear() ignores PushLayer and clip regions. Instead, clip ONCE to
   * the non-overlapping WINDING union geometry group and fill ONLY union_geom
   * with bg_brush before replaying RenderOps ONCE in topological order.
   */
  if (host->bg_a < 255 && host->d2d_dc != nullptr) {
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
  } else {
    push_host_layer(
        host,
        rt,
        union_bounds,
        union_geom,
        D2D1_ANTIALIAS_MODE_ALIASED,
        1.0f,
        D2D1_LAYER_OPTIONS1_NONE);
    rt->SetAntialiasMode(D2D1_ANTIALIAS_MODE_ALIASED);
    rt->FillGeometry(union_geom, bg_brush);
    rt->SetAntialiasMode(D2D1_ANTIALIAS_MODE_PER_PRIMITIVE);
  }

  int32_t raster_rc = PRISM_OK;
  std::vector<D2D1_MATRIX_3X2_F> transform_stack;
  std::vector<prism_win_clip_kind> clip_stack;
  int32_t opacity_depth = 0;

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
          rt->GetTransform(&prev);
          transform_stack.push_back(prev);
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
          rt->SetTransform(combined);
          break;
        }

        case PRISM_LOCUS_OP_POP_TRANSFORM:
          if (!transform_stack.empty()) {
            D2D1_MATRIX_3X2_F prev = transform_stack.back();
            transform_stack.pop_back();
            rt->SetTransform(prev);
          }
          break;

        case PRISM_LOCUS_OP_PUSH_CLIP_RECT:
          rt->PushAxisAlignedClip(
              D2D1::RectF(
                  static_cast<FLOAT>(op.rect.x),
                  static_cast<FLOAT>(op.rect.y),
                  static_cast<FLOAT>(op.rect.x + op.rect.width),
                  static_cast<FLOAT>(op.rect.y + op.rect.height)),
              D2D1_ANTIALIAS_MODE_PER_PRIMITIVE);
          clip_stack.push_back(PRISM_WIN_CLIP_AXIS_ALIGNED);
          break;

        case PRISM_LOCUS_OP_PUSH_CLIP_ROUNDED_RECT: {
          ID2D1Geometry *rr_geom = create_rounded_rect_geometry(host->d2d_factory, &op.rounded_rect);
          if (rr_geom != nullptr) {
            D2D1_RECT_F cb = D2D1::RectF(
                static_cast<FLOAT>(op.rounded_rect.rect.x),
                static_cast<FLOAT>(op.rounded_rect.rect.y),
                static_cast<FLOAT>(op.rounded_rect.rect.x + op.rounded_rect.rect.width),
                static_cast<FLOAT>(op.rounded_rect.rect.y + op.rounded_rect.rect.height));
            push_host_layer(
                host,
                rt,
                cb,
                rr_geom,
                D2D1_ANTIALIAS_MODE_PER_PRIMITIVE,
                1.0f,
                D2D1_LAYER_OPTIONS1_NONE);
            win_safe_release(rr_geom);
            clip_stack.push_back(PRISM_WIN_CLIP_LAYER);
          } else {
            clip_stack.push_back(PRISM_WIN_CLIP_NONE);
          }
          break;
        }

        case PRISM_LOCUS_OP_PUSH_CLIP_PATH:
          clip_stack.push_back(PRISM_WIN_CLIP_NONE);
          break;

        case PRISM_LOCUS_OP_POP_CLIP:
          if (!clip_stack.empty()) {
            prism_win_clip_kind k = clip_stack.back();
            clip_stack.pop_back();
            if (k == PRISM_WIN_CLIP_AXIS_ALIGNED) {
              rt->PopAxisAlignedClip();
            } else if (k == PRISM_WIN_CLIP_LAYER) {
              rt->PopLayer();
            }
          }
          break;

        case PRISM_LOCUS_OP_PUSH_OPACITY_LAYER: {
          D2D1_RECT_F ob = (op.rect.width > 0.0 && op.rect.height > 0.0)
                               ? D2D1::RectF(
                                     static_cast<FLOAT>(op.rect.x),
                                     static_cast<FLOAT>(op.rect.y),
                                     static_cast<FLOAT>(op.rect.x + op.rect.width),
                                     static_cast<FLOAT>(op.rect.y + op.rect.height))
                               : D2D1::InfiniteRect();
          push_host_layer(
              host,
              rt,
              ob,
              nullptr,
              D2D1_ANTIALIAS_MODE_PER_PRIMITIVE,
              static_cast<FLOAT>(op.opacity),
              D2D1_LAYER_OPTIONS1_NONE);
          opacity_depth += 1;
          break;
        }

        case PRISM_LOCUS_OP_POP_OPACITY_LAYER:
          if (opacity_depth > 0) {
            rt->PopLayer();
            opacity_depth -= 1;
          }
          break;

        case PRISM_LOCUS_OP_DRAW_RECT_FILL:
          if (op.paint_kind == PRISM_PAINT_SOLID) {
            ID2D1SolidColorBrush *brush = nullptr;
            if (SUCCEEDED(rt->CreateSolidColorBrush(
                    D2D1::ColorF(
                        static_cast<FLOAT>(op.color.r),
                        static_cast<FLOAT>(op.color.g),
                        static_cast<FLOAT>(op.color.b),
                        static_cast<FLOAT>(op.color.a)),
                    &brush)) &&
                brush != nullptr) {
              /*
               * D-06: Use D2D1_ANTIALIAS_MODE_ALIASED for pixel-snapped axis-aligned
               * solid rectangles so adjacent fractional-DPI boxes (e.g. 50.5px @ 1.25x)
               * never produce 1px antialiased subpixel background seams.
               */
              D2D1_MATRIX_3X2_F cur_xf;
              rt->GetTransform(&cur_xf);
              bool axis_aligned = (cur_xf._12 == 0.0f && cur_xf._21 == 0.0f);
              D2D1_ANTIALIAS_MODE prev_aa = rt->GetAntialiasMode();
              if (axis_aligned) {
                rt->SetAntialiasMode(D2D1_ANTIALIAS_MODE_ALIASED);
              }
              rt->FillRectangle(
                  D2D1::RectF(
                      static_cast<FLOAT>(op.rect.x),
                      static_cast<FLOAT>(op.rect.y),
                      static_cast<FLOAT>(op.rect.x + op.rect.width),
                      static_cast<FLOAT>(op.rect.y + op.rect.height)),
                  brush);
              if (axis_aligned) {
                rt->SetAntialiasMode(prev_aa);
              }
              win_safe_release(brush);
            }
          }
          break;

        case PRISM_LOCUS_OP_DRAW_RECT_STROKE:
          if (op.paint_kind == PRISM_PAINT_SOLID && op.stroke_width > 0.0) {
            ID2D1SolidColorBrush *brush = nullptr;
            if (SUCCEEDED(rt->CreateSolidColorBrush(
                    D2D1::ColorF(
                        static_cast<FLOAT>(op.color.r),
                        static_cast<FLOAT>(op.color.g),
                        static_cast<FLOAT>(op.color.b),
                        static_cast<FLOAT>(op.color.a)),
                    &brush)) &&
                brush != nullptr) {
              ID2D1StrokeStyle *style = create_stroke_style(host->d2d_factory, &op);
              rt->DrawRectangle(
                  D2D1::RectF(
                      static_cast<FLOAT>(op.rect.x),
                      static_cast<FLOAT>(op.rect.y),
                      static_cast<FLOAT>(op.rect.x + op.rect.width),
                      static_cast<FLOAT>(op.rect.y + op.rect.height)),
                  brush,
                  static_cast<FLOAT>(op.stroke_width),
                  style);
              win_safe_release(style);
              win_safe_release(brush);
            }
          }
          break;

        case PRISM_LOCUS_OP_DRAW_ROUNDED_RECT_FILL:
          if (op.paint_kind == PRISM_PAINT_SOLID) {
            ID2D1SolidColorBrush *brush = nullptr;
            if (SUCCEEDED(rt->CreateSolidColorBrush(
                    D2D1::ColorF(
                        static_cast<FLOAT>(op.color.r),
                        static_cast<FLOAT>(op.color.g),
                        static_cast<FLOAT>(op.color.b),
                        static_cast<FLOAT>(op.color.a)),
                    &brush)) &&
                brush != nullptr) {
              if (rounded_rect_is_uniform(&op.rounded_rect)) {
                double hw = op.rounded_rect.rect.width * 0.5;
                double hh = op.rounded_rect.rect.height * 0.5;
                double rx = std::fmin(std::fmax(op.rounded_rect.radii.top_left.x, 0.0), hw);
                double ry = std::fmin(std::fmax(op.rounded_rect.radii.top_left.y, 0.0), hh);
                rt->FillRoundedRectangle(
                    D2D1::RoundedRect(
                        D2D1::RectF(
                            static_cast<FLOAT>(op.rounded_rect.rect.x),
                            static_cast<FLOAT>(op.rounded_rect.rect.y),
                            static_cast<FLOAT>(op.rounded_rect.rect.x + op.rounded_rect.rect.width),
                            static_cast<FLOAT>(op.rounded_rect.rect.y + op.rounded_rect.rect.height)),
                        static_cast<FLOAT>(rx),
                        static_cast<FLOAT>(ry)),
                    brush);
              } else {
                ID2D1Geometry *geom = create_rounded_rect_geometry(host->d2d_factory, &op.rounded_rect);
                if (geom != nullptr) {
                  rt->FillGeometry(geom, brush);
                  win_safe_release(geom);
                }
              }
              win_safe_release(brush);
            }
          }
          break;

        case PRISM_LOCUS_OP_DRAW_ROUNDED_RECT_STROKE:
          if (op.paint_kind == PRISM_PAINT_SOLID && op.stroke_width > 0.0) {
            ID2D1SolidColorBrush *brush = nullptr;
            if (SUCCEEDED(rt->CreateSolidColorBrush(
                    D2D1::ColorF(
                        static_cast<FLOAT>(op.color.r),
                        static_cast<FLOAT>(op.color.g),
                        static_cast<FLOAT>(op.color.b),
                        static_cast<FLOAT>(op.color.a)),
                    &brush)) &&
                brush != nullptr) {
              ID2D1StrokeStyle *style = create_stroke_style(host->d2d_factory, &op);
              if (rounded_rect_is_uniform(&op.rounded_rect)) {
                double hw = op.rounded_rect.rect.width * 0.5;
                double hh = op.rounded_rect.rect.height * 0.5;
                double rx = std::fmin(std::fmax(op.rounded_rect.radii.top_left.x, 0.0), hw);
                double ry = std::fmin(std::fmax(op.rounded_rect.radii.top_left.y, 0.0), hh);
                rt->DrawRoundedRectangle(
                    D2D1::RoundedRect(
                        D2D1::RectF(
                            static_cast<FLOAT>(op.rounded_rect.rect.x),
                            static_cast<FLOAT>(op.rounded_rect.rect.y),
                            static_cast<FLOAT>(op.rounded_rect.rect.x + op.rounded_rect.rect.width),
                            static_cast<FLOAT>(op.rounded_rect.rect.y + op.rounded_rect.rect.height)),
                        static_cast<FLOAT>(rx),
                        static_cast<FLOAT>(ry)),
                    brush,
                    static_cast<FLOAT>(op.stroke_width),
                    style);
              } else {
                ID2D1Geometry *geom = create_rounded_rect_geometry(host->d2d_factory, &op.rounded_rect);
                if (geom != nullptr) {
                  rt->DrawGeometry(geom, brush, static_cast<FLOAT>(op.stroke_width), style);
                  win_safe_release(geom);
                }
              }
              win_safe_release(style);
              win_safe_release(brush);
            }
          }
          break;

        case PRISM_LOCUS_OP_DRAW_BOX_SHADOW:
          if (!op.shadow_inset && op.color.a > 0.0) {
            prism_rounded_rect_t shifted = op.rounded_rect;
            shifted.rect.x += op.shadow_offset.x - op.shadow_spread_radius;
            shifted.rect.y += op.shadow_offset.y - op.shadow_spread_radius;
            shifted.rect.width += op.shadow_spread_radius * 2.0;
            shifted.rect.height += op.shadow_spread_radius * 2.0;
            ID2D1Geometry *geom = create_rounded_rect_geometry(host->d2d_factory, &shifted);
            if (geom != nullptr) {
              ID2D1SolidColorBrush *brush = nullptr;
              if (SUCCEEDED(rt->CreateSolidColorBrush(
                      D2D1::ColorF(
                          static_cast<FLOAT>(op.color.r),
                          static_cast<FLOAT>(op.color.g),
                          static_cast<FLOAT>(op.color.b),
                          static_cast<FLOAT>(op.color.a)),
                      &brush)) &&
                  brush != nullptr) {
                rt->FillGeometry(geom, brush);
                win_safe_release(brush);
              }
              win_safe_release(geom);
            }
          }
          break;

        case PRISM_LOCUS_OP_DRAW_TEXT_RUN: {
          int32_t trc = prism_windows_text_draw(&host->text_engine, rt, &op);
          if (trc != PRISM_OK && raster_rc == PRISM_OK) {
            raster_rc = trc;
          }
          break;
        }

        default:
          break;
      }
    }
  }

  /* Unwind any unbalanced inner stacks defensively before closing the union layer. */
  while (!clip_stack.empty()) {
    prism_win_clip_kind k = clip_stack.back();
    clip_stack.pop_back();
    if (k == PRISM_WIN_CLIP_AXIS_ALIGNED) {
      rt->PopAxisAlignedClip();
    } else if (k == PRISM_WIN_CLIP_LAYER) {
      rt->PopLayer();
    }
  }
  while (opacity_depth > 0) {
    rt->PopLayer();
    opacity_depth -= 1;
  }

  rt->PopLayer(); /* Pop the single non-overlapping union clip layer */
  HRESULT end_hr = rt->EndDraw();

  win_safe_release(bg_brush);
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

static void win_sync_post_dispatch_state(prism_windows_host_t *host) {
  if (host == nullptr || host->session_closed || host->session_destroyed ||
      host->window_handle == PRISM_INVALID_WINDOW_HANDLE) {
    return;
  }
  prism_interaction_state_t ist;
  std::memset(&ist, 0, sizeof(ist));
  if (prism_bridge_window_query_interaction_state(host->window_handle, &ist) != PRISM_OK) {
    return;
  }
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
  if (host->ime_composing || ist.has_marked_text) {
    win_update_ime_candidate_window_with_state(host, &ist);
  }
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
  int32_t brc = allocate_backing_surface(host, new_w, new_h, new_scale);
  if (brc != PRISM_OK) {
    host->in_programmatic_resize = 0;
    return brc;
  }

  prism_host_event_t ev = prism_event_resize(new_w, new_h, new_scale);
  int32_t rc = prism_bridge_window_dispatch_event(host->window_handle, &ev);
  if (rc == PRISM_OK && !host->defer_frame_commit) {
    rc = prism_windows_host_commit_pending_frame(host);
  }
  host->in_programmatic_resize = 0;
  if (rc == PRISM_OK) {
    win_sync_post_dispatch_state(host);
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
  cfg.logical_width = 400.0;
  cfg.logical_height = 300.0;
  cfg.scale_factor = 1.0;
  cfg.requested_backend = PRISM_WINDOWS_BACKEND_AUTO;
  cfg.bg_r = 255;
  cfg.bg_g = 255;
  cfg.bg_b = 255;
  cfg.bg_a = 255;
  return cfg;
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

  if (prism_text_pool_init(
          &host->text_pool, 1, prism_windows_text_destroy_callback, &host->text_engine) != PRISM_OK) {
    prism_windows_host_destroy(host, nullptr, nullptr);
    return nullptr;
  }
  if (prism_windows_text_engine_init(&host->text_engine, &host->text_pool) != PRISM_OK) {
    prism_windows_host_destroy(host, nullptr, nullptr);
    return nullptr;
  }
  if (init_graphics_device(host) != PRISM_OK) {
    prism_windows_host_destroy(host, nullptr, nullptr);
    return nullptr;
  }
  if (allocate_backing_surface(
          host, config->logical_width, config->logical_height, config->scale_factor) != PRISM_OK) {
    prism_windows_host_destroy(host, nullptr, nullptr);
    return nullptr;
  }

  host->hwnd = create_headless_hwnd(host, host->phys_width, host->phys_height);
  if (host->hwnd == nullptr) {
    prism_windows_host_destroy(host, nullptr, nullptr);
    return nullptr;
  }
  host->stats.hwnd_created = 1;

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
        config->logical_width, config->logical_height, config->scale_factor, &cbs, &handle);
  } else if (config->app_kind == PRISM_APP_KIND_CUSTOM) {
    create_rc = prism_bridge_window_create_app(
        config->logical_width, config->logical_height, config->scale_factor, &cbs, &handle);
  } else {
    create_rc = prism_bridge_window_create(
        config->app_kind,
        config->logical_width,
        config->logical_height,
        config->scale_factor,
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

  int32_t render_rc = prism_bridge_window_render_frame(host->window_handle);
  if (render_rc != PRISM_OK) {
    return render_rc;
  }

  int32_t commit_rc = prism_windows_host_commit_pending_frame(host);
  if (commit_rc != PRISM_OK) {
    return commit_rc;
  }

  host->stats.device_recovery_count += 1;
  prism_windows_a11y_flush_notifications(host->a11y);
  prism_windows_menu_flush(host->menu);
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
  int32_t rc = prism_bridge_window_render_frame(host->window_handle);
  if (rc == PRISM_OK && !host->defer_frame_commit) {
    rc = prism_windows_host_commit_pending_frame(host);
  }
  if (rc == PRISM_OK) {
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
    host->stats.device_recovery_count += 1;
  }

  int32_t rc = prism_bridge_window_dispatch_event(host->window_handle, event);
  if (rc == PRISM_OK && event->tag == PRISM_EVENT_TAG_CLOSE) {
    host->session_closed = 1;
    host->session_destroyed = 1;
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
    win_sync_post_dispatch_state(host);
    prism_windows_a11y_flush_notifications(host->a11y);
    prism_windows_menu_flush(host->menu);
  }
  return rc;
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
  UINT msg = (button == PRISM_MOUSE_BUTTON_RIGHT) ? WM_RBUTTONDOWN : WM_LBUTTONDOWN;
  WPARAM wp = win32_wparam_from_modifiers(modifiers) |
              ((button == PRISM_MOUSE_BUTTON_RIGHT) ? MK_RBUTTON : MK_LBUTTON);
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
  UINT msg = (button == PRISM_MOUSE_BUTTON_RIGHT) ? WM_RBUTTONUP : WM_LBUTTONUP;
  WPARAM wp = win32_wparam_from_modifiers(modifiers);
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
  return st;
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

  size_t leaked = prism_text_pool_deinit(&host->text_pool);
  prism_windows_text_engine_deinit(&host->text_engine);

  int32_t should_uninit_com = host->com_initialized;
  std::free(host);
  if (should_uninit_com) {
    CoUninitialize();
  }
  return leaked;
}
