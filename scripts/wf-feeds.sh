#!/usr/bin/env bash
# Update and install feeds, then normalise permissions.
set -euo pipefail
source "$(dirname "$0")/lib.sh"

ROOT="${1:-${WRT_DIR:?}}"
cd "$ROOT"

if [ -n "${PACKAGES_REPO:-}" ]; then
  [ -f "$GITHUB_WORKSPACE/configs/feeds.conf" ] \
    || die "configs/feeds.conf not found"
  cp "$GITHUB_WORKSPACE/configs/feeds.conf" feeds.conf.default
  sed -i "s#^src-git rtl9617c .*#src-git rtl9617c https://github.com/${PACKAGES_REPO}.git;main#" feeds.conf.default
  grep -q '^src-git rtl9617c ' feeds.conf.default \
    || echo "src-git rtl9617c https://github.com/${PACKAGES_REPO}.git;main" >> feeds.conf.default
  log "rtl9617c feed: ${PACKAGES_REPO}"
else
  # Keep the source's own feed set, but drop the unused video feed. It pulls
  # qt5/qt6 into dependency resolution and is not needed by this target.
  sed -i 's#^src-git video #\#src-git video #' feeds.conf.default
  log "using source feeds.conf.default"
fi

log "feeds.conf.default:"
grep -E '^src-' feeds.conf.default || true

log "feeds update -a"
./scripts/feeds update -a

# OpenWrt's feed script does not always initialise submodules.
for feed in feeds/*; do
  [ -d "$feed/.git" ] || continue
  [ -f "$feed/.gitmodules" ] || continue
  log "submodules: $feed"
  git -C "$feed" submodule update --init --recursive --depth=1 \
    || warn "submodule update failed for $feed"
done

# openwrt-fttr declares Kconfig symbols that depend on PACKAGE_openwrt-fttr
# while the package also depends on those symbols. Replace the platform-specific
# DEPENDS with a minimal set so defconfig stops reporting recursive dependencies.
FTTR_MK="feeds/rtl9617c/openwrt-fttr/fttr/Makefile"
if [ -f "$FTTR_MK" ]; then
  sed -i -E 's|^[[:space:]]*DEPENDS:=.*|  DEPENDS:=$(RUST_ARCH_DEPENDS) +libuci +uci +ubus +firewall4 +dnsmasq|' "$FTTR_MK"
fi

# luci-app-fwknopd creates an upstream Kconfig cycle:
#   fwknopd -> luci-app-fwknopd -> FWKNOPD_GPG -> fwknopd
# RTL9617C images do not use it; drop the LuCI app before feeds install.
find feeds/luci -type d -name 'luci-app-fwknopd' -exec rm -rf {} + 2>/dev/null || true

log "feeds install -a"
./scripts/feeds install -a

# Record the exact rtl9617c-packages commit for release metadata.
if [ -d feeds/rtl9617c/.git ]; then
  PACKAGES_COMMIT=$(git -C feeds/rtl9617c rev-parse HEAD)
  env_emit PACKAGES_COMMIT "$PACKAGES_COMMIT"
  printf '%s\n' "$PACKAGES_COMMIT" > "$ROOT/.packages_commit"
  log "packages commit: ${PACKAGES_COMMIT}"
else
  warn "feeds/rtl9617c is not a git checkout; packages commit unknown"
fi

# rpcd exec plugins and ucode files must be executable.
chmod -R go-w feeds/luci feeds/packages 2>/dev/null || true
find feeds/luci -path '*/root/usr/share/rpcd/ucode/*' -type f -exec chmod 0755 {} + 2>/dev/null || true
find feeds/luci -path '*/root/usr/share/rpcd/acl.d/*.json' -type f -exec chmod 0644 {} + 2>/dev/null || true
find feeds -path '*/root/usr/libexec/rpcd/*' -type f -print 2>/dev/null | while IFS= read -r f; do
  [ "$(head -c 2 "$f" 2>/dev/null)" = '#!' ] || continue
  tr -d '\r' < "$f" > "$f.lf" && cat "$f.lf" > "$f" && rm -f "$f.lf"
  chmod 0755 "$f"
done || true

log "feeds ready"
