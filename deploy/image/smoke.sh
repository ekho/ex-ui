#!/usr/bin/env bash
# Run only a local dev image, isolated from the host network and databases.
set -euo pipefail
image=$1
revision=$2
arch=$(docker image inspect --format '{{.Architecture}}' "$image")
expected="ex-ui $(cat internal/config/ex-ui-version)-dev+${revision:0:8}"
xray=$(awk -v key="xray-$arch" '$1 == key {n=split($3, path, "/"); print substr(path[n-1], 2)}' deploy/image/downloads.lock)
[[ -n "$xray" ]]
[[ $(docker image inspect --format '{{index .Config.Labels "org.opencontainers.image.revision"}}' "$image") == "$revision" ]]

container=$(docker run --pull=never --network none -d -e XUI_ENABLE_FAIL2BAN=false "$image")
trap 'docker rm -fv "$container" >/dev/null' EXIT
version=$(docker exec "$container" /app/x-ui -v)
core=$(docker exec "$container" "/app/bin/xray-linux-$arch" version)
echo "$version"
echo "$core"
[[ "$version" == "$expected" && "$core" == "Xray $xray "* ]]
docker exec "$container" test -x "/app/bin/mtg-linux-$arch"
docker exec "$container" curl -fsS --retry 20 --retry-connrefused --retry-delay 1 --max-time 3 \
    -o /dev/null http://127.0.0.1:2053/
