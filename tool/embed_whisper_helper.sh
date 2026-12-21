#!/bin/bash
set -euo pipefail

SOURCE="$PROJECT_DIR/Runner/WhisperRuntime/whisper_helper"
DESTINATION="$TARGET_BUILD_DIR/$CONTENTS_FOLDER_PATH/MacOS/WhisperRuntime/whisper_helper"

if [[ ! -d "$SOURCE" ]]; then
  echo "warning: Whisper helper is not built; run tool/build_whisper_helper.sh before using transcription."
  exit 0
fi

mkdir -p "$(dirname "$DESTINATION")"
/usr/bin/rsync -a --delete "$SOURCE/" "$DESTINATION/"

SIGNING_IDENTITY="${EXPANDED_CODE_SIGN_IDENTITY:--}"
/usr/bin/codesign --force --sign "$SIGNING_IDENTITY" \
  --identifier com.example.immersiveReading.WhisperHelper \
  --entitlements "$PROJECT_DIR/Runner/WhisperHelper.entitlements" \
  "$DESTINATION/whisper_helper"
/usr/bin/codesign --verify --deep --strict "$DESTINATION/whisper_helper"
