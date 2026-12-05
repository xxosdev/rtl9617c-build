#!/usr/bin/env bash
# Run common and per-device hooks for a build phase.
set -euo pipefail
source "$(dirname "$0")/lib.sh"

PHASE="${1:?usage: wf-hooks.sh <pre-feeds|post-feeds|post-config|post-build>}"
ROOT="${WRT_DIR:?}"

run_dir() {
  local dir="$1" hook
  [ -d "$dir" ] || return 0
  while IFS= read -r hook; do
    [ -n "$hook" ] || continue
    log "hook [$PHASE]: ${hook#"$GITHUB_WORKSPACE"/}"
    WRT_DIR="$ROOT" \
    DEVICE_ID="${DEVICE_ID:-}" \
    PROFILE="${PROFILE:-}" \
    CONFIG_FILE="$ROOT/.config" \
    GITHUB_WORKSPACE="$GITHUB_WORKSPACE" \
      bash "$hook"
  done < <(find "$dir" -maxdepth 1 -type f -name '*.sh' | sort)
}

run_dir "$GITHUB_WORKSPACE/hooks/$PHASE"
run_dir "$GITHUB_WORKSPACE/boards/${DEVICE_ID}/hooks/$PHASE"
