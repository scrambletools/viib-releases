#!/bin/sh
# usage: publish.sh VERSION FILES
# Publishes the files as the release vVERSION. They are all there and checked before anyone can see it.
set -eu
tag=v$1
files=$2
draft=$(gh release view "$tag" --json isDraft --jq .isDraft 2> /dev/null || echo none)
case "$draft" in
    false) echo "$tag is published already. Another release needs a new version." >&2; exit 1 ;;
    # What an earlier try left behind.
    true) gh release delete "$tag" --yes ;;
esac
gh release create "$tag" --draft --title "viib $1" --notes "viib for Windows and Mac. More at [viib.run](https://viib.run)." "$files"/*
mkdir fetched
gh release download "$tag" --dir fetched
(cd fetched && sha256sum --check --strict SHA256SUMS)
[ "$(ls fetched)" = "$(ls "$files")" ]
gh release edit "$tag" --draft=false --latest
