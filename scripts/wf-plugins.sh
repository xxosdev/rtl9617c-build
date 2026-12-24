#!/usr/bin/env bash
# Install optional plugins from plugins/plugins.conf and local packages/.
set -euo pipefail
source "$(dirname "$0")/lib.sh"

ROOT="${1:-${WRT_DIR:?}}"
cd "$ROOT"
DEST="package/custom"
mkdir -p "$DEST"

trim() { sed -e 's/^[[:space:]]*//' -e 's/[[:space:]]*$//'; }

copy_local_packages() {
  local src="$GITHUB_WORKSPACE/packages" p
  [ -d "$src" ] || return 0
  for p in "$src"/*; do
    [ -d "$p" ] || continue
    rm -rf "$DEST/$(basename "$p")"
    cp -a "$p" "$DEST/"
    rm -rf "$DEST/$(basename "$p")/.git"
    log "local package: $(basename "$p")"
  done
}
copy_local_packages

if [ "${PLUGINS_MODE:-manifest}" = "none" ]; then
  log "plugin manifest disabled"
  exit 0
fi

CONF="$GITHUB_WORKSPACE/plugins/plugins.conf"
[ -f "$CONF" ] || { warn "plugins.conf not found"; exit 0; }

while IFS='|' read -r name repo branch subdir enabled devices; do
  name=$(printf '%s' "$name" | trim)
  [ -n "$name" ] || continue
  case "$name" in \#*) continue ;; esac

  repo=$(printf '%s' "$repo" | trim)
  branch=$(printf '%s' "$branch" | trim)
  subdir=$(printf '%s' "$subdir" | trim)
  enabled=$(printf '%s' "$enabled" | trim | tr '[:upper:]' '[:lower:]')
  devices=$(printf '%s' "$devices" | trim)

  case "$enabled" in
    true|1|yes|on) ;;
    *) continue ;;
  esac

  if [ -n "$devices" ] && [ "$devices" != "all" ]; then
    case ",${devices}," in
      *",${DEVICE_ID},"*) ;;
      *) log "skip $name (not for ${DEVICE_ID})"; continue ;;
    esac
  fi

  [ -n "$repo" ] || die "plugin $name is missing repo"
  [ -n "$branch" ] || branch=main

  log "plugin: $name ($repo@$branch)"
  tmp=$(mktemp -d)
  if [[ "$branch" =~ ^[0-9a-fA-F]{40}$ ]]; then
    # A full commit SHA cannot be used with `git clone -b`; fetch it directly.
    if ! { git -C "$tmp" init -q src \
      && git -C "$tmp/src" remote add origin "$repo" \
      && git -C "$tmp/src" fetch --depth=1 origin "$branch" \
      && git -C "$tmp/src" checkout -q FETCH_HEAD; }; then
      rm -rf "$tmp"
      die "failed to fetch plugin: $repo@$branch"
    fi
  elif ! git clone --depth=1 -b "$branch" "$repo" "$tmp/src"; then
    rm -rf "$tmp"
    die "failed to clone plugin: $repo@$branch"
  fi
  if [ -f "$tmp/src/.gitmodules" ]; then
    git -C "$tmp/src" submodule update --init --recursive --depth=1 \
      || warn "submodule update failed for plugin $name"
  fi

  rm -rf "$DEST/$name"
  if [ -n "$subdir" ]; then
    [ -d "$tmp/src/$subdir" ] || { rm -rf "$tmp"; die "plugin $name subdir not found: $subdir"; }
    cp -a "$tmp/src/$subdir" "$DEST/$name"
  else
    cp -a "$tmp/src" "$DEST/$name"
    rm -rf "$DEST/$name/.git"
  fi
  rm -rf "$tmp"

  [ -f "$DEST/$name/Makefile" ] || die "plugin $name has no Makefile"
  if [ -f "$GITHUB_WORKSPACE/plugins/$name.sh" ]; then
    log "plugin hook: $name.sh"
    PLUGIN_DIR="$DEST/$name" WRT_DIR="$ROOT" DEVICE_ID="$DEVICE_ID" \
      bash "$GITHUB_WORKSPACE/plugins/$name.sh"
  fi
done < "$CONF"

log "plugins ready"
