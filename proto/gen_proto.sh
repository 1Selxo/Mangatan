#!/usr/bin/env bash
set -euo pipefail

cd "$(dirname "$0")/.."
export PATH="$HOME/.pub-cache/bin:$PATH"

mkdir -p lib/models/proto
for filename in proto/*.proto; do
    protoc --experimental_allow_proto3_optional --proto_path=proto --dart_out=lib/models/proto "$filename"
done
