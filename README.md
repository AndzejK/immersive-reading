# Immersive Reading

Immersive Reading is a Flutter app for listening to local audio or video while following a synchronized SRT transcript. The transcript stays readable on screen, highlights the word being spoken when word-level timestamps are available, and lets you jump playback by tapping a line.

## Features

- Select local audio or video files and load an existing SRT transcript.
- Open an audiobook folder containing multiple chapter media files and their SRTs. Chapters are sorted naturally (`Chapter 2` before `Chapter 10`) and can be selected from the chapter menu.
- Automatically pair `Chapter.mp3` with `Chapter.srt`. The app also recognizes generated names such as `Chapter_color.srt` and `Chapter_transcript.srt`; an exact `Chapter.srt` match takes priority. Unmatched chapters can be assigned an SRT from the subtitle button.
- Continue an audiobook where you left off. The app saves the active chapter and playback time every few seconds and when playback pauses or the app is backgrounded; it reopens that chapter paused.
- When a chapter finishes, choose **Play next chapter** to continue or **Stay here** to leave playback stopped. The final chapter stops without prompting.
- On macOS, generate a word-timed transcript with the bundled Whisper helper.
- Use the **10-second back and forward buttons** to skip in media time. Skips and timeline drags keep your **Highlight timing** adjustment. The reader checks the player position before and after resuming. If the player jumps again on restart, playback pauses at the reported position so you can retry. A paused player stays paused. Skips stop at the beginning or end of the file.
- Keep the display awake while the app is in the foreground, so the reading screen does not dim or sleep during playback.
- Scroll the transcript manually and tap a line to seek to its SRT start time. For a timed word, choose **Play from this word**. The reader brings the word into view, briefly underlines it and checks the audio position before playing from its adjusted cue. If the seek misses, playback stays paused so you can retry. Manual scrolling pauses auto-follow. Tap a line or **Follow playback** to return to the spoken line.
- Choose background, previous-line, current-line, future-line, and active-word colors from preset swatches or create a custom color with visual hue, saturation, and brightness controls. In **Choose a color**, the current swatch and hex code appear above the presets. Tap the copy icon to copy the code, or **Edit custom color** to adjust the sliders or enter a value like `#12AB34`. **Cancel** discards the custom edit. **Use this color** updates the settings preview. Tap **Save settings** to keep your changes.
- Enable **Justify wrapped lines** to spread words across the available transcript width. The last row of each transcript block stays start-aligned. Leave it off (the default) for more even spacing on narrow screens.
- Adjust the transcript size with **Text size**. Turn on **Match current and future line sizes** to make those lines the same size as the active line. Completed words in the current line retain the spoken-word highlight color as it advances; **Remove spoken-word coloring** keeps every word in the current-line color, including the active word. **Keep read lines in spoken-word color** applies the active-word text color to completed lines.
- **Keep audio playing in the background** lets playback continue when the app is backgrounded; when disabled, playback pauses and resumes when you return. On Android, the operating system may still stop a background app under memory pressure because the prototype does not yet provide a media playback notification/service.
- Open **Reading colors** on Android or **Reading and transcription settings** on macOS and find **Highlight timing**. Tap the circle to view the transcript while adjusting. In the compact toolbar, **−** delays the highlight by 30 ms and **+** advances it by 30 ms per tap. Tap **+** when the voice is ahead. Both sliders move in 100 ms steps. The full panel retains 5 ms buttons for fine adjustment. Changes preview live within ±10,000 ms. Tap the checkmark to save, the close icon to cancel or the tune icon to restore the full panel.
- The app remembers the most recently selected folder for the next file picker.
- Generated SRT files default to `<media-name>_color.srt`. If saving is canceled or fails, the transcript remains available for the session with a **Save transcript** action.

## How to use the reader

1. For a single file, choose audio/video with the folder button and its SRT with the subtitle button. For a book, choose the audiobook folder button and select the folder containing the chapters.
2. The app pairs transcripts using their filenames. If a chapter has no match, select it in the chapter menu and use the subtitle button to assign its SRT.
3. Press play. The active transcript line follows playback and the current word is highlighted when the SRT has word-level cues.
4. To revisit a passage, scroll the transcript and tap the line. Playback seeks to its first cue and preserves the current play/pause state.
5. After scrolling away, tap **Follow playback** to return to the spoken line without seeking or changing play/pause. The reader checks the latest playback position and applies your highlight timing adjustment. For a line taller than the screen, it follows the timed word when available.
6. Tap a word to play from it, correct it, or add/remove its bookmark. In **Correct word**, choose **Save correction** to apply a single word or **Cancel** to keep the original. In **Bookmarked words**, select a word and confirm **Yes** to bring it into view and start up to three timed words earlier. A temporary underline marks the bookmark during the lead-in. Playback stays paused if the player cannot reach the requested position. Use the remove icons and press **Save** to commit removals or **Close** to discard them. Finish pending edits before selecting a bookmark for playback.
7. Open the tune/settings button to change reading colors or adjust **Highlight timing**. Positive timing values advance the highlight; use **Reset** to return to 0 ms.

The app uses SRT cue times to synchronize displayed words with the media timeline. It does not modify or copy source media. When an SRT is attached to a book chapter, the app keeps a small copy in its Application Support folder so the pairing persists. Book progress and folder access details are also stored there. macOS uses a security-scoped folder bookmark; Android uses a persistent Storage Access Framework folder grant.

## Search the current chapter

Open a chapter with a transcript, then tap the **magnifying glass** beside the speed control. For single files, search covers the loaded transcript. Search runs locally and includes saved word corrections.

1. Type a word, part of a word or a phrase. Matching ignores capitalization. Phrases must fit within one transcript line.
2. Each occurrence appears with the matching text highlighted, its line number and playback time. Tap a result or press Enter to choose the first match.
3. With word timings, playback moves to the first matched word. For a standard SRT, it moves to the start of the matching line. A paused player stays paused. If audio was playing, it resumes there. **Close** leaves playback alone.

## Time and percentage remaining

The top timeline shows elapsed time on the left. On the right, **% left** shows how much of the current chapter (or single file) remains beside the remaining time. It updates as you listen or drag the slider. The percentage rounds up so it reaches 0% only at the end.

## Playback speed

Tap **1×** beside the magnifying glass and choose a speed from **0.5×** to **2×**. Try **0.75×** for a difficult passage or **1.25×** to review familiar material. Choose **1× (normal)** to reset.

The button shows the current speed. With a transcript loaded, the reader checks the player clock about every 16 ms during foreground playback and refreshes the highlight when the cue changes. Changes apply immediately during playback or when you next press Play. The speed carries across chapters and files until you quit the app. Each launch starts at 1×. The transcript follows the player's media position, so timestamps, bookmarks and the highlight timing adjustment stay in media time at every speed.

## Run from a fresh checkout

Install Flutter with the Dart SDK version required by `pubspec.yaml`. Use Xcode for macOS or Android Studio and the Android SDK for Android. From the project root run:

```sh
flutter pub get
flutter test
flutter devices
```

Run `flutter run -d macos` or `flutter run -d <device-id>`. Choose local media and an SRT to read. The Flutter SDK, local media, build output and packaged Whisper runtime are excluded from Git. To enable transcript generation on macOS, build the helper below.

## macOS transcription settings

On macOS, the settings dialog also includes Whisper model, language, and maximum-words-per-line options. The first transcription downloads the selected model weights into the app's sandboxed Application Support folder. Later transcriptions can reuse them.

Transcription runs with a signed, self-contained helper embedded in the macOS app. The helper includes Python, Whisper, PyTorch, and FFmpeg. The app does not ask for a Python path because sandboxed apps cannot reliably start an external Homebrew or virtual-environment interpreter. Python is needed only to build the helper from source.

### Build the helper from source

The helper build needs Python 3.8–3.11 with `openai-whisper` installed. On an Apple Silicon Mac:

```sh
brew install python@3.11
PYTHON_311="$(brew --prefix python@3.11)/bin/python3.11"
WHISPER_ENV="$HOME/.venvs/immersive-reading-whisper"
"$PYTHON_311" -m venv "$WHISPER_ENV"
"$WHISPER_ENV/bin/python" -m pip install --upgrade pip
"$WHISPER_ENV/bin/python" -m pip install -U openai-whisper
"$WHISPER_ENV/bin/python" -c 'import sys, whisper; print(sys.executable); print(whisper.__file__)'
WHISPER_PYTHON="$WHISPER_ENV/bin/python" bash tool/build_whisper_helper.sh
flutter run -d macos
```

The build script creates an isolated packager environment under `build/`, packages the helper with PyInstaller, and signs it for sandbox inheritance. The helper bundle is large and machine-specific. Rebuild it after a clean checkout before using **Generate transcript**.

## Android prototype

Android supports single files and audiobook folders with existing SRTs. Whisper transcription remains macOS-only. On Android, choose a folder that contains the chapter files directly; nested subfolders are not scanned.

With Android Studio and the Android SDK installed, connect a phone with USB debugging enabled, then run:

```sh
flutter doctor --android-licenses
flutter devices
flutter run -d <device-id>
```

To create a debug APK:

```sh
flutter build apk --debug
```

The APK is written to `build/app/outputs/flutter-apk/app-debug.apk`.

## Where files and preferences go

- Selected media remains at its original path. If a picker cannot provide a usable path, playback uses a temporary copy that is deleted when media is replaced or the app closes.
- The last selected file folder, reader color choices, and audiobook chapter/position are stored in the app's Application Support directory.
- For an audiobook, generated transcripts and manually attached transcripts are retained in the app's `BookTranscripts` folder. This keeps them available on later launches even if the original SRT is elsewhere.
- Generated transcripts are saved where you choose. Unsaved temporary transcripts are removed when the app closes.
- Existing SRT files are read-only from the app's perspective.

## Implementation map

- `lib/transcript_search.dart` handles matching and the search dialog. The reader in `lib/main.dart` resolves matches to timestamps and controls playback speed.

- `lib/main.dart`: app UI, media and transcript pickers, playback, SRT parsing/synchronization, line seeking and scrolling, and reader settings.
- `lib/book_library.dart`: audiobook chapter data, filename pairing, and natural chapter ordering.
- `android/app/src/main/kotlin/com/example/immersive_reading/MainActivity.kt`: Android display-awake support and Storage Access Framework folder listing/SRT reading.
- `macos/Runner/MainFlutterWindow.swift`: display-awake support and macOS security-scoped audiobook folder bookmarks.
- `lib/transcription_service.dart`: invokes the bundled Whisper helper, reports progress, supports cancellation, and converts Whisper highlight markup to the selected SRT color.
- `tool/whisper_helper.py`: Python entry point for the packaged transcription helper.
- `tool/build_whisper_helper.sh`: builds and signs the self-contained helper.
- `macos/Runner/DebugProfile.entitlements` and `macos/Runner/Release.entitlements`: sandbox access for user-selected files and outbound connections used to download Whisper models.
- `test/transcript_test.dart`: transcript parsing and grouping tests.

## Current limitations

- Word-level highlighting depends on word timestamps being present in the SRT. Standard sentence-level SRT files synchronize by cue but cannot highlight individual words.
- Tap a timed word and choose **Definition** for one English meaning and IPA when available. This requires internet access. Only the selected word, stripped of surrounding punctuation, is sent to [Free Dictionary API](https://dictionaryapi.dev/). The meaning may differ from the one used in the sentence.
- Some text-to-speech scripts estimate word timestamps by splitting a sentence's duration among its words. Those estimates can drift against natural speech; forced alignment against the finished audio is needed for reliable word-by-word timing.
- Whisper transcription requires the bundled helper and runs only on macOS.
- Media format support depends on each platform's media backend and installed codecs.
- Audiobook scanning currently checks one folder level; arrange the audio and SRT files together in the selected folder.
