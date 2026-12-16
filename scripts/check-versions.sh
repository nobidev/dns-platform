#!/usr/bin/env bash
# Copyright 2026 NobiDev
# SPDX-License-Identifier: Apache-2.0
#
# Checks that the chart version, the image tags in its artifacthub.io/images annotation, the
# dns_platform package version and the changelog agree. With an argument (a Git tag such as
# v1.0.0), also checks that the tag names the same version. Prints the version on success.
set -euo pipefail

root=$(cd "$(dirname "$0")/.." && pwd)
chart=$root/charts/dns-platform/Chart.yaml

version=$(sed -n 's/^version: *//p' "$chart")
[ -n "$version" ] || { echo "no version in $chart" >&2; exit 1; }

pkg=$(sed -n 's/^__version__ = "\(.*\)"$/\1/p' "$root/python/src/dns_platform/__init__.py")
[ "$pkg" = "$version" ] || { echo "dns_platform $pkg != chart $version" >&2; exit 1; }

while IFS= read -r tag; do
  [ "$tag" = "$version" ] || { echo "artifacthub.io/images tag $tag != chart $version" >&2; exit 1; }
done < <(sed -n 's#^ *image: ghcr.io/[^:]*/dns-platform-[a-z]*:##p' "$chart")
[ "$(grep -c 'image: ghcr.io/.*/dns-platform-' "$chart")" -eq 2 ] \
  || { echo "expected two dns-platform images in artifacthub.io/images" >&2; exit 1; }

grep -qx "## $version" "$root/docs/changelog.md" \
  || { echo "docs/changelog.md has no section ## $version" >&2; exit 1; }

if [ $# -gt 0 ] && [ "$1" != "v$version" ]; then
  echo "tag $1 != v$version" >&2
  exit 1
fi
echo "$version"
