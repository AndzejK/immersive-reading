#!/bin/bash
set -euo pipefail

PROJECT_ROOT="$(cd "$(dirname "$0")/.." && pwd)"
WHISPER_PYTHON="${WHISPER_PYTHON:-$(command -v python3.11 || true)}"
if [[ -z "$WHISPER_PYTHON" || ! -x "$WHISPER_PYTHON" ]]; then
  echo "Python 3.11 was not found. Set WHISPER_PYTHON to the interpreter with openai-whisper installed." >&2
  exit 1
fi

"$WHISPER_PYTHON" - <<'PY'
import platform
import sys

if sys.version_info < (3, 8) or sys.version_info >= (3, 12):
    raise SystemExit("Use a Python 3.8–3.11 environment to build the Whisper helper.")
try:
    import torch
    import whisper
except ImportError as error:
    raise SystemExit(f"The selected Python needs openai-whisper installed: {error}")

print(f"Packaging Whisper {getattr(whisper, '__version__', '')} with Python {platform.python_version()} ({platform.machine()})")
PY

BUILD_ENV="$PROJECT_ROOT/build/whisper-packager"
RUNTIME_ROOT="$PROJECT_ROOT/macos/Runner/WhisperRuntime"
DIST_DIR="$RUNTIME_ROOT/whisper_helper"
WHISPER_SITE_PACKAGES="$("$WHISPER_PYTHON" -c 'import site; print(site.getsitepackages()[0])')"

if [[ ! -x "$BUILD_ENV/bin/pyinstaller" ]] || \
  ! "$BUILD_ENV/bin/python" -c 'import imageio_ffmpeg, truststore' >/dev/null 2>&1; then
  "$WHISPER_PYTHON" -m venv --system-site-packages "$BUILD_ENV"
  "$BUILD_ENV/bin/python" -m pip install --upgrade pip pyinstaller imageio-ffmpeg truststore
fi

rm -rf "$DIST_DIR"
"$BUILD_ENV/bin/python" -m PyInstaller \
  --noconfirm \
  --clean \
  --onedir \
  --name whisper_helper \
  --distpath "$RUNTIME_ROOT" \
  --workpath "$PROJECT_ROOT/build/whisper-pyinstaller-work" \
  --specpath "$PROJECT_ROOT/build/whisper-pyinstaller-spec" \
  --paths "$WHISPER_SITE_PACKAGES" \
  --collect-all whisper \
  --collect-all torch \
  --collect-all tiktoken \
  --collect-all tiktoken_ext \
  --collect-all numba \
  --collect-all llvmlite \
  --collect-all imageio_ffmpeg \
  --collect-all truststore \
  "$PROJECT_ROOT/tool/whisper_helper.py"

FFMPEG_DIR="$DIST_DIR/_internal/imageio_ffmpeg/binaries"
FFMPEG_BINARY="$(find "$FFMPEG_DIR" -maxdepth 1 -type f -name 'ffmpeg-*' -print -quit)"
if [[ -z "$FFMPEG_BINARY" ]]; then
  echo "The packaged imageio-ffmpeg binary was not found." >&2
  exit 1
fi
ln -sf "$(basename "$FFMPEG_BINARY")" "$FFMPEG_DIR/ffmpeg"

/usr/bin/codesign --force --sign - \
  --identifier com.example.immersiveReading.WhisperHelper \
  --entitlements "$PROJECT_ROOT/macos/Runner/WhisperHelper.entitlements" \
  "$DIST_DIR/whisper_helper"

echo "Built helper at: $DIST_DIR/whisper_helper"
echo "The helper bundle includes Python, Whisper, PyTorch, and FFmpeg."
