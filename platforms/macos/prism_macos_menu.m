#import "prism_macos_menu.h"
#import "prism_macos_a11y.h"

#import <stdatomic.h>
#import <stdlib.h>
#import <string.h>

static _Atomic int32_t g_prism_macos_menu_live_objects = 0;
static __weak NSWindow *g_prism_active_key_window = nil;

/* ---- Tracked AppKit subclasses & action target (zero ARC retain cycles) ---- */

@class PrismMacosMenuTarget;

@interface PrismMacosMenu () {
  BOOL _prismCounted;
}
@property(nonatomic, weak) PrismMacosMenuTarget *prismTarget;
@end

@interface PrismMacosMenuItem () {
  BOOL _prismCounted;
}
@property(nonatomic, assign, readwrite) int32_t prismItemId;
@property(nonatomic, assign, readwrite) int32_t prismCommandId;
- (instancetype)initWithPrismItemId:(int32_t)itemId commandId:(int32_t)commandId;
@end

@implementation PrismMacosMenuItem

- (instancetype)initWithTitle:(NSString *)string
                       action:(nullable SEL)selector
                keyEquivalent:(NSString *)charCode {
  self = [super initWithTitle:string action:selector keyEquivalent:charCode];
  if (self != nil && !_prismCounted) {
    _prismCounted = YES;
    atomic_fetch_add(&g_prism_macos_menu_live_objects, 1);
  }
  return self;
}

- (instancetype)initWithPrismItemId:(int32_t)itemId commandId:(int32_t)commandId {
  self = [self initWithTitle:@"" action:nil keyEquivalent:@""];
  if (self != nil) {
    _prismItemId = itemId;
    _prismCommandId = commandId;
  }
  return self;
}

- (void)dealloc {
  if (_prismCounted) {
    _prismCounted = NO;
    atomic_fetch_sub(&g_prism_macos_menu_live_objects, 1);
  }
}

@end

@interface PrismMacosMenuTarget : NSObject {
  BOOL _prismCounted;
}
@property(nonatomic, assign) prism_macos_menu_t *owner;
- (instancetype)initWithOwner:(prism_macos_menu_t *)owner;
- (void)invalidate;
- (void)prismMenuItemInvoked:(id)sender;
@end

struct prism_macos_menu {
  prism_macos_host_t *host;
  prism_menu_tree_t tree;

  /* ARC-owned AppKit menu graph & lookup tables keyed by positive item_id. */
  PrismMacosMenu *main_menu;
  PrismMacosMenuItem *app_menu_item;
  PrismMacosMenu *app_menu;
  PrismMacosMenuTarget *action_target;
  NSMutableDictionary<NSNumber *, NSMenuItem *> *items;
  NSMutableDictionary<NSNumber *, PrismMacosMenu *> *submenus;

  /* Deferred sync state accumulated inside on_menu_update (strictly non-reentrant). */
  int32_t *dirty_items;
  int32_t dirty_item_count;
  int32_t dirty_item_cap;
  int32_t *removed_items;
  int32_t removed_item_count;
  int32_t removed_item_cap;
  int32_t pending_full_reset;
  int32_t pending_structure_sync;
  int32_t pending_all_states_refresh;
  int32_t needs_flush;
  int32_t in_flush;
  int32_t in_key_equivalent;
  int32_t has_attached_once;

  /* Telemetry */
  int32_t update_calls;
  int32_t decode_errors;
  int32_t full_rebuild_count;
  int32_t incremental_sync_count;
  int32_t item_create_count;
  int32_t commands_dispatched;
  int32_t commands_rejected;
  int32_t reentrancy_errors;
  int32_t last_command_source;
  int32_t commands_via_menu_count;
  int32_t commands_via_accelerator_count;
};

@implementation PrismMacosMenu

- (instancetype)initWithTitle:(NSString *)title {
  self = [super initWithTitle:title];
  if (self != nil && !_prismCounted) {
    _prismCounted = YES;
    atomic_fetch_add(&g_prism_macos_menu_live_objects, 1);
  }
  return self;
}

- (BOOL)performKeyEquivalent:(NSEvent *)event {
  PrismMacosMenuTarget *target = self.prismTarget;
  prism_macos_menu_t *owner = (target != nil) ? target.owner : NULL;
  if (owner != NULL && owner->host != NULL &&
      prism_macos_host_should_route_standard_edit_shortcut(owner->host, event)) {
    return NO;
  }
  if (owner != NULL) {
    owner->in_key_equivalent += 1;
  }
  BOOL handled = [super performKeyEquivalent:event];
  prism_macos_menu_t *owner_after = (target != nil) ? target.owner : NULL;
  if (owner_after != NULL && owner_after->in_key_equivalent > 0) {
    owner_after->in_key_equivalent -= 1;
  }
  return handled;
}

- (void)dealloc {
  if (_prismCounted) {
    _prismCounted = NO;
    atomic_fetch_sub(&g_prism_macos_menu_live_objects, 1);
  }
}

@end

static int32_t append_id_unique(
    int32_t **arr,
    int32_t *count,
    int32_t *cap,
    int32_t value) {
  if (value < 1) {
    return PRISM_OK;
  }
  for (int32_t i = 0; i < *count; i++) {
    if ((*arr)[i] == value) {
      return PRISM_OK;
    }
  }
  if (*count >= *cap) {
    int32_t next_cap = (*cap > 0) ? (*cap * 2) : 16;
    int32_t *next = (int32_t *)realloc(*arr, (size_t)next_cap * sizeof(int32_t));
    if (next == NULL) {
      return PRISM_ERR_OUT_OF_MEMORY;
    }
    *arr = next;
    *cap = next_cap;
  }
  (*arr)[*count] = value;
  *count += 1;
  return PRISM_OK;
}

static NSString *menu_ns_string_from_utf16(const uint16_t *u16, int32_t len) {
  if (len <= 0 || u16 == NULL) {
    return @"";
  }
  return [[NSString alloc] initWithCharacters:(const unichar *)u16 length:(NSUInteger)len];
}

static void shortcut_to_appkit(
    int32_t key_code_tag,
    int32_t key_arg,
    int32_t modifiers,
    NSString *__autoreleasing *out_key_equiv,
    NSEventModifierFlags *out_mod_mask) {
  *out_key_equiv = @"";
  *out_mod_mask = 0;
  if (key_code_tag == PRISM_MENU_SHORTCUT_KEY_NONE) {
    return;
  }

  NSEventModifierFlags mask = 0;
  if ((modifiers & PRISM_MODIFIER_SHIFT) != 0) mask |= NSEventModifierFlagShift;
  if ((modifiers & PRISM_MODIFIER_CTRL) != 0) mask |= NSEventModifierFlagControl;
  if ((modifiers & PRISM_MODIFIER_ALT) != 0) mask |= NSEventModifierFlagOption;
  if ((modifiers & PRISM_MODIFIER_META) != 0) mask |= NSEventModifierFlagCommand;

  NSString *ke = @"";
  switch (key_code_tag) {
    case PRISM_KEY_CODE_CHAR: {
      int32_t cp = key_arg;
      if (cp >= 'A' && cp <= 'Z') {
        cp = cp - 'A' + 'a';
      }
      if (cp > 0 && cp <= 0xFFFF) {
        unichar u = (unichar)cp;
        ke = [[NSString alloc] initWithCharacters:&u length:1];
      } else if (cp > 0xFFFF && cp <= 0x10FFFF) {
        uint32_t v = (uint32_t)(cp - 0x10000);
        unichar pair[2] = {
            (unichar)(0xD800U + (v >> 10)),
            (unichar)(0xDC00U + (v & 0x3FFU)),
        };
        ke = [[NSString alloc] initWithCharacters:pair length:2];
      }
      break;
    }
    case PRISM_KEY_CODE_TAB:
      ke = @"\t";
      break;
    case PRISM_KEY_CODE_ENTER:
      ke = @"\r";
      break;
    case PRISM_KEY_CODE_ESCAPE:
      ke = @"\x1b";
      break;
    case PRISM_KEY_CODE_SPACE:
      ke = @" ";
      break;
    case PRISM_KEY_CODE_BACKSPACE:
      ke = @"\x08";
      break;
    case PRISM_KEY_CODE_DELETE: {
      unichar u = (unichar)NSDeleteFunctionKey;
      ke = [[NSString alloc] initWithCharacters:&u length:1];
      break;
    }
    case PRISM_KEY_CODE_ARROW_UP: {
      unichar u = (unichar)NSUpArrowFunctionKey;
      ke = [[NSString alloc] initWithCharacters:&u length:1];
      break;
    }
    case PRISM_KEY_CODE_ARROW_DOWN: {
      unichar u = (unichar)NSDownArrowFunctionKey;
      ke = [[NSString alloc] initWithCharacters:&u length:1];
      break;
    }
    case PRISM_KEY_CODE_ARROW_LEFT: {
      unichar u = (unichar)NSLeftArrowFunctionKey;
      ke = [[NSString alloc] initWithCharacters:&u length:1];
      break;
    }
    case PRISM_KEY_CODE_ARROW_RIGHT: {
      unichar u = (unichar)NSRightArrowFunctionKey;
      ke = [[NSString alloc] initWithCharacters:&u length:1];
      break;
    }
    case PRISM_KEY_CODE_HOME: {
      unichar u = (unichar)NSHomeFunctionKey;
      ke = [[NSString alloc] initWithCharacters:&u length:1];
      break;
    }
    case PRISM_KEY_CODE_END: {
      unichar u = (unichar)NSEndFunctionKey;
      ke = [[NSString alloc] initWithCharacters:&u length:1];
      break;
    }
    case PRISM_KEY_CODE_PAGE_UP: {
      unichar u = (unichar)NSPageUpFunctionKey;
      ke = [[NSString alloc] initWithCharacters:&u length:1];
      break;
    }
    case PRISM_KEY_CODE_PAGE_DOWN: {
      unichar u = (unichar)NSPageDownFunctionKey;
      ke = [[NSString alloc] initWithCharacters:&u length:1];
      break;
    }
    case PRISM_KEY_CODE_F: {
      if (key_arg >= 1 && key_arg <= 24) {
        unichar u = (unichar)(NSF1FunctionKey + (key_arg - 1));
        ke = [[NSString alloc] initWithCharacters:&u length:1];
      }
      break;
    }
    default:
      break;
  }

  *out_key_equiv = (ke != nil) ? ke : @"";
  *out_mod_mask = ([*out_key_equiv length] > 0) ? mask : 0;
}

@implementation PrismMacosMenuTarget

- (instancetype)initWithOwner:(prism_macos_menu_t *)owner {
  self = [super init];
  if (self != nil) {
    _owner = owner;
    _prismCounted = YES;
    atomic_fetch_add(&g_prism_macos_menu_live_objects, 1);
  }
  return self;
}

- (void)invalidate {
  _owner = NULL;
}

- (void)dealloc {
  if (_prismCounted) {
    _prismCounted = NO;
    atomic_fetch_sub(&g_prism_macos_menu_live_objects, 1);
  }
}

- (void)prismMenuItemInvoked:(id)sender {
  prism_macos_menu_t *menu = _owner;
  if (menu == NULL || menu->host == NULL ||
      prism_macos_host_is_closed_or_destroyed(menu->host)) {
    if (menu != NULL) {
      menu->commands_rejected += 1;
    }
    return;
  }

  int32_t command_id = 0;
  if ([sender isKindOfClass:[PrismMacosMenuItem class]]) {
    command_id = [(PrismMacosMenuItem *)sender prismCommandId];
  } else if ([sender isKindOfClass:[NSMenuItem class]]) {
    NSInteger t = [(NSMenuItem *)sender tag];
    if (t > 0 && t <= INT32_MAX) {
      command_id = (int32_t)t;
    }
  }

  /* Single-authority enabled/ancestor/modal command gate (D-03, D-05). */
  if (command_id < 1 || !prism_menu_tree_can_invoke_command(&menu->tree, command_id)) {
    menu->commands_rejected += 1;
    return;
  }

  int32_t source = menu->in_key_equivalent ? PRISM_MENU_COMMAND_SOURCE_ACCELERATOR
                                           : PRISM_MENU_COMMAND_SOURCE_MENU;
  menu->last_command_source = source;
  if (source == PRISM_MENU_COMMAND_SOURCE_ACCELERATOR) {
    menu->commands_via_accelerator_count += 1;
  } else {
    menu->commands_via_menu_count += 1;
  }
  prism_host_event_t ev = prism_event_menu_command(command_id, source);
  menu->commands_dispatched += 1;
  int32_t rc = prism_macos_host_dispatch_event(menu->host, &ev);
  if (rc == PRISM_ERR_REENTRANCY) {
    menu->reentrancy_errors += 1;
  }
}

@end

/* ---- C11 mirror tree hooks (strictly non-reentrant: zero AppKit calls!) ---- */

static void macos_menu_hook_on_tree_reset(void *user_data) {
  prism_macos_menu_t *menu = (prism_macos_menu_t *)user_data;
  if (menu == NULL) {
    return;
  }
  menu->pending_full_reset = 1;
  menu->pending_structure_sync = 1;
  menu->pending_all_states_refresh = 0;
  menu->dirty_item_count = 0;
  menu->removed_item_count = 0;
  menu->needs_flush = 1;
}

static void macos_menu_hook_on_item_upsert(
    void *user_data,
    const prism_menu_node_t *node,
    int32_t is_new) {
  prism_macos_menu_t *menu = (prism_macos_menu_t *)user_data;
  if (menu == NULL || node == NULL || node->item_id < 1) {
    return;
  }
  (void)append_id_unique(
      &menu->dirty_items, &menu->dirty_item_count, &menu->dirty_item_cap, node->item_id);
  if (is_new || node->kind == PRISM_MENU_ITEM_KIND_SUBMENU) {
    menu->pending_structure_sync = 1;
  }
  if (node->kind == PRISM_MENU_ITEM_KIND_SUBMENU) {
    /* Submenu enablement cascades to descendant effective_enabled flags. */
    menu->pending_all_states_refresh = 1;
  }
  menu->needs_flush = 1;
}

static void macos_menu_hook_on_item_remove(void *user_data, int32_t item_id) {
  prism_macos_menu_t *menu = (prism_macos_menu_t *)user_data;
  if (menu == NULL || item_id < 1) {
    return;
  }
  (void)append_id_unique(
      &menu->removed_items, &menu->removed_item_count, &menu->removed_item_cap, item_id);
  menu->pending_structure_sync = 1;
  menu->needs_flush = 1;
}

static void macos_menu_hook_on_roots_changed(
    void *user_data,
    const int32_t *root_ids,
    int32_t root_count) {
  (void)root_ids;
  (void)root_count;
  prism_macos_menu_t *menu = (prism_macos_menu_t *)user_data;
  if (menu == NULL) {
    return;
  }
  menu->pending_structure_sync = 1;
  menu->needs_flush = 1;
}

static void macos_menu_hook_on_modal_changed(
    void *user_data,
    int32_t previous_modal_active,
    int32_t current_modal_active) {
  (void)previous_modal_active;
  (void)current_modal_active;
  prism_macos_menu_t *menu = (prism_macos_menu_t *)user_data;
  if (menu == NULL) {
    return;
  }
  menu->pending_all_states_refresh = 1;
  menu->needs_flush = 1;
}

/* ---- Internal AppKit NSMenu synchronization helpers ---- */

static NSString *prism_macos_application_menu_title(void) {
  NSString *proc = [[NSProcessInfo processInfo] processName];
  if (proc != nil && [proc length] > 0) {
    return proc;
  }
  return @"Prism";
}

static void ensure_app_menu_created(prism_macos_menu_t *menu) {
  if (menu == NULL || (menu->app_menu_item != nil && menu->app_menu != nil)) {
    return;
  }
  NSString *appName = prism_macos_application_menu_title();
  PrismMacosMenu *appSub = [[PrismMacosMenu alloc] initWithTitle:appName];
  [appSub setAutoenablesItems:NO];

  PrismMacosMenuItem *hideItem =
      [[PrismMacosMenuItem alloc] initWithTitle:[NSString stringWithFormat:@"Hide %@", appName]
                                         action:@selector(hide:)
                                  keyEquivalent:@"h"];
  [hideItem setTarget:NSApp];
  [hideItem setKeyEquivalentModifierMask:NSEventModifierFlagCommand];
  [hideItem setEnabled:YES];
  [appSub addItem:hideItem];

  PrismMacosMenuItem *hideOthersItem =
      [[PrismMacosMenuItem alloc] initWithTitle:@"Hide Others"
                                         action:@selector(hideOtherApplications:)
                                  keyEquivalent:@"h"];
  [hideOthersItem setTarget:NSApp];
  [hideOthersItem
      setKeyEquivalentModifierMask:(NSEventModifierFlagCommand | NSEventModifierFlagOption)];
  [hideOthersItem setEnabled:YES];
  [appSub addItem:hideOthersItem];

  PrismMacosMenuItem *showAllItem =
      [[PrismMacosMenuItem alloc] initWithTitle:@"Show All"
                                         action:@selector(unhideAllApplications:)
                                  keyEquivalent:@""];
  [showAllItem setTarget:NSApp];
  [showAllItem setKeyEquivalentModifierMask:0];
  [showAllItem setEnabled:YES];
  [appSub addItem:showAllItem];

  [appSub addItem:[NSMenuItem separatorItem]];

  PrismMacosMenuItem *quitItem =
      [[PrismMacosMenuItem alloc] initWithTitle:[NSString stringWithFormat:@"Quit %@", appName]
                                         action:@selector(terminate:)
                                  keyEquivalent:@"q"];
  [quitItem setTarget:NSApp];
  [quitItem setKeyEquivalentModifierMask:NSEventModifierFlagCommand];
  [quitItem setEnabled:YES];
  [appSub addItem:quitItem];

  PrismMacosMenuItem *appTop =
      [[PrismMacosMenuItem alloc] initWithTitle:appName action:nil keyEquivalent:@""];
  [appTop setEnabled:YES];
  [appTop setSubmenu:appSub];

  menu->app_menu = appSub;
  menu->app_menu_item = appTop;
}

static void detach_submenu_from_nsapp_special_slots(NSMenu *sub);

static void teardown_app_menu(prism_macos_menu_t *menu) {
  if (menu == NULL) {
    return;
  }
  if (menu->app_menu_item != nil) {
    if ([menu->app_menu_item menu] != nil) {
      [[menu->app_menu_item menu] removeItem:menu->app_menu_item];
    }
    [menu->app_menu_item setSubmenu:nil];
    [menu->app_menu_item setTarget:nil];
    [menu->app_menu_item setAction:nil];
    menu->app_menu_item = nil;
  }
  if (menu->app_menu != nil) {
    detach_submenu_from_nsapp_special_slots(menu->app_menu);
    NSArray<NSMenuItem *> *app_items = [[menu->app_menu itemArray] copy];
    for (NSMenuItem *it in app_items) {
      [it setTarget:nil];
      [it setAction:nil];
    }
    [menu->app_menu removeAllItems];
    menu->app_menu = nil;
  }
}

static void ensure_live_appkit_containers(prism_macos_menu_t *menu) {
  if (menu->action_target == nil) {
    menu->action_target = [[PrismMacosMenuTarget alloc] initWithOwner:menu];
  }
  if (menu->main_menu == nil) {
    menu->main_menu = [[PrismMacosMenu alloc] initWithTitle:@"MainMenu"];
    [menu->main_menu setAutoenablesItems:NO];
  }
  menu->main_menu.prismTarget = menu->action_target;
  ensure_app_menu_created(menu);
  if (menu->items == nil) {
    menu->items = [[NSMutableDictionary alloc] init];
  }
  if (menu->submenus == nil) {
    menu->submenus = [[NSMutableDictionary alloc] init];
  }
}

static void detach_submenu_from_nsapp_special_slots(NSMenu *sub) {
  if (sub == nil) {
    return;
  }
  if ([NSApp windowsMenu] == sub) {
    [NSApp setWindowsMenu:nil];
  }
  if ([NSApp servicesMenu] == sub) {
    [NSApp setServicesMenu:nil];
  }
  if ([NSApp helpMenu] == sub) {
    [NSApp setHelpMenu:nil];
  }
}

static void detach_and_clear_appkit_items(prism_macos_menu_t *menu) {
  if (menu->main_menu != nil) {
    [menu->main_menu removeAllItems];
  }
  if (menu->submenus != nil) {
    [menu->submenus enumerateKeysAndObjectsUsingBlock:^(
                        NSNumber *key, PrismMacosMenu *sub, BOOL *stop) {
      (void)key;
      (void)stop;
      detach_submenu_from_nsapp_special_slots(sub);
      sub.prismTarget = nil;
      [sub removeAllItems];
    }];
    [menu->submenus removeAllObjects];
  }
  if (menu->items != nil) {
    [menu->items enumerateKeysAndObjectsUsingBlock:^(
                     NSNumber *key, NSMenuItem *item, BOOL *stop) {
      (void)key;
      (void)stop;
      if ([item submenu] != nil) {
        [item setSubmenu:nil];
      }
      [item setTarget:nil];
      [item setAction:nil];
    }];
    [menu->items removeAllObjects];
  }
}

static void apply_node_properties_to_item(
    prism_macos_menu_t *menu,
    const prism_menu_node_t *node,
    NSMenuItem *item) {
  if (node->kind == PRISM_MENU_ITEM_KIND_SEPARATOR) {
    return;
  }
  NSString *title = menu_ns_string_from_utf16(node->title_utf16, node->title_utf16_len);
  BOOL eff_enabled =
      (prism_menu_tree_is_effectively_enabled(&menu->tree, node->item_id) != 0) ? YES : NO;

  [item setTitle:title];
  [item setEnabled:eff_enabled];

  if (node->kind == PRISM_MENU_ITEM_KIND_SUBMENU) {
    PrismMacosMenu *sub = menu->submenus[@(node->item_id)];
    if (sub == nil) {
      sub = [[PrismMacosMenu alloc] initWithTitle:title];
      [sub setAutoenablesItems:NO];
      sub.prismTarget = menu->action_target;
      menu->submenus[@(node->item_id)] = sub;
    } else {
      [sub setTitle:title];
      [sub setAutoenablesItems:NO];
      sub.prismTarget = menu->action_target;
    }
    if ([item submenu] != sub) {
      [item setSubmenu:sub];
    }
    [item setTarget:nil];
    [item setAction:nil];
    [item setTag:0];
    [item setKeyEquivalent:@""];
    [item setKeyEquivalentModifierMask:0];
    [item setState:NSControlStateValueOff];
    return;
  }

  /* Action or Checkbox item */
  if ([item submenu] != nil) {
    [item setSubmenu:nil];
  }
  if ([item isKindOfClass:[PrismMacosMenuItem class]]) {
    PrismMacosMenuItem *pitem = (PrismMacosMenuItem *)item;
    pitem.prismItemId = node->item_id;
    pitem.prismCommandId = node->command_id;
  }
  [item setTag:(NSInteger)node->command_id];
  [item setTarget:menu->action_target];
  [item setAction:@selector(prismMenuItemInvoked:)];

  NSControlStateValue st = NSControlStateValueOff;
  if (node->kind == PRISM_MENU_ITEM_KIND_CHECKBOX &&
      (node->state_flags & PRISM_MENU_STATE_CHECKED) != 0) {
    st = NSControlStateValueOn;
  }
  [item setState:st];

  NSString *ke = @"";
  NSEventModifierFlags mask = 0;
  shortcut_to_appkit(
      node->shortcut_key_code_tag,
      node->shortcut_key_arg,
      node->shortcut_modifiers,
      &ke,
      &mask);
  [item setKeyEquivalent:ke];
  [item setKeyEquivalentModifierMask:mask];
}

static void upsert_single_node_in_appkit(
    prism_macos_menu_t *menu,
    const prism_menu_node_t *node,
    int32_t *out_structure_changed) {
  if (node == NULL || node->item_id < 1) {
    return;
  }
  NSNumber *key = @(node->item_id);
  NSMenuItem *existing = menu->items[key];
  BOOL need_sep = (node->kind == PRISM_MENU_ITEM_KIND_SEPARATOR) ? YES : NO;

  if (existing != nil && [existing isSeparatorItem] != need_sep) {
    if ([existing menu] != nil) {
      [[existing menu] removeItem:existing];
    }
    if ([existing submenu] != nil) {
      [existing setSubmenu:nil];
    }
    [existing setTarget:nil];
    [menu->items removeObjectForKey:key];
    PrismMacosMenu *old_sub = menu->submenus[key];
    if (old_sub != nil) {
      detach_submenu_from_nsapp_special_slots(old_sub);
      old_sub.prismTarget = nil;
      [old_sub removeAllItems];
      [menu->submenus removeObjectForKey:key];
    }
    existing = nil;
    if (out_structure_changed != NULL) {
      *out_structure_changed = 1;
    }
  }

  if (existing == nil) {
    if (need_sep) {
      existing = [NSMenuItem separatorItem];
    } else {
      existing = [[PrismMacosMenuItem alloc] initWithPrismItemId:node->item_id
                                                       commandId:node->command_id];
      menu->item_create_count += 1;
    }
    if (existing == nil) {
      return;
    }
    menu->items[key] = existing;
    if (out_structure_changed != NULL) {
      *out_structure_changed = 1;
    }
  }

  apply_node_properties_to_item(menu, node, existing);
  menu->incremental_sync_count += 1;
}

typedef struct upsert_all_ctx {
  prism_macos_menu_t *menu;
  int32_t structure_changed;
} upsert_all_ctx_t;

static void visit_upsert_all_nodes(const prism_menu_node_t *node, void *ctx) {
  upsert_all_ctx_t *u = (upsert_all_ctx_t *)ctx;
  upsert_single_node_in_appkit(u->menu, node, &u->structure_changed);
}

static void sync_nsmenu_children_with_prefix(
    prism_macos_menu_t *menu,
    NSMenu *nsmenu,
    NSMenuItem *prefix_item,
    const int32_t *child_ids,
    int32_t child_count) {
  if (nsmenu == nil) {
    return;
  }
  [nsmenu setAutoenablesItems:NO];

  NSUInteger extra = (prefix_item != nil) ? 1U : 0U;
  NSMutableArray<NSMenuItem *> *desired =
      [NSMutableArray arrayWithCapacity:(child_count > 0 ? ((NSUInteger)child_count + extra) : extra)];
  if (prefix_item != nil) {
    [desired addObject:prefix_item];
  }
  for (int32_t i = 0; i < child_count; i++) {
    NSMenuItem *item = menu->items[@(child_ids[i])];
    if (item != nil) {
      [desired addObject:item];
    }
  }

  NSArray<NSMenuItem *> *current = [nsmenu itemArray];
  BOOL identical = ([current count] == [desired count]);
  if (identical) {
    NSUInteger n = [desired count];
    for (NSUInteger i = 0; i < n; i++) {
      if (current[i] != desired[i]) {
        identical = NO;
        break;
      }
    }
  }
  if (identical) {
    return;
  }

  [nsmenu removeAllItems];
  for (NSMenuItem *item in desired) {
    if ([item menu] != nil) {
      [[item menu] removeItem:item];
    }
    [nsmenu addItem:item];
  }
}

static void sync_nsmenu_children(
    prism_macos_menu_t *menu,
    NSMenu *nsmenu,
    const int32_t *child_ids,
    int32_t child_count) {
  sync_nsmenu_children_with_prefix(menu, nsmenu, nil, child_ids, child_count);
}

static void visit_sync_submenu_children(const prism_menu_node_t *node, void *ctx) {
  prism_macos_menu_t *menu = (prism_macos_menu_t *)ctx;
  if (node == NULL || node->kind != PRISM_MENU_ITEM_KIND_SUBMENU) {
    return;
  }
  PrismMacosMenu *sub = menu->submenus[@(node->item_id)];
  if (sub != nil) {
    sync_nsmenu_children(menu, sub, node->children, node->child_count);
  }
}

static void populate_popup_menu_recursive(
    prism_macos_menu_t *menu,
    PrismMacosMenu *target_nsmenu,
    const int32_t *child_ids,
    int32_t child_count,
    int32_t depth) {
  if (depth > 32 || target_nsmenu == nil || child_ids == NULL || child_count <= 0) {
    return;
  }
  [target_nsmenu setAutoenablesItems:NO];
  for (int32_t i = 0; i < child_count; i++) {
    const prism_menu_node_t *node = prism_menu_tree_find(&menu->tree, child_ids[i]);
    if (node == NULL) {
      continue;
    }
    if (node->kind == PRISM_MENU_ITEM_KIND_SEPARATOR) {
      [target_nsmenu addItem:[NSMenuItem separatorItem]];
      continue;
    }
    PrismMacosMenuItem *item =
        [[PrismMacosMenuItem alloc] initWithPrismItemId:node->item_id
                                              commandId:node->command_id];
    NSString *title = menu_ns_string_from_utf16(node->title_utf16, node->title_utf16_len);
    BOOL eff_enabled =
        (prism_menu_tree_is_effectively_enabled(&menu->tree, node->item_id) != 0) ? YES : NO;
    [item setTitle:title];
    [item setEnabled:eff_enabled];

    if (node->kind == PRISM_MENU_ITEM_KIND_SUBMENU) {
      PrismMacosMenu *sub = [[PrismMacosMenu alloc] initWithTitle:title];
      [sub setAutoenablesItems:NO];
      sub.prismTarget = menu->action_target;
      populate_popup_menu_recursive(menu, sub, node->children, node->child_count, depth + 1);
      [item setSubmenu:sub];
    } else {
      [item setTag:(NSInteger)node->command_id];
      [item setTarget:menu->action_target];
      [item setAction:@selector(prismMenuItemInvoked:)];
      NSControlStateValue st =
          (node->kind == PRISM_MENU_ITEM_KIND_CHECKBOX &&
           (node->state_flags & PRISM_MENU_STATE_CHECKED) != 0)
              ? NSControlStateValueOn
              : NSControlStateValueOff;
      [item setState:st];
      NSString *ke = @"";
      NSEventModifierFlags mask = 0;
      shortcut_to_appkit(
          node->shortcut_key_code_tag,
          node->shortcut_key_arg,
          node->shortcut_modifiers,
          &ke,
          &mask);
      [item setKeyEquivalent:ke];
      [item setKeyEquivalentModifierMask:mask];
    }
    [target_nsmenu addItem:item];
  }
}

/* ---- Public C / ObjC lifecycle & query API ---- */

int32_t prism_macos_menu_live_object_count(void) {
  return atomic_load(&g_prism_macos_menu_live_objects);
}

prism_macos_menu_t *prism_macos_menu_create(prism_macos_host_t *host) {
  if (host == NULL) {
    return NULL;
  }
  prism_macos_menu_t *menu = (prism_macos_menu_t *)calloc(1, sizeof(prism_macos_menu_t));
  if (menu == NULL) {
    return NULL;
  }
  menu->host = host;

  prism_menu_tree_hooks_t hooks;
  memset(&hooks, 0, sizeof(hooks));
  hooks.user_data = menu;
  hooks.on_tree_reset = macos_menu_hook_on_tree_reset;
  hooks.on_item_upsert = macos_menu_hook_on_item_upsert;
  hooks.on_item_remove = macos_menu_hook_on_item_remove;
  hooks.on_roots_changed = macos_menu_hook_on_roots_changed;
  hooks.on_modal_changed = macos_menu_hook_on_modal_changed;
  prism_menu_tree_init(&menu->tree, &hooks);
  return menu;
}

void prism_macos_menu_on_update(
    prism_macos_menu_t *menu,
    uint64_t window_handle,
    const uint8_t *update_bytes,
    int32_t update_len) {
  if (menu == NULL || menu->host == NULL) {
    return;
  }
  uint64_t expected = prism_macos_host_get_window_handle(menu->host);
  if (expected != PRISM_INVALID_WINDOW_HANDLE && window_handle != expected) {
    prism_macos_host_note_wrong_handle_callback(menu->host);
    return;
  }
  menu->update_calls += 1;
  if (update_bytes == NULL || update_len <= 0) {
    menu->decode_errors += 1;
    return;
  }
  int32_t err_off = 0;
  int32_t rc = prism_menu_tree_apply_bytes(
      &menu->tree, update_bytes, (size_t)update_len, &err_off);
  if (rc != PRISM_OK) {
    menu->decode_errors += 1;
  }
}

static NSMenu *prism_make_plain_release_menu(void) {
  NSMenu *m = [[NSMenu alloc] initWithTitle:@"MainMenu"];
  NSArray<NSString *> *titles = @[ @"Prism", @"File", @"Edit", @"View", @"Window", @"Help" ];
  for (NSString *t in titles) {
    NSMenuItem *item = [[NSMenuItem alloc] initWithTitle:t action:nil keyEquivalent:@""];
    [item setSubmenu:[[NSMenu alloc] initWithTitle:t]];
    [m addItem:item];
  }
  return m;
}

static void detach_menu_from_all_nswindows(NSMenu *menu_to_detach, NSWindow *host_win) {
  if (menu_to_detach == nil) {
    return;
  }
  if (host_win != nil && [host_win menu] == menu_to_detach) {
    [host_win setMenu:nil];
  }
  /*
   * On modern macOS (e.g., macOS 27 / Sequoia+ TextInputUIMacHelper), system
   * auxiliary NSWindows such as `TUINSWindow` lazily awaken while a host menu
   * is `[NSApp mainMenu]`, causing `-[NSWindow _commonAwake]` to retain it via
   * `-[NSWindow setMenu:]`. Detach only windows pointing at `menu_to_detach`
   * to preserve strict multi-window isolation while ensuring zero ARC leaks.
   */
  if (NSApp != nil) {
    NSArray<NSWindow *> *windows = [[NSApp windows] copy];
    for (NSWindow *w in windows) {
      if ([w menu] == menu_to_detach) {
        [w setMenu:nil];
      }
    }
  }
}

static void detach_main_menu_from_nsapp_cleanly(NSMenu *menu_to_detach) {
  if (menu_to_detach != nil && [NSApp mainMenu] == menu_to_detach) {
    /*
     * On macOS AppKit, once NSApp has entered `-run` in Regular mode, AppKit's
     * menu-bar manager caches special submenus ("View", "Window", "Help", etc.)
     * until replaced by another menu bar. Swapping a plain system NSMenu before
     * clearing items and setting `nil` guarantees immediate ARC deallocation of
     * `PrismMacosMenu` without mutating a live `[NSApp mainMenu]`.
     */
    [NSApp setMainMenu:prism_make_plain_release_menu()];
    [NSApp setMainMenu:nil];
  }
}

void prism_macos_menu_flush(prism_macos_menu_t *menu) {
  if (menu == NULL || !menu->needs_flush || menu->in_flush) {
    return;
  }
  if (menu->host == NULL || prism_macos_host_is_closed_or_destroyed(menu->host)) {
    menu->needs_flush = 0;
    menu->dirty_item_count = 0;
    menu->removed_item_count = 0;
    menu->has_attached_once = 0;
    menu->pending_full_reset = 0;
    menu->pending_structure_sync = 0;
    menu->pending_all_states_refresh = 0;
    return;
  }

  menu->in_flush = 1;
  @autoreleasepool {
    int32_t full_reset = menu->pending_full_reset;
    int32_t structure_sync = menu->pending_structure_sync;
    int32_t all_states = menu->pending_all_states_refresh;

    menu->pending_full_reset = 0;
    menu->pending_structure_sync = 0;
    menu->pending_all_states_refresh = 0;
    menu->needs_flush = 0;

    if (menu->tree.root_count <= 0 && prism_menu_tree_live_count(&menu->tree) == 0) {
      /* Empty menu bar: detach NSApp.mainMenu first (if owned by this window, N-04), then clear items. */
      detach_main_menu_from_nsapp_cleanly(menu->main_menu);
      detach_and_clear_appkit_items(menu);
      teardown_app_menu(menu);
      NSWindow *win = (menu->host != NULL) ? prism_macos_host_get_nswindow(menu->host) : nil;
      detach_menu_from_all_nswindows(menu->main_menu, win);
      menu->main_menu = nil;
      if (menu->action_target != nil) {
        [menu->action_target invalidate];
        menu->action_target = nil;
      }
      menu->dirty_item_count = 0;
      menu->removed_item_count = 0;
      menu->has_attached_once = 0;
      menu->in_flush = 0;
      return;
    }

    ensure_live_appkit_containers(menu);

    if (full_reset) {
      detach_and_clear_appkit_items(menu);
      menu->full_rebuild_count += 1;
      upsert_all_ctx_t ctx = {menu, 1};
      (void)prism_menu_tree_for_each(&menu->tree, visit_upsert_all_nodes, &ctx);
      structure_sync = 1;
    } else {
      for (int32_t i = 0; i < menu->removed_item_count; i++) {
        NSNumber *key = @(menu->removed_items[i]);
        NSMenuItem *item = menu->items[key];
        if (item != nil) {
          if ([item menu] != nil) {
            [[item menu] removeItem:item];
          }
          if ([item submenu] != nil) {
            [item setSubmenu:nil];
          }
          [item setTarget:nil];
          [item setAction:nil];
          [menu->items removeObjectForKey:key];
          structure_sync = 1;
        }
        PrismMacosMenu *sub = menu->submenus[key];
        if (sub != nil) {
          detach_submenu_from_nsapp_special_slots(sub);
          sub.prismTarget = nil;
          [sub removeAllItems];
          [menu->submenus removeObjectForKey:key];
          structure_sync = 1;
        }
      }

      if (all_states) {
        upsert_all_ctx_t ctx = {menu, structure_sync};
        (void)prism_menu_tree_for_each(&menu->tree, visit_upsert_all_nodes, &ctx);
        structure_sync = ctx.structure_changed;
      } else {
        for (int32_t i = 0; i < menu->dirty_item_count; i++) {
          const prism_menu_node_t *node =
              prism_menu_tree_find(&menu->tree, menu->dirty_items[i]);
          if (node != NULL) {
            upsert_single_node_in_appkit(menu, node, &structure_sync);
          }
        }
      }
    }

    menu->dirty_item_count = 0;
    menu->removed_item_count = 0;

    if (menu->app_menu_item != nil &&
        ([menu->main_menu numberOfItems] == 0 ||
         [menu->main_menu itemAtIndex:0] != menu->app_menu_item)) {
      structure_sync = 1;
    }

    if (structure_sync) {
      sync_nsmenu_children_with_prefix(
          menu, menu->main_menu, menu->app_menu_item, menu->tree.root_ids, menu->tree.root_count);
      (void)prism_menu_tree_for_each(&menu->tree, visit_sync_submenu_children, menu);
    }

    if (menu->main_menu != nil) {
      NSWindow *win = (menu->host != NULL) ? prism_macos_host_get_nswindow(menu->host) : nil;
      NSWindow *app_key_win = (NSApp != nil) ? [NSApp keyWindow] : nil;
      NSWindow *effective_key_win =
          (app_key_win != nil) ? app_key_win : g_prism_active_key_window;
      BOOL is_key = (win != nil && ([win isKeyWindow] || effective_key_win == win));
      BOOL other_is_key = (effective_key_win != nil && effective_key_win != win);
      if (is_key) {
        if ([NSApp mainMenu] != menu->main_menu) {
          [NSApp setMainMenu:menu->main_menu];
        }
        menu->has_attached_once = 1;
      } else if (!other_is_key &&
                 ([NSApp mainMenu] == nil || !menu->has_attached_once)) {
        [NSApp setMainMenu:menu->main_menu];
        menu->has_attached_once = 1;
      }
    }
  }
  menu->in_flush = 0;
}

void prism_macos_menu_note_window_became_key(prism_macos_menu_t *menu) {
  if (menu == NULL || menu->host == NULL ||
      prism_macos_host_is_closed_or_destroyed(menu->host)) {
    return;
  }
  NSWindow *win = prism_macos_host_get_nswindow(menu->host);
  if (win != nil) {
    g_prism_active_key_window = win;
  }
}

void prism_macos_menu_note_window_resigned_key(prism_macos_menu_t *menu) {
  if (menu == NULL || menu->host == NULL) {
    return;
  }
  NSWindow *win = prism_macos_host_get_nswindow(menu->host);
  if (win != nil && g_prism_active_key_window == win) {
    g_prism_active_key_window = nil;
  }
}

void prism_macos_menu_teardown(prism_macos_menu_t *menu) {
  if (menu == NULL) {
    return;
  }
  @autoreleasepool {
    menu->needs_flush = 0;
    menu->pending_full_reset = 0;
    menu->pending_structure_sync = 0;
    menu->pending_all_states_refresh = 0;
    menu->dirty_item_count = 0;
    menu->removed_item_count = 0;
    menu->has_attached_once = 0;

    /* N-04 multi-window isolation: ONLY detach NSApp.mainMenu if it belongs to this window, before mutating items! */
    prism_macos_menu_note_window_resigned_key(menu);
    detach_main_menu_from_nsapp_cleanly(menu->main_menu);
    detach_and_clear_appkit_items(menu);
    teardown_app_menu(menu);
    NSWindow *win = (menu->host != NULL) ? prism_macos_host_get_nswindow(menu->host) : nil;
    detach_menu_from_all_nswindows(menu->main_menu, win);
    if (menu->action_target != nil) {
      [menu->action_target invalidate];
      menu->action_target = nil;
    }
    menu->main_menu = nil;
    menu->items = nil;
    menu->submenus = nil;
    prism_menu_tree_clear(&menu->tree);
  }
  /*
   * When the last window tears down, drain any non-blocking main RunLoop
   * menu-bar sync callback queued asynchronously by AppKit during `[NSApp run]`.
   */
  if ([NSThread isMainThread] &&
      prism_bridge_window_active_count() == 0 &&
      prism_macos_menu_live_object_count() > 0) {
    for (int pass = 0; pass < 8 && prism_macos_menu_live_object_count() > 0; pass++) {
      @autoreleasepool {
        CFRunLoopRunResult res = CFRunLoopRunInMode(kCFRunLoopDefaultMode, 0.005, true);
        if (res != kCFRunLoopRunHandledSource && res != kCFRunLoopRunTimedOut) {
          break;
        }
      }
    }
  }
}

void prism_macos_menu_destroy(prism_macos_menu_t *menu) {
  if (menu == NULL) {
    return;
  }
  @autoreleasepool {
    prism_macos_menu_teardown(menu);
    prism_menu_tree_destroy(&menu->tree);
    free(menu->dirty_items);
    menu->dirty_items = NULL;
    menu->dirty_item_count = 0;
    menu->dirty_item_cap = 0;
    free(menu->removed_items);
    menu->removed_items = NULL;
    menu->removed_item_count = 0;
    menu->removed_item_cap = 0;
    menu->host = NULL;
    free(menu);
  }
}

NSMenu *prism_macos_menu_get_main_menu(const prism_macos_menu_t *menu) {
  return (menu != NULL) ? menu->main_menu : nil;
}

void prism_macos_menu_activate_main_menu(prism_macos_menu_t *menu) {
  if (menu == NULL || menu->host == NULL ||
      prism_macos_host_is_closed_or_destroyed(menu->host)) {
    return;
  }
  @autoreleasepool {
    if (menu->main_menu != nil) {
      [NSApp setMainMenu:menu->main_menu];
      menu->has_attached_once = 1;
    }
  }
}

NSMenu *prism_macos_menu_create_popup_menu(
    prism_macos_menu_t *menu,
    int32_t root_item_id) {
  if (menu == NULL || menu->host == NULL ||
      prism_macos_host_is_closed_or_destroyed(menu->host)) {
    return nil;
  }
  if (prism_menu_tree_live_count(&menu->tree) == 0) {
    return nil;
  }
  ensure_live_appkit_containers(menu);
  if (root_item_id == 0) {
    PrismMacosMenu *popup = [[PrismMacosMenu alloc] initWithTitle:@"PopupMenu"];
    [popup setAutoenablesItems:NO];
    popup.prismTarget = menu->action_target;
    populate_popup_menu_recursive(menu, popup, menu->tree.root_ids, menu->tree.root_count, 0);
    return popup;
  }
  const prism_menu_node_t *root_node = prism_menu_tree_find(&menu->tree, root_item_id);
  if (root_node == NULL || root_node->kind != PRISM_MENU_ITEM_KIND_SUBMENU) {
    return nil;
  }
  NSString *title = menu_ns_string_from_utf16(root_node->title_utf16, root_node->title_utf16_len);
  PrismMacosMenu *popup = [[PrismMacosMenu alloc] initWithTitle:title];
  [popup setAutoenablesItems:NO];
  popup.prismTarget = menu->action_target;
  populate_popup_menu_recursive(menu, popup, root_node->children, root_node->child_count, 0);
  return popup;
}

NSMenuItem *prism_macos_menu_item_for_id(
    const prism_macos_menu_t *menu,
    int32_t item_id) {
  if (menu == NULL || menu->items == nil || item_id < 1) {
    return nil;
  }
  return menu->items[@(item_id)];
}

NSMenuItem *prism_macos_menu_item_for_command(
    const prism_macos_menu_t *menu,
    int32_t command_id) {
  if (menu == NULL || command_id < 1) {
    return nil;
  }
  const prism_menu_node_t *node = prism_menu_tree_find_by_command(&menu->tree, command_id);
  if (node == NULL) {
    return nil;
  }
  return prism_macos_menu_item_for_id(menu, node->item_id);
}

BOOL prism_macos_menu_perform_key_equivalent(
    prism_macos_menu_t *menu,
    NSEvent *event) {
  if (menu == NULL || menu->main_menu == nil || event == nil ||
      menu->host == NULL || prism_macos_host_is_closed_or_destroyed(menu->host)) {
    return NO;
  }
  if (prism_macos_host_should_route_standard_edit_shortcut(menu->host, event)) {
    prism_macos_host_dispatch_editor_priority_shortcut(menu->host, event);
    return YES;
  }
  return [menu->main_menu performKeyEquivalent:event];
}

BOOL prism_macos_menu_perform_app_key_equivalent(
    prism_macos_menu_t *menu,
    NSEvent *event) {
  if (menu == NULL || menu->main_menu == nil || event == nil ||
      menu->host == NULL || prism_macos_host_is_closed_or_destroyed(menu->host) ||
      menu->in_key_equivalent > 0) {
    return NO;
  }
  if (prism_macos_host_should_route_standard_edit_shortcut(menu->host, event)) {
    return NO;
  }
  NSArray<NSMenuItem *> *top_items = [[menu->main_menu itemArray] copy];
  for (NSMenuItem *top in top_items) {
    if (top == menu->app_menu_item) {
      continue;
    }
    NSMenu *sub = [top submenu];
    if (sub != nil && [sub performKeyEquivalent:event]) {
      return YES;
    }
  }
  return NO;
}

const prism_menu_tree_t *prism_macos_menu_get_tree(const prism_macos_menu_t *menu) {
  return (menu != NULL) ? &menu->tree : NULL;
}

prism_macos_menu_stats_t prism_macos_menu_get_stats(const prism_macos_menu_t *menu) {
  prism_macos_menu_stats_t st;
  memset(&st, 0, sizeof(st));
  if (menu == NULL) {
    return st;
  }
  st.update_calls = menu->update_calls;
  st.decode_errors = menu->decode_errors;
  st.live_node_count = prism_menu_tree_live_count(&menu->tree);
  st.tracked_item_count = (menu->items != nil) ? (int32_t)[menu->items count] : 0;
  st.tracked_submenu_count = (menu->submenus != nil) ? (int32_t)[menu->submenus count] : 0;
  st.full_rebuild_count = menu->full_rebuild_count;
  st.incremental_sync_count = menu->incremental_sync_count;
  st.item_create_count = menu->item_create_count;
  st.commands_dispatched = menu->commands_dispatched;
  st.commands_rejected = menu->commands_rejected;
  st.reentrancy_errors = menu->reentrancy_errors;
  st.last_command_source = menu->last_command_source;
  st.commands_via_menu_count = menu->commands_via_menu_count;
  st.commands_via_accelerator_count = menu->commands_via_accelerator_count;
  @autoreleasepool {
    st.is_attached_to_nsapp =
        (menu->main_menu != nil && [NSApp mainMenu] == menu->main_menu) ? 1 : 0;
  }
  return st;
}
