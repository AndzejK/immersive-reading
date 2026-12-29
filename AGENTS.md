# Immersive Reading app instructions

## Project context

- This is a Flutter macOS and Android prototype for immersive reading with synchronized media and transcript playback.
- The workflow lets the user choose local audio/video, load an existing SRT, or generate a highlighted SRT with the bundled Whisper helper, then play the media with the transcript synchronized.
- Whisper settings include model, language, maximum words per line, and highlight color. Python is used by the source build script, not configured at app runtime.
- Transcription uses a signed, PyInstaller-built helper embedded in the app bundle. The helper includes Python, Whisper, PyTorch, and FFmpeg; the build recipe is `tool/build_whisper_helper.sh`. The app sandbox blocks external Homebrew/venv Python paths, so do not reintroduce an external interpreter field.
- Generated transcript name defaults to `<media-name>_color.srt`; the Save dialog lets the user choose a location/name. If saving is canceled or fails, the generated transcript remains in temporary storage for this session, with a **Save transcript** action to save later; it is removed when the app closes.
- Audiobook mode scans one selected folder level, naturally sorts supported media files, and pairs transcripts by exact stem first (`Chapter.mp3` + `Chapter.srt`), then generated suffix (`_color.srt` or `_transcript.srt`). Missing transcripts can be assigned per chapter and are copied into Application Support; audiobook Whisper output is also retained there.
- **My Library** tracks books by folder, lists recent books first and groups completed books separately. Opening the library pauses playback. Selecting a book or relaunching restores the last chapter and position paused. Removing a book leaves source files untouched.
- Preserve the single-book migration to version 2 of `audiobook_progress.json`. Serialize saves every five seconds, on pause/background and before switching books. Keep each book’s folder grant, chapters, position and completion status independent. Never copy large media into library storage.
- Refresh chapters by media filename when reopening or relocating a folder. Preserve the stable document key for word data and keep managed transcripts isolated across books. Missing folders or chapters must not erase progress. Offer **Locate folder** for recovery.
- The most recently selected file's folder is persisted in Application Support and used as the next media/transcript picker starting folder.
- The source media is not changed or moved. If the file picker cannot return a usable path, playback uses a temporary copy that is deleted when media is replaced or the app closes. Existing SRT files remain read-only at their source location; audiobook attachments get an app-managed copy to preserve the association.
- The macOS debug and release entitlements include user-selected read/write file access and outbound network access for saving transcripts and downloading Whisper models.
- Android supports selecting local audio/video, existing SRTs, and audiobook folders. Bundled Whisper generation is macOS-only; keep Android code paths away from `Process.start` and the macOS helper.
- Android audiobook folder access uses the Storage Access Framework persistent tree grant and native directory/SRT reading channel `immersive_reading/book_files`. macOS folder access uses a security-scoped bookmark handled by `MainFlutterWindow.swift`.

Keep reader-facing walkthroughs in `docs/reader-guide.md`. The app uses the Violet reference palette. Preserve saved reader colors when changing defaults, and use `ReadingTheme.standard` for fresh and reset colors.

## Reading settings and navigation

- **Reading settings** uses Text, Highlighting, Playback and macOS-only Transcription tabs. Preserve one draft across tabs and compact mode. Reset only the current section. Save appearance, themes and playback preferences in `reader_colors.json`. Themes should only change appearance.
- Reader palette controls are available on macOS and Android. Preset colors and a custom HSV/optional-hex picker control the background, previous/current/future line, and active-word colors; choices are persisted in Application Support.
- Reader settings include a persisted text-size control and a persisted option to color completed lines with the active-word color. The custom color picker must remain scrollable when the keyboard is open; launch it after dismissing the preset palette rather than stacking dialogs.
- The Reading settings dialog includes a persisted transcript-highlight offset from -10000 to +10000 ms, applied both to word synchronization and when seeking to a tapped transcript line. Preview changes live, restore the previous value on Cancel, and persist on Save. It displays the word selected at the current playback position. Increase the offset when the voice is ahead of the highlight.
- The Reading settings dialog has a circle toggle that minimizes it into a compact, transparent-barrier toolbar so the transcript remains visible during live timing adjustment; the tune icon restores full settings. Preserve unsaved settings when toggling between these views.
- The header keeps the media and SRT pickers available and shows a compact playback timeline. Do not display the selected SRT filename or a scroll-and-tap instruction in the reader UI.
- **Go to this word**, **Go to sentence start** and **Rewind sentence** use the adjusted cue time. Verify the seek and underline the paused destination until Play. In Playback, **Stay paused** is the default (`playAfterJump` is false). **Play immediately** opts into autoplay. Failed seeks stay paused.
- Rewind goes to the current sentence start. At that start, another press goes back one sentence, stopping at the first. Use position and the 40 ms seek tolerance, without a double-tap timer. Keep one-word sentences. After **Pause after each sentence**, rewind first targets the sentence just heard. Use the same behavior in Focus mode.
- Line taps seek to the first cue and preserve playback state. Timeline drags and 10-second skips preserve playback state and timing preferences. Bookmark playback retains its lead-in of up to three timed words. Keep these behaviors independent of `playAfterJump`.
- In **Text → Auto-scroll**, keep the original near-top behavior by default. Persist `pageByPage` independently of themes. Page mode uses stable typography and follows the rendered word through wrapped rows. Ease the page upward before the word reaches the bottom. Let visible cues share an ongoing turn, respect reduced motion and keep manual follow and scrubbing immediate.
- Keep Focus and normal playback buttons on the same explicit Play/Pause actions. Listen for controller state changes independently of position updates. Buffering can report `isPlaying == false` while a play request is pending.
- Manual scrolling suspends automatic follow. A line or word jump resumes it. **Follow playback** returns to the active line without seeking. Search the loaded transcript locally, including corrections.
- Keep corrections and bookmarks in `reader_words.json` and vocabulary, reading notes and listening statistics in `reading_journal.json`. Send only the selected word for dictionary lookup. Allow saving vocabulary even if lookup fails. Sentence pause and the sleep timer are session-only.
- Keep **Quick capture** non-interrupting. **Add note**, **Dictate note** and **My Notes** pause playback and leave it paused. Capture the displayed position before opening the editor. Group notes by stable book key or standalone filename and duration. Return to the recorded chapter and media time without applying the highlight offset twice. Treat missing `notes` in older journals as an empty list.
- Request mic access only for explicit dictation. Use on-device recognition through `immersive_reading/dictation` in Android's `NoteDictation.kt` (API 31+) and macOS's `MainFlutterWindow.swift`. Ignore stale session events, release the mic on exit or background, and keep typing available on failure. Never retain voice recordings or fall back to network recognition.
- Build notebook excerpts from the selected word in the corrected display lines. Preserve original text for older entries with repeated cues. Examples come from the same dictionary sense or local edits. Keep examples optional for older journals and support offline search.
- On Android, **Play in background** enables `PlaybackService.kt` and its media session. `lib/android_playback.dart` uses `immersive_reading/playback` to publish state and handle transport commands. Keep Flutter as the single player. Route system seeks and ±10-second skips through the same checks as the reader. Retire the session after five minutes paused, on disabling background playback or on teardown.
- Keep the display awake while the app is foregrounded on macOS and Android. The Dart lifecycle observer calls the `immersive_reading/screen_awake` method channel; platform implementations must release the display hold when the app is backgrounded or closed.
- The immediate product goal is to make the existing end-to-end workflow reliable before proposing or adding new features.

## How to work on this app

- Treat these instructions as specific to Immersive Reading. Keep other apps' context and instructions in their own project files.
- Before changing code, inspect the relevant files and current app behavior; make focused changes that fit the existing Flutter structure.
- `lib/main.dart` owns UI, playback, transcript parsing/sync, file dialogs, and the Application Support model directory. `lib/transcription_service.dart` invokes the bundled helper and converts SRT highlight markup.
- `lib/book_library.dart` owns audiobook chapter models, file pairing, and natural sorting. Keep filename matching deterministic: exact SRT stem wins, generated suffixes are fallback matches.
- `lib/audiobook_library.dart` handles migration, folder refresh and queued saves. `lib/library_dialog.dart` presents library actions.
- `lib/reading_settings.dart` owns the settings dialog. `lib/reading_tools.dart` holds sentence grouping, rewind targeting, themes and journal data. `lib/reading_dialogs.dart` presents reading tools.
- `lib/reading_note.dart` owns reading notes, grouping and search. `lib/note_dialogs.dart` contains the note editor, dictation session handling and My Notes.
- `lib/transcript_search.dart` handles search. `lib/dictionary.dart` handles word lookup and the definition dialog.
- `android/app/src/main/kotlin/com/example/immersive_reading/MainActivity.kt` implements screen-awake behavior and audiobook SAF listing/text reading; `macos/Runner/MainFlutterWindow.swift` implements screen-awake behavior and scoped folder bookmarks.
- `README.md` is the user-facing guide to supported features, the reading workflow, build steps, file handling, and current platform limitations. Update it when workflow or feature behavior changes.
- `tool/whisper_helper.py` is the PyInstaller entry point. `tool/build_whisper_helper.sh` packages it for the current Mac architecture and signs it with sandbox inheritance entitlements.
- For workflow decisions, first understand the user's intended reading and playback experience. Ask when a product choice would materially change the solution.
- Prioritize reliable media selection, SRT loading or generation, playback controls, and transcript synchronization. Do not assume a feature is complete until it has been verified.
- Run `flutter test` and `flutter analyze` for Dart changes. Check playback on device when available. Distinguish an unsigned macOS compile from a signed build. See `README.md` for the Whisper helper signing issue.
- Keep this file aligned with workflow, storage and module changes.
- Explain important implementation choices in plain language and include how changes were checked.
- Do not commit or push changes unless the user explicitly asks.

- Folder export is opt-in. Save the journal first. Queue Markdown exports separately, keep folder grants independent of audiobook access, and distinguish a successful folder write from a cloud upload.
