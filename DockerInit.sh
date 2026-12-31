#!/bin/sh
set -eu
# $1 is Docker's TARGETARCH and $2 its TARGETVARIANT (v6/v7 on arm). The
# platform names match the release archives and the mtg-multi packages.
case ${1:-} in
    amd64 | "")
        PLATFORM="amd64"
        ;;
    arm64 | armv8 | aarch64)
        PLATFORM="arm64"
        ;;
    arm | arm32 | armv7)
        PLATFORM="armv7"
        if [ "${2:-}" = "v6" ]; then
            PLATFORM="armv6"
        fi
        ;;
    armv6)
        PLATFORM="armv6"
        ;;
    386 | i386)
        PLATFORM="386"
        ;;
    *)
        echo "DockerInit: unsupported architecture '$1'" >&2
        exit 1
        ;;
esac
# The panel looks binaries up by GOARCH; on arm Xray's is "arm32"
# (internal/xray/process.go) and mtg's plain "arm", as install.sh renames them.
case $PLATFORM in
    armv7 | armv6)
        XRAY_BIN="xray-linux-arm32"
        MTG_BIN="mtg-linux-arm"
        ;;
    *)
        XRAY_BIN="xray-linux-${PLATFORM}"
        MTG_BIN="mtg-linux-${PLATFORM}"
        ;;
esac
lock="$(dirname "$0")/deploy/image/downloads.lock"
stage=$(mktemp -d)
trap 'rm -rf "$stage"' EXIT
trap 'exit 1' HUP INT TERM

download() {
    key=$1
    entry=$(awk -v key="$key" '$1 == key { print $2, $3; n++ } END { if (n != 1) exit 1 }' "$lock") || {
        echo "DockerInit: missing or duplicate lock entry: $key" >&2
        exit 1
    }
    digest=${entry%% *}
    url=${entry#* }
    file=${url##*/}
    curl -fsSL --retry 3 --proto '=https' -o "$stage/$file" "$url"
    actual=$(sha256sum "$stage/$file")
    if [ "${actual%% *}" != "$digest" ]; then
        echo "DockerInit: SHA256 mismatch: $file" >&2
        exit 1
    fi
}

download "xray-$PLATFORM"
xray=$file
download "mtg-$PLATFORM"
mtg=$file
download geoip
download geosite
mv "$stage/$file" "$stage/geosite.dat"

# Keep the bundled licenses and documentation but use only the pinned geodata.
mkdir "$stage/bin"
unzip -q "$stage/$xray" xray LICENSE README.md -d "$stage/bin"
tar -xzf "$stage/$mtg" -C "$stage/bin"
mv "$stage/bin/xray" "$stage/bin/$XRAY_BIN"
mv "$stage/bin/${mtg%.tar.gz}/mtg-multi" "$stage/bin/$MTG_BIN"
chmod +x "$stage/bin/$XRAY_BIN" "$stage/bin/$MTG_BIN"
mtg_dir=${mtg%.tar.gz}
mkdir -p "build/bin/$mtg_dir"
mv "$stage/bin/$mtg_dir/"* "build/bin/$mtg_dir/"
rmdir "$stage/bin/$mtg_dir"
mv "$stage/bin/"* "$stage/geoip.dat" "$stage/geosite.dat" build/bin/
