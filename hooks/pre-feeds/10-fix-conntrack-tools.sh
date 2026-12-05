#!/usr/bin/env bash
# The source image Makefile still lists the old package name "conntrack-tools".
# The current immortalwrt/packages feed provides the binary package "conntrack"
# (and "conntrackd"); there is no "conntrack-tools" binary package, so image
# assembly would fail. Rename it in the target image Makefile before building.
set -euo pipefail

MK="${WRT_DIR:?}/target/linux/rtl9617c/image/Makefile"
[ -f "$MK" ] || exit 0

if grep -q 'conntrack-tools' "$MK"; then
  sed -i 's/\bconntrack-tools\b/conntrack/g' "$MK"
  echo "patched conntrack-tools -> conntrack in $MK"
fi
