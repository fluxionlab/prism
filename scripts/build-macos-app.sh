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
Usage: bash scripts/build-macos-app.sh [options]

Packages an external MoonBit desktop app consuming fluxionlab/prism into a
standard standalone macOS .app bundle without modifying or forking Prism.

Required options:
  --app-dir <dir>           Path to external moon.mod project directory
  --entry-pkg <pkg>         External entry package import path (e.g. acme/demo/entry)
  --init-fn <fn>            External init function '() -> Unit' (mutually exclusive with --root-fn)
  --root-fn <fn>            External root function '(@app.ViewCtx) -> Unit' (mutually exclusive with --init-fn)
  --app-name <name>         Application bundle name (produces <out-dir>/<app-name>.app)
  --out-dir <dir>           Output directory for the generated .app bundle

Optional options:
  --bundle-id <id>          CFBundleIdentifier (default: com.prism.app.<sanitized-app-name>)
  --executable-name <name>  CFBundleExecutable name (default: sanitized --app-name)
  --version <ver>           Bundle version string (default: 0.1.0)
  --prism-root <dir>        Path to fluxionlab/prism repository (default: repo containing this script)
  --delta-dir <dir>         Path to fluxionlab/delta checkout
  --layout-dir <dir>        Path to fluxionlab/layout checkout
  --locus-dir <dir>         Path to fluxionlab/locus checkout
  --headless-dir <dir>      Path to fluxionlab/headless checkout
  --extra-member <dir>          Additional local moon.work member directory (repeatable)
  --extra-export-pkg <pkg:dir>  Additional MoonBit package whose #export_name symbols are forwarded (repeatable)
  --principal-class <name>      Info.plist NSPrincipalClass (default: NSApplication)
  --extra-native-src <file>     Additional native source (.c/.m/.mm/.cc/.cpp) to compile & link (repeatable)
  --extra-cflags <flags>        Extra compiler flags for --extra-native-src (repeatable)
  --extra-cxxflags <flags>      Extra C++/ObjC++ compiler flags for .mm/.cc/.cpp --extra-native-src only (repeatable)
  --extra-ldflags <flags>       Extra linker flags for final executable (repeatable)
  --custom-main                 Skip built-in prism_demo_app.m (requires >=1 --extra-native-src)
  --keep-temp                   Preserve temporary build workspace for inspection
  -h, --help                Show this help message
EOF
}

APP_DIR=""
ENTRY_PKG=""
INIT_FN=""
ROOT_FN=""
APP_NAME=""
OUT_DIR=""
BUNDLE_ID=""
EXECUTABLE_NAME=""
APP_VERSION="0.1.0"
PRISM_ROOT="$DEFAULT_PRISM_ROOT"
DELTA_DIR_ARG=""
LAYOUT_DIR_ARG=""
LOCUS_DIR_ARG=""
HEADLESS_DIR_ARG=""
EXTRA_MEMBERS=()
EXTRA_EXPORT_PKGS=()
PRINCIPAL_CLASS="NSApplication"
EXTRA_NATIVE_SRCS=()
EXTRA_CFLAGS_RAW=()
EXTRA_CXXFLAGS_RAW=()
EXTRA_LDFLAGS_RAW=()
CUSTOM_MAIN=0
KEEP_TEMP=0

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
    --app-dir)
      require_value "$@"
      APP_DIR="$2"
      shift 2
      ;;
    --entry-pkg)
      require_value "$@"
      ENTRY_PKG="$2"
      shift 2
      ;;
    --init-fn)
      require_value "$@"
      INIT_FN="$2"
      shift 2
      ;;
    --root-fn)
      require_value "$@"
      ROOT_FN="$2"
      shift 2
      ;;
    --app-name)
      require_value "$@"
      APP_NAME="$2"
      shift 2
      ;;
    --out-dir)
      require_value "$@"
      OUT_DIR="$2"
      shift 2
      ;;
    --bundle-id)
      require_value "$@"
      BUNDLE_ID="$2"
      shift 2
      ;;
    --executable-name)
      require_value "$@"
      EXECUTABLE_NAME="$2"
      shift 2
      ;;
    --version)
      require_value "$@"
      APP_VERSION="$2"
      shift 2
      ;;
    --prism-root)
      require_value "$@"
      PRISM_ROOT="$2"
      shift 2
      ;;
    --delta-dir)
      require_value "$@"
      DELTA_DIR_ARG="$2"
      shift 2
      ;;
    --layout-dir)
      require_value "$@"
      LAYOUT_DIR_ARG="$2"
      shift 2
      ;;
    --locus-dir)
      require_value "$@"
      LOCUS_DIR_ARG="$2"
      shift 2
      ;;
    --headless-dir)
      require_value "$@"
      HEADLESS_DIR_ARG="$2"
      shift 2
      ;;
    --extra-member)
      require_value "$@"
      EXTRA_MEMBERS+=("$2")
      shift 2
      ;;
    --extra-export-pkg)
      require_value "$@"
      EXTRA_EXPORT_PKGS+=("$2")
      shift 2
      ;;
    --principal-class)
      require_value "$@"
      PRINCIPAL_CLASS="$2"
      shift 2
      ;;
    --extra-native-src)
      require_value "$@"
      EXTRA_NATIVE_SRCS+=("$2")
      shift 2
      ;;
    --extra-cflags)
      require_value "$@"
      EXTRA_CFLAGS_RAW+=("$2")
      shift 2
      ;;
    --extra-cxxflags)
      require_value "$@"
      EXTRA_CXXFLAGS_RAW+=("$2")
      shift 2
      ;;
    --extra-ldflags)
      require_value "$@"
      EXTRA_LDFLAGS_RAW+=("$2")
      shift 2
      ;;
    --custom-main)
      CUSTOM_MAIN=1
      shift
      ;;
    --keep-temp)
      KEEP_TEMP=1
      shift
      ;;
    *)
      echo "error: unknown option: $1 (use --help for usage)" >&2
      exit 2
      ;;
  esac
done

HOST_OS="$(uname -s 2>/dev/null || echo unknown)"
if [[ "$HOST_OS" != "Darwin" ]]; then
  echo "error: scripts/build-macos-app.sh must be run on macOS (current OS: $HOST_OS)" >&2
  exit 1
fi

if [[ -z "$APP_DIR" || -z "$ENTRY_PKG" || -z "$APP_NAME" || -z "$OUT_DIR" ]]; then
  echo "error: --app-dir, --entry-pkg, --app-name, and --out-dir are required (use --help)" >&2
  exit 2
fi
if [[ -n "$INIT_FN" && -n "$ROOT_FN" ]] || [[ -z "$INIT_FN" && -z "$ROOT_FN" ]]; then
  echo "error: specify exactly one of --init-fn or --root-fn" >&2
  exit 2
fi
if [[ "$APP_NAME" == *"/"* || "$APP_NAME" == *".."* || "$APP_NAME" == "." ]]; then
  echo "error: invalid --app-name '$APP_NAME'" >&2
  exit 2
fi

if [[ -z "$EXECUTABLE_NAME" ]]; then
  EXECUTABLE_NAME="$(printf '%s' "$APP_NAME" | tr -cs 'A-Za-z0-9._-' '_' | sed 's/^_*//;s/_*$//')"
fi
if [[ -z "$EXECUTABLE_NAME" || ! "$EXECUTABLE_NAME" =~ ^[A-Za-z0-9._-]+$ || "$EXECUTABLE_NAME" == "." || "$EXECUTABLE_NAME" == ".." ]]; then
  echo "error: invalid --executable-name '$EXECUTABLE_NAME'" >&2
  exit 2
fi

if [[ -z "$BUNDLE_ID" ]]; then
  SLUG="$(printf '%s' "$APP_NAME" | tr '[:upper:]' '[:lower:]' | tr -cs 'a-z0-9-' '-' | sed 's/^-*//;s/-*$//')"
  [[ -z "$SLUG" ]] && SLUG="app"
  BUNDLE_ID="com.prism.app.$SLUG"
fi
if [[ ! "$BUNDLE_ID" =~ ^[A-Za-z0-9.-]+$ || "$BUNDLE_ID" != *.* ]]; then
  echo "error: invalid --bundle-id '$BUNDLE_ID' (expected reverse-DNS identifier)" >&2
  exit 2
fi
if [[ ! "$APP_VERSION" =~ ^[A-Za-z0-9._-]+$ ]]; then
  echo "error: invalid --version '$APP_VERSION'" >&2
  exit 2
fi
if [[ ! "$PRINCIPAL_CLASS" =~ ^[A-Za-z_][A-Za-z0-9_]*$ ]]; then
  echo "error: invalid --principal-class '$PRINCIPAL_CLASS' (expected valid Objective-C class identifier)" >&2
  exit 2
fi
if [[ "$CUSTOM_MAIN" -eq 1 && "${#EXTRA_NATIVE_SRCS[@]}" -eq 0 ]]; then
  echo "error: --custom-main requires at least one --extra-native-src" >&2
  exit 2
fi

RESOLVED_EXTRA_NATIVE_SRCS=()
NEEDS_CXX=0
for raw_src in ${EXTRA_NATIVE_SRCS[@]+"${EXTRA_NATIVE_SRCS[@]}"}; do
  if [[ ! -f "$raw_src" || ! -r "$raw_src" ]]; then
    echo "error: --extra-native-src file not found or unreadable: $raw_src" >&2
    exit 1
  fi
  case "$raw_src" in
    *.c|*.m)
      ;;
    *.mm|*.cc|*.cpp)
      NEEDS_CXX=1
      ;;
    *)
      echo "error: unsupported --extra-native-src extension '$raw_src' (supported: .c, .m, .mm, .cc, .cpp)" >&2
      exit 2
      ;;
  esac
  src_dir="$(cd "$(dirname "$raw_src")" && pwd -P)"
  RESOLVED_EXTRA_NATIVE_SRCS+=("$src_dir/$(basename "$raw_src")")
done

for tool in moon node clang nm plutil; do
  if ! command -v "$tool" >/dev/null 2>&1; then
    echo "error: required tool '$tool' not found in PATH" >&2
    exit 1
  fi
done
if [[ "$NEEDS_CXX" -eq 1 ]] && ! command -v clang++ >/dev/null 2>&1; then
  echo "error: required tool 'clang++' not found in PATH for C++/ObjC++ --extra-native-src" >&2
  exit 1
fi

PRISM_ROOT="$(cd "$PRISM_ROOT" && pwd -P)"
APP_DIR="$(cd "$APP_DIR" && pwd -P)"
mkdir -p "$OUT_DIR"
OUT_DIR="$(cd "$OUT_DIR" && pwd -P)"

MOON_BIN="$(command -v moon)"
MOON_INCLUDE="$(cd "$(dirname "$MOON_BIN")/.." && pwd -P)/include"
if [[ ! -f "$MOON_INCLUDE/moonbit.h" ]]; then
  echo "error: moonbit.h not found at $MOON_INCLUDE/moonbit.h" >&2
  exit 1
fi

GEN_SCRIPT="$PRISM_ROOT/scripts/gen-external-wrapper.mjs"
AUDIT_SCRIPT="$PRISM_ROOT/scripts/audit-native-symbols.mjs"
SPINE_MBT="$PRISM_ROOT/src/spine_native/spine_native.mbt"
for req_file in "$GEN_SCRIPT" "$AUDIT_SCRIPT" "$SPINE_MBT"; do
  if [[ ! -s "$req_file" ]]; then
    echo "error: missing required Prism file: $req_file" >&2
    exit 1
  fi
done

TMP_BUILD_DIR="$(mktemp -d "${TMPDIR:-/tmp}/prism-macos-app-XXXXXX")"
cleanup() {
  if [[ "$KEEP_TEMP" -eq 1 ]]; then
    echo "==> [build-macos-app] Preserved temporary workspace: $TMP_BUILD_DIR"
  else
    rm -rf "$TMP_BUILD_DIR"
  fi
}
trap cleanup EXIT

WORK_DIR="$TMP_BUILD_DIR/work"
OBJ_DIR="$TMP_BUILD_DIR/objs"
STAGE_DIR="$TMP_BUILD_DIR/stage"
mkdir -p "$WORK_DIR" "$OBJ_DIR" "$STAGE_DIR"

split_shell_flags() {
  local opt_name="$1"
  local raw="$2"
  local out_file="$3"
  node -e '
    const fs = require("fs");
    const [optName, raw, outFile] = process.argv.slice(1);
    const tokens = [];
    let cur = "";
    let inToken = false;
    let quote = null;
    for (let i = 0; i < raw.length; i++) {
      const ch = raw[i];
      if (quote === "\x27") {
        if (ch === "\x27") {
          quote = null;
        } else {
          cur += ch;
        }
        continue;
      }
      if (quote === "\"") {
        if (ch === "\"") {
          quote = null;
        } else if (ch === "\\" && i + 1 < raw.length && /["\\$`]/.test(raw[i + 1])) {
          cur += raw[++i];
        } else {
          cur += ch;
        }
        continue;
      }
      if (/\s/.test(ch)) {
        if (inToken) {
          tokens.push(cur);
          cur = "";
          inToken = false;
        }
        continue;
      }
      inToken = true;
      if (ch === "\x27" || ch === "\"") {
        quote = ch;
      } else if (ch === "\\") {
        if (i + 1 >= raw.length) {
          console.error(`error: trailing backslash in ${optName}: ${raw}`);
          process.exit(2);
        }
        cur += raw[++i];
      } else {
        cur += ch;
      }
    }
    if (quote !== null) {
      console.error(`error: unterminated quote in ${optName}: ${raw}`);
      process.exit(2);
    }
    if (inToken) {
      tokens.push(cur);
    }
    if (tokens.length === 0 || tokens.some((t) => t.length === 0)) {
      console.error(`error: ${optName} must contain only non-empty flags`);
      process.exit(2);
    }
    fs.writeFileSync(outFile, tokens.join("\0") + "\0");
  ' -- "$opt_name" "$raw" "$out_file"
}

EXTRA_CFLAGS=()
EXTRA_CXXFLAGS=()
EXTRA_LDFLAGS=()
FLAG_TOK_FILE="$TMP_BUILD_DIR/flag_tokens.bin"
for raw_flag in ${EXTRA_CFLAGS_RAW[@]+"${EXTRA_CFLAGS_RAW[@]}"}; do
  split_shell_flags "--extra-cflags" "$raw_flag" "$FLAG_TOK_FILE"
  while IFS= read -r -d '' tok; do
    EXTRA_CFLAGS+=("$tok")
  done <"$FLAG_TOK_FILE"
done
for raw_flag in ${EXTRA_CXXFLAGS_RAW[@]+"${EXTRA_CXXFLAGS_RAW[@]}"}; do
  split_shell_flags "--extra-cxxflags" "$raw_flag" "$FLAG_TOK_FILE"
  while IFS= read -r -d '' tok; do
    EXTRA_CXXFLAGS+=("$tok")
  done <"$FLAG_TOK_FILE"
done
for raw_flag in ${EXTRA_LDFLAGS_RAW[@]+"${EXTRA_LDFLAGS_RAW[@]}"}; do
  split_shell_flags "--extra-ldflags" "$raw_flag" "$FLAG_TOK_FILE"
  while IFS= read -r -d '' tok; do
    EXTRA_LDFLAGS+=("$tok")
  done <"$FLAG_TOK_FILE"
done

GEN_ARGS=(
  --prism-root "$PRISM_ROOT"
  --app-dir "$APP_DIR"
  --entry-pkg "$ENTRY_PKG"
  --out-dir "$WORK_DIR"
)
if [[ -n "$INIT_FN" ]]; then
  GEN_ARGS+=(--init-fn "$INIT_FN")
else
  GEN_ARGS+=(--root-fn "$ROOT_FN")
fi
[[ -n "$DELTA_DIR_ARG" ]] && GEN_ARGS+=(--delta-dir "$DELTA_DIR_ARG")
[[ -n "$LAYOUT_DIR_ARG" ]] && GEN_ARGS+=(--layout-dir "$LAYOUT_DIR_ARG")
[[ -n "$LOCUS_DIR_ARG" ]] && GEN_ARGS+=(--locus-dir "$LOCUS_DIR_ARG")
[[ -n "$HEADLESS_DIR_ARG" ]] && GEN_ARGS+=(--headless-dir "$HEADLESS_DIR_ARG")
for em in "${EXTRA_MEMBERS[@]+"${EXTRA_MEMBERS[@]}"}"; do
  GEN_ARGS+=(--extra-member "$em")
done
AUDIT_EXTRA_ARGS=()
for spec in "${EXTRA_EXPORT_PKGS[@]+"${EXTRA_EXPORT_PKGS[@]}"}"; do
  if [[ "$spec" != *:* ]]; then
    echo "error: invalid --extra-export-pkg '$spec' (expected <pkg_import_path>:<pkg_dir>)" >&2
    exit 2
  fi
  pkg_path="${spec%%:*}"
  pkg_dir="${spec#*:}"
  if [[ -z "$pkg_path" || -z "$pkg_dir" ]]; then
    echo "error: invalid --extra-export-pkg '$spec' (expected non-empty <pkg_import_path>:<pkg_dir>)" >&2
    exit 2
  fi
  if [[ ! -d "$pkg_dir" ]]; then
    echo "error: --extra-export-pkg directory does not exist: $pkg_dir" >&2
    exit 1
  fi
  pkg_dir_abs="$(cd "$pkg_dir" && pwd -P)"
  GEN_ARGS+=(--extra-export-pkg "${pkg_path}:${pkg_dir_abs}")
  AUDIT_EXTRA_ARGS+=(--extra-export-pkg "${pkg_path}:${pkg_dir_abs}")
done

assert_archive_audit_output() {
  local out="$1"
  local label="$2"
  if [[ ! "$out" =~ ^moonbit_init=1[[:space:]]exported=([1-9][0-9]*)/([1-9][0-9]*)$ ]] ||
     [[ "${BASH_REMATCH[1]}" != "${BASH_REMATCH[2]}" ]]; then
    echo "error: ${label} returned unexpected or empty symbol audit output: '$out'" >&2
    exit 1
  fi
}

assert_init_only_audit_output() {
  local out="$1"
  local expected="$2"
  local label="$3"
  if [[ "$out" != "moonbit_init=${expected}" ]]; then
    echo "error: ${label} returned unexpected or empty init audit output: '$out' (expected 'moonbit_init=${expected}')" >&2
    exit 1
  fi
}

echo "==> [build-macos-app] Generating thin root foreign_library wrapper..."
GEN_OUT="$(node "$GEN_SCRIPT" "${GEN_ARGS[@]}")"
printf '%s\n' "$GEN_OUT"
if [[ ! "$GEN_OUT" =~ ^WRAPPER_GEN_OK[[:space:]]exports=([1-9][0-9]*)[[:space:]] ]]; then
  echo "error: gen-external-wrapper.mjs returned unexpected or empty output: '$GEN_OUT'" >&2
  exit 1
fi
if [[ ! -s "$WORK_DIR/moon.work" || ! -s "$WORK_DIR/wrapper/moon.mod" || ! -s "$WORK_DIR/wrapper/moon.pkg" || ! -s "$WORK_DIR/wrapper/wrapper.mbt" ]]; then
  echo "error: gen-external-wrapper.mjs did not produce non-empty wrapper files in $WORK_DIR" >&2
  exit 1
fi

echo "==> [build-macos-app] Building single release foreign_library archive..."
bash "$SCRIPT_DIR/invalidate-stale-native-stubs.sh" --source-root "$PRISM_ROOT" --build-root "$WORK_DIR"
BUILD_JSON="$TMP_BUILD_DIR/wrapper_build.json"
if ! (cd "$WORK_DIR" && moon build --target native --release --output-json ./wrapper >"$BUILD_JSON"); then
  cat "$BUILD_JSON" >&2 || true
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
    console.error("error: expected exactly 1 native archive artifact, got " + artifacts.length);
    process.exit(1);
  }
  process.stdout.write(artifacts[0]);
' "$BUILD_JSON")"

if [[ -z "$ARCHIVE_PATH" || ! -s "$ARCHIVE_PATH" ]]; then
  echo "error: wrapper native archive not found or empty: $ARCHIVE_PATH" >&2
  exit 1
fi

ARCHIVE_NM="$TMP_BUILD_DIR/archive_nm.txt"
nm -g "$ARCHIVE_PATH" >"$ARCHIVE_NM"
ARCHIVE_AUDIT="$(node "$AUDIT_SCRIPT" --mode nm --spine-mbt "$SPINE_MBT" --symbols-file "$ARCHIVE_NM" "${AUDIT_EXTRA_ARGS[@]+"${AUDIT_EXTRA_ARGS[@]}"}")"
assert_archive_audit_output "$ARCHIVE_AUDIT" "archive symbol audit (nm)"
echo "==> [build-macos-app] Archive symbol audit OK: $ARCHIVE_AUDIT"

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
if [[ "$CUSTOM_MAIN" -eq 0 ]]; then
  MACOS_SRCS+=("$PRISM_ROOT/platforms/macos/prism_demo_app.m")
fi
for src in "${SHARED_SRCS[@]}" "${MACOS_SRCS[@]}"; do
  if [[ ! -s "$src" ]]; then
    echo "error: missing required Prism host source file: $src" >&2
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
  -I"$MOON_INCLUDE"
  -I"$PRISM_ROOT/platforms/shared"
  -I"$PRISM_ROOT/platforms/macos"
  -I"$PRISM_ROOT/src/spine_native"
)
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

echo "==> [build-macos-app] Compiling macOS native host & launcher..."
OBJS=()
for src in "${SHARED_SRCS[@]}"; do
  obj="$OBJ_DIR/$(basename "${src%.c}.o")"
  clang -std=c11 "${COMMON_FLAGS[@]}" -c "$src" -o "$obj"
  OBJS+=("$obj")
done
for src in "${MACOS_SRCS[@]}"; do
  obj="$OBJ_DIR/$(basename "${src%.m}.o")"
  clang -fobjc-arc "${COMMON_FLAGS[@]}" -c "$src" -o "$obj"
  OBJS+=("$obj")
done

EXTRA_SRC_IDX=0
for src in ${RESOLVED_EXTRA_NATIVE_SRCS[@]+"${RESOLVED_EXTRA_NATIVE_SRCS[@]}"}; do
  base="$(basename "$src")"
  safe_stem="$(printf '%s' "${base%.*}" | tr -cs 'A-Za-z0-9._-' '_' | sed 's/^_*//;s/_*$//')"
  [[ -z "$safe_stem" ]] && safe_stem="src"
  prefix="$(printf 'extra_%03d' "$EXTRA_SRC_IDX")"
  obj="$OBJ_DIR/${prefix}_${safe_stem}.o"
  case "$src" in
    *.c)
      clang -std=c11 "${COMMON_FLAGS[@]}" ${EXTRA_CFLAGS[@]+"${EXTRA_CFLAGS[@]}"} -c "$src" -o "$obj"
      ;;
    *.m)
      clang -fobjc-arc "${COMMON_FLAGS[@]}" ${EXTRA_CFLAGS[@]+"${EXTRA_CFLAGS[@]}"} -c "$src" -o "$obj"
      ;;
    *.mm)
      clang++ -std=c++17 -fobjc-arc "${COMMON_FLAGS[@]}" ${EXTRA_CFLAGS[@]+"${EXTRA_CFLAGS[@]}"} ${EXTRA_CXXFLAGS[@]+"${EXTRA_CXXFLAGS[@]}"} -c "$src" -o "$obj"
      ;;
    *.cc|*.cpp)
      clang++ -std=c++17 "${COMMON_FLAGS[@]}" ${EXTRA_CFLAGS[@]+"${EXTRA_CFLAGS[@]}"} ${EXTRA_CXXFLAGS[@]+"${EXTRA_CXXFLAGS[@]}"} -c "$src" -o "$obj"
      ;;
  esac
  OBJS+=("$obj")
  EXTRA_SRC_IDX=$((EXTRA_SRC_IDX + 1))
done

STAGED_BUNDLE="$STAGE_DIR/$APP_NAME.app"
STAGED_CONTENTS="$STAGED_BUNDLE/Contents"
STAGED_MACOS_DIR="$STAGED_CONTENTS/MacOS"
STAGED_RESOURCES_DIR="$STAGED_CONTENTS/Resources"
STAGED_EXEC="$STAGED_MACOS_DIR/$EXECUTABLE_NAME"
STAGED_PLIST="$STAGED_CONTENTS/Info.plist"
mkdir -p "$STAGED_MACOS_DIR" "$STAGED_RESOURCES_DIR"

LINK_CXX_FLAGS=()
if [[ "$NEEDS_CXX" -eq 1 ]]; then
  LINK_CXX_FLAGS+=(-lc++)
fi

echo "==> [build-macos-app] Linking standalone executable..."
clang -fobjc-arc "${OBJS[@]}" "$ARCHIVE_PATH" "${LINK_FRAMEWORKS[@]}" \
  ${LINK_CXX_FLAGS[@]+"${LINK_CXX_FLAGS[@]}"} \
  ${EXTRA_LDFLAGS[@]+"${EXTRA_LDFLAGS[@]}"} \
  -o "$STAGED_EXEC"
chmod +x "$STAGED_EXEC"

BIN_NM="$TMP_BUILD_DIR/binary_nm.txt"
nm -g "$STAGED_EXEC" >"$BIN_NM"
BIN_AUDIT="$(node "$AUDIT_SCRIPT" --mode nm --init-only --symbols-file "$BIN_NM")"
assert_init_only_audit_output "$BIN_AUDIT" 1 "final binary symbol audit (nm)"
echo "==> [build-macos-app] Final binary symbol audit OK: $BIN_AUDIT"

node -e '
  const fs = require("fs");
  const [plistPath, appName, execName, bundleId, version, principalClass] = process.argv.slice(1);
  const esc = (s) =>
    String(s)
      .replace(/&/g, "&amp;")
      .replace(/</g, "&lt;")
      .replace(/>/g, "&gt;")
      .replace(/"/g, "&quot;")
      .replace(/\x27/g, "&apos;");
  const plist = `<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>CFBundleDevelopmentRegion</key>
  <string>en</string>
  <key>CFBundleDisplayName</key>
  <string>${esc(appName)}</string>
  <key>CFBundleExecutable</key>
  <string>${esc(execName)}</string>
  <key>CFBundleIdentifier</key>
  <string>${esc(bundleId)}</string>
  <key>CFBundleInfoDictionaryVersion</key>
  <string>6.0</string>
  <key>CFBundleName</key>
  <string>${esc(appName)}</string>
  <key>CFBundlePackageType</key>
  <string>APPL</string>
  <key>CFBundleShortVersionString</key>
  <string>${esc(version)}</string>
  <key>CFBundleVersion</key>
  <string>${esc(version)}</string>
  <key>LSMinimumSystemVersion</key>
  <string>13.0</string>
  <key>NSHighResolutionCapable</key>
  <true/>
  <key>NSPrincipalClass</key>
  <string>${esc(principalClass)}</string>
</dict>
</plist>
`;
  fs.writeFileSync(plistPath, plist, "utf8");
' -- "$STAGED_PLIST" "$APP_NAME" "$EXECUTABLE_NAME" "$BUNDLE_ID" "$APP_VERSION" "$PRINCIPAL_CLASS"

printf 'APPL????' >"$STAGED_CONTENTS/PkgInfo"
plutil -lint "$STAGED_PLIST" >/dev/null

FINAL_BUNDLE="$OUT_DIR/$APP_NAME.app"
rm -rf "$FINAL_BUNDLE"
mv "$STAGED_BUNDLE" "$FINAL_BUNDLE"

FINAL_EXEC="$FINAL_BUNDLE/Contents/MacOS/$EXECUTABLE_NAME"
echo "MACOS_APP_BUNDLE_OK bundle=$FINAL_BUNDLE executable=$FINAL_EXEC $ARCHIVE_AUDIT"
