# Immersive Reading app instructions

## Project context

- This is a Flutter macOS and Android prototype for immersive reading with synchronized media and transcript playback.
- The workflow lets the user choose local audio/video, load an existing SRT, or generate a highlighted SRT with the bundled Whisper helper, then play the media with the transcript synchronized.
- Whisper settings include model, language, maximum words per line, and highlight color. Python is used by the source build script, not configured at app runtime.
- Transcription uses a signed, PyInstaller-built helper embedded in the app bundle. The helper includes Python, Whisper, PyTorch, and FFmpeg; the build recipe is `tool/build_whisper_helper.sh`. The app sandbox blocks external Homebrew/venv Python paths, so do not reintroduce an external interpreter field.
- Generated transcript name defaults to `<media-name>_color.srt`; the Save dialog lets the user choose a location/name. If saving is canceled or fails, the generated transcript remains in temporary storage for this session, with a **Save transcript** action to save later; it is removed when the app closes.
- Audiobook mode scans one selected folder level, naturally sorts supported media files, and pairs transcripts by exact stem first (`Chapter.mp3` + `Chapter.srt`), then generated suffix (`_color.srt` or `_transcript.srt`). Missing transcripts can be assigned per chapter and are copied into Application Support; audiobook Whisper output is also retained there.
- Audiobook progress (folder grant/bookmark, chapter list, active chapter, and playback position) is stored in `audiobook_progress.json`. Save periodically and on pause/background; restore paused. Do not copy large media files into app storage.
- The most recently selected file's folder is persisted in Application Support and used as the next media/transcript picker starting folder.
- The source media is not changed or moved. If the file picker cannot return a usable path, playback uses a temporary copy that is deleted when media is replaced or the app closes. Existing SRT files remain read-only at their source location; audiobook attachments get an app-managed copy to preserve the association.
- The macOS debug and release entitlements include user-selected read/write file access and outbound network access for saving transcripts and downloading Whisper models.
- Android supports selecting local audio/video, existing SRTs, and audiobook folders. Bundled Whisper generation is macOS-only; keep Android code paths away from `Process.start` and the macOS helper.
- Android audiobook folder access uses the Storage Access Framework persistent tree grant and native directory/SRT reading channel `immersive_reading/book_files`. macOS folder access uses a security-scoped bookmark handled by `MainFlutterWindow.swift`.
- Reader palette controls are available on macOS and Android. Preset colors and a custom HSV/optional-hex picker control the background, previous/current/future line, and active-word colors; choices are persisted in Application Support.
- Reader settings include a persisted text-size control and a persisted option to color completed lines with the active-word color. The custom color picker must remain scrollable when the keyboard is open; launch it after dismissing the preset palette rather than stacking dialogs.
- The Reading settings dialog includes a persisted transcript-highlight offset from -10000 to +10000 ms, applied both to word synchronization and when seeking to a tapped transcript line. Preview changes live, restore the previous value on Cancel, and persist on Save. It displays the word selected at the current playback position. Increase the offset when the voice is ahead of the highlight.
- The Reading settings dialog has a circle toggle that minimizes it into a compact, transparent-barrier toolbar so the transcript remains visible during live timing adjustment; the tune icon restores full settings. Preserve unsaved settings when toggling between these views.
- The header keeps the media and SRT pickers available and shows a compact playback timeline. Do not display the selected SRT filename or a scroll-and-tap instruction in the reader UI.
- Transcript lines are tappable: tapping a line seeks media to that line's first SRT cue while preserving whether playback is paused or running. For word-timed SRTs, individual words seek to their own cue. Manual scrolling pauses automatic follow; tapping a line or word resumes it, and a **Follow playback** action returns to the active line.
- Keep the display awake while the app is foregrounded on macOS and Android. The Dart lifecycle observer calls the `immersive_reading/screen_awake` method channel; platform implementations must release the display hold when the app is backgrounded or closed.
- The immediate product goal is to make the existing end-to-end workflow reliable before proposing or adding new features.

## How to work on this app

- Treat these instructions as specific to Immersive Reading. Keep other apps' context and instructions in their own project files.
- Before changing code, inspect the relevant files and current app behavior; make focused changes that fit the existing Flutter structure.
- `lib/main.dart` owns UI, playback, transcript parsing/sync, file dialogs, and the Application Support model directory. `lib/transcription_service.dart` invokes the bundled helper and converts SRT highlight markup.
- `lib/book_library.dart` owns audiobook chapter models, file pairing, and natural sorting. Keep filename matching deterministic: exact SRT stem wins, generated suffixes are fallback matches.
- `android/app/src/main/kotlin/com/example/immersive_reading/MainActivity.kt` implements screen-awake behavior and audiobook SAF listing/text reading; `macos/Runner/MainFlutterWindow.swift` implements screen-awake behavior and scoped folder bookmarks.
- `README.md` is the user-facing guide to supported features, the reading workflow, build steps, file handling, and current platform limitations. Update it when workflow or feature behavior changes.
- `tool/whisper_helper.py` is the PyInstaller entry point. `tool/build_whisper_helper.sh` packages it for the current Mac architecture and signs it with sandbox inheritance entitlements.
- For workflow decisions, first understand the user's intended reading and playback experience. Ask when a product choice would materially change the solution.
- Prioritize reliable media selection, SRT loading or generation, playback controls, and transcript synchronization. Do not assume a feature is complete until it has been verified.
- Explain important implementation choices in plain language and include how changes were checked.
- Do not commit or push changes unless the user explicitly asks.
