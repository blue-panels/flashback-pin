#!/bin/sh
# Fetch the gnome-flashback source package Ubuntu publishes for a series and
# turn it into the PIN one: our patch on top of Ubuntu's, a Provides that
# gnome-flashback-pin depends on, and a changelog entry.
#
# usage: packaging/fetch-gnome-flashback.sh SERIES VERSION WORKDIR
#   packaging/fetch-gnome-flashback.sh resolute 1.0.0 build/resolute
#
# Prints the unpacked source directory, ready for dpkg-buildpackage. The
# version of the result is UBUNTU_VERSION+pinVERSIONrREVISION, e.g.
# 3.58.0-6ubuntu1+pin1.0.0r1: above Ubuntu's own, below its next update. When
# Ubuntu publishes that update, the PIN package has to be built again from it;
# until then apt keeps the patched one, because gnome-flashback-pin needs the
# Provides only the patched one has.
#
# Environment:
#   PPA_REVISION  the rN above, 1 by default
#   UBUNTU_SOURCE a gnome-flashback version to take instead of the newest
#                 published in SERIES, e.g. 3.58.0-6ubuntu1
#   DEB_DISTRIBUTION  suite of the changelog entry (default: SERIES)
set -eu

die() {
    echo "$*" >&2
    exit 1
}

series=${1:?usage: packaging/fetch-gnome-flashback.sh SERIES VERSION WORKDIR}
version=${2:?a flashback-pin version is required}
workdir=${3:?a work directory is required}
revision=${PPA_REVISION:-1}
distribution=${DEB_DISTRIBUTION:-$series}

root=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)
patch=$root/patches/gnome-flashback/pin-unlock.diff
test -f "$patch" || die "missing $patch"

mkdir -p "$workdir"
workdir=$(CDPATH= cd -- "$workdir" && pwd)

# Ask Launchpad which version is published in the series (release, security
# or updates pocket: the highest wins) and where its files are.
urls=$(python3 -I - "$series" "${UBUNTU_SOURCE:-}" <<'PY'
import json, sys, urllib.parse, urllib.request

series, wanted = sys.argv[1], sys.argv[2]
api = "https://api.launchpad.net/1.0/ubuntu/+archive/primary"
query = {
    "ws.op": "getPublishedSources",
    "source_name": "gnome-flashback",
    "exact_match": "true",
    "distro_series": "https://api.launchpad.net/1.0/ubuntu/" + series,
}
if wanted:
    query["version"] = wanted
else:
    query["status"] = "Published"

def get(url):
    with urllib.request.urlopen(url, timeout=60) as r:
        return json.load(r)

entries = get(api + "?" + urllib.parse.urlencode(query))["entries"]
if not entries:
    sys.exit("no gnome-flashback %s in %s" % (wanted or "published", series))

import subprocess
def newer(a, b):
    return subprocess.run(["dpkg", "--compare-versions", a, "gt", b]).returncode == 0

best = entries[0]
for e in entries[1:]:
    if newer(e["source_package_version"], best["source_package_version"]):
        best = e

print(best["source_package_version"])
for url in get(best["self_link"] + "?ws.op=sourceFileUrls"):
    print(url)
PY
) || die "could not ask Launchpad about gnome-flashback in $series"

ubuntu_version=$(printf '%s\n' "$urls" | head -n1)
cd "$workdir"
printf '%s\n' "$urls" | tail -n +2 | while read -r url; do
    file=$(basename "$url")
    test -f "$file" || curl -fsSL -o "$file" "$url" || die "download failed: $url"
done

dsc=gnome-flashback_$(printf '%s' "$ubuntu_version" | sed 's/^[0-9]*://').dsc
test -f "$dsc" || die "missing $dsc"

upstream=$(printf '%s' "$ubuntu_version" | sed -e 's/^[0-9]*://' -e 's/-[^-]*$//')
src=gnome-flashback-$upstream
rm -rf "$src"
# dpkg-source checks the checksums of the tarballs against the .dsc.
dpkg-source -x "$dsc" "$src" >&2

cd "$src"
cp "$patch" debian/patches/pin-unlock.diff
echo pin-unlock.diff >> debian/patches/series
# Apply it now, as dpkg-source does at build time, to fail here and not on
# the builder when Ubuntu's source has moved under the patch.
patch -p1 --dry-run -s < debian/patches/pin-unlock.diff >/dev/null \
    || die "pin-unlock.diff does not apply to gnome-flashback $ubuntu_version"
patch -p1 -s < debian/patches/pin-unlock.diff
mkdir -p .pc
echo pin-unlock.diff >> .pc/applied-patches

# The binary package gnome-flashback provides the PIN support.
python3 -I - debian/control <<'PY'
import re, sys
path = sys.argv[1]
text = open(path).read()
stanzas = text.split("\n\n")
for i, s in enumerate(stanzas):
    if re.search(r"^Package: gnome-flashback$", s, re.M):
        if re.search(r"^Provides:", s, re.M):
            s = re.sub(r"^(Provides:.*)$", r"\1, gnome-flashback-pin-support (= 1)",
                       s, count=1, flags=re.M)
        else:
            s = s.rstrip("\n") + "\nProvides: gnome-flashback-pin-support (= 1)"
        stanzas[i] = s
        break
else:
    sys.exit("no gnome-flashback stanza in debian/control")
open(path, "w").write("\n\n".join(stanzas))
PY

maintainer=$(sed -n 's/^Maintainer: //p' "$root/debian/control")
new_version=$ubuntu_version+pin${version}r$revision
{
    printf 'gnome-flashback (%s) %s; urgency=medium\n\n' "$new_version" "$distribution"
    printf '  * PIN unlock for the lock screen, from flashback-pin %s:\n' "$version"
    printf '    debian/patches/pin-unlock.diff, Provides: gnome-flashback-pin-support.\n\n'
    printf ' -- %s  %s\n\n' "$maintainer" "$(date -R)"
    cat debian/changelog
} > debian/changelog.new
mv debian/changelog.new debian/changelog

echo "$workdir/$src"
