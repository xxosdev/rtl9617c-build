#!/usr/bin/env bash
# Append a build stamp to the LuCI status overview Firmware Version line.
set -euo pipefail

ROOT="${WRT_DIR:?}"
COMMIT="${SOURCE_COMMIT:-}"
if [ -z "$COMMIT" ] && [ -d "$ROOT/.git" ]; then
  COMMIT=$(git -C "$ROOT" rev-parse HEAD 2>/dev/null || true)
fi
[ -n "$COMMIT" ] || { echo "::error::cannot determine source commit" >&2; exit 1; }

SHORT_COMMIT="${COMMIT:0:7}"
BUILD_DATE="${BUILD_DATE:-$(TZ=Asia/Shanghai date +%Y.%m.%d)}"
STAMP="Build ${BUILD_DATE}-${SHORT_COMMIT}"
AUTHOR_URL="${AUTHOR_URL:-https://github.com/xxosdev}"

SYS_JS=$(find "$ROOT/feeds" "$ROOT/package" -type f -path '*/status/include/10_system.js' 2>/dev/null | head -n 1 || true)
[ -n "$SYS_JS" ] || { echo "::error::10_system.js not found" >&2; exit 1; }

python3 - "$SYS_JS" "$STAMP" "$AUTHOR_URL" <<'PY'
import pathlib
import sys

path = pathlib.Path(sys.argv[1])
stamp = sys.argv[2]
url = sys.argv[3]

lines = path.read_text().splitlines()
found = False
out = []
for line in lines:
    if "_('Firmware Version')" in line:
        indent = line[:len(line) - len(line.lstrip())]
        if "E('span'" in line and stamp in line:
            out.append(line)
            found = True
            continue
        replacement = (
            f"{indent}_('Firmware Version'), E('span', {{}}, ["
            f"(L.isObject(boardinfo.release) ? boardinfo.release.description + ' / ' : '') + "
            f"(luciversion || '') + ' {stamp} by ', "
            f"E('a', {{ 'href': '{url}', 'target': '_blank', 'rel': 'noopener' }}, 'Xx')"
            f"]),"
        )
        out.append(replacement)
        found = True
    else:
        out.append(line)

if not found:
    print("::error::Firmware Version line not found in 10_system.js", file=sys.stderr)
    sys.exit(1)

path.write_text("\n".join(out) + "\n")
PY

echo "build stamp: ${STAMP} by Xx"
