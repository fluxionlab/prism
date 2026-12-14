#!/usr/bin/env bash
# Exercise only the gate in an isolated tree. No SDK, upstream checkout or host needed.
set -euo pipefail

cd "$(dirname "${BASH_SOURCE[0]}")/.."
mkdir -p _build
fixture=$(mktemp -d "$PWD/_build/native-host-gate.XXXXXX")
trap 'rm -rf -- "$fixture"' EXIT
mkdir -p "$fixture/scripts" "$fixture/src"
cp scripts/check-native-hosts.sh "$fixture/scripts/"
cd "$fixture"

expect_status() {
  local expected=$1 actual=0
  bash scripts/check-native-hosts.sh "$2" >gate.log 2>&1 || actual=$?
  if [[ $actual != "$expected" ]]; then
    echo "error: $3: expected exit $expected, got $actual" >&2
    cat gate.log >&2
    exit 1
  fi
}

expect_missing_runner() {
  expect_status 1 "$1" "$2"
  grep -Fq 'scripts/test-native-hosts.sh' gate.log || {
    echo "error: $2: missing runner was not diagnosed" >&2
    cat gate.log >&2
    exit 1
  }
}

expect_runner() {
  : >calls
  expect_status "$@"
  if [[ $(cat calls) != called ]]; then
    echo "error: $3: expected exactly one native runner invocation" >&2
    exit 1
  fi
}

touch src/moon.pkg
expect_status 0 0 "isomorphic skeleton"
expect_missing_runner 1 "foreign_library from package discovery"
for file in platforms/macos/HostWindow.m platforms/windows/host_win32.cpp \
            platforms/shared/wire.c src/ffi/moon.pkg src/app_native/moon.pkg \
            src/bridge/wire.h; do
  mkdir -p "$(dirname "$file")"
  touch "$file"
  expect_missing_runner 0 "$file"
  rm "$file"
  rmdir "$(dirname "$file")"
  expect_status 0 0 "removed $file"
done

# This temporary script records dispatch only. It never runs as the project runner.
touch scripts/test-native-hosts.sh
expect_missing_runner 1 "empty runner"
echo 'echo called >>calls' >scripts/test-native-hosts.sh
expect_runner 0 0 "existing runner without artifacts"
mkdir -p platforms/macos
expect_runner 0 0 "macOS host without a MoonBit export package"
mkdir -p platforms/windows src/ffi
expect_runner 0 1 "one invocation for all desktop artifacts"
echo 'exit 42' >>scripts/test-native-hosts.sh
expect_runner 42 1 "runner exit status"
echo "Native host gate self-tests passed."
