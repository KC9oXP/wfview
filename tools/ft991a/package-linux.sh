#!/bin/bash
# Packages the FT-991A build of wfview as an AppImage and a .deb, both with their own copy of Qt.
# GitHub Actions runs this after building wfview with PREFIX=/opt/wfview-ft991a/usr.
# Run it from the top of the repository. The packages go in releases/.
set -euo pipefail

version=$(head -n 1 tools/ft991a/version.txt)
name=wfview-ft991a
opt=/opt/$name
work=$PWD/package-build
app=$work/AppDir
mkdir -p releases
rm -rf "$work"
mkdir -p "$app/usr/bin" "$app/usr/share/applications" "$app/usr/share/icons/hicolor/256x256/apps" \
    "$app/usr/share/wfview" "$app/usr/share/doc/$name"

cp wfview "$app/usr/bin/"
cp -r rigs "$app/usr/share/wfview/"
cp LICENSE "$app/usr/share/doc/$name/copyright"
cp resources/icons/bitmap/wfview.png "$app/usr/share/icons/hicolor/256x256/apps/$name.png"
sed -e 's/^Name=.*/Name=wfview FT-991A/' -e "s/^Icon=.*/Icon=$name/" resources/wfview.desktop \
    > "$app/usr/share/applications/$name.desktop"
test -f "$app/usr/share/wfview/rigs/FT-991A.rig"

for tool in linuxdeploy linuxdeploy-plugin-qt; do
    wget -q "https://github.com/linuxdeploy/$tool/releases/download/continuous/$tool-x86_64.AppImage" -O "$work/$tool"
    chmod +x "$work/$tool"
done
export APPIMAGE_EXTRACT_AND_RUN=1
export PATH="$work:$PATH"
export QMAKE=${QMAKE:-$(command -v qmake)}
export QML_SOURCES_PATHS=$PWD/qml
# The program works without JACK installed only if its library is bundled.
jack=$(ldconfig -p | awk '/libjack\.so\.0/{print $NF; exit}')

cd "$work"
./linuxdeploy --appdir "$app" --desktop-file "$app/usr/share/applications/$name.desktop" \
    --icon-file "$app/usr/share/icons/hicolor/256x256/apps/$name.png" ${jack:+--library="$jack"} --plugin qt

# The .deb holds the same files under /opt, next to any wfview from the distribution.
deb=$work/deb
mkdir -p "$deb/DEBIAN" "$deb$opt" "$deb/usr/bin" "$deb/usr/share/applications" \
    "$deb/usr/share/icons/hicolor/256x256/apps" "$deb/usr/share/doc/$name"
cp -a "$app/usr" "$deb$opt/"
rm -rf "$deb$opt/usr/share/applications" "$deb$opt/usr/share/icons" "$deb$opt/usr/share/doc"
ln -s "$opt/usr/bin/wfview" "$deb/usr/bin/$name"
sed "s/^Exec=.*/Exec=$name/" "$app/usr/share/applications/$name.desktop" > "$deb/usr/share/applications/$name.desktop"
cp "$app/usr/share/icons/hicolor/256x256/apps/$name.png" "$deb/usr/share/icons/hicolor/256x256/apps/"
cp "$app/usr/share/doc/$name/copyright" "$deb/usr/share/doc/$name/"

# Depend on the packages of the libraries that are used but not bundled.
bundled="$deb$opt/usr"
depends=$(find "$bundled" -type f \( -name '*.so*' -o -path '*/bin/wfview' \) -print0 |
    LD_LIBRARY_PATH="$bundled/lib" xargs -0 ldd 2>/dev/null | awk '$3 ~ /^\//{print $3}' | grep -v "^$bundled" |
    sort -u | xargs readlink -f | sort -u |
    while read -r lib; do dpkg -S "$lib" 2>/dev/null || dpkg -S "/usr$lib" 2>/dev/null || dpkg -S "${lib#/usr}"; done |
    cut -d: -f1 | sort -u | grep -v -x -e libc6 | paste -sd, | sed 's/,/, /g')
test -n "$depends"
# On Ubuntu 24.04 a plain libasound2 can be satisfied by an OSS stand-in that lacks what PortAudio uses.
depends=${depends/libasound2,/libasound2t64 | libasound2,}

# A ~ sorts a beta before the final version.
debversion=$(echo "$version" | sed -E 's/-/~/; s/-/./g')
cat > "$deb/DEBIAN/control" <<EOF
Package: $name
Version: $debversion
Architecture: amd64
Maintainer: KC9oXP <149127277+KC9oXP@users.noreply.github.com>
Installed-Size: $(du -sk "$deb" | cut -f1)
Depends: libc6 (>= 2.35), $depends
Section: hamradio
Priority: optional
Homepage: https://github.com/KC9oXP/wfview
Description: wfview with Yaesu FT-991A support (test build)
 Controls amateur radios over USB or the network. This is an unofficial build
 of wfview with support for the Yaesu FT-991A added.
EOF
cat "$deb/DEBIAN/control"
dpkg-deb --root-owner-group --build "$deb" "$OLDPWD/releases/${name}_${debversion}_amd64.deb"

export LINUXDEPLOY_OUTPUT_VERSION=$version
./linuxdeploy --appdir "$app" --output appimage
mv ./*FT-991A*.AppImage "$OLDPWD/releases/wfview-$version-x86_64.AppImage"
ls -l "$OLDPWD/releases"
