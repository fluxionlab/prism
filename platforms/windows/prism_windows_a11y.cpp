#include "prism_windows_a11y.h"

#ifdef _WIN32

#include <cmath>
#include <cstdio>
#include <cstdlib>
#include <cstring>
#include <cwchar>
#include <new>
#include <unordered_map>
#include <vector>

static volatile LONG g_prism_uia_live_providers = 0;

/* Private internal COM IIDs to safely identify Prism's own provider classes via QueryInterface. */
// {7C5D6C91-31B2-4F5A-8E94-6E2A8A9D1001}
static const GUID kPrismUiaNodeInternalIid = {
    0x7c5d6c91U, 0x31b2U, 0x4f5aU, {0x8eU, 0x94U, 0x6eU, 0x2aU, 0x8aU, 0x9dU, 0x10U, 0x01U}};
// {7C5D6C91-31B2-4F5A-8E94-6E2A8A9D1002}
static const GUID kPrismUiaTextRangeInternalIid = {
    0x7c5d6c91U, 0x31b2U, 0x4f5aU, {0x8eU, 0x94U, 0x6eU, 0x2aU, 0x8aU, 0x9dU, 0x10U, 0x02U}};

class PrismUiaNodeProvider;

struct prism_windows_a11y {
  prism_windows_host_t *host;
  prism_a11y_tree_t tree;
  std::unordered_map<int32_t, PrismUiaNodeProvider *> providers;
  std::vector<PrismUiaNodeProvider *> pending_disconnect;

  /* Deferred OS notifications flushed strictly after MoonBit callbacks return (D-04). */
  std::vector<prism_windows_a11y_focus_notif_t> pending_focus;
  int32_t pending_modal_notification;
  int32_t in_flush;

  /* Observable log of actually raised OS UIA focus notifications. */
  std::vector<prism_windows_a11y_focus_notif_t> posted_focus;

  prism_windows_a11y_focus_observer_fn focus_observer;
  void *focus_observer_ctx;

  /* Telemetry */
  int32_t update_calls;
  int32_t decode_errors;
  int32_t wm_getobject_count;
  int32_t focus_notifications_posted;
  int32_t actions_dispatched;
  int32_t actions_rejected;
  int32_t reentrancy_errors;
};

int32_t prism_windows_a11y_live_provider_count(void) {
  return static_cast<int32_t>(InterlockedCompareExchange(&g_prism_uia_live_providers, 0, 0));
}

int32_t prism_windows_a11y_control_type_for_role(int32_t role_tag) {
  switch (role_tag) {
    case PRISM_A11Y_ROLE_WINDOW:
      return UIA_WindowControlTypeId;
    case PRISM_A11Y_ROLE_GROUP:
      return UIA_GroupControlTypeId;
    case PRISM_A11Y_ROLE_SPLIT_GROUP:
      return UIA_PaneControlTypeId;
    case PRISM_A11Y_ROLE_BUTTON:
      return UIA_ButtonControlTypeId;
    case PRISM_A11Y_ROLE_TEXT_FIELD:
      return UIA_EditControlTypeId;
    case PRISM_A11Y_ROLE_LIST:
      return UIA_ListControlTypeId;
    case PRISM_A11Y_ROLE_TABLE:
      return UIA_TableControlTypeId;
    case PRISM_A11Y_ROLE_ROW:
      return UIA_DataItemControlTypeId;
    case PRISM_A11Y_ROLE_CELL:
      return UIA_CustomControlTypeId;
    case PRISM_A11Y_ROLE_TREE_ITEM:
      return UIA_TreeItemControlTypeId;
    case PRISM_A11Y_ROLE_MENU:
      return UIA_MenuControlTypeId;
    case PRISM_A11Y_ROLE_MENU_ITEM:
      return UIA_MenuItemControlTypeId;
    case PRISM_A11Y_ROLE_DIALOG:
      return UIA_WindowControlTypeId;
    default:
      return 0;
  }
}

const wchar_t *prism_windows_a11y_localized_type_for_role(int32_t role_tag) {
  switch (role_tag) {
    case PRISM_A11Y_ROLE_WINDOW:
      return L"window";
    case PRISM_A11Y_ROLE_GROUP:
      return L"group";
    case PRISM_A11Y_ROLE_SPLIT_GROUP:
      return L"split group";
    case PRISM_A11Y_ROLE_BUTTON:
      return L"button";
    case PRISM_A11Y_ROLE_TEXT_FIELD:
      return L"text field";
    case PRISM_A11Y_ROLE_LIST:
      return L"list";
    case PRISM_A11Y_ROLE_TABLE:
      return L"table";
    case PRISM_A11Y_ROLE_ROW:
      return L"row";
    case PRISM_A11Y_ROLE_CELL:
      return L"cell";
    case PRISM_A11Y_ROLE_TREE_ITEM:
      return L"tree item";
    case PRISM_A11Y_ROLE_MENU:
      return L"menu";
    case PRISM_A11Y_ROLE_MENU_ITEM:
      return L"menu item";
    case PRISM_A11Y_ROLE_DIALOG:
      return L"dialog";
    default:
      return nullptr;
  }
}

static BSTR bstr_from_utf16(const uint16_t *u16, int32_t len) {
  if (len <= 0 || u16 == nullptr) {
    return SysAllocStringLen(L"", 0);
  }
  return SysAllocStringLen(reinterpret_cast<const OLECHAR *>(u16), static_cast<UINT>(len));
}

static PrismUiaNodeProvider *lookup_provider_for_id(
    const prism_windows_a11y_t *a11y,
    int32_t node_id) {
  if (a11y == nullptr || node_id < 1) {
    return nullptr;
  }
  auto it = a11y->providers.find(node_id);
  if (it == a11y->providers.end()) {
    return nullptr;
  }
  return it->second;
}

static PrismUiaNodeProvider *lookup_exposed_root(const prism_windows_a11y_t *a11y) {
  if (a11y == nullptr || a11y->host == nullptr ||
      prism_windows_host_is_closed_or_destroyed(a11y->host)) {
    return nullptr;
  }
  int32_t rid = a11y->tree.root_id;
  if (rid < 1 || !prism_a11y_tree_is_exposed(&a11y->tree, rid)) {
    return nullptr;
  }
  return lookup_provider_for_id(a11y, rid);
}

static PrismUiaNodeProvider *hit_test_recursive(
    const prism_windows_a11y_t *a11y,
    int32_t node_id,
    double lx,
    double ly,
    int32_t depth) {
  if (depth > 256 || !prism_a11y_tree_is_exposed(&a11y->tree, node_id)) {
    return nullptr;
  }
  const prism_a11y_node_t *node = prism_a11y_tree_find(&a11y->tree, node_id);
  if (node == nullptr) {
    return nullptr;
  }
  bool contains = (node->bounds.width > 0.0 && node->bounds.height > 0.0 &&
                   lx >= node->bounds.x && lx < node->bounds.x + node->bounds.width &&
                   ly >= node->bounds.y && ly < node->bounds.y + node->bounds.height);
  /* Clipping virtual containers do not hit-test scrolled-off pinned descendants outside bounds. */
  if ((node->role == PRISM_A11Y_ROLE_TABLE || node->role == PRISM_A11Y_ROLE_LIST) && !contains) {
    return nullptr;
  }
  for (int32_t i = node->child_count - 1; i >= 0; i--) {
    int32_t cid = node->children[i];
    PrismUiaNodeProvider *child_hit = hit_test_recursive(a11y, cid, lx, ly, depth + 1);
    if (child_hit != nullptr) {
      return child_hit;
    }
  }
  if (contains) {
    return lookup_provider_for_id(a11y, node_id);
  }
  return nullptr;
}

static bool compute_physical_screen_rect(
    const prism_windows_a11y_t *a11y,
    const prism_a11y_node_t *node,
    UiaRect *out_rect) {
  if (a11y == nullptr || a11y->host == nullptr || node == nullptr || out_rect == nullptr) {
    return false;
  }
  HWND hwnd = prism_windows_host_get_hwnd(a11y->host);
  if (hwnd == nullptr) {
    return false;
  }
  double scale = prism_windows_host_get_scale_factor(a11y->host);
  if (scale <= 0.0 || !std::isfinite(scale)) {
    scale = 1.0;
  }
  POINT origin = {0, 0};
  if (!ClientToScreen(hwnd, &origin)) {
    return false;
  }
  out_rect->left = static_cast<double>(origin.x) + node->bounds.x * scale;
  out_rect->top = static_cast<double>(origin.y) + node->bounds.y * scale;
  out_rect->width = node->bounds.width * scale;
  out_rect->height = node->bounds.height * scale;
  return true;
}

/* ---- Forward declarations of COM provider classes ---- */

class PrismUiaTextRangeProvider final : public ITextRangeProvider {
 public:
  PrismUiaTextRangeProvider(PrismUiaNodeProvider *owner_node, int32_t start, int32_t end);
  ~PrismUiaTextRangeProvider();

  /* IUnknown */
  HRESULT STDMETHODCALLTYPE QueryInterface(REFIID riid, void **ppvObject) override;
  ULONG STDMETHODCALLTYPE AddRef(void) override;
  ULONG STDMETHODCALLTYPE Release(void) override;

  /* ITextRangeProvider */
  HRESULT STDMETHODCALLTYPE Clone(ITextRangeProvider **pRetVal) override;
  HRESULT STDMETHODCALLTYPE Compare(ITextRangeProvider *range, BOOL *pRetVal) override;
  HRESULT STDMETHODCALLTYPE CompareEndpoints(
      TextPatternRangeEndpoint endpoint,
      ITextRangeProvider *targetRange,
      TextPatternRangeEndpoint targetEndpoint,
      int *pRetVal) override;
  HRESULT STDMETHODCALLTYPE ExpandToEnclosingUnit(TextUnit unit) override;
  HRESULT STDMETHODCALLTYPE FindAttribute(
      TEXTATTRIBUTEID attributeId,
      VARIANT val,
      BOOL backward,
      ITextRangeProvider **pRetVal) override;
  HRESULT STDMETHODCALLTYPE FindText(
      BSTR text,
      BOOL backward,
      BOOL ignoreCase,
      ITextRangeProvider **pRetVal) override;
  HRESULT STDMETHODCALLTYPE GetAttributeValue(
      TEXTATTRIBUTEID attributeId,
      VARIANT *pRetVal) override;
  HRESULT STDMETHODCALLTYPE GetBoundingRectangles(SAFEARRAY **pRetVal) override;
  HRESULT STDMETHODCALLTYPE GetEnclosingElement(IRawElementProviderSimple **pRetVal) override;
  HRESULT STDMETHODCALLTYPE GetText(int maxLength, BSTR *pRetVal) override;
  HRESULT STDMETHODCALLTYPE Move(TextUnit unit, int count, int *pRetVal) override;
  HRESULT STDMETHODCALLTYPE MoveEndpointByUnit(
      TextPatternRangeEndpoint endpoint,
      TextUnit unit,
      int count,
      int *pRetVal) override;
  HRESULT STDMETHODCALLTYPE MoveEndpointByRange(
      TextPatternRangeEndpoint endpoint,
      ITextRangeProvider *targetRange,
      TextPatternRangeEndpoint targetEndpoint) override;
  HRESULT STDMETHODCALLTYPE Select(void) override;
  HRESULT STDMETHODCALLTYPE AddToSelection(void) override;
  HRESULT STDMETHODCALLTYPE RemoveFromSelection(void) override;
  HRESULT STDMETHODCALLTYPE ScrollIntoView(BOOL alignToTop) override;
  HRESULT STDMETHODCALLTYPE GetChildren(SAFEARRAY **pRetVal) override;

 private:
  volatile LONG ref_count_;
  PrismUiaNodeProvider *node_provider_;
  int32_t start_;
  int32_t end_;
};

class PrismUiaNodeProvider final
    : public IRawElementProviderSimple,
      public IRawElementProviderFragment,
      public IRawElementProviderFragmentRoot,
      public IInvokeProvider,
      public IValueProvider,
      public IExpandCollapseProvider,
      public IScrollItemProvider,
      public IGridProvider,
      public IGridItemProvider,
      public ITextProvider {
 public:
  PrismUiaNodeProvider(prism_windows_a11y_t *owner, int32_t node_id, HWND hwnd, bool is_root)
      : ref_count_(1),
        owner_(owner),
        node_id_(node_id),
        cached_hwnd_(hwnd),
        is_root_(is_root),
        disconnecting_(false) {
    InterlockedIncrement(&g_prism_uia_live_providers);
  }

  ~PrismUiaNodeProvider() {
    InterlockedDecrement(&g_prism_uia_live_providers);
  }

  void SetIsRoot(bool is_root) {
    is_root_ = is_root;
  }

  void SetCachedHwnd(HWND hwnd) {
    cached_hwnd_ = hwnd;
  }

  bool IsRootFlag() const {
    return is_root_;
  }

  void BeginDisconnect() {
    disconnecting_ = true;
  }

  void EndDisconnectAndInvalidate() {
    disconnecting_ = false;
    owner_ = nullptr;
    cached_hwnd_ = nullptr;
  }

  void Invalidate() {
    owner_ = nullptr;
  }

  int32_t NodeId() const {
    return (owner_ != nullptr) ? node_id_ : 0;
  }

  int32_t RawNodeId() const {
    return node_id_;
  }

  const prism_a11y_node_t *ExposedNode() const {
    prism_windows_a11y_t *owner = owner_;
    if (owner == nullptr || owner->host == nullptr ||
        prism_windows_host_is_closed_or_destroyed(owner->host)) {
      return nullptr;
    }
    if (!prism_a11y_tree_is_exposed(&owner->tree, node_id_)) {
      return nullptr;
    }
    return prism_a11y_tree_find(&owner->tree, node_id_);
  }

  bool IsExposedRoot() const {
    const prism_a11y_node_t *node = ExposedNode();
    if (node == nullptr || owner_ == nullptr) {
      return false;
    }
    return owner_->tree.root_id == node_id_;
  }

  prism_windows_a11y_t *Owner() const {
    return owner_;
  }

  HRESULT DispatchAction(
      int32_t action_tag,
      int32_t required_mask,
      const uint16_t *text_utf16,
      int32_t text_utf16_len) {
    prism_windows_a11y_t *owner = owner_;
    if (owner == nullptr || owner->host == nullptr ||
        prism_windows_host_is_closed_or_destroyed(owner->host)) {
      if (owner != nullptr) {
        owner->actions_rejected += 1;
      }
      return UIA_E_ELEMENTNOTAVAILABLE;
    }
    const prism_a11y_node_t *node = ExposedNode();
    if (node == nullptr) {
      owner->actions_rejected += 1;
      return UIA_E_ELEMENTNOTAVAILABLE;
    }
    if ((node->state_flags & PRISM_A11Y_STATE_DISABLED) != 0 ||
        (node->action_mask & required_mask) == 0) {
      owner->actions_rejected += 1;
      return UIA_E_INVALIDOPERATION;
    }
    prism_windows_host_t *host = owner->host;
    int32_t nid = node->node_id;
    prism_host_event_t ev = prism_event_a11y_action(nid, action_tag, text_utf16, text_utf16_len);
    owner->actions_dispatched += 1;
    int32_t rc = prism_windows_host_dispatch_event(host, &ev);
    if (rc == PRISM_ERR_REENTRANCY) {
      owner->reentrancy_errors += 1;
      return E_FAIL;
    }
    return (rc == PRISM_OK) ? S_OK : E_FAIL;
  }

  HRESULT SetValueUtf16(const uint16_t *text_utf16, int32_t text_utf16_len) {
    if (text_utf16_len < 0 || text_utf16_len > PRISM_HOST_EVENT_MAX_UTF16_LEN) {
      if (owner_ != nullptr) {
        owner_->actions_rejected += 1;
      }
      return E_INVALIDARG;
    }
    return DispatchAction(
        PRISM_A11Y_ACTION_SET_VALUE,
        PRISM_A11Y_ACTION_MASK_SET_VALUE,
        (text_utf16_len > 0) ? text_utf16 : nullptr,
        text_utf16_len);
  }

  /* ---- IUnknown ---- */

  HRESULT STDMETHODCALLTYPE QueryInterface(REFIID riid, void **ppvObject) override {
    if (ppvObject == nullptr) {
      return E_POINTER;
    }
    *ppvObject = nullptr;

    if (IsEqualIID(riid, __uuidof(IUnknown)) ||
        IsEqualIID(riid, __uuidof(IRawElementProviderSimple))) {
      *ppvObject = static_cast<IRawElementProviderSimple *>(this);
    } else if (IsEqualIID(riid, kPrismUiaNodeInternalIid)) {
      *ppvObject = static_cast<void *>(this);
    } else if (IsEqualIID(riid, __uuidof(IRawElementProviderFragment))) {
      *ppvObject = static_cast<IRawElementProviderFragment *>(this);
    } else if (IsEqualIID(riid, __uuidof(IRawElementProviderFragmentRoot))) {
      if (!IsExposedRoot() && !(disconnecting_ && is_root_)) {
        return E_NOINTERFACE;
      }
      *ppvObject = static_cast<IRawElementProviderFragmentRoot *>(this);
    } else if (IsEqualIID(riid, __uuidof(IInvokeProvider))) {
      *ppvObject = static_cast<IInvokeProvider *>(this);
    } else if (IsEqualIID(riid, __uuidof(IValueProvider))) {
      *ppvObject = static_cast<IValueProvider *>(this);
    } else if (IsEqualIID(riid, __uuidof(IExpandCollapseProvider))) {
      *ppvObject = static_cast<IExpandCollapseProvider *>(this);
    } else if (IsEqualIID(riid, __uuidof(IScrollItemProvider))) {
      *ppvObject = static_cast<IScrollItemProvider *>(this);
    } else if (IsEqualIID(riid, __uuidof(IGridProvider))) {
      *ppvObject = static_cast<IGridProvider *>(this);
    } else if (IsEqualIID(riid, __uuidof(IGridItemProvider))) {
      *ppvObject = static_cast<IGridItemProvider *>(this);
    } else if (IsEqualIID(riid, __uuidof(ITextProvider))) {
      *ppvObject = static_cast<ITextProvider *>(this);
    } else {
      return E_NOINTERFACE;
    }
    AddRef();
    return S_OK;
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

  /* ---- IRawElementProviderSimple ---- */

  HRESULT STDMETHODCALLTYPE get_ProviderOptions(ProviderOptions *pRetVal) override {
    if (pRetVal == nullptr) {
      return E_POINTER;
    }
    *pRetVal = static_cast<ProviderOptions>(
        ProviderOptions_ServerSideProvider | ProviderOptions_UseComThreading);
    return S_OK;
  }

  HRESULT STDMETHODCALLTYPE GetPatternProvider(
      PATTERNID patternId,
      IUnknown **pRetVal) override {
    if (pRetVal == nullptr) {
      return E_POINTER;
    }
    *pRetVal = nullptr;
    const prism_a11y_node_t *node = ExposedNode();
    if (node == nullptr) {
      return UIA_E_ELEMENTNOTAVAILABLE;
    }

    switch (patternId) {
      case UIA_InvokePatternId:
        if ((node->action_mask & PRISM_A11Y_ACTION_MASK_PRESS) != 0) {
          *pRetVal = static_cast<IInvokeProvider *>(this);
          AddRef();
        }
        return S_OK;

      case UIA_ValuePatternId:
        if (node->role == PRISM_A11Y_ROLE_TEXT_FIELD ||
            (node->action_mask & PRISM_A11Y_ACTION_MASK_SET_VALUE) != 0 ||
            node->value_utf16_len > 0) {
          *pRetVal = static_cast<IValueProvider *>(this);
          AddRef();
        }
        return S_OK;

      case UIA_ExpandCollapsePatternId:
        if ((node->state_flags & PRISM_A11Y_STATE_EXPANDABLE) != 0 ||
            (node->action_mask & PRISM_A11Y_ACTION_MASK_EXPAND_COLLAPSE) != 0) {
          *pRetVal = static_cast<IExpandCollapseProvider *>(this);
          AddRef();
        }
        return S_OK;

      case UIA_ScrollItemPatternId:
        if ((node->action_mask & PRISM_A11Y_ACTION_MASK_SCROLL_INTO_VIEW) != 0) {
          *pRetVal = static_cast<IScrollItemProvider *>(this);
          AddRef();
        }
        return S_OK;

      case UIA_GridPatternId:
        if (node->role == PRISM_A11Y_ROLE_TABLE || node->role == PRISM_A11Y_ROLE_LIST) {
          *pRetVal = static_cast<IGridProvider *>(this);
          AddRef();
        }
        return S_OK;

      case UIA_GridItemPatternId:
        if (node->role == PRISM_A11Y_ROLE_ROW ||
            node->role == PRISM_A11Y_ROLE_CELL ||
            node->role == PRISM_A11Y_ROLE_TREE_ITEM) {
          *pRetVal = static_cast<IGridItemProvider *>(this);
          AddRef();
        }
        return S_OK;

      case UIA_TextPatternId:
        if (node->role == PRISM_A11Y_ROLE_TEXT_FIELD) {
          *pRetVal = static_cast<ITextProvider *>(this);
          AddRef();
        }
        return S_OK;

      default:
        return S_OK;
    }
  }

  HRESULT STDMETHODCALLTYPE GetPropertyValue(
      PROPERTYID propertyId,
      VARIANT *pRetVal) override {
    if (pRetVal == nullptr) {
      return E_POINTER;
    }
    VariantInit(pRetVal);
    const prism_a11y_node_t *node = ExposedNode();
    if (node == nullptr) {
      return UIA_E_ELEMENTNOTAVAILABLE;
    }

    switch (propertyId) {
      case UIA_ControlTypePropertyId: {
        int32_t ct = prism_windows_a11y_control_type_for_role(node->role);
        if (ct == 0) {
          return E_FAIL;
        }
        pRetVal->vt = VT_I4;
        pRetVal->lVal = static_cast<LONG>(ct);
        return S_OK;
      }

      case UIA_LocalizedControlTypePropertyId: {
        const wchar_t *loc = prism_windows_a11y_localized_type_for_role(node->role);
        if (loc == nullptr) {
          return E_FAIL;
        }
        BSTR b = SysAllocString(loc);
        if (b == nullptr) {
          return E_OUTOFMEMORY;
        }
        pRetVal->vt = VT_BSTR;
        pRetVal->bstrVal = b;
        return S_OK;
      }

      case UIA_NamePropertyId: {
        BSTR b = bstr_from_utf16(node->name_utf16, node->name_utf16_len);
        if (b == nullptr) {
          return E_OUTOFMEMORY;
        }
        pRetVal->vt = VT_BSTR;
        pRetVal->bstrVal = b;
        return S_OK;
      }

      case UIA_IsEnabledPropertyId:
        pRetVal->vt = VT_BOOL;
        pRetVal->boolVal =
            ((node->state_flags & PRISM_A11Y_STATE_DISABLED) == 0) ? VARIANT_TRUE : VARIANT_FALSE;
        return S_OK;

      case UIA_HasKeyboardFocusPropertyId:
        pRetVal->vt = VT_BOOL;
        pRetVal->boolVal = ((node->state_flags & PRISM_A11Y_STATE_FOCUSED) != 0 ||
                            owner_->tree.focused_id == node->node_id)
                               ? VARIANT_TRUE
                               : VARIANT_FALSE;
        return S_OK;

      case UIA_IsKeyboardFocusablePropertyId:
        pRetVal->vt = VT_BOOL;
        pRetVal->boolVal = ((node->action_mask & PRISM_A11Y_ACTION_MASK_FOCUS) != 0 &&
                            (node->state_flags & PRISM_A11Y_STATE_DISABLED) == 0)
                               ? VARIANT_TRUE
                               : VARIANT_FALSE;
        return S_OK;

      case UIA_IsContentElementPropertyId:
      case UIA_IsControlElementPropertyId:
        pRetVal->vt = VT_BOOL;
        pRetVal->boolVal = VARIANT_TRUE;
        return S_OK;

      case UIA_IsOffscreenPropertyId:
        pRetVal->vt = VT_BOOL;
        pRetVal->boolVal = (node->bounds.width <= 0.0 || node->bounds.height <= 0.0)
                               ? VARIANT_TRUE
                               : VARIANT_FALSE;
        return S_OK;

      case UIA_FrameworkIdPropertyId: {
        BSTR b = SysAllocString(L"Prism");
        if (b == nullptr) {
          return E_OUTOFMEMORY;
        }
        pRetVal->vt = VT_BSTR;
        pRetVal->bstrVal = b;
        return S_OK;
      }

      case UIA_ValueValuePropertyId:
        if (node->role == PRISM_A11Y_ROLE_TEXT_FIELD || node->value_utf16_len > 0) {
          BSTR b = bstr_from_utf16(node->value_utf16, node->value_utf16_len);
          if (b == nullptr) {
            return E_OUTOFMEMORY;
          }
          pRetVal->vt = VT_BSTR;
          pRetVal->bstrVal = b;
        }
        return S_OK;

      case UIA_ToggleToggleStatePropertyId:
        if (node->role == PRISM_A11Y_ROLE_BUTTON) {
          pRetVal->vt = VT_I4;
          pRetVal->lVal = ((node->state_flags & PRISM_A11Y_STATE_CHECKED) != 0)
                              ? static_cast<LONG>(ToggleState_On)
                              : static_cast<LONG>(ToggleState_Off);
        }
        return S_OK;

#ifdef UIA_IsDialogPropertyId
      case UIA_IsDialogPropertyId:
        pRetVal->vt = VT_BOOL;
        pRetVal->boolVal = (node->role == PRISM_A11Y_ROLE_DIALOG ||
                            (node->state_flags & PRISM_A11Y_STATE_MODAL) != 0)
                               ? VARIANT_TRUE
                               : VARIANT_FALSE;
        return S_OK;
#endif

#ifdef UIA_LevelPropertyId
      case UIA_LevelPropertyId:
        if (node->tree_level >= 0) {
          pRetVal->vt = VT_I4;
          pRetVal->lVal = static_cast<LONG>(node->tree_level + 1);
        }
        return S_OK;
#endif

#ifdef UIA_PositionInSetPropertyId
      case UIA_PositionInSetPropertyId:
        if (node->row_index >= 0) {
          pRetVal->vt = VT_I4;
          pRetVal->lVal = static_cast<LONG>(node->row_index + 1);
        }
        return S_OK;
#endif

#ifdef UIA_SizeOfSetPropertyId
      case UIA_SizeOfSetPropertyId: {
        int32_t sz = -1;
        if (node->parent_id >= 1) {
          const prism_a11y_node_t *parent = prism_a11y_tree_find(&owner_->tree, node->parent_id);
          if (parent != nullptr && parent->row_count > 0) {
            sz = parent->row_count;
          }
        }
        if (sz < 0 && node->row_count > 0) {
          sz = node->row_count;
        }
        if (sz >= 0) {
          pRetVal->vt = VT_I4;
          pRetVal->lVal = static_cast<LONG>(sz);
        }
        return S_OK;
      }
#endif

      case UIA_NativeWindowHandlePropertyId:
        if (IsExposedRoot() && owner_->host != nullptr) {
          HWND hwnd = prism_windows_host_get_hwnd(owner_->host);
          if (hwnd != nullptr) {
            pRetVal->vt = VT_I4;
            pRetVal->lVal = static_cast<LONG>(reinterpret_cast<INT_PTR>(hwnd));
          }
        }
        return S_OK;

      default:
        return S_OK;
    }
  }

  HRESULT STDMETHODCALLTYPE get_HostRawElementProvider(
      IRawElementProviderSimple **pRetVal) override {
    if (pRetVal == nullptr) {
      return E_POINTER;
    }
    *pRetVal = nullptr;
    if (disconnecting_) {
      if (is_root_ && cached_hwnd_ != nullptr && IsWindow(cached_hwnd_)) {
        return UiaHostProviderFromHwnd(cached_hwnd_, pRetVal);
      }
      return S_OK;
    }
    if (!IsExposedRoot() || owner_ == nullptr || owner_->host == nullptr) {
      return S_OK;
    }
    HWND hwnd = prism_windows_host_get_hwnd(owner_->host);
    if (hwnd == nullptr) {
      return S_OK;
    }
    return UiaHostProviderFromHwnd(hwnd, pRetVal);
  }

  /* ---- IRawElementProviderFragment ---- */

  HRESULT STDMETHODCALLTYPE Navigate(
      NavigateDirection direction,
      IRawElementProviderFragment **pRetVal) override {
    if (pRetVal == nullptr) {
      return E_POINTER;
    }
    *pRetVal = nullptr;
    const prism_a11y_node_t *node = ExposedNode();
    if (node == nullptr || owner_ == nullptr) {
      return UIA_E_ELEMENTNOTAVAILABLE;
    }

    PrismUiaNodeProvider *target = nullptr;
    switch (direction) {
      case NavigateDirection_Parent:
        if (node->parent_id >= 1 && prism_a11y_tree_is_exposed(&owner_->tree, node->parent_id)) {
          target = lookup_provider_for_id(owner_, node->parent_id);
        }
        break;

      case NavigateDirection_FirstChild:
        if (node->children != nullptr && node->child_count > 0) {
          for (int32_t i = 0; i < node->child_count; i++) {
            int32_t cid = node->children[i];
            if (prism_a11y_tree_is_exposed(&owner_->tree, cid)) {
              target = lookup_provider_for_id(owner_, cid);
              if (target != nullptr) {
                break;
              }
            }
          }
        }
        break;

      case NavigateDirection_LastChild:
        if (node->children != nullptr && node->child_count > 0) {
          for (int32_t i = node->child_count - 1; i >= 0; i--) {
            int32_t cid = node->children[i];
            if (prism_a11y_tree_is_exposed(&owner_->tree, cid)) {
              target = lookup_provider_for_id(owner_, cid);
              if (target != nullptr) {
                break;
              }
            }
          }
        }
        break;

      case NavigateDirection_NextSibling:
      case NavigateDirection_PreviousSibling:
        if (node->parent_id >= 1 && prism_a11y_tree_is_exposed(&owner_->tree, node->parent_id)) {
          const prism_a11y_node_t *parent = prism_a11y_tree_find(&owner_->tree, node->parent_id);
          if (parent != nullptr && parent->children != nullptr && parent->child_count > 0) {
            int32_t self_idx = -1;
            for (int32_t i = 0; i < parent->child_count; i++) {
              if (parent->children[i] == node->node_id) {
                self_idx = i;
                break;
              }
            }
            if (self_idx >= 0) {
              if (direction == NavigateDirection_NextSibling) {
                for (int32_t i = self_idx + 1; i < parent->child_count; i++) {
                  int32_t sid = parent->children[i];
                  if (prism_a11y_tree_is_exposed(&owner_->tree, sid)) {
                    target = lookup_provider_for_id(owner_, sid);
                    if (target != nullptr) {
                      break;
                    }
                  }
                }
              } else {
                for (int32_t i = self_idx - 1; i >= 0; i--) {
                  int32_t sid = parent->children[i];
                  if (prism_a11y_tree_is_exposed(&owner_->tree, sid)) {
                    target = lookup_provider_for_id(owner_, sid);
                    if (target != nullptr) {
                      break;
                    }
                  }
                }
              }
            }
          }
        }
        break;

      default:
        return E_INVALIDARG;
    }

    if (target != nullptr) {
      *pRetVal = static_cast<IRawElementProviderFragment *>(target);
      target->AddRef();
    }
    return S_OK;
  }

  HRESULT STDMETHODCALLTYPE GetRuntimeId(SAFEARRAY **pRetVal) override {
    if (pRetVal == nullptr) {
      return E_POINTER;
    }
    *pRetVal = nullptr;
    if (!disconnecting_ && ExposedNode() == nullptr) {
      return UIA_E_ELEMENTNOTAVAILABLE;
    }
    SAFEARRAY *sa = SafeArrayCreateVector(VT_I4, 0, 2);
    if (sa == nullptr) {
      return E_OUTOFMEMORY;
    }
    int32_t rId[2] = {UiaAppendRuntimeId, node_id_};
    for (LONG i = 0; i < 2; i++) {
      HRESULT hr = SafeArrayPutElement(sa, &i, &rId[i]);
      if (FAILED(hr)) {
        SafeArrayDestroy(sa);
        return hr;
      }
    }
    *pRetVal = sa;
    return S_OK;
  }

  HRESULT STDMETHODCALLTYPE get_BoundingRectangle(UiaRect *pRetVal) override {
    if (pRetVal == nullptr) {
      return E_POINTER;
    }
    std::memset(pRetVal, 0, sizeof(*pRetVal));
    const prism_a11y_node_t *node = ExposedNode();
    if (node == nullptr || owner_ == nullptr) {
      return UIA_E_ELEMENTNOTAVAILABLE;
    }
    if (!compute_physical_screen_rect(owner_, node, pRetVal)) {
      return UIA_E_ELEMENTNOTAVAILABLE;
    }
    return S_OK;
  }

  HRESULT STDMETHODCALLTYPE GetEmbeddedFragmentRoots(SAFEARRAY **pRetVal) override {
    if (pRetVal == nullptr) {
      return E_POINTER;
    }
    *pRetVal = nullptr;
    return S_OK;
  }

  HRESULT STDMETHODCALLTYPE SetFocus(void) override {
    return DispatchAction(PRISM_A11Y_ACTION_FOCUS, PRISM_A11Y_ACTION_MASK_FOCUS, nullptr, 0);
  }

  HRESULT STDMETHODCALLTYPE get_FragmentRoot(
      IRawElementProviderFragmentRoot **pRetVal) override {
    if (pRetVal == nullptr) {
      return E_POINTER;
    }
    *pRetVal = nullptr;
    if (disconnecting_) {
      if (is_root_) {
        *pRetVal = static_cast<IRawElementProviderFragmentRoot *>(this);
        AddRef();
        return S_OK;
      }
      if (owner_ != nullptr && owner_->tree.root_id >= 1) {
        PrismUiaNodeProvider *root = lookup_provider_for_id(owner_, owner_->tree.root_id);
        if (root != nullptr) {
          *pRetVal = static_cast<IRawElementProviderFragmentRoot *>(root);
          root->AddRef();
          return S_OK;
        }
      }
      return S_OK;
    }
    if (ExposedNode() == nullptr || owner_ == nullptr) {
      return UIA_E_ELEMENTNOTAVAILABLE;
    }
    PrismUiaNodeProvider *root = lookup_exposed_root(owner_);
    if (root == nullptr) {
      return UIA_E_ELEMENTNOTAVAILABLE;
    }
    *pRetVal = static_cast<IRawElementProviderFragmentRoot *>(root);
    root->AddRef();
    return S_OK;
  }

  /* ---- IRawElementProviderFragmentRoot ---- */

  HRESULT STDMETHODCALLTYPE ElementProviderFromPoint(
      double x,
      double y,
      IRawElementProviderFragment **pRetVal) override {
    if (pRetVal == nullptr) {
      return E_POINTER;
    }
    *pRetVal = nullptr;
    if (!IsExposedRoot() || owner_ == nullptr || owner_->host == nullptr) {
      return UIA_E_ELEMENTNOTAVAILABLE;
    }
    HWND hwnd = prism_windows_host_get_hwnd(owner_->host);
    if (hwnd == nullptr) {
      return UIA_E_ELEMENTNOTAVAILABLE;
    }
    double scale = prism_windows_host_get_scale_factor(owner_->host);
    if (scale <= 0.0 || !std::isfinite(scale)) {
      scale = 1.0;
    }
    POINT origin = {0, 0};
    if (!ClientToScreen(hwnd, &origin)) {
      return UIA_E_ELEMENTNOTAVAILABLE;
    }
    double lx = (x - static_cast<double>(origin.x)) / scale;
    double ly = (y - static_cast<double>(origin.y)) / scale;
    PrismUiaNodeProvider *hit = hit_test_recursive(owner_, owner_->tree.root_id, lx, ly, 0);
    if (hit != nullptr) {
      *pRetVal = static_cast<IRawElementProviderFragment *>(hit);
      hit->AddRef();
    }
    return S_OK;
  }

  HRESULT STDMETHODCALLTYPE GetFocus(IRawElementProviderFragment **pRetVal) override {
    if (pRetVal == nullptr) {
      return E_POINTER;
    }
    *pRetVal = nullptr;
    if (!IsExposedRoot() || owner_ == nullptr) {
      return UIA_E_ELEMENTNOTAVAILABLE;
    }
    int32_t fid = owner_->tree.focused_id;
    if (fid >= 1 && prism_a11y_tree_is_exposed(&owner_->tree, fid)) {
      PrismUiaNodeProvider *focused = lookup_provider_for_id(owner_, fid);
      if (focused != nullptr) {
        *pRetVal = static_cast<IRawElementProviderFragment *>(focused);
        focused->AddRef();
      }
    }
    return S_OK;
  }

  /* ---- IInvokeProvider ---- */

  HRESULT STDMETHODCALLTYPE Invoke(void) override {
    return DispatchAction(PRISM_A11Y_ACTION_PRESS, PRISM_A11Y_ACTION_MASK_PRESS, nullptr, 0);
  }

  /* ---- IValueProvider ---- */

  HRESULT STDMETHODCALLTYPE SetValue(LPCWSTR val) override {
    if (val == nullptr) {
      return SetValueUtf16(nullptr, 0);
    }
    size_t len = std::wcslen(val);
    if (len > static_cast<size_t>(PRISM_HOST_EVENT_MAX_UTF16_LEN)) {
      if (owner_ != nullptr) {
        owner_->actions_rejected += 1;
      }
      return E_INVALIDARG;
    }
    return SetValueUtf16(reinterpret_cast<const uint16_t *>(val), static_cast<int32_t>(len));
  }

  HRESULT STDMETHODCALLTYPE get_Value(BSTR *pRetVal) override {
    if (pRetVal == nullptr) {
      return E_POINTER;
    }
    *pRetVal = nullptr;
    const prism_a11y_node_t *node = ExposedNode();
    if (node == nullptr) {
      return UIA_E_ELEMENTNOTAVAILABLE;
    }
    BSTR b = bstr_from_utf16(node->value_utf16, node->value_utf16_len);
    if (b == nullptr) {
      return E_OUTOFMEMORY;
    }
    *pRetVal = b;
    return S_OK;
  }

  HRESULT STDMETHODCALLTYPE get_IsReadOnly(BOOL *pRetVal) override {
    if (pRetVal == nullptr) {
      return E_POINTER;
    }
    const prism_a11y_node_t *node = ExposedNode();
    if (node == nullptr) {
      *pRetVal = TRUE;
      return UIA_E_ELEMENTNOTAVAILABLE;
    }
    bool editable = ((node->action_mask & PRISM_A11Y_ACTION_MASK_SET_VALUE) != 0) &&
                    ((node->state_flags & PRISM_A11Y_STATE_DISABLED) == 0);
    *pRetVal = editable ? FALSE : TRUE;
    return S_OK;
  }

  /* ---- IExpandCollapseProvider ---- */

  HRESULT STDMETHODCALLTYPE Expand(void) override {
    const prism_a11y_node_t *node = ExposedNode();
    if (node == nullptr) {
      if (owner_ != nullptr) {
        owner_->actions_rejected += 1;
      }
      return UIA_E_ELEMENTNOTAVAILABLE;
    }
    if ((node->state_flags & PRISM_A11Y_STATE_DISABLED) != 0 ||
        (node->action_mask & PRISM_A11Y_ACTION_MASK_EXPAND_COLLAPSE) == 0) {
      owner_->actions_rejected += 1;
      return UIA_E_INVALIDOPERATION;
    }
    if ((node->state_flags & PRISM_A11Y_STATE_EXPANDED) != 0) {
      return S_OK;
    }
    return DispatchAction(
        PRISM_A11Y_ACTION_EXPAND_COLLAPSE, PRISM_A11Y_ACTION_MASK_EXPAND_COLLAPSE, nullptr, 0);
  }

  HRESULT STDMETHODCALLTYPE Collapse(void) override {
    const prism_a11y_node_t *node = ExposedNode();
    if (node == nullptr) {
      if (owner_ != nullptr) {
        owner_->actions_rejected += 1;
      }
      return UIA_E_ELEMENTNOTAVAILABLE;
    }
    if ((node->state_flags & PRISM_A11Y_STATE_DISABLED) != 0 ||
        (node->action_mask & PRISM_A11Y_ACTION_MASK_EXPAND_COLLAPSE) == 0) {
      owner_->actions_rejected += 1;
      return UIA_E_INVALIDOPERATION;
    }
    if ((node->state_flags & PRISM_A11Y_STATE_EXPANDED) == 0) {
      return S_OK;
    }
    return DispatchAction(
        PRISM_A11Y_ACTION_EXPAND_COLLAPSE, PRISM_A11Y_ACTION_MASK_EXPAND_COLLAPSE, nullptr, 0);
  }

  HRESULT STDMETHODCALLTYPE get_ExpandCollapseState(ExpandCollapseState *pRetVal) override {
    if (pRetVal == nullptr) {
      return E_POINTER;
    }
    *pRetVal = ExpandCollapseState_LeafNode;
    const prism_a11y_node_t *node = ExposedNode();
    if (node == nullptr) {
      return UIA_E_ELEMENTNOTAVAILABLE;
    }
    if ((node->state_flags & PRISM_A11Y_STATE_EXPANDABLE) == 0) {
      *pRetVal = ExpandCollapseState_LeafNode;
    } else if ((node->state_flags & PRISM_A11Y_STATE_EXPANDED) != 0) {
      *pRetVal = ExpandCollapseState_Expanded;
    } else {
      *pRetVal = ExpandCollapseState_Collapsed;
    }
    return S_OK;
  }

  /* ---- IScrollItemProvider ---- */

  HRESULT STDMETHODCALLTYPE ScrollIntoView(void) override {
    return DispatchAction(
        PRISM_A11Y_ACTION_SCROLL_INTO_VIEW,
        PRISM_A11Y_ACTION_MASK_SCROLL_INTO_VIEW,
        nullptr,
        0);
  }

  /* ---- IGridProvider ---- */

  HRESULT STDMETHODCALLTYPE GetItem(
      int row,
      int column,
      IRawElementProviderSimple **pRetVal) override {
    if (pRetVal == nullptr) {
      return E_POINTER;
    }
    *pRetVal = nullptr;
    const prism_a11y_node_t *node = ExposedNode();
    if (node == nullptr || owner_ == nullptr) {
      return UIA_E_ELEMENTNOTAVAILABLE;
    }
    if (row < 0 || column < 0) {
      return E_INVALIDARG;
    }
    if (node->children != nullptr) {
      for (int32_t i = 0; i < node->child_count; i++) {
        int32_t cid = node->children[i];
        if (!prism_a11y_tree_is_exposed(&owner_->tree, cid)) {
          continue;
        }
        const prism_a11y_node_t *child = prism_a11y_tree_find(&owner_->tree, cid);
        if (child == nullptr || child->row_index != row) {
          continue;
        }
        if (node->role == PRISM_A11Y_ROLE_LIST) {
          if (column == 0) {
            PrismUiaNodeProvider *p = lookup_provider_for_id(owner_, cid);
            if (p != nullptr) {
              *pRetVal = static_cast<IRawElementProviderSimple *>(p);
              p->AddRef();
            }
          }
          return S_OK;
        }
        /* Table row: locate exposed cell at matching col_index. */
        if (child->children != nullptr) {
          for (int32_t j = 0; j < child->child_count; j++) {
            int32_t cell_id = child->children[j];
            if (!prism_a11y_tree_is_exposed(&owner_->tree, cell_id)) {
              continue;
            }
            const prism_a11y_node_t *cell = prism_a11y_tree_find(&owner_->tree, cell_id);
            if (cell != nullptr && cell->col_index == column) {
              PrismUiaNodeProvider *p = lookup_provider_for_id(owner_, cell_id);
              if (p != nullptr) {
                *pRetVal = static_cast<IRawElementProviderSimple *>(p);
                p->AddRef();
              }
              return S_OK;
            }
          }
        }
        return S_OK;
      }
    }
    return S_OK;
  }

  HRESULT STDMETHODCALLTYPE get_RowCount(int *pRetVal) override {
    if (pRetVal == nullptr) {
      return E_POINTER;
    }
    *pRetVal = 0;
    const prism_a11y_node_t *node = ExposedNode();
    if (node == nullptr) {
      return UIA_E_ELEMENTNOTAVAILABLE;
    }
    *pRetVal = (node->row_count >= 0) ? static_cast<int>(node->row_count) : 0;
    return S_OK;
  }

  HRESULT STDMETHODCALLTYPE get_ColumnCount(int *pRetVal) override {
    if (pRetVal == nullptr) {
      return E_POINTER;
    }
    *pRetVal = 0;
    const prism_a11y_node_t *node = ExposedNode();
    if (node == nullptr) {
      return UIA_E_ELEMENTNOTAVAILABLE;
    }
    if (node->col_count >= 0) {
      *pRetVal = static_cast<int>(node->col_count);
    } else if (node->role == PRISM_A11Y_ROLE_LIST) {
      *pRetVal = 1;
    } else {
      *pRetVal = 0;
    }
    return S_OK;
  }

  /* ---- IGridItemProvider ---- */

  HRESULT STDMETHODCALLTYPE get_Row(int *pRetVal) override {
    if (pRetVal == nullptr) {
      return E_POINTER;
    }
    *pRetVal = 0;
    const prism_a11y_node_t *node = ExposedNode();
    if (node == nullptr) {
      return UIA_E_ELEMENTNOTAVAILABLE;
    }
    *pRetVal = (node->row_index >= 0) ? static_cast<int>(node->row_index) : 0;
    return S_OK;
  }

  HRESULT STDMETHODCALLTYPE get_Column(int *pRetVal) override {
    if (pRetVal == nullptr) {
      return E_POINTER;
    }
    *pRetVal = 0;
    const prism_a11y_node_t *node = ExposedNode();
    if (node == nullptr) {
      return UIA_E_ELEMENTNOTAVAILABLE;
    }
    *pRetVal = (node->col_index >= 0) ? static_cast<int>(node->col_index) : 0;
    return S_OK;
  }

  HRESULT STDMETHODCALLTYPE get_RowSpan(int *pRetVal) override {
    if (pRetVal == nullptr) {
      return E_POINTER;
    }
    if (ExposedNode() == nullptr) {
      *pRetVal = 0;
      return UIA_E_ELEMENTNOTAVAILABLE;
    }
    *pRetVal = 1;
    return S_OK;
  }

  HRESULT STDMETHODCALLTYPE get_ColumnSpan(int *pRetVal) override {
    if (pRetVal == nullptr) {
      return E_POINTER;
    }
    if (ExposedNode() == nullptr) {
      *pRetVal = 0;
      return UIA_E_ELEMENTNOTAVAILABLE;
    }
    *pRetVal = 1;
    return S_OK;
  }

  HRESULT STDMETHODCALLTYPE get_ContainingGrid(
      IRawElementProviderSimple **pRetVal) override {
    if (pRetVal == nullptr) {
      return E_POINTER;
    }
    *pRetVal = nullptr;
    const prism_a11y_node_t *node = ExposedNode();
    if (node == nullptr || owner_ == nullptr) {
      return UIA_E_ELEMENTNOTAVAILABLE;
    }
    int32_t cur = node->parent_id;
    for (int32_t depth = 0; depth < 64 && cur >= 1; depth++) {
      if (!prism_a11y_tree_is_exposed(&owner_->tree, cur)) {
        break;
      }
      const prism_a11y_node_t *anc = prism_a11y_tree_find(&owner_->tree, cur);
      if (anc == nullptr) {
        break;
      }
      if (anc->role == PRISM_A11Y_ROLE_TABLE || anc->role == PRISM_A11Y_ROLE_LIST) {
        PrismUiaNodeProvider *p = lookup_provider_for_id(owner_, cur);
        if (p != nullptr) {
          *pRetVal = static_cast<IRawElementProviderSimple *>(p);
          p->AddRef();
        }
        return S_OK;
      }
      cur = anc->parent_id;
    }
    return S_OK;
  }

  /* ---- ITextProvider ---- */

  HRESULT STDMETHODCALLTYPE GetSelection(SAFEARRAY **pRetVal) override {
    if (pRetVal == nullptr) {
      return E_POINTER;
    }
    *pRetVal = nullptr;
    const prism_a11y_node_t *node = ExposedNode();
    if (node == nullptr) {
      return UIA_E_ELEMENTNOTAVAILABLE;
    }
    int32_t len = (node->value_utf16_len > 0) ? node->value_utf16_len : 0;
    int32_t s = node->selection_start;
    int32_t e = node->selection_end;
    int32_t lo = (s <= e) ? s : e;
    int32_t hi = (s <= e) ? e : s;
    if (lo < 0) lo = 0;
    if (lo > len) lo = len;
    if (hi < lo) hi = lo;
    if (hi > len) hi = len;

    SAFEARRAY *sa = SafeArrayCreateVector(VT_UNKNOWN, 0, 1);
    if (sa == nullptr) {
      return E_OUTOFMEMORY;
    }
    PrismUiaTextRangeProvider *range = new (std::nothrow) PrismUiaTextRangeProvider(this, lo, hi);
    if (range == nullptr) {
      SafeArrayDestroy(sa);
      return E_OUTOFMEMORY;
    }
    LONG idx = 0;
    IUnknown *unk = static_cast<IUnknown *>(range);
    HRESULT hr = SafeArrayPutElement(sa, &idx, unk);
    range->Release(); /* SafeArrayPutElement AddRefs VT_UNKNOWN; drop our initial ref. */
    if (FAILED(hr)) {
      SafeArrayDestroy(sa);
      return hr;
    }
    *pRetVal = sa;
    return S_OK;
  }

  HRESULT STDMETHODCALLTYPE GetVisibleRanges(SAFEARRAY **pRetVal) override {
    if (pRetVal == nullptr) {
      return E_POINTER;
    }
    *pRetVal = nullptr;
    const prism_a11y_node_t *node = ExposedNode();
    if (node == nullptr) {
      return UIA_E_ELEMENTNOTAVAILABLE;
    }
    int32_t len = (node->value_utf16_len > 0) ? node->value_utf16_len : 0;
    SAFEARRAY *sa = SafeArrayCreateVector(VT_UNKNOWN, 0, 1);
    if (sa == nullptr) {
      return E_OUTOFMEMORY;
    }
    PrismUiaTextRangeProvider *range = new (std::nothrow) PrismUiaTextRangeProvider(this, 0, len);
    if (range == nullptr) {
      SafeArrayDestroy(sa);
      return E_OUTOFMEMORY;
    }
    LONG idx = 0;
    IUnknown *unk = static_cast<IUnknown *>(range);
    HRESULT hr = SafeArrayPutElement(sa, &idx, unk);
    range->Release();
    if (FAILED(hr)) {
      SafeArrayDestroy(sa);
      return hr;
    }
    *pRetVal = sa;
    return S_OK;
  }

  HRESULT STDMETHODCALLTYPE RangeFromChild(
      IRawElementProviderSimple *childElement,
      ITextRangeProvider **pRetVal) override {
    (void)childElement;
    return get_DocumentRange(pRetVal);
  }

  HRESULT STDMETHODCALLTYPE RangeFromPoint(
      UiaPoint point,
      ITextRangeProvider **pRetVal) override {
    (void)point;
    if (pRetVal == nullptr) {
      return E_POINTER;
    }
    *pRetVal = nullptr;
    const prism_a11y_node_t *node = ExposedNode();
    if (node == nullptr) {
      return UIA_E_ELEMENTNOTAVAILABLE;
    }
    int32_t len = (node->value_utf16_len > 0) ? node->value_utf16_len : 0;
    int32_t pos = node->selection_end;
    if (pos < 0) pos = 0;
    if (pos > len) pos = len;
    PrismUiaTextRangeProvider *range = new (std::nothrow) PrismUiaTextRangeProvider(this, pos, pos);
    if (range == nullptr) {
      return E_OUTOFMEMORY;
    }
    *pRetVal = static_cast<ITextRangeProvider *>(range);
    return S_OK;
  }

  HRESULT STDMETHODCALLTYPE get_DocumentRange(ITextRangeProvider **pRetVal) override {
    if (pRetVal == nullptr) {
      return E_POINTER;
    }
    *pRetVal = nullptr;
    const prism_a11y_node_t *node = ExposedNode();
    if (node == nullptr) {
      return UIA_E_ELEMENTNOTAVAILABLE;
    }
    int32_t len = (node->value_utf16_len > 0) ? node->value_utf16_len : 0;
    PrismUiaTextRangeProvider *range = new (std::nothrow) PrismUiaTextRangeProvider(this, 0, len);
    if (range == nullptr) {
      return E_OUTOFMEMORY;
    }
    *pRetVal = static_cast<ITextRangeProvider *>(range);
    return S_OK;
  }

  HRESULT STDMETHODCALLTYPE get_SupportedTextSelection(
      SupportedTextSelection *pRetVal) override {
    if (pRetVal == nullptr) {
      return E_POINTER;
    }
    if (ExposedNode() == nullptr) {
      *pRetVal = SupportedTextSelection_None;
      return UIA_E_ELEMENTNOTAVAILABLE;
    }
    *pRetVal = SupportedTextSelection_Single;
    return S_OK;
  }

 private:
  volatile LONG ref_count_;
  prism_windows_a11y_t *owner_;
  int32_t node_id_;
  HWND cached_hwnd_;
  bool is_root_;
  bool disconnecting_;
};

/* ---- PrismUiaTextRangeProvider implementation ---- */

PrismUiaTextRangeProvider::PrismUiaTextRangeProvider(
    PrismUiaNodeProvider *owner_node,
    int32_t start,
    int32_t end)
    : ref_count_(1), node_provider_(owner_node), start_(start), end_(end) {
  if (node_provider_ != nullptr) {
    node_provider_->AddRef();
  }
  InterlockedIncrement(&g_prism_uia_live_providers);
}

PrismUiaTextRangeProvider::~PrismUiaTextRangeProvider() {
  if (node_provider_ != nullptr) {
    node_provider_->Release();
    node_provider_ = nullptr;
  }
  InterlockedDecrement(&g_prism_uia_live_providers);
}

HRESULT STDMETHODCALLTYPE PrismUiaTextRangeProvider::QueryInterface(
    REFIID riid,
    void **ppvObject) {
  if (ppvObject == nullptr) {
    return E_POINTER;
  }
  *ppvObject = nullptr;
  if (IsEqualIID(riid, __uuidof(IUnknown)) ||
      IsEqualIID(riid, __uuidof(ITextRangeProvider))) {
    *ppvObject = static_cast<ITextRangeProvider *>(this);
  } else if (IsEqualIID(riid, kPrismUiaTextRangeInternalIid)) {
    *ppvObject = static_cast<void *>(this);
  } else {
    return E_NOINTERFACE;
  }
  AddRef();
  return S_OK;
}

ULONG STDMETHODCALLTYPE PrismUiaTextRangeProvider::AddRef(void) {
  return static_cast<ULONG>(InterlockedIncrement(&ref_count_));
}

ULONG STDMETHODCALLTYPE PrismUiaTextRangeProvider::Release(void) {
  ULONG next = static_cast<ULONG>(InterlockedDecrement(&ref_count_));
  if (next == 0) {
    delete this;
  }
  return next;
}

HRESULT STDMETHODCALLTYPE PrismUiaTextRangeProvider::Clone(ITextRangeProvider **pRetVal) {
  if (pRetVal == nullptr) {
    return E_POINTER;
  }
  *pRetVal = nullptr;
  if (node_provider_ == nullptr || node_provider_->ExposedNode() == nullptr) {
    return UIA_E_ELEMENTNOTAVAILABLE;
  }
  PrismUiaTextRangeProvider *copy =
      new (std::nothrow) PrismUiaTextRangeProvider(node_provider_, start_, end_);
  if (copy == nullptr) {
    return E_OUTOFMEMORY;
  }
  *pRetVal = static_cast<ITextRangeProvider *>(copy);
  return S_OK;
}

HRESULT STDMETHODCALLTYPE PrismUiaTextRangeProvider::Compare(
    ITextRangeProvider *range,
    BOOL *pRetVal) {
  if (pRetVal == nullptr) {
    return E_POINTER;
  }
  *pRetVal = FALSE;
  if (range == nullptr) {
    return E_INVALIDARG;
  }
  void *raw = nullptr;
  if (FAILED(range->QueryInterface(kPrismUiaTextRangeInternalIid, &raw)) || raw == nullptr) {
    return S_OK;
  }
  PrismUiaTextRangeProvider *other = static_cast<PrismUiaTextRangeProvider *>(raw);
  *pRetVal = (other->node_provider_ == node_provider_ &&
              other->start_ == start_ &&
              other->end_ == end_)
                 ? TRUE
                 : FALSE;
  other->Release();
  return S_OK;
}

HRESULT STDMETHODCALLTYPE PrismUiaTextRangeProvider::CompareEndpoints(
    TextPatternRangeEndpoint endpoint,
    ITextRangeProvider *targetRange,
    TextPatternRangeEndpoint targetEndpoint,
    int *pRetVal) {
  if (pRetVal == nullptr) {
    return E_POINTER;
  }
  *pRetVal = 0;
  if (targetRange == nullptr) {
    return E_INVALIDARG;
  }
  void *raw = nullptr;
  if (FAILED(targetRange->QueryInterface(kPrismUiaTextRangeInternalIid, &raw)) || raw == nullptr) {
    return E_INVALIDARG;
  }
  PrismUiaTextRangeProvider *other = static_cast<PrismUiaTextRangeProvider *>(raw);
  if (other->node_provider_ != node_provider_) {
    other->Release();
    return E_INVALIDARG;
  }
  int32_t a = (endpoint == TextPatternRangeEndpoint_Start) ? start_ : end_;
  int32_t b = (targetEndpoint == TextPatternRangeEndpoint_Start) ? other->start_ : other->end_;
  *pRetVal = static_cast<int>(a - b);
  other->Release();
  return S_OK;
}

HRESULT STDMETHODCALLTYPE PrismUiaTextRangeProvider::ExpandToEnclosingUnit(TextUnit unit) {
  if (node_provider_ == nullptr) {
    return UIA_E_ELEMENTNOTAVAILABLE;
  }
  const prism_a11y_node_t *node = node_provider_->ExposedNode();
  if (node == nullptr) {
    return UIA_E_ELEMENTNOTAVAILABLE;
  }
  int32_t len = (node->value_utf16_len > 0) ? node->value_utf16_len : 0;
  if (unit == TextUnit_Document || unit == TextUnit_Paragraph || unit == TextUnit_Line) {
    start_ = 0;
    end_ = len;
  } else if (unit == TextUnit_Character) {
    if (start_ < 0) start_ = 0;
    if (start_ > len) start_ = len;
    end_ = (start_ < len) ? (start_ + 1) : len;
  }
  return S_OK;
}

HRESULT STDMETHODCALLTYPE PrismUiaTextRangeProvider::FindAttribute(
    TEXTATTRIBUTEID attributeId,
    VARIANT val,
    BOOL backward,
    ITextRangeProvider **pRetVal) {
  (void)attributeId;
  (void)val;
  (void)backward;
  if (pRetVal == nullptr) {
    return E_POINTER;
  }
  *pRetVal = nullptr;
  return S_OK;
}

HRESULT STDMETHODCALLTYPE PrismUiaTextRangeProvider::FindText(
    BSTR text,
    BOOL backward,
    BOOL ignoreCase,
    ITextRangeProvider **pRetVal) {
  (void)text;
  (void)backward;
  (void)ignoreCase;
  if (pRetVal == nullptr) {
    return E_POINTER;
  }
  *pRetVal = nullptr;
  return S_OK;
}

HRESULT STDMETHODCALLTYPE PrismUiaTextRangeProvider::GetAttributeValue(
    TEXTATTRIBUTEID attributeId,
    VARIANT *pRetVal) {
  (void)attributeId;
  if (pRetVal == nullptr) {
    return E_POINTER;
  }
  VariantInit(pRetVal);
  IUnknown *not_supported = nullptr;
  if (UiaGetReservedNotSupportedValue(&not_supported) == S_OK && not_supported != nullptr) {
    pRetVal->vt = VT_UNKNOWN;
    pRetVal->punkVal = not_supported;
  }
  return S_OK;
}

HRESULT STDMETHODCALLTYPE PrismUiaTextRangeProvider::GetBoundingRectangles(
    SAFEARRAY **pRetVal) {
  if (pRetVal == nullptr) {
    return E_POINTER;
  }
  *pRetVal = nullptr;
  if (node_provider_ == nullptr) {
    return UIA_E_ELEMENTNOTAVAILABLE;
  }
  const prism_a11y_node_t *node = node_provider_->ExposedNode();
  if (node == nullptr) {
    return UIA_E_ELEMENTNOTAVAILABLE;
  }
  UiaRect r = {};
  if (!compute_physical_screen_rect(node_provider_->Owner(), node, &r)) {
    return UIA_E_ELEMENTNOTAVAILABLE;
  }
  SAFEARRAY *sa = SafeArrayCreateVector(VT_R8, 0, 4);
  if (sa == nullptr) {
    return E_OUTOFMEMORY;
  }
  double coords[4] = {r.left, r.top, r.width, r.height};
  for (LONG i = 0; i < 4; i++) {
    HRESULT hr = SafeArrayPutElement(sa, &i, &coords[i]);
    if (FAILED(hr)) {
      SafeArrayDestroy(sa);
      return hr;
    }
  }
  *pRetVal = sa;
  return S_OK;
}

HRESULT STDMETHODCALLTYPE PrismUiaTextRangeProvider::GetEnclosingElement(
    IRawElementProviderSimple **pRetVal) {
  if (pRetVal == nullptr) {
    return E_POINTER;
  }
  *pRetVal = nullptr;
  if (node_provider_ == nullptr || node_provider_->ExposedNode() == nullptr) {
    return UIA_E_ELEMENTNOTAVAILABLE;
  }
  *pRetVal = static_cast<IRawElementProviderSimple *>(node_provider_);
  node_provider_->AddRef();
  return S_OK;
}

HRESULT STDMETHODCALLTYPE PrismUiaTextRangeProvider::GetText(int maxLength, BSTR *pRetVal) {
  if (pRetVal == nullptr) {
    return E_POINTER;
  }
  *pRetVal = nullptr;
  if (node_provider_ == nullptr) {
    return UIA_E_ELEMENTNOTAVAILABLE;
  }
  const prism_a11y_node_t *node = node_provider_->ExposedNode();
  if (node == nullptr) {
    return UIA_E_ELEMENTNOTAVAILABLE;
  }
  int32_t len = (node->value_utf16_len > 0) ? node->value_utf16_len : 0;
  int32_t lo = start_;
  int32_t hi = end_;
  if (lo < 0) lo = 0;
  if (lo > len) lo = len;
  if (hi < lo) hi = lo;
  if (hi > len) hi = len;
  int32_t count = hi - lo;
  if (maxLength >= 0 && count > maxLength) {
    count = maxLength;
  }
  BSTR b = (count > 0 && node->value_utf16 != nullptr)
               ? bstr_from_utf16(node->value_utf16 + lo, count)
               : SysAllocStringLen(L"", 0);
  if (b == nullptr) {
    return E_OUTOFMEMORY;
  }
  *pRetVal = b;
  return S_OK;
}

HRESULT STDMETHODCALLTYPE PrismUiaTextRangeProvider::Move(
    TextUnit unit,
    int count,
    int *pRetVal) {
  (void)unit;
  (void)count;
  if (pRetVal == nullptr) {
    return E_POINTER;
  }
  *pRetVal = 0;
  return S_OK;
}

HRESULT STDMETHODCALLTYPE PrismUiaTextRangeProvider::MoveEndpointByUnit(
    TextPatternRangeEndpoint endpoint,
    TextUnit unit,
    int count,
    int *pRetVal) {
  (void)endpoint;
  (void)unit;
  (void)count;
  if (pRetVal == nullptr) {
    return E_POINTER;
  }
  *pRetVal = 0;
  return S_OK;
}

HRESULT STDMETHODCALLTYPE PrismUiaTextRangeProvider::MoveEndpointByRange(
    TextPatternRangeEndpoint endpoint,
    ITextRangeProvider *targetRange,
    TextPatternRangeEndpoint targetEndpoint) {
  if (targetRange == nullptr) {
    return E_INVALIDARG;
  }
  void *raw = nullptr;
  if (FAILED(targetRange->QueryInterface(kPrismUiaTextRangeInternalIid, &raw)) || raw == nullptr) {
    return E_INVALIDARG;
  }
  PrismUiaTextRangeProvider *other = static_cast<PrismUiaTextRangeProvider *>(raw);
  if (other->node_provider_ != node_provider_) {
    other->Release();
    return E_INVALIDARG;
  }
  int32_t target_pos =
      (targetEndpoint == TextPatternRangeEndpoint_Start) ? other->start_ : other->end_;
  other->Release();
  if (endpoint == TextPatternRangeEndpoint_Start) {
    start_ = target_pos;
    if (end_ < start_) end_ = start_;
  } else {
    end_ = target_pos;
    if (start_ > end_) start_ = end_;
  }
  return S_OK;
}

HRESULT STDMETHODCALLTYPE PrismUiaTextRangeProvider::Select(void) {
  return (node_provider_ != nullptr) ? node_provider_->SetFocus() : UIA_E_ELEMENTNOTAVAILABLE;
}

HRESULT STDMETHODCALLTYPE PrismUiaTextRangeProvider::AddToSelection(void) {
  return UIA_E_INVALIDOPERATION;
}

HRESULT STDMETHODCALLTYPE PrismUiaTextRangeProvider::RemoveFromSelection(void) {
  return UIA_E_INVALIDOPERATION;
}

HRESULT STDMETHODCALLTYPE PrismUiaTextRangeProvider::ScrollIntoView(BOOL alignToTop) {
  (void)alignToTop;
  return (node_provider_ != nullptr) ? node_provider_->ScrollIntoView()
                                     : UIA_E_ELEMENTNOTAVAILABLE;
}

HRESULT STDMETHODCALLTYPE PrismUiaTextRangeProvider::GetChildren(SAFEARRAY **pRetVal) {
  if (pRetVal == nullptr) {
    return E_POINTER;
  }
  *pRetVal = SafeArrayCreateVector(VT_UNKNOWN, 0, 0);
  return (*pRetVal != nullptr) ? S_OK : E_OUTOFMEMORY;
}

/* ---- C11 mirror tree hooks (D-04: zero OS UIA calls inside callback!) ---- */

static void win_a11y_hook_on_tree_reset(void *user_data) {
  prism_windows_a11y_t *a11y = static_cast<prism_windows_a11y_t *>(user_data);
  if (a11y == nullptr) {
    return;
  }
  for (auto &kv : a11y->providers) {
    if (kv.second != nullptr) {
      kv.second->Invalidate();
      a11y->pending_disconnect.push_back(kv.second);
    }
  }
  a11y->providers.clear();
}

static void win_a11y_hook_on_node_upsert(
    void *user_data,
    const prism_a11y_node_t *node,
    int32_t is_new) {
  (void)is_new;
  prism_windows_a11y_t *a11y = static_cast<prism_windows_a11y_t *>(user_data);
  if (a11y == nullptr || node == nullptr || node->node_id < 1) {
    return;
  }
  HWND hwnd = (a11y->host != nullptr) ? prism_windows_host_get_hwnd(a11y->host) : nullptr;
  bool is_root = (node->parent_id == 0 || node->role == PRISM_A11Y_ROLE_WINDOW);
  auto it = a11y->providers.find(node->node_id);
  if (it == a11y->providers.end()) {
    PrismUiaNodeProvider *provider =
        new (std::nothrow) PrismUiaNodeProvider(a11y, node->node_id, hwnd, is_root);
    if (provider != nullptr) {
      a11y->providers.emplace(node->node_id, provider);
    }
  } else if (it->second != nullptr) {
    it->second->SetIsRoot(is_root);
    it->second->SetCachedHwnd(hwnd);
  }
}

static void win_a11y_hook_on_node_remove(void *user_data, int32_t node_id) {
  prism_windows_a11y_t *a11y = static_cast<prism_windows_a11y_t *>(user_data);
  if (a11y == nullptr || node_id < 1) {
    return;
  }
  auto it = a11y->providers.find(node_id);
  if (it != a11y->providers.end()) {
    PrismUiaNodeProvider *provider = it->second;
    a11y->providers.erase(it);
    if (provider != nullptr) {
      provider->Invalidate();
      a11y->pending_disconnect.push_back(provider);
    }
  }
}

static void win_a11y_hook_on_focus_changed(
    void *user_data,
    int32_t previous_id,
    int32_t current_id) {
  prism_windows_a11y_t *a11y = static_cast<prism_windows_a11y_t *>(user_data);
  if (a11y == nullptr) {
    return;
  }
  prism_windows_a11y_focus_notif_t rec = {};
  rec.previous_id = previous_id;
  rec.current_id = current_id;
  rec.uia_hr = static_cast<int32_t>(S_OK);
  a11y->pending_focus.push_back(rec);
}

static void win_a11y_hook_on_modal_changed(
    void *user_data,
    int32_t previous_modal_id,
    int32_t current_modal_id) {
  (void)previous_modal_id;
  (void)current_modal_id;
  prism_windows_a11y_t *a11y = static_cast<prism_windows_a11y_t *>(user_data);
  if (a11y == nullptr) {
    return;
  }
  a11y->pending_modal_notification = 1;
}

static void disconnect_one_provider(prism_windows_a11y_t *a11y, PrismUiaNodeProvider *p) {
  if (p == nullptr) {
    return;
  }
  int32_t nid = p->RawNodeId();
  p->BeginDisconnect();
  HRESULT dhr = UiaDisconnectProvider(static_cast<IRawElementProviderSimple *>(p));
  p->EndDisconnectAndInvalidate();
  ULONG rem = p->Release();
  if (rem > 0 && a11y != nullptr) {
    std::fprintf(
        stderr,
        "[prism-win-a11y] post-disconnect ref=%lu node_id=%d dhr=0x%08lx listening=%d wm_getobj=%d focus_posted=%d\n",
        static_cast<unsigned long>(rem),
        nid,
        static_cast<unsigned long>(dhr),
        UiaClientsAreListening() ? 1 : 0,
        a11y->wm_getobject_count,
        a11y->focus_notifications_posted);
  }
}

static void drain_pending_disconnect(prism_windows_a11y_t *a11y) {
  if (a11y == nullptr || a11y->pending_disconnect.empty()) {
    return;
  }
  std::vector<PrismUiaNodeProvider *> batch;
  batch.swap(a11y->pending_disconnect);
  std::vector<PrismUiaNodeProvider *> roots;
  for (PrismUiaNodeProvider *p : batch) {
    if (p == nullptr) {
      continue;
    }
    if (p->IsRootFlag()) {
      roots.push_back(p);
    } else {
      disconnect_one_provider(a11y, p);
    }
  }
  for (PrismUiaNodeProvider *r : roots) {
    disconnect_one_provider(a11y, r);
  }
}

/* ---- Public / Host lifecycle API ---- */

prism_windows_a11y_t *prism_windows_a11y_create(prism_windows_host_t *host) {
  if (host == nullptr) {
    return nullptr;
  }
  prism_windows_a11y_t *a11y = new (std::nothrow) prism_windows_a11y();
  if (a11y == nullptr) {
    return nullptr;
  }
  a11y->host = host;
  a11y->pending_modal_notification = 0;
  a11y->in_flush = 0;
  a11y->focus_observer = nullptr;
  a11y->focus_observer_ctx = nullptr;
  a11y->update_calls = 0;
  a11y->decode_errors = 0;
  a11y->wm_getobject_count = 0;
  a11y->focus_notifications_posted = 0;
  a11y->actions_dispatched = 0;
  a11y->actions_rejected = 0;
  a11y->reentrancy_errors = 0;

  prism_a11y_tree_hooks_t hooks;
  std::memset(&hooks, 0, sizeof(hooks));
  hooks.user_data = a11y;
  hooks.on_tree_reset = win_a11y_hook_on_tree_reset;
  hooks.on_node_upsert = win_a11y_hook_on_node_upsert;
  hooks.on_node_remove = win_a11y_hook_on_node_remove;
  hooks.on_focus_changed = win_a11y_hook_on_focus_changed;
  hooks.on_modal_changed = win_a11y_hook_on_modal_changed;
  prism_a11y_tree_init(&a11y->tree, &hooks);
  return a11y;
}

void prism_windows_a11y_on_update(
    prism_windows_a11y_t *a11y,
    uint64_t window_handle,
    const uint8_t *update_bytes,
    int32_t update_len) {
  if (a11y == nullptr || a11y->host == nullptr) {
    return;
  }
  uint64_t expected = prism_windows_host_get_window_handle(a11y->host);
  if (expected != PRISM_INVALID_WINDOW_HANDLE && window_handle != expected) {
    prism_windows_host_note_wrong_handle_callback(a11y->host);
    return;
  }
  a11y->update_calls += 1;
  if (update_bytes == nullptr || update_len <= 0) {
    a11y->decode_errors += 1;
    return;
  }
  int32_t err_off = 0;
  int32_t rc = prism_a11y_tree_apply_bytes(
      &a11y->tree, update_bytes, static_cast<size_t>(update_len), &err_off);
  if (rc != PRISM_OK) {
    a11y->decode_errors += 1;
  }
}

void prism_windows_a11y_flush_notifications(prism_windows_a11y_t *a11y) {
  if (a11y == nullptr || a11y->in_flush) {
    return;
  }
  a11y->in_flush = 1;

  drain_pending_disconnect(a11y);

  if (a11y->host == nullptr || prism_windows_host_is_closed_or_destroyed(a11y->host)) {
    a11y->pending_focus.clear();
    a11y->pending_modal_notification = 0;
    a11y->in_flush = 0;
    return;
  }

  while ((!a11y->pending_focus.empty() ||
          a11y->pending_modal_notification != 0 ||
          !a11y->pending_disconnect.empty()) &&
         a11y->host != nullptr &&
         !prism_windows_host_is_closed_or_destroyed(a11y->host)) {
    drain_pending_disconnect(a11y);

    int32_t modal_changed = a11y->pending_modal_notification;
    a11y->pending_modal_notification = 0;

    std::vector<prism_windows_a11y_focus_notif_t> batch;
    batch.swap(a11y->pending_focus);

    if (modal_changed != 0) {
      PrismUiaNodeProvider *root = lookup_exposed_root(a11y);
      if (root != nullptr) {
        root->AddRef();
        (void)UiaRaiseStructureChangedEvent(
            static_cast<IRawElementProviderSimple *>(root),
            StructureChangeType_ChildrenInvalidated,
            nullptr,
            0);
        root->Release();
      }
    }

    for (const prism_windows_a11y_focus_notif_t &ev : batch) {
      if (a11y->host == nullptr || prism_windows_host_is_closed_or_destroyed(a11y->host)) {
        break;
      }
      PrismUiaNodeProvider *target = nullptr;
      if (ev.current_id >= 1 && prism_a11y_tree_is_exposed(&a11y->tree, ev.current_id)) {
        target = lookup_provider_for_id(a11y, ev.current_id);
      }
      if (target == nullptr) {
        target = lookup_exposed_root(a11y);
      }
      if (target != nullptr) {
        target->AddRef();
        IRawElementProviderSimple *simple = static_cast<IRawElementProviderSimple *>(target);
        HRESULT hr = UiaRaiseAutomationEvent(simple, UIA_AutomationFocusChangedEventId);
        a11y->focus_notifications_posted += 1;

        prism_windows_a11y_focus_notif_t posted = {};
        posted.previous_id = ev.previous_id;
        posted.current_id = ev.current_id;
        posted.uia_hr = static_cast<int32_t>(hr);
        a11y->posted_focus.push_back(posted);

        if (a11y->focus_observer != nullptr) {
          a11y->focus_observer(
              a11y->focus_observer_ctx, ev.previous_id, ev.current_id, hr, simple);
        }
        target->Release();
      }
    }
  }

  drain_pending_disconnect(a11y);
  a11y->in_flush = 0;
}

void prism_windows_a11y_teardown_tree(prism_windows_a11y_t *a11y) {
  if (a11y == nullptr) {
    return;
  }
  a11y->pending_focus.clear();
  a11y->pending_modal_notification = 0;
  /*
   * Disconnect all non-root providers first while root and HWND remain resolvable,
   * then disconnect the root provider last before clearing the mirror tree (D-07).
   */
  std::vector<PrismUiaNodeProvider *> non_roots;
  std::vector<PrismUiaNodeProvider *> roots;
  for (auto &kv : a11y->providers) {
    if (kv.second == nullptr) {
      continue;
    }
    if (kv.second->IsRootFlag()) {
      roots.push_back(kv.second);
    } else {
      non_roots.push_back(kv.second);
    }
  }
  for (PrismUiaNodeProvider *p : non_roots) {
    a11y->providers.erase(p->RawNodeId());
    a11y->pending_disconnect.push_back(p);
  }
  drain_pending_disconnect(a11y);

  for (PrismUiaNodeProvider *r : roots) {
    a11y->providers.erase(r->RawNodeId());
    a11y->pending_disconnect.push_back(r);
  }
  a11y->providers.clear();
  drain_pending_disconnect(a11y);

  prism_a11y_tree_clear(&a11y->tree);
  drain_pending_disconnect(a11y);

  /* Pump any queued non-blocking STA cleanup messages from UIAutomationCore. */
  MSG msg = {};
  for (int i = 0; i < 64 && PeekMessageW(&msg, nullptr, 0, 0, PM_REMOVE); i++) {
    TranslateMessage(&msg);
    DispatchMessageW(&msg);
  }
}

void prism_windows_a11y_destroy(prism_windows_a11y_t *a11y) {
  if (a11y == nullptr) {
    return;
  }
  prism_windows_a11y_teardown_tree(a11y);
  prism_a11y_tree_destroy(&a11y->tree);
  a11y->host = nullptr;
  delete a11y;
}

LRESULT prism_windows_a11y_handle_wm_getobject(
    prism_windows_a11y_t *a11y,
    HWND hwnd,
    WPARAM wparam,
    LPARAM lparam) {
  if (a11y == nullptr || a11y->host == nullptr ||
      prism_windows_host_is_closed_or_destroyed(a11y->host) || hwnd == nullptr) {
    return 0;
  }
  if (static_cast<long>(lparam) != static_cast<long>(UiaRootObjectId)) {
    return 0;
  }
  PrismUiaNodeProvider *root = lookup_exposed_root(a11y);
  if (root == nullptr) {
    return 0;
  }
  root->AddRef();
  a11y->wm_getobject_count += 1;
  LRESULT lr = UiaReturnRawElementProvider(
      hwnd, wparam, lparam, static_cast<IRawElementProviderSimple *>(root));
  root->Release();
  return lr;
}

HRESULT prism_windows_a11y_get_root_provider(
    prism_windows_a11y_t *a11y,
    IRawElementProviderFragmentRoot **out_root) {
  if (out_root == nullptr) {
    return E_POINTER;
  }
  *out_root = nullptr;
  PrismUiaNodeProvider *root = lookup_exposed_root(a11y);
  if (root == nullptr) {
    return UIA_E_ELEMENTNOTAVAILABLE;
  }
  *out_root = static_cast<IRawElementProviderFragmentRoot *>(root);
  root->AddRef();
  return S_OK;
}

HRESULT prism_windows_a11y_get_provider_for_node_id(
    prism_windows_a11y_t *a11y,
    int32_t node_id,
    IRawElementProviderSimple **out_provider) {
  if (out_provider == nullptr) {
    return E_POINTER;
  }
  *out_provider = nullptr;
  if (a11y == nullptr || a11y->host == nullptr ||
      prism_windows_host_is_closed_or_destroyed(a11y->host)) {
    return UIA_E_ELEMENTNOTAVAILABLE;
  }
  if (!prism_a11y_tree_is_exposed(&a11y->tree, node_id)) {
    return UIA_E_ELEMENTNOTAVAILABLE;
  }
  PrismUiaNodeProvider *p = lookup_provider_for_id(a11y, node_id);
  if (p == nullptr) {
    return UIA_E_ELEMENTNOTAVAILABLE;
  }
  *out_provider = static_cast<IRawElementProviderSimple *>(p);
  p->AddRef();
  return S_OK;
}

HRESULT prism_windows_a11y_value_provider_set_bstr(
    IValueProvider *value_provider,
    BSTR value_bstr) {
  if (value_provider == nullptr) {
    return E_INVALIDARG;
  }
  void *raw = nullptr;
  if (FAILED(value_provider->QueryInterface(kPrismUiaNodeInternalIid, &raw)) || raw == nullptr) {
    return value_provider->SetValue(value_bstr);
  }
  PrismUiaNodeProvider *node_provider = static_cast<PrismUiaNodeProvider *>(raw);
  UINT ulen = (value_bstr != nullptr) ? SysStringLen(value_bstr) : 0U;
  HRESULT hr = node_provider->SetValueUtf16(
      (ulen > 0U) ? reinterpret_cast<const uint16_t *>(value_bstr) : nullptr,
      static_cast<int32_t>(ulen));
  node_provider->Release();
  return hr;
}

int32_t prism_windows_a11y_provider_node_id(IRawElementProviderSimple *provider) {
  if (provider == nullptr) {
    return 0;
  }
  void *raw = nullptr;
  if (FAILED(provider->QueryInterface(kPrismUiaNodeInternalIid, &raw)) || raw == nullptr) {
    return 0;
  }
  PrismUiaNodeProvider *node_provider = static_cast<PrismUiaNodeProvider *>(raw);
  int32_t nid = node_provider->NodeId();
  node_provider->Release();
  return nid;
}

const prism_a11y_tree_t *prism_windows_a11y_get_tree(const prism_windows_a11y_t *a11y) {
  return (a11y != nullptr) ? &a11y->tree : nullptr;
}

prism_windows_a11y_stats_t prism_windows_a11y_get_stats(const prism_windows_a11y_t *a11y) {
  prism_windows_a11y_stats_t st;
  std::memset(&st, 0, sizeof(st));
  if (a11y == nullptr) {
    return st;
  }
  st.update_calls = a11y->update_calls;
  st.decode_errors = a11y->decode_errors;
  st.live_node_count = prism_a11y_tree_live_count(&a11y->tree);
  st.exposed_node_count = prism_a11y_tree_exposed_count(&a11y->tree);
  st.provider_live_count = static_cast<int32_t>(a11y->providers.size());
  st.wm_getobject_count = a11y->wm_getobject_count;
  st.focus_notifications_posted = a11y->focus_notifications_posted;
  st.actions_dispatched = a11y->actions_dispatched;
  st.actions_rejected = a11y->actions_rejected;
  st.reentrancy_errors = a11y->reentrancy_errors;
  return st;
}

void prism_windows_a11y_set_focus_observer(
    prism_windows_a11y_t *a11y,
    prism_windows_a11y_focus_observer_fn observer,
    void *ctx) {
  if (a11y == nullptr) {
    return;
  }
  a11y->focus_observer = observer;
  a11y->focus_observer_ctx = ctx;
}

int32_t prism_windows_a11y_get_focus_notification_count(const prism_windows_a11y_t *a11y) {
  return (a11y != nullptr) ? static_cast<int32_t>(a11y->posted_focus.size()) : 0;
}

int32_t prism_windows_a11y_get_focus_notification(
    const prism_windows_a11y_t *a11y,
    int32_t index,
    prism_windows_a11y_focus_notif_t *out_notif) {
  if (a11y == nullptr || out_notif == nullptr || index < 0 ||
      static_cast<size_t>(index) >= a11y->posted_focus.size()) {
    return PRISM_ERR_INVALID_ARG;
  }
  *out_notif = a11y->posted_focus[static_cast<size_t>(index)];
  return PRISM_OK;
}

void prism_windows_a11y_clear_focus_notifications(prism_windows_a11y_t *a11y) {
  if (a11y != nullptr) {
    a11y->posted_focus.clear();
  }
}

#endif /* _WIN32 */
