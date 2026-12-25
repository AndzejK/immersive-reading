# Immersive Reading

Immersive Reading is a Flutter app for listening to local audio or video while following a synchronized SRT transcript. The transcript stays readable on screen, highlights the word being spoken when word-level timestamps are available, and lets you jump playback by tapping a line.

## Features

- Select local audio or video files and load an existing SRT transcript.
- Use [My Library](#my-library) to switch between audiobooks. Add one folder per book and keep a separate listening position for each. Chapters are sorted naturally (`Chapter 2` before `Chapter 10`) and can be selected from the chapter menu.
- Automatically pair `Chapter.mp3` with `Chapter.srt`. The app also recognizes generated names such as `Chapter_color.srt` and `Chapter_transcript.srt`; an exact `Chapter.srt` match takes priority. Unmatched chapters can be assigned an SRT from the subtitle button.
- Continue an audiobook where you left off. The app saves the active chapter and playback time every few seconds and when playback pauses or the app is backgrounded; it reopens that chapter paused.
- When a chapter finishes, choose **Play next chapter** to continue or **Stay here** to leave playback stopped. The final chapter stops without prompting.
- On macOS, generate a word-timed transcript with the bundled Whisper helper.
- Use the **10-second back and forward buttons** to skip in media time. Skips and timeline drags keep your **Highlight timing** adjustment. The reader checks the player position before and after resuming. If the player jumps again on restart, playback pauses at the reported position so you can retry. A paused player stays paused. Skips stop at the beginning or end of the file.
- Keep the display awake while the app is in the foreground, so the reading screen does not dim or sleep during playback.
- Scroll the transcript manually and tap a line to seek to its SRT start time. For a timed word, choose **Play from this word**. The reader brings the word into view, briefly underlines it and checks the audio position before playing from its adjusted cue. If the seek misses, playback stays paused so you can retry. Manual scrolling pauses auto-follow. Tap a line or **Follow playback** to return to the spoken line.
- Open **Reading settings** with the tune button. Switch tabs to compare changes in the sample transcript. **Save settings** applies the whole draft. **Cancel** discards it, including live timing changes.
- In **Text**, adjust **Text size**, choose **All equal** or **Larger current line**, and choose **Left aligned** or **Justified**. Justification spreads words across wrapped lines except the last row. Expand **Reading themes** to save or apply a look.
- In **Highlighting**, choose **One color** to follow the current line without coloring individual words. **Word by word** highlights spoken words as they play when the transcript has word timestamps. For **Previous lines**, choose **Custom color** or reuse the **Highlight color**.
- Expand **Customize colors** in **Highlighting** to edit the colors used by your selections. Choose a preset, paste a hex code such as `#12AB34` into **Current color**, or use **Edit custom color** for sliders. The highlight color also applies to newly generated SRTs.
- In **Playback**, enable **Play in background** to keep listening when you leave the app. Otherwise, playback pauses and resumes when you return. Android may still stop the app under memory pressure because the prototype lacks a media playback service.
- In **Highlighting**, find **Highlight timing**. Tap the circle to view the transcript while adjusting. In the compact toolbar, **−** delays the highlight by 30 ms and **+** advances it by 30 ms per tap. Tap **+** when the voice is ahead. Both sliders move in 100 ms steps. The full panel retains 5 ms buttons for fine adjustment. Changes preview live within ±10,000 ms. Tap the checkmark to save, the close icon to cancel or the tune icon to restore the full panel.
- The app remembers the most recently selected folder for the next file picker.
- Generated SRT files default to `<media-name>_color.srt`. If saving is canceled or fails, the transcript remains available for the session with a **Save transcript** action.

## How to use the reader

1. For a single file, choose audio/video with the folder button and its SRT with the subtitle button. For a book, open **My Library**, tap **Add audiobook** and select the folder containing the chapters.
2. The app pairs transcripts using their filenames. If a chapter has no match, select it in the chapter menu and use the subtitle button to assign its SRT.
3. Press play. The active transcript line follows playback and the current word is highlighted when the SRT has word-level cues.
4. To revisit a passage, scroll the transcript and tap the line. Playback seeks to its first cue and preserves the current play/pause state.
5. After scrolling away, tap **Follow playback** to return to the spoken line without seeking or changing play/pause. The reader checks the latest playback position and applies your highlight timing adjustment. For a line taller than the screen, it follows the timed word when available.
6. Tap a word to play from it, correct it, or add/remove its bookmark. In **Correct word**, choose **Save correction** to apply a single word or **Cancel** to keep the original. In **Bookmarked words**, select a word and confirm **Yes** to bring it into view and start up to three timed words earlier. A temporary underline marks the bookmark during the lead-in. Playback stays paused if the player cannot reach the requested position. Use the remove icons and press **Save** to commit removals or **Close** to discard them. Finish pending edits before selecting a bookmark for playback.
7. Open the tune/settings button to change reading colors or adjust **Highlight timing**. Positive timing values advance the highlight; use **Reset** to return to 0 ms.

The app uses SRT cue times to synchronize displayed words with the media timeline. It does not modify or copy source media. When an SRT is attached to a book chapter, the app keeps a small copy in its Application Support folder so the pairing persists. Book progress and folder access details are also stored there. macOS uses a security-scoped folder bookmark; Android uses a persistent Storage Access Framework folder grant.

## My Library

Open **My Library** from the book icon in the header. Opening the library pauses playback and saves your place. Select **Add audiobook** to choose a folder, or tap a saved book to resume at its last chapter and time. Playback stays paused until you press Play. The app also reopens the last active book paused on launch.

- **Continue reading** lists recently opened books first. The bar gives each chapter equal weight and includes your position within the current chapter. It estimates progress even when chapters have different lengths.
- Selecting the same folder again refreshes its chapter list. The reader matches your saved chapter by filename, so inserting earlier chapters preserves your place. Different folders can have the same title.
- Finishing the final chapter moves the book into **Completed**. Expand that section to revisit it. The three-dot menu lets you mark a book complete, move it back to **Continue reading**, or **Start from beginning** after confirmation.
- For a disconnected drive, reconnect it and tap the book again. For a moved folder or lost permission, use **Locate folder** in the three-dot menu and select the original book. The saved chapter filename must still exist. If a chapter was renamed, restore its name or restart the book.
- **Remove from library** asks for confirmation and removes the entry and saved position. It leaves source files, app-managed transcripts and word bookmarks in place.

The app reads the previous single-book save automatically and writes the new library to `audiobook_progress.json` in Application Support on the next successful save. Only the book still present in the old file can be recovered. Progress saves every five seconds, on pause and when leaving the app. Each new attached or generated transcript has a separate storage location.

## Reading tools

Open the menu at the top left. Two frequently used actions sit beside the playback controls.

| Feature | How to use it |
| --- | --- |
| Repeat current sentence | Tap the single circular arrow to the left of the 10-second controls. Playback starts at the beginning of the current sentence and continues. After a sentence pause this replays the sentence you just heard. |
| Pause after each sentence | Turn it on in the menu. Press Play to continue after each pause or tap Repeat to practice again. Turn it off in the same menu. This is a foreground, session-only setting. |
| Focus mode | Choose **Focus mode** to hide the header and timeline. Exit, Play/Pause and Repeat stay at the bottom. |
| Sleep timer | Tap the moon at the right of the player and choose 5–90 minutes. Reopen it to see the minutes remaining, change the timer or turn it off. It counts elapsed time even while paused and resets when the app closes. |
| Reading themes | Choose **Reading themes** or expand that section in settings. Adjust the colors and text layout, then tap **Save current theme**, enter a name and tap **Add theme**. Tap a saved name to apply it or the bin to remove it. **Save settings** keeps the changes and **Cancel** discards them. Themes leave timing, transcription and background audio unchanged. |
| Vocabulary notebook | Tap a timed word → **Definition** → **Save to notebook**. The app saves the sentence, source, meaning and IPA when available. If lookup fails, you can still save the word and sentence. Open the notebook from the menu to search words and sentences offline. Use the bin and **Save** to remove entries. **Close** discards removals. |
| Reading statistics | Open the menu to see listening time, distinct audiobook chapters that reached the end and unique words currently in the notebook. Time counts at real speed while the player reports playing without buffering. Skipping and increasing speed do not add extra time. |

Sentence controls use transcript punctuation, cue timestamps and the highlight timing adjustment. With no sentence punctuation, each transcript block acts as one sentence. If several sentences share one SRT timestamp the reader can only replay or pause at a timed boundary. Abbreviations, incomplete punctuation and inaccurate timestamps can affect detection. The last sentence runs to the end of the media so chapter confirmation still works.

Themes are stored in `reader_colors.json`. Notebook entries and statistics are stored locally in `reading_journal.json` in Application Support. Statistics start when you use this version. Background timer accuracy depends on the operating system allowing the app to run. The app checks for an expired timer on return.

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

On macOS, the **Transcription** tab includes Whisper model, language, and maximum-words-per-line options. The first transcription downloads the selected model weights into the app's sandboxed Application Support folder. Later transcriptions can reuse them.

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
- The last selected file folder, reader color choices, and each audiobook’s chapter and playback position are stored in the app's Application Support directory.
- For an audiobook, generated transcripts and manually attached transcripts are retained in the app's `BookTranscripts` folder. This keeps them available on later launches even if the original SRT is elsewhere.
- Generated transcripts are saved where you choose. Unsaved temporary transcripts are removed when the app closes.
- Existing SRT files are read-only from the app's perspective.

## Implementation map

- `lib/transcript_search.dart` handles matching and the search dialog. The reader in `lib/main.dart` resolves matches to timestamps and controls playback speed.

- `lib/main.dart`: app UI, media and transcript pickers, playback, SRT parsing/synchronization, line seeking and scrolling, and reader settings.
- `lib/audiobook_library.dart` manages saved books, folder refresh, migration and serialized progress writes.
- `lib/library_dialog.dart` displays the library and book actions.
- `lib/book_library.dart`: audiobook chapter data, filename pairing, and natural chapter ordering.
- `android/app/src/main/kotlin/com/example/immersive_reading/MainActivity.kt`: Android display-awake support and Storage Access Framework folder listing/SRT reading.
- `macos/Runner/MainFlutterWindow.swift`: display-awake support and macOS security-scoped audiobook folder bookmarks.
- `lib/reading_tools.dart` handles sentence detection, reading themes and the local reading journal.
- `lib/reading_dialogs.dart` contains the reading tool dialogs.
- `lib/reading_settings.dart` contains the tabbed settings dialog, preview and compact timing toolbar.
- `lib/transcription_service.dart`: invokes the bundled Whisper helper, reports progress, supports cancellation, and converts Whisper highlight markup to the selected SRT color.
- `tool/whisper_helper.py`: Python entry point for the packaged transcription helper.
- `tool/build_whisper_helper.sh`: builds and signs the self-contained helper.
- `macos/Runner/DebugProfile.entitlements` and `macos/Runner/Release.entitlements`: sandbox access for user-selected files and outbound connections used to download Whisper models.
- `test/audiobook_library_test.dart` covers migration, switching books, folder relocation and overlapping saves.
- `test/reader_dialog_test.dart` covers the library, settings and playback controls.
- `test/transcript_test.dart`: transcript parsing and grouping tests.

## Current limitations

- The local macOS debug build compiled but failed during code signing. Xcode reported an unsigned `truststore/_openssl.py` file inside the bundled Whisper helper. Android debug builds passed.

- Word-level highlighting depends on word timestamps being present in the SRT. Standard sentence-level SRT files synchronize by cue but cannot highlight individual words.
- Tap a timed word and choose **Definition** for one English meaning and IPA when available. This requires internet access. Only the selected word, stripped of surrounding punctuation, is sent to [Free Dictionary API](https://dictionaryapi.dev/). The meaning may differ from the one used in the sentence.
- Some text-to-speech scripts estimate word timestamps by splitting a sentence's duration among its words. Those estimates can drift against natural speech; forced alignment against the finished audio is needed for reliable word-by-word timing.
- Whisper transcription requires the bundled helper and runs only on macOS.
- Media format support depends on each platform's media backend and installed codecs.
- Audiobook scanning currently checks one folder level; arrange the audio and SRT files together in the selected folder.
