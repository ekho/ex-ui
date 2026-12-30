#!/usr/bin/env bash
# From the candidate checkout: bash deploy/release/evidence.sh IMAGE OUT
set -euo pipefail
image=${1:?local candidate image}
mkdir -p "${2:?output directory}"
out=$(cd "$2" && pwd)
scripts=$(cd "$(dirname "$0")" && pwd)
work=$(mktemp -d)
container=
cleanup() {
    if [[ -n $container ]]; then docker rm -v "$container" >/dev/null; fi
    rm -rf "$work"
}
trap cleanup EXIT
src="$work/source"
mkdir -p "$src/panel"
docker image inspect "$image" --format '{{.Id}}' > "$src/image"
image=$(cat "$src/image")
for key in revision version created; do
    docker image inspect "$image" --format "{{index .Config.Labels \"org.opencontainers.image.$key\"}}" > "$src/$key"
    test -s "$src/$key"
done
if [[ $(cat "$src/revision") != "$(git rev-parse HEAD)" ]]; then
    echo 'Image revision differs from checkout' >&2
    exit 1
fi
git archive HEAD -- . ':!media' ':!winres' ':!docs/public' ':!docs/content' | tar -xf - -C "$src/panel"
git log -1 --format='%H %aI %an %s' > "$src/commit"
cp "$scripts/evidence-rebuild.sh" "$src/rebuild.sh"

container=$(docker create "$image")
docker cp "$container:/app" "$work/"
docker cp "$container:/lib/apk/db/installed" "$src/apk-installed"
docker rm -v "$container" >/dev/null
container=
cd "$src"
cmp panel/LICENSE ../app/LICENSE
python3 "$scripts/alpine.py" apk-installed
go version -m ../app/x-ui > x-ui.modules
go version -m ../app/bin/xray-linux-* > xray.modules
go version -m ../app/bin/mtg-linux-* > mtg.modules
grep -Fq "buildCommit=$(cat revision)" x-ui.modules
grep -Fq 'vcs.revision=07fde1aff870710fcc0fff517d47a1c92a58330e' mtg.modules
grep -Fq '/v26.12.22/' panel/deploy/image/downloads.lock
grep -Fq 'v1.260327.1-0.20261222153708-cb0b20ee851d' x-ui.modules

cat > README.txt <<EOF
ex-ui $(cat version), independent GPLv3 fork of 3x-ui. Modified by ex-ui contributors.
Candidate commit, date, author and summary: $(cat commit)
See panel/LICENSE for terms, redistribution and warranty disclaimer.
Run bash rebuild.sh here with Node 26, npm 11, Python 3, Go per panel/go.mod and
a C compiler on Linux x86_64. This builds the client and panel using local
packages in npm/ and a Go file proxy in go/. See panel/docs/ex-ui-build.md
and panel/deploy/image/README.md for the separate online Docker build.
*.modules are from the three image executables. apk-installed records the
inspected platform. Check both platform SBOMs and panel/deploy/image locks.
alpine/ contains the Alpine recipes, scripts, patches and upstream sources for
both platforms. See panel/deploy/release/alpine.lock for revisions and SHA-512.
The website artwork, docs content and Windows resources are not needed for this image.
Xray v26.12.22 source: go/github.com/xtls/xray-core/@v/*cb0b20ee851d.zip
mtg-multi source: go/github.com/mhsanaei/mtg-multi/@v/v1.17.0.zip
These are source inputs, not evidence of binary reproducibility.
EOF
{
    cat README.txt
    cat <<'EOF'

REVIEW REQUIRED before distribution. See panel/docs/issue-2-license-review.md.
Confirm copyrights, trademark and artwork rights, geodata inputs and terms,
Alpine source obligations, embedded code and availability of editable sources.
Package notices include build dependencies. Registry packages can contain
generated files only. Review missing notices and supply required supplements.
EOF
    cat panel/LICENSE
    echo 'Xray-core'
    cat ../app/bin/LICENSE
    echo 'mtg-multi'
    cat ../app/bin/mtg-multi-*/LICENSE
    echo 'Go runtime'
    goroot=$(go env GOROOT)
    if [[ -f $goroot/LICENSE ]]; then cat "$goroot/LICENSE"; else cat "$goroot/../LICENSE"; fi
    echo 'Alpine packages, versions, licenses and upstream URLs'
    grep -E '^[PVLU]:' apk-installed
    cat "$scripts/npm-notices.txt"
    python3 "$scripts/evidence.py"
} > THIRD_PARTY_NOTICES
cd "$work"
tar -czf source.tar.gz source
mkdir verify
tar -xzf source.tar.gz -C verify
(cd verify/source && bash rebuild.sh)
cp source/THIRD_PARTY_NOTICES source.tar.gz "$out/"
