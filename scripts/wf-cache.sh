#!/usr/bin/env bash
# Cache key calculation, preparation, backup and maintenance.
set -euo pipefail
source "$(dirname "$0")/lib.sh"

CMD="${1:-}"
shift || true
ROOT="${1:-${WRT_DIR:-/workdir/openwrt}}"

cache_key() {
  require_env SOURCE_REPO SOURCE_REF SOURCE_COMMIT DEVICE_ID GITHUB_WORKSPACE

  local src branch commit12 config_hash
  src=$(slug "$SOURCE_REPO")
  branch=$(slug "$SOURCE_REF")
  commit12="${SOURCE_COMMIT:0:12}"

  config_hash=$(
    { cat "$GITHUB_WORKSPACE/configs/common.config" 2>/dev/null
      cat "$GITHUB_WORKSPACE/configs/devices/${DEVICE_ID}.config" 2>/dev/null
      cat "$GITHUB_WORKSPACE/devices/${DEVICE_ID}.conf" 2>/dev/null
    } | sha256sum | cut -c1-12
  )

  local tc_key tc_prefix dl_key dl_prefix cc_key cc_prefix
  tc_key="rtl9617c-tc-v1-${src}-${branch}-${commit12}"
  tc_prefix="rtl9617c-tc-v1-${src}-${branch}-"
  dl_key="rtl9617c-dl-v1-${src}-${branch}-$(date -u +%Y%W)"
  dl_prefix="rtl9617c-dl-v1-${src}-${branch}-"
  cc_key="rtl9617c-cc-v1-${src}-${branch}-${commit12}-${config_hash}"
  cc_prefix="rtl9617c-cc-v1-${src}-${branch}-"

  emit TC_KEY "$tc_key"
  emit TC_PREFIX "$tc_prefix"
  emit DL_KEY "$dl_key"
  emit DL_PREFIX "$dl_prefix"
  emit CC_KEY "$cc_key"
  emit CC_PREFIX "$cc_prefix"
  emit CONFIG_HASH "$config_hash"

  env_emit TC_KEY "$tc_key"
  env_emit TC_PREFIX "$tc_prefix"
  env_emit DL_KEY "$dl_key"
  env_emit DL_PREFIX "$dl_prefix"
  env_emit CC_KEY "$cc_key"
  env_emit CC_PREFIX "$cc_prefix"
  env_emit CONFIG_HASH "$config_hash"
}

cache_prepare() {
  [ -d "$ROOT" ] || die "source dir not found: $ROOT"
  mkdir -p "$ROOT/.ccache" "$ROOT/staging_dir/host" "$ROOT/staging_dir/hostpkg" "$ROOT/tmp"

  log "age source mtimes so restored stamps win"
  find "$ROOT" \
    -path "$ROOT/.git" -prune -o \
    -path "$ROOT/build_dir" -prune -o \
    -path "$ROOT/staging_dir" -prune -o \
    -path "$ROOT/.ccache" -prune -o \
    -path "$ROOT/dl" -prune -o \
    -path "$ROOT/bin" -prune -o \
    -path "$ROOT/tmp" -prune -o \
    -type f -exec touch -d "2020-01-01 00:00:00 UTC" {} + 2>/dev/null || true

  log "refresh restored build stamps"
  find "$ROOT/build_dir" "$ROOT/staging_dir" -type f \
    \( -name '.*' -o -name '*stamp*' -o -name '.built' -o -name '.prepared' \
       -o -name '.configured' -o -name '.compiled' -o -name '.installed' \) \
    -exec touch {} + 2>/dev/null || true

  if [ -f "$ROOT/staging_dir/host/.host-stamps.tar.gz" ]; then
    tar -xzf "$ROOT/staging_dir/host/.host-stamps.tar.gz" -C "$ROOT" \
      || warn "failed to unpack frozen host stamps"
    log "unpacked frozen host stamps"
  fi

  # A cache saved by a failed run can contain toolchain stamps but no musl
  # headers. Drop it so the toolchain is rebuilt from a pristine dl/.
  local hdr_ok=0 d
  for d in "$ROOT"/staging_dir/toolchain-*/aarch64-openwrt-linux-musl/include \
           "$ROOT"/staging_dir/toolchain-*/aarch64-openwrt-linux-musl/sys-include; do
    [ -f "$d/stdio.h" ] && hdr_ok=1
  done
  if [ "$hdr_ok" -eq 0 ] && compgen -G "$ROOT/staging_dir/toolchain-*" >/dev/null; then
    warn "cached toolchain has no musl headers; dropping toolchain dirs"
    rm -rf "$ROOT"/build_dir/toolchain-* "$ROOT"/staging_dir/toolchain-*
  fi

  # A cached Go module tree under dl/ can be left incomplete after an
  # interrupted or failed build. Drop it so Go re-downloads a consistent set.
  if [ -d "$ROOT/dl/go-mod-cache" ]; then
    log "resetting Go module cache"
    rm -rf "$ROOT/dl/go-mod-cache"
  fi

  mkdir -p "$ROOT/tmp"
  echo 1 > "$ROOT/tmp/.build"
  log "cache prepared"
}

cache_fix_info() {
  [ -f "$ROOT/.config" ] || { warn "no .config; skipping toolchain info.mk fix"; return 0; }
  local gccv imk
  gccv=$(sed -n 's/^CONFIG_GCC_VERSION="\([^"]*\)".*/\1/p' "$ROOT/.config" | head -n1 || true)
  if [ -z "$gccv" ]; then
    warn "CONFIG_GCC_VERSION not found; leaving toolchain info.mk as-is"
    return 0
  fi
  for imk in "$ROOT"/staging_dir/toolchain-*/info.mk; do
    [ -f "$imk" ] || continue
    sed -i "s|^GCC_VERSION=.*|GCC_VERSION=$gccv|" "$imk"
    log "fixed GCC_VERSION=$gccv in $imk"
  done
}

cache_backup() {
  require_env GH_TOKEN GITHUB_REPOSITORY TC_KEY TC_PREFIX
  local tarball status
  status="${BUILD_STATUS:-}"
  if [ "$status" = "success" ]; then
    tarball="${TC_KEY}.tar.zst"
  else
    tarball="${TC_KEY}-early.tar.zst"
  fi

  cd "$ROOT"
  command -v zstd >/dev/null 2>&1 || die "zstd is required for cache backup"

  local paths=() p
  for p in staging_dir/host staging_dir/hostpkg staging_dir/toolchain-*; do
    [ -e "$p" ] && paths+=("$p")
  done
  [ "${#paths[@]}" -gt 0 ] || { warn "no cache directories to back up"; return 0; }

  log "creating ${tarball}"
  tar -I "zstd -T0 -3" -cf "$tarball" "${paths[@]}"

  local size
  size=$(stat -c%s "$tarball")
  log "backup size: $((size / 1048576)) MB"
  if [ "$size" -gt 2000000000 ]; then
    warn "backup exceeds GitHub Release 2 GiB limit; skipping"
    rm -f "$tarball"
    return 0
  fi

  if ! gh release view "$CACHE_RELEASE" --repo "$GITHUB_REPOSITORY" >/dev/null 2>&1; then
    gh release create "$CACHE_RELEASE" --repo "$GITHUB_REPOSITORY" \
      --title "Build Cache Backup" \
      --notes "Toolchain cache backups. Maintained automatically; do not delete manually." \
      --latest=false || true
  fi

  gh release upload "$CACHE_RELEASE" "$tarball" --repo "$GITHUB_REPOSITORY" --clobber

  # Keep only the newest asset for this cache family.
  while IFS= read -r old; do
    [ -n "$old" ] || continue
    case "$old" in
      "${TC_PREFIX}"*)
        log "removing old backup: $old"
        gh release delete-asset "$CACHE_RELEASE" "$old" --repo "$GITHUB_REPOSITORY" -y 2>/dev/null || true
        ;;
    esac
  done < <(
    gh release view "$CACHE_RELEASE" --repo "$GITHUB_REPOSITORY" --json assets \
      -q '.assets[].name' 2>/dev/null | grep -vx "$tarball" || true
  )
  rm -f "$tarball"
}

cache_restore_backup() {
  require_env GH_TOKEN GITHUB_REPOSITORY TC_PREFIX
  local release="${CACHE_RELEASE:-cache-backup}"
  local asset tmp
  tmp=$(mktemp -d)

  if ! gh release view "$release" --repo "$GITHUB_REPOSITORY" >/dev/null 2>&1; then
    warn "release ${release} not found; cold build"
    emit restored false
    rm -rf "$tmp"
    return 0
  fi

  asset=$(gh release view "$release" --repo "$GITHUB_REPOSITORY" --json assets -q "
    [.assets[] | select(.name | startswith(\"${TC_PREFIX}\") and endswith(\".tzst\"))]
    | sort_by(.createdAt) | reverse
    | ((map(select(.name | endswith(\"-early.tzst\") | not)) | first) // first)
    | .name // empty
  " 2>/dev/null || true)

  if [ -z "$asset" ]; then
    warn "no Release backup for prefix ${TC_PREFIX}"
    emit restored false
    rm -rf "$tmp"
    return 0
  fi

  log "downloading Release backup: ${asset}"
  if gh release download "$release" --repo "$GITHUB_REPOSITORY" -p "$asset" -D "$tmp" \
     && (tar -I unzstd -xf "$tmp/$asset" -C "$ROOT" || tar -xf "$tmp/$asset" -C "$ROOT"); then
    rm -rf "$tmp"
    log "restored from Release backup: ${asset}"
    emit restored true
  else
    rm -rf "$tmp"
    warn "failed to restore Release backup: ${asset}"
    emit restored false
  fi
}

keepalive_list() {
  require_env GH_TOKEN GITHUB_REPOSITORY
  local json keys count
  json=$(mktemp)
  gh cache list -R "$GITHUB_REPOSITORY" --limit 200 \
    --json key,createdAt,sizeInBytes > "$json"

  keys=$(jq -r '
    [ .[] | select(.key | startswith("rtl9617c-")) ]
    | group_by(
        .key
        | sub("-[0-9]{6}$"; "")
        | sub("-[0-9a-f]{7,40}(-[0-9a-f]{12})?$"; "")
      )
    | map(sort_by(.createdAt) | reverse | .[0].key)
    | @json
  ' "$json")
  count=$(printf '%s' "$keys" | jq 'length')
  rm -f "$json"

  if [ "$count" -eq 0 ]; then
    warn "no rtl9617c-* caches found"
    emit keys '[]'
    emit count 0
    return 0
  fi
  log "cache families: $count"
  emit keys "$keys"
  emit count "$count"
}

cache_rollover() {
  require_env GH_TOKEN GITHUB_REPOSITORY
  local json keep
  json=$(mktemp)
  keep=$(mktemp)
  gh cache list -R "$GITHUB_REPOSITORY" --limit 200 \
    --json id,key,createdAt > "$json"

  jq -r '
    [ .[] | select(.key | startswith("rtl9617c-")) ]
    | group_by(
        .key
        | sub("-[0-9]{6}$"; "")
        | sub("-[0-9a-f]{7,40}(-[0-9a-f]{12})?$"; "")
      )
    | map(sort_by(.createdAt) | reverse | .[0].id)
    | .[]
  ' "$json" > "$keep"

  jq -r '
    [ .[] | select(.key | startswith("rtl9617c-")) ]
    | .[] | [.id, .key] | @tsv
  ' "$json" | while IFS=$'\t' read -r id key; do
    [ -n "$id" ] || continue
    if grep -qx "$id" "$keep"; then
      log "keep: $key"
    else
      log "delete: $key"
      gh cache delete "$id" -R "$GITHUB_REPOSITORY" 2>/dev/null || true
    fi
  done
  rm -f "$json" "$keep"
}

cache_clean() {
  require_env GH_TOKEN GITHUB_REPOSITORY
  local mode="${MODE:-rollover}"

  case "$mode" in
    rollover)
      cache_rollover
      ;;
    prefix)
      [ -n "${PREFIX:-}" ] || die "mode=prefix requires PREFIX"
      gh cache list -R "$GITHUB_REPOSITORY" --limit 200 --json id,key \
        | jq -r --arg p "$PREFIX" '.[] | select(.key | startswith($p)) | [.id,.key] | @tsv' \
        | while IFS=$'\t' read -r id key; do
            log "delete: $key"
            gh cache delete "$id" -R "$GITHUB_REPOSITORY" 2>/dev/null || true
          done
      ;;
    all)
      gh cache list -R "$GITHUB_REPOSITORY" --limit 200 --json id,key \
        | jq -r '.[] | [.id,.key] | @tsv' \
        | while IFS=$'\t' read -r id key; do
            log "delete: $key"
            gh cache delete "$id" -R "$GITHUB_REPOSITORY" 2>/dev/null || true
          done
      if gh release view "$CACHE_RELEASE" --repo "$GITHUB_REPOSITORY" >/dev/null 2>&1; then
        log "delete release: $CACHE_RELEASE"
        gh release delete "$CACHE_RELEASE" --repo "$GITHUB_REPOSITORY" -y --cleanup-tag 2>/dev/null || true
      fi
      ;;
    runs)
      local keep="${KEEP_RUNS:-5}"
      gh run list -R "$GITHUB_REPOSITORY" --limit 200 \
        --json databaseId,status,conclusion,createdAt \
        | jq -r --argjson k "$keep" '
            [ .[] | select(.status == "completed") ]
            | sort_by(.createdAt) | reverse
            | .[$k:][] | .databaseId
          ' \
        | while IFS= read -r id; do
            [ -n "$id" ] || continue
            log "delete run: $id"
            gh run delete "$id" -R "$GITHUB_REPOSITORY" 2>/dev/null || true
          done
      ;;
    *)
      die "unknown clean mode: $mode (rollover/prefix/all/runs)"
      ;;
  esac
}

cache_stats() {
  du -sh "$ROOT/.ccache" "$ROOT/dl" "$ROOT/build_dir" "$ROOT/staging_dir" 2>/dev/null || true
  if command -v ccache >/dev/null 2>&1; then
    CCACHE_DIR="$ROOT/.ccache" ccache -s 2>/dev/null || true
  fi
}

case "$CMD" in
  key)             cache_key ;;
  prepare)         cache_prepare ;;
  fix-info)        cache_fix_info ;;
  backup)          cache_backup ;;
  restore-backup)  cache_restore_backup ;;
  keepalive-list)  keepalive_list ;;
  rollover)        cache_rollover ;;
  clean)           cache_clean ;;
  stats)           cache_stats ;;
  *)               die "unknown command: ${CMD:-<empty>}" ;;
esac
