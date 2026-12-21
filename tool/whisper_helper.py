"""Entry point frozen into a self-contained macOS Whisper helper."""

import os
import sys

# Use the macOS Keychain trust store. This keeps HTTPS certificate checks on
# while allowing certificates installed by the user or their network admin.
import truststore

truststore.inject_into_ssl()

try:
    import imageio_ffmpeg

    ffmpeg_directory = os.path.dirname(imageio_ffmpeg.get_ffmpeg_exe())
    os.environ["PATH"] = ffmpeg_directory + os.pathsep + os.environ.get("PATH", "")
except ImportError:
    # Useful when exercising the entry point outside the frozen bundle.
    pass

from whisper.transcribe import cli


if __name__ == "__main__":
    cli()
