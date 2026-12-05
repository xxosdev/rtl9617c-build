#!/usr/bin/env bash
# Clone the selected source repository at the requested ref.
set -euo pipefail
source "$(dirname "$0")/lib.sh"

require_env SOURCE_REPO SOURCE_REF
ROOT="${WRT_DIR:-/workdir/openwrt}"
URL="https://github.com/${SOURCE_REPO}.git"

log "cloning ${SOURCE_REPO}@${SOURCE_REF}"
rm -rf "$ROOT"
mkdir -p "$(dirname "$ROOT")"
git init -q "$ROOT"
cd "$ROOT"
git remote add origin "$URL"

if ! git fetch -q --depth=1 origin "$SOURCE_REF"; then
  warn "shallow fetch failed; retrying with full history"
  git fetch -q origin "$SOURCE_REF" || die "failed to fetch ${SOURCE_REPO}@${SOURCE_REF}"
fi
git checkout -q FETCH_HEAD

if [ -f .gitmodules ]; then
  log "initialising source submodules"
  git submodule update --init --recursive --depth=1 \
    || warn "source submodule update failed; continuing"
fi

COMMIT=$(git rev-parse HEAD)
[ "${#COMMIT}" -eq 40 ] || die "invalid source commit: $COMMIT"
env_emit SOURCE_COMMIT "$COMMIT"
log "source commit: $COMMIT"
