#ifndef PRISM_MACOS_A11Y_H
#define PRISM_MACOS_A11Y_H

#import <Cocoa/Cocoa.h>
#include <stddef.h>
#include <stdint.h>

#include "prism_a11y_tree.h"
#include "prism_macos_host.h"

typedef struct prism_macos_a11y prism_macos_a11y_t;

typedef struct prism_macos_a11y_focus_notif {
  int32_t previous_id;
  int32_t current_id;
} prism_macos_a11y_focus_notif_t;

typedef struct prism_macos_a11y_stats {
  int32_t update_calls;
  int32_t decode_errors;
  int32_t live_node_count;
  int32_t exposed_node_count;
  int32_t element_live_count;
  int32_t focus_notifications_posted;
  int32_t actions_dispatched;
  int32_t actions_rejected;
  int32_t reentrancy_errors;
} prism_macos_a11y_stats_t;

typedef void (*prism_macos_a11y_focus_observer_fn)(
    void *ctx,
    int32_t previous_id,
    int32_t current_id,
    id posted_element);

/*
 * Retained accessibility element wrapper over a node in `prism_a11y_tree_t`.
 * Holds only a non-owning pointer to `prism_macos_host_t` (cleared on node
 * removal, reset, or window close) and computes parent/children dynamically
 * so ARC never forms a strong reference cycle (D-06, R-04).
 */
@interface PrismA11yElement : NSAccessibilityElement

@property(nonatomic, readonly) int32_t prismNodeId;

- (BOOL)accessibilityPerformScrollIntoView;

@end

#ifdef __cplusplus
extern "C" {
#endif

/* Global atomic live count of all allocated `PrismA11yElement` instances across all windows. */
int32_t prism_macos_a11y_live_element_count(void);

/* Maps a Prism `PRISM_A11Y_ROLE_*` tag (`1..13`) to its standard AppKit role/subrole. */
NSAccessibilityRole prism_macos_a11y_role_for_tag(int32_t role_tag);
NSAccessibilitySubrole prism_macos_a11y_subrole_for_tag(int32_t role_tag);

/* Internal lifecycle & integration entrypoints used by `prism_macos_host.m`. */
prism_macos_a11y_t *prism_macos_a11y_create(prism_macos_host_t *host);
void prism_macos_a11y_on_update(
    prism_macos_a11y_t *a11y,
    uint64_t window_handle,
    const uint8_t *update_bytes,
    int32_t update_len);
void prism_macos_a11y_flush_notifications(prism_macos_a11y_t *a11y);
void prism_macos_a11y_teardown_tree(prism_macos_a11y_t *a11y);
void prism_macos_a11y_destroy(prism_macos_a11y_t *a11y);

NSArray *prism_macos_a11y_view_children(const prism_macos_a11y_t *a11y);
id prism_macos_a11y_focused_element(const prism_macos_a11y_t *a11y);
id prism_macos_a11y_hit_test_screen_point(
    const prism_macos_a11y_t *a11y,
    NSPoint screen_point);
PrismA11yElement *prism_macos_a11y_element_for_node_id(
    const prism_macos_a11y_t *a11y,
    int32_t node_id);
const prism_a11y_tree_t *prism_macos_a11y_get_tree(const prism_macos_a11y_t *a11y);
prism_macos_a11y_stats_t prism_macos_a11y_get_stats(const prism_macos_a11y_t *a11y);

void prism_macos_a11y_set_focus_observer(
    prism_macos_a11y_t *a11y,
    prism_macos_a11y_focus_observer_fn observer,
    void *ctx);
int32_t prism_macos_a11y_get_focus_notification_count(const prism_macos_a11y_t *a11y);
int32_t prism_macos_a11y_get_focus_notification(
    const prism_macos_a11y_t *a11y,
    int32_t index,
    prism_macos_a11y_focus_notif_t *out_notif);
void prism_macos_a11y_clear_focus_notifications(prism_macos_a11y_t *a11y);

/* Host-level AppKit & accessibility inspection helpers (implemented in `prism_macos_host.m`). */
NSView *prism_macos_host_get_nsview(const prism_macos_host_t *host);
NSWindow *prism_macos_host_get_nswindow(const prism_macos_host_t *host);
int32_t prism_macos_host_is_closed_or_destroyed(const prism_macos_host_t *host);
void prism_macos_host_note_wrong_handle_callback(prism_macos_host_t *host);

const prism_a11y_tree_t *prism_macos_host_get_a11y_tree(const prism_macos_host_t *host);
void prism_macos_host_set_a11y_focus_observer(
    prism_macos_host_t *host,
    prism_macos_a11y_focus_observer_fn observer,
    void *ctx);
int32_t prism_macos_host_get_a11y_focus_notification_count(const prism_macos_host_t *host);
int32_t prism_macos_host_get_a11y_focus_notification(
    const prism_macos_host_t *host,
    int32_t index,
    prism_macos_a11y_focus_notif_t *out_notif);
void prism_macos_host_clear_a11y_focus_notifications(prism_macos_host_t *host);
int32_t prism_macos_host_a11y_request_full_reset(prism_macos_host_t *host);

#ifdef __cplusplus
}
#endif

#endif /* PRISM_MACOS_A11Y_H */
