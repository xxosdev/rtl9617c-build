#!/usr/bin/env bash
# Append a build stamp to the firmware version strings shown by LuCI.
# LuCI's status overview renders system.board.release.description, which comes
# from /etc/openwrt_release (DISTRIB_DESCRIPTION) and /etc/os-release
# (OPENWRT_RELEASE). Both templates are patched before base-files is built.
set -euo pipefail

ROOT="${WRT_DIR:?}"
COMMIT="${SOURCE_COMMIT:-}"
if [ -z "$COMMIT" ] && [ -d "$ROOT/.git" ]; then
  COMMIT=$(git -C "$ROOT" rev-parse HEAD 2>/dev/null || true)
fi
[ -n "$COMMIT" ] || { echo "::error::cannot determine source commit" >&2; exit 1; }

SHORT_COMMIT="${COMMIT:0:7}"
BUILD_DATE="${BUILD_DATE:-$(TZ=Asia/Shanghai date +%Y.%m.%d)}"
STAMP="Build ${BUILD_DATE}-${SHORT_COMMIT} by Xx"

python3 - "$ROOT" "$STAMP" <<'PY'
import pathlib
import sys

root = pathlib.Path(sys.argv[1])
stamp = sys.argv[2]
targets = {
    "package/base-files/files/etc/os-release": ('OPENWRT_RELEASE="', '"'),
    "package/base-files/files/etc/openwrt_release": ("DISTRIB_DESCRIPTION='", "'"),
}

patched = 0
for rel, (prefix, quote) in targets.items():
    path = root / rel
    if not path.exists():
        print(f"::warning::missing template: {rel}")
        continue

    lines = path.read_text().splitlines()
    found = False
    out = []
    for line in lines:
        if line.startswith(prefix) and line.endswith(quote):
            body = line[len(prefix):-len(quote)]
            if stamp not in body:
                line = f"{prefix}{body} {stamp}{quote}"
            found = True
        out.append(line)

    if not found:
        print(f"::warning::target line not found in {rel}")
        continue

    path.write_text("\n".join(out) + "\n")
    patched += 1

if patched == 0:
    print("::error::no firmware version template was patched", file=sys.stderr)
    sys.exit(1)
PY

echo "build stamp: ${STAMP}"
