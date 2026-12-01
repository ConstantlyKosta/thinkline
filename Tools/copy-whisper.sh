#!/bin/bash
# Copies a locally built whisper-cli into the app. Missing tool does not fail the build.

set -eu
SOURCE="${SRCROOT}/ThirdParty/whisper-install/whisper-cli"
DEST="${TARGET_BUILD_DIR}/${EXECUTABLE_FOLDER_PATH}/whisper-cli"
if [ -f "$SOURCE" ]; then
  mkdir -p "$(dirname "$DEST")"
  cp "$SOURCE" "$DEST"
  chmod +x "$DEST"
fi
