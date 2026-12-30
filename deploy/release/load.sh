#!/usr/bin/env bash
# Authenticate the layout before handing the requested platform to the daemon.
set -euo pipefail
dir=$1
arch=$2
image=$3
bash deploy/release/inspect.sh "$dir" "$dir/layout"
digest=$(jq -er --arg arch "$arch" '.platforms[$arch]' "$dir/release-manifest.json")
config=$(jq -er .config.digest "$dir/layout/blobs/sha256/${digest#sha256:}")
skopeo --override-os linux --override-arch "$arch" copy "oci:$dir/layout" "docker-daemon:$image"
test "$(docker image inspect -f '{{.Id}}' "$image")" = "$config"
test "$(docker run --rm --network none --entrypoint /app/x-ui "$image" -v)" = "ex-ui $VERSION"
core=$(docker run --rm --network none --entrypoint "/app/bin/xray-linux-$arch" "$image" version)
expected=$(jq -er .xrayVersion "$dir/release-manifest.json")
[[ "$core" == "Xray $expected "* ]]
echo "$arch $digest ex-ui $VERSION Xray $expected"
