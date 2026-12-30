#!/bin/sh
# Installs the Blood version on the last line of `toolchains`, if its hash matches. Runs no install script.
set -eu
here=$(cd "$(dirname "$0")" && pwd)
line=$(tail -n 1 "$here/toolchains")
version=${line% *}
sha256=${line#* }
archive="blood-$version-linux-x86_64.tar.gz"
curl -fsSL --proto '=https' --retry 3 -o "$RUNNER_TEMP/$archive" "https://github.com/anomalyco/blood/releases/download/v$version/$archive"
echo "$sha256  $RUNNER_TEMP/$archive" | sha256sum -c -
mkdir -p "$RUNNER_TEMP/blood"
tar -xzf "$RUNNER_TEMP/$archive" -C "$RUNNER_TEMP/blood"
echo "$RUNNER_TEMP/blood" >> "$GITHUB_PATH"
