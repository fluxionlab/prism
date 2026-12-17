#!/usr/bin/env bash
set -euo pipefail

TARGET_ROOT="${1:-$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)}"
mkdir -p "$TARGET_ROOT/.deps"

HUB_OR_REPO_PARENT=""
if git -C "$TARGET_ROOT" rev-parse --git-common-dir >/dev/null 2>&1; then
  COMMON_GIT_DIR="$(cd "$TARGET_ROOT" && cd "$(git rev-parse --git-common-dir)" && pwd)"
  HUB_OR_REPO_PARENT="$(cd "$COMMON_GIT_DIR/../.." && pwd)"
fi

create_dir_link() {
  local target="$1"
  local link_path="$2"
  if ln -sfn "$target" "$link_path" 2>/dev/null && [[ -f "$link_path/moon.mod" ]]; then
    return 0
  fi
  rm -rf "$link_path"
  case "$(uname -s)" in
    MINGW*|MSYS*|CYGWIN*)
      local win_link win_target
      win_link="$(cygpath -w "$link_path")"
      win_target="$(cygpath -w "$target")"
      cmd //c mklink //J "$win_link" "$win_target" >/dev/null
      ;;
    *)
      ln -sfn "$target" "$link_path"
      ;;
  esac
}

link_dep() {
  local name="$1"
  local env_override="$2"

  if [[ -n "$env_override" ]]; then
    if [[ ! -f "$env_override/moon.mod" ]]; then
      echo "error: override directory '$env_override' for fluxionlab/$name does not contain moon.mod" >&2
      exit 1
    fi
    create_dir_link "$(cd "$env_override" && pwd)" "$TARGET_ROOT/.deps/$name"
    return 0
  fi

  local dep_path="$TARGET_ROOT/.deps/$name"
  if [[ -L "$dep_path" ]]; then
    local link_target=""
    link_target="$(readlink "$dep_path" || true)"
    local resolved_target=""
    if [[ -d "$dep_path" ]]; then
      resolved_target="$(cd "$dep_path" 2>/dev/null && pwd -P || true)"
    fi
    if [[ -f "$dep_path/moon.mod" ]] &&
       [[ "$link_target" != *"/_build/"* && "$link_target" != *"/_build" && "$link_target" != "_build/"* && "$link_target" != "_build" ]] &&
       [[ "$resolved_target" != *"/_build/"* && "$resolved_target" != *"/_build" ]]; then
      return 0
    fi
  elif [[ -d "$dep_path" && -f "$dep_path/moon.mod" ]]; then
    return 0
  fi

  local candidates=(
    "$TARGET_ROOT/../$name"
    "$TARGET_ROOT/../$name/main"
    "$TARGET_ROOT/../../$name"
    "$TARGET_ROOT/../../$name/main"
  )
  if [[ -n "$HUB_OR_REPO_PARENT" ]]; then
    candidates+=(
      "$HUB_OR_REPO_PARENT/$name"
      "$HUB_OR_REPO_PARENT/$name/main"
    )
  fi

  local resolved=""
  for candidate in "${candidates[@]}"; do
    if [[ -f "$candidate/moon.mod" ]]; then
      resolved="$(cd "$candidate" && pwd)"
      break
    fi
  done

  if [[ -z "$resolved" ]]; then
    echo "error: cannot locate fluxionlab/$name checkout (place $name or $name/main as sibling in workspace/hub)" >&2
    exit 1
  fi

  create_dir_link "$resolved" "$TARGET_ROOT/.deps/$name"
}

link_dep "delta" "${DELTA_DIR:-}"
link_dep "layout" "${LAYOUT_DIR:-}"
link_dep "locus" "${LOCUS_DIR:-}"
link_dep "headless" "${HEADLESS_DIR:-}"
