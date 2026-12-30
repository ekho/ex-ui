#!/usr/bin/env bash
# Exercise the installer offline with small archives and a corrupt mirror response.
set -euo pipefail
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
mkdir -p "$tmp/deploy/image" "$tmp/mirror/mtg-multi-1.0.0-linux-amd64"
cp DockerInit.sh "$tmp"
cd "$tmp"
cat >curl <<'STUB'
#!/bin/sh
while [ "$#" -gt 0 ] && [ "$1" != -o ]; do shift; done
[ "$#" -eq 3 ] || exit 1
cp "$tmp/mirror/${3##*/}" "$2"
STUB
chmod +x curl
export tmp
export PATH="$tmp:$PATH"
echo license >mirror/LICENSE
echo readme >mirror/README.md
cp mirror/LICENSE mirror/README.md mirror/mtg-multi-1.0.0-linux-amd64/
echo original >mirror/xray
(cd mirror && zip -q Xray-linux-64.zip xray LICENSE README.md)
echo mtg >mirror/mtg-multi-1.0.0-linux-amd64/mtg-multi
tar -czf mirror/mtg-multi-1.0.0-linux-amd64.tar.gz -C mirror mtg-multi-1.0.0-linux-amd64
echo geoip >mirror/geoip.dat
echo geosite >mirror/geosite.dat
lock=deploy/image/downloads.lock
pin() {
    local digest
    digest=$(sha256sum "mirror/$2")
    echo "$1 ${digest%% *} https://github.com/example/test/releases/download/v1.0.0/$2" >>"$lock"
}
pin xray-amd64 Xray-linux-64.zip
pin mtg-amd64 mtg-multi-1.0.0-linux-amd64.tar.gz
pin geoip geoip.dat
pin geosite geosite.dat

for file in Xray-linux-64.zip mtg-multi-1.0.0-linux-amd64.tar.gz geoip.dat geosite.dat; do
    cp "mirror/$file" saved
    echo tampered >>"mirror/$file"
    if ./DockerInit.sh amd64 >log 2>&1 || ! grep -Fq "SHA256 mismatch: $file" log; then
        cat log >&2
        echo "Expected a checksum refusal for $file" >&2
        exit 1
    fi
    test ! -e build/bin/xray-linux-amd64
    mv saved "mirror/$file"
done
./DockerInit.sh amd64
./DockerInit.sh amd64
cmp mirror/xray build/bin/xray-linux-amd64
cmp mirror/mtg-multi-1.0.0-linux-amd64/mtg-multi build/bin/mtg-linux-amd64
cmp mirror/geosite.dat build/bin/geosite.dat
cmp mirror/geoip.dat build/bin/geoip.dat
cmp mirror/LICENSE build/bin/LICENSE
cmp mirror/LICENSE build/bin/mtg-multi-1.0.0-linux-amd64/LICENSE
