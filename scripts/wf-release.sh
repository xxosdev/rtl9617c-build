#!/usr/bin/env bash
# Generate release tag, notes and firmware directory path.
set -euo pipefail
source "$(dirname "$0")/lib.sh"

ROOT="${1:-${WRT_DIR:?}}"
META="$GITHUB_WORKSPACE/devices/${DEVICE_ID}.conf"
[ -f "$META" ] || die "device metadata not found: $META"
# shellcheck disable=SC1090
source "$META"
: "${PROFILE:?}" "${TARGET:?}" "${SUBTARGET:?}"

cd "$ROOT"
IMGDIR="$(pwd)/bin/targets/${TARGET}/${SUBTARGET}"
[ -d "$IMGDIR" ] || die "image directory not found: $IMGDIR"

SOURCE_SLUG=$(slug "${SOURCE_REPO:-source}")
TAG="${DEVICE_ID}-${SOURCE_SLUG}-$(date +%Y%m%d-%H%M%S)"
TAG=$(printf '%s' "$TAG" | tr -c 'A-Za-z0-9._-' '-')
BODY="$GITHUB_WORKSPACE/out/release.txt"

{
  echo "## RTL9617C Firmware"
  echo
  echo "| Item | Value |"
  echo "| --- | --- |"
  echo "| Device | \`${DEVICE_ID}\` (${DEVICE_LABEL:-}) |"
  echo "| Profile | \`${PROFILE}\` |"
  echo "| Source | \`${SOURCE_REPO:-}\`@\`${SOURCE_REF:-}\` |"
  echo "| Commit | \`${SOURCE_COMMIT:-}\` |"
  echo "| Built | $(date '+%Y-%m-%d %H:%M:%S %Z') |"
  echo
  echo "### SHA256"
  echo '```'
  ( cd "$IMGDIR" && sha256sum * 2>/dev/null | grep -vE 'sha256sums|packages' || true )
  echo '```'
  echo
  echo "> Flash at your own risk. Back up your stock firmware and calibration data first."
} > "$BODY"

if [ "${PACKAGE_ZIP:-false}" = "true" ]; then
  zip -rq "$IMGDIR/${DEVICE_ID}-packages.zip" \
    bin/packages "$IMGDIR/packages" 2>/dev/null \
    || warn "package zip creation failed"
fi

emit RELEASE_TAG "$TAG"
emit FIRMWARE_DIR "$IMGDIR"
env_emit RELEASE_TAG "$TAG"
env_emit FIRMWARE_DIR "$IMGDIR"
log "release tag: ${TAG}"
