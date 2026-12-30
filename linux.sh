#!/bin/sh
# usage: ./linux.sh SYSTEM RESULTS, with SYSTEM as "debian:13"; needs Docker, curl and jq
set -eu
system=$1
mkdir -p "$2"
results=$(cd "$2" && pwd)
cd "$(dirname "$0")"
site=https://viib.run
engine=${ENGINE:-docker}
case "$(uname -m)" in
    x86_64) machine=x86_64 listed=linux-x86_64 ;;
    aarch64) machine=arm64 listed=linux-aarch64 ;;
    *) echo "viib is not tested on $(uname -m)" >&2; exit 1 ;;
esac
case "$system" in
    debian* | ubuntu*) ending=deb ;;
    fedora*) ending=rpm ;;
    *) ending=pkg.tar.zst ;;
esac
files=$(mktemp -d)
summary=${GITHUB_STEP_SUMMARY:-/dev/null}
printf '| %s, %s | Result |\n|---|---|\n' "$system" "$machine" >> "$summary"
failed=
title="$(echo "$system" | tr : ' ') $machine"

say() {
    echo "$1: $2"
    echo "| $1 | $2 |" >> "$summary"
}
skip() {
    say "$1" "skipped, $2"
    echo "::notice title=Skipped on $title::$1: $2"
}
fail() {
    say "$1" "failed, $2"
    echo "::error title=Failed on $title::$1: $2"
    failed=1
}

# Answers 0 when the file is there and 1 when the site has none, and ends the test on anything else.
fetch() {
    code=$(curl -sSL --connect-timeout 20 --max-time 300 --retry 3 -o "$2" -w '%{http_code}' "$1")
    case "$code" in
        200) ;;
        404) rm -f "$2"; return 1 ;;
        000) echo "::error title=No connection on $title::$1 could not be reached"; exit 1 ;;
        *) echo "$1 answered $code" >&2; exit 1 ;;
    esac
}

try() {
    log=$results/$1.log
    # shellcheck disable=SC2086
    if "$engine" run --rm --platform "linux/$(echo "$machine" | sed s/x86_64/amd64/)" -v "$PWD/linux-inside.sh:/inside.sh:ro" \
        -v "$files:/files:ro" -v "$results:/results" ${ENGINE_OPTIONS:-} "docker.io/library/$system" \
        sh /inside.sh "$1" "$2" > "$log" 2>&1; then
        echo "::group::$2"
        cat "$log"
        echo "::endgroup::"
        say "$2" "passed"
    else
        cat "$log"
        fail "$2" "at \"$(sed -n 's/^== //p' "$log" | tail -1)\""
    fi
}

fetch "$site/kit/current.json" "$files/current.json" || { echo "$site has no list of current files" >&2; exit 1; }

package=viib-linux-$machine.$ending
if ! fetch "$site/kit/linux/releases.json" "$files/releases.json"; then
    skip "$package" "viib.run has no Linux packages yet"
else
    version=$(jq -er .latest "$files/releases.json")
    if ! fetch "$site/kit/linux/$version/SHA256SUMS" "$files/SHA256SUMS"; then
        fail "$package" "viib.run lists version $version but not its files"
    elif ! grep "  $package\$" "$files/SHA256SUMS" > "$files/sum"; then
        skip "$package" "version $version has no such package"
    elif ! fetch "$site/kit/linux/$version/$package" "$files/$package"; then
        fail "$package" "viib.run lists it but does not have it"
    elif ! (cd "$files" && sha256sum --quiet -c sum); then
        fail "$package" "it is not the file viib.run lists"
    else
        try package "$package"
    fi
fi

archive=$(jq -r ".app[\"$listed\"].file // empty" "$files/current.json")
if [ -z "$archive" ]; then
    skip "viib-app-linux-$machine.tar.gz" "viib.run has none yet"
elif ! fetch "$site/kit/$archive" "$files/$archive"; then
    fail "$archive" "viib.run lists it but does not have it"
elif [ "$(tar -xzOf "$files/$archive" viib-app | sha256sum | cut -d' ' -f1)" != "$(jq -r ".app[\"$listed\"].sha256" "$files/current.json")" ]; then
    fail "$archive" "its app is not the one viib.run lists"
else
    try archive "$archive"
fi

if [ -z "$(jq -r ".tool[\"$listed\"].file // empty" "$files/current.json")" ]; then
    skip install.sh "viib.run has no viib command for this processor yet"
elif ! fetch "$site/install.sh" "$files/install.sh"; then
    fail install.sh "viib.run does not have it"
else
    try script install.sh
fi

rm -rf "$files"
[ -z "$failed" ]
