#!/bin/sh
# usage: release.sh VERSION RUN SHA256SUMS
# Publishes the files of the build RUN as the release VERSION, once the owner has approved that version. They have to be
# the files that were checked, which SHA256SUMS lists. Needs gh, signed in with access to the builds and to this repository.
set -eu
version=$1
run=$2
checked=$(realpath "$3")
here=$(cd "$(dirname "$0")" && pwd)
builds=scrambletools/viib
tag=v$version

found=$(gh api "repos/$builds/actions/runs/$run" --jq '[.path, .head_branch, .conclusion, .head_sha] | join(" ")')
commit=$(gh api "repos/$builds/commits/$tag" --jq .sha)
[ "$found" = ".github/workflows/sign.yml $tag success $commit" ] || { echo "run $run is not a finished build of $tag" >&2; exit 1; }
case $(gh api "repos/$builds/compare/main...$commit" --jq .status) in
    identical | behind) ;;
    *) echo "$tag is not on main" >&2; exit 1 ;;
esac
[ "$(gh api repos/scrambletools/viib-releases/immutable-releases --jq .enabled)" = true ] || { echo "immutable releases are off" >&2; exit 1; }

work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
cd "$work"
for name in windows macos; do gh run download "$run" -R "$builds" -n "$name" -D "build/$name"; done
"$here/release-files.sh" "$version" build files
cmp files/SHA256SUMS "$checked" || { echo "these are not the files that were checked" >&2; exit 1; }
[ "${TRY:-}" ] && { echo "all is right, and nothing was published"; exit 0; }
GH_REPO=scrambletools/viib-releases "$here/publish.sh" "$version" files
