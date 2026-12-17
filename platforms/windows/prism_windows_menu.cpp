#include "prism_windows_menu.h"
#include "prism_windows_a11y.h"

#ifdef _WIN32

#include <cstdlib>
#include <cstring>
#include <new>
#include <string>
#include <unordered_map>
#include <utility>
#include <vector>

static volatile LONG g_prism_windows_hmenu_live = 0;
static volatile LONG g_prism_windows_haccel_live = 0;

struct prism_windows_menu {
  prism_windows_host_t *host;
  prism_menu_tree_t tree;

  /* Owned Win32 HMENU & HACCEL handles. Every HMENU is detached via RemoveMenu before DestroyMenu. */
  HMENU root_hmenu;
  HACCEL haccel;
  std::unordered_map<int32_t, HMENU> submenus;
  std::unordered_map<int32_t, std::vector<int32_t>> container_children; /* 0 = root_hmenu, >0 = submenu item_id */
  std::unordered_map<int32_t, std::pair<int32_t, UINT>> item_locations; /* item_id -> (parent_key, pos) */
  int32_t local_hmenu_live;
  int32_t local_haccel_live;
  int32_t attached_to_hwnd;

  /* Deferred sync state accumulated inside on_menu_update (strictly non-reentrant: 0 Win32 calls). */
  std::vector<int32_t> dirty_items;
  std::vector<int32_t> removed_items;
  int32_t pending_full_reset;
  int32_t pending_structure_sync;
  int32_t pending_all_states_refresh;
  int32_t needs_flush;
  int32_t in_flush;

  /* Telemetry */
  int32_t update_calls;
  int32_t decode_errors;
  int32_t hmenu_create_count;
  int32_t full_rebuild_count;
  int32_t incremental_sync_count;
  int32_t commands_dispatched;
  int32_t commands_rejected;
  int32_t reentrancy_errors;
};

static void append_unique_id(std::vector<int32_t> &vec, int32_t value) {
  if (value < 1) {
    return;
  }
  for (int32_t existing : vec) {
    if (existing == value) {
      return;
    }
  }
  vec.push_back(value);
}

static HMENU tracked_create_menu(prism_windows_menu_t *menu) {
  HMENU h = CreateMenu();
  if (h != nullptr) {
    InterlockedIncrement(&g_prism_windows_hmenu_live);
    menu->local_hmenu_live += 1;
    menu->hmenu_create_count += 1;
  }
  return h;
}

static HMENU tracked_create_popup_menu(prism_windows_menu_t *menu) {
  HMENU h = CreatePopupMenu();
  if (h != nullptr) {
    InterlockedIncrement(&g_prism_windows_hmenu_live);
    menu->local_hmenu_live += 1;
    menu->hmenu_create_count += 1;
  }
  return h;
}

static void detach_all_items_from_hmenu(HMENU h) {
  if (h == nullptr) {
    return;
  }
  int count = GetMenuItemCount(h);
  while (count > 0) {
    /* RemoveMenu detaches submenus WITHOUT destroying their HMENU handles. */
    if (!RemoveMenu(h, 0, MF_BYPOSITION)) {
      break;
    }
    count -= 1;
  }
}

static void tracked_destroy_hmenu(prism_windows_menu_t *menu, HMENU h) {
  if (h == nullptr) {
    return;
  }
  detach_all_items_from_hmenu(h);
  if (DestroyMenu(h)) {
    InterlockedDecrement(&g_prism_windows_hmenu_live);
    if (menu->local_hmenu_live > 0) {
      menu->local_hmenu_live -= 1;
    }
  }
}

static void tracked_destroy_haccel(prism_windows_menu_t *menu) {
  if (menu == nullptr || menu->haccel == nullptr) {
    return;
  }
  if (DestroyAcceleratorTable(menu->haccel)) {
    InterlockedDecrement(&g_prism_windows_haccel_live);
    if (menu->local_haccel_live > 0) {
      menu->local_haccel_live -= 1;
    }
  }
  menu->haccel = nullptr;
}

static void destroy_all_win32_hmenus(prism_windows_menu_t *menu) {
  if (menu == nullptr) {
    return;
  }
  /* Detach root HMENU from HWND BEFORE destroying so DestroyWindow never auto-destroys it. */
  if (menu->attached_to_hwnd && menu->host != nullptr) {
    (void)prism_windows_host_attach_hmenu(menu->host, nullptr);
  }
  menu->attached_to_hwnd = 0;

  /* Detach all child items from every container first so no submenu is recursively destroyed twice. */
  if (menu->root_hmenu != nullptr) {
    detach_all_items_from_hmenu(menu->root_hmenu);
  }
  for (auto &kv : menu->submenus) {
    detach_all_items_from_hmenu(kv.second);
  }

  for (auto &kv : menu->submenus) {
    tracked_destroy_hmenu(menu, kv.second);
  }
  menu->submenus.clear();

  if (menu->root_hmenu != nullptr) {
    tracked_destroy_hmenu(menu, menu->root_hmenu);
    menu->root_hmenu = nullptr;
  }

  menu->container_children.clear();
  menu->item_locations.clear();
}

static std::wstring wstring_from_utf16(const uint16_t *u16, int32_t len) {
  if (u16 == nullptr || len <= 0) {
    return std::wstring();
  }
  static_assert(sizeof(wchar_t) == sizeof(uint16_t), "Windows wchar_t must be UTF-16");
  return std::wstring(reinterpret_cast<const wchar_t *>(u16), static_cast<size_t>(len));
}

static std::wstring format_menu_item_label(const prism_menu_node_t *node) {
  std::wstring label = wstring_from_utf16(node->title_utf16, node->title_utf16_len);
  if ((node->kind == PRISM_MENU_ITEM_KIND_ACTION ||
       node->kind == PRISM_MENU_ITEM_KIND_CHECKBOX) &&
      node->shortcut_text_utf16 != nullptr &&
      node->shortcut_text_utf16_len > 0) {
    label.push_back(L'\t');
    label.append(wstring_from_utf16(
        node->shortcut_text_utf16, node->shortcut_text_utf16_len));
  }
  return label;
}

static bool shortcut_to_win32_accel(
    int32_t key_code_tag,
    int32_t key_arg,
    int32_t modifiers,
    int32_t command_id,
    ACCEL *out_accel) {
  if (out_accel == nullptr ||
      key_code_tag == PRISM_MENU_SHORTCUT_KEY_NONE ||
      command_id < 1 ||
      command_id > 0xFFFF) {
    return false;
  }
  if ((modifiers & PRISM_MODIFIER_META) != 0) {
    return false;
  }

  WORD vk = 0;
  switch (key_code_tag) {
    case PRISM_KEY_CODE_CHAR:
      if (key_arg >= 'a' && key_arg <= 'z') {
        vk = static_cast<WORD>(key_arg - 'a' + 'A');
      } else if ((key_arg >= 'A' && key_arg <= 'Z') ||
                 (key_arg >= '0' && key_arg <= '9')) {
        vk = static_cast<WORD>(key_arg);
      } else {
        switch (key_arg) {
          case '-': vk = VK_OEM_MINUS; break;
          case '=': vk = VK_OEM_PLUS; break;
          case '[': vk = VK_OEM_4; break;
          case ']': vk = VK_OEM_6; break;
          case ',': vk = VK_OEM_COMMA; break;
          case '.': vk = VK_OEM_PERIOD; break;
          case '/': vk = VK_OEM_2; break;
          case ';': vk = VK_OEM_1; break;
          case '\'': vk = VK_OEM_7; break;
          case '\\': vk = VK_OEM_5; break;
          case '`': vk = VK_OEM_3; break;
          default: return false;
        }
      }
      break;
    case PRISM_KEY_CODE_TAB: vk = VK_TAB; break;
    case PRISM_KEY_CODE_ENTER: vk = VK_RETURN; break;
    case PRISM_KEY_CODE_ESCAPE: vk = VK_ESCAPE; break;
    case PRISM_KEY_CODE_SPACE: vk = VK_SPACE; break;
    case PRISM_KEY_CODE_BACKSPACE: vk = VK_BACK; break;
    case PRISM_KEY_CODE_DELETE: vk = VK_DELETE; break;
    case PRISM_KEY_CODE_ARROW_UP: vk = VK_UP; break;
    case PRISM_KEY_CODE_ARROW_DOWN: vk = VK_DOWN; break;
    case PRISM_KEY_CODE_ARROW_LEFT: vk = VK_LEFT; break;
    case PRISM_KEY_CODE_ARROW_RIGHT: vk = VK_RIGHT; break;
    case PRISM_KEY_CODE_HOME: vk = VK_HOME; break;
    case PRISM_KEY_CODE_END: vk = VK_END; break;
    case PRISM_KEY_CODE_PAGE_UP: vk = VK_PRIOR; break;
    case PRISM_KEY_CODE_PAGE_DOWN: vk = VK_NEXT; break;
    case PRISM_KEY_CODE_F:
      if (key_arg >= 1 && key_arg <= 24) {
        vk = static_cast<WORD>(VK_F1 + (key_arg - 1));
      } else {
        return false;
      }
      break;
    default:
      return false;
  }

  BYTE fvirt = FVIRTKEY;
  if ((modifiers & PRISM_MODIFIER_SHIFT) != 0) fvirt |= FSHIFT;
  if ((modifiers & PRISM_MODIFIER_CTRL) != 0) fvirt |= FCONTROL;
  if ((modifiers & PRISM_MODIFIER_ALT) != 0) fvirt |= FALT;

  out_accel->fVirt = fvirt;
  out_accel->key = vk;
  out_accel->cmd = static_cast<WORD>(command_id);
  return true;
}

typedef struct collect_accels_ctx {
  const prism_menu_tree_t *tree;
  std::vector<ACCEL> *out;
} collect_accels_ctx_t;

static void visit_collect_enabled_accels(const prism_menu_node_t *node, void *ctx) {
  collect_accels_ctx_t *c = static_cast<collect_accels_ctx_t *>(ctx);
  if (node == nullptr || c == nullptr || c->tree == nullptr || c->out == nullptr) {
    return;
  }
  if (node->kind != PRISM_MENU_ITEM_KIND_ACTION &&
      node->kind != PRISM_MENU_ITEM_KIND_CHECKBOX) {
    return;
  }
  /* Only effectively enabled items are loaded into HACCEL (D-06). */
  if (!prism_menu_tree_is_effectively_enabled(c->tree, node->item_id)) {
    return;
  }
  ACCEL acc = {};
  if (shortcut_to_win32_accel(
          node->shortcut_key_code_tag,
          node->shortcut_key_arg,
          node->shortcut_modifiers,
          node->command_id,
          &acc)) {
    c->out->push_back(acc);
  }
}

static void rebuild_accelerator_table(prism_windows_menu_t *menu) {
  if (menu == nullptr) {
    return;
  }
  tracked_destroy_haccel(menu);
  std::vector<ACCEL> accels;
  collect_accels_ctx_t ctx = {&menu->tree, &accels};
  (void)prism_menu_tree_for_each(&menu->tree, visit_collect_enabled_accels, &ctx);
  if (!accels.empty()) {
    HACCEL h = CreateAcceleratorTableW(accels.data(), static_cast<int>(accels.size()));
    if (h != nullptr) {
      menu->haccel = h;
      InterlockedIncrement(&g_prism_windows_haccel_live);
      menu->local_haccel_live += 1;
    }
  }
}

static HMENU ensure_submenu_handle(prism_windows_menu_t *menu, int32_t item_id) {
  auto it = menu->submenus.find(item_id);
  if (it != menu->submenus.end() && it->second != nullptr) {
    return it->second;
  }
  HMENU sub = tracked_create_popup_menu(menu);
  if (sub != nullptr) {
    menu->submenus[item_id] = sub;
  }
  return sub;
}

static void fill_menu_item_info(
    prism_windows_menu_t *menu,
    const prism_menu_node_t *node,
    std::wstring &label_storage,
    wchar_t empty_buf[1],
    MENUITEMINFOW *out_mii) {
  std::memset(out_mii, 0, sizeof(*out_mii));
  out_mii->cbSize = sizeof(*out_mii);
  out_mii->dwItemData = static_cast<ULONG_PTR>(node->item_id);

  if (node->kind == PRISM_MENU_ITEM_KIND_SEPARATOR) {
    out_mii->fMask = MIIM_FTYPE | MIIM_DATA;
    out_mii->fType = MFT_SEPARATOR;
    return;
  }

  int32_t eff_enabled = prism_menu_tree_is_effectively_enabled(&menu->tree, node->item_id);
  UINT state = eff_enabled ? MFS_ENABLED : MFS_GRAYED;

  if (node->kind == PRISM_MENU_ITEM_KIND_SUBMENU) {
    label_storage = wstring_from_utf16(node->title_utf16, node->title_utf16_len);
    HMENU sub = ensure_submenu_handle(menu, node->item_id);
    out_mii->fMask = MIIM_FTYPE | MIIM_STATE | MIIM_STRING | MIIM_SUBMENU | MIIM_DATA;
    out_mii->fType = MFT_STRING;
    out_mii->fState = state;
    out_mii->hSubMenu = sub;
    out_mii->dwTypeData = label_storage.empty() ? empty_buf : label_storage.data();
    return;
  }

  if (node->kind == PRISM_MENU_ITEM_KIND_CHECKBOX &&
      (node->state_flags & PRISM_MENU_STATE_CHECKED) != 0) {
    state |= MFS_CHECKED;
  } else {
    state |= MFS_UNCHECKED;
  }
  label_storage = format_menu_item_label(node);
  out_mii->fMask = MIIM_FTYPE | MIIM_STATE | MIIM_STRING | MIIM_ID | MIIM_DATA;
  out_mii->fType = MFT_STRING;
  out_mii->fState = state;
  out_mii->wID = static_cast<UINT>(node->command_id);
  out_mii->dwTypeData = label_storage.empty() ? empty_buf : label_storage.data();
}

static HMENU hmenu_for_container_key(const prism_windows_menu_t *menu, int32_t container_key) {
  if (container_key == 0) {
    return menu->root_hmenu;
  }
  auto it = menu->submenus.find(container_key);
  return (it != menu->submenus.end()) ? it->second : nullptr;
}

static void sync_hmenu_container_children(
    prism_windows_menu_t *menu,
    int32_t container_key,
    const int32_t *child_ids,
    int32_t child_count) {
  HMENU container = hmenu_for_container_key(menu, container_key);
  if (container == nullptr) {
    return;
  }

  std::vector<int32_t> desired;
  if (child_ids != nullptr && child_count > 0) {
    desired.reserve(static_cast<size_t>(child_count));
    for (int32_t i = 0; i < child_count; i++) {
      if (prism_menu_tree_find(&menu->tree, child_ids[i]) != nullptr) {
        desired.push_back(child_ids[i]);
      }
    }
  }

  auto &current = menu->container_children[container_key];
  if (current == desired && GetMenuItemCount(container) == static_cast<int>(desired.size())) {
    /* Sequence unchanged: refresh locations map in case it was cleared. */
    for (size_t i = 0; i < desired.size(); i++) {
      menu->item_locations[desired[i]] = std::make_pair(container_key, static_cast<UINT>(i));
    }
    return;
  }

  detach_all_items_from_hmenu(container);
  current.clear();

  wchar_t empty_buf[1] = {0};
  for (size_t i = 0; i < desired.size(); i++) {
    int32_t cid = desired[i];
    const prism_menu_node_t *node = prism_menu_tree_find(&menu->tree, cid);
    if (node == nullptr) {
      continue;
    }
    std::wstring label;
    MENUITEMINFOW mii;
    fill_menu_item_info(menu, node, label, empty_buf, &mii);
    UINT pos = static_cast<UINT>(current.size());
    if (InsertMenuItemW(container, pos, TRUE, &mii)) {
      current.push_back(cid);
      menu->item_locations[cid] = std::make_pair(container_key, pos);
    }
  }
}

static void update_single_item_in_place(
    prism_windows_menu_t *menu,
    const prism_menu_node_t *node) {
  if (menu == nullptr || node == nullptr || node->item_id < 1) {
    return;
  }
  auto loc_it = menu->item_locations.find(node->item_id);
  if (loc_it == menu->item_locations.end()) {
    return;
  }
  HMENU parent = hmenu_for_container_key(menu, loc_it->second.first);
  if (parent == nullptr) {
    return;
  }
  UINT pos = loc_it->second.second;
  wchar_t empty_buf[1] = {0};
  std::wstring label;
  MENUITEMINFOW mii;
  fill_menu_item_info(menu, node, label, empty_buf, &mii);
  if (SetMenuItemInfoW(parent, pos, TRUE, &mii)) {
    menu->incremental_sync_count += 1;
  }
}

static void visit_ensure_submenus(const prism_menu_node_t *node, void *ctx) {
  prism_windows_menu_t *menu = static_cast<prism_windows_menu_t *>(ctx);
  if (menu == nullptr || node == nullptr) {
    return;
  }
  if (node->kind == PRISM_MENU_ITEM_KIND_SUBMENU) {
    (void)ensure_submenu_handle(menu, node->item_id);
  }
}

static void visit_sync_submenu_containers(const prism_menu_node_t *node, void *ctx) {
  prism_windows_menu_t *menu = static_cast<prism_windows_menu_t *>(ctx);
  if (menu == nullptr || node == nullptr || node->kind != PRISM_MENU_ITEM_KIND_SUBMENU) {
    return;
  }
  sync_hmenu_container_children(menu, node->item_id, node->children, node->child_count);
}

static void visit_update_all_in_place(const prism_menu_node_t *node, void *ctx) {
  prism_windows_menu_t *menu = static_cast<prism_windows_menu_t *>(ctx);
  update_single_item_in_place(menu, node);
}

static void prune_stale_submenus(prism_windows_menu_t *menu) {
  std::vector<int32_t> to_remove;
  for (const auto &kv : menu->submenus) {
    const prism_menu_node_t *node = prism_menu_tree_find(&menu->tree, kv.first);
    if (node == nullptr || node->kind != PRISM_MENU_ITEM_KIND_SUBMENU) {
      to_remove.push_back(kv.first);
    }
  }
  for (int32_t id : to_remove) {
    auto it = menu->submenus.find(id);
    if (it != menu->submenus.end()) {
      tracked_destroy_hmenu(menu, it->second);
      menu->submenus.erase(it);
    }
    menu->container_children.erase(id);
  }
}

/* ---- C11 mirror tree hooks (strictly non-reentrant: ZERO Win32 calls!) ---- */

static void win_menu_hook_on_tree_reset(void *user_data) {
  prism_windows_menu_t *menu = static_cast<prism_windows_menu_t *>(user_data);
  if (menu == nullptr) {
    return;
  }
  menu->pending_full_reset = 1;
  menu->pending_structure_sync = 1;
  menu->pending_all_states_refresh = 0;
  menu->dirty_items.clear();
  menu->removed_items.clear();
  menu->needs_flush = 1;
}

static void win_menu_hook_on_item_upsert(
    void *user_data,
    const prism_menu_node_t *node,
    int32_t is_new) {
  prism_windows_menu_t *menu = static_cast<prism_windows_menu_t *>(user_data);
  if (menu == nullptr || node == nullptr || node->item_id < 1) {
    return;
  }
  append_unique_id(menu->dirty_items, node->item_id);
  if (is_new || node->kind == PRISM_MENU_ITEM_KIND_SUBMENU) {
    menu->pending_structure_sync = 1;
  }
  if (node->kind == PRISM_MENU_ITEM_KIND_SUBMENU) {
    menu->pending_all_states_refresh = 1;
  }
  menu->needs_flush = 1;
}

static void win_menu_hook_on_item_remove(void *user_data, int32_t item_id) {
  prism_windows_menu_t *menu = static_cast<prism_windows_menu_t *>(user_data);
  if (menu == nullptr || item_id < 1) {
    return;
  }
  append_unique_id(menu->removed_items, item_id);
  menu->pending_structure_sync = 1;
  menu->needs_flush = 1;
}

static void win_menu_hook_on_roots_changed(
    void *user_data,
    const int32_t *root_ids,
    int32_t root_count) {
  (void)root_ids;
  (void)root_count;
  prism_windows_menu_t *menu = static_cast<prism_windows_menu_t *>(user_data);
  if (menu == nullptr) {
    return;
  }
  menu->pending_structure_sync = 1;
  menu->needs_flush = 1;
}

static void win_menu_hook_on_modal_changed(
    void *user_data,
    int32_t previous_modal_active,
    int32_t current_modal_active) {
  (void)previous_modal_active;
  (void)current_modal_active;
  prism_windows_menu_t *menu = static_cast<prism_windows_menu_t *>(user_data);
  if (menu == nullptr) {
    return;
  }
  menu->pending_all_states_refresh = 1;
  menu->needs_flush = 1;
}

/* ---- Public C / Win32 lifecycle & query API ---- */

int32_t prism_windows_menu_live_hmenu_count(void) {
  return static_cast<int32_t>(InterlockedCompareExchange(&g_prism_windows_hmenu_live, 0, 0));
}

int32_t prism_windows_menu_live_haccel_count(void) {
  return static_cast<int32_t>(InterlockedCompareExchange(&g_prism_windows_haccel_live, 0, 0));
}

prism_windows_menu_t *prism_windows_menu_create(prism_windows_host_t *host) {
  if (host == nullptr) {
    return nullptr;
  }
  prism_windows_menu_t *menu = new (std::nothrow) prism_windows_menu();
  if (menu == nullptr) {
    return nullptr;
  }
  menu->host = host;
  menu->root_hmenu = nullptr;
  menu->haccel = nullptr;
  menu->local_hmenu_live = 0;
  menu->local_haccel_live = 0;
  menu->attached_to_hwnd = 0;
  menu->pending_full_reset = 0;
  menu->pending_structure_sync = 0;
  menu->pending_all_states_refresh = 0;
  menu->needs_flush = 0;
  menu->in_flush = 0;
  menu->update_calls = 0;
  menu->decode_errors = 0;
  menu->hmenu_create_count = 0;
  menu->full_rebuild_count = 0;
  menu->incremental_sync_count = 0;
  menu->commands_dispatched = 0;
  menu->commands_rejected = 0;
  menu->reentrancy_errors = 0;

  prism_menu_tree_hooks_t hooks;
  std::memset(&hooks, 0, sizeof(hooks));
  hooks.user_data = menu;
  hooks.on_tree_reset = win_menu_hook_on_tree_reset;
  hooks.on_item_upsert = win_menu_hook_on_item_upsert;
  hooks.on_item_remove = win_menu_hook_on_item_remove;
  hooks.on_roots_changed = win_menu_hook_on_roots_changed;
  hooks.on_modal_changed = win_menu_hook_on_modal_changed;
  prism_menu_tree_init(&menu->tree, &hooks);
  return menu;
}

void prism_windows_menu_on_update(
    prism_windows_menu_t *menu,
    uint64_t window_handle,
    const uint8_t *update_bytes,
    int32_t update_len) {
  if (menu == nullptr || menu->host == nullptr) {
    return;
  }
  uint64_t expected = prism_windows_host_get_window_handle(menu->host);
  if (expected != PRISM_INVALID_WINDOW_HANDLE && window_handle != expected) {
    prism_windows_host_note_wrong_handle_callback(menu->host);
    return;
  }
  menu->update_calls += 1;
  if (update_bytes == nullptr || update_len <= 0) {
    menu->decode_errors += 1;
    return;
  }
  int32_t err_off = 0;
  int32_t rc = prism_menu_tree_apply_bytes(
      &menu->tree, update_bytes, static_cast<size_t>(update_len), &err_off);
  if (rc != PRISM_OK) {
    menu->decode_errors += 1;
  }
}

void prism_windows_menu_flush(prism_windows_menu_t *menu) {
  if (menu == nullptr || !menu->needs_flush || menu->in_flush) {
    return;
  }
  if (menu->host == nullptr || prism_windows_host_is_closed_or_destroyed(menu->host)) {
    menu->needs_flush = 0;
    menu->dirty_items.clear();
    menu->removed_items.clear();
    menu->pending_full_reset = 0;
    menu->pending_structure_sync = 0;
    menu->pending_all_states_refresh = 0;
    return;
  }

  menu->in_flush = 1;
  int32_t full_reset = menu->pending_full_reset;
  int32_t structure_sync = menu->pending_structure_sync;
  int32_t all_states = menu->pending_all_states_refresh;

  menu->pending_full_reset = 0;
  menu->pending_structure_sync = 0;
  menu->pending_all_states_refresh = 0;
  menu->needs_flush = 0;

  if (menu->tree.root_count <= 0 && prism_menu_tree_live_count(&menu->tree) == 0) {
    destroy_all_win32_hmenus(menu);
    tracked_destroy_haccel(menu);
    menu->dirty_items.clear();
    menu->removed_items.clear();
    menu->in_flush = 0;
    return;
  }

  if (full_reset || menu->root_hmenu == nullptr) {
    destroy_all_win32_hmenus(menu);
    menu->root_hmenu = tracked_create_menu(menu);
    if (menu->root_hmenu != nullptr) {
      (void)prism_menu_tree_for_each(&menu->tree, visit_ensure_submenus, menu);
      sync_hmenu_container_children(menu, 0, menu->tree.root_ids, menu->tree.root_count);
      (void)prism_menu_tree_for_each(&menu->tree, visit_sync_submenu_containers, menu);
      if (prism_windows_host_attach_hmenu(menu->host, menu->root_hmenu) == PRISM_OK) {
        menu->attached_to_hwnd = 1;
      }
      menu->full_rebuild_count += 1;
    }
  } else {
    if (structure_sync) {
      (void)prism_menu_tree_for_each(&menu->tree, visit_ensure_submenus, menu);
      for (int32_t rem_id : menu->removed_items) {
        menu->item_locations.erase(rem_id);
      }
      sync_hmenu_container_children(menu, 0, menu->tree.root_ids, menu->tree.root_count);
      (void)prism_menu_tree_for_each(&menu->tree, visit_sync_submenu_containers, menu);
      prune_stale_submenus(menu);
    }

    if (all_states) {
      (void)prism_menu_tree_for_each(&menu->tree, visit_update_all_in_place, menu);
    } else {
      for (int32_t item_id : menu->dirty_items) {
        const prism_menu_node_t *node = prism_menu_tree_find(&menu->tree, item_id);
        if (node != nullptr) {
          update_single_item_in_place(menu, node);
        }
      }
    }
  }

  menu->dirty_items.clear();
  menu->removed_items.clear();

  rebuild_accelerator_table(menu);

  HWND hwnd = prism_windows_host_get_hwnd(menu->host);
  if (hwnd != nullptr && menu->attached_to_hwnd) {
    (void)DrawMenuBar(hwnd);
  }

  menu->in_flush = 0;
}

void prism_windows_menu_teardown(prism_windows_menu_t *menu) {
  if (menu == nullptr) {
    return;
  }
  menu->needs_flush = 0;
  menu->pending_full_reset = 0;
  menu->pending_structure_sync = 0;
  menu->pending_all_states_refresh = 0;
  menu->dirty_items.clear();
  menu->removed_items.clear();

  destroy_all_win32_hmenus(menu);
  tracked_destroy_haccel(menu);

  prism_menu_tree_set_hooks(&menu->tree, nullptr);
  prism_menu_tree_clear(&menu->tree);
}

void prism_windows_menu_destroy(prism_windows_menu_t *menu) {
  if (menu == nullptr) {
    return;
  }
  prism_windows_menu_teardown(menu);
  prism_menu_tree_destroy(&menu->tree);
  menu->host = nullptr;
  delete menu;
}

int32_t prism_windows_menu_handle_wm_command(
    prism_windows_menu_t *menu,
    int32_t command_id,
    int32_t source,
    int32_t *out_handled) {
  if (out_handled != nullptr) {
    *out_handled = 0;
  }
  if (menu == nullptr || menu->host == nullptr ||
      prism_windows_host_is_closed_or_destroyed(menu->host)) {
    if (menu != nullptr) {
      menu->commands_rejected += 1;
    }
    return PRISM_ERR_STALE_WINDOW;
  }

  /* Single-authority enabled/ancestor/modal command gate (D-03, D-06). */
  if (command_id < 1 || !prism_menu_tree_can_invoke_command(&menu->tree, command_id)) {
    menu->commands_rejected += 1;
    if (out_handled != nullptr) {
      *out_handled = 1;
    }
    return PRISM_OK;
  }

  int32_t clean_source = (source >= PRISM_MENU_COMMAND_SOURCE_MIN &&
                          source <= PRISM_MENU_COMMAND_SOURCE_MAX)
                             ? source
                             : PRISM_MENU_COMMAND_SOURCE_MENU;
  prism_host_event_t ev = prism_event_menu_command(command_id, clean_source);
  menu->commands_dispatched += 1;
  if (out_handled != nullptr) {
    *out_handled = 1;
  }
  int32_t rc = prism_windows_host_dispatch_event(menu->host, &ev);
  if (rc == PRISM_ERR_REENTRANCY) {
    menu->reentrancy_errors += 1;
  }
  return rc;
}

int32_t prism_windows_menu_translate_accelerator(
    prism_windows_menu_t *menu,
    uint32_t vk,
    int32_t modifiers) {
  if (menu == nullptr || menu->host == nullptr ||
      prism_windows_host_is_closed_or_destroyed(menu->host)) {
    return 0;
  }
  HWND hwnd = prism_windows_host_get_hwnd(menu->host);
  if (hwnd == nullptr || menu->haccel == nullptr) {
    return 0;
  }
  if (prism_windows_host_should_route_standard_edit_shortcut(menu->host, vk, modifiers)) {
    prism_windows_host_note_editor_priority_shortcut(menu->host);
    return 0;
  }

  BYTE saved_ks[256] = {};
  BYTE test_ks[256] = {};
  BOOL has_saved = GetKeyboardState(saved_ks);
  if (has_saved) {
    std::memcpy(test_ks, saved_ks, sizeof(test_ks));
  }
  test_ks[VK_SHIFT] = ((modifiers & PRISM_MODIFIER_SHIFT) != 0) ? 0x80 : 0x00;
  test_ks[VK_LSHIFT] = test_ks[VK_SHIFT];
  test_ks[VK_RSHIFT] = 0x00;
  test_ks[VK_CONTROL] = ((modifiers & PRISM_MODIFIER_CTRL) != 0) ? 0x80 : 0x00;
  test_ks[VK_LCONTROL] = test_ks[VK_CONTROL];
  test_ks[VK_RCONTROL] = 0x00;
  test_ks[VK_MENU] = ((modifiers & PRISM_MODIFIER_ALT) != 0) ? 0x80 : 0x00;
  test_ks[VK_LMENU] = test_ks[VK_MENU];
  test_ks[VK_RMENU] = 0x00;
  (void)SetKeyboardState(test_ks);

  MSG msg = {};
  msg.hwnd = hwnd;
  msg.message = ((modifiers & PRISM_MODIFIER_ALT) != 0) ? WM_SYSKEYDOWN : WM_KEYDOWN;
  msg.wParam = static_cast<WPARAM>(vk);
  msg.lParam = 1;

  int translated = TranslateAcceleratorW(hwnd, menu->haccel, &msg);

  if (has_saved) {
    (void)SetKeyboardState(saved_ks);
  }
  return (translated != 0) ? 1 : 0;
}

HMENU prism_windows_menu_get_hmenu(const prism_windows_menu_t *menu) {
  return (menu != nullptr) ? menu->root_hmenu : nullptr;
}

HACCEL prism_windows_menu_get_haccel(const prism_windows_menu_t *menu) {
  return (menu != nullptr) ? menu->haccel : nullptr;
}

HMENU prism_windows_menu_get_submenu_for_id(
    const prism_windows_menu_t *menu,
    int32_t item_id) {
  if (menu == nullptr || item_id < 1) {
    return nullptr;
  }
  auto it = menu->submenus.find(item_id);
  return (it != menu->submenus.end()) ? it->second : nullptr;
}

int32_t prism_windows_menu_find_hmenu_item_by_id(
    const prism_windows_menu_t *menu,
    int32_t item_id,
    HMENU *out_parent,
    UINT *out_pos) {
  if (out_parent != nullptr) *out_parent = nullptr;
  if (out_pos != nullptr) *out_pos = 0;
  if (menu == nullptr || item_id < 1) {
    return 0;
  }
  auto it = menu->item_locations.find(item_id);
  if (it == menu->item_locations.end()) {
    return 0;
  }
  HMENU parent = hmenu_for_container_key(menu, it->second.first);
  if (parent == nullptr) {
    return 0;
  }
  if (out_parent != nullptr) *out_parent = parent;
  if (out_pos != nullptr) *out_pos = it->second.second;
  return 1;
}

int32_t prism_windows_menu_find_hmenu_item_by_command(
    const prism_windows_menu_t *menu,
    int32_t command_id,
    HMENU *out_parent,
    UINT *out_pos) {
  if (menu == nullptr || command_id < 1) {
    if (out_parent != nullptr) *out_parent = nullptr;
    if (out_pos != nullptr) *out_pos = 0;
    return 0;
  }
  const prism_menu_node_t *node = prism_menu_tree_find_by_command(&menu->tree, command_id);
  if (node == nullptr) {
    if (out_parent != nullptr) *out_parent = nullptr;
    if (out_pos != nullptr) *out_pos = 0;
    return 0;
  }
  return prism_windows_menu_find_hmenu_item_by_id(menu, node->item_id, out_parent, out_pos);
}

const prism_menu_tree_t *prism_windows_menu_get_tree(const prism_windows_menu_t *menu) {
  return (menu != nullptr) ? &menu->tree : nullptr;
}

prism_windows_menu_stats_t prism_windows_menu_get_stats(const prism_windows_menu_t *menu) {
  prism_windows_menu_stats_t st;
  std::memset(&st, 0, sizeof(st));
  if (menu == nullptr) {
    return st;
  }
  st.update_calls = menu->update_calls;
  st.decode_errors = menu->decode_errors;
  st.live_node_count = prism_menu_tree_live_count(&menu->tree);
  st.hmenu_live_count = menu->local_hmenu_live;
  st.haccel_live_count = menu->local_haccel_live;
  st.hmenu_create_count = menu->hmenu_create_count;
  st.full_rebuild_count = menu->full_rebuild_count;
  st.incremental_sync_count = menu->incremental_sync_count;
  st.commands_dispatched = menu->commands_dispatched;
  st.commands_rejected = menu->commands_rejected;
  st.reentrancy_errors = menu->reentrancy_errors;
  st.attached_to_hwnd = menu->attached_to_hwnd;
  return st;
}

#else

int32_t prism_windows_menu_live_hmenu_count(void) {
  return 0;
}

int32_t prism_windows_menu_live_haccel_count(void) {
  return 0;
}

#endif /* _WIN32 */
