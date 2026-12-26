#!/usr/bin/env bash
# PassWall2: build only the LuCI shell and download the official arm64 cores.
# The Go cores are intentionally not built; Xray/Geoview binaries are pinned and
# placed in the source files/ overlay.
set -euo pipefail

PLUGIN_DIR="${PLUGIN_DIR:?}"
WRT_DIR="${WRT_DIR:?}"
MK="$PLUGIN_DIR/Makefile"
[ -f "$MK" ] || { echo "::error::luci-app-passwall2 Makefile not found"; exit 1; }

# 1. Drop core/data dependencies; the binaries/data are downloaded below.
sed -i \
  -e 's/+geoview//g' \
  -e 's/+v2ray-geoip//g' \
  -e 's/+v2ray-geosite//g' \
  -e 's/+xray-core//g' \
  -e 's/+sing-box//g' \
  "$MK"

# 2. Remove the package config block that selects xray-core/sing-box and the
#    optional Go cores. The LuCI shell does not need those selections.
python3 - "$MK" <<'PY'
import re
import sys

path = sys.argv[1]
with open(path) as fh:
    text = fh.read()

new = re.sub(
    r"(?ms)^define Package/\$\(PKG_NAME\)/config\n.*?^endef\n",
    "",
    text,
    count=1,
)
if new == text:
    print("::warning::luci-app-passwall2 config block not found; leaving Makefile unchanged")
else:
    with open(path, "w") as fh:
        fh.write(new)
    print("removed luci-app-passwall2 core config block")
PY

# 3. Download pinned official arm64 binaries into the source files/ overlay.
BIN_DIR="$WRT_DIR/files/usr/bin"
DATA_DIR="$WRT_DIR/files/usr/share/v2ray"
mkdir -p "$BIN_DIR" "$DATA_DIR"

XRAY_VER="v26.12.22"
XRAY_URL="https://github.com/XTLS/Xray-core/releases/download/${XRAY_VER}/Xray-linux-arm64-v8a.zip"
XRAY_DGST_URL="${XRAY_URL}.dgst"

GEOVIEW_VER="0.2.9"
GEOVIEW_URL="https://github.com/snowie2000/geoview/releases/download/${GEOVIEW_VER}/geoview-linux-arm64"

tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT

echo "downloading Xray ${XRAY_VER}"
curl -fsSL --retry 3 --connect-timeout 20 -o "$tmp/xray.zip" "$XRAY_URL"
curl -fsSL --retry 3 --connect-timeout 20 -o "$tmp/xray.dgst" "$XRAY_DGST_URL"

expected=$(sed -n 's/^SHA2-256= *//p' "$tmp/xray.dgst" | head -n1)
[ -n "$expected" ] || { echo "::error::cannot parse Xray SHA256 from dgst"; exit 1; }
actual=$(sha256sum "$tmp/xray.zip" | awk '{print $1}')
[ "$actual" = "$expected" ] \
  || { echo "::error::Xray SHA256 mismatch: ${actual} != ${expected}"; exit 1; }

python3 - "$tmp/xray.zip" "$tmp/xray" <<'PY'
import sys
import zipfile

archive, target = sys.argv[1], sys.argv[2]
with zipfile.ZipFile(archive) as zf:
    for name in ("xray", "geoip.dat", "geosite.dat"):
        zf.extract(name, target)
PY

install -m 0755 "$tmp/xray/xray" "$BIN_DIR/xray"
install -m 0644 "$tmp/xray/geoip.dat" "$DATA_DIR/geoip.dat"
install -m 0644 "$tmp/xray/geosite.dat" "$DATA_DIR/geosite.dat"

echo "downloading Geoview ${GEOVIEW_VER}"
curl -fsSL --retry 3 --connect-timeout 20 -o "$BIN_DIR/geoview" "$GEOVIEW_URL"
chmod 0755 "$BIN_DIR/geoview"

echo "PassWall2 shell + Xray/Geoview ready"
