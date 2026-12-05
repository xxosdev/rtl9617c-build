#!/usr/bin/env bash
# Resolve source repo, packages feed and the device build matrix.
set -euo pipefail
source "$(dirname "$0")/lib.sh"

: "${GITHUB_WORKSPACE:?}"

SOURCE_CHOICE="${INPUT_SOURCE:-fork}"
SOURCE_REPO_IN="${INPUT_SOURCE_REPO:-}"
SOURCE_REF="${INPUT_SOURCE_REF:-master}"
PACKAGES_CHOICE="${INPUT_PACKAGES_SOURCE:-fork}"
PACKAGES_REPO_IN="${INPUT_PACKAGES_REPO:-}"
SELECTION="${INPUT_DEVICE:-all}"

case "$SOURCE_CHOICE" in
  fork)     SOURCE_REPO="${SOURCE_FORK:?}" ;;
  upstream) SOURCE_REPO="${SOURCE_UPSTREAM:?}" ;;
  custom)   SOURCE_REPO="$SOURCE_REPO_IN" ;;
  *)        die "unknown source: $SOURCE_CHOICE (expected fork/upstream/custom)" ;;
esac
[[ "$SOURCE_REPO" =~ ^[A-Za-z0-9_.-]+/[A-Za-z0-9_.-]+$ ]] \
  || die "invalid source repo '$SOURCE_REPO' (expected owner/repo)"
[ -n "$SOURCE_REF" ] || die "source_ref is empty"

case "$PACKAGES_CHOICE" in
  fork)           PACKAGES_REPO="${PACKAGES_FORK:?}" ;;
  upstream)       PACKAGES_REPO="${PACKAGES_UPSTREAM:?}" ;;
  custom)         PACKAGES_REPO="$PACKAGES_REPO_IN" ;;
  source-default) PACKAGES_REPO="" ;;
  *)              die "unknown packages_source: $PACKAGES_CHOICE" ;;
esac
if [ -n "$PACKAGES_REPO" ]; then
  [[ "$PACKAGES_REPO" =~ ^[A-Za-z0-9_.-]+/[A-Za-z0-9_.-]+$ ]] \
    || die "invalid packages repo '$PACKAGES_REPO' (expected owner/repo)"
fi

# ---------------------------------------------------------------------------
# Build the device index from devices/*.conf.
# ---------------------------------------------------------------------------
cd "$GITHUB_WORKSPACE"
shopt -s nullglob
CONF_FILES=(devices/*.conf)
shopt -u nullglob
[ "${#CONF_FILES[@]}" -gt 0 ] || die "no devices/*.conf found"

declare -A DEVICE_GROUPS
ALL_DEVICES=()

for f in "${CONF_FILES[@]}"; do
  unset DEVICE_ID DEVICE_LABEL PROFILE TARGET SUBTARGET DTS IMAGE GROUPS KEY_PACKAGES FORBIDDEN_PACKAGES
  # shellcheck disable=SC1090
  source "$f"
  for v in DEVICE_ID DEVICE_LABEL PROFILE FIRMWARE_NAME TARGET SUBTARGET DTS IMAGE GROUPS KEY_PACKAGES; do
    [ -n "${!v:-}" ] || die "$f is missing $v"
  done
  [ -z "${DEVICE_GROUPS[$DEVICE_ID]:-}" ] || die "duplicate DEVICE_ID: $DEVICE_ID"
  DEVICE_GROUPS[$DEVICE_ID]="$GROUPS"
  ALL_DEVICES+=("$DEVICE_ID")
done

# ---------------------------------------------------------------------------
# Expand the selection: all / group / device id / comma-or-space list.
# ---------------------------------------------------------------------------
SELECTED=()
add_device() {
  local d="$1" x
  for x in "${SELECTED[@]:-}"; do
    [ "$x" = "$d" ] && return 0
  done
  SELECTED+=("$d")
}

TOKENS=$(printf '%s' "$SELECTION" | tr '+,' '  ')
for token in $TOKENS; do
  case "$token" in
    all)
      for d in "${ALL_DEVICES[@]}"; do add_device "$d"; done
      ;;
    *)
      if [ -n "${DEVICE_GROUPS[$token]:-}" ]; then
        add_device "$token"
      else
        found=0
        for d in "${ALL_DEVICES[@]}"; do
          case " ${DEVICE_GROUPS[$d]} " in
            *" $token "*) add_device "$d"; found=1 ;;
          esac
        done
        [ "$found" -eq 1 ] || die "unknown device or group: $token"
      fi
      ;;
  esac
done
[ "${#SELECTED[@]}" -gt 0 ] || die "device selection is empty"

DEVICES_JSON=$(printf '%s\n' "${SELECTED[@]}" | python3 -c \
  'import json, sys; print(json.dumps([line.strip() for line in sys.stdin if line.strip()]))')

log "source: ${SOURCE_REPO}@${SOURCE_REF}"
if [ -n "$PACKAGES_REPO" ]; then
  log "packages: ${PACKAGES_REPO}"
else
  log "packages: source default feeds.conf.default"
fi
log "devices (${#SELECTED[@]}): ${SELECTED[*]}"

emit source_repo "$SOURCE_REPO"
emit packages_repo "$PACKAGES_REPO"
emit source_ref "$SOURCE_REF"
emit devices "$DEVICES_JSON"
emit count "${#SELECTED[@]}"

env_emit SOURCE_REPO "$SOURCE_REPO"
env_emit PACKAGES_REPO "$PACKAGES_REPO"
env_emit SOURCE_REF "$SOURCE_REF"
