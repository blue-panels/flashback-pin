#!/bin/sh
# Write debian/changelog of flashback-pin for one version.
#
# usage: packaging/changelog.sh VERSION DISTRIBUTION [DIR]
#
# The entry comes from the annotated tag vVERSION: its message is the text,
# its date the date, so the same tag always yields the same source package.
# Without such a tag the build is a test build: the entry says so and its
# distribution is UNRELEASED, which dput refuses.
#
# Environment:
#   DEB_VERSION  the full Debian version (default: VERSION), e.g.
#                1.0.0~ubuntu26.04.1 for a PPA upload
set -eu

version=${1:?usage: packaging/changelog.sh VERSION DISTRIBUTION [DIR]}
distribution=${2:?a distribution is required}
root=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)
dir=${3:-$root}
deb_version=${DEB_VERSION:-$version}
maintainer=$(sed -n 's/^Maintainer: //p' "$root/debian/control")

tag=v$version
if test "$(git -C "$root" cat-file -t "refs/tags/$tag" 2>/dev/null)" = tag; then
    text=$(git -C "$root" tag -l --format='%(contents:subject)%0a%(contents:body)' "$tag" \
        | sed -e '/^-----BEGIN PGP SIGNATURE-----/,$d' -e '/^[[:space:]]*$/d')
    date=$(git -C "$root" tag -l --format='%(taggerdate:rfc2822)' "$tag")
else
    text="Test build of $(git -C "$root" describe --always --dirty 2>/dev/null || echo unknown)."
    date=$(date -R)
    distribution=UNRELEASED
fi

{
    printf 'flashback-pin (%s) %s; urgency=medium\n\n' "$deb_version" "$distribution"
    printf '%s\n' "$text" | sed -e 's/^/    /' -e '1s/^    /  * /'
    printf '\n -- %s  %s\n' "$maintainer" "$date"
} > "$dir/debian/changelog"
