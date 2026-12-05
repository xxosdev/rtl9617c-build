#!/usr/bin/env bash
# libffi 3.8.0 generates fficonfig.h in the top-level build directory, but the
# package's Build/InstallDev still looks for
#   $(PKG_BUILD_DIR)/$(GNU_TARGET_NAME)*/fficonfig.h
# which does not exist. Locate it with find instead of failing the build.
set -euo pipefail

MK="${WRT_DIR:?}/package/libs/libffi/Makefile"
[ -f "$MK" ] || exit 0

python3 - "$MK" <<'PY'
import sys

path = sys.argv[1]
with open(path) as fh:
    text = fh.read()

old = (
    "\t$(CP) \\\n"
    "\t\t$(PKG_BUILD_DIR)/$(GNU_TARGET_NAME)*/fficonfig.h \\\n"
    "\t\t$(1)/usr/include/\n"
)
new = (
    "\t$(CP) \\\n"
    "\t\t$$$$(find $(PKG_BUILD_DIR) -name fficonfig.h | head -n1) \\\n"
    "\t\t$(1)/usr/include/ || true\n"
)

if old in text:
    with open(path, "w") as fh:
        fh.write(text.replace(old, new, 1))
    print("patched libffi fficonfig.h install path")
elif "find $(PKG_BUILD_DIR) -name fficonfig.h" in text:
    print("libffi fficonfig.h install already patched")
else:
    print("::warning::libffi fficonfig.h block not found; leaving Makefile unchanged")
PY
