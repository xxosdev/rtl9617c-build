#!/usr/bin/env bash
# The source image Makefile lists names that are virtual packages in the
# current immortalwrt feeds:
#   - conntrack-tools -> conntrack (conntrackd is the daemon package)
#   - tc              -> tc-tiny (tc-bpf / tc-full are variants)
#   - mtr             -> mtr-nojson (mtr-json is the JSON variant)
# DEVICE_PACKAGES does not reliably resolve virtual names into built packages,
# so rewrite them to concrete providers before target metadata is generated.
set -euo pipefail

MK="${WRT_DIR:?}/target/linux/rtl9617c/image/Makefile"
[ -f "$MK" ] || exit 0

sed -i \
  -e 's/\bconntrack-tools\b/conntrack/g' \
  -e 's/ip-full tc curl/ip-full tc-tiny curl/' \
  -e 's/openssl-util mtr socat/openssl-util mtr-nojson socat/' \
  "$MK"

if grep -q 'ip-full tc curl\|openssl-util mtr socat\|conntrack-tools' "$MK"; then
  echo "::warning::one or more virtual package names were not rewritten in $MK"
fi
