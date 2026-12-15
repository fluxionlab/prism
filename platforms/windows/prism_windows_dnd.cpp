#include "prism_windows_dnd.h"
#include "prism_windows_a11y.h"

#ifdef _WIN32

#include <shellapi.h>

#include <cmath>
#include <cstdlib>
#include <cstring>
#include <new>
#include <utility>
#include <vector>

static volatile LONG g_prism_windows_drop_target_live = 0;

struct prism_win_drag_payload {
  int32_t data_kind;
  std::vector<uint16_t> text_utf16;
  std::vector<std::vector<uint16_t>> paths_utf16;

  void clear(void) {
    data_kind = PRISM_DRAG_DATA_NONE;
    text_utf16.clear();
    paths_utf16.clear();
  }
};

class PrismWinDropTarget;

struct prism_windows_dnd {
  prism_windows_host_t *host;
  PrismWinDropTarget *drop_target;
  HWND registered_hwnd;
  int32_t ole_initialized;
  int32_t registered_with_ole;
  int32_t ole_init_hr;
  int32_t ole_register_hr;
  int32_t ole_revoke_hr;
  int32_t drag_enter_count;
  int32_t drag_over_count;
  int32_t drag_leave_count;
  int32_t drop_count;
  prism_win_drag_payload cached_payload;
};

static int32_t modifiers_from_ole_key_state(DWORD grf_key_state) {
  int32_t mods = 0;
  if ((grf_key_state & MK_SHIFT) != 0) mods |= PRISM_MODIFIER_SHIFT;
  if ((grf_key_state & MK_CONTROL) != 0) mods |= PRISM_MODIFIER_CTRL;
  if ((grf_key_state & MK_ALT) != 0) mods |= PRISM_MODIFIER_ALT;
  return mods;
}

static int32_t prism_effects_from_ole(DWORD ole_eff) {
  int32_t mask = 0;
  if ((ole_eff & DROPEFFECT_COPY) != 0) mask |= PRISM_DROP_EFFECT_COPY;
  if ((ole_eff & DROPEFFECT_MOVE) != 0) mask |= PRISM_DROP_EFFECT_MOVE;
  if ((ole_eff & DROPEFFECT_LINK) != 0) mask |= PRISM_DROP_EFFECT_LINK;
  return mask;
}

static DWORD ole_effect_from_prism(int32_t prism_eff) {
  switch (prism_eff) {
    case PRISM_DROP_EFFECT_COPY:
      return DROPEFFECT_COPY;
    case PRISM_DROP_EFFECT_MOVE:
      return DROPEFFECT_MOVE;
    case PRISM_DROP_EFFECT_LINK:
      return DROPEFFECT_LINK;
    case PRISM_DROP_EFFECT_NONE:
    default:
      return DROPEFFECT_NONE;
  }
}

static void extract_payload_from_data_object(
    IDataObject *data_obj,
    prism_win_drag_payload *out) {
  if (out == nullptr) {
    return;
  }
  out->clear();
  if (data_obj == nullptr) {
    return;
  }

  /* 1. Extract CF_HDROP local file path list via DragQueryFileW + ReleaseStgMedium. */
  FORMATETC fe_hdrop = {};
  fe_hdrop.cfFormat = CF_HDROP;
  fe_hdrop.ptd = nullptr;
  fe_hdrop.dwAspect = DVASPECT_CONTENT;
  fe_hdrop.lindex = -1;
  fe_hdrop.tymed = TYMED_HGLOBAL;

  STGMEDIUM med_hdrop = {};
  if (SUCCEEDED(data_obj->GetData(&fe_hdrop, &med_hdrop))) {
    if (med_hdrop.tymed == TYMED_HGLOBAL && med_hdrop.hGlobal != nullptr) {
      HDROP hdrop = reinterpret_cast<HDROP>(med_hdrop.hGlobal);
      UINT file_count = DragQueryFileW(hdrop, 0xFFFFFFFFU, nullptr, 0);
      if (file_count > static_cast<UINT>(PRISM_HOST_EVENT_MAX_DRAG_PATHS)) {
        file_count = static_cast<UINT>(PRISM_HOST_EVENT_MAX_DRAG_PATHS);
      }
      for (UINT i = 0; i < file_count; i++) {
        UINT char_len = DragQueryFileW(hdrop, i, nullptr, 0);
        if (char_len == 0 || char_len > static_cast<UINT>(PRISM_HOST_EVENT_MAX_UTF16_LEN)) {
          continue;
        }
        std::vector<uint16_t> buf(static_cast<size_t>(char_len) + 1U, 0);
        static_assert(sizeof(wchar_t) == sizeof(uint16_t), "Windows wchar_t must be UTF-16");
        UINT copied = DragQueryFileW(
            hdrop,
            i,
            reinterpret_cast<LPWSTR>(buf.data()),
            char_len + 1U);
        if (copied > 0) {
          buf.resize(static_cast<size_t>(copied));
          out->paths_utf16.push_back(std::move(buf));
        }
      }
      if (!out->paths_utf16.empty()) {
        out->data_kind |= PRISM_DRAG_DATA_FILES;
      }
    }
    ReleaseStgMedium(&med_hdrop);
  }

  /* 2. Extract CF_UNICODETEXT UTF-16 text via GlobalLock/Unlock + ReleaseStgMedium. */
  FORMATETC fe_text = {};
  fe_text.cfFormat = CF_UNICODETEXT;
  fe_text.ptd = nullptr;
  fe_text.dwAspect = DVASPECT_CONTENT;
  fe_text.lindex = -1;
  fe_text.tymed = TYMED_HGLOBAL;

  STGMEDIUM med_text = {};
  if (SUCCEEDED(data_obj->GetData(&fe_text, &med_text))) {
    if (med_text.tymed == TYMED_HGLOBAL && med_text.hGlobal != nullptr) {
      size_t max_units = GlobalSize(med_text.hGlobal) / sizeof(uint16_t);
      const uint16_t *src = static_cast<const uint16_t *>(GlobalLock(med_text.hGlobal));
      if (src != nullptr) {
        size_t slen = 0;
        while (slen < max_units && src[slen] != 0) {
          slen += 1;
        }
        if (slen > static_cast<size_t>(PRISM_HOST_EVENT_MAX_UTF16_LEN)) {
          slen = static_cast<size_t>(PRISM_HOST_EVENT_MAX_UTF16_LEN);
        }
        out->text_utf16.assign(src, src + slen);
        GlobalUnlock(med_text.hGlobal);
        out->data_kind |= PRISM_DRAG_DATA_TEXT;
      }
    }
    ReleaseStgMedium(&med_text);
  }
}

static void screen_pointl_to_logical(
    const prism_windows_host_t *host,
    POINTL pt,
    double *out_x,
    double *out_y) {
  POINT cli_pt = {pt.x, pt.y};
  HWND hwnd = prism_windows_host_get_hwnd(host);
  if (hwnd != nullptr) {
    (void)ScreenToClient(hwnd, &cli_pt);
  }
  double scale = prism_windows_host_get_scale_factor(host);
  if (scale <= 0.0 || !std::isfinite(scale)) {
    scale = 1.0;
  }
  *out_x = static_cast<double>(cli_pt.x) / scale;
  *out_y = static_cast<double>(cli_pt.y) / scale;
}

static void build_path_slices(
    const prism_win_drag_payload &payload,
    std::vector<prism_utf16_slice_t> *out_slices) {
  out_slices->clear();
  out_slices->reserve(payload.paths_utf16.size());
  for (const auto &p : payload.paths_utf16) {
    prism_utf16_slice_t s;
    s.units = p.empty() ? nullptr : p.data();
    s.len = static_cast<int32_t>(p.size());
    out_slices->push_back(s);
  }
}

class PrismWinDropTarget final : public IDropTarget {
 public:
  explicit PrismWinDropTarget(prism_windows_dnd_t *owner)
      : ref_count_(1), owner_(owner) {
    InterlockedIncrement(&g_prism_windows_drop_target_live);
  }

  ~PrismWinDropTarget(void) {
    InterlockedDecrement(&g_prism_windows_drop_target_live);
  }

  void detach(void) {
    owner_ = nullptr;
  }

  /* ---- IUnknown ---- */
  HRESULT STDMETHODCALLTYPE QueryInterface(REFIID riid, void **ppv_object) override {
    if (ppv_object == nullptr) {
      return E_POINTER;
    }
    if (IsEqualIID(riid, IID_IUnknown) || IsEqualIID(riid, IID_IDropTarget)) {
      *ppv_object = static_cast<IDropTarget *>(this);
      AddRef();
      return S_OK;
    }
    *ppv_object = nullptr;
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

  /* ---- IDropTarget ---- */
  HRESULT STDMETHODCALLTYPE DragEnter(
      IDataObject *data_obj,
      DWORD grf_key_state,
      POINTL pt,
      DWORD *pdw_effect) override {
    if (pdw_effect == nullptr) {
      return E_INVALIDARG;
    }
    prism_windows_dnd_t *dnd = owner_;
    if (dnd == nullptr || dnd->host == nullptr ||
        prism_windows_host_is_closed_or_destroyed(dnd->host)) {
      *pdw_effect = DROPEFFECT_NONE;
      return S_OK;
    }

    dnd->drag_enter_count += 1;
    extract_payload_from_data_object(data_obj, &dnd->cached_payload);

    double lx = 0.0;
    double ly = 0.0;
    screen_pointl_to_logical(dnd->host, pt, &lx, &ly);
    int32_t allowed = prism_effects_from_ole(*pdw_effect);
    int32_t mods = modifiers_from_ole_key_state(grf_key_state);

    std::vector<prism_utf16_slice_t> slices;
    build_path_slices(dnd->cached_payload, &slices);
    const uint16_t *txt = dnd->cached_payload.text_utf16.empty()
                              ? nullptr
                              : dnd->cached_payload.text_utf16.data();
    int32_t txt_len = static_cast<int32_t>(dnd->cached_payload.text_utf16.size());
    const prism_utf16_slice_t *path_ptr = slices.empty() ? nullptr : slices.data();
    int32_t path_cnt = static_cast<int32_t>(slices.size());

    prism_host_event_t ev = prism_event_drag_enter(
        lx, ly, allowed, dnd->cached_payload.data_kind, mods, txt, txt_len, path_ptr, path_cnt);
    int32_t rc = prism_windows_host_dispatch_event(dnd->host, &ev);
    if (rc != PRISM_OK) {
      *pdw_effect = DROPEFFECT_NONE;
      return S_OK;
    }

    prism_drag_feedback_t fb;
    std::memset(&fb, 0, sizeof(fb));
    if (prism_windows_host_query_drag_feedback(dnd->host, &fb) == PRISM_OK) {
      *pdw_effect = ole_effect_from_prism(fb.drop_effect);
    } else {
      *pdw_effect = DROPEFFECT_NONE;
    }
    return S_OK;
  }

  HRESULT STDMETHODCALLTYPE DragOver(
      DWORD grf_key_state,
      POINTL pt,
      DWORD *pdw_effect) override {
    if (pdw_effect == nullptr) {
      return E_INVALIDARG;
    }
    prism_windows_dnd_t *dnd = owner_;
    if (dnd == nullptr || dnd->host == nullptr ||
        prism_windows_host_is_closed_or_destroyed(dnd->host)) {
      *pdw_effect = DROPEFFECT_NONE;
      return S_OK;
    }

    dnd->drag_over_count += 1;

    double lx = 0.0;
    double ly = 0.0;
    screen_pointl_to_logical(dnd->host, pt, &lx, &ly);
    int32_t allowed = prism_effects_from_ole(*pdw_effect);
    int32_t mods = modifiers_from_ole_key_state(grf_key_state);

    std::vector<prism_utf16_slice_t> slices;
    build_path_slices(dnd->cached_payload, &slices);
    const uint16_t *txt = dnd->cached_payload.text_utf16.empty()
                              ? nullptr
                              : dnd->cached_payload.text_utf16.data();
    int32_t txt_len = static_cast<int32_t>(dnd->cached_payload.text_utf16.size());
    const prism_utf16_slice_t *path_ptr = slices.empty() ? nullptr : slices.data();
    int32_t path_cnt = static_cast<int32_t>(slices.size());

    prism_host_event_t ev = prism_event_drag_over(
        lx, ly, allowed, dnd->cached_payload.data_kind, mods, txt, txt_len, path_ptr, path_cnt);
    int32_t rc = prism_windows_host_dispatch_event(dnd->host, &ev);
    if (rc != PRISM_OK) {
      *pdw_effect = DROPEFFECT_NONE;
      return S_OK;
    }

    prism_drag_feedback_t fb;
    std::memset(&fb, 0, sizeof(fb));
    if (prism_windows_host_query_drag_feedback(dnd->host, &fb) == PRISM_OK) {
      *pdw_effect = ole_effect_from_prism(fb.drop_effect);
    } else {
      *pdw_effect = DROPEFFECT_NONE;
    }
    return S_OK;
  }

  HRESULT STDMETHODCALLTYPE DragLeave(void) override {
    prism_windows_dnd_t *dnd = owner_;
    if (dnd == nullptr || dnd->host == nullptr ||
        prism_windows_host_is_closed_or_destroyed(dnd->host)) {
      return S_OK;
    }

    dnd->drag_leave_count += 1;
    dnd->cached_payload.clear();

    prism_host_event_t ev = prism_event_drag_leave();
    (void)prism_windows_host_dispatch_event(dnd->host, &ev);
    return S_OK;
  }

  HRESULT STDMETHODCALLTYPE Drop(
      IDataObject *data_obj,
      DWORD grf_key_state,
      POINTL pt,
      DWORD *pdw_effect) override {
    if (pdw_effect == nullptr) {
      return E_INVALIDARG;
    }
    prism_windows_dnd_t *dnd = owner_;
    if (dnd == nullptr || dnd->host == nullptr ||
        prism_windows_host_is_closed_or_destroyed(dnd->host)) {
      *pdw_effect = DROPEFFECT_NONE;
      return S_OK;
    }

    dnd->drop_count += 1;
    prism_win_drag_payload drop_payload;
    if (data_obj != nullptr) {
      extract_payload_from_data_object(data_obj, &drop_payload);
    } else {
      drop_payload = dnd->cached_payload;
    }
    dnd->cached_payload.clear();

    double lx = 0.0;
    double ly = 0.0;
    screen_pointl_to_logical(dnd->host, pt, &lx, &ly);
    int32_t allowed = prism_effects_from_ole(*pdw_effect);
    int32_t mods = modifiers_from_ole_key_state(grf_key_state);

    std::vector<prism_utf16_slice_t> slices;
    build_path_slices(drop_payload, &slices);
    const uint16_t *txt = drop_payload.text_utf16.empty()
                              ? nullptr
                              : drop_payload.text_utf16.data();
    int32_t txt_len = static_cast<int32_t>(drop_payload.text_utf16.size());
    const prism_utf16_slice_t *path_ptr = slices.empty() ? nullptr : slices.data();
    int32_t path_cnt = static_cast<int32_t>(slices.size());

    prism_host_event_t ev = prism_event_drag_drop(
        lx, ly, allowed, drop_payload.data_kind, mods, txt, txt_len, path_ptr, path_cnt);
    int32_t rc = prism_windows_host_dispatch_event(dnd->host, &ev);
    if (rc != PRISM_OK) {
      *pdw_effect = DROPEFFECT_NONE;
      return S_OK;
    }

    prism_drag_feedback_t fb;
    std::memset(&fb, 0, sizeof(fb));
    if (prism_windows_host_query_drag_feedback(dnd->host, &fb) == PRISM_OK &&
        fb.last_drop_accepted != 0) {
      *pdw_effect = ole_effect_from_prism(fb.last_drop_effect);
    } else {
      *pdw_effect = DROPEFFECT_NONE;
    }
    return S_OK;
  }

 private:
  volatile LONG ref_count_;
  prism_windows_dnd_t *owner_;
};

/* ---- Public C / Win32 lifecycle & query API ---- */

int32_t prism_windows_dnd_live_drop_target_count(void) {
  return static_cast<int32_t>(InterlockedCompareExchange(&g_prism_windows_drop_target_live, 0, 0));
}

prism_windows_dnd_t *prism_windows_dnd_create(prism_windows_host_t *host) {
  if (host == nullptr) {
    return nullptr;
  }
  prism_windows_dnd_t *dnd = new (std::nothrow) prism_windows_dnd();
  if (dnd == nullptr) {
    return nullptr;
  }
  dnd->host = host;
  dnd->drop_target = nullptr;
  dnd->registered_hwnd = nullptr;
  dnd->ole_initialized = 0;
  dnd->registered_with_ole = 0;
  dnd->ole_init_hr = static_cast<int32_t>(E_FAIL);
  dnd->ole_register_hr = static_cast<int32_t>(E_FAIL);
  dnd->ole_revoke_hr = static_cast<int32_t>(S_OK);
  dnd->drag_enter_count = 0;
  dnd->drag_over_count = 0;
  dnd->drag_leave_count = 0;
  dnd->drop_count = 0;

  HRESULT ole_hr = OleInitialize(nullptr);
  dnd->ole_init_hr = static_cast<int32_t>(ole_hr);
  if (ole_hr == S_OK || ole_hr == S_FALSE) {
    dnd->ole_initialized = 1;
  }

  dnd->drop_target = new (std::nothrow) PrismWinDropTarget(dnd);
  if (dnd->drop_target == nullptr) {
    if (dnd->ole_initialized) {
      OleUninitialize();
    }
    delete dnd;
    return nullptr;
  }

  HWND hwnd = prism_windows_host_get_hwnd(host);
  if (dnd->ole_initialized && hwnd != nullptr) {
    HRESULT reg_hr = RegisterDragDrop(hwnd, dnd->drop_target);
    dnd->ole_register_hr = static_cast<int32_t>(reg_hr);
    if (SUCCEEDED(reg_hr)) {
      dnd->registered_with_ole = 1;
      dnd->registered_hwnd = hwnd;
    }
  } else {
    dnd->ole_register_hr = dnd->ole_init_hr;
  }

  return dnd;
}

void prism_windows_dnd_revoke(prism_windows_dnd_t *dnd) {
  if (dnd == nullptr) {
    return;
  }
  dnd->cached_payload.clear();
  if (dnd->registered_with_ole && dnd->registered_hwnd != nullptr) {
    HRESULT rev_hr = RevokeDragDrop(dnd->registered_hwnd);
    dnd->ole_revoke_hr = static_cast<int32_t>(rev_hr);
    dnd->registered_with_ole = 0;
    dnd->registered_hwnd = nullptr;
  }
  if (dnd->drop_target != nullptr) {
    dnd->drop_target->detach();
    dnd->drop_target->Release();
    dnd->drop_target = nullptr;
  }
}

void prism_windows_dnd_destroy(prism_windows_dnd_t *dnd) {
  if (dnd == nullptr) {
    return;
  }
  prism_windows_dnd_revoke(dnd);
  if (dnd->ole_initialized) {
    OleUninitialize();
    dnd->ole_initialized = 0;
  }
  dnd->host = nullptr;
  delete dnd;
}

HRESULT prism_windows_dnd_get_drop_target(
    prism_windows_dnd_t *dnd,
    IDropTarget **out_target) {
  if (out_target == nullptr) {
    return E_POINTER;
  }
  *out_target = nullptr;
  if (dnd == nullptr || dnd->drop_target == nullptr) {
    return E_FAIL;
  }
  dnd->drop_target->AddRef();
  *out_target = dnd->drop_target;
  return S_OK;
}

prism_windows_dnd_stats_t prism_windows_dnd_get_stats(const prism_windows_dnd_t *dnd) {
  prism_windows_dnd_stats_t st;
  std::memset(&st, 0, sizeof(st));
  if (dnd == nullptr) {
    return st;
  }
  st.ole_init_hr = dnd->ole_init_hr;
  st.ole_register_hr = dnd->ole_register_hr;
  st.ole_revoke_hr = dnd->ole_revoke_hr;
  st.registered_with_ole = dnd->registered_with_ole;
  st.drag_enter_count = dnd->drag_enter_count;
  st.drag_over_count = dnd->drag_over_count;
  st.drag_leave_count = dnd->drag_leave_count;
  st.drop_count = dnd->drop_count;
  st.drop_target_live_count = prism_windows_dnd_live_drop_target_count();
  return st;
}

#else

int32_t prism_windows_dnd_live_drop_target_count(void) {
  return 0;
}

#endif /* _WIN32 */
