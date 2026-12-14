#!/bin/sh
# Build the binary packages for this machine, to try them before an upload:
# gnome-flashback-pin from the working tree, and gnome-flashback of this
# machine's Ubuntu series with the patch.
#
# usage: packaging/local-debs.sh [VERSION]
#
# Needs the build dependencies of gnome-flashback (apt build-dep, or the list
# dpkg-checkbuilddeps prints). Without VERSION the packages are versioned
# 0.0.0+git..., which any release outranks.
#
# Environment:
#   OUTDIR  where the packages land (default: dist/local)
set -eu

root=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)
version=${1:-0.0.0+git$(git -C "$root" rev-list --count HEAD 2>/dev/null || echo 0).$(git -C "$root" rev-parse --short HEAD 2>/dev/null || echo none)}
series=$(. /etc/os-release && echo "$VERSION_CODENAME")
outdir=${OUTDIR:-$root/dist/local}

mkdir -p "$outdir"
outdir=$(CDPATH= cd -- "$outdir" && pwd)
stage=$(mktemp -d "${TMPDIR:-/tmp}/flashback-pin-local.XXXXXX")
trap 'rm -rf "$stage"' EXIT

# the working tree as it is, committed or not
src=$stage/flashback-pin-$version
mkdir -p "$src"
(cd "$root" && tar --exclude=./dist --exclude=./.git -cf - .) | tar -x -C "$src"
DEB_VERSION=$version "$root/packaging/changelog.sh" "$version" "$series" "$src"
(cd "$src" && dpkg-buildpackage -b -us -uc) >&2

gf=$("$root/packaging/fetch-gnome-flashback.sh" "$series" "$version" "$stage/gf")
(cd "$gf" && dpkg-checkbuilddeps) || {
    echo "install the build dependencies above, then run this again" >&2
    exit 1
}
(cd "$gf" && dpkg-buildpackage -b -us -uc -j"$(nproc)") >&2

cp "$stage"/*.deb "$stage"/gf/*.deb "$outdir/"
ls -1 "$outdir"
