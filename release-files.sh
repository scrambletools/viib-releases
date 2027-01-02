#!/bin/sh
# usage: release-files.sh VERSION BUILD FILES
# Takes a release's files out of the folder BUILD and puts them in the new folder FILES, with the version in each name.
set -eu
version=$1
build=$2
files=$3
echo "$version" | grep -qxE '[0-9]+\.[0-9]+\.[0-9]+' || { echo "$version is not a version such as 1.2.3" >&2; exit 1; }
mkdir "$files"
while read -r folder from to; do
    [ -s "$build/$folder/$from" ] || { echo "the build has no $from" >&2; exit 1; }
    cp "$build/$folder/$from" "$files/$to"
done <<END
windows viib-$version-windows-x86_64.msix viib-$version-windows-x86_64.msix
windows viib-$version-windows-arm64.msix viib-$version-windows-arm64.msix
windows viib-app-windows-x86_64.zip viib-$version-windows-x86_64.zip
windows viib-app-windows-arm64.zip viib-$version-windows-arm64.zip
windows viib-windows-x86_64.zip viib-command-$version-windows-x86_64.zip
windows viib-windows-arm64.zip viib-command-$version-windows-arm64.zip
macos viib-app-macos.zip viib-$version-macos.zip
macos viib-macos-arm64.tar.gz viib-command-$version-macos-arm64.tar.gz
macos viib-macos-x86_64.tar.gz viib-command-$version-macos-x86_64.tar.gz
END
cd "$files"
sha256sum -- * > SHA256SUMS
cat SHA256SUMS
