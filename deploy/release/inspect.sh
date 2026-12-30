#!/usr/bin/env bash
set -euo pipefail
dir=$1
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
mkdir "$work/layout"
tar -xf "$dir/ex-ui.tar" -C "$work/layout"
python3 deploy/release/oci.py "$work/layout" "$work/checked" "$VERSION" "$GITHUB_SHA"
for file in "$work"/checked/*; do cmp "$file" "$dir/${file##*/}"; done
if [[ $# -eq 2 ]]; then mv "$work/layout" "$2"; fi
