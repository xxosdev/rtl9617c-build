#!/usr/bin/env bash
# EasyTier: the core package downloads the official precompiled arm64 zip.
# Pin the version here so the package and LuCI app share the same value.
set -euo pipefail

PLUGIN_DIR="${PLUGIN_DIR:?}"
VERSION_FILE="$(dirname "$PLUGIN_DIR")/version.mk"

cat > "$VERSION_FILE" <<'EOF'
# Pinned by the build repository. EasyTier 2.7.0 has an aarch64 release asset.
EASYTIER_VERSION=2.7.0
EOF

echo "EasyTier version pinned to 2.7.0"
