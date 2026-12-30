#!/bin/sh
set -eu

# The base digest already pins installed packages. Reject new implicit dependencies.
apk info -v > /tmp/base-packages
xargs apk add --no-cache < "$1"
apk info -v > /tmp/installed-packages
awk 'FILENAME != "/tmp/installed-packages" {sub(/=/, "-"); allowed[$0]=1; next}
     !($0 in allowed) {print "Unpinned package: " $0; bad=1}
     END {exit bad}' /tmp/base-packages "$1" /tmp/installed-packages
rm /tmp/base-packages /tmp/installed-packages
