#!/bin/sh
set -eu

fail() { echo "$1" >&2; exit 1; }

release=${EX_UI_VERSION:-}
case "${1:-}" in
    refs/tags/ex-v*) release=${1#refs/tags/ex-v}; [ -n "$release" ] || fail 'invalid EX_UI_VERSION' ;;
esac
if [ -n "$release" ]; then
    case "$release" in *[!0-9.rc-]*) fail 'invalid EX_UI_VERSION' ;; esac
    number='(0|[1-9][0-9]*)'
    echo "$release" | grep -Eq "^$number\\.$number\\.$number(-rc\\.$number)?$" || fail 'invalid EX_UI_VERSION'
    [ "${release%-rc.*}" = "$(cat "$(dirname "$0")/ex-ui-version")" ] || fail 'tag differs from ex-ui-version'
fi

commit=${BUILD_COMMIT:-${GITHUB_SHA:-}}
date=${BUILD_DATE:-}
case "$commit" in *[!0-9a-fA-F]*) fail 'invalid BUILD_COMMIT' ;; esac
if [ -n "$commit" ] && { [ "${#commit}" -lt 7 ] || [ "${#commit}" -gt 40 ]; }; then
    fail 'invalid BUILD_COMMIT'
fi
case "$date" in *[!0-9TZ:-]*) fail 'invalid BUILD_DATE' ;; esac

pkg=github.com/mhsanaei/3x-ui/v3/internal/config
printf '%s\n' "-X $pkg.buildCommit=$commit -X $pkg.buildDate=$date -X $pkg.releaseVersion=$release"
