#!/usr/bin/env bash
# Run from the unpacked source directory, with Node 26, npm 11, Go per go.mod, Python 3 and a C compiler.
set -euo pipefail

cache=$(mktemp -d)
trap 'chmod -R u+w "$cache"; rm -rf "$cache"' EXIT
export GOTOOLCHAIN=local GOWORK=off GOPROXY="file://$PWD/go" GOMODCACHE="$cache/mod" GOCACHE="$cache/build"
export npm_config_cache="$cache/npm" npm_config_offline=true npm_config_update_notifier=false HUSKY=0
BUILD_COMMIT=$(cat revision)
EX_UI_VERSION=$(cat version)
BUILD_DATE=$(cat created)
export BUILD_COMMIT EX_UI_VERSION BUILD_DATE
if [[ $EX_UI_VERSION == dev ]]; then unset EX_UI_VERSION; fi

(
    cd panel/frontend
    cp package-lock.json "$cache/original"
    trap 'cp "$cache/original" package-lock.json' EXIT
    python3 - <<'PY'
import base64, json
from pathlib import Path
lock = Path('package-lock.json')
data = json.loads(lock.read_text())
for path, pkg in data['packages'].items():
    if path:
        checksum = base64.b64decode(pkg['integrity'][7:]).hex()
        pkg['resolved'] = (Path.cwd().parents[1] / 'npm' / (checksum + '.tgz')).as_uri()
lock.write_text(json.dumps(data))
PY
    npm ci --no-fund --no-audit
    npm run build
)
cd panel
flags=$(sh internal/config/build-flags.sh)
CGO_ENABLED=1 go build -mod=readonly -ldflags "-w -s $flags" -o build/x-ui .
go version -m build/x-ui | grep -F "buildCommit=$BUILD_COMMIT"
