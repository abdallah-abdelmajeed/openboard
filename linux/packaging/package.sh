#!/bin/sh
# Builds OpenBoard-<version>-linux-amd64.deb and OpenBoard-<version>-linux-x86_64.AppImage
# from a compiled `openboard` binary.
#
# Usage: linux/packaging/package.sh <version> <binary> <outdir>
#
# Both packages use the host's GTK 4.12+ (matching the tarball) to stay small.
set -eu

if [ "$#" -ne 3 ]; then
  echo "Usage: $0 <version> <binary> <outdir>" >&2
  exit 1
fi

version="$1"
binary_in="$2"
outdir_in="$3"

if [ ! -x "$binary_in" ]; then
  echo "Binary not found or not executable: $binary_in" >&2
  exit 1
fi

here="$(CDPATH= cd -- "$(dirname "$0")" && pwd)"
root="$(CDPATH= cd -- "$here/../.." && pwd)"
binary="$(CDPATH= cd -- "$(dirname "$binary_in")" && pwd)/$(basename "$binary_in")"
mkdir -p "$outdir_in"
out="$(CDPATH= cd -- "$outdir_in" && pwd)"

id=io.github.igorsyrbu.OpenBoard
icon="$root/site/shared/icons/columns-dark.png"
desktop="$here/$id.desktop"

work="$(mktemp -d)"
trap 'rm -rf "$work"' EXIT

# --- .deb ---
deb="$work/deb"
install -Dm755 "$binary" "$deb/usr/bin/openboard"
install -Dm644 "$desktop" "$deb/usr/share/applications/$id.desktop"
install -Dm644 "$icon" "$deb/usr/share/icons/hicolor/256x256/apps/$id.png"

mkdir -p "$deb/usr/share/doc/openboard"
{
  cat "$root/LICENSE"
  printf '\nInter font:\n\n'
  cat "$root/linux/fonts/Inter-LICENSE.txt"
} > "$deb/usr/share/doc/openboard/copyright"

mkdir -p "$work/shlibs/debian"
: > "$work/shlibs/debian/control"
depends="$(cd "$work/shlibs" && dpkg-shlibdeps -O "$deb/usr/bin/openboard" | sed -n 's/^shlibs:Depends=//p')"
if [ -z "$depends" ]; then
  echo "dpkg-shlibdeps produced no dependencies" >&2
  exit 1
fi

installed_size="$(du -sk "$deb/usr" | awk '{print $1}')"
mkdir -p "$deb/DEBIAN"
cat > "$deb/DEBIAN/control" <<CONTROL
Package: openboard
Version: $version
Architecture: amd64
Maintainer: OpenBoard <https://github.com/igorsyrbu/openboard>
Installed-Size: $installed_size
Depends: $depends
Section: utils
Priority: optional
Homepage: https://igorsyrbu.github.io/openboard/
Description: Local-first project manager for your computer
 OpenBoard is a small, native project manager for one person with no
 accounts or servers. It keeps your data in a local database and ships
 a CLI and MCP server for AI agents.
CONTROL

deb_out="$out/OpenBoard-$version-linux-amd64.deb"
dpkg-deb --build --root-owner-group "$deb" "$deb_out"
echo "built $deb_out"

# --- AppImage ---
appdir="$work/AppDir"
install -Dm755 "$binary" "$appdir/usr/bin/openboard"
install -Dm644 "$desktop" "$appdir/usr/share/applications/$id.desktop"
install -Dm644 "$icon" "$appdir/usr/share/icons/hicolor/256x256/apps/$id.png"
ln -s "usr/share/applications/$id.desktop" "$appdir/$id.desktop"
ln -s "usr/share/icons/hicolor/256x256/apps/$id.png" "$appdir/$id.png"
ln -s "$id.png" "$appdir/.DirIcon"
ln -s "usr/bin/openboard" "$appdir/AppRun"

if command -v appimagetool >/dev/null 2>&1; then
  tool="$(command -v appimagetool)"
else
  tool="$work/appimagetool"
  curl -fsSL -o "$tool" \
    "https://github.com/AppImage/appimagetool/releases/download/continuous/appimagetool-x86_64.AppImage"
  chmod +x "$tool"
fi

appimage_out="$out/OpenBoard-$version-linux-x86_64.AppImage"
ARCH=x86_64 APPIMAGE_EXTRACT_AND_RUN=1 "$tool" --no-appstream "$appdir" "$appimage_out"
echo "built $appimage_out"
