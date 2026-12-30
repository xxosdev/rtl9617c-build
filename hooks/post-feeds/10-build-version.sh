#!/usr/bin/env bash
# Append a build stamp to the LuCI status overview Firmware Version line.
set -euo pipefail

ROOT="${WRT_DIR:?}"
STAMP_DATE="${STAMP_DATE:-$(TZ=Asia/Shanghai date +%y.%m.%d)}"
STAMP="Build R${STAMP_DATE} By"
AUTHOR_URL="https://github.com/xxxpush/xxwrt"

SYS_JS=$(find "$ROOT/feeds" "$ROOT/package" -type f -path '*/status/include/10_system.js' 2>/dev/null | head -n 1 || true)
[ -n "$SYS_JS" ] || { echo "::error::10_system.js not found" >&2; exit 1; }

python3 - "$SYS_JS" "$STAMP" "$AUTHOR_URL" <<'PY'
import pathlib
import sys

path = pathlib.Path(sys.argv[1])
stamp = sys.argv[2]
author_url = sys.argv[3]

lines = path.read_text().splitlines()
found = False
out = []
for line in lines:
    if "_('Firmware Version')" in line:
        indent = line[:len(line) - len(line.lstrip())]
        if stamp in line and author_url in line:
            out.append(line)
            found = True
            continue
        replacement = (
            f"{indent}_('Firmware Version'), "
            f"E('span', {{}}, [ "
            f"(L.isObject(boardinfo.release) ? boardinfo.release.description + ' / ' : '') + "
            f"(luciversion || '') + ' {stamp} ', "
            f"E('a', {{ href: '{author_url}', target: '_blank', rel: 'noopener' }}, 'Xx') ]),"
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

echo "build stamp: ${STAMP} Xx (${AUTHOR_URL})"
