#import "prism_macos_a11y.h"

#import <stdatomic.h>
#import <stdlib.h>
#import <string.h>

static _Atomic int32_t g_prism_macos_a11y_live_elements = 0;

struct prism_macos_a11y {
  prism_macos_host_t *host;
  prism_a11y_tree_t tree;
  NSMutableDictionary<NSNumber *, PrismA11yElement *> *elements;

  /* Deferred focus/modal notifications posted ONLY after callbacks return (D-04). */
  prism_macos_a11y_focus_notif_t *pending_focus;
  int32_t pending_focus_count;
  int32_t pending_focus_cap;
  int32_t pending_modal_notification;
  int32_t in_flush;

  /* Observable log of actually posted OS focus notifications. */
  prism_macos_a11y_focus_notif_t *posted_focus;
  int32_t posted_focus_count;
  int32_t posted_focus_cap;

  prism_macos_a11y_focus_observer_fn focus_observer;
  void *focus_observer_ctx;

  /* Telemetry */
  int32_t update_calls;
  int32_t decode_errors;
  int32_t focus_notifications_posted;
  int32_t actions_dispatched;
  int32_t actions_rejected;
  int32_t reentrancy_errors;
};

/* ---- Internal PrismA11yElement interface ---- */

@interface PrismA11yElement ()
@property(nonatomic, assign) prism_macos_a11y_t *owner;
@property(nonatomic, assign) int32_t nodeId;
- (instancetype)initWithOwner:(prism_macos_a11y_t *)owner nodeId:(int32_t)nodeId;
- (void)invalidate;
@end

static int32_t append_focus_notif(
    prism_macos_a11y_focus_notif_t **arr,
    int32_t *count,
    int32_t *cap,
    int32_t prev_id,
    int32_t cur_id) {
  if (*count >= *cap) {
    int32_t next_cap = (*cap > 0) ? (*cap * 2) : 16;
    prism_macos_a11y_focus_notif_t *next = (prism_macos_a11y_focus_notif_t *)realloc(
        *arr, (size_t)next_cap * sizeof(prism_macos_a11y_focus_notif_t));
    if (next == NULL) {
      return PRISM_ERR_OUT_OF_MEMORY;
    }
    *arr = next;
    *cap = next_cap;
  }
  (*arr)[*count].previous_id = prev_id;
  (*arr)[*count].current_id = cur_id;
  *count += 1;
  return PRISM_OK;
}

static NSString *ns_string_from_utf16(const uint16_t *u16, int32_t len) {
  if (len <= 0 || u16 == NULL) {
    return @"";
  }
  return [[NSString alloc] initWithCharacters:(const unichar *)u16 length:(NSUInteger)len];
}

int32_t prism_macos_a11y_live_element_count(void) {
  return atomic_load(&g_prism_macos_a11y_live_elements);
}

NSAccessibilityRole prism_macos_a11y_role_for_tag(int32_t role_tag) {
  switch (role_tag) {
    case PRISM_A11Y_ROLE_WINDOW:
      return NSAccessibilityWindowRole;
    case PRISM_A11Y_ROLE_GROUP:
      return NSAccessibilityGroupRole;
    case PRISM_A11Y_ROLE_SPLIT_GROUP:
      return NSAccessibilitySplitGroupRole;
    case PRISM_A11Y_ROLE_BUTTON:
      return NSAccessibilityButtonRole;
    case PRISM_A11Y_ROLE_TEXT_FIELD:
      return NSAccessibilityTextFieldRole;
    case PRISM_A11Y_ROLE_LIST:
      return NSAccessibilityListRole;
    case PRISM_A11Y_ROLE_TABLE:
      return NSAccessibilityTableRole;
    case PRISM_A11Y_ROLE_ROW:
      return NSAccessibilityRowRole;
    case PRISM_A11Y_ROLE_CELL:
      return NSAccessibilityCellRole;
    case PRISM_A11Y_ROLE_TREE_ITEM:
      return NSAccessibilityRowRole;
    case PRISM_A11Y_ROLE_MENU:
      return NSAccessibilityMenuRole;
    case PRISM_A11Y_ROLE_MENU_ITEM:
      return NSAccessibilityMenuItemRole;
    case PRISM_A11Y_ROLE_DIALOG:
      return NSAccessibilityGroupRole;
    default:
      return nil;
  }
}

NSAccessibilitySubrole prism_macos_a11y_subrole_for_tag(int32_t role_tag) {
  switch (role_tag) {
    case PRISM_A11Y_ROLE_TREE_ITEM:
      return NSAccessibilityOutlineRowSubrole;
    case PRISM_A11Y_ROLE_DIALOG:
      return NSAccessibilityDialogSubrole;
    default:
      return nil;
  }
}

static const prism_a11y_node_t *element_exposed_node(PrismA11yElement *elem) {
  prism_macos_a11y_t *owner = elem.owner;
  if (owner == NULL || owner->host == NULL || prism_macos_host_is_closed_or_destroyed(owner->host)) {
    return NULL;
  }
  int32_t nid = elem.nodeId;
  if (!prism_a11y_tree_is_exposed(&owner->tree, nid)) {
    return NULL;
  }
  return prism_a11y_tree_find(&owner->tree, nid);
}

static PrismA11yElement *lookup_element_for_id(const prism_macos_a11y_t *a11y, int32_t node_id) {
  if (a11y == NULL || a11y->elements == nil || node_id < 1) {
    return nil;
  }
  return a11y->elements[@(node_id)];
}

static id hit_test_recursive(
    const prism_macos_a11y_t *a11y,
    int32_t node_id,
    double px,
    double py,
    int32_t depth) {
  if (depth > 256 || !prism_a11y_tree_is_exposed(&a11y->tree, node_id)) {
    return nil;
  }
  const prism_a11y_node_t *node = prism_a11y_tree_find(&a11y->tree, node_id);
  if (node == NULL) {
    return nil;
  }
  int contains = (node->bounds.width > 0.0 && node->bounds.height > 0.0 &&
                  px >= node->bounds.x && px < node->bounds.x + node->bounds.width &&
                  py >= node->bounds.y && py < node->bounds.y + node->bounds.height)
                     ? 1
                     : 0;
  /* Clipping virtual containers do not hit-test scrolled-off pinned descendants outside bounds. */
  if ((node->role == PRISM_A11Y_ROLE_TABLE || node->role == PRISM_A11Y_ROLE_LIST) && !contains) {
    return nil;
  }
  for (int32_t i = node->child_count - 1; i >= 0; i--) {
    int32_t cid = node->children[i];
    id child_hit = hit_test_recursive(a11y, cid, px, py, depth + 1);
    if (child_hit != nil) {
      return child_hit;
    }
  }
  if (contains) {
    return lookup_element_for_id(a11y, node_id);
  }
  return nil;
}

static BOOL dispatch_a11y_action_from_element(
    PrismA11yElement *elem,
    int32_t action_tag,
    int32_t required_mask,
    const uint16_t *text_utf16,
    int32_t text_utf16_len) {
  prism_macos_a11y_t *owner = elem.owner;
  if (owner == NULL || owner->host == NULL || prism_macos_host_is_closed_or_destroyed(owner->host)) {
    if (owner != NULL) {
      owner->actions_rejected += 1;
    }
    return NO;
  }
  const prism_a11y_node_t *node = element_exposed_node(elem);
  if (node == NULL ||
      (node->state_flags & PRISM_A11Y_STATE_DISABLED) != 0 ||
      (node->action_mask & required_mask) == 0) {
    owner->actions_rejected += 1;
    return NO;
  }
  prism_macos_host_t *host = owner->host;
  int32_t nid = node->node_id;
  prism_host_event_t ev = prism_event_a11y_action(nid, action_tag, text_utf16, text_utf16_len);
  owner->actions_dispatched += 1;
  int32_t rc = prism_macos_host_dispatch_event(host, &ev);
  if (rc == PRISM_ERR_REENTRANCY) {
    owner->reentrancy_errors += 1;
  }
  return (rc == PRISM_OK) ? YES : NO;
}

/* ---- PrismA11yElement implementation ---- */

@implementation PrismA11yElement

- (instancetype)initWithOwner:(prism_macos_a11y_t *)owner nodeId:(int32_t)nodeId {
  self = [super init];
  if (self != nil) {
    _owner = owner;
    _nodeId = nodeId;
    atomic_fetch_add(&g_prism_macos_a11y_live_elements, 1);
  }
  return self;
}

- (int32_t)prismNodeId {
  return _nodeId;
}

- (void)invalidate {
  _owner = NULL;
}

- (void)dealloc {
  atomic_fetch_sub(&g_prism_macos_a11y_live_elements, 1);
}

- (BOOL)isAccessibilityElement {
  return (element_exposed_node(self) != NULL) ? YES : NO;
}

- (nullable NSAccessibilityRole)accessibilityRole {
  const prism_a11y_node_t *node = element_exposed_node(self);
  if (node == NULL) {
    return nil;
  }
  return prism_macos_a11y_role_for_tag(node->role);
}

- (nullable NSAccessibilitySubrole)accessibilitySubrole {
  const prism_a11y_node_t *node = element_exposed_node(self);
  if (node == NULL) {
    return nil;
  }
  if (node->role == PRISM_A11Y_ROLE_TEXT_FIELD &&
      (node->state_flags & PRISM_A11Y_STATE_SECURE) != 0) {
    return NSAccessibilitySecureTextFieldSubrole;
  }
  return prism_macos_a11y_subrole_for_tag(node->role);
}

- (nullable NSString *)accessibilityTitle {
  const prism_a11y_node_t *node = element_exposed_node(self);
  if (node == NULL) {
    return nil;
  }
  return ns_string_from_utf16(node->name_utf16, node->name_utf16_len);
}

- (nullable NSString *)accessibilityLabel {
  return [self accessibilityTitle];
}

- (nullable NSString *)accessibilityIdentifier {
  const prism_a11y_node_t *node = element_exposed_node(self);
  if (node == NULL) {
    return nil;
  }
  return ns_string_from_utf16(node->identifier_utf16, node->identifier_utf16_len);
}

- (nullable id)accessibilityValue {
  const prism_a11y_node_t *node = element_exposed_node(self);
  if (node == NULL) {
    return nil;
  }
  if (node->role == PRISM_A11Y_ROLE_TEXT_FIELD || node->value_utf16_len > 0) {
    return ns_string_from_utf16(node->value_utf16, node->value_utf16_len);
  }
  if ((node->state_flags & PRISM_A11Y_STATE_CHECKED) != 0) {
    return @(1);
  }
  return nil;
}

- (void)setAccessibilityValue:(nullable id)accessibilityValue {
  prism_macos_a11y_t *owner = _owner;
  if (owner == NULL || owner->host == NULL || prism_macos_host_is_closed_or_destroyed(owner->host)) {
    if (owner != NULL) {
      owner->actions_rejected += 1;
    }
    return;
  }
  NSString *str = nil;
  if (accessibilityValue == nil) {
    str = @"";
  } else if ([accessibilityValue isKindOfClass:[NSString class]]) {
    str = (NSString *)accessibilityValue;
  } else if ([accessibilityValue isKindOfClass:[NSAttributedString class]]) {
    str = [(NSAttributedString *)accessibilityValue string];
  } else {
    owner->actions_rejected += 1;
    return;
  }

  NSUInteger ulen = [str length];
  if (ulen > (NSUInteger)PRISM_HOST_EVENT_MAX_UTF16_LEN) {
    owner->actions_rejected += 1;
    return;
  }
  uint16_t stack_buf[256];
  uint16_t *buf = stack_buf;
  int32_t len32 = (int32_t)ulen;
  if (len32 > 256) {
    buf = (uint16_t *)malloc((size_t)len32 * sizeof(uint16_t));
    if (buf == NULL) {
      owner->actions_rejected += 1;
      return;
    }
  }
  if (len32 > 0) {
    [str getCharacters:(unichar *)buf range:NSMakeRange(0, ulen)];
  }
  (void)dispatch_a11y_action_from_element(
      self,
      PRISM_A11Y_ACTION_SET_VALUE,
      PRISM_A11Y_ACTION_MASK_SET_VALUE,
      (len32 > 0) ? buf : NULL,
      len32);
  if (buf != stack_buf) {
    free(buf);
  }
}

- (NSRect)accessibilityFrame {
  const prism_a11y_node_t *node = element_exposed_node(self);
  if (node == NULL) {
    return NSZeroRect;
  }
  prism_macos_a11y_t *owner = _owner;
  if (owner == NULL || owner->host == NULL) {
    return NSZeroRect;
  }
  NSView *view = prism_macos_host_get_nsview(owner->host);
  NSWindow *window = prism_macos_host_get_nswindow(owner->host);
  if (view == nil || window == nil) {
    return NSZeroRect;
  }
  /*
   * Scene graph world rect is in flipped view logical coordinates (top-left origin, +Y down).
   * Convert via `[view convertRect:worldRect toView:nil]` -> NSWindow bottom-left (+Y up),
   * then `[window convertRectToScreen:]` -> macOS global screen bottom-left (+Y up) (D-06).
   */
  NSRect world_rect = NSMakeRect(
      (CGFloat)node->bounds.x,
      (CGFloat)node->bounds.y,
      (CGFloat)node->bounds.width,
      (CGFloat)node->bounds.height);
  NSRect win_rect = [view convertRect:world_rect toView:nil];
  return [window convertRectToScreen:win_rect];
}

- (nullable id)accessibilityParent {
  const prism_a11y_node_t *node = element_exposed_node(self);
  if (node == NULL) {
    return nil;
  }
  prism_macos_a11y_t *owner = _owner;
  if (owner == NULL || owner->host == NULL) {
    return nil;
  }
  if (node->parent_id >= 1 && prism_a11y_tree_is_exposed(&owner->tree, node->parent_id)) {
    PrismA11yElement *parent_elem = lookup_element_for_id(owner, node->parent_id);
    if (parent_elem != nil) {
      return parent_elem;
    }
  }
  return prism_macos_host_get_nsview(owner->host);
}

- (nullable NSArray *)accessibilityChildren {
  const prism_a11y_node_t *node = element_exposed_node(self);
  if (node == NULL) {
    return @[];
  }
  prism_macos_a11y_t *owner = _owner;
  if (owner == NULL || node->child_count <= 0 || node->children == NULL) {
    return @[];
  }
  NSMutableArray *out = [NSMutableArray arrayWithCapacity:(NSUInteger)node->child_count];
  for (int32_t i = 0; i < node->child_count; i++) {
    int32_t cid = node->children[i];
    /* Single-authority visibility check via shared C11 mirror tree (D-05, N-03). */
    if (!prism_a11y_tree_is_exposed(&owner->tree, cid)) {
      continue;
    }
    PrismA11yElement *child_elem = lookup_element_for_id(owner, cid);
    if (child_elem != nil) {
      [out addObject:child_elem];
    }
  }
  return out;
}

- (nullable id)accessibilityWindow {
  if (element_exposed_node(self) == NULL) {
    return nil;
  }
  prism_macos_a11y_t *owner = _owner;
  return (owner != NULL && owner->host != NULL) ? prism_macos_host_get_nswindow(owner->host) : nil;
}

- (nullable id)accessibilityTopLevelUIElement {
  return [self accessibilityWindow];
}

- (BOOL)isAccessibilityFocused {
  const prism_a11y_node_t *node = element_exposed_node(self);
  if (node == NULL) {
    return NO;
  }
  prism_macos_a11y_t *owner = _owner;
  if (owner == NULL) {
    return NO;
  }
  return ((node->state_flags & PRISM_A11Y_STATE_FOCUSED) != 0 ||
          owner->tree.focused_id == node->node_id)
             ? YES
             : NO;
}

- (void)setAccessibilityFocused:(BOOL)accessibilityFocused {
  if (!accessibilityFocused) {
    return;
  }
  (void)dispatch_a11y_action_from_element(
      self, PRISM_A11Y_ACTION_FOCUS, PRISM_A11Y_ACTION_MASK_FOCUS, NULL, 0);
}

- (BOOL)isAccessibilityEnabled {
  const prism_a11y_node_t *node = element_exposed_node(self);
  if (node == NULL) {
    return NO;
  }
  return ((node->state_flags & PRISM_A11Y_STATE_DISABLED) == 0) ? YES : NO;
}

- (BOOL)isAccessibilityDisclosed {
  const prism_a11y_node_t *node = element_exposed_node(self);
  if (node == NULL) {
    return NO;
  }
  return ((node->state_flags & PRISM_A11Y_STATE_EXPANDED) != 0) ? YES : NO;
}

- (void)setAccessibilityDisclosed:(BOOL)accessibilityDisclosed {
  const prism_a11y_node_t *node = element_exposed_node(self);
  if (node == NULL) {
    if (_owner != NULL) {
      _owner->actions_rejected += 1;
    }
    return;
  }
  BOOL currently_expanded = ((node->state_flags & PRISM_A11Y_STATE_EXPANDED) != 0) ? YES : NO;
  if (accessibilityDisclosed == currently_expanded) {
    return;
  }
  (void)dispatch_a11y_action_from_element(
      self,
      PRISM_A11Y_ACTION_EXPAND_COLLAPSE,
      PRISM_A11Y_ACTION_MASK_EXPAND_COLLAPSE,
      NULL,
      0);
}

- (NSInteger)accessibilityDisclosureLevel {
  const prism_a11y_node_t *node = element_exposed_node(self);
  if (node == NULL || node->tree_level < 0) {
    return 0;
  }
  return (NSInteger)node->tree_level;
}

- (NSRange)accessibilitySelectedTextRange {
  const prism_a11y_node_t *node = element_exposed_node(self);
  if (node == NULL) {
    return NSMakeRange(NSNotFound, 0);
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
  return NSMakeRange((NSUInteger)lo, (NSUInteger)(hi - lo));
}

- (NSInteger)accessibilityNumberOfCharacters {
  const prism_a11y_node_t *node = element_exposed_node(self);
  if (node == NULL || node->value_utf16_len < 0) {
    return 0;
  }
  return (NSInteger)node->value_utf16_len;
}

- (nullable NSString *)accessibilitySelectedText {
  const prism_a11y_node_t *node = element_exposed_node(self);
  if (node == NULL) {
    return nil;
  }
  NSRange r = [self accessibilitySelectedTextRange];
  if (r.location == NSNotFound || r.length == 0 || node->value_utf16 == NULL) {
    return @"";
  }
  return ns_string_from_utf16(node->value_utf16 + r.location, (int32_t)r.length);
}

- (nullable NSString *)accessibilityStringForRange:(NSRange)range {
  const prism_a11y_node_t *node = element_exposed_node(self);
  if (node == NULL || range.location == NSNotFound) {
    return nil;
  }
  int32_t len = (node->value_utf16_len > 0) ? node->value_utf16_len : 0;
  if (range.location >= (NSUInteger)len || range.length == 0 || node->value_utf16 == NULL) {
    return @"";
  }
  NSUInteger avail = (NSUInteger)len - range.location;
  NSUInteger take = (range.length < avail) ? range.length : avail;
  return ns_string_from_utf16(node->value_utf16 + range.location, (int32_t)take);
}

- (NSInteger)accessibilityRowCount {
  const prism_a11y_node_t *node = element_exposed_node(self);
  if (node == NULL || node->row_count < 0) {
    return 0;
  }
  return (NSInteger)node->row_count;
}

- (NSInteger)accessibilityColumnCount {
  const prism_a11y_node_t *node = element_exposed_node(self);
  if (node == NULL || node->col_count < 0) {
    return 0;
  }
  return (NSInteger)node->col_count;
}

- (nullable NSArray *)accessibilityRows {
  const prism_a11y_node_t *node = element_exposed_node(self);
  if (node == NULL) {
    return @[];
  }
  prism_macos_a11y_t *owner = _owner;
  if (owner == NULL || node->child_count <= 0 || node->children == NULL) {
    return @[];
  }
  NSMutableArray *rows = [NSMutableArray array];
  for (int32_t i = 0; i < node->child_count; i++) {
    int32_t cid = node->children[i];
    if (!prism_a11y_tree_is_exposed(&owner->tree, cid)) {
      continue;
    }
    const prism_a11y_node_t *child = prism_a11y_tree_find(&owner->tree, cid);
    if (child != NULL &&
        (child->role == PRISM_A11Y_ROLE_ROW || child->role == PRISM_A11Y_ROLE_TREE_ITEM)) {
      PrismA11yElement *elem = lookup_element_for_id(owner, cid);
      if (elem != nil) {
        [rows addObject:elem];
      }
    }
  }
  return rows;
}

- (nullable NSArray *)accessibilityVisibleRows {
  return [self accessibilityRows];
}

- (NSInteger)accessibilityIndex {
  const prism_a11y_node_t *node = element_exposed_node(self);
  if (node == NULL) {
    return 0;
  }
  if (node->role == PRISM_A11Y_ROLE_CELL) {
    return (node->col_index >= 0) ? (NSInteger)node->col_index : 0;
  }
  return (node->row_index >= 0) ? (NSInteger)node->row_index : 0;
}

- (NSRange)accessibilityRowIndexRange {
  const prism_a11y_node_t *node = element_exposed_node(self);
  if (node == NULL) {
    return NSMakeRange(0, 0);
  }
  if (node->role == PRISM_A11Y_ROLE_TABLE || node->role == PRISM_A11Y_ROLE_LIST) {
    return NSMakeRange(0, (node->row_count > 0) ? (NSUInteger)node->row_count : 0);
  }
  if (node->row_index >= 0) {
    return NSMakeRange((NSUInteger)node->row_index, 1);
  }
  return NSMakeRange(0, 0);
}

- (NSRange)accessibilityColumnIndexRange {
  const prism_a11y_node_t *node = element_exposed_node(self);
  if (node == NULL) {
    return NSMakeRange(0, 0);
  }
  if (node->role == PRISM_A11Y_ROLE_TABLE) {
    return NSMakeRange(0, (node->col_count > 0) ? (NSUInteger)node->col_count : 0);
  }
  if (node->col_index >= 0) {
    return NSMakeRange((NSUInteger)node->col_index, 1);
  }
  return NSMakeRange(0, 0);
}

- (BOOL)accessibilityPerformPress {
  return dispatch_a11y_action_from_element(
      self, PRISM_A11Y_ACTION_PRESS, PRISM_A11Y_ACTION_MASK_PRESS, NULL, 0);
}

- (BOOL)accessibilityPerformScrollIntoView {
  return dispatch_a11y_action_from_element(
      self,
      PRISM_A11Y_ACTION_SCROLL_INTO_VIEW,
      PRISM_A11Y_ACTION_MASK_SCROLL_INTO_VIEW,
      NULL,
      0);
}

- (nullable NSArray<NSAccessibilityCustomAction *> *)accessibilityCustomActions {
  const prism_a11y_node_t *node = element_exposed_node(self);
  if (node == NULL || (node->action_mask & PRISM_A11Y_ACTION_MASK_SCROLL_INTO_VIEW) == 0) {
    return @[];
  }
  /* NSAccessibilityCustomAction holds a weak reference to target (zero retain cycle). */
  NSAccessibilityCustomAction *scrollAction = [[NSAccessibilityCustomAction alloc]
      initWithName:@"ScrollIntoView"
            target:self
          selector:@selector(accessibilityPerformScrollIntoView)];
  return (scrollAction != nil) ? @[ scrollAction ] : @[];
}

- (nullable id)accessibilityHitTest:(NSPoint)point {
  prism_macos_a11y_t *owner = _owner;
  if (owner == NULL || owner->host == NULL || prism_macos_host_is_closed_or_destroyed(owner->host)) {
    return nil;
  }
  NSView *view = prism_macos_host_get_nsview(owner->host);
  NSWindow *window = prism_macos_host_get_nswindow(owner->host);
  if (view == nil || window == nil) {
    return nil;
  }
  NSRect win_r = [window convertRectFromScreen:NSMakeRect(point.x, point.y, 0.0, 0.0)];
  NSPoint view_pt = [view convertPoint:win_r.origin fromView:nil];
  return hit_test_recursive(owner, _nodeId, (double)view_pt.x, (double)view_pt.y, 0);
}

- (nullable id)accessibilityFocusedUIElement {
  prism_macos_a11y_t *owner = _owner;
  if (owner == NULL) {
    return nil;
  }
  return prism_macos_a11y_focused_element(owner);
}

- (BOOL)isAccessibilitySelectorAllowed:(SEL)selector {
  const prism_a11y_node_t *node = element_exposed_node(self);
  if (node == NULL) {
    return NO;
  }
  if (selector == @selector(accessibilityPerformPress)) {
    return ((node->action_mask & PRISM_A11Y_ACTION_MASK_PRESS) != 0) ? YES : NO;
  }
  if (selector == @selector(setAccessibilityFocused:)) {
    return ((node->action_mask & PRISM_A11Y_ACTION_MASK_FOCUS) != 0) ? YES : NO;
  }
  if (selector == @selector(setAccessibilityValue:)) {
    return ((node->action_mask & PRISM_A11Y_ACTION_MASK_SET_VALUE) != 0) ? YES : NO;
  }
  if (selector == @selector(setAccessibilityDisclosed:)) {
    return ((node->action_mask & PRISM_A11Y_ACTION_MASK_EXPAND_COLLAPSE) != 0) ? YES : NO;
  }
  if (selector == @selector(accessibilityCustomActions)) {
    return ((node->action_mask & PRISM_A11Y_ACTION_MASK_SCROLL_INTO_VIEW) != 0) ? YES : NO;
  }
  if (selector == @selector(accessibilitySelectedTextRange) ||
      selector == @selector(accessibilitySelectedText) ||
      selector == @selector(accessibilityNumberOfCharacters)) {
    return (node->role == PRISM_A11Y_ROLE_TEXT_FIELD) ? YES : NO;
  }
  return [super isAccessibilitySelectorAllowed:selector];
}

@end

/* ---- C11 mirror tree hooks (D-04: zero OS notifications inside callback!) ---- */

static void macos_a11y_hook_on_tree_reset(void *user_data) {
  prism_macos_a11y_t *a11y = (prism_macos_a11y_t *)user_data;
  if (a11y == NULL || a11y->elements == nil) {
    return;
  }
  @autoreleasepool {
    [a11y->elements enumerateKeysAndObjectsUsingBlock:^(
                        NSNumber *key, PrismA11yElement *elem, BOOL *stop) {
      (void)key;
      (void)stop;
      [elem invalidate];
    }];
    [a11y->elements removeAllObjects];
  }
}

static void macos_a11y_hook_on_node_upsert(
    void *user_data,
    const prism_a11y_node_t *node,
    int32_t is_new) {
  (void)is_new;
  prism_macos_a11y_t *a11y = (prism_macos_a11y_t *)user_data;
  if (a11y == NULL || a11y->elements == nil || node == NULL || node->node_id < 1) {
    return;
  }
  @autoreleasepool {
    NSNumber *key = @(node->node_id);
    if (a11y->elements[key] == nil) {
      PrismA11yElement *elem =
          [[PrismA11yElement alloc] initWithOwner:a11y nodeId:node->node_id];
      if (elem != nil) {
        a11y->elements[key] = elem;
      }
    }
  }
}

static void macos_a11y_hook_on_node_remove(void *user_data, int32_t node_id) {
  prism_macos_a11y_t *a11y = (prism_macos_a11y_t *)user_data;
  if (a11y == NULL || a11y->elements == nil || node_id < 1) {
    return;
  }
  @autoreleasepool {
    NSNumber *key = @(node_id);
    PrismA11yElement *elem = a11y->elements[key];
    if (elem != nil) {
      [elem invalidate];
      [a11y->elements removeObjectForKey:key];
    }
  }
}

static void macos_a11y_hook_on_focus_changed(
    void *user_data,
    int32_t previous_id,
    int32_t current_id) {
  prism_macos_a11y_t *a11y = (prism_macos_a11y_t *)user_data;
  if (a11y == NULL) {
    return;
  }
  /* Queue for post-callback delivery so OS notification never reenters MoonBit (D-04). */
  (void)append_focus_notif(
      &a11y->pending_focus,
      &a11y->pending_focus_count,
      &a11y->pending_focus_cap,
      previous_id,
      current_id);
}

static void macos_a11y_hook_on_modal_changed(
    void *user_data,
    int32_t previous_modal_id,
    int32_t current_modal_id) {
  (void)previous_modal_id;
  (void)current_modal_id;
  prism_macos_a11y_t *a11y = (prism_macos_a11y_t *)user_data;
  if (a11y == NULL) {
    return;
  }
  a11y->pending_modal_notification = 1;
}

/* ---- Public / Host lifecycle API ---- */

prism_macos_a11y_t *prism_macos_a11y_create(prism_macos_host_t *host) {
  if (host == NULL) {
    return NULL;
  }
  prism_macos_a11y_t *a11y = (prism_macos_a11y_t *)calloc(1, sizeof(prism_macos_a11y_t));
  if (a11y == NULL) {
    return NULL;
  }
  a11y->host = host;
  a11y->elements = [[NSMutableDictionary alloc] init];

  prism_a11y_tree_hooks_t hooks;
  memset(&hooks, 0, sizeof(hooks));
  hooks.user_data = a11y;
  hooks.on_tree_reset = macos_a11y_hook_on_tree_reset;
  hooks.on_node_upsert = macos_a11y_hook_on_node_upsert;
  hooks.on_node_remove = macos_a11y_hook_on_node_remove;
  hooks.on_focus_changed = macos_a11y_hook_on_focus_changed;
  hooks.on_modal_changed = macos_a11y_hook_on_modal_changed;
  prism_a11y_tree_init(&a11y->tree, &hooks);
  return a11y;
}

void prism_macos_a11y_on_update(
    prism_macos_a11y_t *a11y,
    uint64_t window_handle,
    const uint8_t *update_bytes,
    int32_t update_len) {
  if (a11y == NULL || a11y->host == NULL) {
    return;
  }
  uint64_t expected = prism_macos_host_get_window_handle(a11y->host);
  if (expected != PRISM_INVALID_WINDOW_HANDLE && window_handle != expected) {
    prism_macos_host_note_wrong_handle_callback(a11y->host);
    return;
  }
  a11y->update_calls += 1;
  if (update_bytes == NULL || update_len <= 0) {
    a11y->decode_errors += 1;
    return;
  }
  @autoreleasepool {
    int32_t err_off = 0;
    int32_t rc = prism_a11y_tree_apply_bytes(
        &a11y->tree, update_bytes, (size_t)update_len, &err_off);
    if (rc != PRISM_OK) {
      a11y->decode_errors += 1;
    }
  }
}

void prism_macos_a11y_flush_notifications(prism_macos_a11y_t *a11y) {
  if (a11y == NULL || a11y->in_flush) {
    return;
  }
  if (a11y->host == NULL || prism_macos_host_is_closed_or_destroyed(a11y->host)) {
    a11y->pending_focus_count = 0;
    a11y->pending_modal_notification = 0;
    return;
  }
  a11y->in_flush = 1;
  @autoreleasepool {
    while ((a11y->pending_focus_count > 0 || a11y->pending_modal_notification != 0) &&
           a11y->host != NULL && !prism_macos_host_is_closed_or_destroyed(a11y->host)) {
      int32_t modal_changed = a11y->pending_modal_notification;
      a11y->pending_modal_notification = 0;

      int32_t count = a11y->pending_focus_count;
      prism_macos_a11y_focus_notif_t stack_batch[16];
      prism_macos_a11y_focus_notif_t *batch = stack_batch;
      if (count > 16) {
        batch = (prism_macos_a11y_focus_notif_t *)malloc(
            (size_t)count * sizeof(prism_macos_a11y_focus_notif_t));
        if (batch == NULL) {
          a11y->pending_focus_count = 0;
          break;
        }
      }
      if (count > 0) {
        memcpy(batch, a11y->pending_focus, (size_t)count * sizeof(prism_macos_a11y_focus_notif_t));
        a11y->pending_focus_count = 0;
      }

      NSView *view = prism_macos_host_get_nsview(a11y->host);
      if (modal_changed && view != nil) {
        NSAccessibilityPostNotification(view, NSAccessibilityLayoutChangedNotification);
      }

      for (int32_t i = 0; i < count; i++) {
        if (a11y->host == NULL || prism_macos_host_is_closed_or_destroyed(a11y->host)) {
          break;
        }
        int32_t prev_id = batch[i].previous_id;
        int32_t cur_id = batch[i].current_id;
        id target = nil;
        if (cur_id >= 1 && prism_a11y_tree_is_exposed(&a11y->tree, cur_id)) {
          target = lookup_element_for_id(a11y, cur_id);
        }
        if (target == nil) {
          target = view;
        }
        if (target != nil) {
          NSAccessibilityPostNotification(
              target, NSAccessibilityFocusedUIElementChangedNotification);
          a11y->focus_notifications_posted += 1;
          (void)append_focus_notif(
              &a11y->posted_focus,
              &a11y->posted_focus_count,
              &a11y->posted_focus_cap,
              prev_id,
              cur_id);
          if (a11y->focus_observer != NULL) {
            a11y->focus_observer(a11y->focus_observer_ctx, prev_id, cur_id, target);
          }
        }
      }

      if (batch != stack_batch) {
        free(batch);
      }
    }
  }
  a11y->in_flush = 0;
}

void prism_macos_a11y_teardown_tree(prism_macos_a11y_t *a11y) {
  if (a11y == NULL) {
    return;
  }
  @autoreleasepool {
    a11y->pending_focus_count = 0;
    a11y->pending_modal_notification = 0;
    prism_a11y_tree_clear(&a11y->tree);
    if (a11y->elements != nil) {
      [a11y->elements enumerateKeysAndObjectsUsingBlock:^(
                          NSNumber *key, PrismA11yElement *elem, BOOL *stop) {
        (void)key;
        (void)stop;
        [elem invalidate];
      }];
      [a11y->elements removeAllObjects];
    }
  }
}

void prism_macos_a11y_destroy(prism_macos_a11y_t *a11y) {
  if (a11y == NULL) {
    return;
  }
  @autoreleasepool {
    prism_macos_a11y_teardown_tree(a11y);
    prism_a11y_tree_destroy(&a11y->tree);
    a11y->elements = nil;
    a11y->host = NULL;
    free(a11y->pending_focus);
    a11y->pending_focus = NULL;
    a11y->pending_focus_count = 0;
    a11y->pending_focus_cap = 0;
    free(a11y->posted_focus);
    a11y->posted_focus = NULL;
    a11y->posted_focus_count = 0;
    a11y->posted_focus_cap = 0;
    free(a11y);
  }
}

NSArray *prism_macos_a11y_view_children(const prism_macos_a11y_t *a11y) {
  if (a11y == NULL || a11y->host == NULL || prism_macos_host_is_closed_or_destroyed(a11y->host)) {
    return @[];
  }
  int32_t root_id = a11y->tree.root_id;
  if (root_id < 1 || !prism_a11y_tree_is_exposed(&a11y->tree, root_id)) {
    return @[];
  }
  PrismA11yElement *root_elem = lookup_element_for_id(a11y, root_id);
  return (root_elem != nil) ? @[ root_elem ] : @[];
}

id prism_macos_a11y_focused_element(const prism_macos_a11y_t *a11y) {
  if (a11y == NULL || a11y->host == NULL || prism_macos_host_is_closed_or_destroyed(a11y->host)) {
    return nil;
  }
  int32_t fid = a11y->tree.focused_id;
  if (fid < 1 || !prism_a11y_tree_is_exposed(&a11y->tree, fid)) {
    return nil;
  }
  return lookup_element_for_id(a11y, fid);
}

id prism_macos_a11y_hit_test_screen_point(
    const prism_macos_a11y_t *a11y,
    NSPoint screen_point) {
  if (a11y == NULL || a11y->host == NULL || prism_macos_host_is_closed_or_destroyed(a11y->host)) {
    return nil;
  }
  if (a11y->tree.root_id < 1) {
    return nil;
  }
  NSView *view = prism_macos_host_get_nsview(a11y->host);
  NSWindow *window = prism_macos_host_get_nswindow(a11y->host);
  if (view == nil || window == nil) {
    return nil;
  }
  NSRect win_r = [window convertRectFromScreen:NSMakeRect(screen_point.x, screen_point.y, 0.0, 0.0)];
  NSPoint view_pt = [view convertPoint:win_r.origin fromView:nil];
  return hit_test_recursive(a11y, a11y->tree.root_id, (double)view_pt.x, (double)view_pt.y, 0);
}

PrismA11yElement *prism_macos_a11y_element_for_node_id(
    const prism_macos_a11y_t *a11y,
    int32_t node_id) {
  if (a11y == NULL || a11y->host == NULL || prism_macos_host_is_closed_or_destroyed(a11y->host)) {
    return nil;
  }
  if (!prism_a11y_tree_is_exposed(&a11y->tree, node_id)) {
    return nil;
  }
  return lookup_element_for_id(a11y, node_id);
}

const prism_a11y_tree_t *prism_macos_a11y_get_tree(const prism_macos_a11y_t *a11y) {
  return (a11y != NULL) ? &a11y->tree : NULL;
}

prism_macos_a11y_stats_t prism_macos_a11y_get_stats(const prism_macos_a11y_t *a11y) {
  prism_macos_a11y_stats_t st;
  memset(&st, 0, sizeof(st));
  if (a11y == NULL) {
    return st;
  }
  st.update_calls = a11y->update_calls;
  st.decode_errors = a11y->decode_errors;
  st.live_node_count = prism_a11y_tree_live_count(&a11y->tree);
  st.exposed_node_count = prism_a11y_tree_exposed_count(&a11y->tree);
  st.element_live_count = (a11y->elements != nil) ? (int32_t)[a11y->elements count] : 0;
  st.focus_notifications_posted = a11y->focus_notifications_posted;
  st.actions_dispatched = a11y->actions_dispatched;
  st.actions_rejected = a11y->actions_rejected;
  st.reentrancy_errors = a11y->reentrancy_errors;
  return st;
}

void prism_macos_a11y_set_focus_observer(
    prism_macos_a11y_t *a11y,
    prism_macos_a11y_focus_observer_fn observer,
    void *ctx) {
  if (a11y == NULL) {
    return;
  }
  a11y->focus_observer = observer;
  a11y->focus_observer_ctx = ctx;
}

int32_t prism_macos_a11y_get_focus_notification_count(const prism_macos_a11y_t *a11y) {
  return (a11y != NULL) ? a11y->posted_focus_count : 0;
}

int32_t prism_macos_a11y_get_focus_notification(
    const prism_macos_a11y_t *a11y,
    int32_t index,
    prism_macos_a11y_focus_notif_t *out_notif) {
  if (a11y == NULL || out_notif == NULL || index < 0 || index >= a11y->posted_focus_count) {
    return PRISM_ERR_INVALID_ARG;
  }
  *out_notif = a11y->posted_focus[index];
  return PRISM_OK;
}

void prism_macos_a11y_clear_focus_notifications(prism_macos_a11y_t *a11y) {
  if (a11y != NULL) {
    a11y->posted_focus_count = 0;
  }
}
