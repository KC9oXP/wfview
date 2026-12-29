#!/bin/bash
# Installs the .deb in a clean container and checks that it and the AppImage start and keep running.
# Usage, as root in a throwaway container: test-linux-package.sh FOLDER-WITH-PACKAGES VERSION
set -euo pipefail
releases=$1 version=$2
folder=/opt/wfview-ft991a/usr
export DEBIAN_FRONTEND=noninteractive LANG=C.UTF-8

apt-get update -q > /dev/null
apt-get install -qy "$releases"/*.deb > /dev/null

# Before anything else is installed, so nothing hides a missing dependency.
missing=$(find "$folder" -type f \( -path '*/bin/wfview' -o -path '*/lib/*.so*' -o -name 'libqxcb.so' \) -print0 |
    LD_LIBRARY_PATH="$folder/lib" xargs -0 ldd 2>/dev/null | grep "not found" | sort -u || true)
if [ -n "$missing" ]; then echo "Missing libraries:"; echo "$missing"; exit 1; fi

apt-get install -qy xvfb > /dev/null
Xvfb :99 -screen 0 1280x800x24 > /dev/null 2>&1 &
sleep 3
export DISPLAY=:99 APPIMAGE_EXTRACT_AND_RUN=1

check() {
    export HOME=$(mktemp -d) XDG_RUNTIME_DIR=$(mktemp -d)
    "$1" --version | tee "$HOME/version.txt"
    grep -q "$version" "$HOME/version.txt"
    local status=0
    timeout 20 "$1" --no-autoconnect --logfile "$HOME/wfview.log" > "$HOME/out.txt" 2>&1 || status=$?
    tail -n 5 "$HOME/wfview.log" || true
    if [ "$status" -ne 124 ]; then echo "wfview stopped by itself with status $status"; cat "$HOME/out.txt"; exit 1; fi
    echo "OK: $1"
}
check wfview-ft991a
check "$releases/wfview-$version-x86_64.AppImage"
