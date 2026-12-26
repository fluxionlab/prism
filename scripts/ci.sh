#!/usr/bin/env bash
set -euo pipefail

export PATH="$HOME/.moon/bin:$PATH"
if ! command -v node >/dev/null 2>&1 && [[ -d "$HOME/.nvm/versions/node" ]]; then
  LATEST_NODE_DIR="$(find "$HOME/.nvm/versions/node" -mindepth 1 -maxdepth 1 -type d | sort -V | tail -n 1)"
  if [[ -n "$LATEST_NODE_DIR" ]]; then
    export PATH="$LATEST_NODE_DIR/bin:$PATH"
  fi
fi

ROOT_DIR=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)
cd "$ROOT_DIR"
mkdir -p _build/tmp
export TMPDIR="$PWD/_build/tmp"

ALL_PKGS=()
ISOMORPHIC_PKGS=()
NATIVE_FFI_PKGS=()
while IFS= read -r pkg_file; do
  pkg_dir="$(dirname "$pkg_file")"
  ALL_PKGS+=("$pkg_dir")
  if [[ "$pkg_dir" == ./src/ffi || "$pkg_dir" == ./src/ffi/* || "$pkg_dir" == ./src/*_native || "$pkg_dir" == ./src/*_native/* ]] || grep -Eq 'supported_targets[[:space:]]*=[[:space:]]*"native"|foreign_library' "$pkg_file"; then
    if grep -Eq 'foreign_library' "$pkg_file"; then
      NATIVE_FFI_PKGS+=("$pkg_dir")
    fi
  else
    ISOMORPHIC_PKGS+=("$pkg_dir")
  fi
done < <(find ./src -name "moon.pkg" | sort)

echo "==> [0/7] Ensuring local workspace dependencies (.deps/{delta,layout,locus,headless})..."
bash scripts/ensure-deps.sh "$ROOT_DIR"

echo "==> [1/7] Checking formatting (moon fmt --check ./src README.mbt.md)..."
moon fmt --check ./src README.mbt.md

echo "==> [2/7] Updating & verifying package interfaces (.mbti)..."
moon info "${ALL_PKGS[@]}"
UNTRACKED_MBTI="$(git ls-files --others --exclude-standard -- 'src/*.mbti' 'src/**/*.mbti')"
if ! git diff --exit-code -- 'src/*.mbti' 'src/**/*.mbti' || [[ -n "$UNTRACKED_MBTI" ]]; then
  echo "error: .mbti interface files under src/ are out of date or untracked. Run 'bash scripts/update-mbti.sh' and commit the updated .mbti files." >&2
  if [[ -n "$UNTRACKED_MBTI" ]]; then
    echo "untracked .mbti files:" >&2
    echo "$UNTRACKED_MBTI" >&2
  fi
  exit 1
fi

# Ensure the root package executes README.mbt.md doctests across all targets.
[[ src/README.mbt.md -ef README.mbt.md ]] || cmp -s src/README.mbt.md README.mbt.md || {
  echo "error: missing or out-of-sync root README test link (src/README.mbt.md -> ../README.mbt.md)" >&2
  exit 1
}
bash scripts/check-docs.sh
bash scripts/check-rc-cleanup.sh --self-test
bash scripts/check-rc-cleanup.sh
bash scripts/invalidate-stale-native-stubs.sh --self-test
bash scripts/invalidate-stale-native-stubs.sh

echo "==> [3/7] Typechecking across targets (moon check --deny-warn)..."
moon check --deny-warn --target native "${ALL_PKGS[@]}"
if [[ ${#ISOMORPHIC_PKGS[@]} -gt 0 ]]; then
  moon check --deny-warn --target js "${ISOMORPHIC_PKGS[@]}"
  moon check --deny-warn --target wasm-gc "${ISOMORPHIC_PKGS[@]}"
fi

echo "==> [4/7] Running test suite on native backend (and building foreign_library archives)..."
moon test --target native "${ALL_PKGS[@]}"
if [[ ${#NATIVE_FFI_PKGS[@]} -gt 0 ]]; then
  moon build --target native "${NATIVE_FFI_PKGS[@]}"
fi

if [[ ${#ISOMORPHIC_PKGS[@]} -gt 0 ]]; then
  echo "==> [5/7] Running isomorphic test suite on js backend..."
  moon test --target js "${ISOMORPHIC_PKGS[@]}"

  echo "==> [6/7] Running isomorphic test suite on wasm-gc backend..."
  moon test --target wasm-gc "${ISOMORPHIC_PKGS[@]}"
fi

echo "==> [7/7] Checking native gate dispatch and running required C-ABI & desktop host tests..."
bash scripts/test-native-host-gate.sh
NATIVE_PKG_COUNT=$((${#ALL_PKGS[@]} - ${#ISOMORPHIC_PKGS[@]}))
bash scripts/check-native-hosts.sh "$NATIVE_PKG_COUNT"

for dep in delta layout locus headless; do
  if [[ -e ".deps/$dep" ]] && git -C ".deps/$dep" rev-parse --is-inside-work-tree >/dev/null 2>&1; then
    if [[ -n "$(git -C ".deps/$dep" status --porcelain)" ]]; then
      echo "error: upstream .deps/$dep working tree was unexpectedly modified or polluted!" >&2
      git -C ".deps/$dep" status --short >&2
      exit 1
    fi
  fi
done

echo "==> All prism CI gates passed."
