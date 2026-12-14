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
cd "$ROOT_DIR"

HOST_OS="$(uname -s 2>/dev/null || echo unknown)"
PRISM_C11="${PRISM_C11:-}"
PRISM_MACOS="${PRISM_MACOS:-}"
PRISM_WINDOWS="${PRISM_WINDOWS:-}"

OUT_DIR="$ROOT_DIR/_build/native-hosts"
mkdir -p "$OUT_DIR"

# 1. Verify src/spine_native contains no platform-specific OS headers.
if grep -rnE '#[[:space:]]*include[[:space:]]*<([Cc]ocoa/|[Aa]pp[Kk]it/|[Cc]ore[Tt]ext/|[Mm]etal/|windows\.h|d2d1|dwrite|d3d)' src/spine_native; then
  echo "error: src/spine_native must only bind portable ISO C11 stubs (found platform OS header include)" >&2
  exit 1
fi

# 2. Discover MoonBit runtime include directory.
MOON_BIN="$(command -v moon || true)"
if [[ -z "$MOON_BIN" ]]; then
  echo "error: moon binary not found in PATH" >&2
  exit 1
fi
MOON_INCLUDE="$(cd "$(dirname "$MOON_BIN")/.." && pwd)/include"
if [[ ! -f "$MOON_INCLUDE/moonbit.h" ]]; then
  echo "error: moonbit.h not found at $MOON_INCLUDE/moonbit.h" >&2
  exit 1
fi

# 3. Build single release foreign_library archive and discover path via --output-json.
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

if [[ -z "$ARCHIVE_PATH" || ! -s "$ARCHIVE_PATH" ]]; then
  echo "error: native archive not found or empty: $ARCHIVE_PATH" >&2
  exit 1
fi
echo "==> [native-hosts] Discovered archive: $ARCHIVE_PATH"

# 4. On Unix (macOS/Linux), verify archive symbol table has exactly one moonbit_init definition.
if [[ "$HOST_OS" == "Darwin" || "$HOST_OS" == "Linux" ]]; then
  if ! command -v nm >/dev/null 2>&1; then
    echo "error: nm not found in PATH; cannot verify moonbit_init symbol uniqueness" >&2
    exit 1
  fi
  NM_OUT="$OUT_DIR/spine_native_nm.txt"
  nm -g "$ARCHIVE_PATH" >"$NM_OUT"
  INIT_LINES="$(grep -E '^[0-9a-fA-F]+[[:space:]]+[Tt][[:space:]]+_?moonbit_init$' "$NM_OUT" || true)"
  INIT_COUNT="$(printf '%s\n' "$INIT_LINES" | grep -c 'moonbit_init' || true)"
  echo "==> [native-hosts] Archive moonbit_init defined symbol count: $INIT_COUNT"
  if [[ "$INIT_COUNT" -ne 1 ]]; then
    echo "error: expected exactly 1 defined moonbit_init symbol in $ARCHIVE_PATH, found $INIT_COUNT" >&2
    printf '%s\n' "$INIT_LINES" >&2
    exit 1
  fi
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
    "$ROOT_DIR/platforms/shared/prism_text_pool.c"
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
#include "prism_text_pool.h"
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
  if ! grep -Fq "C11_ROUNDTRIP_PASS" "$C11_OUT"; then
    echo "error: C11 roundtrip suite did not report C11_ROUNDTRIP_PASS (zero tests or unexpected output)" >&2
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
    "$ROOT_DIR/platforms/shared/prism_text_pool.c"
    "$ROOT_DIR/platforms/shared/prism_spine_bridge.c"
  )
  MACOS_OBJC_SRCS=(
    "$ROOT_DIR/platforms/macos/prism_macos_text.m"
    "$ROOT_DIR/platforms/macos/prism_macos_host.m"
    "$ROOT_DIR/platforms/macos/test_macos_host.m"
  )
  for src in "${MACOS_SHARED_SRCS[@]}" "${MACOS_OBJC_SRCS[@]}"; do
    if [[ ! -s "$src" ]]; then
      echo "error: PRISM_MACOS missing required host source file: $src" >&2
      exit 1
    fi
  done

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
  MACOS_OBJS=()
  echo "==> [native-hosts] Compiling macOS native host suite (clang -fobjc-arc -Wall -Wextra -Werror)..."
  for src in "${MACOS_SHARED_SRCS[@]}"; do
    obj="$MACOS_OBJ_DIR/$(basename "${src%.c}.o")"
    clang -std=c11 "${MACOS_COMMON_FLAGS[@]}" -c "$src" -o "$obj"
    MACOS_OBJS+=("$obj")
  done
  for src in "${MACOS_OBJC_SRCS[@]}"; do
    obj="$MACOS_OBJ_DIR/$(basename "${src%.m}.o")"
    clang -fobjc-arc "${MACOS_COMMON_FLAGS[@]}" -c "$src" -o "$obj"
    MACOS_OBJS+=("$obj")
  done

  MACOS_BIN="$OUT_DIR/test_macos_host"
  clang -fobjc-arc "${MACOS_OBJS[@]}" "$ARCHIVE_PATH" \
    -framework Cocoa \
    -framework CoreText \
    -framework CoreGraphics \
    -framework CoreFoundation \
    -framework QuartzCore \
    -framework Metal \
    -lm \
    -o "$MACOS_BIN"

  echo "==> [native-hosts] Running macOS headless/offscreen native host pixel & lifecycle suite..."
  MACOS_OUT="$OUT_DIR/macos_host.log"
  "$MACOS_BIN" | tee "$MACOS_OUT"
  if ! grep -Fq "MACOS_HOST_PASS" "$MACOS_OUT"; then
    echo "error: macOS native host suite did not report MACOS_HOST_PASS (zero tests or unexpected output)" >&2
    exit 1
  fi
fi

# 7. Windows native host gate (fails if required and host sources are absent).
if [[ "$PRISM_WINDOWS" == "required" ]]; then
  if [[ ! -d "$ROOT_DIR/platforms/windows" ]] || [[ -z "$(find "$ROOT_DIR/platforms/windows" -maxdepth 2 \( -name '*.cpp' -o -name '*.c' \) -print -quit 2>/dev/null)" ]]; then
    echo "error: PRISM_WINDOWS=required but platforms/windows host sources/tests are not present yet" >&2
    exit 1
  fi
fi

echo "==> [native-hosts] All requested native host checks passed."
