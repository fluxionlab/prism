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
DEFAULT_SOURCE_ROOT="$(cd "$SCRIPT_DIR/.." && pwd -P)"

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
Usage: bash scripts/invalidate-stale-native-stubs.sh [options] [build-root]

Computes a deterministic SHA-256 hash over sorted C/Objective-C/C++ header files
under src/**/*.h and platforms/**/*.h. When the hash differs from the recorded
state in <build-root>/_build/tmp/native_stub_headers.sha256, removes stale
spine_native C stub object files (*.o / *.obj) under <build-root>/_build/native/{debug,release}
so MoonBit recompiles native-stub sources against updated headers.

Options:
  --source-root <dir>   Prism repository root containing src/ and platforms/ (default: repo root)
  --prism-root <dir>    Alias for --source-root
  --build-root <dir>    Workspace root containing _build/ (default: source root)
  --hash-file <path>    Override state file path (default: <build-root>/_build/tmp/native_stub_headers.sha256)
  --self-test           Run positive/negative cache invalidation self-tests in an isolated temp dir
  -h, --help            Show this help message
EOF
}

SOURCE_ROOT="$DEFAULT_SOURCE_ROOT"
BUILD_ROOT=""
HASH_FILE=""
SELF_TEST=0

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
    --source-root|--prism-root)
      require_value "$@"
      SOURCE_ROOT="$2"
      shift 2
      ;;
    --build-root)
      require_value "$@"
      BUILD_ROOT="$2"
      shift 2
      ;;
    --hash-file)
      require_value "$@"
      HASH_FILE="$2"
      shift 2
      ;;
    --self-test)
      SELF_TEST=1
      shift
      ;;
    -*)
      echo "error: unknown option: $1" >&2
      usage >&2
      exit 2
      ;;
    *)
      if [[ -z "$BUILD_ROOT" ]]; then
        BUILD_ROOT="$1"
        shift
      else
        echo "error: unexpected positional argument: $1" >&2
        usage >&2
        exit 2
      fi
      ;;
  esac
done

compute_headers_hash_shell() {
  local src_root="$1"
  local hash_cmd=""
  if command -v sha256sum >/dev/null 2>&1; then
    hash_cmd="sha256sum"
  elif command -v shasum >/dev/null 2>&1; then
    hash_cmd="shasum -a 256"
  else
    echo "error: node, sha256sum, or shasum is required to hash native headers" >&2
    exit 1
  fi

  local headers=()
  while IFS= read -r rel_h; do
    [[ -n "$rel_h" ]] && headers+=("$rel_h")
  done < <(
    cd "$src_root"
    for dir in src platforms; do
      if [[ -d "$dir" ]]; then
        find "$dir" -type f -name '*.h'
      fi
    done | sed 's|^\./||' | LC_ALL=C sort
  )

  if [[ ${#headers[@]} -eq 0 ]]; then
    echo "error: no header files found under $src_root/{src,platforms}" >&2
    exit 1
  fi

  local manifest=""
  local rel_h file_hash
  for rel_h in "${headers[@]}"; do
    file_hash="$($hash_cmd "$src_root/$rel_h" | awk '{print $1}')"
    manifest+="${file_hash}  ${rel_h}"$'\n'
  done
  local overall_hash
  overall_hash="$(printf '%s' "$manifest" | $hash_cmd | awk '{print $1}')"
  printf '%s %d\n' "$overall_hash" "${#headers[@]}"
}

run_invalidate_node() {
  local src_root_win build_root_win hash_file_win
  src_root_win="$(to_win_path "$1")"
  build_root_win="$(to_win_path "$2")"
  hash_file_win="$(to_win_path "$3")"

  MSYS_NO_PATHCONV=1 node - "$src_root_win" "$build_root_win" "$hash_file_win" <<'NODE_EOF'
const crypto = require("crypto");
const fs = require("fs");
const path = require("path");

const sourceRoot = path.resolve(process.argv[2]);
const buildRoot = path.resolve(process.argv[3]);
const hashFile = path.resolve(process.argv[4]);

const SKIP_DIRS = new Set([".git", "_build", ".deps", "node_modules"]);

function collectHeaders(absDir, relBase, out) {
  if (!fs.existsSync(absDir)) return;
  const stat = fs.lstatSync(absDir);
  if (stat.isSymbolicLink() || !stat.isDirectory()) return;
  for (const name of fs.readdirSync(absDir).sort()) {
    if (SKIP_DIRS.has(name)) continue;
    const childAbs = path.join(absDir, name);
    const childRel = relBase ? `${relBase}/${name}` : name;
    const childStat = fs.lstatSync(childAbs);
    if (childStat.isSymbolicLink()) continue;
    if (childStat.isDirectory()) {
      collectHeaders(childAbs, childRel, out);
    } else if (childStat.isFile() && name.endsWith(".h")) {
      out.push({ rel: childRel, abs: childAbs });
    }
  }
}

const headers = [];
collectHeaders(path.join(sourceRoot, "src"), "src", headers);
collectHeaders(path.join(sourceRoot, "platforms"), "platforms", headers);
headers.sort((a, b) => (a.rel < b.rel ? -1 : a.rel > b.rel ? 1 : 0));

if (headers.length === 0) {
  console.error(`error: no header files found under ${sourceRoot}/{src,platforms}`);
  process.exit(1);
}

const overall = crypto.createHash("sha256");
for (const h of headers) {
  const fileHash = crypto.createHash("sha256").update(fs.readFileSync(h.abs)).digest("hex");
  overall.update(`${fileHash}  ${h.rel}\n`, "utf8");
}
const currentHash = overall.digest("hex");

let prevHash = "";
if (fs.existsSync(hashFile)) {
  prevHash = fs.readFileSync(hashFile, "utf8").trim().split(/\r?\n/)[0].trim();
}

if (prevHash === currentHash) {
  console.log(
    `NATIVE_STUB_CACHE_KEEP hash=${currentHash.slice(0, 12)} headers=${headers.length} removed=0`
  );
  process.exit(0);
}

let removed = 0;
function removeStaleStubs(absDir, inSpineNativeDir) {
  if (!fs.existsSync(absDir)) return;
  const stat = fs.lstatSync(absDir);
  if (stat.isSymbolicLink() || !stat.isDirectory()) return;
  for (const name of fs.readdirSync(absDir)) {
    const childAbs = path.join(absDir, name);
    const childStat = fs.lstatSync(childAbs);
    if (childStat.isSymbolicLink()) continue;
    if (childStat.isDirectory()) {
      if (name === "__moonbit_link_core__") continue;
      removeStaleStubs(childAbs, name === "spine_native");
    } else if (
      childStat.isFile() &&
      inSpineNativeDir &&
      (name.endsWith(".o") || name.endsWith(".obj"))
    ) {
      fs.unlinkSync(childAbs);
      removed++;
    }
  }
}

for (const profile of ["debug", "release"]) {
  removeStaleStubs(path.join(buildRoot, "_build", "native", profile), false);
}

fs.mkdirSync(path.dirname(hashFile), { recursive: true });
fs.writeFileSync(hashFile, `${currentHash}\n`, "utf8");

const prevLabel = prevHash ? prevHash.slice(0, 12) : "none";
console.log(
  `NATIVE_STUB_CACHE_INVALIDATED hash=${currentHash.slice(0, 12)} prev=${prevLabel} headers=${headers.length} removed=${removed}`
);
NODE_EOF
}

run_invalidate_shell() {
  local src_root="$1"
  local build_root="$2"
  local hash_file="$3"

  local hash_info current_hash header_count
  hash_info="$(compute_headers_hash_shell "$src_root")"
  current_hash="${hash_info%% *}"
  header_count="${hash_info##* }"

  local prev_hash=""
  if [[ -f "$hash_file" ]]; then
    prev_hash="$(head -n 1 "$hash_file" | tr -d '[:space:]')"
  fi

  if [[ "$prev_hash" == "$current_hash" ]]; then
    echo "NATIVE_STUB_CACHE_KEEP hash=${current_hash:0:12} headers=${header_count} removed=0"
    return 0
  fi

  local removed=0
  local profile stub_file
  for profile in debug release; do
    local profile_dir="$build_root/_build/native/$profile"
    if [[ -d "$profile_dir" ]]; then
      while IFS= read -r stub_file; do
        [[ -n "$stub_file" ]] || continue
        rm -f "$stub_file"
        removed=$((removed + 1))
      done < <(
        find "$profile_dir" -type f \( -name '*.o' -o -name '*.obj' \) \
          -path '*/spine_native/*' ! -path '*/__moonbit_link_core__/*'
      )
    fi
  done

  mkdir -p "$(dirname "$hash_file")"
  printf '%s\n' "$current_hash" >"$hash_file"

  local prev_label="${prev_hash:0:12}"
  [[ -n "$prev_label" ]] || prev_label="none"
  echo "NATIVE_STUB_CACHE_INVALIDATED hash=${current_hash:0:12} prev=${prev_label} headers=${header_count} removed=${removed}"
}

run_invalidate() {
  local src_root="$1"
  local build_root="$2"
  local hash_file="$3"

  if [[ ! -d "$src_root" ]]; then
    echo "error: source root does not exist: $src_root" >&2
    exit 1
  fi
  if [[ ! -d "$build_root" ]]; then
    echo "error: build root does not exist: $build_root" >&2
    exit 1
  fi

  if command -v node >/dev/null 2>&1; then
    run_invalidate_node "$src_root" "$build_root" "$hash_file"
  else
    run_invalidate_shell "$src_root" "$build_root" "$hash_file"
  fi
}

run_self_test() {
  local tmp_root
  tmp_root="$(mktemp -d "${TMPDIR:-/tmp}/prism-native-stub-invalidation.XXXXXX")"
  cleanup_self_test() {
    if [[ -n "${tmp_root:-}" && -d "$tmp_root" ]]; then
      rm -rf "$tmp_root"
    fi
  }
  trap cleanup_self_test EXIT

  local src_dir="$tmp_root/repo"
  local ext_dir="$tmp_root/ext-work"
  mkdir -p \
    "$src_dir/src/spine_native" \
    "$src_dir/platforms/shared" \
    "$src_dir/platforms/macos" \
    "$src_dir/platforms/windows" \
    "$ext_dir"

  cat >"$src_dir/src/spine_native/spine_abi.h" <<'EOF'
#ifndef SPINE_ABI_H
#define SPINE_ABI_H
#define SPINE_ABI_VER 1
#endif
EOF
  cat >"$src_dir/platforms/shared/prism_wire.h" <<'EOF'
#ifndef PRISM_WIRE_H
#define PRISM_WIRE_H
#define PRISM_WIRE_VER 1
#endif
EOF
  cat >"$src_dir/platforms/macos/prism_macos_host.h" <<'EOF'
#ifndef PRISM_MACOS_HOST_H
#define PRISM_MACOS_HOST_H
#endif
EOF

  populate_stub_fixture() {
    local root="$1"
    mkdir -p \
      "$root/_build/native/debug/build/fluxionlab/prism/spine_native/__moonbit_link_core__" \
      "$root/_build/native/debug/test/fluxionlab/prism/spine_native/__moonbit_link_core__" \
      "$root/_build/native/release/build/fluxionlab/prism/spine_native/__moonbit_link_core__"
    printf 'stale-debug-build-o' >"$root/_build/native/debug/build/fluxionlab/prism/spine_native/spine_stub.o"
    printf 'stale-debug-test-o' >"$root/_build/native/debug/test/fluxionlab/prism/spine_native/spine_stub.o"
    printf 'stale-release-o' >"$root/_build/native/release/build/fluxionlab/prism/spine_native/spine_stub.o"
    printf 'stale-release-obj' >"$root/_build/native/release/build/fluxionlab/prism/spine_native/spine_stub.obj"
    printf 'keep-runtime' >"$root/_build/native/release/build/runtime-c_buffer.o"
    printf 'keep-link-core-rel' >"$root/_build/native/release/build/fluxionlab/prism/spine_native/__moonbit_link_core__/spine_native.o"
    printf 'keep-link-core-dbg' >"$root/_build/native/debug/test/fluxionlab/prism/spine_native/__moonbit_link_core__/spine_native.internal_test.o"
  }

  assert_stubs_absent_and_others_kept() {
    local root="$1"
    local label="$2"
    for stale in \
      "$root/_build/native/debug/build/fluxionlab/prism/spine_native/spine_stub.o" \
      "$root/_build/native/debug/test/fluxionlab/prism/spine_native/spine_stub.o" \
      "$root/_build/native/release/build/fluxionlab/prism/spine_native/spine_stub.o" \
      "$root/_build/native/release/build/fluxionlab/prism/spine_native/spine_stub.obj"; do
      if [[ -e "$stale" ]]; then
        echo "error: [$label] expected stale stub to be removed: $stale" >&2
        exit 1
      fi
    done
    for keep in \
      "$root/_build/native/release/build/runtime-c_buffer.o" \
      "$root/_build/native/release/build/fluxionlab/prism/spine_native/__moonbit_link_core__/spine_native.o" \
      "$root/_build/native/debug/test/fluxionlab/prism/spine_native/__moonbit_link_core__/spine_native.internal_test.o"; do
      if [[ ! -f "$keep" ]]; then
        echo "error: [$label] unrelated object file was unexpectedly deleted: $keep" >&2
        exit 1
      fi
    done
  }

  assert_stubs_kept() {
    local root="$1"
    local label="$2"
    for kept in \
      "$root/_build/native/debug/build/fluxionlab/prism/spine_native/spine_stub.o" \
      "$root/_build/native/debug/test/fluxionlab/prism/spine_native/spine_stub.o" \
      "$root/_build/native/release/build/fluxionlab/prism/spine_native/spine_stub.o" \
      "$root/_build/native/release/build/fluxionlab/prism/spine_native/spine_stub.obj" \
      "$root/_build/native/release/build/runtime-c_buffer.o" \
      "$root/_build/native/release/build/fluxionlab/prism/spine_native/__moonbit_link_core__/spine_native.o" \
      "$root/_build/native/debug/test/fluxionlab/prism/spine_native/__moonbit_link_core__/spine_native.internal_test.o"; do
      if [[ ! -f "$kept" ]]; then
        echo "error: [$label] expected cached object file to be preserved: $kept" >&2
        exit 1
      fi
    done
  }

  local out hash1 hash2

  # Case 1: First run with no recorded hash invalidates pre-existing stale stubs and records hash.
  populate_stub_fixture "$src_dir"
  out="$(run_invalidate "$src_dir" "$src_dir" "$src_dir/_build/tmp/native_stub_headers.sha256")"
  [[ "$out" =~ ^NATIVE_STUB_CACHE_INVALIDATED[[:space:]].*headers=3[[:space:]]removed=4$ ]] || {
    echo "error: [case1] unexpected output: $out" >&2
    exit 1
  }
  assert_stubs_absent_and_others_kept "$src_dir" "case1-initial-invalidate"
  hash1="$(cat "$src_dir/_build/tmp/native_stub_headers.sha256")"
  [[ "$hash1" =~ ^[0-9a-f]{64}$ ]] || {
    echo "error: [case1] invalid recorded sha256: $hash1" >&2
    exit 1
  }

  # Case 2: Unchanged headers preserve all debug/release stub caches (removed=0).
  populate_stub_fixture "$src_dir"
  out="$(run_invalidate "$src_dir" "$src_dir" "$src_dir/_build/tmp/native_stub_headers.sha256")"
  [[ "$out" =~ ^NATIVE_STUB_CACHE_KEEP[[:space:]].*headers=3[[:space:]]removed=0$ ]] || {
    echo "error: [case2] unexpected output: $out" >&2
    exit 1
  }
  assert_stubs_kept "$src_dir" "case2-unchanged-keep"

  # Case 3: Modifying src/spine_native/spine_abi.h invalidates all debug/release .o/.obj stubs.
  printf '\n#define SPINE_ABI_EXTRA 2\n' >>"$src_dir/src/spine_native/spine_abi.h"
  out="$(run_invalidate "$src_dir" "$src_dir" "$src_dir/_build/tmp/native_stub_headers.sha256")"
  [[ "$out" =~ ^NATIVE_STUB_CACHE_INVALIDATED[[:space:]].*headers=3[[:space:]]removed=4$ ]] || {
    echo "error: [case3] unexpected output: $out" >&2
    exit 1
  }
  assert_stubs_absent_and_others_kept "$src_dir" "case3-src-header-change"
  hash2="$(cat "$src_dir/_build/tmp/native_stub_headers.sha256")"
  [[ "$hash2" != "$hash1" ]] || {
    echo "error: [case3] hash did not change after header edit" >&2
    exit 1
  }

  # Case 4: Modifying platforms/shared/prism_wire.h invalidates stubs.
  populate_stub_fixture "$src_dir"
  printf '\n#define PRISM_WIRE_EXTRA 2\n' >>"$src_dir/platforms/shared/prism_wire.h"
  out="$(run_invalidate "$src_dir" "$src_dir" "$src_dir/_build/tmp/native_stub_headers.sha256")"
  [[ "$out" =~ ^NATIVE_STUB_CACHE_INVALIDATED[[:space:]].*headers=3[[:space:]]removed=4$ ]] || {
    echo "error: [case4] unexpected output: $out" >&2
    exit 1
  }
  assert_stubs_absent_and_others_kept "$src_dir" "case4-platform-header-change"

  # Case 5: Adding and removing a header under platforms/ invalidates stubs both times.
  populate_stub_fixture "$src_dir"
  printf '#define EXTRA_WIN 1\n' >"$src_dir/platforms/windows/extra.h"
  out="$(run_invalidate "$src_dir" "$src_dir" "$src_dir/_build/tmp/native_stub_headers.sha256")"
  [[ "$out" =~ ^NATIVE_STUB_CACHE_INVALIDATED[[:space:]].*headers=4[[:space:]]removed=4$ ]] || {
    echo "error: [case5-add] unexpected output: $out" >&2
    exit 1
  }
  assert_stubs_absent_and_others_kept "$src_dir" "case5-header-add"

  populate_stub_fixture "$src_dir"
  rm -f "$src_dir/platforms/windows/extra.h"
  out="$(run_invalidate "$src_dir" "$src_dir" "$src_dir/_build/tmp/native_stub_headers.sha256")"
  [[ "$out" =~ ^NATIVE_STUB_CACHE_INVALIDATED[[:space:]].*headers=3[[:space:]]removed=4$ ]] || {
    echo "error: [case5-remove] unexpected output: $out" >&2
    exit 1
  }
  assert_stubs_absent_and_others_kept "$src_dir" "case5-header-remove"

  # Case 6: External --build-root workspace isolation (separate from --source-root).
  populate_stub_fixture "$src_dir"
  populate_stub_fixture "$ext_dir"
  out="$(run_invalidate "$src_dir" "$ext_dir" "$ext_dir/_build/tmp/native_stub_headers.sha256")"
  [[ "$out" =~ ^NATIVE_STUB_CACHE_INVALIDATED[[:space:]].*headers=3[[:space:]]removed=4$ ]] || {
    echo "error: [case6-init] unexpected output: $out" >&2
    exit 1
  }
  assert_stubs_absent_and_others_kept "$ext_dir" "case6-ext-invalidated"
  assert_stubs_kept "$src_dir" "case6-src-untouched"

  populate_stub_fixture "$ext_dir"
  out="$(run_invalidate "$src_dir" "$ext_dir" "$ext_dir/_build/tmp/native_stub_headers.sha256")"
  [[ "$out" =~ ^NATIVE_STUB_CACHE_KEEP[[:space:]].*headers=3[[:space:]]removed=0$ ]] || {
    echo "error: [case6-keep] unexpected output: $out" >&2
    exit 1
  }
  assert_stubs_kept "$ext_dir" "case6-ext-keep"

  printf '\n#define SPINE_ABI_EXT 3\n' >>"$src_dir/src/spine_native/spine_abi.h"
  out="$(run_invalidate "$src_dir" "$ext_dir" "$ext_dir/_build/tmp/native_stub_headers.sha256")"
  [[ "$out" =~ ^NATIVE_STUB_CACHE_INVALIDATED[[:space:]].*headers=3[[:space:]]removed=4$ ]] || {
    echo "error: [case6-change] unexpected output: $out" >&2
    exit 1
  }
  assert_stubs_absent_and_others_kept "$ext_dir" "case6-ext-header-change"

  # Case 7: Shell fallback hash parity with node (when both are available).
  if command -v node >/dev/null 2>&1 && (command -v sha256sum >/dev/null 2>&1 || command -v shasum >/dev/null 2>&1); then
    local shell_info shell_hash node_hash
    shell_info="$(compute_headers_hash_shell "$src_dir")"
    shell_hash="${shell_info%% *}"
    node_hash="$(cat "$ext_dir/_build/tmp/native_stub_headers.sha256")"
    if [[ "$shell_hash" != "$node_hash" ]]; then
      echo "error: [case7] node hash ($node_hash) != shell hash ($shell_hash)" >&2
      exit 1
    fi
  fi

  rm -rf "$tmp_root"
  trap - EXIT
  echo "NATIVE_STUB_INVALIDATION_SELF_TEST_PASS cases=7 temp_cleaned=1"
}

if [[ "$SELF_TEST" -eq 1 ]]; then
  run_self_test
  exit 0
fi

SOURCE_ROOT="$(cd "$(to_posix_path "$SOURCE_ROOT")" && pwd -P)"
if [[ -z "$BUILD_ROOT" ]]; then
  BUILD_ROOT="$SOURCE_ROOT"
else
  BUILD_ROOT="$(cd "$(to_posix_path "$BUILD_ROOT")" && pwd -P)"
fi
if [[ -z "$HASH_FILE" ]]; then
  HASH_FILE="$BUILD_ROOT/_build/tmp/native_stub_headers.sha256"
else
  HASH_FILE="$(to_posix_path "$HASH_FILE")"
fi

run_invalidate "$SOURCE_ROOT" "$BUILD_ROOT" "$HASH_FILE"
