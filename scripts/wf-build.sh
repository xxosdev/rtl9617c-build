#!/usr/bin/env bash
# Build toolchain or full firmware, with failure diagnostics.
set -euo pipefail
source "$(dirname "$0")/lib.sh"

MODE="${1:-firmware}"
ROOT="${2:-${WRT_DIR:?}}"
OUT="$GITHUB_WORKSPACE/out"
LOG="$OUT/build.log"
mkdir -p "$OUT"
: > "$LOG"
cd "$ROOT"

JOBS=$(awk -v p="$(nproc)" '/^MemAvailable:/{m=int($2/2097152)+1} END{print (m<p?m:p)}' /proc/meminfo)
[ "${JOBS:-0}" -ge 1 ] 2>/dev/null || JOBS=1
log "mode=${MODE} jobs=${JOBS}"

run_make() {
  local tag="$1"; shift
  log "make $* [${tag}]"
  set -o pipefail
  make "$@" 2>&1 | tee -a "$LOG"
  return "${PIPESTATUS[0]}"
}

if [ "$MODE" = "toolchain" ]; then
  if ! run_make tools -j"$JOBS" tools/install; then
    warn "parallel tools/install failed; retrying verbosely"
    run_make tools-verbose -j1 V=s tools/install || die "tools/install failed"
  fi
  if ! run_make toolchain -j"$JOBS" toolchain/install; then
    warn "parallel toolchain/install failed; retrying verbosely"
    run_make toolchain-verbose -j1 V=s toolchain/install || die "toolchain/install failed"
  fi
  mkdir -p tmp && echo 1 > tmp/.build
  env_emit BUILD_STATUS toolchain
  log "toolchain ready"
  exit 0
fi

# ---------------------------------------------------------------------------
# Download
# ---------------------------------------------------------------------------
ok=0
for i in 1 2 3; do
  if run_make download -j"$JOBS" download; then ok=1; break; fi
  warn "make download attempt ${i} failed"
  sleep 5
done
[ "$ok" -eq 1 ] || die "make download failed after 3 attempts"
[ -d dl ] && find dl -size -1024c -type f -exec rm -f {} + 2>/dev/null || true
log "dl files: $(find dl -type f 2>/dev/null | wc -l)"

# ---------------------------------------------------------------------------
# Compile
# ---------------------------------------------------------------------------
ok=0
if run_make build -j"$JOBS"; then
  ok=1
else
  failed_sub=$(grep -oE 'ERROR: [^ ]+ failed to build' "$LOG" | tail -1 \
    | sed 's/^ERROR: //; s/ failed to build$//' || true)
  if [ -n "$failed_sub" ]; then
    warn "build failed in ${failed_sub}; rerunning with V=s"
    case "$failed_sub" in
      target/linux) run_make diagnose -j1 V=s target/linux/install || true ;;
      package/*)    run_make diagnose -j1 V=s "$failed_sub/compile" || true ;;
      *)            run_make diagnose -j1 V=s || true ;;
    esac
  else
    warn "no failed subdir parsed; retrying single-threaded"
    if run_make retry-j1 -j1; then
      ok=1
    else
      run_make diagnose -j1 V=s || true
    fi
  fi
fi

if [ "$ok" -ne 1 ]; then
  echo "::group::candidate error lines"
  grep -nE '(^|[[:space:]])(ERROR:|error:|\*\*\* .*Error [0-9]+)|unable to select packages|no such package|Image too big|not found' \
    "$LOG" | tail -40 || true
  echo "::endgroup::"
  die "build failed; see ${LOG}"
fi

# Freeze host/hostpkg stamps so the next cached run can skip hostpkg builds.
if [ -d build_dir ]; then
  find build_dir/host build_dir/hostpkg -maxdepth 3 -type f \
    \( -name '.prepared*' -o -name '.configured*' -o -name '.built*' -o -name '.quilt_*' \) \
    2>/dev/null > /tmp/host-stamps.list || true
  if [ -s /tmp/host-stamps.list ]; then
    mkdir -p staging_dir/host
    tar -czf staging_dir/host/.host-stamps.tar.gz -T /tmp/host-stamps.list
    log "froze $(wc -l < /tmp/host-stamps.list) host stamps"
  fi
fi

env_emit BUILD_STATUS success
log "build success"
