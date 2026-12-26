#include "spine_abi.h"

#include <math.h>
#include <stdint.h>
#include <stdlib.h>
#include <string.h>

#include "moonbit.h"

#if defined(_WIN32)
/*
 * Private Win32 kernel32 SRWLOCK / CONDITION_VARIABLE forward declarations
 * (strictly confined to spine_stub.c, never in spine_abi.h, zero <windows.h>).
 * Under MSVC LLP64: DWORD / ULONG -> unsigned long, BOOL -> int, INFINITE -> 0xFFFFFFFFUL.
 */
typedef struct prism_win_srwlock {
  void *ptr;
} prism_win_srwlock_t;

typedef struct prism_win_condvar {
  void *ptr;
} prism_win_condvar_t;

__declspec(dllimport) void __stdcall AcquireSRWLockExclusive(prism_win_srwlock_t *lock);
__declspec(dllimport) void __stdcall ReleaseSRWLockExclusive(prism_win_srwlock_t *lock);
__declspec(dllimport) int __stdcall SleepConditionVariableSRW(
    prism_win_condvar_t *cond,
    prism_win_srwlock_t *lock,
    unsigned long timeout_ms,
    unsigned long flags);
__declspec(dllimport) void __stdcall WakeAllConditionVariable(prism_win_condvar_t *cond);

#define PRISM_WIN_INFINITE 0xFFFFFFFFUL
static prism_win_srwlock_t g_wake_lock = {NULL};
static prism_win_condvar_t g_wake_cond = {NULL};

static void prism_wake_lock(void) {
  AcquireSRWLockExclusive(&g_wake_lock);
}

static void prism_wake_unlock(void) {
  ReleaseSRWLockExclusive(&g_wake_lock);
}

static void prism_wake_cond_wait(void) {
  (void)SleepConditionVariableSRW(&g_wake_cond, &g_wake_lock, PRISM_WIN_INFINITE, 0UL);
}

static void prism_wake_cond_broadcast(void) {
  WakeAllConditionVariable(&g_wake_cond);
}
#else
#include <pthread.h>

static pthread_mutex_t g_wake_lock = PTHREAD_MUTEX_INITIALIZER;
static pthread_cond_t g_wake_cond = PTHREAD_COND_INITIALIZER;

static void prism_wake_lock(void) {
  (void)pthread_mutex_lock(&g_wake_lock);
}

static void prism_wake_unlock(void) {
  (void)pthread_mutex_unlock(&g_wake_lock);
}

static void prism_wake_cond_wait(void) {
  (void)pthread_cond_wait(&g_wake_cond, &g_wake_lock);
}

static void prism_wake_cond_broadcast(void) {
  (void)pthread_cond_broadcast(&g_wake_cond);
}
#endif

typedef struct prism_wake_slot {
  uint64_t window_handle;
  prism_wake_fn fn;
  void *user_data;
  int32_t active;
  int32_t unregistering;
  int32_t in_flight;
} prism_wake_slot_t;

/* Non-compacting slot table so integer slot indices remain stable across unlock/re-lock. */
static prism_wake_slot_t *g_wake_slots = NULL;
static size_t g_wake_slot_cap = 0;

int32_t prism_register_wake(
    uint64_t window_handle,
    prism_wake_fn fn,
    void *user_data) {
  if (fn == NULL) {
    return PRISM_ERR_INVALID_ARG;
  }
  prism_wake_lock();
  size_t free_idx = g_wake_slot_cap;
  for (size_t i = 0; i < g_wake_slot_cap; i++) {
    prism_wake_slot_t *s = &g_wake_slots[i];
    if (s->active || s->unregistering) {
      if (s->window_handle == window_handle) {
        prism_wake_unlock();
        return PRISM_ERR_WINDOW_ALREADY_REGISTERED;
      }
    } else if (s->in_flight == 0 && free_idx == g_wake_slot_cap) {
      free_idx = i;
    }
  }
  if (free_idx == g_wake_slot_cap) {
    size_t next_cap = (g_wake_slot_cap == 0) ? 16U : (g_wake_slot_cap * 2U);
    prism_wake_slot_t *next =
        (prism_wake_slot_t *)realloc(g_wake_slots, next_cap * sizeof(prism_wake_slot_t));
    if (next == NULL) {
      prism_wake_unlock();
      return PRISM_ERR_OUT_OF_MEMORY;
    }
    memset(next + g_wake_slot_cap, 0, (next_cap - g_wake_slot_cap) * sizeof(prism_wake_slot_t));
    g_wake_slots = next;
    free_idx = g_wake_slot_cap;
    g_wake_slot_cap = next_cap;
  }
  prism_wake_slot_t *dst = &g_wake_slots[free_idx];
  dst->window_handle = window_handle;
  dst->fn = fn;
  dst->user_data = user_data;
  dst->active = 1;
  dst->unregistering = 0;
  dst->in_flight = 0;
  prism_wake_unlock();
  return PRISM_OK;
}

int32_t prism_unregister_wake(
    uint64_t window_handle,
    void *expected_user_data) {
  prism_wake_lock();
  size_t found_idx = g_wake_slot_cap;
  for (size_t i = 0; i < g_wake_slot_cap; i++) {
    if (g_wake_slots[i].active && g_wake_slots[i].window_handle == window_handle) {
      found_idx = i;
      break;
    }
  }
  if (found_idx == g_wake_slot_cap) {
    prism_wake_unlock();
    return PRISM_ERR_WINDOW_NOT_REGISTERED;
  }
  if (g_wake_slots[found_idx].user_data != expected_user_data) {
    prism_wake_unlock();
    return PRISM_ERR_INVALID_ARG;
  }
  g_wake_slots[found_idx].active = 0;
  g_wake_slots[found_idx].unregistering = 1;
  while (g_wake_slots[found_idx].in_flight > 0) {
    prism_wake_cond_wait();
  }
  g_wake_slots[found_idx].window_handle = 0ULL;
  g_wake_slots[found_idx].fn = NULL;
  g_wake_slots[found_idx].user_data = NULL;
  g_wake_slots[found_idx].active = 0;
  g_wake_slots[found_idx].unregistering = 0;
  g_wake_slots[found_idx].in_flight = 0;
  prism_wake_cond_broadcast();
  prism_wake_unlock();
  return PRISM_OK;
}

int32_t prism_request_frame(uint64_t window_handle) {
  size_t stack_idxs[16];
  prism_wake_fn stack_fns[16];
  void *stack_uds[16];
  size_t *idxs = stack_idxs;
  prism_wake_fn *fns = stack_fns;
  void **uds = stack_uds;
  size_t match_count = 0;

  prism_wake_lock();
  size_t needed = 0;
  for (size_t i = 0; i < g_wake_slot_cap; i++) {
    prism_wake_slot_t *s = &g_wake_slots[i];
    if (s->active && s->fn != NULL &&
        (window_handle == 0ULL || s->window_handle == 0ULL ||
         s->window_handle == window_handle)) {
      needed += 1U;
    }
  }
  if (needed == 0U) {
    prism_wake_unlock();
    return 0;
  }
  if (needed > 16U) {
    idxs = (size_t *)malloc(needed * sizeof(size_t));
    fns = (prism_wake_fn *)malloc(needed * sizeof(prism_wake_fn));
    uds = (void **)malloc(needed * sizeof(void *));
    if (idxs == NULL || fns == NULL || uds == NULL) {
      free(idxs);
      free(fns);
      free(uds);
      prism_wake_unlock();
      return PRISM_ERR_OUT_OF_MEMORY;
    }
  }
  for (size_t i = 0; i < g_wake_slot_cap && match_count < needed; i++) {
    prism_wake_slot_t *s = &g_wake_slots[i];
    if (s->active && s->fn != NULL &&
        (window_handle == 0ULL || s->window_handle == 0ULL ||
         s->window_handle == window_handle)) {
      s->in_flight += 1;
      idxs[match_count] = i;
      fns[match_count] = s->fn;
      uds[match_count] = s->user_data;
      match_count += 1U;
    }
  }
  prism_wake_unlock();

  for (size_t k = 0; k < match_count; k++) {
    fns[k](uds[k], window_handle);
  }

  prism_wake_lock();
  int need_broadcast = 0;
  for (size_t k = 0; k < match_count; k++) {
    prism_wake_slot_t *s = &g_wake_slots[idxs[k]];
    s->in_flight -= 1;
    if (s->in_flight == 0 && s->unregistering) {
      need_broadcast = 1;
    }
  }
  if (need_broadcast) {
    prism_wake_cond_broadcast();
  }
  prism_wake_unlock();

  if (idxs != stack_idxs) {
    free(idxs);
    free(fns);
    free(uds);
  }
  return (int32_t)match_count;
}

static prism_host_vtable_t g_host_vtable;
static int32_t g_has_host_vtable = 0;

static prism_window_host_vtable_t g_window_vtable;
static int32_t g_has_window_vtable = 0;

static prism_window_interaction_vtable_t g_interaction_vtable;
static int32_t g_has_interaction_vtable = 0;

static prism_window_a11y_vtable_t g_a11y_vtable;
static int32_t g_has_a11y_vtable = 0;

static prism_window_shell_vtable_t g_shell_vtable;
static int32_t g_has_shell_vtable = 0;

static prism_window_image_vtable_t g_image_vtable;
static int32_t g_has_image_vtable = 0;

static prism_window_overlay_vtable_t g_overlay_vtable;
static int32_t g_has_overlay_vtable = 0;

static prism_window_lifecycle_vtable_t g_lifecycle_vtable;
static int32_t g_has_lifecycle_vtable = 0;

static prism_window_native_slot_vtable_t g_native_slot_vtable;
static int32_t g_has_native_slot_vtable = 0;

static int32_t g_last_window_error = PRISM_OK;

static prism_session_diagnostics_t g_last_diag;
static int32_t g_has_last_diag = 0;

static prism_frame_stats_t g_last_stats;
static int32_t g_has_last_stats = 0;

static prism_interaction_state_t g_last_interaction;
static int32_t g_has_last_interaction = 0;

static prism_ime_rect_result_t g_last_ime_rect;
static int32_t g_has_last_ime_rect = 0;

#define PRISM_IME_SUBSTR_INLINE_CAP 1024
static prism_ime_substring_result_t g_last_ime_substr;
static uint16_t g_last_ime_substr_inline[PRISM_IME_SUBSTR_INLINE_CAP];
static uint16_t *g_last_ime_substr_heap = NULL;
static int32_t g_last_ime_substr_heap_cap = 0;
static int32_t g_has_last_ime_substr = 0;

static prism_workspace_snapshot_t g_last_workspace_snap;
static int32_t g_has_last_workspace_snap = 0;

typedef struct prism_stored_u16_path {
  uint16_t *units;
  int32_t len;
} prism_stored_u16_path_t;

static prism_drag_feedback_t g_last_drag_feedback;
static int32_t g_has_last_drag_feedback = 0;
static prism_stored_u16_path_t *g_last_dropped_paths = NULL;
static int32_t g_last_dropped_path_count = 0;
static int32_t g_last_dropped_path_cap = 0;

static prism_initial_window_config_t g_last_initial_window_config;
static int32_t g_has_last_initial_window_config = 0;

static void clear_last_dropped_paths(void) {
  if (g_last_dropped_paths != NULL) {
    for (int32_t i = 0; i < g_last_dropped_path_count; i++) {
      free(g_last_dropped_paths[i].units);
      g_last_dropped_paths[i].units = NULL;
      g_last_dropped_paths[i].len = 0;
    }
    free(g_last_dropped_paths);
    g_last_dropped_paths = NULL;
  }
  g_last_dropped_path_count = 0;
  g_last_dropped_path_cap = 0;
}

static int32_t copy_mb_string_to_u16_buf(
    moonbit_string_t src,
    uint16_t *dst,
    int32_t dst_cap) {
  if (dst == NULL || dst_cap <= 0) {
    return 0;
  }
  memset(dst, 0, (size_t)dst_cap * sizeof(uint16_t));
  if (src == NULL) {
    return 0;
  }
  int32_t len = (int32_t)Moonbit_array_length(src);
  if (len <= 0) {
    return 0;
  }
  int32_t n = (len < dst_cap) ? len : dst_cap;
  memcpy(dst, (const uint16_t *)src, (size_t)n * sizeof(uint16_t));
  return n;
}

static int32_t copy_mb_string_to_u16_buf_no_split_surrogate(
    moonbit_string_t src,
    uint16_t *dst,
    int32_t dst_cap) {
  if (dst == NULL || dst_cap <= 0) {
    return 0;
  }
  memset(dst, 0, (size_t)dst_cap * sizeof(uint16_t));
  if (src == NULL) {
    return 0;
  }
  int32_t len = (int32_t)Moonbit_array_length(src);
  if (len <= 0) {
    return 0;
  }
  const uint16_t *units = (const uint16_t *)src;
  int32_t n = (len < dst_cap) ? len : dst_cap;
  if (n < len && n > 0 && units[n - 1] >= 0xD800U && units[n - 1] <= 0xDBFFU) {
    n -= 1;
  }
  if (n > 0) {
    memcpy(dst, units, (size_t)n * sizeof(uint16_t));
  }
  return n;
}

static int32_t encode_utf16_to_utf8_buf(
    const uint16_t *u16,
    int32_t u16_len,
    char *dst,
    int32_t dst_cap) {
  if (dst == NULL || dst_cap <= 0) {
    return 0;
  }
  memset(dst, 0, (size_t)dst_cap);
  if (u16 == NULL || u16_len <= 0 || dst_cap <= 1) {
    return 0;
  }
  int32_t out_len = 0;
  int32_t max_bytes = dst_cap - 1;
  for (int32_t i = 0; i < u16_len; i++) {
    uint32_t cp = (uint32_t)u16[i];
    if (cp >= 0xD800U && cp <= 0xDBFFU) {
      if (i + 1 < u16_len && u16[i + 1] >= 0xDC00U && u16[i + 1] <= 0xDFFFU) {
        cp = 0x10000U + (((cp - 0xD800U) << 10) | ((uint32_t)u16[i + 1] - 0xDC00U));
        i += 1;
      } else {
        cp = 0xFFFDU;
      }
    } else if (cp >= 0xDC00U && cp <= 0xDFFFU) {
      cp = 0xFFFDU;
    }
    if (cp < 0x80U) {
      if (out_len + 1 > max_bytes) break;
      dst[out_len++] = (char)cp;
    } else if (cp < 0x800U) {
      if (out_len + 2 > max_bytes) break;
      dst[out_len++] = (char)(0xC0U | (cp >> 6));
      dst[out_len++] = (char)(0x80U | (cp & 0x3FU));
    } else if (cp < 0x10000U) {
      if (out_len + 3 > max_bytes) break;
      dst[out_len++] = (char)(0xE0U | (cp >> 12));
      dst[out_len++] = (char)(0x80U | ((cp >> 6) & 0x3FU));
      dst[out_len++] = (char)(0x80U | (cp & 0x3FU));
    } else {
      if (out_len + 4 > max_bytes) break;
      dst[out_len++] = (char)(0xF0U | (cp >> 18));
      dst[out_len++] = (char)(0x80U | ((cp >> 12) & 0x3FU));
      dst[out_len++] = (char)(0x80U | ((cp >> 6) & 0x3FU));
      dst[out_len++] = (char)(0x80U | (cp & 0x3FU));
    }
  }
  dst[out_len] = '\0';
  return out_len;
}

int32_t prism_spine_set_host_vtable(const prism_host_vtable_t *vtable) {
  if (vtable == NULL) {
    return PRISM_ERR_INVALID_ARG;
  }
  if (vtable->abi_version != PRISM_SPINE_ABI_VERSION ||
      vtable->struct_size != (uint32_t)sizeof(prism_host_vtable_t)) {
    return PRISM_ERR_UNSUPPORTED_VERSION;
  }
  if (vtable->measure_text == NULL ||
      vtable->release_layout_text == NULL ||
      vtable->on_frame_commit == NULL) {
    return PRISM_ERR_INVALID_ARG;
  }
  g_host_vtable = *vtable;
  g_has_host_vtable = 1;
  return PRISM_OK;
}

void prism_spine_clear_host_vtable(void) {
  memset(&g_host_vtable, 0, sizeof(g_host_vtable));
  g_has_host_vtable = 0;
}

int32_t prism_spine_set_window_vtable(const prism_window_host_vtable_t *vtable) {
  if (vtable == NULL) {
    return PRISM_ERR_INVALID_ARG;
  }
  if (vtable->abi_version != PRISM_WINDOW_ABI_VERSION ||
      vtable->struct_size != (uint32_t)sizeof(prism_window_host_vtable_t)) {
    return PRISM_ERR_UNSUPPORTED_VERSION;
  }
  if (vtable->measure_text == NULL ||
      vtable->release_layout_text == NULL ||
      vtable->on_frame_commit == NULL) {
    return PRISM_ERR_INVALID_ARG;
  }
  g_window_vtable = *vtable;
  g_has_window_vtable = 1;
  return PRISM_OK;
}

void prism_spine_clear_window_vtable(void) {
  memset(&g_window_vtable, 0, sizeof(g_window_vtable));
  g_has_window_vtable = 0;
}

int32_t prism_spine_set_window_interaction_vtable(
    const prism_window_interaction_vtable_t *vtable) {
  if (vtable == NULL) {
    return PRISM_ERR_INVALID_ARG;
  }
  if (vtable->abi_version != PRISM_WINDOW_INTERACTION_ABI_VERSION ||
      vtable->struct_size != (uint32_t)sizeof(prism_window_interaction_vtable_t)) {
    return PRISM_ERR_UNSUPPORTED_VERSION;
  }
  g_interaction_vtable = *vtable;
  g_has_interaction_vtable = 1;
  return PRISM_OK;
}

void prism_spine_clear_window_interaction_vtable(void) {
  memset(&g_interaction_vtable, 0, sizeof(g_interaction_vtable));
  g_has_interaction_vtable = 0;
  if (g_last_ime_substr_heap != NULL) {
    free(g_last_ime_substr_heap);
    g_last_ime_substr_heap = NULL;
    g_last_ime_substr_heap_cap = 0;
  }
}

int32_t prism_spine_set_window_a11y_vtable(
    const prism_window_a11y_vtable_t *vtable) {
  if (vtable == NULL) {
    return PRISM_ERR_INVALID_ARG;
  }
  if (vtable->abi_version != PRISM_WINDOW_A11Y_ABI_VERSION ||
      vtable->struct_size != (uint32_t)sizeof(prism_window_a11y_vtable_t)) {
    return PRISM_ERR_UNSUPPORTED_VERSION;
  }
  g_a11y_vtable = *vtable;
  g_has_a11y_vtable = 1;
  return PRISM_OK;
}

void prism_spine_clear_window_a11y_vtable(void) {
  memset(&g_a11y_vtable, 0, sizeof(g_a11y_vtable));
  g_has_a11y_vtable = 0;
}

int32_t prism_spine_set_window_shell_vtable(
    const prism_window_shell_vtable_t *vtable) {
  if (vtable == NULL) {
    return PRISM_ERR_INVALID_ARG;
  }
  if (vtable->abi_version != PRISM_WINDOW_SHELL_ABI_VERSION ||
      vtable->struct_size != (uint32_t)sizeof(prism_window_shell_vtable_t)) {
    return PRISM_ERR_UNSUPPORTED_VERSION;
  }
  g_shell_vtable = *vtable;
  g_has_shell_vtable = 1;
  return PRISM_OK;
}

void prism_spine_clear_window_shell_vtable(void) {
  memset(&g_shell_vtable, 0, sizeof(g_shell_vtable));
  g_has_shell_vtable = 0;
  clear_last_dropped_paths();
}

int32_t prism_spine_set_window_image_vtable(
    const prism_window_image_vtable_t *vtable) {
  if (vtable == NULL) {
    return PRISM_ERR_INVALID_ARG;
  }
  if (vtable->abi_version != PRISM_WINDOW_IMAGE_ABI_VERSION ||
      vtable->struct_size != (uint32_t)sizeof(prism_window_image_vtable_t)) {
    return PRISM_ERR_UNSUPPORTED_VERSION;
  }
  g_image_vtable = *vtable;
  g_has_image_vtable = 1;
  return PRISM_OK;
}

void prism_spine_clear_window_image_vtable(void) {
  memset(&g_image_vtable, 0, sizeof(g_image_vtable));
  g_has_image_vtable = 0;
}

int32_t prism_spine_set_window_overlay_vtable(
    const prism_window_overlay_vtable_t *vtable) {
  if (vtable == NULL) {
    return PRISM_ERR_INVALID_ARG;
  }
  if (vtable->abi_version != PRISM_WINDOW_OVERLAY_ABI_VERSION ||
      vtable->struct_size != (uint32_t)sizeof(prism_window_overlay_vtable_t)) {
    return PRISM_ERR_UNSUPPORTED_VERSION;
  }
  if (vtable->on_overlay_frame_commit == NULL) {
    return PRISM_ERR_INVALID_ARG;
  }
  g_overlay_vtable = *vtable;
  g_has_overlay_vtable = 1;
  return PRISM_OK;
}

void prism_spine_clear_window_overlay_vtable(void) {
  memset(&g_overlay_vtable, 0, sizeof(g_overlay_vtable));
  g_has_overlay_vtable = 0;
}

int32_t prism_spine_set_window_lifecycle_vtable(
    const prism_window_lifecycle_vtable_t *vtable) {
  if (vtable == NULL) {
    return PRISM_ERR_INVALID_ARG;
  }
  if (vtable->abi_version == PRISM_WINDOW_LIFECYCLE_ABI_VERSION &&
      vtable->struct_size == (uint32_t)sizeof(prism_window_lifecycle_vtable_t)) {
    g_lifecycle_vtable = *vtable;
    g_has_lifecycle_vtable = 1;
    return PRISM_OK;
  }
  if (vtable->abi_version == PRISM_WINDOW_LIFECYCLE_ABI_VERSION_V2 &&
      vtable->struct_size ==
          (uint32_t)offsetof(prism_window_lifecycle_vtable_t, request_open_window_with_token)) {
    memset(&g_lifecycle_vtable, 0, sizeof(g_lifecycle_vtable));
    memcpy(&g_lifecycle_vtable, vtable, (size_t)vtable->struct_size);
    g_lifecycle_vtable.request_open_window_with_token = NULL;
    g_lifecycle_vtable.request_raise_window = NULL;
    g_lifecycle_vtable.request_focus_native_slot = NULL;
    g_has_lifecycle_vtable = 1;
    return PRISM_OK;
  }
  if (vtable->abi_version == PRISM_WINDOW_LIFECYCLE_ABI_VERSION_V1 &&
      vtable->struct_size ==
          (uint32_t)offsetof(prism_window_lifecycle_vtable_t, request_set_window_appearance)) {
    memset(&g_lifecycle_vtable, 0, sizeof(g_lifecycle_vtable));
    memcpy(&g_lifecycle_vtable, vtable, (size_t)vtable->struct_size);
    g_lifecycle_vtable.request_set_window_appearance = NULL;
    g_lifecycle_vtable.request_open_window_with_token = NULL;
    g_lifecycle_vtable.request_raise_window = NULL;
    g_lifecycle_vtable.request_focus_native_slot = NULL;
    g_has_lifecycle_vtable = 1;
    return PRISM_OK;
  }
  return PRISM_ERR_UNSUPPORTED_VERSION;
}

void prism_spine_clear_window_lifecycle_vtable(void) {
  memset(&g_lifecycle_vtable, 0, sizeof(g_lifecycle_vtable));
  g_has_lifecycle_vtable = 0;
}

int32_t prism_spine_set_window_native_slot_vtable(
    const prism_window_native_slot_vtable_t *vtable) {
  if (vtable == NULL) {
    return PRISM_ERR_INVALID_ARG;
  }
  if (vtable->abi_version != PRISM_WINDOW_NATIVE_SLOT_ABI_VERSION ||
      vtable->struct_size != (uint32_t)sizeof(prism_window_native_slot_vtable_t)) {
    return PRISM_ERR_UNSUPPORTED_VERSION;
  }
  g_native_slot_vtable = *vtable;
  g_has_native_slot_vtable = 1;
  return PRISM_OK;
}

void prism_spine_clear_window_native_slot_vtable(void) {
  memset(&g_native_slot_vtable, 0, sizeof(g_native_slot_vtable));
  g_has_native_slot_vtable = 0;
}

int32_t prism_spine_last_window_error(void) {
  return g_last_window_error;
}

int32_t prism_spine_read_last_diagnostics(prism_session_diagnostics_t *out_diag) {
  if (out_diag == NULL) {
    return PRISM_ERR_INVALID_ARG;
  }
  if (!g_has_last_diag) {
    return PRISM_ERR_INVALID_SESSION;
  }
  *out_diag = g_last_diag;
  return PRISM_OK;
}

int32_t prism_spine_read_last_frame_stats(prism_frame_stats_t *out_stats) {
  if (out_stats == NULL) {
    return PRISM_ERR_INVALID_ARG;
  }
  if (!g_has_last_stats) {
    return PRISM_ERR_INVALID_SESSION;
  }
  *out_stats = g_last_stats;
  return PRISM_OK;
}

int32_t prism_spine_read_last_interaction_state(prism_interaction_state_t *out_state) {
  if (out_state == NULL) {
    return PRISM_ERR_INVALID_ARG;
  }
  if (!g_has_last_interaction) {
    return PRISM_ERR_NOT_AVAILABLE;
  }
  *out_state = g_last_interaction;
  return PRISM_OK;
}

int32_t prism_spine_read_last_ime_rect(prism_ime_rect_result_t *out_rect) {
  if (out_rect == NULL) {
    return PRISM_ERR_INVALID_ARG;
  }
  if (!g_has_last_ime_rect) {
    return PRISM_ERR_NOT_AVAILABLE;
  }
  *out_rect = g_last_ime_rect;
  return PRISM_OK;
}

int32_t prism_spine_read_last_ime_substring(
    prism_ime_substring_result_t *out_res,
    uint16_t *out_utf16,
    int32_t out_cap) {
  if (out_res == NULL || out_cap < 0) {
    return PRISM_ERR_INVALID_ARG;
  }
  if (!g_has_last_ime_substr) {
    return PRISM_ERR_NOT_AVAILABLE;
  }
  *out_res = g_last_ime_substr;
  if (!g_last_ime_substr.valid || g_last_ime_substr.utf16_len <= 0) {
    return PRISM_OK;
  }
  const uint16_t *src = (g_last_ime_substr.utf16_len <= PRISM_IME_SUBSTR_INLINE_CAP)
      ? g_last_ime_substr_inline
      : g_last_ime_substr_heap;
  if (src == NULL) {
    return PRISM_ERR_OUT_OF_MEMORY;
  }
  if (out_utf16 == NULL || out_cap < g_last_ime_substr.utf16_len) {
    if (out_utf16 != NULL && out_cap > 0) {
      memcpy(out_utf16, src, (size_t)out_cap * sizeof(uint16_t));
    }
    return PRISM_ERR_BUFFER_TOO_SMALL;
  }
  memcpy(out_utf16, src, (size_t)g_last_ime_substr.utf16_len * sizeof(uint16_t));
  return PRISM_OK;
}

int32_t prism_spine_read_last_workspace_snapshot(prism_workspace_snapshot_t *out_snap) {
  if (out_snap == NULL) {
    return PRISM_ERR_INVALID_ARG;
  }
  if (!g_has_last_workspace_snap) {
    return PRISM_ERR_NOT_AVAILABLE;
  }
  *out_snap = g_last_workspace_snap;
  return PRISM_OK;
}

int32_t prism_spine_read_last_drag_feedback(prism_drag_feedback_t *out_feedback) {
  if (out_feedback == NULL) {
    return PRISM_ERR_INVALID_ARG;
  }
  if (!g_has_last_drag_feedback) {
    return PRISM_ERR_NOT_AVAILABLE;
  }
  *out_feedback = g_last_drag_feedback;
  return PRISM_OK;
}

int32_t prism_spine_read_last_dropped_path(
    int32_t index,
    uint16_t *out_utf16,
    int32_t out_cap,
    int32_t *out_len) {
  if (out_len == NULL || out_cap < 0) {
    return PRISM_ERR_INVALID_ARG;
  }
  if (!g_has_last_drag_feedback) {
    return PRISM_ERR_NOT_AVAILABLE;
  }
  if (index < 0 || index >= g_last_dropped_path_count) {
    *out_len = 0;
    return PRISM_ERR_INVALID_ARG;
  }
  const prism_stored_u16_path_t *p = &g_last_dropped_paths[index];
  *out_len = p->len;
  if (p->len <= 0) {
    return PRISM_OK;
  }
  if (out_utf16 == NULL || out_cap < p->len) {
    if (out_utf16 != NULL && out_cap > 0 && p->units != NULL) {
      memcpy(out_utf16, p->units, (size_t)out_cap * sizeof(uint16_t));
    }
    return PRISM_ERR_BUFFER_TOO_SMALL;
  }
  if (p->units != NULL) {
    memcpy(out_utf16, p->units, (size_t)p->len * sizeof(uint16_t));
  }
  return PRISM_OK;
}

int32_t prism_spine_read_last_initial_window_config(
    prism_initial_window_config_t *out_config) {
  if (out_config == NULL) {
    return PRISM_ERR_INVALID_ARG;
  }
  if (!g_has_last_initial_window_config) {
    return PRISM_ERR_NOT_AVAILABLE;
  }
  *out_config = g_last_initial_window_config;
  return PRISM_OK;
}

/* MoonBit-called C stubs (all reference arguments are #borrow in MoonBit). */

int32_t prism_stub_has_host_vtable(void) {
  return g_has_host_vtable;
}

int32_t prism_stub_has_window_vtable(void) {
  return g_has_window_vtable;
}

int32_t prism_stub_has_window_overlay_vtable(void) {
  return (g_has_overlay_vtable && g_overlay_vtable.on_overlay_frame_commit != NULL) ? 1 : 0;
}

int32_t prism_stub_request_frame(uint64_t window_handle) {
  return prism_request_frame(window_handle);
}

int32_t prism_stub_window_request_open_window(
    uint64_t window_handle,
    int32_t app_kind,
    double width,
    double height,
    moonbit_string_t title,
    int32_t flags,
    uint64_t spawn_token) {
  if (!g_has_lifecycle_vtable) {
    return PRISM_ERR_NO_VTABLE;
  }
  if (app_kind < 0 || !isfinite(width) || !isfinite(height) ||
      width <= 0.0 || height <= 0.0) {
    return PRISM_ERR_INVALID_ARG;
  }
  int32_t title_len = (title != NULL) ? (int32_t)Moonbit_array_length(title) : 0;
  if (g_lifecycle_vtable.request_open_window_with_token != NULL) {
    return g_lifecycle_vtable.request_open_window_with_token(
        g_lifecycle_vtable.user_data,
        window_handle,
        app_kind,
        width,
        height,
        (const uint16_t *)title,
        title_len,
        (uint32_t)flags,
        spawn_token);
  }
  if (g_lifecycle_vtable.request_open_window == NULL) {
    return PRISM_ERR_NO_VTABLE;
  }
  return g_lifecycle_vtable.request_open_window(
      g_lifecycle_vtable.user_data,
      window_handle,
      app_kind,
      width,
      height,
      (const uint16_t *)title,
      title_len,
      (uint32_t)flags);
}

int32_t prism_stub_window_request_open_child_popup(
    uint64_t window_handle,
    int32_t popup_id,
    double x,
    double y,
    double width,
    double height,
    int32_t flags) {
  if (!g_has_lifecycle_vtable || g_lifecycle_vtable.request_open_child_popup == NULL) {
    return PRISM_ERR_NO_VTABLE;
  }
  if (popup_id < 1 || !isfinite(x) || !isfinite(y) ||
      !isfinite(width) || !isfinite(height) ||
      width <= 0.0 || height <= 0.0) {
    return PRISM_ERR_INVALID_ARG;
  }
  return g_lifecycle_vtable.request_open_child_popup(
      g_lifecycle_vtable.user_data,
      window_handle,
      popup_id,
      x,
      y,
      width,
      height,
      (uint32_t)flags);
}

int32_t prism_stub_window_request_update_child_popup_frame(
    uint64_t window_handle,
    int32_t popup_id,
    double x,
    double y,
    double width,
    double height,
    int32_t visible) {
  if (!g_has_lifecycle_vtable || g_lifecycle_vtable.request_update_child_popup_frame == NULL) {
    return PRISM_ERR_NO_VTABLE;
  }
  if (popup_id < 1 || !isfinite(x) || !isfinite(y) ||
      !isfinite(width) || !isfinite(height) ||
      width <= 0.0 || height <= 0.0) {
    return PRISM_ERR_INVALID_ARG;
  }
  return g_lifecycle_vtable.request_update_child_popup_frame(
      g_lifecycle_vtable.user_data,
      window_handle,
      popup_id,
      x,
      y,
      width,
      height,
      visible ? 1 : 0);
}

int32_t prism_stub_window_request_set_window_title(
    uint64_t window_handle,
    moonbit_string_t title) {
  if (!g_has_lifecycle_vtable || g_lifecycle_vtable.request_set_window_title == NULL) {
    return PRISM_ERR_NO_VTABLE;
  }
  int32_t title_len = (title != NULL) ? (int32_t)Moonbit_array_length(title) : 0;
  return g_lifecycle_vtable.request_set_window_title(
      g_lifecycle_vtable.user_data,
      window_handle,
      (const uint16_t *)title,
      title_len);
}

int32_t prism_stub_window_request_close_window(
    uint64_t window_handle,
    int32_t force) {
  if (!g_has_lifecycle_vtable || g_lifecycle_vtable.request_close_window == NULL) {
    return PRISM_ERR_NO_VTABLE;
  }
  return g_lifecycle_vtable.request_close_window(
      g_lifecycle_vtable.user_data,
      window_handle,
      force ? 1 : 0);
}

int32_t prism_stub_window_request_set_window_appearance(
    uint64_t window_handle,
    int32_t appearance_tag) {
  if (!g_has_lifecycle_vtable || g_lifecycle_vtable.request_set_window_appearance == NULL) {
    return PRISM_ERR_NO_VTABLE;
  }
  if (appearance_tag != PRISM_WINDOW_APPEARANCE_SYSTEM &&
      appearance_tag != PRISM_WINDOW_APPEARANCE_LIGHT &&
      appearance_tag != PRISM_WINDOW_APPEARANCE_DARK) {
    return PRISM_ERR_INVALID_ARG;
  }
  return g_lifecycle_vtable.request_set_window_appearance(
      g_lifecycle_vtable.user_data,
      window_handle,
      appearance_tag);
}

int32_t prism_stub_window_request_raise_window(
    uint64_t window_handle,
    uint64_t target_window_handle) {
  if (!g_has_lifecycle_vtable || g_lifecycle_vtable.request_raise_window == NULL) {
    return PRISM_ERR_NO_VTABLE;
  }
  if (!prism_window_handle_is_valid(target_window_handle)) {
    return PRISM_ERR_INVALID_ARG;
  }
  return g_lifecycle_vtable.request_raise_window(
      g_lifecycle_vtable.user_data,
      window_handle,
      target_window_handle);
}

int32_t prism_stub_window_request_focus_native_slot(
    uint64_t window_handle,
    int32_t slot_id) {
  if (!g_has_lifecycle_vtable || g_lifecycle_vtable.request_focus_native_slot == NULL) {
    return PRISM_ERR_NO_VTABLE;
  }
  if (slot_id < 1) {
    return PRISM_ERR_INVALID_ARG;
  }
  return g_lifecycle_vtable.request_focus_native_slot(
      g_lifecycle_vtable.user_data,
      window_handle,
      slot_id);
}

void prism_stub_store_last_window_error(int32_t err_code) {
  g_last_window_error = err_code;
}

int32_t prism_stub_measure_text(
    int32_t session_id,
    moonbit_string_t text,
    moonbit_string_t font_family,
    int32_t font_weight,
    int32_t font_style_tag,
    int32_t wrap_mode_tag,
    int32_t line_height_kind,
    int32_t max_lines,
    int32_t avail_width_kind,
    int32_t avail_height_kind,
    double font_size,
    double line_height_value,
    double avail_width_value,
    double avail_height_value,
    int32_t *out_ints,
    double *out_doubles) {
  if (!g_has_host_vtable || g_host_vtable.measure_text == NULL) {
    return PRISM_ERR_NO_VTABLE;
  }
  if (out_ints == NULL || out_doubles == NULL) {
    return PRISM_ERR_INVALID_ARG;
  }
  if (Moonbit_array_length(out_ints) < 2 || Moonbit_array_length(out_doubles) < 4) {
    return PRISM_ERR_INVALID_ARG;
  }

  prism_text_measure_params_t params;
  params.font_weight = font_weight;
  params.font_style_tag = font_style_tag;
  params.wrap_mode_tag = wrap_mode_tag;
  params.line_height_kind = line_height_kind;
  params.max_lines = max_lines;
  params.avail_width_kind = avail_width_kind;
  params.avail_height_kind = avail_height_kind;
  params.reserved = 0;
  params.font_size = font_size;
  params.line_height_value = line_height_value;
  params.avail_width_value = avail_width_value;
  params.avail_height_value = avail_height_value;

  prism_text_measure_result_t res;
  memset(&res, 0, sizeof(res));

  int32_t text_len = (text != NULL) ? (int32_t)Moonbit_array_length(text) : 0;
  int32_t fam_len = (font_family != NULL) ? (int32_t)Moonbit_array_length(font_family) : 0;

  int32_t rc = g_host_vtable.measure_text(
      g_host_vtable.user_data,
      session_id,
      (const uint16_t *)text,
      text_len,
      (const uint16_t *)font_family,
      fam_len,
      &params,
      &res);
  if (rc != PRISM_OK) {
    return rc;
  }
  if (res.line_count < 0 || res.shaped_text_id < 0 ||
      !isfinite(res.width) || res.width < 0.0 ||
      !isfinite(res.height) || res.height < 0.0 ||
      !isfinite(res.first_baseline) || res.first_baseline < 0.0 ||
      !isfinite(res.last_baseline) || res.last_baseline < 0.0) {
    return PRISM_ERR_INVALID_VALUE;
  }

  out_ints[0] = res.line_count;
  out_ints[1] = res.shaped_text_id;
  out_doubles[0] = res.width;
  out_doubles[1] = res.height;
  out_doubles[2] = res.first_baseline;
  out_doubles[3] = res.last_baseline;
  return PRISM_OK;
}

void prism_stub_release_layout_text(int32_t session_id, int32_t shaped_text_id) {
  if (!g_has_host_vtable || g_host_vtable.release_layout_text == NULL) {
    return;
  }
  g_host_vtable.release_layout_text(g_host_vtable.user_data, session_id, shaped_text_id);
}

void prism_stub_emit_frame_commit(int32_t session_id, moonbit_bytes_t commit_bytes) {
  if (!g_has_host_vtable || g_host_vtable.on_frame_commit == NULL) {
    return;
  }
  int32_t len = (commit_bytes != NULL) ? (int32_t)Moonbit_array_length(commit_bytes) : 0;
  g_host_vtable.on_frame_commit(
      g_host_vtable.user_data,
      session_id,
      (const uint8_t *)commit_bytes,
      len);
}

int32_t prism_stub_window_measure_text(
    uint64_t window_handle,
    moonbit_string_t text,
    moonbit_string_t font_family,
    int32_t font_weight,
    int32_t font_style_tag,
    int32_t wrap_mode_tag,
    int32_t line_height_kind,
    int32_t max_lines,
    int32_t avail_width_kind,
    int32_t avail_height_kind,
    double font_size,
    double line_height_value,
    double avail_width_value,
    double avail_height_value,
    int32_t *out_ints,
    double *out_doubles) {
  if (!g_has_window_vtable || g_window_vtable.measure_text == NULL) {
    return PRISM_ERR_NO_VTABLE;
  }
  if (out_ints == NULL || out_doubles == NULL) {
    return PRISM_ERR_INVALID_ARG;
  }
  if (Moonbit_array_length(out_ints) < 2 || Moonbit_array_length(out_doubles) < 4) {
    return PRISM_ERR_INVALID_ARG;
  }

  prism_text_measure_params_t params;
  params.font_weight = font_weight;
  params.font_style_tag = font_style_tag;
  params.wrap_mode_tag = wrap_mode_tag;
  params.line_height_kind = line_height_kind;
  params.max_lines = max_lines;
  params.avail_width_kind = avail_width_kind;
  params.avail_height_kind = avail_height_kind;
  params.reserved = 0;
  params.font_size = font_size;
  params.line_height_value = line_height_value;
  params.avail_width_value = avail_width_value;
  params.avail_height_value = avail_height_value;

  prism_text_measure_result_t res;
  memset(&res, 0, sizeof(res));

  int32_t text_len = (text != NULL) ? (int32_t)Moonbit_array_length(text) : 0;
  int32_t fam_len = (font_family != NULL) ? (int32_t)Moonbit_array_length(font_family) : 0;

  int32_t rc = g_window_vtable.measure_text(
      g_window_vtable.user_data,
      window_handle,
      (const uint16_t *)text,
      text_len,
      (const uint16_t *)font_family,
      fam_len,
      &params,
      &res);
  if (rc != PRISM_OK) {
    return rc;
  }
  if (res.line_count < 0 || res.shaped_text_id < 0 ||
      !isfinite(res.width) || res.width < 0.0 ||
      !isfinite(res.height) || res.height < 0.0 ||
      !isfinite(res.first_baseline) || res.first_baseline < 0.0 ||
      !isfinite(res.last_baseline) || res.last_baseline < 0.0) {
    return PRISM_ERR_INVALID_VALUE;
  }

  out_ints[0] = res.line_count;
  out_ints[1] = res.shaped_text_id;
  out_doubles[0] = res.width;
  out_doubles[1] = res.height;
  out_doubles[2] = res.first_baseline;
  out_doubles[3] = res.last_baseline;
  return PRISM_OK;
}

void prism_stub_window_release_layout_text(uint64_t window_handle, int32_t shaped_text_id) {
  if (!g_has_window_vtable || g_window_vtable.release_layout_text == NULL) {
    return;
  }
  g_window_vtable.release_layout_text(
      g_window_vtable.user_data,
      window_handle,
      shaped_text_id);
}

void prism_stub_window_emit_frame_commit(uint64_t window_handle, moonbit_bytes_t commit_bytes) {
  if (!g_has_window_vtable || g_window_vtable.on_frame_commit == NULL) {
    return;
  }
  int32_t len = (commit_bytes != NULL) ? (int32_t)Moonbit_array_length(commit_bytes) : 0;
  g_window_vtable.on_frame_commit(
      g_window_vtable.user_data,
      window_handle,
      (const uint8_t *)commit_bytes,
      len);
}

void prism_stub_window_emit_a11y_update(uint64_t window_handle, moonbit_bytes_t update_bytes) {
  if (!g_has_a11y_vtable || g_a11y_vtable.on_a11y_update == NULL) {
    return;
  }
  int32_t len = (update_bytes != NULL) ? (int32_t)Moonbit_array_length(update_bytes) : 0;
  g_a11y_vtable.on_a11y_update(
      g_a11y_vtable.user_data,
      window_handle,
      (const uint8_t *)update_bytes,
      len);
}

void prism_stub_window_emit_menu_update(uint64_t window_handle, moonbit_bytes_t update_bytes) {
  if (!g_has_shell_vtable || g_shell_vtable.on_menu_update == NULL) {
    return;
  }
  int32_t len = (update_bytes != NULL) ? (int32_t)Moonbit_array_length(update_bytes) : 0;
  g_shell_vtable.on_menu_update(
      g_shell_vtable.user_data,
      window_handle,
      (const uint8_t *)update_bytes,
      len);
}

void prism_stub_window_emit_image_update(uint64_t window_handle, moonbit_bytes_t update_bytes) {
  if (!g_has_image_vtable || g_image_vtable.on_image_update == NULL) {
    return;
  }
  int32_t len = (update_bytes != NULL) ? (int32_t)Moonbit_array_length(update_bytes) : 0;
  g_image_vtable.on_image_update(
      g_image_vtable.user_data,
      window_handle,
      (const uint8_t *)update_bytes,
      len);
}

void prism_stub_window_emit_overlay_frame_commit(
    uint64_t window_handle,
    moonbit_bytes_t commit_bytes) {
  if (!g_has_overlay_vtable || g_overlay_vtable.on_overlay_frame_commit == NULL) {
    return;
  }
  int32_t len = (commit_bytes != NULL) ? (int32_t)Moonbit_array_length(commit_bytes) : 0;
  g_overlay_vtable.on_overlay_frame_commit(
      g_overlay_vtable.user_data,
      window_handle,
      (const uint8_t *)commit_bytes,
      len);
}

void prism_stub_window_emit_native_slot_update(
    uint64_t window_handle,
    moonbit_bytes_t update_bytes) {
  if (!g_has_native_slot_vtable || g_native_slot_vtable.on_native_slot_update == NULL) {
    return;
  }
  int32_t len = (update_bytes != NULL) ? (int32_t)Moonbit_array_length(update_bytes) : 0;
  g_native_slot_vtable.on_native_slot_update(
      g_native_slot_vtable.user_data,
      window_handle,
      (const uint8_t *)update_bytes,
      len);
}

void prism_stub_store_diagnostics(
    int32_t delta_clean,
    int32_t layout_clean,
    int32_t scene_strictly_clean,
    int32_t router_strictly_clean,
    int32_t tracked_scene_shaped_texts,
    int32_t tracked_text_nodes,
    int32_t registered_node_cursors,
    int32_t registered_hooks,
    int32_t disposed,
    int32_t is_window_strictly_clean,
    int32_t is_strictly_clean,
    int32_t focus_clean,
    int32_t registered_editors,
    int32_t a11y_clean,
    int32_t shell_clean) {
  g_last_diag.delta_clean = delta_clean;
  g_last_diag.layout_clean = layout_clean;
  g_last_diag.scene_strictly_clean = scene_strictly_clean;
  g_last_diag.router_strictly_clean = router_strictly_clean;
  g_last_diag.tracked_scene_shaped_texts = tracked_scene_shaped_texts;
  g_last_diag.tracked_text_nodes = tracked_text_nodes;
  g_last_diag.registered_node_cursors = registered_node_cursors;
  g_last_diag.registered_hooks = registered_hooks;
  g_last_diag.disposed = disposed;
  g_last_diag.is_window_strictly_clean = is_window_strictly_clean;
  g_last_diag.is_strictly_clean = is_strictly_clean;
  g_last_diag.focus_clean = focus_clean;
  g_last_diag.registered_editors = registered_editors;
  g_last_diag.a11y_clean = a11y_clean;
  g_last_diag.shell_clean = shell_clean;
  g_has_last_diag = 1;
}

int32_t prism_stub_window_caret_rect(
    uint64_t window_handle,
    int32_t shaped_text_id,
    int32_t utf16_offset,
    double *out_rect_doubles) {
  if (!g_has_interaction_vtable || g_interaction_vtable.caret_rect == NULL) {
    return PRISM_ERR_NO_VTABLE;
  }
  if (out_rect_doubles == NULL || Moonbit_array_length(out_rect_doubles) < 4) {
    return PRISM_ERR_INVALID_ARG;
  }
  int32_t valid = 0;
  prism_rect_t rect;
  memset(&rect, 0, sizeof(rect));
  int32_t rc = g_interaction_vtable.caret_rect(
      g_interaction_vtable.user_data,
      window_handle,
      shaped_text_id,
      utf16_offset,
      &valid,
      &rect);
  if (rc != PRISM_OK) {
    return rc;
  }
  if (!valid) {
    return PRISM_ERR_NOT_AVAILABLE;
  }
  if (!isfinite(rect.x) || !isfinite(rect.y) ||
      !isfinite(rect.width) || !isfinite(rect.height) ||
      rect.width < 0.0 || rect.height < 0.0) {
    return PRISM_ERR_INVALID_VALUE;
  }
  out_rect_doubles[0] = rect.x;
  out_rect_doubles[1] = rect.y;
  out_rect_doubles[2] = rect.width;
  out_rect_doubles[3] = rect.height;
  return PRISM_OK;
}

int32_t prism_stub_window_selection_rects(
    uint64_t window_handle,
    int32_t shaped_text_id,
    int32_t start_utf16,
    int32_t end_utf16,
    double *out_rects_doubles,
    int32_t *out_count) {
  if (!g_has_interaction_vtable || g_interaction_vtable.selection_rects == NULL) {
    return PRISM_ERR_NO_VTABLE;
  }
  if (out_rects_doubles == NULL || out_count == NULL ||
      Moonbit_array_length(out_count) < 1) {
    return PRISM_ERR_INVALID_ARG;
  }
  int32_t max_rects = (int32_t)(Moonbit_array_length(out_rects_doubles) / 4);
  if (max_rects <= 0) {
    return PRISM_ERR_INVALID_ARG;
  }
  prism_rect_t stack_rects[64];
  prism_rect_t *rects = stack_rects;
  if (max_rects > 64) {
    rects = (prism_rect_t *)malloc((size_t)max_rects * sizeof(prism_rect_t));
    if (rects == NULL) {
      return PRISM_ERR_OUT_OF_MEMORY;
    }
  }
  int32_t count = 0;
  int32_t rc = g_interaction_vtable.selection_rects(
      g_interaction_vtable.user_data,
      window_handle,
      shaped_text_id,
      start_utf16,
      end_utf16,
      rects,
      max_rects,
      &count);
  if (rc == PRISM_ERR_BUFFER_TOO_SMALL) {
    out_count[0] = count;
    if (rects != stack_rects) {
      free(rects);
    }
    return PRISM_ERR_BUFFER_TOO_SMALL;
  }
  if (rc != PRISM_OK) {
    if (rects != stack_rects) {
      free(rects);
    }
    return rc;
  }
  if (count < 0 || count > max_rects) {
    if (rects != stack_rects) {
      free(rects);
    }
    return PRISM_ERR_INVALID_VALUE;
  }
  for (int32_t i = 0; i < count; i++) {
    if (!isfinite(rects[i].x) || !isfinite(rects[i].y) ||
        !isfinite(rects[i].width) || !isfinite(rects[i].height) ||
        rects[i].width < 0.0 || rects[i].height < 0.0) {
      if (rects != stack_rects) {
        free(rects);
      }
      return PRISM_ERR_INVALID_VALUE;
    }
    out_rects_doubles[i * 4 + 0] = rects[i].x;
    out_rects_doubles[i * 4 + 1] = rects[i].y;
    out_rects_doubles[i * 4 + 2] = rects[i].width;
    out_rects_doubles[i * 4 + 3] = rects[i].height;
  }
  out_count[0] = count;
  if (rects != stack_rects) {
    free(rects);
  }
  return PRISM_OK;
}

int32_t prism_stub_window_hit_test_point(
    uint64_t window_handle,
    int32_t shaped_text_id,
    double local_x,
    double local_y,
    int32_t *out_ints) {
  if (!g_has_interaction_vtable || g_interaction_vtable.hit_test_point == NULL) {
    return PRISM_ERR_NO_VTABLE;
  }
  if (out_ints == NULL || Moonbit_array_length(out_ints) < 3) {
    return PRISM_ERR_INVALID_ARG;
  }
  if (!isfinite(local_x) || !isfinite(local_y)) {
    return PRISM_ERR_NON_FINITE_FLOAT;
  }
  int32_t valid = 0;
  prism_text_hit_result_t hit;
  memset(&hit, 0, sizeof(hit));
  int32_t rc = g_interaction_vtable.hit_test_point(
      g_interaction_vtable.user_data,
      window_handle,
      shaped_text_id,
      local_x,
      local_y,
      &valid,
      &hit);
  if (rc != PRISM_OK) {
    return rc;
  }
  if (!valid) {
    return PRISM_ERR_NOT_AVAILABLE;
  }
  if (hit.utf16_offset < 0 || hit.line_index < 0 ||
      (hit.affinity != PRISM_TEXT_AFFINITY_LEADING &&
       hit.affinity != PRISM_TEXT_AFFINITY_TRAILING)) {
    return PRISM_ERR_INVALID_VALUE;
  }
  out_ints[0] = hit.utf16_offset;
  out_ints[1] = hit.affinity;
  out_ints[2] = hit.line_index;
  return PRISM_OK;
}

int32_t prism_stub_window_clipboard_write_utf16(
    uint64_t window_handle,
    moonbit_string_t text) {
  if (!g_has_interaction_vtable || g_interaction_vtable.clipboard_write_utf16 == NULL) {
    return PRISM_ERR_NO_VTABLE;
  }
  int32_t len = (text != NULL) ? (int32_t)Moonbit_array_length(text) : 0;
  return g_interaction_vtable.clipboard_write_utf16(
      g_interaction_vtable.user_data,
      window_handle,
      (const uint16_t *)text,
      len);
}

int32_t prism_stub_window_clipboard_read_utf16(
    uint64_t window_handle,
    int32_t *out_units,
    int32_t *out_len) {
  if (!g_has_interaction_vtable || g_interaction_vtable.clipboard_read_utf16 == NULL) {
    return PRISM_ERR_NO_VTABLE;
  }
  if (out_len == NULL || Moonbit_array_length(out_len) < 1) {
    return PRISM_ERR_INVALID_ARG;
  }
  int32_t cap = (out_units != NULL) ? (int32_t)Moonbit_array_length(out_units) : 0;
  uint16_t stack_buf[256];
  uint16_t *buf = stack_buf;
  if (cap > 256) {
    buf = (uint16_t *)malloc((size_t)cap * sizeof(uint16_t));
    if (buf == NULL) {
      return PRISM_ERR_OUT_OF_MEMORY;
    }
  }
  int32_t actual_len = 0;
  int32_t rc = g_interaction_vtable.clipboard_read_utf16(
      g_interaction_vtable.user_data,
      window_handle,
      (cap > 0) ? buf : NULL,
      cap,
      &actual_len);
  if (rc == PRISM_ERR_BUFFER_TOO_SMALL) {
    out_len[0] = actual_len;
    if (buf != stack_buf) {
      free(buf);
    }
    return PRISM_ERR_BUFFER_TOO_SMALL;
  }
  if (rc != PRISM_OK) {
    if (buf != stack_buf) {
      free(buf);
    }
    return rc;
  }
  if (actual_len < 0 || actual_len > cap) {
    if (buf != stack_buf) {
      free(buf);
    }
    return PRISM_ERR_INVALID_VALUE;
  }
  for (int32_t i = 0; i < actual_len; i++) {
    out_units[i] = (int32_t)buf[i];
  }
  out_len[0] = actual_len;
  if (buf != stack_buf) {
    free(buf);
  }
  return PRISM_OK;
}

void prism_stub_store_interaction_state(
    int32_t has_pointer_capture,
    int32_t captured_pointer_id,
    int32_t cursor_kind,
    int32_t has_focused_editor,
    int32_t has_marked_text,
    int32_t marked_start,
    int32_t marked_len,
    int32_t selected_start,
    int32_t selected_len,
    int32_t ime_candidate_valid,
    int32_t trap_depth,
    double rect_x,
    double rect_y,
    double rect_w,
    double rect_h,
    moonbit_string_t focused_key,
    int32_t has_focused_readonly_editor,
    int32_t focused_editor_can_redo) {
  memset(&g_last_interaction, 0, sizeof(g_last_interaction));
  g_last_interaction.has_pointer_capture = has_pointer_capture;
  g_last_interaction.captured_pointer_id = captured_pointer_id;
  g_last_interaction.cursor_kind = cursor_kind;
  g_last_interaction.has_focused_editor = has_focused_editor;
  g_last_interaction.has_marked_text = has_marked_text;
  g_last_interaction.marked_start = marked_start;
  g_last_interaction.marked_len = marked_len;
  g_last_interaction.selected_start = selected_start;
  g_last_interaction.selected_len = selected_len;
  g_last_interaction.ime_candidate_valid = ime_candidate_valid;
  g_last_interaction.trap_depth = trap_depth;
  g_last_interaction.ime_candidate_rect.x = rect_x;
  g_last_interaction.ime_candidate_rect.y = rect_y;
  g_last_interaction.ime_candidate_rect.width = rect_w;
  g_last_interaction.ime_candidate_rect.height = rect_h;
  g_last_interaction.focused_key_utf16_len = copy_mb_string_to_u16_buf(
      focused_key,
      g_last_interaction.focused_key_utf16,
      PRISM_INTERACTION_KEY_MAX_UTF16);
  g_last_interaction.has_focused_readonly_editor = has_focused_readonly_editor;
  g_last_interaction.focused_editor_can_redo = focused_editor_can_redo;
  g_has_last_interaction = 1;
}

void prism_stub_store_ime_rect(
    int32_t valid,
    int32_t actual_start,
    int32_t actual_len,
    double rect_x,
    double rect_y,
    double rect_w,
    double rect_h) {
  memset(&g_last_ime_rect, 0, sizeof(g_last_ime_rect));
  g_last_ime_rect.valid = valid;
  g_last_ime_rect.actual_start = actual_start;
  g_last_ime_rect.actual_len = actual_len;
  g_last_ime_rect.reserved = 0;
  g_last_ime_rect.world_rect.x = rect_x;
  g_last_ime_rect.world_rect.y = rect_y;
  g_last_ime_rect.world_rect.width = rect_w;
  g_last_ime_rect.world_rect.height = rect_h;
  g_has_last_ime_rect = 1;
}

void prism_stub_store_ime_substring(
    int32_t valid,
    int32_t actual_start,
    int32_t actual_len,
    moonbit_string_t text) {
  memset(&g_last_ime_substr, 0, sizeof(g_last_ime_substr));
  g_last_ime_substr.valid = valid;
  g_last_ime_substr.actual_start = actual_start;
  g_last_ime_substr.actual_len = actual_len;
  int32_t len = (valid && text != NULL) ? (int32_t)Moonbit_array_length(text) : 0;
  if (len < 0) {
    len = 0;
  }
  g_last_ime_substr.utf16_len = len;
  if (len > 0) {
    if (len <= PRISM_IME_SUBSTR_INLINE_CAP) {
      memcpy(g_last_ime_substr_inline, (const uint16_t *)text, (size_t)len * sizeof(uint16_t));
    } else {
      if (len > g_last_ime_substr_heap_cap) {
        uint16_t *next = (uint16_t *)malloc((size_t)len * sizeof(uint16_t));
        if (next == NULL) {
          g_last_ime_substr.valid = 0;
          g_last_ime_substr.utf16_len = 0;
          g_has_last_ime_substr = 1;
          return;
        }
        free(g_last_ime_substr_heap);
        g_last_ime_substr_heap = next;
        g_last_ime_substr_heap_cap = len;
      }
      memcpy(g_last_ime_substr_heap, (const uint16_t *)text, (size_t)len * sizeof(uint16_t));
    }
  }
  g_has_last_ime_substr = 1;
}

void prism_stub_store_workspace_snapshot(
    const int32_t *ints,
    const double *doubles,
    moonbit_string_t focused_key,
    moonbit_string_t editor_text,
    moonbit_string_t editor_committed_text,
    moonbit_string_t editor_marked_text,
    moonbit_string_t last_menu_action,
    moonbit_string_t last_drop_zone) {
  memset(&g_last_workspace_snap, 0, sizeof(g_last_workspace_snap));
  if (ints == NULL || doubles == NULL ||
      Moonbit_array_length(ints) < 28 ||
      Moonbit_array_length(doubles) < 3) {
    g_has_last_workspace_snap = 0;
    return;
  }
  g_last_workspace_snap.valid = ints[0];
  g_last_workspace_snap.tree_visible_count = ints[1];
  g_last_workspace_snap.tree_mounted_count = ints[2];
  g_last_workspace_snap.table_item_count = ints[3];
  g_last_workspace_snap.table_mounted_count = ints[4];
  g_last_workspace_snap.table_pinned_count = ints[5];
  g_last_workspace_snap.active_row_key = ints[6];
  g_last_workspace_snap.active_row_index = ints[7];
  g_last_workspace_snap.active_row_mount_count = ints[8];
  g_last_workspace_snap.editor_sel_start = ints[9];
  g_last_workspace_snap.editor_sel_end = ints[10];
  g_last_workspace_snap.editor_has_marked = ints[11];
  g_last_workspace_snap.editor_visible_ime_underlines = ints[12];
  g_last_workspace_snap.editor_caret_visible = ints[13];
  g_last_workspace_snap.modal_open = ints[14];
  g_last_workspace_snap.modal_confirm_count = ints[15];
  g_last_workspace_snap.context_menu_open = ints[16];
  g_last_workspace_snap.cursor_kind = ints[17];
  g_last_workspace_snap.active_scopes = ints[18];
  g_last_workspace_snap.active_layout_nodes = ints[19];
  g_last_workspace_snap.active_scene_nodes = ints[20];
  g_last_workspace_snap.active_shaped_texts = ints[21];
  g_last_workspace_snap.app_menu_command_count = ints[22];
  g_last_workspace_snap.last_app_menu_command_id = ints[23];
  g_last_workspace_snap.menu_can_save = ints[24];
  g_last_workspace_snap.menu_auto_save_checked = ints[25];
  g_last_workspace_snap.menu_rebuild_count = ints[26];
  g_last_workspace_snap.drop_count = ints[27];
  g_last_workspace_snap.split_first_size = doubles[0];
  g_last_workspace_snap.table_scroll_y = doubles[1];
  g_last_workspace_snap.drop_dock_scroll_y = doubles[2];
  g_last_workspace_snap.focused_key_utf16_len = copy_mb_string_to_u16_buf(
      focused_key,
      g_last_workspace_snap.focused_key_utf16,
      PRISM_WORKSPACE_KEY_MAX_UTF16);
  g_last_workspace_snap.editor_text_utf16_len = copy_mb_string_to_u16_buf(
      editor_text,
      g_last_workspace_snap.editor_text_utf16,
      PRISM_WORKSPACE_TEXT_MAX_UTF16);
  g_last_workspace_snap.editor_committed_utf16_len = copy_mb_string_to_u16_buf(
      editor_committed_text,
      g_last_workspace_snap.editor_committed_utf16,
      PRISM_WORKSPACE_TEXT_MAX_UTF16);
  g_last_workspace_snap.editor_marked_utf16_len = copy_mb_string_to_u16_buf(
      editor_marked_text,
      g_last_workspace_snap.editor_marked_utf16,
      PRISM_WORKSPACE_TEXT_MAX_UTF16);
  g_last_workspace_snap.last_menu_action_utf16_len = copy_mb_string_to_u16_buf(
      last_menu_action,
      g_last_workspace_snap.last_menu_action_utf16,
      PRISM_WORKSPACE_KEY_MAX_UTF16);
  g_last_workspace_snap.last_drop_zone_utf16_len = copy_mb_string_to_u16_buf(
      last_drop_zone,
      g_last_workspace_snap.last_drop_zone_utf16,
      PRISM_WORKSPACE_KEY_MAX_UTF16);
  g_last_workspace_snap.reserved = 0;
  g_last_workspace_snap.reserved2 = 0;
  g_has_last_workspace_snap = 1;
}

void prism_stub_store_drag_feedback(
    int32_t drag_active,
    int32_t drop_effect,
    int32_t active_target_id,
    int32_t last_drop_accepted,
    int32_t last_drop_effect,
    int32_t last_drop_target_id,
    int32_t dropped_path_count,
    moonbit_string_t dropped_text) {
  memset(&g_last_drag_feedback, 0, sizeof(g_last_drag_feedback));
  clear_last_dropped_paths();
  g_last_drag_feedback.drag_active = drag_active;
  g_last_drag_feedback.drop_effect = drop_effect;
  g_last_drag_feedback.active_target_id = active_target_id;
  g_last_drag_feedback.last_drop_accepted = last_drop_accepted;
  g_last_drag_feedback.last_drop_effect = last_drop_effect;
  g_last_drag_feedback.last_drop_target_id = last_drop_target_id;
  g_last_drag_feedback.dropped_path_count = dropped_path_count;
  g_last_drag_feedback.dropped_text_utf16_len = copy_mb_string_to_u16_buf(
      dropped_text,
      g_last_drag_feedback.dropped_text_utf16,
      PRISM_DRAG_TEXT_MAX_UTF16);
  g_has_last_drag_feedback = 1;
}

void prism_stub_append_dropped_path(moonbit_string_t path) {
  if (g_last_dropped_path_count >= g_last_dropped_path_cap) {
    int32_t next_cap = (g_last_dropped_path_cap == 0) ? 8 : (g_last_dropped_path_cap * 2);
    prism_stored_u16_path_t *next = (prism_stored_u16_path_t *)realloc(
        g_last_dropped_paths,
        (size_t)next_cap * sizeof(prism_stored_u16_path_t));
    if (next == NULL) {
      return;
    }
    g_last_dropped_paths = next;
    g_last_dropped_path_cap = next_cap;
  }
  int32_t len = (path != NULL) ? (int32_t)Moonbit_array_length(path) : 0;
  if (len < 0) {
    len = 0;
  }
  uint16_t *buf = NULL;
  if (len > 0) {
    buf = (uint16_t *)malloc((size_t)len * sizeof(uint16_t));
    if (buf == NULL) {
      return;
    }
    memcpy(buf, (const uint16_t *)path, (size_t)len * sizeof(uint16_t));
  }
  g_last_dropped_paths[g_last_dropped_path_count].units = buf;
  g_last_dropped_paths[g_last_dropped_path_count].len = len;
  g_last_dropped_path_count += 1;
}

void prism_stub_store_frame_stats(
    int32_t frame_seq,
    int32_t layout_patches,
    int32_t layout_upserts,
    int32_t layout_removes,
    int32_t layout_visited_nodes,
    int32_t layout_cache_hits,
    int32_t text_measure_calls,
    int32_t scene_recomputed_nodes,
    int32_t damage_rect_count,
    int32_t op_count,
    int32_t is_noop,
    int32_t has_damage,
    int32_t has_ops,
    int32_t scene_acquired_count,
    int32_t scene_retired_count,
    int32_t cursor_kind,
    int32_t commit_bytes,
    double damage_area) {
  g_last_stats.frame_seq = frame_seq;
  g_last_stats.layout_patches = layout_patches;
  g_last_stats.layout_upserts = layout_upserts;
  g_last_stats.layout_removes = layout_removes;
  g_last_stats.layout_visited_nodes = layout_visited_nodes;
  g_last_stats.layout_cache_hits = layout_cache_hits;
  g_last_stats.text_measure_calls = text_measure_calls;
  g_last_stats.scene_recomputed_nodes = scene_recomputed_nodes;
  g_last_stats.damage_rect_count = damage_rect_count;
  g_last_stats.op_count = op_count;
  g_last_stats.is_noop = is_noop;
  g_last_stats.has_damage = has_damage;
  g_last_stats.has_ops = has_ops;
  g_last_stats.scene_acquired_count = scene_acquired_count;
  g_last_stats.scene_retired_count = scene_retired_count;
  g_last_stats.cursor_kind = cursor_kind;
  g_last_stats.commit_bytes = commit_bytes;
  g_last_stats.reserved = 0;
  g_last_stats.damage_area = damage_area;
  g_has_last_stats = 1;
}

void prism_stub_store_initial_window_config(
    int32_t has_config,
    int32_t platform_tag,
    int32_t window_mode,
    int32_t appearance,
    int32_t vsync_coalescing,
    int32_t caret_blink_ms,
    double width,
    double height,
    double scale_factor,
    double min_width,
    double min_height,
    double max_width,
    double max_height,
    moonbit_string_t title) {
  memset(&g_last_initial_window_config, 0, sizeof(g_last_initial_window_config));
  if (!has_config) {
    g_has_last_initial_window_config = 1;
    return;
  }
  g_last_initial_window_config.has_config = 1;
  g_last_initial_window_config.platform_tag = platform_tag;
  g_last_initial_window_config.window_mode = window_mode;
  g_last_initial_window_config.appearance = appearance;
  g_last_initial_window_config.vsync_coalescing = vsync_coalescing ? 1 : 0;
  g_last_initial_window_config.caret_blink_ms = caret_blink_ms;
  g_last_initial_window_config.width = width;
  g_last_initial_window_config.height = height;
  g_last_initial_window_config.scale_factor = scale_factor;
  g_last_initial_window_config.min_width = min_width;
  g_last_initial_window_config.min_height = min_height;
  g_last_initial_window_config.max_width = max_width;
  g_last_initial_window_config.max_height = max_height;
  g_last_initial_window_config.title_utf16_len = copy_mb_string_to_u16_buf_no_split_surrogate(
      title,
      g_last_initial_window_config.title_utf16,
      PRISM_INITIAL_WINDOW_TITLE_MAX_UTF16);
  g_last_initial_window_config.title_utf8_len = encode_utf16_to_utf8_buf(
      g_last_initial_window_config.title_utf16,
      g_last_initial_window_config.title_utf16_len,
      g_last_initial_window_config.title_utf8,
      PRISM_INITIAL_WINDOW_TITLE_MAX_UTF8);
  g_has_last_initial_window_config = 1;
}

/* Unit-test helper inside spine_native to inspect UTF-16 code units across #borrow */
int32_t prism_stub_inspect_utf16(moonbit_string_t text, int32_t *out_units, int32_t cap) {
  if (text == NULL) {
    return 0;
  }
  int32_t len = (int32_t)Moonbit_array_length(text);
  int32_t out_cap = (out_units != NULL) ? (int32_t)Moonbit_array_length(out_units) : 0;
  if (cap < out_cap) {
    out_cap = cap;
  }
  int32_t n = (len < out_cap) ? len : out_cap;
  for (int32_t i = 0; i < n; i++) {
    out_units[i] = (int32_t)text[i];
  }
  return len;
}
