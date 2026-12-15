#include "spine_abi.h"

#include <math.h>
#include <stdint.h>
#include <string.h>

#include "moonbit.h"

static prism_host_vtable_t g_host_vtable;
static int32_t g_has_host_vtable = 0;

static prism_window_host_vtable_t g_window_vtable;
static int32_t g_has_window_vtable = 0;
static int32_t g_last_window_error = PRISM_OK;

static prism_session_diagnostics_t g_last_diag;
static int32_t g_has_last_diag = 0;

static prism_frame_stats_t g_last_stats;
static int32_t g_has_last_stats = 0;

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

/* MoonBit-called C stubs (all reference arguments are #borrow in MoonBit). */

int32_t prism_stub_has_host_vtable(void) {
  return g_has_host_vtable;
}

int32_t prism_stub_has_window_vtable(void) {
  return g_has_window_vtable;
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
    int32_t is_strictly_clean) {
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
  g_has_last_diag = 1;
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
