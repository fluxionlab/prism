#import "prism_macos_app.h"
#import "prism_macos_a11y.h"
#import "prism_macos_menu.h"

#import <Cocoa/Cocoa.h>
#import <CoreFoundation/CoreFoundation.h>
#import <math.h>
#import <pthread.h>
#import <stdatomic.h>
#import <stdlib.h>
#import <string.h>

@class PrismMacosAppDelegate;
@class PrismMacosAppTimerTarget;

static _Atomic int32_t g_prism_macos_app_live = 0;

/*
 * Global mutex/condvar-protected non-compacting live-app registry for thread-safe
 * `prism_macos_app_schedule_external_drain` without destroy-time UAF (`REQ-03`, `D-03`).
 * Mirrors `src/spine_native/spine_stub.c`'s `g_wake_slots` non-compacting `in_flight` model.
 */
typedef struct prism_macos_external_drain_node {
  prism_macos_app_tick_fn fn;
  void *user_data;
  struct prism_macos_external_drain_node *next;
} prism_macos_external_drain_node_t;

typedef struct prism_macos_app_registry_slot {
  prism_macos_app_t *app;
  int32_t active;
  int32_t destroying;
  int32_t in_flight;
  CFRunLoopRef main_run_loop;
  CFRunLoopSourceRef wake_source;
  prism_macos_external_drain_node_t *drain_head;
  prism_macos_external_drain_node_t *drain_tail;
  int32_t drains_scheduled;
} prism_macos_app_registry_slot_t;

static pthread_mutex_t g_app_registry_lock = PTHREAD_MUTEX_INITIALIZER;
static pthread_cond_t g_app_registry_cond = PTHREAD_COND_INITIALIZER;
static prism_macos_app_registry_slot_t *g_app_registry_slots = NULL;
static size_t g_app_registry_cap = 0;

typedef struct prism_macos_app_wake_token {
  prism_macos_app_t *app;
  uint64_t window_handle;
  _Atomic int32_t pending;
  _Atomic int32_t alive;
} prism_macos_app_wake_token_t;

typedef struct prism_macos_app_window_entry {
  prism_macos_host_t *host;
  uint64_t window_handle;
  prism_macos_app_wake_token_t *wake_token;
  int32_t wake_registered;
  int32_t owned_by_app;
  int32_t pending_reap;
  int32_t closed_counted;
} prism_macos_app_window_entry_t;

struct prism_macos_app {
  prism_macos_app_config_t config;
  _Atomic int32_t alive;
  _Atomic int32_t wake_signals_received;

  pthread_mutex_t wake_source_lock;
  CFRunLoopRef main_run_loop;
  CFRunLoopSourceRef wake_source;
  CFRunLoopObserverRef tick_observer;

  prism_macos_app_window_entry_t *windows;
  size_t window_count;
  size_t window_cap;

  PrismMacosAppDelegate *app_delegate;
  id<NSApplicationDelegate> previous_app_delegate;
  int32_t installed_app_delegate;

  PrismMacosAppTimerTarget *timer_target;
  NSTimer *run_timeout_timer;

  prism_macos_app_terminate_fn terminate_fn;
  void *terminate_user_data;

  prism_macos_app_tick_fn pre_tick_fn;
  prism_macos_app_tick_fn post_tick_fn;
  void *pump_hooks_user_data;

  prism_macos_app_open_window_fn open_window_fn;
  void *open_window_user_data;

  prism_macos_app_open_window_with_token_fn open_window_with_token_fn;
  void *open_window_with_token_user_data;

  int32_t in_run_loop;
  int32_t stop_requested;
  int32_t in_pump_once;
  int32_t in_wake_drain;
  int32_t in_external_drain;
  int32_t deferred_wake_pending;
  int32_t tick_cycle_open;
  int32_t pending_reap_count;
  int32_t pump_rendered_accum;
  int32_t pump_external_drains_accum;

  size_t registry_slot_idx;
  int32_t registry_registered;

  size_t accumulated_leaked_text_count;
  prism_macos_app_stats_t stats;
};

/* Forward declarations */
static void app_signal_wake_source(prism_macos_app_t *app);
static void app_stop_nsapp_run_loop(prism_macos_app_t *app);
static int32_t app_count_live_windows(const prism_macos_app_t *app);
static void app_reap_closed_windows(prism_macos_app_t *app);
static int32_t app_drain_external_queue_once(prism_macos_app_t *app);
static int32_t app_drain_wakes_and_dirty_windows(
    prism_macos_app_t *app,
    int32_t tick_non_woken_dirty);
static void app_unregister_entry_wake(prism_macos_app_window_entry_t *entry);
static void app_check_last_window_exit(prism_macos_app_t *app);
static void app_fire_pre_tick(prism_macos_app_t *app);
static void app_fire_post_tick(prism_macos_app_t *app);
static int32_t app_registry_register(prism_macos_app_t *app);
static int32_t app_registry_unregister_and_drain(prism_macos_app_t *app);

/* ---- NSApplicationDelegate for applicationShouldTerminate: ---- */

@interface PrismMacosAppDelegate : NSObject <NSApplicationDelegate>
@property(nonatomic, assign) prism_macos_app_t *app;
@end

@implementation PrismMacosAppDelegate

- (NSApplicationTerminateReply)applicationShouldTerminate:(NSApplication *)sender {
  (void)sender;
  prism_macos_app_t *a = self.app;
  if (a == NULL) {
    return NSTerminateNow;
  }
  a->stats.terminate_hook_calls += 1;
  if (a->terminate_fn != NULL) {
    prism_macos_terminate_reply_t rep = a->terminate_fn(a->terminate_user_data, a);
    if (rep == PRISM_MACOS_TERMINATE_CANCEL) {
      a->stats.terminate_cancelled_count += 1;
      return NSTerminateCancel;
    }
    if (rep == PRISM_MACOS_TERMINATE_LATER) {
      return NSTerminateLater;
    }
    a->stats.terminate_allowed_count += 1;
    if (a->in_run_loop) {
      (void)prism_macos_app_stop(a);
    }
    return NSTerminateNow;
  }
  a->stats.terminate_allowed_count += 1;
  if (a->in_run_loop) {
    (void)prism_macos_app_stop(a);
  }
  return NSTerminateNow;
}

- (BOOL)applicationShouldTerminateAfterLastWindowClosed:(NSApplication *)sender {
  (void)sender;
  /*
   * Never allow AppKit to invoke `[NSApp terminate:]` (exit(0)) behind the
   * controller's back; `prism_macos_app_t` stops `[NSApp run]` cleanly instead.
   */
  return NO;
}

@end

/* ---- Timer target for prism_macos_app_run timeout ---- */

@interface PrismMacosAppTimerTarget : NSObject
@property(nonatomic, assign) prism_macos_app_t *app;
- (void)onRunTimeout:(NSTimer *)timer;
@end

@implementation PrismMacosAppTimerTarget

- (void)onRunTimeout:(NSTimer *)timer {
  (void)timer;
  prism_macos_app_t *a = self.app;
  if (a == NULL) {
    return;
  }
  a->stats.run_loop_timed_out = 1;
  (void)prism_macos_app_stop(a);
}

@end

/* ---- Thread-safe cross-thread wake callback (NEVER touches MoonBit RC or AppKit) ---- */

static void app_window_wake_cb(void *user_data, uint64_t requested_handle) {
  (void)requested_handle;
  prism_macos_app_wake_token_t *tok = (prism_macos_app_wake_token_t *)user_data;
  if (tok == NULL || atomic_load_explicit(&tok->alive, memory_order_acquire) == 0) {
    return;
  }
  prism_macos_app_t *app = tok->app;
  if (app == NULL || atomic_load_explicit(&app->alive, memory_order_acquire) == 0) {
    return;
  }
  atomic_store_explicit(&tok->pending, 1, memory_order_release);
  atomic_fetch_add_explicit(&app->wake_signals_received, 1, memory_order_relaxed);
  pthread_mutex_lock(&app->wake_source_lock);
  if (app->wake_source != NULL && app->main_run_loop != NULL) {
    CFRunLoopSourceSignal(app->wake_source);
    CFRunLoopWakeUp(app->main_run_loop);
  }
  pthread_mutex_unlock(&app->wake_source_lock);
}

static void app_signal_wake_source(prism_macos_app_t *app) {
  if (app == NULL) {
    return;
  }
  pthread_mutex_lock(&app->wake_source_lock);
  if (app->wake_source != NULL && app->main_run_loop != NULL) {
    CFRunLoopSourceSignal(app->wake_source);
    CFRunLoopWakeUp(app->main_run_loop);
  }
  pthread_mutex_unlock(&app->wake_source_lock);
}

static void app_stop_nsapp_run_loop(prism_macos_app_t *app) {
  if (app == NULL || !app->in_run_loop) {
    return;
  }
  app->stop_requested = 1;
  [NSApp stop:nil];
  NSEvent *wake = [NSEvent otherEventWithType:NSEventTypeApplicationDefined
                                     location:NSZeroPoint
                                modifierFlags:0
                                    timestamp:0.0
                                 windowNumber:0
                                      context:nil
                                      subtype:0
                                        data1:0
                                        data2:0];
  if (wake != nil) {
    [NSApp postEvent:wake atStart:YES];
  }
  app_signal_wake_source(app);
}

static void app_fire_pre_tick(prism_macos_app_t *app) {
  if (app == NULL) {
    return;
  }
  app->stats.pre_tick_calls += 1;
  if (app->pre_tick_fn != NULL) {
    app->pre_tick_fn(app->pump_hooks_user_data, app);
  }
}

static void app_fire_post_tick(prism_macos_app_t *app) {
  if (app == NULL) {
    return;
  }
  app->stats.post_tick_calls += 1;
  if (app->post_tick_fn != NULL) {
    app->post_tick_fn(app->pump_hooks_user_data, app);
  }
}

/* ---- Global live-app registry & bounded external drain helpers (REQ-03, D-03) ---- */

static int32_t app_registry_register(prism_macos_app_t *app) {
  if (app == NULL || app->main_run_loop == NULL || app->wake_source == NULL) {
    return PRISM_ERR_INVALID_ARG;
  }
  pthread_mutex_lock(&g_app_registry_lock);
  size_t free_idx = g_app_registry_cap;
  for (size_t i = 0; i < g_app_registry_cap; i++) {
    prism_macos_app_registry_slot_t *s = &g_app_registry_slots[i];
    if (!s->active && !s->destroying && s->in_flight == 0) {
      free_idx = i;
      break;
    }
  }
  if (free_idx == g_app_registry_cap) {
    size_t next_cap = (g_app_registry_cap == 0U) ? 8U : (g_app_registry_cap * 2U);
    prism_macos_app_registry_slot_t *next = (prism_macos_app_registry_slot_t *)realloc(
        g_app_registry_slots, next_cap * sizeof(prism_macos_app_registry_slot_t));
    if (next == NULL) {
      pthread_mutex_unlock(&g_app_registry_lock);
      return PRISM_ERR_OUT_OF_MEMORY;
    }
    memset(
        next + g_app_registry_cap,
        0,
        (next_cap - g_app_registry_cap) * sizeof(prism_macos_app_registry_slot_t));
    g_app_registry_slots = next;
    free_idx = g_app_registry_cap;
    g_app_registry_cap = next_cap;
  }
  prism_macos_app_registry_slot_t *dst = &g_app_registry_slots[free_idx];
  memset(dst, 0, sizeof(*dst));
  dst->app = app;
  dst->active = 1;
  dst->destroying = 0;
  dst->in_flight = 0;
  dst->main_run_loop = app->main_run_loop;
  dst->wake_source = app->wake_source;
  dst->drain_head = NULL;
  dst->drain_tail = NULL;
  dst->drains_scheduled = 0;
  app->registry_slot_idx = free_idx;
  app->registry_registered = 1;
  pthread_mutex_unlock(&g_app_registry_lock);
  return PRISM_OK;
}

static int32_t app_registry_unregister_and_drain(prism_macos_app_t *app) {
  if (app == NULL || !app->registry_registered) {
    return 0;
  }
  size_t slot_idx = app->registry_slot_idx;
  prism_macos_external_drain_node_t *discard = NULL;

  pthread_mutex_lock(&g_app_registry_lock);
  if (slot_idx < g_app_registry_cap && g_app_registry_slots[slot_idx].app == app) {
    g_app_registry_slots[slot_idx].active = 0;
    g_app_registry_slots[slot_idx].destroying = 1;
    while (g_app_registry_slots[slot_idx].in_flight > 0) {
      (void)pthread_cond_wait(&g_app_registry_cond, &g_app_registry_lock);
    }
    prism_macos_app_registry_slot_t *s = &g_app_registry_slots[slot_idx];
    discard = s->drain_head;
    s->drain_head = NULL;
    s->drain_tail = NULL;
    s->main_run_loop = NULL;
    s->wake_source = NULL;
    s->app = NULL;
    s->active = 0;
    s->destroying = 0;
    s->in_flight = 0;
    s->drains_scheduled = 0;
    (void)pthread_cond_broadcast(&g_app_registry_cond);
  }
  app->registry_registered = 0;
  pthread_mutex_unlock(&g_app_registry_lock);

  int32_t discarded = 0;
  while (discard != NULL) {
    prism_macos_external_drain_node_t *next = discard->next;
    free(discard);
    discard = next;
    discarded += 1;
  }
  app->stats.external_drains_discarded_on_destroy += discarded;
  return discarded;
}

static int32_t app_has_pending_external_drain(prism_macos_app_t *app) {
  if (app == NULL || atomic_load_explicit(&app->alive, memory_order_acquire) == 0) {
    return 0;
  }
  int32_t has_more = 0;
  pthread_mutex_lock(&g_app_registry_lock);
  if (app->registry_registered && app->registry_slot_idx < g_app_registry_cap) {
    prism_macos_app_registry_slot_t *s = &g_app_registry_slots[app->registry_slot_idx];
    if (s->app == app && s->active && !s->destroying && s->drain_head != NULL) {
      has_more = 1;
    }
  }
  pthread_mutex_unlock(&g_app_registry_lock);
  return has_more;
}

static int32_t app_drain_external_queue_once(prism_macos_app_t *app) {
  if (app == NULL || atomic_load_explicit(&app->alive, memory_order_acquire) == 0) {
    return 0;
  }
  if (app->in_external_drain || prism_macos_app_is_busy(app) != 0) {
    return 0;
  }
  prism_macos_external_drain_node_t *snapshot = NULL;
  pthread_mutex_lock(&g_app_registry_lock);
  if (app->registry_registered && app->registry_slot_idx < g_app_registry_cap) {
    prism_macos_app_registry_slot_t *s = &g_app_registry_slots[app->registry_slot_idx];
    if (s->app == app && s->active && !s->destroying && s->drain_head != NULL) {
      snapshot = s->drain_head;
      s->drain_head = NULL;
      s->drain_tail = NULL;
    }
  }
  pthread_mutex_unlock(&g_app_registry_lock);

  if (snapshot == NULL) {
    return 0;
  }

  app->in_external_drain = 1;
  int32_t executed = 0;
  prism_macos_external_drain_node_t *cur = snapshot;
  while (cur != NULL) {
    prism_macos_external_drain_node_t *next = cur->next;
    prism_macos_app_tick_fn fn = cur->fn;
    void *ud = cur->user_data;
    free(cur);
    if (fn != NULL && atomic_load_explicit(&app->alive, memory_order_acquire) != 0) {
      app->stats.external_drains_executed += 1;
      executed += 1;
      fn(ud, app);
    }
    cur = next;
  }
  app->in_external_drain = 0;

  /* Keep wake source signaled if callbacks re-enqueued work for the next cycle.
     When inside pump_once, defer re-signaling until pump_once exits so AppKit
     nextEventMatchingMask: polling does not run a second snapshot in the same cycle. */
  if (!app->in_pump_once && app_has_pending_external_drain(app)) {
    app_signal_wake_source(app);
  }
  return executed;
}

static void app_wake_source_perform(void *info) {
  prism_macos_app_t *app = (prism_macos_app_t *)info;
  if (app == NULL || atomic_load_explicit(&app->alive, memory_order_acquire) == 0) {
    return;
  }
  if (app->in_wake_drain || app->in_external_drain) {
    app->deferred_wake_pending = 1;
    return;
  }
  @autoreleasepool {
    app->stats.wake_source_fires += 1;
    if (prism_macos_app_is_busy(app) != 0) {
      /*
       * N-02: Do NOT immediately re-signal wake_source while busy inside a nested
       * RunLoop (which would cause a tight spin loop). Record deferred_wake_pending
       * so app_run_loop_observer_cb re-signals once prism_macos_app_is_busy == 0.
       */
      app->stats.external_drain_busy_deferrals += 1;
      app->deferred_wake_pending = 1;
      return;
    }

    app->deferred_wake_pending = 0;
    int32_t local_tick_bracket = 0;
    if (!app->in_pump_once) {
      if (app->in_run_loop) {
        if (!app->tick_cycle_open) {
          app->tick_cycle_open = 1;
          app_fire_pre_tick(app);
        }
      } else {
        local_tick_bracket = 1;
        app_fire_pre_tick(app);
      }
    }

    int32_t drained_external = 0;
    int32_t rendered = 0;
    if (atomic_load_explicit(&app->alive, memory_order_acquire) != 0) {
      if (prism_macos_app_is_busy(app) == 0) {
        if (!app->in_pump_once || app->pump_external_drains_accum == 0) {
          drained_external = app_drain_external_queue_once(app);
        }
        rendered = app_drain_wakes_and_dirty_windows(app, 1);
      } else {
        app->stats.external_drain_busy_deferrals += 1;
        app->deferred_wake_pending = 1;
      }
    }
    if (app->in_pump_once) {
      app->pump_external_drains_accum += drained_external;
      app->pump_rendered_accum += rendered;
    }
    app_reap_closed_windows(app);
    app_check_last_window_exit(app);

    if (local_tick_bracket) {
      app_fire_post_tick(app);
    }
  }
}

static void app_run_loop_observer_cb(
    CFRunLoopObserverRef observer,
    CFRunLoopActivity activity,
    void *info) {
  (void)observer;
  prism_macos_app_t *app = (prism_macos_app_t *)info;
  if (app == NULL || atomic_load_explicit(&app->alive, memory_order_acquire) == 0) {
    return;
  }
  @autoreleasepool {
    if (!app->in_run_loop || app->in_pump_once) {
      if (!app->in_pump_once &&
          app->deferred_wake_pending &&
          (activity & (kCFRunLoopBeforeTimers | kCFRunLoopBeforeWaiting)) != 0 &&
          prism_macos_app_is_busy(app) == 0) {
        app->deferred_wake_pending = 0;
        app_signal_wake_source(app);
      }
      return;
    }
    if ((activity & kCFRunLoopBeforeTimers) != 0) {
      if (!app->tick_cycle_open) {
        app->tick_cycle_open = 1;
        app_fire_pre_tick(app);
      }
      if (app->deferred_wake_pending && prism_macos_app_is_busy(app) == 0) {
        app->deferred_wake_pending = 0;
        app_signal_wake_source(app);
      }
    } else if ((activity & (kCFRunLoopBeforeWaiting | kCFRunLoopExit)) != 0) {
      app_reap_closed_windows(app);
      app_check_last_window_exit(app);
      if (app->tick_cycle_open) {
        app->tick_cycle_open = 0;
        app_fire_post_tick(app);
      }
      if ((activity & kCFRunLoopBeforeWaiting) != 0 &&
          app->deferred_wake_pending &&
          prism_macos_app_is_busy(app) == 0) {
        app->deferred_wake_pending = 0;
        app_signal_wake_source(app);
      }
    }
  }
}

/* ---- Window table helpers ---- */

static prism_macos_app_window_entry_t *app_find_entry(
    prism_macos_app_t *app,
    const prism_macos_host_t *host,
    size_t *out_index) {
  if (app == NULL || host == NULL) {
    return NULL;
  }
  for (size_t i = 0; i < app->window_count; i++) {
    if (app->windows[i].host == host) {
      if (out_index != NULL) {
        *out_index = i;
      }
      return &app->windows[i];
    }
  }
  return NULL;
}

static int32_t app_count_live_windows(const prism_macos_app_t *app) {
  if (app == NULL) {
    return 0;
  }
  int32_t live = 0;
  for (size_t i = 0; i < app->window_count; i++) {
    const prism_macos_app_window_entry_t *e = &app->windows[i];
    if (!e->pending_reap && e->host != NULL && !prism_macos_host_is_closed_or_destroyed(e->host)) {
      live += 1;
    }
  }
  return live;
}

static void app_unregister_entry_wake(prism_macos_app_window_entry_t *entry) {
  if (entry == NULL) {
    return;
  }
  if (entry->wake_token != NULL) {
    atomic_store_explicit(&entry->wake_token->alive, 0, memory_order_release);
  }
  if (entry->wake_registered && entry->wake_token != NULL) {
    /* Drains all in-flight background wake callbacks before freeing wake_token. */
    (void)prism_bridge_unregister_wake(entry->window_handle, entry->wake_token);
    entry->wake_registered = 0;
  }
  free(entry->wake_token);
  entry->wake_token = NULL;
}

static void app_check_last_window_exit(prism_macos_app_t *app) {
  if (app == NULL || !app->in_run_loop || !app->config.exit_on_last_window_closed) {
    return;
  }
  if (app_count_live_windows(app) == 0) {
    app->stats.run_loop_exited_on_last_window = 1;
    app_stop_nsapp_run_loop(app);
  }
}

static void app_reap_closed_windows(prism_macos_app_t *app) {
  if (app == NULL || app->window_count == 0U) {
    return;
  }
  size_t i = 0;
  while (i < app->window_count) {
    prism_macos_app_window_entry_t *e = &app->windows[i];
    if (!e->pending_reap) {
      i += 1U;
      continue;
    }
    prism_macos_host_t *h = e->host;
    if (h != NULL &&
        (prism_macos_host_is_in_lifecycle_drain(h) ||
         prism_macos_host_is_in_window_close_delegate(h) ||
         prism_macos_host_is_in_callback(h))) {
      i += 1U;
      continue;
    }
    int32_t owned = e->owned_by_app;
    app_unregister_entry_wake(e);
    /* Compact entry out of table BEFORE destroying `h` to avoid any reentrant stale reference. */
    if (i + 1U < app->window_count) {
      memmove(
          &app->windows[i],
          &app->windows[i + 1U],
          (app->window_count - i - 1U) * sizeof(prism_macos_app_window_entry_t));
    }
    app->window_count -= 1U;
    if (app->pending_reap_count > 0) {
      app->pending_reap_count -= 1;
    }
    if (h != NULL) {
      prism_macos_host_set_lifecycle_delegate(h, NULL);
      prism_macos_host_set_lifecycle_ext_callbacks(h, NULL, NULL, NULL);
      prism_macos_host_set_app_callbacks(h, NULL);
      prism_macos_host_detach_app_run_loop(h);
      if (owned) {
        app->accumulated_leaked_text_count += prism_macos_host_destroy(h, NULL, NULL);
      }
    }
  }
}

static int32_t app_drain_wakes_and_dirty_windows(
    prism_macos_app_t *app,
    int32_t tick_non_woken_dirty) {
  if (app == NULL || app->in_wake_drain) {
    return 0;
  }
  app->in_wake_drain = 1;
  int32_t rendered_total = 0;

  /* Snapshot target handles first so window list mutations during tick never invalidate pointers. */
  size_t n = app->window_count;
  uint64_t stack_handles[16];
  int32_t stack_from_wake[16];
  uint64_t *handles = stack_handles;
  int32_t *from_wake = stack_from_wake;
  size_t target_count = 0;

  if (n > 16U) {
    handles = (uint64_t *)malloc(n * sizeof(uint64_t));
    from_wake = (int32_t *)malloc(n * sizeof(int32_t));
    if (handles == NULL || from_wake == NULL) {
      free(handles);
      free(from_wake);
      app->in_wake_drain = 0;
      return 0;
    }
  }

  for (size_t i = 0; i < n; i++) {
    prism_macos_app_window_entry_t *e = &app->windows[i];
    if (e->pending_reap || e->host == NULL || prism_macos_host_is_closed_or_destroyed(e->host)) {
      continue;
    }
    int32_t woken = 0;
    if (e->wake_token != NULL) {
      woken = atomic_exchange_explicit(&e->wake_token->pending, 0, memory_order_acq_rel);
    }
    int32_t dirty =
        (tick_non_woken_dirty != 0 && prism_macos_host_needs_frame_or_timers(e->host)) ? 1 : 0;
    if (woken != 0 || dirty != 0) {
      handles[target_count] = e->window_handle;
      from_wake[target_count] = (woken != 0) ? 1 : 0;
      target_count += 1U;
    }
  }

  for (size_t k = 0; k < target_count; k++) {
    prism_macos_host_t *h = prism_macos_app_find_window_by_handle(app, handles[k]);
    if (h == NULL || prism_macos_host_is_closed_or_destroyed(h)) {
      continue;
    }
    if (from_wake[k]) {
      prism_macos_host_mark_needs_frame(h);
    }
    int32_t rendered = 0;
    int32_t rc = prism_macos_host_tick_vsync_with_recovery(h, &rendered);
    if (rc == PRISM_OK && rendered != 0) {
      rendered_total += 1;
      if (from_wake[k]) {
        app->stats.wake_frames_rendered += 1;
      }
    }
  }

  if (handles != stack_handles) {
    free(handles);
    free(from_wake);
  }
  app->in_wake_drain = 0;
  return rendered_total;
}

/* ---- Host -> App callbacks & single-authority lifecycle delegate ---- */

static void app_host_on_session_closed(void *user_data, prism_macos_host_t *host) {
  prism_macos_app_t *app = (prism_macos_app_t *)user_data;
  if (app == NULL || host == NULL) {
    return;
  }
  prism_macos_app_window_entry_t *e = app_find_entry(app, host, NULL);
  if (e == NULL) {
    return;
  }
  app_unregister_entry_wake(e);
  prism_macos_host_detach_app_run_loop(host);
  if (!e->pending_reap) {
    e->pending_reap = 1;
    app->pending_reap_count += 1;
  }
  if (!e->closed_counted) {
    e->closed_counted = 1;
    app->stats.total_windows_closed += 1;
  }
  app_check_last_window_exit(app);
  app_signal_wake_source(app);
}

static void app_host_on_will_destroy(void *user_data, prism_macos_host_t *host) {
  prism_macos_app_t *app = (prism_macos_app_t *)user_data;
  if (app == NULL || host == NULL) {
    return;
  }
  size_t idx = 0;
  prism_macos_app_window_entry_t *e = app_find_entry(app, host, &idx);
  if (e == NULL) {
    return;
  }
  app_unregister_entry_wake(e);
  prism_macos_host_set_lifecycle_delegate(host, NULL);
  prism_macos_host_set_lifecycle_ext_callbacks(host, NULL, NULL, NULL);
  prism_macos_host_detach_app_run_loop(host);
  if (e->pending_reap && app->pending_reap_count > 0) {
    app->pending_reap_count -= 1;
  }
  if (!e->closed_counted) {
    app->stats.total_windows_closed += 1;
  }
  if (idx + 1U < app->window_count) {
    memmove(
        &app->windows[idx],
        &app->windows[idx + 1U],
        (app->window_count - idx - 1U) * sizeof(prism_macos_app_window_entry_t));
  }
  app->window_count -= 1U;
  app_check_last_window_exit(app);
}

static void app_host_on_close_vetoed(void *user_data, prism_macos_host_t *host) {
  (void)host;
  prism_macos_app_t *app = (prism_macos_app_t *)user_data;
  if (app == NULL) {
    return;
  }
  app->stats.close_vetoed_count += 1;
}

static void app_host_on_close_approved(void *user_data, prism_macos_host_t *host) {
  (void)host;
  prism_macos_app_t *app = (prism_macos_app_t *)user_data;
  if (app == NULL) {
    return;
  }
  app->stats.close_approved_count += 1;
}

static void app_host_on_became_key(void *user_data, prism_macos_host_t *host) {
  (void)user_data;
  if (host != NULL && !prism_macos_host_is_closed_or_destroyed(host)) {
    prism_macos_host_activate_main_menu(host);
  }
}

static void app_host_on_did_vsync_tick(
    void *user_data,
    prism_macos_host_t *host,
    int32_t from_display_link) {
  (void)host;
  prism_macos_app_t *app = (prism_macos_app_t *)user_data;
  if (app == NULL) {
    return;
  }
  if (from_display_link != 0) {
    app->stats.display_link_ticks += 1;
  } else {
    app->stats.fallback_timer_ticks += 1;
  }
}

static int32_t app_lifecycle_on_open_window_with_token(
    void *user_data,
    prism_macos_host_t *parent_host,
    int32_t app_kind,
    double width,
    double height,
    const char *title_utf8,
    uint32_t flags,
    uint64_t spawn_token) {
  prism_macos_app_t *app = (prism_macos_app_t *)user_data;
  if (app == NULL) {
    return PRISM_ERR_INVALID_ARG;
  }
  app->stats.lifecycle_open_window_calls += 1;

  if (app->open_window_with_token_fn != NULL) {
    prism_macos_host_t *custom = app->open_window_with_token_fn(
        app->open_window_with_token_user_data,
        app,
        parent_host,
        app_kind,
        width,
        height,
        title_utf8,
        flags,
        spawn_token);
    if (custom == NULL) {
      return PRISM_ERR_OUT_OF_MEMORY;
    }
    if (app_find_entry(app, custom, NULL) == NULL) {
      int32_t arc = prism_macos_app_attach_window(app, custom, 1);
      if (arc != PRISM_OK) {
        return arc;
      }
    }
    prism_macos_host_stats_t st = prism_macos_host_get_stats(custom);
    if (st.commit_calls == 0 && !prism_macos_host_is_closed_or_destroyed(custom)) {
      (void)prism_macos_host_render_frame(custom);
    }
    return PRISM_OK;
  }

  if (app->open_window_fn != NULL) {
    prism_macos_host_t *custom = app->open_window_fn(
        app->open_window_user_data, app, parent_host, app_kind, width, height, title_utf8, flags);
    if (custom == NULL) {
      return PRISM_ERR_OUT_OF_MEMORY;
    }
    if (app_find_entry(app, custom, NULL) == NULL) {
      int32_t arc = prism_macos_app_attach_window(app, custom, 1);
      if (arc != PRISM_OK) {
        return arc;
      }
    }
    prism_macos_host_stats_t st = prism_macos_host_get_stats(custom);
    if (st.commit_calls == 0 && !prism_macos_host_is_closed_or_destroyed(custom)) {
      (void)prism_macos_host_render_frame(custom);
    }
    return PRISM_OK;
  }

  prism_macos_host_config_t cfg =
      (app->config.window_mode == PRISM_MACOS_WINDOW_MODE_ONSCREEN)
          ? prism_macos_host_onscreen_config(app_kind)
          : prism_macos_host_default_config(app_kind);
  cfg.window_mode = app->config.window_mode;
  cfg.logical_width = (isfinite(width) && width > 0.0) ? width : 400.0;
  cfg.logical_height = (isfinite(height) && height > 0.0) ? height : 300.0;
  cfg.spawn_token = spawn_token;
  if (title_utf8 != NULL && title_utf8[0] != '\0') {
    cfg.title_utf8 = title_utf8;
  }
  cfg.vsync_coalescing = app->config.vsync_coalescing;
  cfg.enable_split_overlay_plane = app->config.enable_split_overlay_plane;
  cfg.enable_native_slots = app->config.enable_native_slots;
  cfg.enable_close_interception = app->config.enable_close_interception;
  cfg.requested_backend = app->config.requested_backend;
  cfg.appearance = app->config.appearance;
  if (app->config.default_scale_factor > 0.0 && isfinite(app->config.default_scale_factor)) {
    cfg.scale_factor = app->config.default_scale_factor;
  } else if (app->config.window_mode == PRISM_MACOS_WINDOW_MODE_HEADLESS &&
             parent_host != NULL) {
    double pscale = prism_macos_host_get_scale_factor(parent_host);
    if (isfinite(pscale) && pscale > 0.0) {
      cfg.scale_factor = pscale;
    }
  }
  if (app->config.caret_blink_interval_ms > 0) {
    cfg.caret_blink_interval_ms = app->config.caret_blink_interval_ms;
  }

  prism_macos_host_t *child = prism_macos_app_create_window(app, &cfg);
  if (child == NULL) {
    return PRISM_ERR_OUT_OF_MEMORY;
  }
  (void)prism_macos_host_render_frame(child);
  return PRISM_OK;
}

static int32_t app_lifecycle_on_open_window(
    void *user_data,
    prism_macos_host_t *parent_host,
    int32_t app_kind,
    double width,
    double height,
    const char *title_utf8,
    uint32_t flags) {
  return app_lifecycle_on_open_window_with_token(
      user_data, parent_host, app_kind, width, height, title_utf8, flags, 0ULL);
}

static int32_t app_lifecycle_on_raise_window(
    void *user_data,
    prism_macos_host_t *host,
    uint64_t target_window_handle) {
  (void)host;
  prism_macos_app_t *app = (prism_macos_app_t *)user_data;
  if (app == NULL || !prism_window_handle_is_valid(target_window_handle)) {
    return PRISM_ERR_INVALID_ARG;
  }
  app->stats.lifecycle_raise_window_calls += 1;
  app->stats.last_raised_window_handle = target_window_handle;
  prism_macos_host_t *target = prism_macos_app_find_window_by_handle(app, target_window_handle);
  if (target == NULL) {
    return PRISM_ERR_STALE_WINDOW;
  }
  return prism_macos_host_raise_window(target);
}

static int32_t app_lifecycle_on_close_window(
    void *user_data,
    prism_macos_host_t *host,
    int32_t force) {
  prism_macos_app_t *app = (prism_macos_app_t *)user_data;
  if (app == NULL || host == NULL) {
    return PRISM_ERR_INVALID_ARG;
  }
  app->stats.lifecycle_close_window_calls += 1;
  int32_t rc = prism_macos_app_close_window(app, host, force);
  return (rc >= 0) ? PRISM_OK : rc;
}

/* ---- Public API ---- */

prism_macos_app_config_t prism_macos_app_default_config(void) {
  prism_macos_app_config_t cfg;
  memset(&cfg, 0, sizeof(cfg));
  cfg.window_mode = PRISM_MACOS_WINDOW_MODE_HEADLESS;
  cfg.exit_on_last_window_closed = 1;
  cfg.enable_close_interception = 1;
  cfg.install_app_delegate = 1;
  cfg.vsync_coalescing = 0;
  cfg.enable_split_overlay_plane = 0;
  cfg.enable_native_slots = 0;
  cfg.requested_backend = PRISM_MACOS_BACKEND_AUTO;
  cfg.appearance = PRISM_MACOS_APPEARANCE_SYSTEM;
  cfg.default_scale_factor = 0.0;
  cfg.caret_blink_interval_ms = 0;
  return cfg;
}

prism_macos_app_config_t prism_macos_app_onscreen_config(void) {
  prism_macos_app_config_t cfg = prism_macos_app_default_config();
  cfg.window_mode = PRISM_MACOS_WINDOW_MODE_ONSCREEN;
  cfg.vsync_coalescing = 1;
  cfg.caret_blink_interval_ms = 530;
  return cfg;
}

prism_macos_app_t *prism_macos_app_create(const prism_macos_app_config_t *config) {
  @autoreleasepool {
    prism_macos_app_config_t cfg =
        (config != NULL) ? *config : prism_macos_app_default_config();
    int32_t is_onscreen = (cfg.window_mode == PRISM_MACOS_WINDOW_MODE_ONSCREEN) ? 1 : 0;
    prism_macos_host_ensure_ns_app(is_onscreen);
    prism_bridge_runtime_init();

    prism_macos_app_t *app = (prism_macos_app_t *)calloc(1, sizeof(prism_macos_app_t));
    if (app == NULL) {
      return NULL;
    }
    app->config = cfg;
    atomic_init(&app->alive, 1);
    atomic_init(&app->wake_signals_received, 0);
    if (pthread_mutex_init(&app->wake_source_lock, NULL) != 0) {
      free(app);
      return NULL;
    }

    CFRunLoopRef rl = CFRunLoopGetMain();
    if (rl == NULL) {
      pthread_mutex_destroy(&app->wake_source_lock);
      free(app);
      return NULL;
    }
    CFRetain(rl);
    app->main_run_loop = rl;

    CFRunLoopSourceContext sctx;
    memset(&sctx, 0, sizeof(sctx));
    sctx.version = 0;
    sctx.info = app;
    sctx.perform = app_wake_source_perform;
    CFRunLoopSourceRef src = CFRunLoopSourceCreate(kCFAllocatorDefault, 0, &sctx);
    if (src == NULL) {
      CFRelease(app->main_run_loop);
      app->main_run_loop = NULL;
      pthread_mutex_destroy(&app->wake_source_lock);
      free(app);
      return NULL;
    }
    app->wake_source = src;
    CFRunLoopAddSource(app->main_run_loop, app->wake_source, kCFRunLoopCommonModes);

    CFRunLoopObserverContext octx;
    memset(&octx, 0, sizeof(octx));
    octx.version = 0;
    octx.info = app;
    CFRunLoopObserverRef obs = CFRunLoopObserverCreate(
        kCFAllocatorDefault,
        (kCFRunLoopBeforeTimers | kCFRunLoopBeforeWaiting | kCFRunLoopExit),
        true,
        0,
        app_run_loop_observer_cb,
        &octx);
    if (obs == NULL) {
      CFRunLoopRemoveSource(app->main_run_loop, app->wake_source, kCFRunLoopCommonModes);
      CFRunLoopSourceInvalidate(app->wake_source);
      CFRelease(app->wake_source);
      app->wake_source = NULL;
      CFRelease(app->main_run_loop);
      app->main_run_loop = NULL;
      pthread_mutex_destroy(&app->wake_source_lock);
      free(app);
      return NULL;
    }
    app->tick_observer = obs;
    CFRunLoopAddObserver(app->main_run_loop, app->tick_observer, kCFRunLoopCommonModes);

    PrismMacosAppTimerTarget *tt = [[PrismMacosAppTimerTarget alloc] init];
    tt.app = app;
    app->timer_target = tt;

    if (cfg.install_app_delegate != 0) {
      PrismMacosAppDelegate *del = [[PrismMacosAppDelegate alloc] init];
      del.app = app;
      app->previous_app_delegate = [NSApp delegate];
      app->app_delegate = del;
      [NSApp setDelegate:del];
      app->installed_app_delegate = 1;
    }

    if (app_registry_register(app) != PRISM_OK) {
      if (app->installed_app_delegate) {
        if (app->app_delegate != nil) {
          app->app_delegate.app = NULL;
          if ([NSApp delegate] == app->app_delegate) {
            [NSApp setDelegate:app->previous_app_delegate];
          }
        }
        app->app_delegate = nil;
        app->previous_app_delegate = nil;
        app->installed_app_delegate = 0;
      }
      if (app->timer_target != nil) {
        app->timer_target.app = NULL;
        app->timer_target = nil;
      }
      CFRunLoopRemoveObserver(app->main_run_loop, app->tick_observer, kCFRunLoopCommonModes);
      CFRunLoopObserverInvalidate(app->tick_observer);
      CFRelease(app->tick_observer);
      app->tick_observer = NULL;
      CFRunLoopRemoveSource(app->main_run_loop, app->wake_source, kCFRunLoopCommonModes);
      CFRunLoopSourceInvalidate(app->wake_source);
      CFRelease(app->wake_source);
      app->wake_source = NULL;
      CFRelease(app->main_run_loop);
      app->main_run_loop = NULL;
      pthread_mutex_destroy(&app->wake_source_lock);
      free(app);
      return NULL;
    }

    atomic_fetch_add(&g_prism_macos_app_live, 1);
    return app;
  }
}

size_t prism_macos_app_destroy(prism_macos_app_t *app) {
  if (app == NULL) {
    return 0;
  }
  @autoreleasepool {
    /* 1. Unregister & drain every window's cross-thread wake BEFORE tearing down RunLoop or hosts. */
    for (size_t i = 0; i < app->window_count; i++) {
      app_unregister_entry_wake(&app->windows[i]);
    }

    /*
     * 2. Mark app dead and unregister from global external-drain registry, waiting for all
     *    in-flight `prism_macos_app_schedule_external_drain` calls to finish before invalidating
     *    RunLoop objects or freeing `app` (REQ-03, D-03).
     */
    atomic_store_explicit(&app->alive, 0, memory_order_release);
    (void)app_registry_unregister_and_drain(app);

    if (app->run_timeout_timer != nil) {
      [app->run_timeout_timer invalidate];
      app->run_timeout_timer = nil;
    }
    if (app->timer_target != nil) {
      app->timer_target.app = NULL;
      app->timer_target = nil;
    }

    pthread_mutex_lock(&app->wake_source_lock);
    CFRunLoopRef rl = app->main_run_loop;
    CFRunLoopSourceRef src = app->wake_source;
    CFRunLoopObserverRef obs = app->tick_observer;
    app->wake_source = NULL;
    app->tick_observer = NULL;
    app->main_run_loop = NULL;
    pthread_mutex_unlock(&app->wake_source_lock);

    if (obs != NULL) {
      if (rl != NULL) {
        CFRunLoopRemoveObserver(rl, obs, kCFRunLoopCommonModes);
      }
      CFRunLoopObserverInvalidate(obs);
      CFRelease(obs);
    }
    if (src != NULL) {
      if (rl != NULL) {
        CFRunLoopRemoveSource(rl, src, kCFRunLoopCommonModes);
      }
      CFRunLoopSourceInvalidate(src);
      CFRelease(src);
    }
    if (rl != NULL) {
      CFRelease(rl);
    }

    /* 3. Clear delegates/callbacks on all remaining windows and destroy owned hosts. */
    size_t leaked = app->accumulated_leaked_text_count;
    for (size_t i = 0; i < app->window_count; i++) {
      prism_macos_host_t *h = app->windows[i].host;
      int32_t owned = app->windows[i].owned_by_app;
      app->windows[i].host = NULL;
      if (h != NULL) {
        prism_macos_host_set_lifecycle_delegate(h, NULL);
        prism_macos_host_set_lifecycle_ext_callbacks(h, NULL, NULL, NULL);
        prism_macos_host_set_app_callbacks(h, NULL);
        prism_macos_host_detach_app_run_loop(h);
        if (owned) {
          leaked += prism_macos_host_destroy(h, NULL, NULL);
        }
      }
    }
    free(app->windows);
    app->windows = NULL;
    app->window_count = 0;
    app->window_cap = 0;

    /* 4. Restore previous NSApplicationDelegate cleanly. */
    if (app->installed_app_delegate) {
      if (app->app_delegate != nil) {
        app->app_delegate.app = NULL;
        if ([NSApp delegate] == app->app_delegate) {
          [NSApp setDelegate:app->previous_app_delegate];
        }
      }
      app->app_delegate = nil;
      app->previous_app_delegate = nil;
      app->installed_app_delegate = 0;
    }

    pthread_mutex_destroy(&app->wake_source_lock);
    free(app);
    atomic_fetch_sub(&g_prism_macos_app_live, 1);
    return leaked;
  }
}

int32_t prism_macos_app_attach_window(
    prism_macos_app_t *app,
    prism_macos_host_t *host,
    int32_t take_ownership) {
  if (app == NULL || host == NULL || prism_macos_host_is_closed_or_destroyed(host)) {
    return PRISM_ERR_INVALID_ARG;
  }
  uint64_t handle = prism_macos_host_get_window_handle(host);
  if (handle == PRISM_INVALID_WINDOW_HANDLE) {
    return PRISM_ERR_INVALID_ARG;
  }
  if (app_find_entry(app, host, NULL) != NULL) {
    return PRISM_ERR_WINDOW_ALREADY_REGISTERED;
  }

  if (app->window_count == app->window_cap) {
    size_t next_cap = (app->window_cap == 0U) ? 8U : (app->window_cap * 2U);
    prism_macos_app_window_entry_t *next = (prism_macos_app_window_entry_t *)realloc(
        app->windows, next_cap * sizeof(prism_macos_app_window_entry_t));
    if (next == NULL) {
      return PRISM_ERR_OUT_OF_MEMORY;
    }
    app->windows = next;
    app->window_cap = next_cap;
  }

  prism_macos_app_wake_token_t *tok =
      (prism_macos_app_wake_token_t *)calloc(1, sizeof(prism_macos_app_wake_token_t));
  if (tok == NULL) {
    return PRISM_ERR_OUT_OF_MEMORY;
  }
  tok->app = app;
  tok->window_handle = handle;
  atomic_init(&tok->pending, 0);
  atomic_init(&tok->alive, 1);

  int32_t wrc = prism_bridge_register_wake(handle, app_window_wake_cb, tok);
  if (wrc != PRISM_OK) {
    free(tok);
    return wrc;
  }

  prism_macos_app_window_entry_t *entry = &app->windows[app->window_count++];
  memset(entry, 0, sizeof(*entry));
  entry->host = host;
  entry->window_handle = handle;
  entry->wake_token = tok;
  entry->wake_registered = 1;
  entry->owned_by_app = (take_ownership != 0) ? 1 : 0;

  /*
   * Attach host->app lifecycle delegate (never overwriting the host's single-slot
   * bridge lifecycle registration, preserving the deferred queue for child NSPanels).
   */
  prism_macos_host_lifecycle_delegate_t ldel;
  memset(&ldel, 0, sizeof(ldel));
  ldel.user_data = app;
  ldel.on_open_window = app_lifecycle_on_open_window;
  ldel.on_close_window = app_lifecycle_on_close_window;
  prism_macos_host_set_lifecycle_delegate(host, &ldel);
  prism_macos_host_set_lifecycle_ext_callbacks(
      host, app, app_lifecycle_on_open_window_with_token, app_lifecycle_on_raise_window);

  prism_macos_host_app_callbacks_t acbs;
  memset(&acbs, 0, sizeof(acbs));
  acbs.user_data = app;
  acbs.on_window_session_closed = app_host_on_session_closed;
  acbs.on_window_will_destroy = app_host_on_will_destroy;
  acbs.on_window_close_vetoed = app_host_on_close_vetoed;
  acbs.on_window_close_approved = app_host_on_close_approved;
  acbs.on_window_became_key = app_host_on_became_key;
  acbs.on_window_did_vsync_tick = app_host_on_did_vsync_tick;
  prism_macos_host_set_app_callbacks(host, &acbs);

  if (app->config.enable_close_interception != 0) {
    (void)prism_macos_host_set_close_interception(host, 1);
  }
  if (app->in_run_loop) {
    prism_macos_host_attach_app_run_loop(host);
  }
  app->stats.total_windows_attached += 1;
  return PRISM_OK;
}

prism_macos_host_t *prism_macos_app_create_window(
    prism_macos_app_t *app,
    const prism_macos_host_config_t *host_config) {
  if (app == NULL || host_config == NULL) {
    return NULL;
  }
  @autoreleasepool {
    prism_macos_host_config_t cfg = *host_config;
    if (app->config.window_mode == PRISM_MACOS_WINDOW_MODE_HEADLESS) {
      cfg.window_mode = PRISM_MACOS_WINDOW_MODE_HEADLESS;
    }
    if (app->config.enable_close_interception != 0) {
      cfg.enable_close_interception = 1;
    }
    prism_macos_host_t *host = prism_macos_host_create(&cfg);
    if (host == NULL) {
      return NULL;
    }
    int32_t rc = prism_macos_app_attach_window(app, host, 1);
    if (rc != PRISM_OK) {
      (void)prism_macos_host_destroy(host, NULL, NULL);
      return NULL;
    }
    app->stats.total_windows_created += 1;
    return host;
  }
}

int32_t prism_macos_app_detach_window(
    prism_macos_app_t *app,
    prism_macos_host_t *host) {
  if (app == NULL || host == NULL) {
    return PRISM_ERR_INVALID_ARG;
  }
  size_t idx = 0;
  prism_macos_app_window_entry_t *e = app_find_entry(app, host, &idx);
  if (e == NULL) {
    return PRISM_ERR_WINDOW_NOT_REGISTERED;
  }
  app_unregister_entry_wake(e);
  prism_macos_host_set_lifecycle_delegate(host, NULL);
  prism_macos_host_set_lifecycle_ext_callbacks(host, NULL, NULL, NULL);
  prism_macos_host_set_app_callbacks(host, NULL);
  prism_macos_host_detach_app_run_loop(host);
  if (e->pending_reap && app->pending_reap_count > 0) {
    app->pending_reap_count -= 1;
  }
  if (idx + 1U < app->window_count) {
    memmove(
        &app->windows[idx],
        &app->windows[idx + 1U],
        (app->window_count - idx - 1U) * sizeof(prism_macos_app_window_entry_t));
  }
  app->window_count -= 1U;
  app_check_last_window_exit(app);
  return PRISM_OK;
}

int32_t prism_macos_app_close_window(
    prism_macos_app_t *app,
    prism_macos_host_t *host,
    int32_t force) {
  if (app == NULL || host == NULL) {
    return PRISM_ERR_INVALID_ARG;
  }
  prism_macos_app_window_entry_t *e = app_find_entry(app, host, NULL);
  if (e == NULL) {
    return PRISM_ERR_WINDOW_NOT_REGISTERED;
  }
  @autoreleasepool {
    int32_t closed = 0;
    if (prism_macos_host_is_closed_or_destroyed(host)) {
      closed = 1;
    } else if (force != 0) {
      prism_host_event_t ev = prism_event_close();
      int32_t rc = prism_macos_host_dispatch_event(host, &ev);
      if (rc != PRISM_OK && !prism_macos_host_is_closed_or_destroyed(host)) {
        (void)prism_macos_host_close_window(host, NULL);
      }
      closed = 1;
    } else {
      int32_t wsc = prism_macos_host_trigger_window_should_close(host);
      if (wsc < 0) {
        return wsc;
      }
      if (wsc == 0) {
        return 0; /* Vetoed by MoonBit */
      }
      if (!prism_macos_host_is_closed_or_destroyed(host)) {
        prism_host_event_t ev = prism_event_close();
        (void)prism_macos_host_dispatch_event(host, &ev);
      }
      closed = 1;
    }

    if (closed) {
      /* Re-locate entry because callbacks may have mutated window array. */
      e = app_find_entry(app, host, NULL);
      if (e != NULL) {
        app_unregister_entry_wake(e);
        prism_macos_host_detach_app_run_loop(host);
        if (!e->pending_reap) {
          e->pending_reap = 1;
          app->pending_reap_count += 1;
        }
        if (!e->closed_counted) {
          e->closed_counted = 1;
          app->stats.total_windows_closed += 1;
        }
      }
      app_reap_closed_windows(app);
      app_check_last_window_exit(app);
      return 1;
    }
    return 0;
  }
}

int32_t prism_macos_app_window_count(const prism_macos_app_t *app) {
  return app_count_live_windows(app);
}

prism_macos_host_t *prism_macos_app_window_at(
    const prism_macos_app_t *app,
    int32_t index) {
  if (app == NULL || index < 0) {
    return NULL;
  }
  int32_t seen = 0;
  for (size_t i = 0; i < app->window_count; i++) {
    const prism_macos_app_window_entry_t *e = &app->windows[i];
    if (!e->pending_reap && e->host != NULL && !prism_macos_host_is_closed_or_destroyed(e->host)) {
      if (seen == index) {
        return e->host;
      }
      seen += 1;
    }
  }
  return NULL;
}

prism_macos_host_t *prism_macos_app_find_window_by_handle(
    const prism_macos_app_t *app,
    uint64_t window_handle) {
  if (app == NULL || window_handle == PRISM_INVALID_WINDOW_HANDLE) {
    return NULL;
  }
  for (size_t i = 0; i < app->window_count; i++) {
    const prism_macos_app_window_entry_t *e = &app->windows[i];
    if (!e->pending_reap && e->host != NULL && e->window_handle == window_handle &&
        !prism_macos_host_is_closed_or_destroyed(e->host)) {
      return e->host;
    }
  }
  return NULL;
}

void prism_macos_app_set_terminate_hook(
    prism_macos_app_t *app,
    prism_macos_app_terminate_fn fn,
    void *user_data) {
  if (app == NULL) {
    return;
  }
  app->terminate_fn = fn;
  app->terminate_user_data = user_data;
}

void prism_macos_app_set_pump_hooks(
    prism_macos_app_t *app,
    prism_macos_app_tick_fn pre_tick_fn,
    prism_macos_app_tick_fn post_tick_fn,
    void *user_data) {
  if (app == NULL) {
    return;
  }
  app->pre_tick_fn = pre_tick_fn;
  app->post_tick_fn = post_tick_fn;
  app->pump_hooks_user_data = user_data;
}

void prism_macos_app_set_open_window_hook(
    prism_macos_app_t *app,
    prism_macos_app_open_window_fn fn,
    void *user_data) {
  if (app == NULL) {
    return;
  }
  app->open_window_fn = fn;
  app->open_window_user_data = user_data;
}

void prism_macos_app_set_open_window_with_token_hook(
    prism_macos_app_t *app,
    prism_macos_app_open_window_with_token_fn fn,
    void *user_data) {
  if (app == NULL) {
    return;
  }
  app->open_window_with_token_fn = fn;
  app->open_window_with_token_user_data = user_data;
}

int32_t prism_macos_app_pump_once(
    prism_macos_app_t *app,
    int32_t timeout_ms,
    int32_t *out_frames_rendered) {
  if (out_frames_rendered != NULL) {
    *out_frames_rendered = 0;
  }
  if (app == NULL || timeout_ms < 0) {
    return PRISM_ERR_INVALID_ARG;
  }
  if (app->in_pump_once) {
    return PRISM_ERR_REENTRANCY;
  }
  @autoreleasepool {
    app->in_pump_once = 1;
    app->pump_rendered_accum = 0;
    app->pump_external_drains_accum = 0;
    app->stats.pump_once_calls += 1;

    app_fire_pre_tick(app);

    int32_t drained_external = 0;
    int32_t rendered = 0;
    if (prism_macos_app_is_busy(app) == 0) {
      app->deferred_wake_pending = 0;
      drained_external = app_drain_external_queue_once(app);
      app->pump_external_drains_accum += drained_external;
      rendered = app_drain_wakes_and_dirty_windows(app, 1);
      app_reap_closed_windows(app);
    } else {
      app->stats.external_drain_busy_deferrals += 1;
      app->deferred_wake_pending = 1;
    }

    if (rendered == 0 && drained_external == 0 && timeout_ms > 0) {
      CFTimeInterval sec = (CFTimeInterval)timeout_ms / 1000.0;
      (void)CFRunLoopRunInMode(kCFRunLoopDefaultMode, sec, true);
    }

    /* Drain any queued AppKit events non-blocking (never shows hidden HEADLESS windows). */
    for (int ev_budget = 0; ev_budget < 64; ev_budget++) {
      NSEvent *ev = [NSApp nextEventMatchingMask:NSEventMaskAny
                                       untilDate:[NSDate distantPast]
                                          inMode:NSDefaultRunLoopMode
                                         dequeue:YES];
      if (ev == nil) {
        break;
      }
      [NSApp sendEvent:ev];
    }

    rendered += app->pump_rendered_accum;
    app->pump_rendered_accum = 0;
    if (prism_macos_app_is_busy(app) == 0) {
      if (drained_external == 0 && app->pump_external_drains_accum == 0) {
        int32_t post_ev_drained = app_drain_external_queue_once(app);
        drained_external += post_ev_drained;
        app->pump_external_drains_accum += post_ev_drained;
      }
      rendered += app_drain_wakes_and_dirty_windows(app, 1);
      app_reap_closed_windows(app);
    }
    app->pump_external_drains_accum = 0;
    app_check_last_window_exit(app);

    app_fire_post_tick(app);

    app->in_pump_once = 0;
    /* Ensure wake_source remains signaled for follow-up RunLoop/app_run cycles if any
       external drains were enqueued during this pump_once (even if nextEventMatchingMask:
       fired wake_source_perform and deferred draining the second snapshot). */
    if (app_has_pending_external_drain(app)) {
      if (prism_macos_app_is_busy(app) == 0) {
        app->deferred_wake_pending = 0;
        app_signal_wake_source(app);
      } else {
        app->deferred_wake_pending = 1;
      }
    } else if (app->deferred_wake_pending && prism_macos_app_is_busy(app) == 0) {
      app->deferred_wake_pending = 0;
      app_signal_wake_source(app);
    }
    if (out_frames_rendered != NULL) {
      *out_frames_rendered = rendered;
    }
    return PRISM_OK;
  }
}

int32_t prism_macos_app_run(
    prism_macos_app_t *app,
    int32_t timeout_ms) {
  if (app == NULL || timeout_ms < 0) {
    return PRISM_ERR_INVALID_ARG;
  }
  if (app->in_run_loop) {
    return PRISM_ERR_REENTRANCY;
  }
  @autoreleasepool {
    app->in_run_loop = 1;
    app->stats.in_run_loop = 1;
    app->stop_requested = 0;
    app->tick_cycle_open = 0;
    app->stats.run_loop_exited_on_last_window = 0;
    app->stats.run_loop_timed_out = 0;

    /* Ensure initial Frame 0 is rendered on any managed window that has not yet rendered, and attach per-window drivers. */
    size_t init_n = app->window_count;
    uint64_t stack_handles[16];
    uint64_t *handles = (init_n > 16U) ? (uint64_t *)malloc(init_n * sizeof(uint64_t)) : stack_handles;
    if (handles != NULL) {
      for (size_t i = 0; i < init_n; i++) {
        handles[i] = app->windows[i].window_handle;
      }
      for (size_t i = 0; i < init_n; i++) {
        prism_macos_host_t *h = prism_macos_app_find_window_by_handle(app, handles[i]);
        if (h == NULL || prism_macos_host_is_closed_or_destroyed(h)) {
          continue;
        }
        prism_macos_host_stats_t st = prism_macos_host_get_stats(h);
        if (st.commit_calls == 0) {
          (void)prism_macos_host_render_frame(h);
        }
        if (!prism_macos_host_is_closed_or_destroyed(h)) {
          prism_macos_host_attach_app_run_loop(h);
        }
      }
      if (handles != stack_handles) {
        free(handles);
      }
    }

    /* Strictly never push windows onscreen or activate app in HEADLESS mode! */
    if (app->config.window_mode == PRISM_MACOS_WINDOW_MODE_ONSCREEN) {
      for (size_t i = 0; i < app->window_count; i++) {
        prism_macos_host_t *h = app->windows[i].host;
        if (!app->windows[i].pending_reap && h != NULL && !prism_macos_host_is_closed_or_destroyed(h)) {
          NSWindow *win = prism_macos_host_get_nswindow(h);
          if (win != nil) {
            [win makeKeyAndOrderFront:nil];
          }
        }
      }
#pragma clang diagnostic push
#pragma clang diagnostic ignored "-Wdeprecated-declarations"
      [NSApp activateIgnoringOtherApps:YES];
#pragma clang diagnostic pop
    }

    if (timeout_ms > 0 && app->timer_target != nil) {
      NSTimer *to = [NSTimer timerWithTimeInterval:(NSTimeInterval)timeout_ms / 1000.0
                                            target:app->timer_target
                                          selector:@selector(onRunTimeout:)
                                          userInfo:nil
                                           repeats:NO];
      if (to != nil) {
        [[NSRunLoop mainRunLoop] addTimer:to forMode:NSRunLoopCommonModes];
        app->run_timeout_timer = to;
      }
    }

    /* Drain any wakes that arrived prior to entering [NSApp run]. */
    (void)app_drain_wakes_and_dirty_windows(app, 0);
    app_reap_closed_windows(app);

    int already_done = 0;
    if (app->stop_requested) {
      already_done = 1;
    } else if (app->config.exit_on_last_window_closed && app_count_live_windows(app) == 0) {
      app->stats.run_loop_exited_on_last_window = 1;
      already_done = 1;
    }

    if (!already_done) {
      [NSApp run];
    }

    if (app->run_timeout_timer != nil) {
      [app->run_timeout_timer invalidate];
      app->run_timeout_timer = nil;
    }
    /* Close any open tick bracket so pre_tick_calls == post_tick_calls is always exact. */
    if (app->tick_cycle_open) {
      app->tick_cycle_open = 0;
      app_fire_post_tick(app);
    }
    for (size_t i = 0; i < app->window_count; i++) {
      if (app->windows[i].host != NULL) {
        prism_macos_host_detach_app_run_loop(app->windows[i].host);
      }
    }
    app_reap_closed_windows(app);
    app->in_run_loop = 0;
    app->stats.in_run_loop = 0;
    app->stop_requested = 0;
    return PRISM_OK;
  }
}

int32_t prism_macos_app_stop(prism_macos_app_t *app) {
  if (app == NULL) {
    return PRISM_ERR_INVALID_ARG;
  }
  @autoreleasepool {
    app->stop_requested = 1;
    if (app->in_run_loop) {
      app_stop_nsapp_run_loop(app);
    }
    return PRISM_OK;
  }
}

prism_macos_terminate_reply_t prism_macos_app_trigger_should_terminate(
    prism_macos_app_t *app) {
  if (app == NULL) {
    return PRISM_MACOS_TERMINATE_NOW;
  }
  @autoreleasepool {
    id<NSApplicationDelegate> del =
        (app->app_delegate != nil) ? app->app_delegate : [NSApp delegate];
    if (del != nil && [del respondsToSelector:@selector(applicationShouldTerminate:)]) {
      NSApplicationTerminateReply r = [del applicationShouldTerminate:NSApp];
      if (r == NSTerminateCancel) {
        return PRISM_MACOS_TERMINATE_CANCEL;
      }
      if (r == NSTerminateLater) {
        return PRISM_MACOS_TERMINATE_LATER;
      }
      return PRISM_MACOS_TERMINATE_NOW;
    }
    return PRISM_MACOS_TERMINATE_NOW;
  }
}

int32_t prism_macos_app_is_busy(const prism_macos_app_t *app) {
  if (app == NULL) {
    return 0;
  }
  if (prism_bridge_is_in_dispatch() != 0) {
    return 1;
  }
  for (size_t i = 0; i < app->window_count; i++) {
    const prism_macos_host_t *h = app->windows[i].host;
    if (h != NULL && prism_macos_host_is_busy(h) != 0) {
      return 1;
    }
  }
  return 0;
}

int32_t prism_macos_app_schedule_external_drain(
    prism_macos_app_t *app,
    prism_macos_app_tick_fn fn,
    void *user_data) {
  if (app == NULL || fn == NULL) {
    return PRISM_ERR_INVALID_ARG;
  }
  prism_macos_external_drain_node_t *node =
      (prism_macos_external_drain_node_t *)malloc(sizeof(prism_macos_external_drain_node_t));
  if (node == NULL) {
    return PRISM_ERR_OUT_OF_MEMORY;
  }
  node->fn = fn;
  node->user_data = user_data;
  node->next = NULL;

  CFRunLoopRef rl = NULL;
  CFRunLoopSourceRef src = NULL;
  size_t found_idx = SIZE_MAX;

  pthread_mutex_lock(&g_app_registry_lock);
  for (size_t i = 0; i < g_app_registry_cap; i++) {
    prism_macos_app_registry_slot_t *s = &g_app_registry_slots[i];
    if (s->app == app && s->active && !s->destroying) {
      found_idx = i;
      if (s->drain_tail != NULL) {
        s->drain_tail->next = node;
        s->drain_tail = node;
      } else {
        s->drain_head = node;
        s->drain_tail = node;
      }
      s->drains_scheduled += 1;
      s->in_flight += 1;
      rl = s->main_run_loop;
      src = s->wake_source;
      if (rl != NULL) {
        CFRetain(rl);
      }
      if (src != NULL) {
        CFRetain(src);
      }
      break;
    }
  }
  pthread_mutex_unlock(&g_app_registry_lock);

  if (found_idx == SIZE_MAX) {
    free(node);
    return PRISM_ERR_STALE_WINDOW;
  }

  if (src != NULL && rl != NULL) {
    CFRunLoopSourceSignal(src);
    CFRunLoopWakeUp(rl);
  }
  if (src != NULL) {
    CFRelease(src);
  }
  if (rl != NULL) {
    CFRelease(rl);
  }

  pthread_mutex_lock(&g_app_registry_lock);
  if (found_idx < g_app_registry_cap) {
    prism_macos_app_registry_slot_t *s = &g_app_registry_slots[found_idx];
    if (s->in_flight > 0) {
      s->in_flight -= 1;
    }
    if (s->in_flight == 0 && s->destroying) {
      (void)pthread_cond_broadcast(&g_app_registry_cond);
    }
  }
  pthread_mutex_unlock(&g_app_registry_lock);
  return PRISM_OK;
}

prism_macos_app_stats_t prism_macos_app_get_stats(const prism_macos_app_t *app) {
  prism_macos_app_stats_t st;
  memset(&st, 0, sizeof(st));
  if (app == NULL) {
    return st;
  }
  st = app->stats;
  st.window_count = app_count_live_windows(app);
  st.wake_signals_received =
      atomic_load_explicit(&app->wake_signals_received, memory_order_relaxed);
  st.in_run_loop = app->in_run_loop;
  pthread_mutex_lock(&g_app_registry_lock);
  if (app->registry_registered && app->registry_slot_idx < g_app_registry_cap) {
    const prism_macos_app_registry_slot_t *s = &g_app_registry_slots[app->registry_slot_idx];
    if (s->app == app) {
      st.external_drains_scheduled = s->drains_scheduled;
    }
  }
  pthread_mutex_unlock(&g_app_registry_lock);
  return st;
}

int32_t prism_macos_app_global_live_count(void) {
  return atomic_load(&g_prism_macos_app_live);
}
