#!/bin/sh
# Installs Blood and builds albumin from the checkout this script is in.
set -eu
here=$(cd "$(dirname "$0")/.." && pwd)
"$here/.github/install-blood.sh"
mkdir -p "$RUNNER_TEMP/bin"
(cd "$here" && "$RUNNER_TEMP/blood/blood" build -o "$RUNNER_TEMP/bin/albumin")
echo "$RUNNER_TEMP/bin" >> "$GITHUB_PATH"
git config --global user.name albumin
# The address of the GitHub Actions bot. albumin@users.noreply.github.com would be some other user.
git config --global user.email "41898282+github-actions[bot]@users.noreply.github.com"
