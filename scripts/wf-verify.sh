#!/usr/bin/env bash
# Verify the produced image, manifest, rootfs overlay and forbidden packages.
set -euo pipefail
source "$(dirname "$0")/lib.sh"

ROOT="${1:-${WRT_DIR:?}}"
META="$GITHUB_WORKSPACE/devices/${DEVICE_ID}.conf"
[ -f "$META" ] || die "device metadata not found: $META"
# shellcheck disable=SC1090
source "$META"
: "${PROFILE:?}" "${TARGET:?}" "${SUBTARGET:?}" "${IMAGE:?}"
FORBIDDEN_PACKAGES="${FORBIDDEN_PACKAGES:-}"

COMMON_KEY_PACKAGES=""
KEY_PACKAGE_FILE="$GITHUB_WORKSPACE/configs/key-packages.conf"
if [ -f "$KEY_PACKAGE_FILE" ]; then
  # shellcheck disable=SC1090
  source "$KEY_PACKAGE_FILE"
fi

cd "$ROOT"
IMGDIR="bin/targets/${TARGET}/${SUBTARGET}"
[ -d "$IMGDIR" ] || die "image directory not found: $IMGDIR"
IMG="$IMGDIR/${IMAGE}"
if [ ! -s "$IMG" ]; then
  # OpenWrt prefixes the image with the device/profile name, e.g.
  # openwrt-...-sysupgrade.itb. Accept any sysupgrade.itb in the directory.
  IMG=$(find "$IMGDIR" -maxdepth 1 -type f -name '*sysupgrade.itb' -print -quit 2>/dev/null || true)
fi
[ -n "$IMG" ] && [ -s "$IMG" ] \
  || die "image missing or empty (looked for ${IMAGE} and *sysupgrade.itb in ${IMGDIR})"

# Give the firmware a human-readable name: <profile>-<build date>-sysupgrade.itb
FIRMWARE_NAME="${FIRMWARE_NAME:-$PROFILE}"
BUILD_DATE=$(date +%Y%m%d)
NAMED_IMG="$IMGDIR/${FIRMWARE_NAME}-${BUILD_DATE}-sysupgrade.itb"
if [ "$IMG" != "$NAMED_IMG" ]; then
  log "renaming image to $(basename "$NAMED_IMG")"
  cp -f "$IMG" "$NAMED_IMG"
  rm -f "$IMG"
  IMG="$NAMED_IMG"
fi
log "image: $IMG ($(du -h "$IMG" | cut -f1))"

# Checksums (firmware directory only).
(
  cd "$IMGDIR"
  find . -maxdepth 1 -type f ! -name 'sha256sums' -exec sha256sum {} + > sha256sums
)

MANIFEST=$(find "$IMGDIR" -maxdepth 1 -name '*.manifest' -print -quit 2>/dev/null || true)
[ -n "$MANIFEST" ] || die "no *.manifest found in ${IMGDIR}"

for p in ${COMMON_KEY_PACKAGES:-} ${KEY_PACKAGES:-}; do
  grep -q "^${p} " "$MANIFEST" || die "manifest missing key package: ${p}"
done
for p in $FORBIDDEN_PACKAGES; do
  if grep -q "^${p} " "$MANIFEST"; then
    die "forbidden package present in image: ${p}"
  fi
done
log "manifest checks OK"

ROOTFS=$(find build_dir -maxdepth 2 -type d -name 'root-*' -print -quit 2>/dev/null || true)
[ -n "$ROOTFS" ] || die "rootfs directory not found under build_dir"
log "rootfs: $ROOTFS"

check_overlay() {
  local src="$1" f
  [ -d "$src" ] || return 0
  while IFS= read -r -d '' f; do
    [ -f "$ROOTFS/$f" ] || die "overlay file missing from rootfs: ${f#./}"
  done < <(cd "$src" && find . -type f ! -name '.gitkeep' ! -name '*.md' -print0)
}

check_overlay "$GITHUB_WORKSPACE/files/common"
check_overlay "$GITHUB_WORKSPACE/boards/${DEVICE_ID}/files"

# Downloaded cores/binaries are not in the repo overlay; check the actual rootfs.
if grep -qx 'CONFIG_PACKAGE_luci-app-passwall2=y' "$ROOT/.config"; then
  for f in usr/bin/xray usr/bin/geoview usr/share/v2ray/geoip.dat usr/share/v2ray/geosite.dat; do
    [ -f "$ROOTFS/$f" ] || die "PassWall2 asset missing from rootfs: $f"
  done
  log "PassWall2 assets OK"
fi
if grep -qx 'CONFIG_PACKAGE_luci-app-easytier=y' "$ROOT/.config"; then
  for f in usr/bin/easytier-core usr/bin/easytier-cli; do
    [ -f "$ROOTFS/$f" ] || die "EasyTier asset missing from rootfs: $f"
  done
  log "EasyTier assets OK"
fi

check_any_asset() {
  local label="$1"; shift
  local f
  for f in "$@"; do
    if [ -f "$ROOTFS/$f" ]; then
      log "${label} asset OK: $f"
      return 0
    fi
  done
  die "${label} asset missing from rootfs: $*"
}

if grep -qx 'CONFIG_PACKAGE_luci-app-lumen=y' "$ROOT/.config"; then
  check_any_asset Lumen usr/sbin/lumend usr/bin/lumend
fi
if grep -qx 'CONFIG_PACKAGE_xxstyle-stun=y' "$ROOT/.config"; then
  check_any_asset XxStyle-STUN usr/libexec/xxstyle-stun
fi
if grep -qx 'CONFIG_PACKAGE_xxstyle-data=y' "$ROOT/.config"; then
  check_any_asset XxStyle-data usr/libexec/xxstyle-run etc/init.d/xxstyle-collector
fi
if grep -qx 'CONFIG_PACKAGE_ddns-go=y' "$ROOT/.config"; then
  check_any_asset ddns-go usr/bin/ddns-go usr/sbin/ddns-go
fi
if grep -qx 'CONFIG_PACKAGE_luci-app-rtl9617c-iptv-v2=y' "$ROOT/.config"; then
  for f in usr/sbin/rtl9617c-iptv-msd usr/sbin/rtl9617c-iptv-m2u-joiner \
           etc/init.d/rtl9617c-iptv-v2 usr/libexec/rtl9617c-iptv-v2-apply \
           usr/share/ucode/rtl9617c/iptv_v2.uc \
           usr/share/luci/menu.d/luci-app-rtl9617c-iptv-v2.json; do
    [ -f "$ROOTFS/$f" ] || die "IPTV v2 asset missing from rootfs: $f"
  done
  log "IPTV v2 assets OK"
fi
if grep -qx 'CONFIG_PACKAGE_luci-app-rtl9617c-multiwan=y' "$ROOT/.config"; then
  for f in etc/init.d/rtl9617c-multiwan usr/libexec/rtl9617c-multiwan-apply \
           usr/libexec/rtl9617c-multiwan-trackd \
           usr/share/ucode/rtl9617c/multiwan_nft.uc \
           usr/share/luci/menu.d/luci-app-rtl9617c-multiwan.json; do
    [ -f "$ROOTFS/$f" ] || die "Multi-WAN asset missing from rootfs: $f"
  done
  log "Multi-WAN assets OK"
fi

if grep -qx 'CONFIG_PACKAGE_luci-app-zmesh=y' "$ROOT/.config"; then
  for f in usr/sbin/zmeshd usr/sbin/zmesh-upgrade usr/bin/zmesh-ctl \
           usr/sbin/zmesh-agent \
           etc/config/zmesh etc/init.d/zmeshd etc/init.d/zmesh-agent \
           etc/hotplug.d/button/50-zmesh-wps etc/uci-defaults/90-zmesh-migrate \
           lib/upgrade/keep.d/zmeshd \
           usr/lib/libzmeshd_ir.so \
           usr/libexec/zmesh/sync-local-wifi \
           usr/libexec/zmesh/hooks.d/roam.d/10-bridge-fdb.sh \
           usr/share/rpcd/ucode/luci.zmesh \
           usr/share/luci/menu.d/luci-app-zmesh.json \
           usr/share/rpcd/acl.d/luci-app-zmesh.json \
           www/cgi-bin/zmesh-fw \
           www/luci-static/resources/view/zmesh/overview.js \
           www/luci-static/resources/view/zmesh/nodes.js \
           www/luci-static/resources/view/zmesh/quick.js \
           www/luci-static/resources/view/zmesh/advanced.js \
           www/luci-static/resources/zmesh/api.js \
           www/luci-static/resources/zmesh/zmesh.css; do
    [ -f "$ROOTFS/$f" ] || die "ZMesh asset missing from rootfs: $f"
  done
  [ -d "$ROOTFS/usr/share/zmesh/profiles" ] \
    || die "ZMesh profiles directory missing from rootfs"
  for f in generic_openwrt.json mtk_mtwifi_generic.json qca_qsdk_generic.json \
           qwrt_qcom_qsdk12.json qwrt_unified.json; do
    [ -f "$ROOTFS/usr/share/zmesh/profiles/$f" ] \
      || die "ZMesh profile missing from rootfs: $f"
  done

  ZMESH_CFG="$ROOTFS/etc/config/zmesh"
  grep -q "option enabled '0'" "$ZMESH_CFG" \
    || die "ZMesh default enabled must be 0"
  grep -q "option mobility_domain '5878'" "$ZMESH_CFG" \
    || die "ZMesh default mobility_domain must be 5878"
  grep -q "option mesh_id 'XxMesh-11S-BACKHAUL'" "$ZMESH_CFG" \
    || die "ZMesh default mesh_id must be XxMesh-11S-BACKHAUL"

  for proto in easymesh tplink_tpds zte_oem zml2 zmesh_ext owrt_ubus aimesh xxeasymesh; do
    grep -aq "$proto" "$ROOTFS/usr/lib/libzmeshd_ir.so" \
      || die "ZMesh builtin protocol missing from libzmeshd_ir.so: $proto"
  done

  if find "$ROOTFS/etc" "$ROOTFS/usr" "$ROOTFS/www" \
       \( -iname '*zmesh*telnet*' -o -iname '*zmesh*private*' \) 2>/dev/null | grep -q .; then
    die "ZMesh telnet/private backend script present in rootfs"
  fi
  log "ZMesh assets/defaults/8 builtins OK"
fi

# The stamp date is generated when the build starts; a build that crosses
# midnight Asia/Shanghai must still verify against the date written into the
# rootfs, not the date at verification time.
STAMP_RE="Build R[0-9]{2}\.[0-9]{2}\.[0-9]{2} By"
AUTHOR_URL="https://github.com/xxxpush/xxwrt"
STATUS_JS="www/luci-static/resources/view/status/include/10_system.js"
[ -f "$ROOTFS/$STATUS_JS" ] || die "missing rootfs file: $STATUS_JS"
grep -Eq "$STAMP_RE" "$ROOTFS/$STATUS_JS" \
  || die "build stamp missing from rootfs $STATUS_JS: ${STAMP_RE}"
grep -Fq "href: '${AUTHOR_URL}'" "$ROOTFS/$STATUS_JS" \
  || die "build author link missing from rootfs $STATUS_JS: ${AUTHOR_URL}"
grep -Fq "'Xx'" "$ROOTFS/$STATUS_JS" \
  || die "build author text missing from rootfs $STATUS_JS"
STAMP_FOUND=$(grep -Eo "$STAMP_RE" "$ROOTFS/$STATUS_JS" | head -n 1 || true)
log "build stamp OK: ${STAMP_FOUND} Xx (${AUTHOR_URL})"

if [ -d "$ROOTFS/lib/modules" ]; then
  count=$(find "$ROOTFS/lib/modules" -type f -name '*.ko*' 2>/dev/null | wc -l)
  log "kernel modules: ${count}"
  [ "$count" -gt 0 ] || die "no kernel modules found in rootfs"
else
  die "rootfs has no lib/modules"
fi

log "verify OK"
