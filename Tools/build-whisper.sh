#!/bin/bash
# Builds whisper.cpp v1.8.7 (MIT) into ThirdParty/whisper-install/whisper-cli.
# The Swift package no longer ships a Package.swift, so Core vendors this build.
# Models are not downloaded here. They go to the shared folder on first use.

set -euo pipefail

VERSION="1.8.7"
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
SOURCE="$ROOT/ThirdParty/whisper.cpp"
INSTALL="$ROOT/ThirdParty/whisper-install"
TARBALL="https://github.com/ggml-org/whisper.cpp/archive/refs/tags/v${VERSION}.tar.gz"

mkdir -p "$ROOT/ThirdParty"
if [ ! -f "$SOURCE/CMakeLists.txt" ]; then
  curl -fsSL -o /tmp/whisper-cpp.tar.gz "$TARBALL"
  rm -rf "$SOURCE"
  tar -xzf /tmp/whisper-cpp.tar.gz -C "$ROOT/ThirdParty"
  mv "$ROOT/ThirdParty/whisper.cpp-${VERSION}" "$SOURCE"
fi

METAL=OFF
if [ "$(uname -s)" = "Darwin" ]; then
  METAL=ON
fi

cmake -S "$SOURCE" -B "$SOURCE/build" \
  -DCMAKE_BUILD_TYPE=Release \
  -DBUILD_SHARED_LIBS=OFF \
  -DWHISPER_BUILD_TESTS=OFF \
  -DWHISPER_BUILD_SERVER=OFF \
  -DWHISPER_BUILD_EXAMPLES=ON \
  -DGGML_METAL="$METAL"

cmake --build "$SOURCE/build" --config Release --target whisper-cli -j

mkdir -p "$INSTALL"
FOUND="$(find "$SOURCE/build" -type f -name whisper-cli | head -n 1)"
if [ -z "$FOUND" ]; then
  echo "whisper-cli was not produced" >&2
  exit 1
fi
cp "$FOUND" "$INSTALL/whisper-cli"
chmod +x "$INSTALL/whisper-cli"
echo "Built $INSTALL/whisper-cli"
