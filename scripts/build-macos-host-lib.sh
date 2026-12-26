#!/usr/bin/env bash
set -euo pipefail

export PATH="$HOME/.moon/bin:$PATH"
if ! command -v node >/dev/null 2>&1 && [[ -d "$HOME/.nvm/versions/node" ]]; then
  LATEST_NODE_DIR="$(find "$HOME/.nvm/versions/node" -mindepth 1 -maxdepth 1 -type d | sort -V | tail -n 1)"
  if [[ -n "$LATEST_NODE_DIR" ]]; then
    export PATH="$LATEST_NODE_DIR/bin:$PATH"
  fi
fi

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd -P)"
DEFAULT_PRISM_ROOT="$(cd "$SCRIPT_DIR/.." && pwd -P)"

usage() {
  cat <<'EOF'
Usage: bash scripts/build-macos-host-lib.sh [options]

Builds a content-addressed cached macOS Prism host static library
(`libprism_macos_host.a`, containing all shared C11 + macOS Objective-C host
objects, excluding `prism_demo_app.m`) or prints single-source compiler/linker
flags for external embedded/headless macOS hosts.

Actions (specify exactly one):
  --out-lib <path>       Build (or copy from cache) static archive to <path>
  --print-cflags         Print include flags (`-I...`) for compiling against Prism headers
  --print-ldflags        Print macOS system `-framework ... -lm` linker flags

Optional options:
  --prism-root <dir>     Path to fluxionlab/prism repository (default: repo containing this script)
  --cache-dir <dir>      Content-addressed cache directory (default: <prism-root>/_build/macos-host-lib-cache)
  --force                Bypass cache lookup and force clean rebuild (with --out-lib)
  -h, --help             Show this help message
EOF
}

OUT_LIB=""
PRINT_CFLAGS=0
PRINT_LDFLAGS=0
PRISM_ROOT="$DEFAULT_PRISM_ROOT"
CACHE_DIR=""
FORCE=0

require_value() {
  if [[ $# -lt 2 || -z "$2" ]]; then
    echo "error: missing value for option $1" >&2
    exit 2
  fi
}

while [[ $# -gt 0 ]]; do
  case "$1" in
    -h|--help)
      usage
      exit 0
      ;;
    --out-lib)
      require_value "$@"
      OUT_LIB="$2"
      shift 2
      ;;
    --print-cflags)
      PRINT_CFLAGS=1
      shift
      ;;
    --print-ldflags)
      PRINT_LDFLAGS=1
      shift
      ;;
    --prism-root)
      require_value "$@"
      PRISM_ROOT="$2"
      shift 2
      ;;
    --cache-dir)
      require_value "$@"
      CACHE_DIR="$2"
      shift 2
      ;;
    --force)
      FORCE=1
      shift
      ;;
    *)
      echo "error: unknown option: $1 (use --help for usage)" >&2
      exit 2
      ;;
  esac
done

ACTION_COUNT=0
[[ -n "$OUT_LIB" ]] && ACTION_COUNT=$((ACTION_COUNT + 1))
[[ "$PRINT_CFLAGS" -eq 1 ]] && ACTION_COUNT=$((ACTION_COUNT + 1))
[[ "$PRINT_LDFLAGS" -eq 1 ]] && ACTION_COUNT=$((ACTION_COUNT + 1))

if [[ "$ACTION_COUNT" -eq 0 ]]; then
  echo "error: specify one of --out-lib <path>, --print-cflags, or --print-ldflags (use --help)" >&2
  exit 2
fi
if [[ "$ACTION_COUNT" -gt 1 ]]; then
  echo "error: --out-lib, --print-cflags, and --print-ldflags are mutually exclusive" >&2
  exit 2
fi

HOST_OS="$(uname -s 2>/dev/null || echo unknown)"
if [[ "$HOST_OS" != "Darwin" ]]; then
  echo "error: scripts/build-macos-host-lib.sh must be run on macOS (current OS: $HOST_OS)" >&2
  exit 1
fi

if [[ ! -d "$PRISM_ROOT" ]]; then
  echo "error: --prism-root directory does not exist: $PRISM_ROOT" >&2
  exit 1
fi
PRISM_ROOT="$(cd "$PRISM_ROOT" && pwd -P)"

LINK_FRAMEWORKS=(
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

if [[ "$PRINT_LDFLAGS" -eq 1 ]]; then
  printf '%s\n' "${LINK_FRAMEWORKS[*]}"
  exit 0
fi

MOON_BIN="$(command -v moon || true)"
if [[ -z "$MOON_BIN" ]]; then
  echo "error: required tool 'moon' not found in PATH" >&2
  exit 1
fi
MOON_INCLUDE="$(cd "$(dirname "$MOON_BIN")/.." && pwd -P)/include"
if [[ ! -f "$MOON_INCLUDE/moonbit.h" ]]; then
  echo "error: moonbit.h not found at $MOON_INCLUDE/moonbit.h" >&2
  exit 1
fi

format_shell_flag() {
  local tok="$1"
  if [[ "$tok" =~ ^[A-Za-z0-9_./:@%+=,-]+$ ]]; then
    printf '%s' "$tok"
  else
    printf '%q' "$tok"
  fi
}

INCLUDE_FLAGS=(
  "-I$MOON_INCLUDE"
  "-I$PRISM_ROOT/platforms/shared"
  "-I$PRISM_ROOT/platforms/macos"
  "-I$PRISM_ROOT/src/spine_native"
)

if [[ "$PRINT_CFLAGS" -eq 1 ]]; then
  out=""
  for flag in "${INCLUDE_FLAGS[@]}"; do
    formatted="$(format_shell_flag "$flag")"
    if [[ -n "$out" ]]; then
      out="$out $formatted"
    else
      out="$formatted"
    fi
  done
  printf '%s\n' "$out"
  exit 0
fi

if [[ -d "$OUT_LIB" ]]; then
  echo "error: --out-lib path must be a file, not a directory: $OUT_LIB" >&2
  exit 2
fi

for tool in clang ar ranlib shasum; do
  if ! command -v "$tool" >/dev/null 2>&1; then
    echo "error: required tool '$tool' not found in PATH" >&2
    exit 1
  fi
done

SHARED_SRCS=(
  "$PRISM_ROOT/platforms/shared/prism_wire.c"
  "$PRISM_ROOT/platforms/shared/prism_a11y_tree.c"
  "$PRISM_ROOT/platforms/shared/prism_menu_tree.c"
  "$PRISM_ROOT/platforms/shared/prism_text_pool.c"
  "$PRISM_ROOT/platforms/shared/prism_image_pool.c"
  "$PRISM_ROOT/platforms/shared/prism_native_slot_tree.c"
  "$PRISM_ROOT/platforms/shared/prism_spine_bridge.c"
)

MACOS_SRCS=(
  "$PRISM_ROOT/platforms/macos/prism_macos_text.m"
  "$PRISM_ROOT/platforms/macos/prism_macos_a11y.m"
  "$PRISM_ROOT/platforms/macos/prism_macos_menu.m"
  "$PRISM_ROOT/platforms/macos/prism_macos_video.m"
  "$PRISM_ROOT/platforms/macos/prism_macos_host.m"
  "$PRISM_ROOT/platforms/macos/prism_macos_app.m"
)

for src in "${SHARED_SRCS[@]}" "${MACOS_SRCS[@]}"; do
  if [[ ! -s "$src" ]]; then
    echo "error: missing required Prism host source file: $src" >&2
    exit 1
  fi
done

HEADER_FILES=(
  "$MOON_INCLUDE/moonbit.h"
  "$PRISM_ROOT/src/spine_native/spine_abi.h"
)
while IFS= read -r hdr; do
  HEADER_FILES+=("$hdr")
done < <(find "$PRISM_ROOT/platforms/shared" "$PRISM_ROOT/platforms/macos" -maxdepth 1 -name '*.h' | LC_ALL=C sort)

for hdr in "${HEADER_FILES[@]}"; do
  if [[ ! -s "$hdr" ]]; then
    echo "error: missing required Prism header file: $hdr" >&2
    exit 1
  fi
done

COMMON_FLAGS=(
  -O2
  -Wall
  -Wextra
  -Werror
  -fwrapv
  -fno-strict-aliasing
  -ffp-contract=off
  "${INCLUDE_FLAGS[@]}"
)

CLANG_VER="$(clang --version)"
HOST_ARCH="$(uname -m 2>/dev/null || echo unknown)"
SDK_VER="$(xcrun --show-sdk-version 2>/dev/null || echo unknown)"

CACHE_KEY="$({
  printf 'recipe=prism-macos-host-lib-v1\n'
  printf 'arch=%s\n' "$HOST_ARCH"
  printf 'sdk=%s\n' "$SDK_VER"
  printf 'clang_version=%s\n' "$CLANG_VER"
  printf 'c_flags=-std=c11 -O2 -Wall -Wextra -Werror -fwrapv -fno-strict-aliasing -ffp-contract=off\n'
  printf 'm_flags=-fobjc-arc -O2 -Wall -Wextra -Werror -fwrapv -fno-strict-aliasing -ffp-contract=off\n'
  for f in "${SHARED_SRCS[@]}" "${MACOS_SRCS[@]}" "${HEADER_FILES[@]}"; do
    rel="$f"
    if [[ "$f" == "$PRISM_ROOT/"* ]]; then
      rel="prism/${f#"$PRISM_ROOT/"}"
    elif [[ "$f" == "$MOON_INCLUDE/"* ]]; then
      rel="moon/${f#"$MOON_INCLUDE/"}"
    fi
    digest="$(shasum -a 256 "$f" | awk '{print $1}')"
    printf '%s  %s\n' "$digest" "$rel"
  done
} | shasum -a 256 | awk '{print $1}')"

if [[ -z "$CACHE_DIR" ]]; then
  CACHE_DIR="$PRISM_ROOT/_build/macos-host-lib-cache"
fi
mkdir -p "$CACHE_DIR"
CACHE_DIR="$(cd "$CACHE_DIR" && pwd -P)"

CACHED_LIB="$CACHE_DIR/libprism_macos_host-${CACHE_KEY}.a"
OUT_LIB_DIR="$(dirname "$OUT_LIB")"
OUT_LIB_BASE="$(basename "$OUT_LIB")"
mkdir -p "$OUT_LIB_DIR"
OUT_LIB_ABS="$(cd "$OUT_LIB_DIR" && pwd -P)/$OUT_LIB_BASE"

TOTAL_OBJS=$((${#SHARED_SRCS[@]} + ${#MACOS_SRCS[@]}))

if [[ "$FORCE" -eq 0 && -s "$CACHED_LIB" ]]; then
  if [[ ! "$CACHED_LIB" -ef "$OUT_LIB_ABS" ]]; then
    TMP_COPY="${OUT_LIB_ABS}.tmp.$$"
    cp "$CACHED_LIB" "$TMP_COPY"
    mv -f "$TMP_COPY" "$OUT_LIB_ABS"
  fi
  echo "MACOS_HOST_LIB_OK lib=$OUT_LIB_ABS cache=hit key=$CACHE_KEY objects=$TOTAL_OBJS"
  exit 0
fi

TMP_BUILD_DIR="$(mktemp -d "${TMPDIR:-/tmp}/prism-macos-host-lib-XXXXXX")"
cleanup() {
  rm -rf "$TMP_BUILD_DIR"
}
trap cleanup EXIT

OBJS=()
for src in "${SHARED_SRCS[@]}"; do
  obj="$TMP_BUILD_DIR/$(basename "${src%.c}.o")"
  clang -std=c11 "${COMMON_FLAGS[@]}" -c "$src" -o "$obj"
  OBJS+=("$obj")
done

for src in "${MACOS_SRCS[@]}"; do
  obj="$TMP_BUILD_DIR/$(basename "${src%.m}.o")"
  clang -fobjc-arc "${COMMON_FLAGS[@]}" -c "$src" -o "$obj"
  OBJS+=("$obj")
done

TMP_ARCHIVE="$TMP_BUILD_DIR/libprism_macos_host.a"
ar rcs "$TMP_ARCHIVE" "${OBJS[@]}"
ranlib "$TMP_ARCHIVE"

TMP_CACHE_STAGE="$CACHE_DIR/.libprism_macos_host-${CACHE_KEY}.tmp.$$.a"
cp "$TMP_ARCHIVE" "$TMP_CACHE_STAGE"
mv -f "$TMP_CACHE_STAGE" "$CACHED_LIB"

if [[ ! "$CACHED_LIB" -ef "$OUT_LIB_ABS" ]]; then
  TMP_OUT_STAGE="${OUT_LIB_ABS}.tmp.$$"
  cp "$CACHED_LIB" "$TMP_OUT_STAGE"
  mv -f "$TMP_OUT_STAGE" "$OUT_LIB_ABS"
fi

CACHE_STATUS="miss"
if [[ "$FORCE" -eq 1 ]]; then
  CACHE_STATUS="forced"
fi
echo "MACOS_HOST_LIB_OK lib=$OUT_LIB_ABS cache=$CACHE_STATUS key=$CACHE_KEY objects=$TOTAL_OBJS"
