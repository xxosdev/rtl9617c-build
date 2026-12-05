#!/usr/bin/env bash
# Apply common and per-device source patches.
set -euo pipefail
source "$(dirname "$0")/lib.sh"

ROOT="${1:-${WRT_DIR:?}}"
cd "$ROOT"

apply_dir() {
  local dir="$1" p
  [ -d "$dir" ] || return 0
  while IFS= read -r p; do
    [ -n "$p" ] || continue
    log "patch: ${p#"$GITHUB_WORKSPACE"/}"
    git apply --check --whitespace=nowarn "$p" \
      || die "patch does not apply cleanly: $p"
    git apply --whitespace=nowarn "$p"
  done < <(find "$dir" -maxdepth 1 -type f \( -name '*.patch' -o -name '*.diff' \) | sort)
}

apply_dir "$GITHUB_WORKSPACE/patches/common"
apply_dir "$GITHUB_WORKSPACE/boards/${DEVICE_ID}/patches"
log "patches ready"
