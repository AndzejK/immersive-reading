# Immersive Reading

Immersive Reading is a Flutter app for listening to local audio or video while following a synchronized SRT transcript. The transcript stays readable on screen, highlights the word being spoken when word-level timestamps are available, and lets you jump playback by tapping a line.

Start with the [reader guide](docs/reader-guide.md) for your first audiobook, reading settings, notes and troubleshooting.

## Features

- [My Notes](#my-notes) saves timestamped passages and lets you add typed or dictated thoughts while reading.
- Select local audio or video files and load an existing SRT transcript.
- Use [My Library](#my-library) to switch between audiobooks. Add one folder per book and keep a separate listening position for each. Chapters are sorted naturally (`Chapter 2` before `Chapter 10`) and can be selected from the chapter menu.
- Automatically pair `Chapter.mp3` with `Chapter.srt`. The app also recognizes generated names such as `Chapter_color.srt` and `Chapter_transcript.srt`; an exact `Chapter.srt` match takes priority. Unmatched chapters can be assigned an SRT from the subtitle button.
- Continue an audiobook where you left off. The app saves the active chapter and playback time every few seconds and when playback pauses or the app is backgrounded; it reopens that chapter paused.
- When a chapter finishes, choose **Play next chapter** to continue or **Stay here** to leave playback stopped. The final chapter stops without prompting.
- On macOS, generate a word-timed transcript with the bundled Whisper helper.
- Use the **10-second back and forward buttons** to skip in media time. Skips and timeline drags keep your **Highlight timing** adjustment. The reader checks the player position before and after resuming. If the player jumps again on restart, playback pauses at the reported position so you can retry. A paused player stays paused. Skips stop at the beginning or end of the file.
- Keep the display awake while the app is in the foreground, so the reading screen does not dim or sleep during playback.
- Scroll the transcript manually and tap a line to seek to its SRT start time. For a timed word, choose **Go to this word** or **Go to sentence start**. The reader checks the adjusted cue, underlines the destination and stays paused until you press Play by default. If the seek misses, playback stays paused so you can retry. Manual scrolling pauses auto-follow. Tap a line or **Follow playback** to return to the spoken line.
- Open **Reading settings** with the tune button. Switch tabs to compare changes in the sample transcript. **Save settings** applies the whole draft. **Cancel** discards it, including live timing changes.
- In **Text**, adjust **Text size**, choose **All equal** or **Larger current line**, and choose **Left aligned** or **Justified**. Justification spreads words across wrapped lines except the last row. Expand **Reading themes** to save or apply a look.
- Under **Text → Auto-scroll**, **Keep near top** retains the original follow behavior. Select **Page by page** and save to let the highlight travel down the screen. As the highlight approaches the bottom, the page glides up early enough to show the next lines. The transition takes about 0.8 seconds at normal speed and shortens at faster speeds. The reader skips the animation when the system requests reduced motion. This mode keeps text size and weight consistent so lines stay in place. Switching back restores your line-size choice. With line-only SRTs, the reader follows whole cues.
- In **Highlighting**, choose **One color** to follow the current line without coloring individual words. **Word by word** highlights spoken words as they play when the transcript has word timestamps. For **Previous lines**, choose **Custom color** or reuse the **Highlight color**.
- Expand **Customize colors** in **Highlighting** to edit the colors used by your selections. Choose a preset, paste a hex code such as `#12AB34` into **Current color**, or use **Edit custom color** for sliders. The highlight color also applies to newly generated SRTs.
- In **Playback**, choose **Stay paused** (default) or **Play immediately** after word and sentence jumps. This also controls sentence rewind in Focus mode. Bookmarks, line taps and timeline controls keep their existing behavior.
- In **Playback**, enable **Play in background** to keep listening when you leave the app. Otherwise, playback pauses and resumes when you return. On Android this also enables notification and lock-screen media controls.
- In **Highlighting**, find **Highlight timing**. Tap the circle to view the transcript while adjusting. In the compact toolbar, **−** delays the highlight by 30 ms and **+** advances it by 30 ms per tap. Tap **+** when the voice is ahead. Both sliders move in 100 ms steps. The full panel retains 5 ms buttons for fine adjustment. Changes preview live within ±10,000 ms. Tap the checkmark to save, the close icon to cancel or the tune icon to restore the full panel.
- The app remembers the most recently selected folder for the next file picker.
- Generated SRT files default to `<media-name>_color.srt`. If saving is canceled or fails, the transcript remains available for the session with a **Save transcript** action.

## How to use the reader

1. For a single file, choose audio/video with the folder button and its SRT with the subtitle button. For a book, open **My Library**, tap **Add audiobook** and select the folder containing the chapters.
2. The app pairs transcripts using their filenames. If a chapter has no match, select it in the chapter menu and use the subtitle button to assign its SRT.
3. Press play. The active transcript line follows playback and the current word is highlighted when the SRT has word-level cues.
4. To revisit a passage, scroll the transcript and tap the line. Playback seeks to its first cue and preserves the current play/pause state.
5. After scrolling away, tap **Follow playback** to return to the spoken line without seeking or changing play/pause. The reader checks the latest playback position and applies your highlight timing adjustment. For a line taller than the screen, it follows the timed word when available.
6. Tap a word to jump to it or its sentence, correct it, or add/remove its bookmark. In **Correct word**, choose **Save correction** to apply a single word or **Cancel** to keep the original. In **Bookmarked words**, select a word and confirm **Yes** to bring it into view and start up to three timed words earlier. A temporary underline marks the bookmark during the lead-in. Playback stays paused if the player cannot reach the requested position. Use the remove icons and press **Save** to commit removals or **Close** to discard them. Finish pending edits before selecting a bookmark for playback.
7. Open the tune/settings button to change reading colors or adjust **Highlight timing**. Positive timing values advance the highlight; use **Reset** to return to 0 ms.

The app uses SRT cue times to synchronize displayed words with the media timeline. It does not modify or copy source media. When an SRT is attached to a book chapter, the app keeps a small copy in its Application Support folder so the pairing persists. Book progress and folder access details are also stored there. macOS uses a security-scoped folder bookmark; Android uses a persistent Storage Access Framework folder grant.

## My Library

Open **My Library** from the book icon in the header. Opening the library pauses playback and saves your place. Select **Add audiobook** to choose a folder, or tap a saved book to resume at its last chapter and time. Playback stays paused until you press Play. The app also reopens the last active book paused on launch.

- **Continue reading** lists recently opened books first. The bar gives each chapter equal weight and includes your position within the current chapter. It estimates progress even when chapters have different lengths.
- Selecting the same folder again refreshes its chapter list. The reader matches your saved chapter by filename, so inserting earlier chapters preserves your place. Different folders can have the same title.
- Finishing the final chapter moves the book into **Completed**. Expand that section to revisit it. The three-dot menu lets you mark a book complete, move it back to **Continue reading**, or **Start from beginning** after confirmation.
- For a disconnected drive, reconnect it and tap the book again. For a moved folder or lost permission, use **Locate folder** in the three-dot menu and select the original book. The saved chapter filename must still exist. If a chapter was renamed, restore its name or restart the book.
- **Remove from library** asks for confirmation and removes the entry and saved position. It leaves source files, app-managed transcripts, word bookmarks and reading notes in place.

The app reads the previous single-book save automatically and writes the new library to `audiobook_progress.json` in Application Support on the next successful save. Only the book still present in the old file can be recovered. Progress saves every five seconds, on pause and when leaving the app. Each new attached or generated transcript has a separate storage location.

## Reading tools

Open the menu at the top left. Two frequently used actions sit beside the playback controls.

| Feature | How to use it |
| --- | --- |
| Rewind sentence | Tap the previous icon left of the 10-second controls to return to the start of the current sentence. At a sentence start, tap again to step back one sentence. After an automatic sentence pause, the first tap returns to the sentence you just heard. |
| Pause after each sentence | Turn it on in the menu. Press Play to continue after each pause or rewind the sentence to practice again. Turn it off in the same menu. This is a foreground, session-only setting. |
| Focus mode | Choose **Focus mode** to hide the header and timeline. Exit, Play/Pause, Rewind sentence and the note buttons stay at the bottom. You can pause while audio buffers. At the end, Play restarts the current file. |
| Sleep timer | Tap the moon at the right of the player and choose 5–90 minutes. Reopen it to see the minutes remaining, change the timer or turn it off. It counts elapsed time even while paused and resets when the app closes. |
| Reading themes | Choose **Reading themes** or expand that section in settings. Adjust the colors and text layout, then tap **Save current theme**, enter a name and tap **Add theme**. Tap a saved name to apply it or the bin to remove it. **Save settings** keeps the changes and **Cancel** discards them. Themes leave timing, transcription and background audio unchanged. |
| Vocabulary notebook | Tap a timed word → **Definition** → **Save to notebook**. The app saves the sentence, source, meaning and IPA when available. If lookup fails, you can still save the word and sentence. Open the notebook from the menu to search words, passages and examples offline. Use the bin and **Save** to remove entries. **Close** discards removals. |
| Reading statistics | Open the menu to see listening time, distinct audiobook chapters that reached the end and unique words currently in the notebook. Time counts at real speed while the player reports playing without buffering. Skipping and increasing speed do not add extra time. |

Sentence controls use transcript punctuation, cue timestamps and the highlight timing adjustment. With no sentence punctuation, each transcript block acts as one sentence. If several sentences share one SRT timestamp the reader can only replay or pause at a timed boundary. Abbreviations, incomplete punctuation and inaccurate timestamps can affect detection. The last sentence runs to the end of the media so chapter confirmation still works.

Themes are stored in `reader_colors.json`. Reading notes, vocabulary entries and statistics are stored locally in `reading_journal.json` in Application Support. Statistics start when you use this version. Background timer accuracy depends on the operating system allowing the app to run. The app checks for an expired timer on return.

### Vocabulary examples

**From the book** shows the sentence around the selected word using the displayed transcript, including corrections. Long passages are shortened around that word. For older entries with repeated phrases, expand **Original saved text** to check the unedited passage. Cleanup is an estimate and can hide intentional repetition.

**Example** shows a usage sentence when the dictionary provides one for the returned definition. It may use a different sense from the book. Use **Add example** or **Edit example** to write a simpler sentence offline. Tap **Apply**, then **Save** in the notebook. **Close** discards pending changes. Only the lookup word goes to the dictionary.

## My Notes

While listening in normal or Focus mode, choose one of the following controls. On narrow screens, open the note button to see **Quick capture** and **Add note**.

| Control | What happens |
| --- | --- |
| **Quick capture** (bookmark with a plus) | Saves the current moment without interrupting playback. Add your thoughts later with the pencil in **My Notes**. |
| **Add note** (page with a plus) | Pauses playback and opens an editor. Type or use your keyboard's dictation. |
| **Dictate note** (microphone) | Pauses playback and starts on-device dictation. Wait for **Listening…**, speak, then tap **Stop dictation** if needed. Review the text, correct it or tap **Dictate** to append another thought. |

**Save note** keeps the note and **Discard** cancels the edit. Playback stays paused until you press Play. The time is captured when you tap the control. With word timings, the note includes an excerpt around the highlighted word. With line timings it includes the current line. You can also save a timestamp without a transcript.

Open **Reading tools → My Notes** to search your writing, passages, book titles and filenames. Expand a book to see the newest notes first, with the chapter, date and time. Tap a timestamp to reopen a library chapter and return to the passage paused. For a standalone file, open the original media first. Standalone notes are grouped by filename and duration, so two files with the same name and length share a group. Use the pencil to edit or the bin to delete after confirmation.

### Export notes to a folder

Open **My Notes → Export notes → Choose export folder…**. Select a writable folder and confirm **Enable export**. On macOS you can choose a folder in Google Drive for desktop. On Android the folder picker can use providers that offer writable folder access. If Drive is absent, choose a local destination or a compatible folder-sync provider.

The app writes one Markdown file per book, with chapters, timestamps, excerpts and your thoughts. A suffix distinguishes books with the same title. Saving, editing or deleting a note refreshes its export. The export menu shows the latest folder write or a retry message. Use **Export now** after reconnecting, or reopen the app. **Turn off automatic export** leaves your copies in place. Edit notes in the app because the next export can replace edits made directly in `Notes.md`. Upload timing depends on your separately configured storage provider.

### Microphone and privacy

The app requests microphone access only when you use its microphone button. On macOS, also allow speech recognition. The built-in mic needs on-device recognition for the system language on Android 12 or later or a supported Mac. If it is unavailable, you can still type or use keyboard dictation, which follows your keyboard's own privacy settings.

The app saves note text and passage information locally. It keeps no audio recording and has no cloud speech fallback. Going to the background stops in-app dictation. A session can end automatically after a pause in speech or after two minutes. Review any partial text and tap **Save note** to keep it.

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

### Notification and lock-screen controls

1. Open **Reading settings → Playback**, turn on **Play in background** and tap **Save settings**.
2. Start playing a file or chapter. Pull down the notification panel or lock the phone. The media card can show the file name and book title. Its layout and lock-screen visibility depend on the Android version and device settings.
3. Use **Play/Pause**, **Back 10 seconds** or **Forward 10 seconds**. Skipping while paused keeps playback paused. Drag the progress bar where supported. Tap the card to return to the reader.

The app keeps the controls available for up to five minutes after pausing. Press Play in the app to bring them back. Turning off background playback or removing the app from Recents stops the service. The service uses the reader's existing player and cannot continue after Android terminates the app. No separate audio copy is created.

### Build and run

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
- `lib/android_playback.dart` connects the active player to Android’s `PlaybackService.kt` for notification, lock-screen and headset commands.
- `macos/Runner/MainFlutterWindow.swift`: display-awake support and macOS security-scoped audiobook folder bookmarks.
- `lib/reading_note.dart` stores note metadata and groups search results. `lib/note_dialogs.dart` handles editing, dictation and browsing. Android's `NoteDictation.kt` and macOS's `MainFlutterWindow.swift` provide on-device speech recognition.
- `lib/reading_tools.dart` handles sentence detection, reading themes and the local reading journal.
- `lib/reading_dialogs.dart` contains the reading tool dialogs.
- `lib/reading_settings.dart` contains the tabbed settings dialog, preview and compact timing toolbar.
- `lib/transcription_service.dart`: invokes the bundled Whisper helper, reports progress, supports cancellation, and converts Whisper highlight markup to the selected SRT color.
- `tool/whisper_helper.py`: Python entry point for the packaged transcription helper.
- `tool/build_whisper_helper.sh`: builds and signs the self-contained helper.
- `macos/Runner/DebugProfile.entitlements` and `macos/Runner/Release.entitlements`: sandbox access for user-selected files and outbound connections used to download Whisper models.
- `test/audiobook_library_test.dart` covers migration, switching books, folder relocation and overlapping saves.
- `test/reader_playback_test.dart` exercises both playback layouts with a simulated native player, including buffering, navigation, background transitions and completion.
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
