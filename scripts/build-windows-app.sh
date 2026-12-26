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

usage() {
  cat <<'EOF'
Usage: bash scripts/build-windows-app.sh [options]

Packages an external MoonBit desktop app consuming fluxionlab/prism into a
standalone Windows .exe using MSVC (cl.exe + dumpbin.exe) without modifying
or forking Prism.

Required options:
  --app-dir <dir>           Path to external moon.mod project directory
  --entry-pkg <pkg>         External entry package import path (e.g. acme/demo/entry)
  --init-fn <fn>            External init function '() -> Unit' (mutually exclusive with --root-fn)
  --root-fn <fn>            External root function '(@app.ViewCtx) -> Unit' (mutually exclusive with --init-fn)
  --app-name <name>         Application name (used for default <executable-name>.exe)
  --out-dir <dir>           Output directory for the generated .exe

Optional options:
  --executable-name <name>  Output executable base name without .exe (default: sanitized --app-name)
  --prism-root <dir>        Path to fluxionlab/prism repository (default: repo containing this script)
  --delta-dir <dir>         Path to fluxionlab/delta checkout
  --layout-dir <dir>        Path to fluxionlab/layout checkout
  --locus-dir <dir>         Path to fluxionlab/locus checkout
  --headless-dir <dir>      Path to fluxionlab/headless checkout
  --extra-member <dir>          Additional local moon.work member directory (repeatable)
  --extra-export-pkg <pkg:dir>  Additional MoonBit package whose #export_name symbols are forwarded (repeatable)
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
EXECUTABLE_NAME=""
PRISM_ROOT="$DEFAULT_PRISM_ROOT"
DELTA_DIR_ARG=""
LAYOUT_DIR_ARG=""
LOCUS_DIR_ARG=""
HEADLESS_DIR_ARG=""
EXTRA_MEMBERS=()
EXTRA_EXPORT_PKGS=()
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
    --executable-name)
      require_value "$@"
      EXECUTABLE_NAME="$2"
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
IS_WINDOWS=0
case "$HOST_OS" in
  MINGW*|MSYS*|CYGWIN*|Windows_NT*)
    IS_WINDOWS=1
    ;;
esac
if [[ "$IS_WINDOWS" -ne 1 ]]; then
  echo "error: scripts/build-windows-app.sh must be run on Windows (current OS: $HOST_OS)" >&2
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
if [[ "$APP_NAME" == *"/"* || "$APP_NAME" == *"\\"* || "$APP_NAME" == *".."* || "$APP_NAME" == "." ]]; then
  echo "error: invalid --app-name '$APP_NAME'" >&2
  exit 2
fi

if [[ -z "$EXECUTABLE_NAME" ]]; then
  EXECUTABLE_NAME="$(printf '%s' "$APP_NAME" | tr -cs 'A-Za-z0-9._-' '_' | sed 's/^_*//;s/_*$//')"
fi
EXECUTABLE_NAME="${EXECUTABLE_NAME%.exe}"
EXECUTABLE_NAME="${EXECUTABLE_NAME%.EXE}"
if [[ -z "$EXECUTABLE_NAME" || ! "$EXECUTABLE_NAME" =~ ^[A-Za-z0-9._-]+$ || "$EXECUTABLE_NAME" == "." || "$EXECUTABLE_NAME" == ".." ]]; then
  echo "error: invalid --executable-name '$EXECUTABLE_NAME'" >&2
  exit 2
fi

for tool in moon node cl.exe dumpbin.exe; do
  if ! command -v "$tool" >/dev/null 2>&1; then
    echo "error: required tool '$tool' not found in PATH (MSVC developer environment required)" >&2
    exit 1
  fi
done

PRISM_ROOT="$(cd "$(to_posix_path "$PRISM_ROOT")" && pwd -P)"
APP_DIR="$(cd "$(to_posix_path "$APP_DIR")" && pwd -P)"
OUT_DIR_POSIX="$(to_posix_path "$OUT_DIR")"
mkdir -p "$OUT_DIR_POSIX"
OUT_DIR="$(cd "$OUT_DIR_POSIX" && pwd -P)"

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

TMP_BUILD_DIR="$(mktemp -d "${TMPDIR:-/tmp}/prism-windows-app-XXXXXX")"
cleanup() {
  if [[ "$KEEP_TEMP" -eq 1 ]]; then
    echo "==> [build-windows-app] Preserved temporary workspace: $TMP_BUILD_DIR"
  else
    rm -rf "$TMP_BUILD_DIR"
  fi
}
trap cleanup EXIT

WORK_DIR="$TMP_BUILD_DIR/work"
OBJ_DIR="$TMP_BUILD_DIR/objs"
STAGE_DIR="$TMP_BUILD_DIR/stage"
mkdir -p "$WORK_DIR" "$OBJ_DIR" "$STAGE_DIR"

WIN_PRISM_ROOT="$(to_win_path "$PRISM_ROOT")"
WIN_APP_DIR="$(to_win_path "$APP_DIR")"
WIN_WORK_DIR="$(to_win_path "$WORK_DIR")"
WIN_MOON_INCLUDE="$(to_win_path "$MOON_INCLUDE")"
WIN_GEN_SCRIPT="$(to_win_path "$GEN_SCRIPT")"
WIN_AUDIT_SCRIPT="$(to_win_path "$AUDIT_SCRIPT")"
WIN_SPINE_MBT="$(to_win_path "$SPINE_MBT")"

GEN_ARGS=(
  --prism-root "$WIN_PRISM_ROOT"
  --app-dir "$WIN_APP_DIR"
  --entry-pkg "$ENTRY_PKG"
  --out-dir "$WIN_WORK_DIR"
)
if [[ -n "$INIT_FN" ]]; then
  GEN_ARGS+=(--init-fn "$INIT_FN")
else
  GEN_ARGS+=(--root-fn "$ROOT_FN")
fi
[[ -n "$DELTA_DIR_ARG" ]] && GEN_ARGS+=(--delta-dir "$(to_win_path "$DELTA_DIR_ARG")")
[[ -n "$LAYOUT_DIR_ARG" ]] && GEN_ARGS+=(--layout-dir "$(to_win_path "$LAYOUT_DIR_ARG")")
[[ -n "$LOCUS_DIR_ARG" ]] && GEN_ARGS+=(--locus-dir "$(to_win_path "$LOCUS_DIR_ARG")")
[[ -n "$HEADLESS_DIR_ARG" ]] && GEN_ARGS+=(--headless-dir "$(to_win_path "$HEADLESS_DIR_ARG")")
for em in "${EXTRA_MEMBERS[@]+"${EXTRA_MEMBERS[@]}"}"; do
  GEN_ARGS+=(--extra-member "$(to_win_path "$em")")
done
AUDIT_EXTRA_ARGS=()
for spec in "${EXTRA_EXPORT_PKGS[@]+"${EXTRA_EXPORT_PKGS[@]}"}"; do
  if [[ "$spec" != *:* ]]; then
    echo "error: invalid --extra-export-pkg '$spec' (expected <pkg_import_path>:<pkg_dir>)" >&2
    exit 2
  fi
  pkg_path="${spec%%:*}"
  pkg_dir_raw="${spec#*:}"
  if [[ -z "$pkg_path" || -z "$pkg_dir_raw" ]]; then
    echo "error: invalid --extra-export-pkg '$spec' (expected non-empty <pkg_import_path>:<pkg_dir>)" >&2
    exit 2
  fi
  pkg_dir_posix="$(to_posix_path "$pkg_dir_raw")"
  if [[ ! -d "$pkg_dir_posix" ]]; then
    echo "error: --extra-export-pkg directory does not exist: $pkg_dir_raw" >&2
    exit 1
  fi
  pkg_dir_abs="$(cd "$pkg_dir_posix" && pwd -P)"
  pkg_dir_win="$(to_win_path "$pkg_dir_abs")"
  GEN_ARGS+=(--extra-export-pkg "${pkg_path}:${pkg_dir_win}")
  AUDIT_EXTRA_ARGS+=(--extra-export-pkg "${pkg_path}:${pkg_dir_win}")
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

echo "==> [build-windows-app] Generating thin root foreign_library wrapper..."
GEN_OUT="$(MSYS_NO_PATHCONV=1 node "$WIN_GEN_SCRIPT" "${GEN_ARGS[@]}")"
printf '%s\n' "$GEN_OUT"
if [[ ! "$GEN_OUT" =~ ^WRAPPER_GEN_OK[[:space:]]exports=([1-9][0-9]*)[[:space:]] ]]; then
  echo "error: gen-external-wrapper.mjs returned unexpected or empty output: '$GEN_OUT'" >&2
  exit 1
fi
if [[ ! -s "$WORK_DIR/moon.work" || ! -s "$WORK_DIR/wrapper/moon.mod" || ! -s "$WORK_DIR/wrapper/moon.pkg" || ! -s "$WORK_DIR/wrapper/wrapper.mbt" ]]; then
  echo "error: gen-external-wrapper.mjs did not produce non-empty wrapper files in $WORK_DIR" >&2
  exit 1
fi

echo "==> [build-windows-app] Building single release foreign_library archive..."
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
' "$(to_win_path "$BUILD_JSON")")"

ARCHIVE_PATH_POSIX="$(to_posix_path "$ARCHIVE_PATH")"
if [[ -z "$ARCHIVE_PATH" || ! -s "$ARCHIVE_PATH_POSIX" ]]; then
  echo "error: wrapper native archive not found or empty: $ARCHIVE_PATH" >&2
  exit 1
fi
WIN_ARCHIVE="$(to_win_path "$ARCHIVE_PATH")"

DUMPBIN_OUT="$TMP_BUILD_DIR/archive_dumpbin.txt"
MSYS_NO_PATHCONV=1 dumpbin.exe -nologo -symbols "$WIN_ARCHIVE" >"$DUMPBIN_OUT"
ARCHIVE_AUDIT="$(MSYS_NO_PATHCONV=1 node "$WIN_AUDIT_SCRIPT" --mode dumpbin --spine-mbt "$WIN_SPINE_MBT" --symbols-file "$(to_win_path "$DUMPBIN_OUT")" "${AUDIT_EXTRA_ARGS[@]+"${AUDIT_EXTRA_ARGS[@]}"}")"
assert_archive_audit_output "$ARCHIVE_AUDIT" "Windows COFF archive symbol audit (dumpbin)"
echo "==> [build-windows-app] Windows COFF archive symbol audit OK: $ARCHIVE_AUDIT"

# Detect CRT linkage (/MD vs /MT) embedded in wrapper .lib to prevent LNK2038 mismatch.
DIRECTIVES_OUT="$TMP_BUILD_DIR/archive_directives.txt"
MSYS_NO_PATHCONV=1 dumpbin.exe -nologo -directives "$WIN_ARCHIVE" >"$DIRECTIVES_OUT"
CRT_FLAG="-MT"
if grep -qiE 'DEFAULTLIB:"?MSVCRTD?' "$DIRECTIVES_OUT"; then
  CRT_FLAG="-MD"
fi
echo "==> [build-windows-app] Matched MSVC CRT flag to archive: $CRT_FLAG"

WIN_SHARED_SRCS=(
  "$PRISM_ROOT/platforms/shared/prism_wire.c"
  "$PRISM_ROOT/platforms/shared/prism_a11y_tree.c"
  "$PRISM_ROOT/platforms/shared/prism_menu_tree.c"
  "$PRISM_ROOT/platforms/shared/prism_text_pool.c"
  "$PRISM_ROOT/platforms/shared/prism_image_pool.c"
  "$PRISM_ROOT/platforms/shared/prism_native_slot_tree.c"
  "$PRISM_ROOT/platforms/shared/prism_spine_bridge.c"
)
WIN_HOST_CPP_SRCS=(
  "$PRISM_ROOT/platforms/windows/prism_windows_text.cpp"
  "$PRISM_ROOT/platforms/windows/prism_windows_a11y.cpp"
  "$PRISM_ROOT/platforms/windows/prism_windows_menu.cpp"
  "$PRISM_ROOT/platforms/windows/prism_windows_dnd.cpp"
  "$PRISM_ROOT/platforms/windows/prism_windows_host.cpp"
  "$PRISM_ROOT/platforms/windows/prism_demo_app.cpp"
)
for src in "${WIN_SHARED_SRCS[@]}" "${WIN_HOST_CPP_SRCS[@]}"; do
  if [[ ! -s "$src" ]]; then
    echo "error: missing required Prism host source file: $src" >&2
    exit 1
  fi
done

WIN_OBJS=()
echo "==> [build-windows-app] Compiling shared C11 bridge (-std:c11 $CRT_FLAG -W4 -WX)..."
for src in "${WIN_SHARED_SRCS[@]}"; do
  obj="$OBJ_DIR/$(basename "${src%.c}.obj")"
  win_src="$(to_win_path "$src")"
  win_obj="$(to_win_path "$obj")"
  MSYS_NO_PATHCONV=1 cl.exe -nologo -std:c11 "$CRT_FLAG" -W4 -WX \
    -fp:precise \
    -external:anglebrackets -external:I"$WIN_MOON_INCLUDE" -external:W0 \
    -I"$WIN_PRISM_ROOT/platforms/shared" \
    -I"$WIN_PRISM_ROOT/src/spine_native" \
    -c "$win_src" "-Fo$win_obj"
  WIN_OBJS+=("$win_obj")
done

echo "==> [build-windows-app] Compiling Windows native host & launcher (-std:c++17 $CRT_FLAG -W4 -WX)..."
for src in "${WIN_HOST_CPP_SRCS[@]}"; do
  obj="$OBJ_DIR/$(basename "${src%.cpp}.obj")"
  win_src="$(to_win_path "$src")"
  win_obj="$(to_win_path "$obj")"
  MSYS_NO_PATHCONV=1 cl.exe -nologo -std:c++17 -EHsc "$CRT_FLAG" -W4 -WX \
    -DUNICODE -D_UNICODE -fp:precise \
    -external:anglebrackets -external:I"$WIN_MOON_INCLUDE" -external:W0 \
    -I"$WIN_PRISM_ROOT/platforms/shared" \
    -I"$WIN_PRISM_ROOT/platforms/windows" \
    -I"$WIN_PRISM_ROOT/src/spine_native" \
    -c "$win_src" "-Fo$win_obj"
  WIN_OBJS+=("$win_obj")
done

# Confirm host/launcher object files introduce zero extra moonbit_init definitions (total == 1).
OBJS_DUMPBIN="$TMP_BUILD_DIR/objs_dumpbin.txt"
MSYS_NO_PATHCONV=1 dumpbin.exe -nologo -symbols "${WIN_OBJS[@]}" >"$OBJS_DUMPBIN"
OBJS_AUDIT="$(node "$WIN_AUDIT_SCRIPT" --mode dumpbin --init-only --expected-init 0 --symbols-file "$(to_win_path "$OBJS_DUMPBIN")")"
assert_init_only_audit_output "$OBJS_AUDIT" 0 "linked object symbol audit (dumpbin)"
echo "==> [build-windows-app] Linked inputs moonbit_init audit OK: total=1 ($OBJS_AUDIT)"

WIN_SYS_LIBS=(
  user32.lib gdi32.lib dwmapi.lib imm32.lib ole32.lib oleaut32.lib shell32.lib uiautomationcore.lib d2d1.lib dwrite.lib d3d11.lib dxgi.lib dxguid.lib windowscodecs.lib psapi.lib
  advapi32.lib secur32.lib crypt32.lib bcrypt.lib pathcch.lib ntdll.lib ws2_32.lib dbghelp.lib
)

STAGED_EXE_POSIX="$STAGE_DIR/$EXECUTABLE_NAME.exe"
STAGED_EXE_WIN="$(to_win_path "$STAGED_EXE_POSIX")"
echo "==> [build-windows-app] Linking standalone executable $EXECUTABLE_NAME.exe..."
MSYS_NO_PATHCONV=1 cl.exe -nologo "$CRT_FLAG" "${WIN_OBJS[@]}" "$WIN_ARCHIVE" \
  "-Fe$STAGED_EXE_WIN" \
  -link "${WIN_SYS_LIBS[@]}"

FINAL_EXE="$OUT_DIR/$EXECUTABLE_NAME.exe"
rm -f "$FINAL_EXE"
mv "$STAGED_EXE_POSIX" "$FINAL_EXE"

echo "WINDOWS_APP_EXE_OK executable=$FINAL_EXE crt=$CRT_FLAG $ARCHIVE_AUDIT"
