#!/usr/bin/env bash
# Run the existing node contract tests against binaries extracted from the tested images.
set -euo pipefail
image=$1
arch=$2
work=$(mktemp -d)
pg=
cleanup() {
    if [[ -n $pg ]]; then docker rm -fv "$pg" >/dev/null; fi
    rm -rf "$work"
}
trap cleanup EXIT
base=ghcr.io/mhsanaei/3x-ui@sha256:aff6305dcc8531dbb0dd2b54f45613f0555c5dcc70f803d91a7fad778f235702
docker pull "$base"
extract() {
    local id
    id=$(docker create "$1")
    docker cp "$id:/app/x-ui" "$work/$2"
    docker cp "$id:/app/bin/xray-linux-$arch" "$work/$2-xray"
    docker rm -v "$id"
}
extract "$image" candidate
extract "$base" upstream
export XUI_NODE_E2E_BINARY="$work/candidate" XUI_NODE_E2E_XRAY_BINARY="$work/candidate-xray"
export XUI_NODE_E2E_UPSTREAM_BINARY="$work/upstream" XUI_NODE_E2E_UPSTREAM_XRAY_BINARY="$work/upstream-xray"
make dist-stub
flags=$(EX_UI_VERSION="$VERSION" sh internal/config/build-flags.sh)
tests='MixedProductSyncKeepsBaseAndRejectsLegacyPanelUpdate|NodeProtobufWireNegotiationAndRestartE2E|SharedRoutingReachesANodeThatWasDownAndLeavesOnDeselect|MasterFirstUpgradePreservesClientAndResumesSync'
export XUI_NODE_E2E_PRE_UPGRADE_BINARY="$work/upstream" XUI_NODE_E2E_PRE_UPGRADE_XRAY_BINARY="$work/upstream-xray"
for db in sqlite postgres; do
    echo "Fleet $db"
    if [[ $db == postgres ]]; then
        pg=$(docker run -d -p 127.0.0.1::5432 -e POSTGRES_PASSWORD=fixture postgres@sha256:e7642ac3e515e24afb33f63eb6a21f3326e4c0ae6110129f5ef206ee48502c93)
        for _ in {1..60}; do
            if docker exec "$pg" pg_isready -h 127.0.0.1 -U postgres; then break; fi
            sleep 1
        done
        XUI_NODE_E2E_POSTGRES_DSN="postgres://postgres:fixture@$(docker port "$pg" 5432/tcp)/postgres?sslmode=disable"
        export XUI_NODE_E2E_POSTGRES_DSN
    fi
    go test -ldflags "$flags" -count=1 -v -run "^Test($tests)$" ./internal/nodee2e | tee "$work/results"
    test "$(grep -Ec "^--- PASS: Test($tests) " "$work/results")" = 4
    if grep -q -- '--- SKIP:' "$work/results"; then exit 1; fi
done
