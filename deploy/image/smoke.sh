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

volume=$(docker volume create)
container=
cleanup() {
    if [[ -n "$container" ]]; then docker rm -fv "$container" >/dev/null; fi
    docker volume rm "$volume" >/dev/null
}
trap cleanup EXIT
start_panel() {
    container=$(docker run --pull=never --network none -d -e XUI_ENABLE_FAIL2BAN=false \
        -v "$volume:/etc/x-ui" "$image")
    docker exec "$container" curl -fsS --retry 20 --retry-connrefused --retry-delay 1 --max-time 3 \
        -o /dev/null http://127.0.0.1:2053/
}
start_panel
version=$(docker exec "$container" /app/x-ui -v)
core=$(docker exec "$container" "/app/bin/xray-linux-$arch" version)
echo "$version"
echo "$core"
[[ "$version" == "$expected" && "$core" == "Xray $xray "* ]]
docker exec "$container" test -x "/app/bin/mtg-linux-$arch"
docker exec "$container" test -s /app/licenses/geodata/NOTICE
for key in geoip geosite; do
    expected_hash=$(awk -v key="$key" '$1 == key {print $2}' deploy/image/downloads.lock)
    actual=$(docker exec "$container" sha256sum "/etc/x-ui/geodata/$key.dat")
    [[ "${actual%% *}" == "$expected_hash" ]]
done

# An existing volume must win over the bundled copy on recreation.
docker exec "$container" sh -ec 'cd /etc/x-ui/geodata
    ln geoip.dat saved-ip
    ln geosite.dat saved-site
    cp geosite.dat custom.dat'
docker rm -fv "$container" >/dev/null
container=
start_panel
docker exec "$container" sh -ec 'cd /etc/x-ui/geodata
    test geoip.dat -ef saved-ip
    test geosite.dat -ef saved-site
    cmp custom.dat geosite.dat'
