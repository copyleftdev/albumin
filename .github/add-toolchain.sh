#!/bin/sh
# usage: .github/add-toolchain.sh VERSION
# Adds a Blood version after checking its hash and GitHub's signature on the release. Commit the result.
set -eu
version=$1
here=$(cd "$(dirname "$0")" && pwd)
work=$(mktemp -d); trap 'rm -rf "$work"' EXIT
archive="blood-$version-linux-x86_64.tar.gz"
gh release download "v$version" -R anomalyco/blood -p "$archive" -p SHA256SUMS.txt -D "$work"
(cd "$work" && grep "  $archive\$" SHA256SUMS.txt | sha256sum -c -)
sha256=$(sha256sum "$work/$archive" | cut -d' ' -f1)
gh release verify-asset "v$version" "$work/$archive" -R anomalyco/blood
grep -q "^$version " "$here/toolchains" || echo "$version $sha256" >> "$here/toolchains"
tail -n 1 "$here/toolchains"
