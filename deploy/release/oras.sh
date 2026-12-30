#!/usr/bin/env bash
set -euo pipefail
dir=$(mktemp -d)
cd "$dir"
curl -fsSL --retry 3 https://github.com/oras-project/oras/releases/download/v1.5.0/oras_1.5.0_linux_amd64.tar.gz -o oras.tar.gz
echo 'a3f9600ede822fa0eacc1160cb27243c1253f62cf2ddada7bebe203c551e6bb6  oras.tar.gz' | sha256sum -c -
tar -xzf oras.tar.gz oras
echo "$dir" >> "$GITHUB_PATH"
