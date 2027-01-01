#!/usr/bin/env bash
set -euo pipefail

export PATH="$HOME/.moon/bin:$PATH"
if ! command -v node >/dev/null 2>&1 && [[ -d "$HOME/.nvm/versions/node" ]]; then
  LATEST_NODE_DIR="$(find "$HOME/.nvm/versions/node" -mindepth 1 -maxdepth 1 -type d | sort -V | tail -n 1)"
  if [[ -n "$LATEST_NODE_DIR" ]]; then
    export PATH="$LATEST_NODE_DIR/bin:$PATH"
  fi
fi

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd -P)"
cd "$ROOT_DIR"

HOST_OS="$(uname -s 2>/dev/null || echo unknown)"
IS_WINDOWS=0
case "$HOST_OS" in
  MINGW*|MSYS*|CYGWIN*|Windows_NT*)
    IS_WINDOWS=1
    ;;
esac
PRISM_C11="${PRISM_C11:-}"
PRISM_MACOS="${PRISM_MACOS:-}"
PRISM_WINDOWS="${PRISM_WINDOWS:-}"

to_win_path() {
  if command -v cygpath >/dev/null 2>&1; then
    cygpath -m "$1"
  else
    printf '%s' "$1"
  fi
}

to_posix_path() {
  if command -v cygpath >/dev/null 2>&1; then
    cygpath -u "$1"
  else
    printf '%s' "$1"
  fi
}

OUT_DIR="$ROOT_DIR/_build/native-hosts"
mkdir -p "$OUT_DIR"

# 1. Verify src/spine_native and platforms/shared contain no platform-specific OS headers.
if grep -rnE '#[[:space:]]*include[[:space:]]*<([Cc]ocoa/|[Aa]pp[Kk]it/|[Cc]ore[Tt]ext/|[Mm]etal/|windows\.h|d2d1|dwrite|d3d)' src/spine_native platforms/shared; then
  echo "error: src/spine_native and platforms/shared must only bind portable ISO C11 stubs (found platform OS header include)" >&2
  exit 1
fi

# 2. Discover MoonBit runtime include directory.
MOON_BIN="$(command -v moon || true)"
if [[ -z "$MOON_BIN" ]]; then
  echo "error: moon binary not found in PATH" >&2
  exit 1
fi
MOON_INCLUDE="$(cd "$(dirname "$MOON_BIN")/.." && pwd -P)/include"
if [[ ! -f "$MOON_INCLUDE/moonbit.h" ]]; then
  echo "error: moonbit.h not found at $MOON_INCLUDE/moonbit.h" >&2
  exit 1
fi

# 3. Build single release foreign_library archive and discover path via --output-json.
bash "$ROOT_DIR/scripts/invalidate-stale-native-stubs.sh" --source-root "$ROOT_DIR" --build-root "$ROOT_DIR"
echo "==> [native-hosts] Building release foreign_library archive (src/spine_native)..."
BUILD_JSON="$OUT_DIR/spine_native_build.json"
moon build --target native --release --output-json ./src/spine_native >"$BUILD_JSON"

if ! command -v node >/dev/null 2>&1; then
  echo "error: node is required to parse moon build --output-json artifact path" >&2
  exit 1
fi

ARCHIVE_PATH="$(node -e '
  const fs = require("fs");
  const lines = fs.readFileSync(process.argv[1], "utf8").split(/\r?\n/);
  const artifacts = [];
  for (const line of lines) {
    const trimmed = line.trim();
    if (!trimmed.startsWith("{")) continue;
    try {
      const obj = JSON.parse(trimmed);
      if (obj.$message_type === "artifact" && obj.target_backend === "native" && typeof obj.path === "string") {
        artifacts.push(obj.path);
      }
    } catch (_) {}
  }
  if (artifacts.length !== 1) {
    console.error("expected exactly 1 native artifact from moon build --output-json, got " + artifacts.length);
    process.exit(1);
  }
  process.stdout.write(artifacts[0]);
' "$BUILD_JSON")"

ARCHIVE_PATH_POSIX="$(to_posix_path "$ARCHIVE_PATH")"
if [[ -z "$ARCHIVE_PATH" || ! -s "$ARCHIVE_PATH_POSIX" ]]; then
  echo "error: native archive not found or empty: $ARCHIVE_PATH" >&2
  exit 1
fi
echo "==> [native-hosts] Discovered archive: $ARCHIVE_PATH"

# 4. Verify archive symbol table has exactly one moonbit_init definition and 100% of #export_name symbols.
AUDIT_JS="$ROOT_DIR/scripts/audit-native-symbols.mjs"
if [[ ! -s "$AUDIT_JS" ]]; then
  echo "error: missing shared symbol auditor: $AUDIT_JS" >&2
  exit 1
fi

assert_archive_audit_output() {
  local out="$1"
  local label="$2"
  if [[ ! "$out" =~ ^moonbit_init=1[[:space:]]exported=([1-9][0-9]*)/([1-9][0-9]*)$ ]] ||
     [[ "${BASH_REMATCH[1]}" != "${BASH_REMATCH[2]}" ]]; then
    echo "error: ${label} returned unexpected or empty symbol audit output: '$out'" >&2
    exit 1
  fi
}

if [[ "$HOST_OS" == "Darwin" || "$HOST_OS" == "Linux" ]]; then
  if ! command -v nm >/dev/null 2>&1; then
    echo "error: nm not found in PATH; cannot verify moonbit_init symbol uniqueness" >&2
    exit 1
  fi
  NM_OUT="$OUT_DIR/spine_native_nm.txt"
  nm -g "$ARCHIVE_PATH" >"$NM_OUT"
  SYMBOL_AUDIT="$(node "$AUDIT_JS" --mode nm --spine-mbt "$ROOT_DIR/src/spine_native/spine_native.mbt" --symbols-file "$NM_OUT")"
  assert_archive_audit_output "$SYMBOL_AUDIT" "archive symbol audit (nm)"
  INIT_COUNT=1
  echo "==> [native-hosts] Archive symbol audit OK: $SYMBOL_AUDIT"
elif [[ "$IS_WINDOWS" -eq 1 ]]; then
  if ! command -v dumpbin.exe >/dev/null 2>&1; then
    echo "error: dumpbin.exe not found in PATH (MSVC developer environment required)" >&2
    exit 1
  fi
  WIN_ARCHIVE_SYM="$(to_win_path "$ARCHIVE_PATH")"
  DUMPBIN_OUT="$OUT_DIR/spine_native_dumpbin.txt"
  MSYS_NO_PATHCONV=1 dumpbin.exe -nologo -symbols "$WIN_ARCHIVE_SYM" >"$DUMPBIN_OUT"
  SYMBOL_AUDIT="$(node "$(to_win_path "$AUDIT_JS")" --mode dumpbin --spine-mbt "$(to_win_path "$ROOT_DIR/src/spine_native/spine_native.mbt")" --symbols-file "$(to_win_path "$DUMPBIN_OUT")")"
  assert_archive_audit_output "$SYMBOL_AUDIT" "Windows COFF archive symbol audit (dumpbin)"
  INIT_COUNT=1
  echo "==> [native-hosts] Windows COFF archive symbol audit OK: $SYMBOL_AUDIT"
fi

# 5. Portable ISO C11 bridge & roundtrip test suite (macOS / Linux).
RUN_C11=0
if [[ "$PRISM_C11" == "required" ]]; then
  RUN_C11=1
elif [[ "$HOST_OS" == "Darwin" || "$HOST_OS" == "Linux" ]]; then
  RUN_C11=1
fi

if [[ "$RUN_C11" -eq 1 ]]; then
  CC_BIN=""
  for cand in clang gcc cc; do
    if command -v "$cand" >/dev/null 2>&1; then
      CC_BIN="$cand"
      break
    fi
  done
  if [[ -z "$CC_BIN" ]]; then
    echo "error: PRISM_C11 requires a C11 compiler (clang/gcc/cc), none found" >&2
    exit 1
  fi

  C11_FLAGS=(
    -std=c11
    -Wall
    -Wextra
    -Werror
    -fwrapv
    -fno-strict-aliasing
    -ffp-contract=off
    -I"$MOON_INCLUDE"
    -I"$ROOT_DIR/platforms/shared"
    -I"$ROOT_DIR/src/spine_native"
  )
  C11_SRCS=(
    "$ROOT_DIR/platforms/shared/prism_wire.c"
    "$ROOT_DIR/platforms/shared/prism_a11y_tree.c"
    "$ROOT_DIR/platforms/shared/prism_menu_tree.c"
    "$ROOT_DIR/platforms/shared/prism_text_pool.c"
    "$ROOT_DIR/platforms/shared/prism_image_pool.c"
    "$ROOT_DIR/platforms/shared/prism_native_slot_tree.c"
    "$ROOT_DIR/platforms/shared/prism_spine_bridge.c"
    "$ROOT_DIR/platforms/shared/test_c11_roundtrip.c"
  )
  C11_BIN="$OUT_DIR/test_c11_roundtrip"
  LINK_LIBS=(-lm)
  if [[ "$HOST_OS" == "Linux" ]]; then
    LINK_LIBS+=(-lpthread -ldl)
  fi

  echo "==> [native-hosts] Compiling C11 roundtrip suite with $CC_BIN (-std=c11 -Wall -Wextra -Werror)..."
  "$CC_BIN" "${C11_FLAGS[@]}" "${C11_SRCS[@]}" "$ARCHIVE_PATH" "${LINK_LIBS[@]}" -o "$C11_BIN"

  # Verify N-04: shared C11 headers cleanly parse in C++17 mode (extern "C" guards).
  CXX_BIN=""
  for cand in clang++ g++ c++; do
    if command -v "$cand" >/dev/null 2>&1; then
      CXX_BIN="$cand"
      break
    fi
  done
  if [[ -n "$CXX_BIN" ]]; then
    echo "==> [native-hosts] Verifying C++17 extern \"C\" header compatibility with $CXX_BIN..."
    CXX_PROBE="$OUT_DIR/cxx_header_probe.cpp"
    cat >"$CXX_PROBE" <<'EOF'
#include "spine_abi.h"
#include "prism_wire.h"
#include "prism_a11y_tree.h"
#include "prism_menu_tree.h"
#include "prism_text_pool.h"
#include "prism_image_pool.h"
#include "prism_native_slot_tree.h"
#include "prism_spine_bridge.h"
int main() { return PRISM_OK; }
EOF
    "$CXX_BIN" -std=c++17 -Wall -Wextra -Werror -fsyntax-only \
      -I"$MOON_INCLUDE" -I"$ROOT_DIR/platforms/shared" -I"$ROOT_DIR/src/spine_native" \
      "$CXX_PROBE"
  fi

  echo "==> [native-hosts] Running C11 roundtrip test suite..."
  C11_OUT="$OUT_DIR/c11_roundtrip.log"
  "$C11_BIN" | tee "$C11_OUT"
  if ! grep -Fq "C11_ROUNDTRIP_PASS" "$C11_OUT" ||
     ! grep -Fq "ENDURANCE_200_C11_PASS" "$C11_OUT" ||
     ! grep -Fq "EDITOR_RSS_STEADY_STATE_C11_PASS" "$C11_OUT"; then
    echo "error: C11 roundtrip suite did not report C11_ROUNDTRIP_PASS, ENDURANCE_200_C11_PASS, and EDITOR_RSS_STEADY_STATE_C11_PASS" >&2
    exit 1
  fi
fi

# 6. macOS headless/offscreen native host test suite (AppKit + CoreText + Metal/CG).
RUN_MACOS=0
if [[ "$PRISM_MACOS" == "required" ]]; then
  if [[ "$HOST_OS" != "Darwin" ]]; then
    echo "error: PRISM_MACOS=required can only run on macOS (current OS: $HOST_OS)" >&2
    exit 1
  fi
  RUN_MACOS=1
elif [[ "$HOST_OS" == "Darwin" ]]; then
  RUN_MACOS=1
fi

if [[ "$RUN_MACOS" -eq 1 ]]; then
  if ! command -v clang >/dev/null 2>&1; then
    echo "error: PRISM_MACOS requires clang on macOS, none found" >&2
    exit 1
  fi
  MACOS_OBJ_DIR="$OUT_DIR/macos_objs"
  mkdir -p "$MACOS_OBJ_DIR"

  MACOS_SHARED_SRCS=(
    "$ROOT_DIR/platforms/shared/prism_wire.c"
    "$ROOT_DIR/platforms/shared/prism_a11y_tree.c"
    "$ROOT_DIR/platforms/shared/prism_menu_tree.c"
    "$ROOT_DIR/platforms/shared/prism_text_pool.c"
    "$ROOT_DIR/platforms/shared/prism_image_pool.c"
    "$ROOT_DIR/platforms/shared/prism_native_slot_tree.c"
    "$ROOT_DIR/platforms/shared/prism_spine_bridge.c"
  )
  MACOS_HOST_OBJC_SRCS=(
    "$ROOT_DIR/platforms/macos/prism_macos_text.m"
    "$ROOT_DIR/platforms/macos/prism_macos_a11y.m"
    "$ROOT_DIR/platforms/macos/prism_macos_menu.m"
    "$ROOT_DIR/platforms/macos/prism_macos_video.m"
    "$ROOT_DIR/platforms/macos/prism_macos_host.m"
    "$ROOT_DIR/platforms/macos/prism_macos_app.m"
  )
  MACOS_TEST_SRC="$ROOT_DIR/platforms/macos/test_macos_host.m"
  MACOS_DEMO_SRC="$ROOT_DIR/platforms/macos/prism_demo_app.m"
  for src in "${MACOS_SHARED_SRCS[@]}" "${MACOS_HOST_OBJC_SRCS[@]}" "$MACOS_TEST_SRC" "$MACOS_DEMO_SRC"; do
    if [[ ! -s "$src" ]]; then
      echo "error: PRISM_MACOS missing required host source file: $src" >&2
      exit 1
    fi
  done

  if grep -rnE '\b(NSTextField|NSTextView|NSButton|NSControl|NSScrollView|NSTableView)\b' \
      "$ROOT_DIR/platforms/macos"; then
    echo "error: platforms/macos must not substitute native AppKit controls (NSTextField/NSTextView/NSButton/NSControl/NSScrollView/NSTableView)" >&2
    exit 1
  fi

  MACOS_COMMON_FLAGS=(
    -Wall
    -Wextra
    -Werror
    -fwrapv
    -fno-strict-aliasing
    -ffp-contract=off
    -I"$MOON_INCLUDE"
    -I"$ROOT_DIR/platforms/shared"
    -I"$ROOT_DIR/platforms/macos"
    -I"$ROOT_DIR/src/spine_native"
  )
  MACOS_LINK_FRAMEWORKS=(
    -framework Cocoa
    -framework Carbon
    -framework CoreText
    -framework CoreGraphics
    -framework CoreFoundation
    -framework CoreVideo
    -framework AVFoundation
    -framework IOSurface
    -framework ImageIO
    -framework QuartzCore
    -framework Metal
    -lm
  )
  MACOS_HOST_OBJS=()
  echo "==> [native-hosts] Compiling macOS native host & demo app (clang -fobjc-arc -Wall -Wextra -Werror)..."
  for src in "${MACOS_SHARED_SRCS[@]}"; do
    obj="$MACOS_OBJ_DIR/$(basename "${src%.c}.o")"
    clang -std=c11 "${MACOS_COMMON_FLAGS[@]}" -c "$src" -o "$obj"
    MACOS_HOST_OBJS+=("$obj")
  done
  for src in "${MACOS_HOST_OBJC_SRCS[@]}"; do
    obj="$MACOS_OBJ_DIR/$(basename "${src%.m}.o")"
    clang -fobjc-arc "${MACOS_COMMON_FLAGS[@]}" -c "$src" -o "$obj"
    MACOS_HOST_OBJS+=("$obj")
  done

  MACOS_TEST_OBJ="$MACOS_OBJ_DIR/test_macos_host.o"
  clang -fobjc-arc "${MACOS_COMMON_FLAGS[@]}" -c "$MACOS_TEST_SRC" -o "$MACOS_TEST_OBJ"

  MACOS_BIN="$OUT_DIR/test_macos_host"
  clang -fobjc-arc "${MACOS_HOST_OBJS[@]}" "$MACOS_TEST_OBJ" "$ARCHIVE_PATH" \
    "${MACOS_LINK_FRAMEWORKS[@]}" \
    -o "$MACOS_BIN"

  echo "==> [native-hosts] Running macOS headless/offscreen native host pixel & lifecycle suite..."
  MACOS_OUT="$OUT_DIR/macos_host.log"
  "$MACOS_BIN" | tee "$MACOS_OUT"
  if ! grep -Fq "MACOS_HOST_PASS" "$MACOS_OUT" ||
     ! grep -Fq "ENDURANCE_200_MACOS_PASS" "$MACOS_OUT" ||
     ! grep -Fq "EDITOR_RSS_STEADY_STATE_MACOS_PASS" "$MACOS_OUT" ||
     ! grep -Fq "VIDEO_ENDURANCE_200_PASS" "$MACOS_OUT" ||
     ! grep -Fq "menu_live=0" "$MACOS_OUT" ||
     ! grep -Fq "a11y_live=0" "$MACOS_OUT" ||
     ! grep -Fq "ct_live=0" "$MACOS_OUT" ||
     ! grep -Fq "ct_retain_anomalies=0" "$MACOS_OUT" ||
     ! grep -Fq "image_live=0" "$MACOS_OUT" ||
     ! grep -Fq "video_slots_live=0" "$MACOS_OUT" ||
     ! grep -Fq "video_pools_live=0" "$MACOS_OUT" ||
     ! grep -Fq "video_buffers_live=0" "$MACOS_OUT" ||
     ! grep -Fq "runtime_clean=1" "$MACOS_OUT"; then
    echo "error: macOS native host suite did not report MACOS_HOST_PASS, ENDURANCE_200_MACOS_PASS, and VIDEO_ENDURANCE_200_PASS with zero live leaks and runtime_clean=1" >&2
    exit 1
  fi

  # 6b. Standalone macOS native desktop demo (prism_demo_app) link, single moonbit_init & smoke test.
  MACOS_DEMO_OBJ="$MACOS_OBJ_DIR/prism_demo_app.o"
  clang -fobjc-arc "${MACOS_COMMON_FLAGS[@]}" -c "$MACOS_DEMO_SRC" -o "$MACOS_DEMO_OBJ"
  MACOS_DEMO_BIN="$OUT_DIR/prism_demo_app"
  clang -fobjc-arc "${MACOS_HOST_OBJS[@]}" "$MACOS_DEMO_OBJ" "$ARCHIVE_PATH" \
    "${MACOS_LINK_FRAMEWORKS[@]}" \
    -o "$MACOS_DEMO_BIN"

  MACOS_DEMO_NM="$OUT_DIR/prism_demo_app_nm.txt"
  nm -g "$MACOS_DEMO_BIN" >"$MACOS_DEMO_NM"
  DEMO_INIT_LINES="$(grep -E '^[0-9a-fA-F]+[[:space:]]+[Tt][[:space:]]+_?moonbit_init$' "$MACOS_DEMO_NM" || true)"
  DEMO_INIT_COUNT="$(printf '%s\n' "$DEMO_INIT_LINES" | grep -c 'moonbit_init' || true)"
  echo "==> [native-hosts] prism_demo_app moonbit_init defined symbol count: $DEMO_INIT_COUNT"
  if [[ "$DEMO_INIT_COUNT" -ne 1 ]]; then
    echo "error: expected exactly 1 defined moonbit_init symbol in $MACOS_DEMO_BIN, found $DEMO_INIT_COUNT" >&2
    printf '%s\n' "$DEMO_INIT_LINES" >&2
    exit 1
  fi

  echo "==> [native-hosts] Verifying prism_demo_app rejects invalid CLI arguments..."
  node -e '
    const { spawnSync } = require("child_process");
    const bin = process.argv[1];
    const invalidCases = [
      ["--smoke-exit-after-frames", "0"],
      ["--smoke-exit-after-frames", "-1"],
      ["--smoke-exit-after-frames", "abc"],
      ["--smoke-exit-after-frames", "3xyz"],
      ["--smoke-exit-after-frames"],
      ["--blink-ms", "-5"],
      ["--width", "0"],
      ["--height", "NaN"],
      ["--backend", "bogus"],
      ["--unknown-flag"],
    ];
    for (const args of invalidCases) {
      const r = spawnSync(bin, args, { timeout: 10000, encoding: "utf8" });
      if (r.error) {
        console.error("error: spawn failed for invalid args", args, r.error);
        process.exit(1);
      }
      if (r.status === 0) {
        console.error("error: prism_demo_app accepted invalid CLI args:", args);
        process.exit(1);
      }
    }
    const helpRes = spawnSync(bin, ["--help"], { timeout: 10000, encoding: "utf8" });
    if (helpRes.error || helpRes.status !== 0 || !helpRes.stdout.includes("--smoke-exit-after-frames")) {
      console.error("error: prism_demo_app --help failed", helpRes.status, helpRes.stderr);
      process.exit(1);
    }
  ' "$MACOS_DEMO_BIN"

  run_macos_demo_smoke() {
    local label="$1"
    local log_path="$2"
    shift 2
    echo "==> [native-hosts] Running prism_demo_app smoke ($label): $*"
    node -e '
      const { spawnSync } = require("child_process");
      const fs = require("fs");
      const bin = process.argv[1];
      const logPath = process.argv[2];
      const args = process.argv.slice(3);
      const r = spawnSync(bin, args, { timeout: 30000, encoding: "utf8" });
      if (r.stdout) process.stdout.write(r.stdout);
      if (r.stderr) process.stderr.write(r.stderr);
      fs.writeFileSync(logPath, (r.stdout || "") + (r.stderr || ""), "utf8");
      if (r.error) {
        console.error("error: prism_demo_app smoke failed to run or timed out:", r.error.message);
        process.exit(1);
      }
      if (r.status !== 0) {
        console.error("error: prism_demo_app exited with non-zero status:", r.status);
        process.exit(1);
      }
      const line = (r.stdout || "").split(/\r?\n/).find((l) => l.includes("MACOS_DEMO_SMOKE_PASS"));
      if (!line) {
        console.error("error: missing MACOS_DEMO_SMOKE_PASS in prism_demo_app output");
        process.exit(1);
      }
      const kv = {};
      for (const tok of line.trim().split(/\s+/)) {
        const idx = tok.indexOf("=");
        if (idx > 0) kv[tok.slice(0, idx)] = tok.slice(idx + 1);
      }
      const mustIntGte = (k, min) => {
        const v = Number.parseInt(kv[k], 10);
        if (!Number.isFinite(v) || v < min) {
          console.error(`error: expected ${k} >= ${min}, got ${kv[k]}`);
          process.exit(1);
        }
      };
      const mustEq = (k, exp) => {
        if (kv[k] !== String(exp)) {
          console.error(`error: expected ${k}=${exp}, got ${kv[k]}`);
          process.exit(1);
        }
      };
      mustIntGte("frames", 3);
      mustIntGte("backing_draws", 1);
      mustIntGte("blink_ticks", 1);
      mustIntGte("image_draws", 1);
      mustEq("timed_out", 0);
      if (kv["dl_api"] === "1") {
        mustIntGte("dl_ticks", 1);
        mustEq("fb_ticks", 0);
      }
      mustEq("moonbit_init", 1);
      mustEq("active_sessions", 0);
      mustEq("active_windows", 0);
      mustEq("menu_live", 0);
      mustEq("a11y_live", 0);
      mustEq("ct_live", 0);
      mustEq("ct_retain_anomalies", 0);
      mustEq("image_live", 0);
      mustEq("runtime_clean", 1);
      const rcParts = (kv["bytes_rc"] || "").split("/");
      if (rcParts.length !== 2 || !rcParts[0] || rcParts[0] !== rcParts[1]) {
        console.error(`error: unbalanced bytes_rc=${kv["bytes_rc"]}`);
        process.exit(1);
      }
    ' "$MACOS_DEMO_BIN" "$log_path" "$@"
  }

  run_macos_demo_smoke "AUTO/Metal" "$OUT_DIR/macos_demo_smoke_auto.log" \
    --smoke-exit-after-frames 3 --blink-ms 40
  run_macos_demo_smoke "CG-fallback+dark" "$OUT_DIR/macos_demo_smoke_cg.log" \
    --backend cg --dark --width 900 --height 600 --smoke-exit-after-frames 3 --blink-ms 40
fi

# 7. Windows headless/offscreen native host (MSVC + Win32 + DirectWrite + Direct2D/D3D WARP)
#    and non-Windows static/protocol boundary checks.
WIN_REQUIRED_FILES=(
  "$ROOT_DIR/platforms/windows/prism_windows_host.h"
  "$ROOT_DIR/platforms/windows/prism_windows_text.h"
  "$ROOT_DIR/platforms/windows/prism_windows_text.cpp"
  "$ROOT_DIR/platforms/windows/prism_windows_a11y.h"
  "$ROOT_DIR/platforms/windows/prism_windows_a11y.cpp"
  "$ROOT_DIR/platforms/windows/prism_windows_menu.h"
  "$ROOT_DIR/platforms/windows/prism_windows_menu.cpp"
  "$ROOT_DIR/platforms/windows/prism_windows_dnd.h"
  "$ROOT_DIR/platforms/windows/prism_windows_dnd.cpp"
  "$ROOT_DIR/platforms/windows/prism_windows_host.cpp"
  "$ROOT_DIR/platforms/windows/test_windows_host.cpp"
  "$ROOT_DIR/platforms/windows/prism_demo_app.cpp"
)
for wf in "${WIN_REQUIRED_FILES[@]}"; do
  if [[ ! -s "$wf" ]]; then
    echo "error: missing or empty Windows host file: $wf" >&2
    exit 1
  fi
done

if grep -rnE '(L?"(EDIT|BUTTON|LISTBOX|COMBOBOX|RICHEDIT|RICHEDIT20W|RICHEDIT50W)"|\b(RICHEDIT_CLASS|MSFTEDIT_CLASS|WC_LISTVIEW|WC_TREEVIEW)\b)' \
    "$ROOT_DIR/platforms/windows/prism_windows_host.h" \
    "$ROOT_DIR/platforms/windows/prism_windows_host.cpp" \
    "$ROOT_DIR/platforms/windows/prism_windows_text.h" \
    "$ROOT_DIR/platforms/windows/prism_windows_text.cpp" \
    "$ROOT_DIR/platforms/windows/prism_windows_a11y.h" \
    "$ROOT_DIR/platforms/windows/prism_windows_a11y.cpp" \
    "$ROOT_DIR/platforms/windows/prism_windows_menu.h" \
    "$ROOT_DIR/platforms/windows/prism_windows_menu.cpp" \
    "$ROOT_DIR/platforms/windows/prism_windows_dnd.h" \
    "$ROOT_DIR/platforms/windows/prism_windows_dnd.cpp" \
    "$ROOT_DIR/platforms/windows/prism_demo_app.cpp"; then
  echo "error: platforms/windows must not substitute native Win32 controls (EDIT/BUTTON/LISTBOX/COMBOBOX/RICHEDIT/WC_LISTVIEW/WC_TREEVIEW)" >&2
  exit 1
fi

if [[ "$PRISM_WINDOWS" == "required" && "$IS_WINDOWS" -ne 1 ]]; then
  echo "error: PRISM_WINDOWS=required can only run on Windows (current OS: $HOST_OS)" >&2
  exit 1
fi

if [[ "$IS_WINDOWS" -eq 1 ]]; then
  if ! command -v cl.exe >/dev/null 2>&1; then
    echo "error: PRISM_WINDOWS requires MSVC cl.exe in PATH (do not mix MinGW with MoonBit .lib)" >&2
    exit 1
  fi

  WIN_OBJ_DIR="$OUT_DIR/windows_objs"
  mkdir -p "$WIN_OBJ_DIR"

  WIN_ROOT="$(to_win_path "$ROOT_DIR")"
  WIN_MOON_INCLUDE="$(to_win_path "$MOON_INCLUDE")"
  WIN_ARCHIVE="$(to_win_path "$ARCHIVE_PATH")"

  # Detect CRT linkage (/MD vs /MT) embedded in spine_native.lib to prevent LNK2038 mismatch.
  DIRECTIVES_OUT="$OUT_DIR/spine_native_directives.txt"
  MSYS_NO_PATHCONV=1 dumpbin.exe -nologo -directives "$WIN_ARCHIVE" >"$DIRECTIVES_OUT"
  CRT_FLAG="-MT"
  if grep -qiE 'DEFAULTLIB:"?MSVCRTD?' "$DIRECTIVES_OUT"; then
    CRT_FLAG="-MD"
  fi
  echo "==> [native-hosts] Windows MSVC CRT flag matched to archive: $CRT_FLAG"

  WIN_SHARED_SRCS=(
    "$ROOT_DIR/platforms/shared/prism_wire.c"
    "$ROOT_DIR/platforms/shared/prism_a11y_tree.c"
    "$ROOT_DIR/platforms/shared/prism_menu_tree.c"
    "$ROOT_DIR/platforms/shared/prism_text_pool.c"
    "$ROOT_DIR/platforms/shared/prism_image_pool.c"
    "$ROOT_DIR/platforms/shared/prism_native_slot_tree.c"
    "$ROOT_DIR/platforms/shared/prism_spine_bridge.c"
  )
  WIN_HOST_CPP_SRCS=(
    "$ROOT_DIR/platforms/windows/prism_windows_text.cpp"
    "$ROOT_DIR/platforms/windows/prism_windows_a11y.cpp"
    "$ROOT_DIR/platforms/windows/prism_windows_menu.cpp"
    "$ROOT_DIR/platforms/windows/prism_windows_dnd.cpp"
    "$ROOT_DIR/platforms/windows/prism_windows_host.cpp"
  )
  WIN_TEST_SRC="$ROOT_DIR/platforms/windows/test_windows_host.cpp"
  WIN_DEMO_SRC="$ROOT_DIR/platforms/windows/prism_demo_app.cpp"

  # Note: MSVC VS2022 p2 rejects `-d2UndefIntOverflow` with C1007; signed overflow
  # safety across platforms/shared/ is enforced portably via explicit int64_t/size_t
  # checked arithmetic.
  WIN_SHARED_OBJS=()
  echo "==> [native-hosts] Compiling shared C11 bridge with MSVC cl.exe (-std:c11 $CRT_FLAG -W4 -WX)..."
  for src in "${WIN_SHARED_SRCS[@]}"; do
    obj="$WIN_OBJ_DIR/$(basename "${src%.c}.obj")"
    win_src="$(to_win_path "$src")"
    win_obj="$(to_win_path "$obj")"
    MSYS_NO_PATHCONV=1 cl.exe -nologo -std:c11 "$CRT_FLAG" -W4 -WX \
      -fp:precise \
      -external:anglebrackets -external:I"$WIN_MOON_INCLUDE" -external:W0 \
      -I"$WIN_ROOT/platforms/shared" \
      -I"$WIN_ROOT/src/spine_native" \
      -c "$win_src" "-Fo$win_obj"
    WIN_SHARED_OBJS+=("$win_obj")
  done

  WIN_SYS_LIBS=(
    user32.lib gdi32.lib dwmapi.lib imm32.lib ole32.lib oleaut32.lib shell32.lib uiautomationcore.lib d2d1.lib dwrite.lib d3d11.lib dxgi.lib dxguid.lib windowscodecs.lib psapi.lib
    advapi32.lib secur32.lib crypt32.lib bcrypt.lib pathcch.lib ntdll.lib ws2_32.lib dbghelp.lib
  )

  echo "==> [native-hosts] Compiling & running C11 roundtrip suite with MSVC cl.exe (-std:c11 $CRT_FLAG -W4 -WX)..."
  WIN_C11_TEST_SRC="$(to_win_path "$ROOT_DIR/platforms/shared/test_c11_roundtrip.c")"
  WIN_C11_TEST_OBJ="$(to_win_path "$WIN_OBJ_DIR/test_c11_roundtrip.obj")"
  MSYS_NO_PATHCONV=1 cl.exe -nologo -std:c11 "$CRT_FLAG" -W4 -WX \
    -fp:precise \
    -external:anglebrackets -external:I"$WIN_MOON_INCLUDE" -external:W0 \
    -I"$WIN_ROOT/platforms/shared" \
    -I"$WIN_ROOT/src/spine_native" \
    -c "$WIN_C11_TEST_SRC" "-Fo$WIN_C11_TEST_OBJ"
  WIN_C11_EXE_POSIX="$OUT_DIR/test_c11_roundtrip.exe"
  WIN_C11_EXE="$(to_win_path "$WIN_C11_EXE_POSIX")"
  MSYS_NO_PATHCONV=1 cl.exe -nologo "$CRT_FLAG" "${WIN_SHARED_OBJS[@]}" "$WIN_C11_TEST_OBJ" "$WIN_ARCHIVE" \
    "-Fe$WIN_C11_EXE" -link "${WIN_SYS_LIBS[@]}"
  WIN_C11_OUT="$OUT_DIR/c11_roundtrip.log"
  "$WIN_C11_EXE_POSIX" | tee "$WIN_C11_OUT"
  if ! grep -Fq "C11_ROUNDTRIP_PASS" "$WIN_C11_OUT" ||
     ! grep -Fq "ENDURANCE_200_C11_PASS" "$WIN_C11_OUT" ||
     ! grep -Fq "EDITOR_RSS_STEADY_STATE_C11_PASS" "$WIN_C11_OUT"; then
    echo "error: Windows MSVC C11 roundtrip suite did not report C11_ROUNDTRIP_PASS, ENDURANCE_200_C11_PASS, and EDITOR_RSS_STEADY_STATE_C11_PASS" >&2
    exit 1
  fi

  WIN_HOST_OBJS=("${WIN_SHARED_OBJS[@]}")
  echo "==> [native-hosts] Compiling Windows native host, tests & demo app with MSVC cl.exe (-std:c++17 $CRT_FLAG -W4 -WX)..."
  for src in "${WIN_HOST_CPP_SRCS[@]}"; do
    obj="$WIN_OBJ_DIR/$(basename "${src%.cpp}.obj")"
    win_src="$(to_win_path "$src")"
    win_obj="$(to_win_path "$obj")"
    MSYS_NO_PATHCONV=1 cl.exe -nologo -std:c++17 -EHsc "$CRT_FLAG" -W4 -WX \
      -DUNICODE -D_UNICODE -fp:precise \
      -external:anglebrackets -external:I"$WIN_MOON_INCLUDE" -external:W0 \
      -I"$WIN_ROOT/platforms/shared" \
      -I"$WIN_ROOT/platforms/windows" \
      -I"$WIN_ROOT/src/spine_native" \
      -c "$win_src" "-Fo$win_obj"
    WIN_HOST_OBJS+=("$win_obj")
  done

  WIN_TEST_OBJ="$(to_win_path "$WIN_OBJ_DIR/test_windows_host.obj")"
  MSYS_NO_PATHCONV=1 cl.exe -nologo -std:c++17 -EHsc "$CRT_FLAG" -W4 -WX \
    -DUNICODE -D_UNICODE -fp:precise \
    -external:anglebrackets -external:I"$WIN_MOON_INCLUDE" -external:W0 \
    -I"$WIN_ROOT/platforms/shared" \
    -I"$WIN_ROOT/platforms/windows" \
    -I"$WIN_ROOT/src/spine_native" \
    -c "$(to_win_path "$WIN_TEST_SRC")" "-Fo$WIN_TEST_OBJ"

  WIN_EXE_POSIX="$OUT_DIR/test_windows_host.exe"
  WIN_EXE="$(to_win_path "$WIN_EXE_POSIX")"
  echo "==> [native-hosts] Linking Windows host executable against $WIN_ARCHIVE..."
  MSYS_NO_PATHCONV=1 cl.exe -nologo "$CRT_FLAG" "${WIN_HOST_OBJS[@]}" "$WIN_TEST_OBJ" "$WIN_ARCHIVE" \
    "-Fe$WIN_EXE" \
    -link "${WIN_SYS_LIBS[@]}"

  echo "==> [native-hosts] Running Windows headless/offscreen & onscreen native host suite..."
  WIN_OUT="$OUT_DIR/windows_host.log"
  "$WIN_EXE_POSIX" | tee "$WIN_OUT"
  if ! grep -Fq "WINDOWS_HOST_PASS" "$WIN_OUT" ||
     ! grep -Fq "ENDURANCE_200_WINDOWS_PASS" "$WIN_OUT" ||
     ! grep -Fq "hmenu_live=0" "$WIN_OUT" ||
     ! grep -Fq "haccel_live=0" "$WIN_OUT" ||
     ! grep -Fq "drop_target_live=0" "$WIN_OUT" ||
     ! grep -Fq "uia_live=0" "$WIN_OUT" ||
     ! grep -Fq "dw_live=0" "$WIN_OUT" ||
     ! grep -Fq "image_live=0" "$WIN_OUT" ||
     ! grep -Fq "solid_brush_live=0" "$WIN_OUT" ||
     ! grep -Fq "swapchain_live=0" "$WIN_OUT" ||
     ! grep -Fq "runtime_clean=1" "$WIN_OUT"; then
    echo "error: Windows native host suite did not report WINDOWS_HOST_PASS and ENDURANCE_200_WINDOWS_PASS with hmenu_live=0, haccel_live=0, drop_target_live=0, uia_live=0, dw_live=0, image_live=0, solid_brush_live=0, swapchain_live=0, runtime_clean=1" >&2
    exit 1
  fi

  # 7b. Standalone Windows native desktop demo (prism_demo_app.exe) link, single moonbit_init & smoke test.
  WIN_DEMO_OBJ="$(to_win_path "$WIN_OBJ_DIR/prism_demo_app.obj")"
  MSYS_NO_PATHCONV=1 cl.exe -nologo -std:c++17 -EHsc "$CRT_FLAG" -W4 -WX \
    -DUNICODE -D_UNICODE -fp:precise \
    -external:anglebrackets -external:I"$WIN_MOON_INCLUDE" -external:W0 \
    -I"$WIN_ROOT/platforms/shared" \
    -I"$WIN_ROOT/platforms/windows" \
    -I"$WIN_ROOT/src/spine_native" \
    -c "$(to_win_path "$WIN_DEMO_SRC")" "-Fo$WIN_DEMO_OBJ"

  # Verify total defined moonbit_init across all linked inputs (host objs + demo obj + single spine_native archive) == 1.
  WIN_DEMO_OBJ_SYMS="$OUT_DIR/windows_demo_objs_dumpbin.txt"
  MSYS_NO_PATHCONV=1 dumpbin.exe -nologo -symbols "${WIN_HOST_OBJS[@]}" "$WIN_DEMO_OBJ" >"$WIN_DEMO_OBJ_SYMS"
  EXTRA_INIT_COUNT="$(grep -E 'SECT[0-9a-fA-F]+[[:space:]].*External[[:space:]]+\|[[:space:]]+_?moonbit_init([[:space:]]|$)' "$WIN_DEMO_OBJ_SYMS" | grep -c 'moonbit_init' || true)"
  TOTAL_WIN_DEMO_INIT="$((INIT_COUNT + EXTRA_INIT_COUNT))"
  echo "==> [native-hosts] prism_demo_app.exe linked inputs moonbit_init defined symbol count: $TOTAL_WIN_DEMO_INIT"
  if [[ "$TOTAL_WIN_DEMO_INIT" -ne 1 ]]; then
    echo "error: expected exactly 1 defined moonbit_init symbol across prism_demo_app.exe inputs, found $TOTAL_WIN_DEMO_INIT" >&2
    exit 1
  fi

  WIN_DEMO_EXE_POSIX="$OUT_DIR/prism_demo_app.exe"
  WIN_DEMO_EXE="$(to_win_path "$WIN_DEMO_EXE_POSIX")"
  echo "==> [native-hosts] Linking standalone Windows desktop demo prism_demo_app.exe..."
  MSYS_NO_PATHCONV=1 cl.exe -nologo "$CRT_FLAG" "${WIN_HOST_OBJS[@]}" "$WIN_DEMO_OBJ" "$WIN_ARCHIVE" \
    "-Fe$WIN_DEMO_EXE" \
    -link "${WIN_SYS_LIBS[@]}"

  echo "==> [native-hosts] Verifying prism_demo_app.exe rejects invalid CLI arguments..."
  node -e '
    const { spawnSync } = require("child_process");
    const bin = process.argv[1];
    const invalidCases = [
      ["--smoke-exit-after-frames", "0"],
      ["--smoke-exit-after-frames", "-1"],
      ["--smoke-exit-after-frames", "abc"],
      ["--smoke-exit-after-frames", "3xyz"],
      ["--smoke-exit-after-frames"],
      ["--blink-ms", "-5"],
      ["--width", "0"],
      ["--height", "NaN"],
      ["--backend", "bogus"],
      ["--title", ""],
      ["--unknown-flag"],
    ];
    for (const args of invalidCases) {
      const r = spawnSync(bin, args, { timeout: 10000, encoding: "utf8" });
      if (r.error) {
        console.error("error: spawn failed for invalid args", args, r.error);
        process.exit(1);
      }
      if (r.status === 0) {
        console.error("error: prism_demo_app.exe accepted invalid CLI args:", args);
        process.exit(1);
      }
    }
    const helpRes = spawnSync(bin, ["--help"], { timeout: 10000, encoding: "utf8" });
    if (helpRes.error || helpRes.status !== 0 || !helpRes.stdout.includes("--smoke-exit-after-frames")) {
      console.error("error: prism_demo_app.exe --help failed", helpRes.status, helpRes.stderr);
      process.exit(1);
    }
  ' "$WIN_DEMO_EXE_POSIX"

  run_windows_demo_smoke() {
    local label="$1"
    local log_path="$2"
    shift 2
    echo "==> [native-hosts] Running prism_demo_app.exe smoke ($label): $*"
    node -e '
      const { spawnSync } = require("child_process");
      const fs = require("fs");
      const bin = process.argv[1];
      const logPath = process.argv[2];
      const args = process.argv.slice(3);
      const r = spawnSync(bin, args, { timeout: 30000, encoding: "utf8" });
      if (r.stdout) process.stdout.write(r.stdout);
      if (r.stderr) process.stderr.write(r.stderr);
      fs.writeFileSync(logPath, (r.stdout || "") + (r.stderr || ""), "utf8");
      if (r.error) {
        console.error("error: prism_demo_app.exe smoke failed to run or timed out:", r.error.message);
        process.exit(1);
      }
      if (r.status !== 0) {
        console.error("error: prism_demo_app.exe exited with non-zero status:", r.status);
        process.exit(1);
      }
      const line = (r.stdout || "").split(/\r?\n/).find((l) => l.includes("WINDOWS_DEMO_SMOKE_PASS"));
      if (!line) {
        console.error("error: missing WINDOWS_DEMO_SMOKE_PASS in prism_demo_app.exe output");
        process.exit(1);
      }
      const kv = {};
      for (const tok of line.trim().split(/\s+/)) {
        const idx = tok.indexOf("=");
        if (idx > 0) kv[tok.slice(0, idx)] = tok.slice(idx + 1);
      }
      const mustIntGte = (k, min) => {
        const v = Number.parseInt(kv[k], 10);
        if (!Number.isFinite(v) || v < min) {
          console.error(`error: expected ${k} >= ${min}, got ${kv[k]}`);
          process.exit(1);
        }
      };
      const mustEq = (k, exp) => {
        if (kv[k] !== String(exp)) {
          console.error(`error: expected ${k}=${exp}, got ${kv[k]}`);
          process.exit(1);
        }
      };
      mustIntGte("frames", 3);
      mustIntGte("backing_draws", 1);
      mustIntGte("blink_ticks", 1);
      mustIntGte("image_draws", 1);
      mustEq("timed_out", 0);
      mustEq("moonbit_init", 1);
      mustEq("active_sessions", 0);
      mustEq("active_windows", 0);
      mustEq("hmenu_live", 0);
      mustEq("haccel_live", 0);
      mustEq("drop_target_live", 0);
      mustEq("uia_live", 0);
      mustEq("dw_live", 0);
      mustEq("image_live", 0);
      mustEq("solid_brush_live", 0);
      mustEq("swapchain_live", 0);
      mustEq("runtime_clean", 1);
      const rcParts = (kv["bytes_rc"] || "").split("/");
      if (rcParts.length !== 2 || !rcParts[0] || rcParts[0] !== rcParts[1]) {
        console.error(`error: unbalanced bytes_rc=${kv["bytes_rc"]}`);
        process.exit(1);
      }
    ' "$WIN_DEMO_EXE_POSIX" "$log_path" "$@"
  }

  run_windows_demo_smoke "AUTO/DXGI" "$OUT_DIR/windows_demo_smoke_auto.log" \
    --smoke-exit-after-frames 3 --blink-ms 40
  run_windows_demo_smoke "WIC/GDI-fallback+dark" "$OUT_DIR/windows_demo_smoke_wic.log" \
    --backend wic --dark --width 900 --height 600 --smoke-exit-after-frames 3 --blink-ms 40
else
  # Non-Windows development/CI host: run Windows header syntax & static protocol/N-03 boundary checks.
  echo "==> [native-hosts] Running non-Windows static & protocol checks for platforms/windows/..."
  if grep -rnE '#[[:space:]]*include[[:space:]]*<([Cc]ocoa/|[Aa]pp[Kk]it/|[Cc]ore[Tt]ext/|[Mm]etal/)' "$ROOT_DIR/platforms/windows"; then
    echo "error: platforms/windows must not include macOS headers" >&2
    exit 1
  fi

  WIN_CC=""
  for cand in clang gcc cc; do
    if command -v "$cand" >/dev/null 2>&1; then
      WIN_CC="$cand"
      break
    fi
  done
  if [[ -n "$WIN_CC" ]]; then
    WIN_C_PROBE="$OUT_DIR/win_header_probe.c"
    cat >"$WIN_C_PROBE" <<'EOF'
#include "prism_windows_host.h"
#include "prism_windows_text.h"
#include "prism_windows_a11y.h"
#include "prism_windows_menu.h"
#include "prism_windows_dnd.h"
int prism_win_c_probe(void) { return PRISM_OK; }
EOF
    "$WIN_CC" -std=c11 -Wall -Wextra -Werror -fsyntax-only \
      -I"$ROOT_DIR/platforms/shared" -I"$ROOT_DIR/platforms/windows" -I"$ROOT_DIR/src/spine_native" \
      "$WIN_C_PROBE"
  fi

  WIN_CXX=""
  for cand in clang++ g++ c++; do
    if command -v "$cand" >/dev/null 2>&1; then
      WIN_CXX="$cand"
      break
    fi
  done
  if [[ -n "$WIN_CXX" ]]; then
    WIN_CXX_PROBE="$OUT_DIR/win_header_probe.cpp"
    cat >"$WIN_CXX_PROBE" <<'EOF'
#include "prism_windows_host.h"
#include "prism_windows_text.h"
#include "prism_windows_a11y.h"
#include "prism_windows_menu.h"
#include "prism_windows_dnd.h"
int main() { return PRISM_OK; }
EOF
    "$WIN_CXX" -std=c++17 -Wall -Wextra -Werror -fsyntax-only \
      -I"$ROOT_DIR/platforms/shared" -I"$ROOT_DIR/platforms/windows" -I"$ROOT_DIR/src/spine_native" \
      "$WIN_CXX_PROBE"
  fi

  # Verify N-03 (no Clear() inside incremental rasterize_commit_to_backing) and real Win32/D2D/DWrite/WARP/UIAutomation APIs.
  node -e '
    const fs = require("fs");
    const hostSrc = fs.readFileSync(process.argv[1], "utf8");
    const textSrc = fs.readFileSync(process.argv[2], "utf8");
    const a11ySrc = fs.readFileSync(process.argv[3], "utf8");
    const menuSrc = fs.readFileSync(process.argv[4], "utf8");
    const dndSrc = fs.readFileSync(process.argv[5], "utf8");
    const testSrc = fs.readFileSync(process.argv[6], "utf8");
    const demoSrc = fs.readFileSync(process.argv[7], "utf8");
    const start = hostSrc.indexOf("static int32_t rasterize_commit_to_backing(");
    const end = hostSrc.indexOf("/* ---- C11 vtable callbacks", start);
    if (start < 0 || end <= start) {
      console.error("error: cannot locate rasterize_commit_to_backing in prism_windows_host.cpp");
      process.exit(1);
    }
    const fnBody = hostSrc.slice(start, end);
    if (/->\s*Clear\s*\(/.test(fnBody)) {
      console.error("error: N-03 violation — ID2D1RenderTarget::Clear() found inside incremental rasterize_commit_to_backing");
      process.exit(1);
    }
    const requiredHost = [
      "CreateWindowExW",
      "D3D_DRIVER_TYPE_WARP",
      "CreateGeometryGroup",
      "D2D1_FILL_MODE_WINDING",
      "FillGeometry",
      "SetProcessDpiAwarenessContext",
      "DPI_AWARENESS_CONTEXT_PER_MONITOR_AWARE_V2",
      "WM_ENTERSIZEMOVE",
      "WM_EXITSIZEMOVE",
      "WM_SIZING",
      "WM_SIZE",
      "WM_DPICHANGED",
      "DXGI_ERROR_DEVICE_REMOVED",
      "D2DERR_RECREATE_TARGET",
      "D2D1_ANTIALIAS_MODE_ALIASED",
      "prism_bridge_window_create",
      "prism_bridge_window_ack_frame",
      "prism_bridge_window_reject_frame",
      "prism_bridge_window_surface_lost",
      "prism_text_pool_stage_candidate",
      "prism_text_pool_commit_candidate_async",
      "prism_text_pool_finish_gpu_flight",
      /* Q-05 Windows exoskeleton: IMM32 thin layer, keyboard, wheel, capture, leave, clipboard */
      "imm.h",
      "ImmGetContext",
      "ImmReleaseContext",
      "ImmGetCompositionStringW",
      "ImmSetCandidateWindow",
      "WM_IME_STARTCOMPOSITION",
      "WM_IME_COMPOSITION",
      "WM_IME_ENDCOMPOSITION",
      "GCS_COMPSTR",
      "GCS_CURSORPOS",
      "GCS_RESULTSTR",
      "WM_KEYDOWN",
      "WM_KEYUP",
      "WM_CHAR",
      "WM_MOUSEWHEEL",
      "WM_MOUSEHWHEEL",
      "SetCapture",
      "ReleaseCapture",
      "WM_CAPTURECHANGED",
      "TrackMouseEvent",
      "TME_LEAVE",
      "WM_MOUSELEAVE",
      "CF_UNICODETEXT",
      "OpenClipboard",
      "SetClipboardData",
      "GetClipboardData",
      "PRISM_PLATFORM_WINDOWS",
      "prism_bridge_window_set_interaction_callbacks",
      "prism_bridge_window_set_platform",
      "prism_bridge_window_query_interaction_state",
      "prism_bridge_window_query_workspace_snapshot",
      /* Q-06 Windows UIAutomation integration */
      "prism_windows_a11y.h",
      "WM_GETOBJECT",
      "UiaRootObjectId",
      "prism_bridge_window_set_a11y_callbacks",
      "prism_windows_a11y_handle_wm_getobject",
      "prism_windows_a11y_flush_notifications",
      "prism_windows_a11y_teardown_tree",
      "prism_windows_a11y_destroy",
      /* Q-07 Windows native HMENU/HACCEL & COM IDropTarget integration */
      "prism_windows_menu.h",
      "prism_windows_dnd.h",
      "WM_COMMAND",
      "SetMenu",
      "AdjustWindowRectExForDpi",
      "prism_bridge_window_set_shell_callbacks",
      "prism_windows_menu_handle_wm_command",
      "prism_windows_menu_flush",
      "prism_windows_menu_teardown",
      "prism_windows_menu_destroy",
      "prism_windows_dnd_create",
      "prism_windows_dnd_revoke",
      "prism_windows_dnd_destroy",
      /* Lossless @locus M-03 full 17-op D2D1 rasterizer, image pool, brush cache & first-frame platform */
      "d2d1effects.h",
      "CreateGradientStopCollection",
      "CreateLinearGradientBrush",
      "CreateRadialGradientBrush",
      "CreatePathGeometry",
      "D2D1_FILL_MODE_ALTERNATE",
      "CombineWithGeometry",
      "D2D1_COMBINE_MODE_EXCLUDE",
      "CLSID_D2D1GaussianBlur",
      "CLSID_D2D1Blend",
      "CLSID_D2D1Composite",
      "prism_image_pool_init",
      "prism_image_pool_invalidate_all_native",
      "prism_image_pool_deinit",
      "prism_bridge_window_create_with_token",
      "prism_bridge_window_create_app_with_token",
      "prism_bridge_window_create_platform_probe_with_platform",
      "prism_windows_text_draw_with_brush",
      "prism_windows_host_set_text_locale",
      "win_create_tracked_solid_brush",
      "win_release_tracked_solid_brush",
      "win_resolve_active_solid_slot",
      "win_unwind_clips_for_rt",
      /* Onscreen VSync M-03.1 Dual-mode Win32 shell, DXGI Flip-Model, Middle/X-buttons, VSync & Timers */
      "dwmapi.h",
      "DWMWA_USE_IMMERSIVE_DARK_MODE",
      "DwmSetWindowAttribute",
      "WS_VISIBLE",
      "WM_GETMINMAXINFO",
      "WM_MBUTTONDOWN",
      "WM_MBUTTONUP",
      "WM_XBUTTONDOWN",
      "WM_XBUTTONUP",
      "PRISM_MOUSE_BUTTON_MIDDLE",
      "PRISM_MOUSE_BUTTON_BACK",
      "PRISM_MOUSE_BUTTON_FORWARD",
      "IDXGISwapChain1",
      "IDXGIFactory2",
      "CreateSwapChainForHwnd",
      "DXGI_SWAP_EFFECT_FLIP_SEQUENTIAL",
      "DXGI_PRESENT_PARAMETERS",
      "Present1",
      "ResizeBuffers",
      "SetDIBitsToDevice",
      "GetMessageW",
      "TranslateAcceleratorW",
      "DispatchMessageW",
      "SetTimer",
      "KillTimer",
      "WM_TIMER",
      "prism_bridge_window_dispatch_event_only",
      "prism_windows_host_onscreen_config",
      "prism_windows_host_run_loop",
      "prism_windows_host_tick_vsync",
      "prism_windows_host_global_swapchain_live_count",
      /* M-03.1 REQ-02/REQ-04/REQ-05/REQ-06/REQ-07 Windows IME/AltGr/GPU auto-recovery/editor-priority shortcuts/idle timers */
      "VK_PROCESSKEY",
      "WM_SETFOCUS",
      "win_tick_vsync_with_recovery",
      "win_sync_vsync_timer",
      "win_sync_focused_editor_and_blink",
      "prism_windows_is_standard_edit_shortcut",
      "prism_windows_host_should_route_standard_edit_shortcut",
      "prism_windows_host_set_fail_device_recovery_for_test",
      "prism_windows_host_send_win32_focus_change",
      "prism_windows_host_apply_menu_update_for_test",
      /* Q-03 M-01.2 Windows WIC PRMI image decoding & atomic pool upsert */
      "prism_bridge_window_set_image_callbacks",
      "prism_image_pool_upsert_rgba8_with_id",
      "prism_decode_image_update",
      "GUID_WICPixelFormat32bppRGBA",
      "CreateDecoderFromStream",
      "CreateDecoderFromFilename",
      "CreateFormatConverter",
      "prism_windows_host_apply_image_update_for_test",
      "prism_windows_host_get_image_pixel_for_test",
      /* Q-03 M-02.2 Windows monotonic clock VSync, AltGr WM_CHAR suppression & WindowConfig */
      "GetTickCount64",
      "prism_bridge_window_advance_clock",
      "prism_bridge_window_has_active_timers",
      "prism_bridge_window_last_key_handled",
      "prism_windows_host_apply_initial_window_config",
      "prism_windows_host_set_clock_override_ms",
      "suppress_next_altgr_char",
      /* M-03.2 F-04 Windows appearance lifecycle hot-switch & WM_SETTINGCHANGE system dark sync */
      "WM_SETTINGCHANGE",
      "ImmersiveColorSet",
      "prism_bridge_window_set_lifecycle_callbacks",
      "win_window_request_set_window_appearance",
      "win_sync_system_appearance",
      "prism_event_system_appearance_changed",
      /* M-01 REQ-01/REQ-02/N-01 Windows spawn_token, RaiseWindow, FocusNativeSlot & read_only Ctrl+A/C */
      "BringWindowToTop",
      "SetForegroundWindow",
      "has_focused_readonly_editor",
      "win_window_request_open_window_with_token",
      "win_window_request_raise_window",
      "win_window_request_focus_native_slot",
      /* PRISM-P1-01 & PRISM-P1-02 Windows first-frame title/close lifecycle & HIMC dynamic disassociation */
      "ImmAssociateContextEx",
      "IACE_DEFAULT",
      "win_sync_ime_context",
      "win_window_request_set_window_title",
      "win_window_request_close_window",
      "PostMessageW",
      "ime_start_blocked_count",
    ];
    for (const sym of requiredHost) {
      if (!hostSrc.includes(sym)) {
        console.error("error: platforms/windows/prism_windows_host.cpp missing required symbol: " + sym);
        process.exit(1);
      }
    }
    if (/\bGetFocus\s*\(/.test(hostSrc)) {
      console.error("error: REQ-07/D-06 violation — platforms/windows/prism_windows_host.cpp must not poll GetFocus()");
      process.exit(1);
    }
    if (hostSrc.includes("parent_solid_slot") || hostSrc.includes("cur_solid_slot") || hostSrc.includes("&opacity_stack.back()")) {
      console.error("error: DEF-02 violation — raw pointer into reallocatable std::vector opacity_stack forbidden");
      process.exit(1);
    }
    if (hostSrc.includes("prism_bridge_set_host_vtable")) {
      console.error("error: platforms/windows/prism_windows_host.cpp must not use single-global prism_bridge_set_host_vtable");
      process.exit(1);
    }
    if (hostSrc.includes("PRISM_WIN_MAX_TRACKED_IDS")) {
      console.error("error: platforms/windows/prism_windows_host.cpp must dynamically grow tracked text ID arrays (N-03, no fixed 64 cap)");
      process.exit(1);
    }
    const requiredText = [
      "DWriteCreateFactory",
      "CreateTextLayout",
      "DrawTextLayout",
      "->Release()",
      "prism_windows_text_equals_ascii",
      "HitTestTextPosition",
      "HitTestTextRange",
      "HitTestPoint",
      "prism_windows_text_caret_rect",
      "prism_windows_text_selection_rects",
      "prism_windows_text_hit_test_point",
      "prism_windows_text_global_live_count",
      "GetUserDefaultLocaleName",
      "prism_windows_text_set_locale",
      "prism_windows_text_get_locale",
      "prism_windows_text_get_last_used_locale",
      "prism_windows_text_draw_with_brush",
    ];
    for (const sym of requiredText) {
      if (!textSrc.includes(sym)) {
        console.error("error: platforms/windows/prism_windows_text.cpp missing required symbol: " + sym);
        process.exit(1);
      }
    }
    const requiredA11y = [
      "IRawElementProviderSimple",
      "IRawElementProviderFragment",
      "IRawElementProviderFragmentRoot",
      "IInvokeProvider",
      "IValueProvider",
      "IExpandCollapseProvider",
      "IScrollItemProvider",
      "IGridProvider",
      "IGridItemProvider",
      "ITextProvider",
      "ITextRangeProvider",
      "UiaReturnRawElementProvider",
      "UiaHostProviderFromHwnd",
      "UiaRaiseAutomationEvent",
      "UiaDisconnectProvider",
      "UIA_AutomationFocusChangedEventId",
      "UIA_AutomationIdPropertyId",
      "identifier_utf16",
      "UIA_E_ELEMENTNOTAVAILABLE",
      "ClientToScreen",
      "InterlockedIncrement",
      "InterlockedDecrement",
      "prism_a11y_tree_is_exposed",
      "prism_windows_a11y_live_provider_count",
    ];
    for (const sym of requiredA11y) {
      if (!a11ySrc.includes(sym)) {
        console.error("error: platforms/windows/prism_windows_a11y.cpp missing required symbol: " + sym);
        process.exit(1);
      }
    }
    const requiredMenu = [
      "CreateMenu",
      "CreatePopupMenu",
      "InsertMenuItemW",
      "SetMenuItemInfoW",
      "RemoveMenu",
      "DestroyMenu",
      "CreateAcceleratorTableW",
      "DestroyAcceleratorTable",
      "TranslateAcceleratorW",
      "MFS_ENABLED",
      "MFS_GRAYED",
      "MFS_CHECKED",
      "MFS_UNCHECKED",
      "prism_menu_tree_can_invoke_command",
      "prism_menu_tree_is_effectively_enabled",
      "prism_windows_menu_live_hmenu_count",
      "prism_windows_menu_live_haccel_count",
      "prism_windows_host_should_route_standard_edit_shortcut",
    ];
    for (const sym of requiredMenu) {
      if (!menuSrc.includes(sym)) {
        console.error("error: platforms/windows/prism_windows_menu.cpp missing required symbol: " + sym);
        process.exit(1);
      }
    }
    const requiredDnd = [
      "IDropTarget",
      "IDataObject",
      "OleInitialize",
      "OleUninitialize",
      "RegisterDragDrop",
      "RevokeDragDrop",
      "CF_HDROP",
      "CF_UNICODETEXT",
      "DragQueryFileW",
      "ReleaseStgMedium",
      "ScreenToClient",
      "DROPEFFECT_COPY",
      "DROPEFFECT_MOVE",
      "DROPEFFECT_NONE",
      "InterlockedIncrement",
      "InterlockedDecrement",
      "prism_windows_dnd_live_drop_target_count",
    ];
    for (const sym of requiredDnd) {
      if (!dndSrc.includes(sym)) {
        console.error("error: platforms/windows/prism_windows_dnd.cpp missing required symbol: " + sym);
        process.exit(1);
      }
    }
    const requiredTests = [
      "WINDOWS_HOST_PASS",
      "hmenu_live=",
      "haccel_live=",
      "drop_target_live=",
      "uia_live=",
      "dw_live=",
      "PRISM_APP_KIND_DPI_SEAM_TEST",
      "PRISM_APP_KIND_LIFECYCLE_PROBE",
      "PRISM_APP_KIND_WORKSPACE",
      "prism_windows_host_trigger_dpi_changed",
      "prism_windows_host_inject_device_removed",
      "prism_windows_host_recover_device",
      "prism_windows_host_finish_gpu_flights",
      "prism_windows_host_close_window",
      "prism_windows_host_set_imm_ops",
      "prism_windows_host_send_win32_ime_composition",
      "prism_windows_host_send_win32_mouse_wheel",
      "prism_windows_host_send_win32_key_down",
      "prism_windows_host_send_win32_char",
      "prism_windows_host_query_workspace_snapshot",
      "WM_GETOBJECT",
      "UiaRootObjectId",
      "IRawElementProviderFragmentRoot",
      "IInvokeProvider",
      "IValueProvider",
      "IExpandCollapseProvider",
      "IScrollItemProvider",
      "IGridProvider",
      "ITextProvider",
      "UIA_E_ELEMENTNOTAVAILABLE",
      "prism_windows_a11y_live_provider_count",
      "GetMenuItemInfoW",
      "prism_windows_host_translate_accelerator",
      "prism_windows_host_send_win32_menu_command",
      "prism_windows_host_get_drop_target",
      "prism_windows_menu_live_hmenu_count",
      "prism_windows_menu_live_haccel_count",
      "prism_windows_dnd_live_drop_target_count",
      "CF_HDROP",
      "DROPFILES",
      "3840.0",
      "psapi.h",
      "PROCESS_MEMORY_COUNTERS_EX",
      "GetProcessMemoryInfo",
      "ENDURANCE_200_WINDOWS_PASS",
      "test_m02_windows_endurance_200_rounds_and_memory_steady_state",
      "test_custom_app_root_entry_windows",
      "test_m03_first_frame_platform_windows_probe",
      "test_m03_gradients_linear_and_radial_fill_and_stroke",
      "test_m03_vector_path_fill_rules_curves_and_clip_path",
      "test_m03_box_shadow_outer_and_inset",
      "test_m03_def01_partial_damage_distant_and_transformed_shadows",
      "test_m03_stroke_alignment_center_inside_outside",
      "test_m03_draw_image_fits_crop_radii_device_loss_and_pool_lifecycle",
      "test_m03_blend_modes_opacity_layer",
      "test_m03_solid_brush_cache_and_directwrite_locales",
      "test_m03_def02_nested_blend_layers_and_unbalanced_clips",
      "solid_brushes=",
      "image_live=",
      "solid_brush_live=",
      "swapchain_live=",
      "test_m03_windows_onscreen_shell_minmax_dark_mode_and_dxgi_present",
      "test_m03_windows_onscreen_gdi_fallback_wic_orientation_and_wm_paint",
      "test_m03_windows_middle_and_xbuttons_wndproc_mapping",
      "test_m03_windows_vsync_100_mouse_move_coalescing_capture_and_live_resize",
      "test_m03_windows_run_loop_getmessage_vsync_and_caret_blink_settimer",
      "test_m03_windows_post_onscreen_headless_compatibility",
      "test_m01_windows_workspace_phase2_showcase_pixels_and_interactions",
      "test_m03_1_req02_windows_altgr_processkey_and_vsync_pointer_move_capture",
      "test_m03_1_req04_windows_vsync_ime_candidate_sync_after_render_frame",
      "test_m03_1_req05_windows_run_loop_device_loss_auto_recovery",
      "test_m03_1_req06_windows_focus_priority_standard_edit_shortcuts",
      "test_m03_1_req07_windows_idle_vsync_and_caret_blink_focus_gating",
      "test_m01_2_windows_wic_prmi_decode_update_scope_and_errors",
      "test_m01_2_windows_workspace_zero_manual_preregister_icon",
      "test_m02_2_windows_monotonic_clock_tooltip_smooth_scroll_and_idle_convergence",
      "test_m02_2_windows_altgr_shortcut_suppresses_wm_char_and_unbound_passes_through",
      "test_m02_2_windows_external_root_and_initial_window_config_passthrough",
      "UIA_AutomationIdPropertyId",
      "test_m04_windows_a11y_automation_id_roundtrip_unicode_update_and_teardown",
      "test_m02_1_f03_windows_user_timers_debouncer_scope_unmount_and_idle_pump",
      "test_m03_2_f04_windows_appearance_hot_switch_wm_settingchange_and_dedup",
      "test_m01_windows_spawn_token_raise_window_and_readonly_editor_collab",
      "test_m02_1_req05_windows_dual_keyless_editors_direct_click_ime_cancel",
      "NI_COMPOSITIONSTR",
      "CPS_CANCEL",
    ];
    for (const sym of requiredTests) {
      if (!testSrc.includes(sym)) {
        console.error("error: platforms/windows/test_windows_host.cpp missing required symbol: " + sym);
        process.exit(1);
      }
    }
    const requiredDemo = [
      "PRISM_APP_KIND_CUSTOM",
      "--smoke-exit-after-frames",
      "PRISM_WORKSPACE_ACTION_FOCUS_EDITOR",
      "prism_windows_host_onscreen_config",
      "prism_windows_host_run_loop",
      "prism_windows_host_global_swapchain_live_count",
      "prism_bridge_query_initial_window_config",
      "prism_windows_host_apply_initial_window_config",
      "WINDOWS_DEMO_SMOKE_PASS",
    ];
    for (const sym of requiredDemo) {
      if (!demoSrc.includes(sym)) {
        console.error("error: platforms/windows/prism_demo_app.cpp missing required symbol: " + sym);
        process.exit(1);
      }
    }
  ' "$ROOT_DIR/platforms/windows/prism_windows_host.cpp" \
    "$ROOT_DIR/platforms/windows/prism_windows_text.cpp" \
    "$ROOT_DIR/platforms/windows/prism_windows_a11y.cpp" \
    "$ROOT_DIR/platforms/windows/prism_windows_menu.cpp" \
    "$ROOT_DIR/platforms/windows/prism_windows_dnd.cpp" \
    "$ROOT_DIR/platforms/windows/test_windows_host.cpp" \
    "$ROOT_DIR/platforms/windows/prism_demo_app.cpp"
  echo "==> [native-hosts] Windows static & protocol boundary checks passed (WINDOWS_STATIC_OK)."
fi

# 8. Out-of-repo ($TMPDIR) multi-package moon.mod external consumer end-to-end integration test (REQ-06).
echo "==> [native-hosts] Running out-of-repo multi-package moon.mod external consumer integration test..."
EXT_APP_SCRIPT="$ROOT_DIR/scripts/test-external-app.sh"
if [[ ! -s "$EXT_APP_SCRIPT" ]]; then
  echo "error: missing required external consumer integration script: $EXT_APP_SCRIPT" >&2
  exit 1
fi
EXT_APP_LOG="$OUT_DIR/external_app_integration.log"
bash "$EXT_APP_SCRIPT" | tee "$EXT_APP_LOG"
if ! grep -Fq "EXTERNAL_APP_INTEGRATION_PASS" "$EXT_APP_LOG"; then
  echo "error: external consumer integration test did not report EXTERNAL_APP_INTEGRATION_PASS" >&2
  exit 1
fi

echo "==> [native-hosts] All requested native host checks passed."
