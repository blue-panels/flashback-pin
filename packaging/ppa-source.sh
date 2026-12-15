#!/bin/sh
# Build the source packages a Launchpad PPA takes: for every Ubuntu series,
# flashback-pin (gnome-flashback-pin) and the patched gnome-flashback.
#
# usage: packaging/ppa-source.sh VERSION SERIES:UBUNTU_VERSION...
#   packaging/ppa-source.sh 1.0.0 resolute:26.04
#
# The tree is taken from the tag vVERSION, or from HEAD for a test build,
# which comes out UNRELEASED and so cannot be uploaded by mistake.
#
# flashback-pin is native: its version is VERSION~ubuntuUBUNTU_VERSION.N, so a
# newer series sorts above an older one. gnome-flashback is Ubuntu's source of
# that series with the patch on top, see fetch-gnome-flashback.sh. Its upload
# leaves the orig tarball out (-sd): Launchpad takes Ubuntu's own from the
# primary archive, and a second copy of that file could only conflict with it.
#
# Environment:
#   PPA          dput target, such as ppa:bluepanels/flashback-pin; needed with
#                UPLOAD=yes
#   PPA_REVISION the N above, 1 by default. A PPA keeps every version it has
#                ever accepted: a rejected upload comes back as 2, never as 1.
#   SIGN_KEY     key to sign with; unset uses the default gpg key
#   NOSIGN       yes to build unsigned packages, for a dry run
#   UPLOAD       yes to dput each source package after building it
#   OUTDIR       where the results land (default: dist/ppa)
set -eu

die() {
    echo "$*" >&2
    exit 1
}

version=${1:?usage: packaging/ppa-source.sh VERSION SERIES:UBUNTU_VERSION...}
shift
test $# -gt 0 || die "name at least one series, for example resolute:26.04"

ppa=${PPA:-}
revision=${PPA_REVISION:-1}
root=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)
outdir=${OUTDIR:-$root/dist/ppa}

if test "${UPLOAD:-}" = yes; then
    test -n "$ppa" || die "UPLOAD=yes needs PPA, e.g. PPA=ppa:bluepanels/flashback-pin"
    test "${NOSIGN:-}" != yes || die "an unsigned upload is refused by Launchpad"
    command -v dput >/dev/null || die "dput is missing (install dput)"
fi

# --force-sign: dpkg-buildpackage leaves an UNRELEASED build unsigned, and a
# rehearsal from an untagged tree is exactly the run that should prove the key.
if test "${NOSIGN:-}" = yes; then
    sign="-us -uc"
elif test -n "${SIGN_KEY:-}"; then
    sign="--force-sign --sign-key=$SIGN_KEY"
else
    sign=--force-sign
fi

if git -C "$root" rev-parse -q --verify "refs/tags/v$version" >/dev/null; then
    ref=v$version
else
    ref=HEAD
    echo "no tag v$version: test build from HEAD, UNRELEASED" >&2
fi

mkdir -p "$outdir"
outdir=$(CDPATH= cd -- "$outdir" && pwd)
stage=$(mktemp -d "${TMPDIR:-/tmp}/flashback-pin-ppa.XXXXXX")
trap 'rm -rf "$stage"' EXIT

for spec in "$@"; do
    series=${spec%%:*}
    ubuntu=${spec#*:}
    test -n "$series" && test -n "$ubuntu" && test "$series" != "$spec" \
        || die "expected SERIES:UBUNTU_VERSION, got $spec"

    # flashback-pin, native
    src=$stage/$series/flashback-pin-$version~ubuntu$ubuntu.$revision
    mkdir -p "$src"
    git -C "$root" archive "$ref" | tar -x -C "$src"
    DEB_VERSION=$version~ubuntu$ubuntu.$revision \
        "$root/packaging/changelog.sh" "$version" "$series" "$src"
    distribution=$(sed -n '1s/.*) \([^;]*\);.*/\1/p' "$src/debian/changelog")
    (cd "$src" && dpkg-buildpackage -S -d $sign) >&2

    # gnome-flashback with the patch
    gf=$(DEB_DISTRIBUTION=$distribution PPA_REVISION=$revision \
        "$root/packaging/fetch-gnome-flashback.sh" "$series" "$version" "$stage/$series/gf")
    (cd "$gf" && dpkg-buildpackage -S -sd -d -nc $sign) >&2

    # what each upload consists of: the .changes and the files it lists
    for changes in "$stage/$series"/*_source.changes "$stage/$series"/gf/*_source.changes; do
        dir=$(dirname "$changes")
        cp "$changes" "$outdir/"
        sed -n '/^Files:/,/^[^ ]/s/^ [0-9a-f]\{32\} [0-9]* [^ ]* [^ ]* //p' "$changes" \
            | while read -r f; do cp "$dir/$f" "$outdir/"; done
    done

    if test "${UPLOAD:-}" = yes; then
        for changes in "$stage/$series"/*_source.changes "$stage/$series"/gf/*_source.changes; do
            dput "$ppa" "$outdir/$(basename "$changes")"
        done
    fi
done

ls -1 "$outdir"
test "${UPLOAD:-}" = yes || echo "not uploaded: run with UPLOAD=yes PPA=ppa:OWNER/NAME" >&2
