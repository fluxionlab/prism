#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "${BASH_SOURCE[0]}")/.."

native_packages=${1:?expected native package count from scripts/ci.sh}
runner=scripts/test-native-hosts.sh
if [[ -f "$runner" && -s "$runner" ]]; then
  # Preserve unconditional execution when a runner is already installed.
  exec bash "$runner"
fi

# Host projects and shared C code may land before a MoonBit export package.
roots=(src)
if [[ -d platforms ]]; then
  roots+=(platforms)
fi
artifacts=$(find "${roots[@]}" \( -path 'src/ffi' -o -path 'src/*_native' \
  -o -path 'platforms/macos' -o -path 'platforms/windows' -o -path 'platforms/shared' \
  -o -name '*.c' -o -name '*.h' -o -name '*.m' -o -name '*.mm' -o -name '*.cpp' -o -name '*.swift' \) -prune -print)
if [[ $native_packages -gt 0 || -n "$artifacts" ]]; then
  echo "error: native packages or desktop host sources require a non-empty $runner" >&2
  exit 1
fi
echo "No native packages or desktop host sources found."
