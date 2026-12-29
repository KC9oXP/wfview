#!/bin/bash
# Checks that a packaged wfview has all its libraries, starts, and keeps running for 15 seconds.
# Usage: test-linux-package.sh COMMAND EXPECTED-VERSION [FOLDER-WITH-BUNDLED-FILES]
set -euo pipefail
command=$1 version=$2 folder=${3:-}

if [ -n "$folder" ]; then
    missing=$(find "$folder" -type f \( -path '*/bin/wfview' -o -path '*/lib/*.so*' -o -name 'libqxcb.so' \) -print0 |
        LD_LIBRARY_PATH="$folder/lib" xargs -0 ldd 2>/dev/null | grep "not found" | sort -u || true)
    if [ -n "$missing" ]; then echo "Missing libraries:"; echo "$missing"; exit 1; fi
fi

export QT_QPA_PLATFORM=offscreen HOME=$(mktemp -d) XDG_RUNTIME_DIR=$(mktemp -d)
"$command" --version | tee "$HOME/version.txt"
grep -q "$version" "$HOME/version.txt"

status=0
timeout 15 "$command" --no-autoconnect --logfile "$HOME/wfview.log" > "$HOME/out.txt" 2>&1 || status=$?
tail -n 20 "$HOME/wfview.log" || true
if [ "$status" -ne 124 ]; then echo "wfview stopped by itself with status $status"; cat "$HOME/out.txt"; exit 1; fi
echo "OK: $command"
