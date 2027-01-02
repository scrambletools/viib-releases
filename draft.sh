#!/bin/sh
# usage: draft.sh VERSION RUN SHA256SUMS NOTES
# Puts the files of the build RUN in a draft release of VERSION, with the text in the file NOTES. They have to be the
# files that were checked, which SHA256SUMS lists. It publishes nothing, and leaves a release or draft that is there
# as it is. Needs gh, signed in with access to the builds and to this repository. With TRY=1 it makes no draft.
set -eu
version=$1
run=$2
checked=$(realpath "$3")
notes=$(realpath "$4")
here=$(cd "$(dirname "$0")" && pwd)
builds=scrambletools/viib
releases=scrambletools/viib-releases
tag=v$version

# A draft has no tag yet, so it is only in the list.
there=$(gh api --paginate "repos/$releases/releases" --jq ".[] | select(.tag_name == \"$tag\") | .html_url")
[ -z "$there" ] || { echo "$tag is there already: $there" >&2; exit 1; }
found=$(gh api "repos/$builds/actions/runs/$run" --jq '[.path, .head_branch, .conclusion, .head_sha] | join(" ")')
commit=$(gh api "repos/$builds/commits/$tag" --jq .sha)
[ "$found" = ".github/workflows/sign.yml $tag success $commit" ] || { echo "run $run is not a finished build of $tag" >&2; exit 1; }
case $(gh api "repos/$builds/compare/main...$commit" --jq .status) in
    identical | behind) ;;
    *) echo "$tag is not on main" >&2; exit 1 ;;
esac
[ "$(gh api "repos/$releases/immutable-releases" --jq .enabled)" = true ] || { echo "immutable releases are off" >&2; exit 1; }

work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
cd "$work"
for name in windows macos; do gh run download "$run" -R "$builds" -n "$name" -D "build/$name"; done
"$here/release-files.sh" "$version" build files
cmp files/SHA256SUMS "$checked" || { echo "these are not the files that were checked" >&2; exit 1; }
[ "${TRY:-}" ] && { echo "all is right, and no draft was made"; exit 0; }
gh release create "$tag" -R "$releases" --draft --title "viib $version" --notes-file "$notes" files/*
