#!/usr/bin/env bash
set -euo pipefail

export PATH="$HOME/.moon/bin:$PATH"
if ! command -v node >/dev/null 2>&1 && [[ -d "$HOME/.nvm/versions/node" ]]; then
  LATEST_NODE_DIR="$(find "$HOME/.nvm/versions/node" -mindepth 1 -maxdepth 1 -type d | sort -V | tail -n 1)"
  if [[ -n "$LATEST_NODE_DIR" ]]; then
    export PATH="$LATEST_NODE_DIR/bin:$PATH"
  fi
fi

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
HOST_OS="$(uname -s 2>/dev/null || echo unknown)"

resolve_dep_dir() {
  local name="$1"
  local current_val="$2"
  if [[ -n "$current_val" ]]; then
    printf '%s' "$current_val"
    return 0
  fi
  if [[ -d "$ROOT_DIR/.deps/$name" && -f "$ROOT_DIR/.deps/$name/moon.mod" ]]; then
    (cd "$ROOT_DIR/.deps/$name" && pwd -P)
    return 0
  fi
  for cand in \
    "$ROOT_DIR/../$name" \
    "$ROOT_DIR/../$name/main" \
    "$ROOT_DIR/../../$name" \
    "$ROOT_DIR/../../$name/main"; do
    if [[ -f "$cand/moon.mod" ]]; then
      (cd "$cand" && pwd -P)
      return 0
    fi
  done
  printf ''
}

DELTA_DIR="$(resolve_dep_dir delta "${DELTA_DIR:-}")"
LAYOUT_DIR="$(resolve_dep_dir layout "${LAYOUT_DIR:-}")"
LOCUS_DIR="$(resolve_dep_dir locus "${LOCUS_DIR:-}")"
export DELTA_DIR LAYOUT_DIR LOCUS_DIR

CLONE_DIR="${PRISM_VERIFY_CLONE_DIR:-$ROOT_DIR/_build/clean-clone-verify}"
cleanup() {
  if [[ -n "${CLONE_DIR:-}" && -d "$CLONE_DIR" ]]; then
    rm -rf "$CLONE_DIR"
  fi
}
trap cleanup EXIT

rm -rf "$CLONE_DIR"
mkdir -p "$(dirname "$CLONE_DIR")"

echo "==> [clean-clone 1/6] Creating isolated clean clone at $CLONE_DIR (HEAD=$(git -C "$ROOT_DIR" rev-parse --short HEAD))..."
git clone --quiet --no-hardlinks "$ROOT_DIR" "$CLONE_DIR"
cd "$CLONE_DIR"

if [[ -n "$(git status --porcelain)" ]]; then
  echo "error: clean clone is not clean immediately after git clone" >&2
  git status --short >&2
  exit 1
fi

echo "==> [clean-clone 2/6] Running README quick-start gates (ensure-deps.sh, check-docs.sh, check-rc-cleanup.sh, ci.sh)..."
bash scripts/ensure-deps.sh
bash scripts/check-docs.sh
bash scripts/check-rc-cleanup.sh --self-test
bash scripts/check-rc-cleanup.sh
bash scripts/ci.sh

echo "==> [clean-clone 3/6] Swapping src/spine_native/app_entry.mbt with standalone custom business root..."
cat >src/spine_native/app_entry.mbt <<'MBT_EOF'
///|
/// Replaced custom business root for clean-clone verification (R4 / N-04).
fn custom_app_root(ctx : @app.ViewCtx) -> Unit {
  let clicks = ctx.atom(0)
  @app.box(ctx)
  ..style(
    @layout.flex_column()
    .with_size(@layout.px(400.0), @layout.px(240.0))
    .with_padding(@layout.edges_uniform(16.0))
    .with_gap(@layout.lp_px(12.0), @layout.lp_px(12.0)),
  )
  ..children(c => {
    @app.static_text(c, "PRISM_CUSTOM_ROOT_CLEAN_CLONE_MARKER")
    ..style(@layout.block_style().with_height(@layout.px(24.0)))
    .mount()
    @app.text(c, () => "CustomClicks=" + clicks.get().to_string())
    ..style(@layout.block_style().with_height(@layout.px(24.0)))
    .mount()
    @app.button(c, () => "Run Custom Action")
    ..style(
      @layout.block_style().with_size(@layout.px(180.0), @layout.px(40.0)),
    )
    ..on_click(() => clicks.set(clicks.peek() + 1))
    .mount()
    c.mount_dynamic(() => clicks.get() > 0, badge => {
      @app.button(badge, () => "ACTIVATED_BADGE")
      ..style(
        @layout.block_style().with_size(@layout.px(180.0), @layout.px(40.0)),
      )
      .mount()
    })
  })
  .mount()
}
MBT_EOF

echo "==> [clean-clone 4/6] Building release native archive and auditing symbol table..."
CUSTOM_OUT="$CLONE_DIR/_build/clean-clone-custom"
mkdir -p "$CUSTOM_OUT"
BUILD_JSON="$CUSTOM_OUT/spine_native_release.json"
moon build --target native --release --output-json ./src/spine_native >"$BUILD_JSON"

ARCHIVE_PATH="$(node -e '
  const fs = require("fs");
  const lines = fs.readFileSync(process.argv[1], "utf8").split(/\r?\n/);
  const artifacts = [];
  for (const line of lines) {
    const t = line.trim();
    if (!t.startsWith("{")) continue;
    try {
      const obj = JSON.parse(t);
      if (obj.$message_type === "artifact" && obj.target_backend === "native" && typeof obj.path === "string") {
        artifacts.push(obj.path);
      }
    } catch (_) {}
  }
  if (artifacts.length !== 1) {
    console.error("expected exactly 1 native archive, got " + artifacts.length);
    process.exit(1);
  }
  process.stdout.write(artifacts[0]);
' "$BUILD_JSON")"

if [[ -z "$ARCHIVE_PATH" || ! -s "$ARCHIVE_PATH" ]]; then
  echo "error: release native archive missing or empty: $ARCHIVE_PATH" >&2
  exit 1
fi

NM_OUT="$CUSTOM_OUT/release_nm.txt"
nm -g "$ARCHIVE_PATH" >"$NM_OUT"

AUDIT_JS="$CUSTOM_OUT/audit_symbols.mjs"
cat >"$AUDIT_JS" <<'NODE_EOF'
import fs from "node:fs";

const mbtSrc = fs.readFileSync(process.argv[2], "utf8");
const nmOut = fs.readFileSync(process.argv[3], "utf8");

const defined = new Set();
let moonbitInitCount = 0;
for (const line of nmOut.split(/\r?\n/)) {
  const m = line.match(/^[0-9a-fA-F]+\s+[Tt]\s+_?([A-Za-z0-9_]+)$/);
  if (!m) continue;
  const sym = m[1];
  defined.add(sym);
  if (sym === "moonbit_init") {
    moonbitInitCount++;
  }
}

if (moonbitInitCount !== 1) {
  console.error(`error: expected exactly 1 defined moonbit_init symbol, got ${moonbitInitCount}`);
  process.exit(1);
}

const exported = [];
const exportRe = /#export_name\("([^"]+)"\)/g;
let em;
while ((em = exportRe.exec(mbtSrc)) !== null) {
  exported.push(em[1]);
}
if (exported.length === 0) {
  console.error("error: no #export_name declarations found in src/spine_native/spine_native.mbt");
  process.exit(1);
}

const missing = exported.filter((sym) => !defined.has(sym));
if (missing.length > 0) {
  console.error(`error: missing exported symbols in release archive: ${missing.join(", ")}`);
  process.exit(1);
}
if (!exported.includes("prism_window_create_app")) {
  console.error("error: prism_window_create_app missing from #export_name declarations");
  process.exit(1);
}

process.stdout.write(`moonbit_init=${moonbitInitCount} exported=${exported.length}/${exported.length}`);
NODE_EOF

SYMBOL_SUMMARY="$(node "$AUDIT_JS" "$CLONE_DIR/src/spine_native/spine_native.mbt" "$NM_OUT")"
echo "==> [clean-clone 4/6] Symbol audit OK: $SYMBOL_SUMMARY ($ARCHIVE_PATH)"

MOON_BIN="$(command -v moon)"
MOON_INCLUDE="$(cd "$(dirname "$MOON_BIN")/.." && pwd)/include"

CC_BIN=""
for cand in clang gcc cc; do
  if command -v "$cand" >/dev/null 2>&1; then
    CC_BIN="$cand"
    break
  fi
done
if [[ -z "$CC_BIN" ]]; then
  echo "error: C11 compiler required for custom root roundtrip verification" >&2
  exit 1
fi

echo "==> [clean-clone 5/6] Compiling & running C11 custom-root roundtrip verification (prism_window_create_app + PRISM_APP_KIND_CUSTOM + built-in isolation)..."
C11_DRIVER="$CUSTOM_OUT/verify_custom_c11.c"
cat >"$C11_DRIVER" <<'C_EOF'
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

#include "prism_spine_bridge.h"
#include "prism_text_pool.h"
#include "prism_wire.h"
#include "spine_abi.h"

typedef struct custom_c11_state {
  prism_text_pool_t pool;
  int32_t last_frame_seq;
  int32_t saw_marker;
  int32_t saw_clicks_0;
  int32_t saw_clicks_1;
  int32_t saw_action_btn;
  int32_t saw_badge;
  int32_t saw_counter_0;
} custom_c11_state_t;

static int utf16_equals_ascii(const uint16_t *u, int32_t len, const char *ascii) {
  size_t alen = strlen(ascii);
  if ((size_t)len != alen) return 0;
  for (size_t i = 0; i < alen; i++) {
    if (u[i] != (uint16_t)(unsigned char)ascii[i]) return 0;
  }
  return 1;
}

static void free_dummy_payload(void *destroy_ctx, int32_t shaped_text_id, void *native_obj) {
  (void)destroy_ctx;
  (void)shaped_text_id;
  free(native_obj);
}

static int32_t on_measure(
    void *user_data,
    uint64_t window_handle,
    const uint16_t *text_utf16,
    int32_t text_utf16_len,
    const uint16_t *font_family_utf16,
    int32_t font_family_utf16_len,
    const prism_text_measure_params_t *params,
    prism_text_measure_result_t *out_result) {
  (void)window_handle;
  (void)font_family_utf16;
  (void)font_family_utf16_len;
  custom_c11_state_t *st = (custom_c11_state_t *)user_data;
  if (utf16_equals_ascii(text_utf16, text_utf16_len, "PRISM_CUSTOM_ROOT_CLEAN_CLONE_MARKER")) {
    st->saw_marker = 1;
  } else if (utf16_equals_ascii(text_utf16, text_utf16_len, "CustomClicks=0")) {
    st->saw_clicks_0 = 1;
  } else if (utf16_equals_ascii(text_utf16, text_utf16_len, "CustomClicks=1")) {
    st->saw_clicks_1 = 1;
  } else if (utf16_equals_ascii(text_utf16, text_utf16_len, "Run Custom Action")) {
    st->saw_action_btn = 1;
  } else if (utf16_equals_ascii(text_utf16, text_utf16_len, "ACTIVATED_BADGE")) {
    st->saw_badge = 1;
  } else if (utf16_equals_ascii(text_utf16, text_utf16_len, "Count: 0")) {
    st->saw_counter_0 = 1;
  }
  int32_t *payload = (int32_t *)malloc(sizeof(int32_t));
  if (!payload) return PRISM_ERR_OUT_OF_MEMORY;
  *payload = text_utf16_len;
  int32_t id = prism_text_pool_alloc(&st->pool, payload);
  if (id <= 0) {
    free(payload);
    return id < 0 ? id : PRISM_ERR_INVALID_SHAPED_TEXT_ID;
  }
  double fs = params->font_size > 0.0 ? params->font_size : 14.0;
  out_result->line_count = 1;
  out_result->shaped_text_id = id;
  out_result->width = (double)(text_utf16_len > 0 ? text_utf16_len : 1) * (fs * 0.6);
  out_result->height = fs * 1.4;
  out_result->first_baseline = fs;
  out_result->last_baseline = fs;
  return PRISM_OK;
}

static void on_release(void *user_data, uint64_t window_handle, int32_t shaped_text_id) {
  (void)window_handle;
  custom_c11_state_t *st = (custom_c11_state_t *)user_data;
  prism_text_pool_release_layout(&st->pool, shaped_text_id);
}

static void on_commit(
    void *user_data,
    uint64_t window_handle,
    const uint8_t *commit_bytes,
    int32_t commit_len) {
  (void)window_handle;
  custom_c11_state_t *st = (custom_c11_state_t *)user_data;
  prism_frame_commit_view_t view;
  if (prism_decode_frame_commit(commit_bytes, (size_t)commit_len, &view, NULL) != PRISM_OK) {
    fprintf(stderr, "C11 custom root: FrameCommit decode failed\n");
    exit(1);
  }
  st->last_frame_seq = view.frame_seq;
  if (prism_text_pool_apply_commit(&st->pool, &view, NULL, NULL) != PRISM_OK) {
    fprintf(stderr, "C11 custom root: text_pool_apply_commit failed\n");
    exit(1);
  }
}

static void must(int cond, const char *msg) {
  if (!cond) {
    fprintf(stderr, "FAIL: %s\n", msg);
    exit(1);
  }
}

int main(void) {
  prism_bridge_runtime_init();
  must(prism_bridge_window_router_init() == PRISM_OK, "router init");

  custom_c11_state_t st_app;
  memset(&st_app, 0, sizeof(st_app));
  prism_text_pool_init(&st_app.pool, 1, free_dummy_payload, NULL);
  prism_window_callbacks_t cb_app = {&st_app, on_measure, on_release, on_commit};

  uint64_t h_app = PRISM_INVALID_WINDOW_HANDLE;
  must(prism_bridge_window_create_app(400.0, 240.0, 1.0, &cb_app, &h_app) == PRISM_OK,
       "create_app");
  must(prism_bridge_window_render_frame(h_app) == PRISM_OK, "render frame 0");
  must(prism_bridge_window_ack_frame(h_app, st_app.last_frame_seq) == PRISM_OK, "ack frame 0");
  must(st_app.saw_marker == 1, "saw PRISM_CUSTOM_ROOT_CLEAN_CLONE_MARKER");
  must(st_app.saw_clicks_0 == 1, "saw CustomClicks=0");
  must(st_app.saw_action_btn == 1, "saw Run Custom Action");
  must(st_app.saw_badge == 0, "ACTIVATED_BADGE not mounted before click");

  /* Click button at (16..196, 88..128) -> center (80, 108). */
  prism_host_event_t ev_down =
      prism_event_pointer_down(1, 80.0, 108.0, PRISM_MOUSE_BUTTON_LEFT, 1, 0);
  must(prism_bridge_window_dispatch_event(h_app, &ev_down) == PRISM_OK, "dispatch pointer down");
  must(prism_bridge_window_ack_frame(h_app, st_app.last_frame_seq) == PRISM_OK, "ack down");

  prism_host_event_t ev_up =
      prism_event_pointer_up(1, 80.0, 108.0, PRISM_MOUSE_BUTTON_LEFT, 1, 0);
  must(prism_bridge_window_dispatch_event(h_app, &ev_up) == PRISM_OK, "dispatch pointer up");
  must(prism_bridge_window_ack_frame(h_app, st_app.last_frame_seq) == PRISM_OK, "ack up");
  must(st_app.saw_clicks_1 == 1, "saw CustomClicks=1 after click");
  must(st_app.saw_badge == 1, "saw ACTIVATED_BADGE after click");

  /* Also verify PRISM_APP_KIND_CUSTOM mounts the exact same replaced root. */
  custom_c11_state_t st_custom;
  memset(&st_custom, 0, sizeof(st_custom));
  prism_text_pool_init(&st_custom.pool, 1, free_dummy_payload, NULL);
  prism_window_callbacks_t cb_custom = {&st_custom, on_measure, on_release, on_commit};
  uint64_t h_custom = PRISM_INVALID_WINDOW_HANDLE;
  must(prism_bridge_window_create(PRISM_APP_KIND_CUSTOM, 400.0, 240.0, 1.0, &cb_custom, &h_custom) ==
           PRISM_OK,
       "create PRISM_APP_KIND_CUSTOM");
  must(prism_bridge_window_render_frame(h_custom) == PRISM_OK, "render custom kind");
  must(prism_bridge_window_ack_frame(h_custom, st_custom.last_frame_seq) == PRISM_OK, "ack custom");
  must(st_custom.saw_marker == 1 && st_custom.saw_clicks_0 == 1, "PRISM_APP_KIND_CUSTOM marker");

  /* Verify built-in PRISM_APP_KIND_COUNTER (0) remains completely isolated & functional. */
  custom_c11_state_t st_builtin;
  memset(&st_builtin, 0, sizeof(st_builtin));
  prism_text_pool_init(&st_builtin.pool, 1, free_dummy_payload, NULL);
  prism_window_callbacks_t cb_builtin = {&st_builtin, on_measure, on_release, on_commit};
  uint64_t h_builtin = PRISM_INVALID_WINDOW_HANDLE;
  must(prism_bridge_window_create(PRISM_APP_KIND_COUNTER, 400.0, 240.0, 1.0, &cb_builtin,
                                  &h_builtin) == PRISM_OK,
       "create built-in counter");
  must(prism_bridge_window_render_frame(h_builtin) == PRISM_OK, "render built-in counter");
  must(prism_bridge_window_ack_frame(h_builtin, st_builtin.last_frame_seq) == PRISM_OK,
       "ack built-in");
  must(st_builtin.saw_counter_0 == 1 && st_builtin.saw_marker == 0,
       "built-in counter root unaffected by custom root swap");

  must(prism_bridge_window_destroy(h_app) == PRISM_OK, "destroy h_app");
  must(prism_bridge_window_destroy(h_custom) == PRISM_OK, "destroy h_custom");
  must(prism_bridge_window_destroy(h_builtin) == PRISM_OK, "destroy h_builtin");

  must(st_app.pool.active_count == 0 && st_app.pool.violation_count == 0, "st_app pool clean");
  must(st_custom.pool.active_count == 0 && st_custom.pool.violation_count == 0,
       "st_custom pool clean");
  must(st_builtin.pool.active_count == 0 && st_builtin.pool.violation_count == 0,
       "st_builtin pool clean");
  must(prism_text_pool_deinit(&st_app.pool) == 0, "st_app deinit leaked == 0");
  must(prism_text_pool_deinit(&st_custom.pool) == 0, "st_custom deinit leaked == 0");
  must(prism_text_pool_deinit(&st_builtin.pool) == 0, "st_builtin deinit leaked == 0");

  prism_bridge_rc_stats_t rc_stats = prism_bridge_get_rc_stats();
  must(rc_stats.moonbit_init_calls == 1, "moonbit_init_calls == 1");
  must(rc_stats.live_bytes_count == 0, "bytes_rc balanced");
  must(prism_bridge_window_active_count() == 0, "active windows == 0");
  must(prism_bridge_runtime_is_clean() == 1, "runtime_clean == 1");

  printf("CUSTOM_ROOT_C11_PASS marker=1 clicks=0->1 badge=1 builtin_isolated=1 bytes_rc=%lld/%lld runtime_clean=1\n",
         (long long)rc_stats.bytes_alloc_count,
         (long long)rc_stats.bytes_decref_count);
  return 0;
}
C_EOF

LINK_LIBS=(-lm)
if [[ "$HOST_OS" == "Linux" ]]; then
  LINK_LIBS+=(-lpthread -ldl)
fi

"$CC_BIN" -std=c11 -Wall -Wextra -Werror -fwrapv -fno-strict-aliasing -ffp-contract=off \
  -I"$MOON_INCLUDE" -I"$CLONE_DIR/platforms/shared" -I"$CLONE_DIR/src/spine_native" \
  "$CLONE_DIR/platforms/shared/prism_wire.c" \
  "$CLONE_DIR/platforms/shared/prism_a11y_tree.c" \
  "$CLONE_DIR/platforms/shared/prism_menu_tree.c" \
  "$CLONE_DIR/platforms/shared/prism_text_pool.c" \
  "$CLONE_DIR/platforms/shared/prism_image_pool.c" \
  "$CLONE_DIR/platforms/shared/prism_spine_bridge.c" \
  "$C11_DRIVER" \
  "$ARCHIVE_PATH" \
  "${LINK_LIBS[@]}" \
  -o "$CUSTOM_OUT/verify_custom_c11"

C11_LOG="$CUSTOM_OUT/verify_custom_c11.log"
"$CUSTOM_OUT/verify_custom_c11" | tee "$C11_LOG"
grep -Fq "CUSTOM_ROOT_C11_PASS" "$C11_LOG"

MACOS_RESULT="skipped(non-Darwin)"
if [[ "$HOST_OS" == "Darwin" ]]; then
  echo "==> [clean-clone 6/6] Compiling & running macOS native host custom-root launch, click & pixel readback verification..."
  MACOS_DRIVER="$CUSTOM_OUT/verify_custom_macos.m"
  cat >"$MACOS_DRIVER" <<'OBJC_EOF'
#import <Cocoa/Cocoa.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

#include "prism_macos_host.h"
#include "prism_spine_bridge.h"

static void must(int cond, const char *msg) {
  if (!cond) {
    fprintf(stderr, "FAIL: %s\n", msg);
    exit(1);
  }
}

int main(void) {
  @autoreleasepool {
    prism_macos_host_config_t cfg = prism_macos_host_default_config(PRISM_APP_KIND_CUSTOM);
    cfg.logical_width = 400.0;
    cfg.logical_height = 240.0;
    cfg.scale_factor = 1.0;
    cfg.bg_r = 255;
    cfg.bg_g = 255;
    cfg.bg_b = 255;
    cfg.bg_a = 255;

    prism_macos_host_t *host = prism_macos_host_create(&cfg);
    must(host != NULL, "prism_macos_host_create(PRISM_APP_KIND_CUSTOM)");
    must(prism_macos_host_render_frame(host) == PRISM_OK, "render frame 0");

    must(prism_macos_host_find_drawn_text_id_ascii(host, "PRISM_CUSTOM_ROOT_CLEAN_CLONE_MARKER") > 0,
         "macOS Frame 0 drew PRISM_CUSTOM_ROOT_CLEAN_CLONE_MARKER");
    must(prism_macos_host_find_drawn_text_id_ascii(host, "CustomClicks=0") > 0,
         "macOS Frame 0 drew CustomClicks=0");
    must(prism_macos_host_find_drawn_text_id_ascii(host, "Run Custom Action") > 0,
         "macOS Frame 0 drew Run Custom Action");
    must(prism_macos_host_find_drawn_text_id_ascii(host, "ACTIVATED_BADGE") <= 0,
         "macOS Frame 0 has no ACTIVATED_BADGE before click");

    int32_t pw = 0, ph = 0;
    prism_macos_host_get_physical_size(host, &pw, &ph);
    must(pw == 400 && ph == 240, "physical size 400x240");
    size_t nbytes = (size_t)pw * (size_t)ph * 4U;
    uint8_t *before = (uint8_t *)malloc(nbytes);
    uint8_t *after = (uint8_t *)malloc(nbytes);
    must(before != NULL && after != NULL, "alloc pixel buffers");
    must(prism_macos_host_read_pixels(host, before, nbytes) == PRISM_OK, "read_pixels before");

    /* Badge target area center (80, 160) must be opaque white before click. */
    size_t badge_idx = ((size_t)160 * (size_t)pw + (size_t)80) * 4U;
    must(before[badge_idx + 0] == 255 && before[badge_idx + 1] == 255 &&
             before[badge_idx + 2] == 255,
         "badge region is white before click");

    /* Dispatch genuine AppKit mouse click on "Run Custom Action" button at (80, 108). */
    must(prism_macos_host_send_ns_mouse_down(host, 80.0, 108.0, PRISM_MOUSE_BUTTON_LEFT, 1, 0) ==
             PRISM_OK,
         "send_ns_mouse_down");
    must(prism_macos_host_send_ns_mouse_up(host, 80.0, 108.0, PRISM_MOUSE_BUTTON_LEFT, 1, 0) ==
             PRISM_OK,
         "send_ns_mouse_up");

    must(prism_macos_host_find_drawn_text_id_ascii(host, "CustomClicks=1") > 0,
         "macOS Frame 1 drew CustomClicks=1");
    must(prism_macos_host_find_drawn_text_id_ascii(host, "ACTIVATED_BADGE") > 0,
         "macOS Frame 1 drew ACTIVATED_BADGE");

    must(prism_macos_host_read_pixels(host, after, nbytes) == PRISM_OK, "read_pixels after");
    must(!(after[badge_idx + 0] == 255 && after[badge_idx + 1] == 255 &&
           after[badge_idx + 2] == 255),
         "badge region changed from white to rendered button after click");

    size_t changed_pixels = 0;
    for (size_t i = 0; i < (size_t)pw * (size_t)ph; i++) {
      if (memcmp(before + i * 4U, after + i * 4U, 4U) != 0) {
        changed_pixels++;
      }
    }
    must(changed_pixels > 1000, "visible pixel diff > 1000 pixels after click");

    prism_session_diagnostics_t diag;
    prism_macos_host_stats_t stats;
    memset(&diag, 0, sizeof(diag));
    memset(&stats, 0, sizeof(stats));
    size_t leaked = prism_macos_host_destroy(host, &diag, &stats);
    free(before);
    free(after);

    must(leaked == 0, "pool leaked == 0");
    must(diag.is_window_strictly_clean == 1, "window strictly clean");
    must(stats.ct_live_count == 0, "ct_live == 0");
    must(stats.ct_retain_anomalies == 0, "ct_retain_anomalies == 0");
    must(stats.a11y_global_element_live_count == 0, "a11y_live == 0");
    must(stats.menu_global_live_count == 0, "menu_live == 0");
    must(prism_bridge_window_active_count() == 0, "active windows == 0");
    must(prism_bridge_runtime_is_clean() == 1, "runtime_clean == 1");
    prism_bridge_rc_stats_t rc_stats = prism_bridge_get_rc_stats();
    must(rc_stats.live_bytes_count == 0, "bytes_rc balanced");

    printf("CUSTOM_ROOT_MACOS_PASS backend=%d changed_pixels=%zu ct_live=0 ct_retain_anomalies=0 a11y_live=0 menu_live=0 runtime_clean=1\n",
           (int)stats.active_backend,
           changed_pixels);
  }
  return 0;
}
OBJC_EOF

  MACOS_OBJ_DIR="$CUSTOM_OUT/macos_objs"
  mkdir -p "$MACOS_OBJ_DIR"
  MACOS_COMMON_FLAGS=(
    -Wall -Wextra -Werror -fwrapv -fno-strict-aliasing -ffp-contract=off
    -I"$MOON_INCLUDE"
    -I"$CLONE_DIR/platforms/shared"
    -I"$CLONE_DIR/platforms/macos"
    -I"$CLONE_DIR/src/spine_native"
  )
  MACOS_OBJS=()
  for src in \
    "$CLONE_DIR/platforms/shared/prism_wire.c" \
    "$CLONE_DIR/platforms/shared/prism_a11y_tree.c" \
    "$CLONE_DIR/platforms/shared/prism_menu_tree.c" \
    "$CLONE_DIR/platforms/shared/prism_text_pool.c" \
    "$CLONE_DIR/platforms/shared/prism_image_pool.c" \
    "$CLONE_DIR/platforms/shared/prism_spine_bridge.c"; do
    obj="$MACOS_OBJ_DIR/$(basename "${src%.c}.o")"
    clang -std=c11 "${MACOS_COMMON_FLAGS[@]}" -c "$src" -o "$obj"
    MACOS_OBJS+=("$obj")
  done
  for src in \
    "$CLONE_DIR/platforms/macos/prism_macos_text.m" \
    "$CLONE_DIR/platforms/macos/prism_macos_a11y.m" \
    "$CLONE_DIR/platforms/macos/prism_macos_menu.m" \
    "$CLONE_DIR/platforms/macos/prism_macos_host.m" \
    "$MACOS_DRIVER"; do
    obj="$MACOS_OBJ_DIR/$(basename "${src%.m}.o")"
    clang -fobjc-arc "${MACOS_COMMON_FLAGS[@]}" -c "$src" -o "$obj"
    MACOS_OBJS+=("$obj")
  done

  clang -fobjc-arc "${MACOS_OBJS[@]}" "$ARCHIVE_PATH" \
    -framework Cocoa \
    -framework CoreText \
    -framework CoreGraphics \
    -framework CoreFoundation \
    -framework ImageIO \
    -framework QuartzCore \
    -framework Metal \
    -lm \
    -o "$CUSTOM_OUT/verify_custom_macos"

  MACOS_LOG="$CUSTOM_OUT/verify_custom_macos.log"
  "$CUSTOM_OUT/verify_custom_macos" | tee "$MACOS_LOG"
  grep -Fq "CUSTOM_ROOT_MACOS_PASS" "$MACOS_LOG"
  MACOS_RESULT="pass"
fi

for dep in delta layout locus; do
  if [[ -e "$CLONE_DIR/.deps/$dep" ]] && git -C "$CLONE_DIR/.deps/$dep" rev-parse --is-inside-work-tree >/dev/null 2>&1; then
    if [[ -n "$(git -C "$CLONE_DIR/.deps/$dep" status --porcelain)" ]]; then
      echo "error: upstream .deps/$dep polluted during clean-clone verification!" >&2
      exit 1
    fi
  fi
done

echo "CLEAN_CLONE_VERIFY_PASS $SYMBOL_SUMMARY c11=pass macos=$MACOS_RESULT"
