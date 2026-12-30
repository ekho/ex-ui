#!/usr/bin/env bash
set -euo pipefail
cd "$1"
manifest=release-manifest.json
test "$(jq -er .revision "$manifest")" = "$GITHUB_SHA"
test "$(jq -er .version "$manifest")" = "$VERSION"
case "$VERSION" in
    *-rc.*) channel='Release candidate. Not promoted to stable.' ;;
    0.*) channel='Experimental. Not promoted to stable.' ;;
    *) channel='Stable release.' ;;
esac
changes=$(git log -1 --format=%s "$GITHUB_SHA")
if [[ $VERSION == 0.1.0-rc.1 ]]; then
    changes=$(cat ../deploy/release/0.1.0-rc.1.md)
fi
cat > RELEASE.md <<NOTES
# ex-ui $VERSION

$channel

## Changes

$changes

[Changes at the selected revision](https://github.com/ekho/ex-ui/commits/$GITHUB_SHA/)
 · [Source tree](https://github.com/ekho/ex-ui/tree/$GITHUB_SHA)

- Image: \`ghcr.io/ekho/ex-ui:$VERSION\`
- Index: \`$(jq -r .digest "$manifest")\`
- 3x-ui compatibility: $(jq -r .upstreamVersion "$manifest") ($(jq -r .upstreamRevision "$manifest"))
- Bundled Xray: $(jq -r .xrayVersion "$manifest")
- Platforms: linux/amd64, linux/arm64. SQLite and PostgreSQL 16.

Stop writes on all nodes before backing up the database, certificates, keys and volumes.
Upgrade the master first and then one node at a time. If validation fails, stop all
panels, preserve the failed state, restore the complete matching backup to clean
storage and restart the previous image digests. Reconcile later writes first.
[Upgrade guide](https://github.com/ekho/ex-ui/blob/$GITHUB_SHA/deploy/compose/README.md).

This is an independent fork of [3x-ui](https://github.com/MHSanaei/3x-ui).
Modified by ex-ui contributors on $(git log -1 --format=%as "$GITHUB_SHA").
Distributed under GPLv3, without warranty. See the [license](https://github.com/ekho/ex-ui/blob/$GITHUB_SHA/LICENSE).

The release assets include corresponding source and build instructions (source.tar.gz),
THIRD_PARTY_NOTICES, per-platform SBOMs and provenance, release-manifest.json and SHA256SUMS.
The OCI archive is distributed through GHCR by digest.
NOTES
{
    echo "# Verification for ex-ui $VERSION"
    echo "Revision $GITHUB_SHA"
    echo "CI $CI_URL"
    echo "Candidate https://github.com/ekho/ex-ui/actions/runs/$GITHUB_RUN_ID"
    echo 'Rebuilt the panel from the source bundle. Rights and remaining risks require owner review.'
    for arch in amd64 arm64; do
        echo "## linux/$arch"
        for check in sqlite postgres network; do
            f="../results/$arch-$check.log"
            test -s "$f"
            echo "### $check"
            if [[ $check == network ]]; then
                test "$(grep -c '^--- PASS: Test' "$f")" = 8
                grep -E '^Fleet |^--- PASS: Test' "$f"
            else
                for stage in control candidate restart rollback; do
                    test "$(grep -c "^$stage passed in " "$f")" = 2
                done
                grep -E '^linux/|^seed |^3\.13\.|^bytes |passed in' "$f"
            fi
        done
    done
} > verification-report.md
