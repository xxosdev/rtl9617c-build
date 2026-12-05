#!/usr/bin/env bash
# Shared helpers for all workflow scripts.
set -euo pipefail

log()  { printf '\033[1;34m[%s]\033[0m %s\n' "$(date +%H:%M:%S)" "$*"; }
warn() { printf '\033[1;33m[WARN]\033[0m %s\n' "$*" >&2; }
die()  { printf '\033[1;31m[ERROR]\033[0m %s\n' "$*" >&2; exit 1; }

# Write a step output and a log line.
emit() {
  local key="$1" value="$2"
  printf '%s=%s\n' "$key" "$value"
  if [ -n "${GITHUB_OUTPUT:-}" ]; then
    printf '%s=%s\n' "$key" "$value" >> "$GITHUB_OUTPUT"
  fi
}

# Export a variable to later workflow steps.
env_emit() {
  local key="$1" value="$2"
  if [ -n "${GITHUB_ENV:-}" ]; then
    printf '%s=%s\n' "$key" "$value" >> "$GITHUB_ENV"
  fi
}

# Make a string safe for use in a cache key.
slug() {
  printf '%s' "${1:-}" | tr -c 'A-Za-z0-9._-' '-' | sed 's/^-*//; s/-*$//'
}

require_env() {
  local v
  for v in "$@"; do
    [ -n "${!v:-}" ] || die "missing environment variable: $v"
  done
}

assert_file() {
  [ -f "$1" ] || die "missing file: $1"
}

assert_dir() {
  [ -d "$1" ] || die "missing directory: $1"
}

# Exact config line check.
config_has() {
  grep -qx "$2" "$1"
}
