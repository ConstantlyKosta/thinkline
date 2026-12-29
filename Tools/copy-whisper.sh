#!/bin/bash
# Copies a built whisper-cli into Thinkline Core when it is present.
# CI does not build whisper.cpp, so a missing tool is not an error.

set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
SOURCE="$ROOT/ThirdParty/whisper-install/whisper-cli"
DEST_DIR="${BUILT_PRODUCTS_DIR:-}/${CONTENTS_FOLDER_PATH:-}/MacOS"

if [ ! -x "$SOURCE" ]; then
  exit 0
fi
if [ -z "${BUILT_PRODUCTS_DIR:-}" ] || [ -z "${CONTENTS_FOLDER_PATH:-}" ]; then
  exit 0
fi

mkdir -p "$DEST_DIR"
cp "$SOURCE" "$DEST_DIR/whisper-cli"
chmod +x "$DEST_DIR/whisper-cli"
