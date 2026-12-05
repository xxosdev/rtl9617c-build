#!/usr/bin/env bash
# Copy common and per-device rootfs overlays into the source tree.
set -euo pipefail
source "$(dirname "$0")/lib.sh"

ROOT="${1:-${WRT_DIR:?}}"
mkdir -p "$ROOT/files"

copy_tree() {
  local src="$1"
  [ -d "$src" ] || return 0
  log "overlay: ${src#"$GITHUB_WORKSPACE"/}"
  cp -a "$src/." "$ROOT/files/"
}

copy_tree "$GITHUB_WORKSPACE/files/common"
copy_tree "$GITHUB_WORKSPACE/boards/${DEVICE_ID}/files"

# Git placeholders must not end up in the image.
find "$ROOT/files" -name '.gitkeep' -delete 2>/dev/null || true

# OpenWrt only runs executable uci-defaults / init.d / rpcd scripts.
find "$ROOT/files" -type f -path '*/etc/uci-defaults/*' -exec chmod 0755 {} + 2>/dev/null || true
find "$ROOT/files" -type f -path '*/etc/init.d/*' -exec chmod 0755 {} + 2>/dev/null || true
find "$ROOT/files" -type f -path '*/usr/libexec/rpcd/*' -exec chmod 0755 {} + 2>/dev/null || true
find "$ROOT/files" -type f -path '*/usr/share/rpcd/ucode/*' -exec chmod 0755 {} + 2>/dev/null || true
find "$ROOT/files" -type f -path '*/sbin/*' -exec chmod 0755 {} + 2>/dev/null || true
find "$ROOT/files" -type f -path '*/bin/*' -exec chmod 0755 {} + 2>/dev/null || true

log "overlay ready"
