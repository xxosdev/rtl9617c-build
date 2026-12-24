#!/usr/bin/env bash
# Build .config from common + device config, run defconfig and assert the result.
set -euo pipefail
source "$(dirname "$0")/lib.sh"

ROOT="${1:-${WRT_DIR:?}}"
META="$GITHUB_WORKSPACE/devices/${DEVICE_ID}.conf"
[ -f "$META" ] || die "device metadata not found: $META"
# shellcheck disable=SC1090
source "$META"
: "${PROFILE:?}" "${TARGET:?}" "${SUBTARGET:?}"

# Shared key packages (new common package groups). Device-specific entries stay
# in devices/<id>.conf.
COMMON_KEY_PACKAGES=""
KEY_PACKAGE_FILE="$GITHUB_WORKSPACE/configs/key-packages.conf"
if [ -f "$KEY_PACKAGE_FILE" ]; then
  # shellcheck disable=SC1090
  source "$KEY_PACKAGE_FILE"
fi

COMMON="$GITHUB_WORKSPACE/configs/common.config"
COMMON_DEV_CFG="${COMMON_CONFIG:-}"
DEVCFG="$GITHUB_WORKSPACE/configs/devices/${DEVICE_ID}.config"
OUT="$GITHUB_WORKSPACE/out"
LOG="$OUT/defconfig.log"
mkdir -p "$OUT"
: > "$LOG"

cd "$ROOT"

[ -f "target/linux/${TARGET}/image/Makefile" ] \
  || die "target image Makefile not found: target/linux/${TARGET}/image/Makefile"
[ -f "target/linux/${TARGET}/dts/${DTS}.dts" ] \
  || die "device DTS not found: target/linux/${TARGET}/dts/${DTS}.dts"

write_base() {
  # Re-adding target/device lines after a defconfig produces "changes choice
  # state" overrides. Strip the previous selection before appending.
  [ -f .config ] || : > .config
  sed -i "/^CONFIG_TARGET_${TARGET}=/d; /^CONFIG_TARGET_${TARGET}_${SUBTARGET}=/d; /^CONFIG_TARGET_${TARGET}_${SUBTARGET}_DEVICE_/d" .config
  cat "$COMMON" >> .config
  if [ -n "$COMMON_DEV_CFG" ] && [ -f "$GITHUB_WORKSPACE/$COMMON_DEV_CFG" ]; then
    cat "$GITHUB_WORKSPACE/$COMMON_DEV_CFG" >> .config
  fi
  [ -f "$DEVCFG" ] && cat "$DEVCFG" >> .config
  {
    echo "CONFIG_TARGET_${TARGET}=y"
    echo "CONFIG_TARGET_${TARGET}_${SUBTARGET}=y"
    echo "CONFIG_TARGET_${TARGET}_${SUBTARGET}_DEVICE_${PROFILE}=y"
  } >> .config
}

run_defconfig() {
  local round="$1"
  log "make defconfig (${round})"
  if ! make defconfig 2>&1 | tee -a "$LOG"; then
    die "make defconfig failed; see $LOG"
  fi
}

rm -f .config
write_base
run_defconfig "1/2"
write_base
run_defconfig "2/2"

bash "$GITHUB_WORKSPACE/scripts/wf-cache.sh" fix-info "$ROOT"

if [ "${USE_CCACHE:-false}" = "true" ]; then
  sed -i '/^CONFIG_CCACHE=/d; /^# CONFIG_CCACHE is not set/d' .config
  echo 'CONFIG_CCACHE=y' >> .config
  if [ ! -x staging_dir/host/bin/ccache ]; then
    log "installing ccache host tool"
    if ! make tools/ccache/install -j"$(nproc)" >> "$LOG" 2>&1; then
      warn "ccache install failed; disabling CONFIG_CCACHE"
      sed -i 's/^CONFIG_CCACHE=y/# CONFIG_CCACHE is not set/' .config
    fi
  fi
fi

# ---------------------------------------------------------------------------
# Assertions
# ---------------------------------------------------------------------------
grep -qx "CONFIG_TARGET_${TARGET}_${SUBTARGET}_DEVICE_${PROFILE}=y" .config \
  || die "device profile not selected: ${PROFILE}"

# Save the generated config before assertions so failed runs still upload it.
cp -f .config "$OUT/Config-${DEVICE_ID}.txt"
[ -f tmp/.targetinfo ] && cp -f tmp/.targetinfo "$OUT/targetinfo.txt"
[ -f tmp/.packageinfo ] && cp -f tmp/.packageinfo "$OUT/packageinfo.txt"

for p in ${COMMON_KEY_PACKAGES:-} ${KEY_PACKAGES:-}; do
  grep -qx "CONFIG_PACKAGE_${p}=y" .config \
    || die "key package not enabled: ${p}"
  log "OK package: $p"
done

for sym in CONFIG_KERNEL_DEBUG_INFO CONFIG_KERNEL_DEBUG_INFO_BTF; do
  grep -qx "${sym}=y" .config \
    || die "kernel config not enabled: ${sym}"
done
grep -qx '# CONFIG_KERNEL_DEBUG_INFO_REDUCED is not set' .config \
  || die "kernel config must be disabled: CONFIG_KERNEL_DEBUG_INFO_REDUCED"
log "kernel BTF config OK"

for sym in CONFIG_ZMESH_BUILD_FULL CONFIG_ZMESH_ENABLE_DLOPEN CONFIG_ZMESH_AGENT_MOD_ZWRT; do
  grep -qx "${sym}=y" .config \
    || die "ZMesh config not enabled: ${sym}"
done
grep -qx '# CONFIG_ZMESH_AGENT_MOD_QWRT is not set' .config \
  || die "ZMesh config must be disabled: CONFIG_ZMESH_AGENT_MOD_QWRT"
log "ZMesh config OK"

for p in ${FORBIDDEN_PACKAGES:-}; do
  if grep -qE "^CONFIG_PACKAGE_${p}=(y|m)$" .config; then
    die "forbidden package enabled: ${p}"
  fi
done

# Device package closure: everything in Target-Profile-Packages must be
# selected, otherwise image assembly fails late in target/linux/install.
TI="tmp/.targetinfo"
[ -f "$TI" ] || die "missing $TI; defconfig did not produce target metadata"
DEVPKGS=$(awk -v p="DEVICE_${PROFILE}" '
  $0 == "Target-Profile: " p { f = 1; next }
  f && /^Target-Profile:/ { f = 0 }
  f && /^Target-Profile-Packages:/ { sub(/^Target-Profile-Packages:[ \t]*/, ""); print; exit }
' "$TI")

if [ -z "$DEVPKGS" ]; then
  warn "no Target-Profile-Packages found for DEVICE_${PROFILE}"
else
  missing=""
  modonly=""
  checked=0
  for p in $DEVPKGS; do
    case "$p" in -*) continue ;; esac
    p=${p%%:*}
    checked=$((checked + 1))

    # Some DEVICE_PACKAGES entries are virtual packages. Accept any provider
    # selected by defconfig instead of looking only for CONFIG_PACKAGE_<name>.
    case "$p" in
      tc)              providers="tc tc-tiny tc-bpf tc-full" ;;
      mtr)             providers="mtr mtr-nojson mtr-json" ;;
      conntrack-tools) providers="conntrack-tools conntrack conntrackd" ;;
      *)               providers="$p" ;;
    esac

    found=0
    mod=0
    for prov in $providers; do
      if grep -qx "CONFIG_PACKAGE_${prov}=y" .config; then
        found=1
        break
      fi
      if grep -qx "CONFIG_PACKAGE_${prov}=m" .config; then
        mod=1
      fi
    done

    if [ "$found" -eq 1 ]; then
      continue
    elif [ "$mod" -eq 1 ]; then
      modonly="$modonly $p"
    else
      missing="$missing $p"
      warn "missing package ${p}; related config lines:"
      grep -E "^CONFIG_PACKAGE_(${providers// /|})=" .config || true
    fi
  done
  [ -z "$modonly" ] || warn "device packages built as =m (not installed by default):$modonly"
  [ -z "$missing" ] || die "device packages not selected:$missing"
  log "device package closure OK (${checked} entries)"
fi

# ---------------------------------------------------------------------------
# Optional one-off extra packages.
# ---------------------------------------------------------------------------
if [ -n "${EXTRA_PACKAGES:-}" ]; then
  for p in $EXTRA_PACKAGES; do
    case "$p" in
      -*)
        sym="${p#-}"
        sed -i "/^CONFIG_PACKAGE_${sym}=/d; /^# CONFIG_PACKAGE_${sym} is not set$/d" .config
        echo "# CONFIG_PACKAGE_${sym} is not set" >> .config
        ;;
      *)
        sym="$p"
        sed -i "/^CONFIG_PACKAGE_${sym}=/d; /^# CONFIG_PACKAGE_${sym} is not set$/d" .config
        echo "CONFIG_PACKAGE_${sym}=y" >> .config
        ;;
    esac
  done
  run_defconfig "extra"
  for p in $EXTRA_PACKAGES; do
    case "$p" in
      -*) sym="${p#-}"; grep -qx "# CONFIG_PACKAGE_${sym} is not set" .config || die "failed to disable ${sym}" ;;
      *)  sym="$p";     grep -qx "CONFIG_PACKAGE_${sym}=y" .config || die "failed to enable ${sym}" ;;
    esac
  done
fi

# Refresh the saved config after the optional extra-package round.
cp -f .config "$OUT/Config-${DEVICE_ID}.txt"

log "config OK: ${DEVICE_ID} / ${PROFILE}"
grep -E '^CONFIG_TARGET_(BOARD|SUBTARGET|.*DEVICE_)' .config | head -20 || true
