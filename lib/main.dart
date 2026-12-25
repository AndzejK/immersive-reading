import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:android_file_picker/android_file_picker.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:path_provider/path_provider.dart';
import 'package:video_player/video_player.dart';
import 'book_library.dart';
import 'dictionary.dart';
import 'transcription_service.dart';
import 'transcript_search.dart';

void main() {
  runApp(const ImmersiveReadingApp());
}

class ImmersiveReadingApp extends StatelessWidget {
  const ImmersiveReadingApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Immersive Reading',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        brightness: Brightness.dark,
        colorScheme: ColorScheme.fromSeed(
          seedColor: const Color(0xFFD66A00),
          brightness: Brightness.dark,
        ),
        scaffoldBackgroundColor: const Color(0xFFB94F00),
        useMaterial3: true,
      ),
      home: const ReaderScreen(),
    );
  }
}

class ReaderScreen extends StatefulWidget {
  const ReaderScreen({super.key});

  @override
  State<ReaderScreen> createState() => _ReaderScreenState();
}

class _ReaderScreenState extends State<ReaderScreen>
    with WidgetsBindingObserver {
  static const _screenAwakeChannel =
      MethodChannel('immersive_reading/screen_awake');
  static const _bookFilesChannel =
      MethodChannel('immersive_reading/book_files');
  final List<TranscriptCue> _cues = [];
  final List<TranscriptLine> _lines = [];
  final Map<int, Map<int, TranscriptCue>> _wordCuesByLine = {};
  final Map<String, Map<String, String>> _wordCorrectionsByDocument = {};
  final List<WordBookmark> _wordBookmarks = [];
  final ScrollController _transcriptScrollController = ScrollController();
  final GlobalKey _focusWordKey = GlobalKey();
  final GlobalKey _spokenWordKey = GlobalKey();
  TranscriptCue? _focusWord;
  bool _seekingPassage = false;
  VideoPlayerController? _player;
  File? _temporaryMediaFile;
  File? _temporaryTranscriptFile;
  final WhisperTranscriptionService _transcriber =
      WhisperTranscriptionService();
  Timer? _positionTimer;
  final _positionReads = PlaybackPositionReads();
  Timer? _bookAutosaveTimer;
  Duration _position = Duration.zero;
  Duration _duration = Duration.zero;
  double _playbackSpeed = 1;
  bool _changingSpeed = false;
  int _lineIndex = 0;
  int _scrollRequestId = 0;
  bool _followPlayback = true;
  String? _mediaName;
  String? _mediaPath;
  String? _error;
  String _model = 'small';
  String _language = 'en';
  String _highlightColor = '#00FF00';
  String _backgroundColor = '#B94F00';
  String _previousLineColor = '#B0B0B0';
  String _currentLineColor = '#FFFFFF';
  String _futureLineColor = '#000000';
  bool _keepReadLinesHighlighted = false;
  bool _matchTranscriptLineSizes = false;
  bool _justifyText = false;
  bool _hideSpokenWords = false;
  bool _keepAudioPlayingInBackground = false;
  bool _wasPlayingBeforeBackground = false;
  bool _backgroundTransitionHandled = false;
  double _currentLineFontSize = 31;
  int _maxWordsPerLine = 6;
  int _transcriptSyncOffsetMs = 0;
  String? _transcriptionMessage;
  bool _isLoading = false;
  bool _isTranscribing = false;
  bool _isAdvancingChapter = false;
  bool _isScrubbingTimeline = false;
  bool _wasPlayingBeforeTimelineScrub = false;
  Future<void>? _timelinePauseFuture;
  late Future<void> _wordDataReady;
  int? _handledChapterEndIndex;
  String? _lastPickerDirectory;
  String? _bookFolderUri;
  String? _bookFolderPath;
  String? _bookFolderBookmark;
  String? _bookTitle;
  int _bookChapterIndex = 0;
  final List<BookChapter> _bookChapters = [];

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _wordDataReady = _restoreWordData();
    unawaited(_setScreenAwake(true));
    unawaited(_restoreLastPickerDirectory());
    unawaited(_restoreReaderColors());
    unawaited(_restoreBookProgress());
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    unawaited(_setScreenAwake(state == AppLifecycleState.resumed));
    if (state != AppLifecycleState.resumed) {
      unawaited(_saveBookProgress());
    }
    if ((state == AppLifecycleState.paused ||
            state == AppLifecycleState.hidden) &&
        !_backgroundTransitionHandled) {
      _backgroundTransitionHandled = true;
      _positionReads.invalidate();
      final player = _player;
      _wasPlayingBeforeBackground = player?.value.isPlaying ?? false;
      if (!_keepAudioPlayingInBackground && _wasPlayingBeforeBackground) {
        unawaited(player!.pause());
      }
    } else if (state == AppLifecycleState.resumed) {
      final shouldResume = _wasPlayingBeforeBackground;
      _wasPlayingBeforeBackground = false;
      _backgroundTransitionHandled = false;
      if (!_keepAudioPlayingInBackground && shouldResume) {
        unawaited(_player?.play());
      }
      if (_keepAudioPlayingInBackground && shouldResume) {
        final value = _player?.value;
        if (value != null && !value.isPlaying && !value.isCompleted) {
          _showError(value.hasError
              ? 'Background playback failed. Try reopening the audio file.'
              : 'Background playback was interrupted. Press Play to continue.');
        }
      }
      unawaited(_refreshPosition(force: true));
    }
  }

  Future<void> _setScreenAwake(bool keepAwake) async {
    try {
      await _screenAwakeChannel.invokeMethod<void>(
        'setScreenAwake',
        {'enabled': keepAwake},
      );
    } catch (error) {
      debugPrint('Could not update screen-awake state: $error');
    }
  }

  TranscriptCue? get _activeCue =>
      _cueAtMilliseconds(_position.inMilliseconds + _transcriptSyncOffsetMs);

  TranscriptCue? _cueAtMilliseconds(int milliseconds) {
    if (_cues.isEmpty || milliseconds < _cues.first.startMs) return null;
    var low = 0;
    var high = _cues.length - 1;
    var found = 0;
    while (low <= high) {
      final mid = (low + high) ~/ 2;
      if (_cues[mid].startMs <= milliseconds) {
        found = mid;
        low = mid + 1;
      } else {
        high = mid - 1;
      }
    }
    return _cues[found];
  }

  Future<void> _pickMedia() async {
    PlatformFile? file;
    try {
      file = await FilePicker.pickFile(
        type: FileType.custom,
        initialDirectory: await _pickerInitialDirectory(),
        allowedExtensions: const [
          'mp3',
          'm4a',
          'aac',
          'wav',
          'flac',
          'mp4',
          'm4v',
          'mov',
          'mkv'
        ],
      );
    } catch (error) {
      _showError('Could not open the media picker: $error');
      return;
    }
    final selectedFile = file;
    if (selectedFile == null) return;
    await _saveBookProgress();
    _bookAutosaveTimer?.cancel();
    _bookFolderUri = null;
    _bookFolderPath = null;
    _bookFolderBookmark = null;
    _bookTitle = null;
    _bookChapters.clear();
    _bookChapterIndex = 0;
    if (selectedFile.path != null) {
      await _rememberPickerDirectory(selectedFile.path!);
    }
    setState(() {
      _isLoading = true;
      _error = null;
      _mediaPath = null;
    });
    await _disposePlayer();

    VideoPlayerController? controller;
    try {
      final path =
          selectedFile.path ?? await _copyMediaToTemporaryFile(selectedFile);
      controller = VideoPlayerController.file(
        File(path),
        videoPlayerOptions: VideoPlayerOptions(
          allowBackgroundPlayback: true,
        ),
      );
      await controller.initialize();
      await controller.setLooping(false);
      await controller.setPlaybackSpeed(_playbackSpeed);
      if (!mounted) {
        await controller.dispose();
        return;
      }
      setState(() {
        _player = controller;
        if (_mediaName != null) {
          _cues.clear();
          _wordCuesByLine.clear();
          _lines.clear();
          _lineIndex = 0;
        }
        _mediaName = selectedFile.name;
        _mediaPath = path;
        _duration = controller!.value.duration;
        _position = Duration.zero;
        _isLoading = false;
      });
      _startPositionUpdates();
    } catch (error) {
      await controller?.dispose();
      if (!mounted) return;
      setState(() {
        _isLoading = false;
        _error = 'Could not open this media file: $error';
      });
    }
  }

  Future<void> _pickTranscript() async {
    PlatformFile? file;
    try {
      file = await FilePicker.pickFile(
        type: FileType.custom,
        initialDirectory: await _pickerInitialDirectory(),
        allowedExtensions: const ['srt'],
      );
    } catch (error) {
      _showError('Could not open the transcript picker: $error');
      return;
    }
    final selectedFile = file;
    if (selectedFile == null) return;
    if (selectedFile.path != null) {
      await _rememberPickerDirectory(selectedFile.path!);
    }

    if (_bookChapters.isNotEmpty) {
      await _attachBookTranscript(selectedFile);
      return;
    }

    try {
      final source = utf8.decode(await selectedFile.readAsBytes());
      await _loadTranscript(source);
    } catch (error) {
      _showError('Could not read the SRT file: $error');
    }
  }

  Future<Uri?> _chooseBookFolder() async {
    if (!Platform.isAndroid) {
      return FilePicker.pickDirectory(dialogTitle: 'Choose audiobook folder');
    }
    return FilePicker.pickDirectory(
      dialogTitle: 'Choose audiobook folder',
      androidOptions: const FilePickerAndroidOptions(
        safOptions: AndroidSAFOptions(
          grant: AndroidSAFGrant.lifetime,
          accessMode: AndroidSAFAccessMode.readOnly,
          persistGrant: true,
          copyToCache: false,
        ),
      ),
    );
  }

  Future<void> _pickBookFolder() async {
    try {
      final folderUri = await _chooseBookFolder();
      if (folderUri == null) return;

      String? folderPath;
      String? folderBookmark;
      if (Platform.isMacOS) {
        folderPath = folderUri.toFilePath();
        folderBookmark = await _screenAwakeChannel.invokeMethod<String>(
          'createBookFolderBookmark',
          {'path': folderPath},
        );
        await _rememberPickerDirectory(folderPath);
      }

      final chapters = pairBookFiles(
        await _listBookFolder(folderUri, folderPath: folderPath),
      );
      if (chapters.isEmpty) {
        _showError(
            'No supported audio or video files were found in this folder.');
        return;
      }

      await _saveBookProgress();
      await _disposePlayer();
      await _cleanupTemporaryTranscript();
      _temporaryTranscriptFile = null;
      final segments = folderUri.pathSegments
          .where((segment) => segment.isNotEmpty)
          .toList();
      setState(() {
        _bookFolderUri = folderUri.toString();
        _bookFolderPath = folderPath;
        _bookFolderBookmark = folderBookmark;
        _bookTitle =
            segments.isEmpty ? 'Audiobook' : Uri.decodeComponent(segments.last);
        _bookChapters
          ..clear()
          ..addAll(chapters);
        _bookChapterIndex = 0;
        _position = Duration.zero;
        _duration = Duration.zero;
        _mediaPath = null;
        _mediaName = null;
        _isLoading = true;
        _error = null;
        _transcriptionMessage = null;
      });
      _startBookAutosaveTimer();
      await _openBookChapter(0, saveCurrent: false);
    } catch (error) {
      _showError('Could not open this audiobook folder: $error');
    }
  }

  Future<List<BookFileEntry>> _listBookFolder(
    Uri folderUri, {
    String? folderPath,
  }) async {
    if (Platform.isAndroid) {
      final result = await _bookFilesChannel.invokeMethod<List<dynamic>>(
        'listDirectory',
        {'uri': folderUri.toString()},
      );
      return (result ?? const <dynamic>[])
          .whereType<Map<Object?, Object?>>()
          .where((item) => item['isDirectory'] != true)
          .map((item) => BookFileEntry(
                name: item['name'] as String,
                uri: Uri.parse(item['uri'] as String),
              ))
          .toList();
    }

    final path = folderPath ?? folderUri.toFilePath();
    final entities = await Directory(path).list(followLinks: false).toList();
    return entities
        .whereType<File>()
        .map((file) => BookFileEntry(
              name: file.uri.pathSegments.last,
              uri: file.uri,
            ))
        .toList();
  }

  Future<void> _openBookChapter(
    int index, {
    int resumePositionMs = 0,
    bool autoplay = false,
    bool saveCurrent = true,
  }) async {
    if (index < 0 || index >= _bookChapters.length) return;
    if (saveCurrent) await _saveBookProgress();
    await _disposePlayer();
    await _cleanupTemporaryTranscript();
    _temporaryTranscriptFile = null;

    final chapter = _bookChapters[index];
    final mediaUri = chapter.mediaUri;
    final mediaPath = Platform.isAndroid && mediaUri.scheme == 'content'
        ? mediaUri.toString()
        : mediaUri.toFilePath();
    setState(() {
      _isLoading = true;
      _error = null;
      _mediaPath = mediaPath;
      _mediaName = chapter.mediaName;
      _bookChapterIndex = index;
      _handledChapterEndIndex = null;
      _position = Duration.zero;
      _duration = Duration.zero;
      _cues.clear();
      _lines.clear();
      _wordCuesByLine.clear();
      _lineIndex = 0;
      _transcriptionMessage = null;
    });

    VideoPlayerController? controller;
    try {
      final playerOptions = VideoPlayerOptions(allowBackgroundPlayback: true);
      controller = Platform.isAndroid && mediaUri.scheme == 'content'
          ? VideoPlayerController.networkUrl(
              mediaUri,
              videoPlayerOptions: playerOptions,
            )
          : VideoPlayerController.file(
              File(mediaUri.toFilePath()),
              videoPlayerOptions: playerOptions,
            );
      await controller.initialize();
      await controller.setLooping(false);
      await controller.setPlaybackSpeed(_playbackSpeed);
      final target = Duration(
        milliseconds: resumePositionMs
            .clamp(0, controller.value.duration.inMilliseconds)
            .toInt(),
      );
      if (target > Duration.zero) await controller.seekTo(target);
      if (!mounted) {
        await controller.dispose();
        return;
      }
      setState(() {
        _player = controller;
        _duration = controller!.value.duration;
        _position = target;
        _isLoading = false;
      });

      final transcriptUri = chapter.transcriptUri;
      if (transcriptUri != null) {
        final source = Platform.isAndroid && transcriptUri.scheme == 'content'
            ? await _bookFilesChannel.invokeMethod<String>(
                'readText',
                {'uri': transcriptUri.toString()},
              )
            : await File(transcriptUri.toFilePath()).readAsString();
        if (source != null) await _loadTranscript(source);
      }
      _startPositionUpdates();
      if (autoplay) await controller.play();
      await _saveBookProgress();
    } catch (error) {
      await controller?.dispose();
      if (!mounted) return;
      setState(() {
        if (identical(_player, controller)) _player = null;
        _isLoading = false;
        _error = 'Could not open ${chapter.mediaName}: $error';
      });
    }
  }

  Future<File> _bookProgressFile() async {
    final support = await getApplicationSupportDirectory();
    return File(
        '${support.path}${Platform.pathSeparator}audiobook_progress.json');
  }

  Future<void> _saveBookProgress() async {
    if (_bookChapters.isEmpty || _bookFolderUri == null) return;
    try {
      final file = await _bookProgressFile();
      await file.parent.create(recursive: true);
      final playerPosition = _player?.value.position ?? _position;
      final payload = <String, Object?>{
        'folderUri': _bookFolderUri,
        'folderPath': _bookFolderPath,
        'folderBookmark': _bookFolderBookmark,
        'title': _bookTitle,
        'chapterIndex': _bookChapterIndex,
        'positionMs': playerPosition.inMilliseconds,
        'chapters': _bookChapters.map((chapter) => chapter.toJson()).toList(),
      };
      final temporary = File('${file.path}.tmp');
      await temporary.writeAsString(jsonEncode(payload), flush: true);
      await temporary.rename(file.path);
    } catch (error) {
      debugPrint('Could not save audiobook progress: $error');
    }
  }

  Future<void> _restoreBookProgress() async {
    try {
      final file = await _bookProgressFile();
      if (!await file.exists()) return;
      final data = jsonDecode(await file.readAsString());
      if (data is! Map<String, dynamic> || data['chapters'] is! List) return;
      final chapters = (data['chapters'] as List)
          .whereType<Map<String, dynamic>>()
          .map(BookChapter.fromJson)
          .toList();
      if (chapters.isEmpty) return;
      var folderPath = data['folderPath'] as String?;
      final bookmark = data['folderBookmark'] as String?;
      if (Platform.isMacOS && bookmark != null) {
        folderPath = await _screenAwakeChannel.invokeMethod<String>(
          'activateBookFolderBookmark',
          {'bookmark': bookmark},
        );
      }
      if (!mounted) return;
      setState(() {
        _bookFolderUri = data['folderUri'] as String?;
        _bookFolderPath = folderPath;
        _bookFolderBookmark = bookmark;
        _bookTitle = data['title'] as String? ?? 'Audiobook';
        _bookChapterIndex = (data['chapterIndex'] as int? ?? 0)
            .clamp(0, chapters.length - 1)
            .toInt();
        _bookChapters
          ..clear()
          ..addAll(chapters);
        _isLoading = true;
      });
      _startBookAutosaveTimer();
      await _openBookChapter(
        _bookChapterIndex,
        resumePositionMs: data['positionMs'] as int? ?? 0,
        autoplay: false,
        saveCurrent: false,
      );
    } catch (error) {
      if (mounted) {
        _showError(
            'Could not restore the audiobook. Reopen its folder to continue: $error');
      }
    }
  }

  void _startBookAutosaveTimer() {
    _bookAutosaveTimer?.cancel();
    _bookAutosaveTimer = Timer.periodic(
      const Duration(seconds: 5),
      (_) => unawaited(_saveBookProgress()),
    );
  }

  Future<void> _attachBookTranscript(PlatformFile selectedFile) async {
    try {
      final support = await getApplicationSupportDirectory();
      final transcriptDirectory = Directory(
        '${support.path}${Platform.pathSeparator}BookTranscripts',
      );
      await transcriptDirectory.create(recursive: true);
      final safeName =
          selectedFile.name.replaceAll(RegExp(r'[^A-Za-z0-9._-]'), '_');
      final chapter = _bookChapters[_bookChapterIndex];
      final safeChapter =
          chapter.title.replaceAll(RegExp(r'[^A-Za-z0-9._-]'), '_');
      final localFile = File('${transcriptDirectory.path}'
          '${Platform.pathSeparator}${safeChapter}__$safeName');
      await localFile.writeAsBytes(await selectedFile.readAsBytes(),
          flush: true);
      final updated = chapter.withTranscript(selectedFile.name, localFile.uri);
      setState(() => _bookChapters[_bookChapterIndex] = updated);
      await _loadTranscript(await localFile.readAsString());
      await _saveBookProgress();
    } catch (error) {
      _showError('Could not attach the transcript to this chapter: $error');
    }
  }

  Future<void> _handleBookChapterEnd() async {
    final player = _player;
    final index = _bookChapterIndex;
    if (player == null ||
        _isAdvancingChapter ||
        _handledChapterEndIndex == index) {
      return;
    }
    bool stillFinished() =>
        mounted &&
        identical(player, _player) &&
        index == _bookChapterIndex &&
        !_isScrubbingTimeline &&
        !_seekingPassage &&
        player.value.isCompleted &&
        !player.value.isPlaying &&
        player.value.position >= player.value.duration;

    _isAdvancingChapter = true;
    try {
      // Keep the finished player attached while the last audio drains.
      await Future<void>.delayed(const Duration(milliseconds: 350));
      if (!mounted ||
          !stillFinished() ||
          ModalRoute.of(context)?.isCurrent != true ||
          WidgetsBinding.instance.lifecycleState != AppLifecycleState.resumed) {
        return;
      }
      _handledChapterEndIndex = index;
      unawaited(_saveBookProgress());
      if (index + 1 >= _bookChapters.length) return;
      final proceed =
          await confirmNextChapter(context, _bookChapters[index + 1].title);
      if (proceed && stillFinished()) {
        await _openBookChapter(index + 1, autoplay: true, saveCurrent: false);
      }
    } finally {
      _isAdvancingChapter = false;
    }
  }

  Future<void> _loadTranscript(String source) async {
    await _wordDataReady;
    final parsed = parseSrt(source);
    if (parsed.isEmpty) {
      _showError('No subtitle cues were found in that SRT file.');
      return;
    }
    final timedCues = <TranscriptCue>[];
    final grouped = <TranscriptLine>[];
    var lineIndex = -1;
    var previousCueText = '';
    for (final cue in parsed) {
      if (lineIndex < 0 || !_continuesSameLine(previousCueText, cue.text)) {
        lineIndex++;
        grouped.add(TranscriptLine(index: lineIndex, text: cue.text));
      } else {
        // Word-highlight SRTs repeat the whole sentence while moving the
        // highlight. Keep the latest version as the display text.
        grouped[lineIndex] = TranscriptLine(index: lineIndex, text: cue.text);
      }
      previousCueText = cue.text;
      timedCues.add(
        TranscriptCue(
          startMs: cue.startMs,
          endMs: cue.endMs,
          text: cue.text,
          wordIndex: cue.wordIndex,
          lineIndex: lineIndex,
        ),
      );
    }
    final corrections = _wordCorrectionsByDocument[_currentDocumentKey];
    if (corrections != null) {
      for (var lineIndex = 0; lineIndex < grouped.length; lineIndex++) {
        final tokens = RegExp(r'\S+|\s+')
            .allMatches(grouped[lineIndex].text)
            .map((match) => match.group(0)!)
            .toList();
        var wordIndex = 0;
        for (var tokenIndex = 0; tokenIndex < tokens.length; tokenIndex++) {
          if (tokens[tokenIndex].trim().isEmpty) continue;
          final correction = corrections['$lineIndex:$wordIndex'];
          if (correction != null) tokens[tokenIndex] = correction;
          wordIndex++;
        }
        grouped[lineIndex] = TranscriptLine(
          index: lineIndex,
          text: tokens.join(),
        );
      }
    }
    final wordCuesByLine = <int, Map<int, TranscriptCue>>{};
    for (final cue in timedCues) {
      final wordIndex = cue.wordIndex;
      if (wordIndex == null) continue;
      (wordCuesByLine[cue.lineIndex] ??= <int, TranscriptCue>{})[wordIndex] =
          cue;
    }
    setState(() {
      _cues
        ..clear()
        ..addAll(timedCues);
      _lines
        ..clear()
        ..addAll(grouped);
      _wordCuesByLine
        ..clear()
        ..addAll(wordCuesByLine);
      _focusWord = null;
      _lineIndex = 0;
      _error = null;
    });
    if (_positionTimer?.isActive == true) _startPositionUpdates();
    _syncToPosition(_position);
    _scrollToActiveLine();
  }

  Future<void> _generateTranscript() async {
    final mediaPath = _mediaPath;
    if (!Platform.isMacOS || mediaPath == null || _isTranscribing) return;
    setState(() {
      _isTranscribing = true;
      _transcriptionMessage = 'Starting Whisper…';
      _error = null;
    });
    try {
      await _cleanupTemporaryTranscript();
      _temporaryTranscriptFile = null;
      final helperExecutable = _bundledWhisperHelperPath;
      if (!await File(helperExecutable).exists()) {
        throw FileSystemException(
          'The bundled Whisper helper is missing. Build it with '
          'tool/build_whisper_helper.sh, then rebuild the macOS app.',
          helperExecutable,
        );
      }
      final modelDirectory = await _whisperModelDirectory();
      final result = await _transcriber.transcribe(
        helperExecutable: helperExecutable,
        mediaPath: mediaPath,
        modelDirectory: modelDirectory,
        settings: TranscriptionSettings(
          model: _model,
          language: _language.trim(),
          highlightColor: _highlightColor,
          maxWordsPerLine: _maxWordsPerLine,
        ),
        onOutput: (line) {
          if (mounted && line.trim().isNotEmpty) {
            setState(() => _transcriptionMessage = line.trim());
          }
        },
      );
      if (!mounted) {
        if (result != null && await result.parent.exists()) {
          await result.parent.delete(recursive: true);
        }
        return;
      }
      if (result == null) {
        setState(() => _transcriptionMessage = null);
        return;
      }
      _temporaryTranscriptFile = result;
      final source = await result.readAsString();
      if (_bookChapters.isNotEmpty) {
        final support = await getApplicationSupportDirectory();
        final directory = Directory(
          '${support.path}${Platform.pathSeparator}BookTranscripts',
        );
        await directory.create(recursive: true);
        final mediaStem = _bookChapters[_bookChapterIndex].title;
        final savedTranscript = File(
          '${directory.path}${Platform.pathSeparator}${mediaStem}_color.srt',
        );
        await savedTranscript.writeAsString(source, flush: true);
        final currentChapter = _bookChapters[_bookChapterIndex];
        _bookChapters[_bookChapterIndex] = currentChapter.withTranscript(
          savedTranscript.uri.pathSegments.last,
          savedTranscript.uri,
        );
        await _saveBookProgress();
      }
      final mediaName = _mediaName ?? 'transcript';
      final dot = mediaName.lastIndexOf('.');
      final stem = dot > 0 ? mediaName.substring(0, dot) : mediaName;
      final outputName = '${stem}_color.srt';
      var saveMessage = 'Generated transcript was not saved; it is temporary.';
      try {
        setState(() => _transcriptionMessage =
            'Choose where to save the generated transcript.');
        final savedUri = await FilePicker.saveFile(
          fileName: outputName,
          bytes: Uint8List.fromList(utf8.encode(source)),
          mimeType: 'application/x-subrip',
          dialogTitle: 'Save generated transcript',
          initialDirectory: _parentDirectory(mediaPath),
        );
        if (savedUri != null) {
          saveMessage = 'Saved transcript to ${savedUri.path}';
          await _cleanupTemporaryTranscript();
          _temporaryTranscriptFile = null;
        }
      } catch (saveError) {
        saveMessage = 'Transcript generated, but could not save it: $saveError';
      }
      if (!mounted) return;
      await _loadTranscript(source);
      setState(() => _transcriptionMessage = saveMessage);
    } catch (error) {
      _showError(_transcriptionErrorMessage(error));
    } finally {
      if (mounted) setState(() => _isTranscribing = false);
    }
  }

  Future<void> _cancelTranscription() async {
    await _transcriber.cancel();
    if (mounted) {
      setState(() {
        _isTranscribing = false;
        _transcriptionMessage = null;
      });
    }
  }

  Future<void> _saveTemporaryTranscript() async {
    final temporaryTranscript = _temporaryTranscriptFile;
    if (temporaryTranscript == null) return;
    try {
      final savedUri = await FilePicker.saveFile(
        fileName: temporaryTranscript.uri.pathSegments.last,
        bytes: await temporaryTranscript.readAsBytes(),
        mimeType: 'application/x-subrip',
        dialogTitle: 'Save generated transcript',
      );
      if (savedUri == null) return;

      final savedPath = savedUri.toFilePath();
      await _rememberPickerDirectory(savedPath);
      await _cleanupTemporaryTranscript();
      if (!mounted) return;
      setState(() {
        _temporaryTranscriptFile = null;
        _transcriptionMessage = 'Saved transcript to $savedPath';
      });
    } catch (error) {
      if (mounted) {
        setState(() =>
            _transcriptionMessage = 'Could not save the transcript: $error');
      }
    }
  }

  String get _bundledWhisperHelperPath {
    final executableDirectory = File(Platform.resolvedExecutable).parent;
    return '${executableDirectory.path}${Platform.pathSeparator}WhisperRuntime'
        '${Platform.pathSeparator}whisper_helper${Platform.pathSeparator}whisper_helper';
  }

  Future<String> _whisperModelDirectory() async {
    final supportDirectory = await getApplicationSupportDirectory();
    final modelDirectory = Directory(
      '${supportDirectory.path}${Platform.pathSeparator}WhisperModels',
    );
    await modelDirectory.create(recursive: true);
    return modelDirectory.path;
  }

  Future<File> _pickerDirectoryPreferenceFile() async {
    final supportDirectory = await getApplicationSupportDirectory();
    return File(
      '${supportDirectory.path}${Platform.pathSeparator}last_picker_directory.txt',
    );
  }

  Future<void> _restoreLastPickerDirectory() async {
    try {
      final preferenceFile = await _pickerDirectoryPreferenceFile();
      if (!await preferenceFile.exists()) return;
      final path = (await preferenceFile.readAsString()).trim();
      if (path.isNotEmpty && await Directory(path).exists() && mounted) {
        setState(() => _lastPickerDirectory = path);
      }
    } catch (_) {
      // Remembering the last folder is a convenience; picker use should work
      // even if the preference file cannot be read.
    }
  }

  Future<String?> _pickerInitialDirectory() async {
    final directory = _lastPickerDirectory;
    if (directory != null) return directory;
    return _mediaPath == null ? null : _parentDirectory(_mediaPath!);
  }

  Future<void> _rememberPickerDirectory(String filePath) async {
    final directory = File(filePath).parent.path;
    _lastPickerDirectory = directory;
    try {
      final preferenceFile = await _pickerDirectoryPreferenceFile();
      await preferenceFile.writeAsString(directory, flush: true);
    } catch (_) {
      // The selected file remains usable even if persisting its folder fails.
    }
  }

  Future<File> _readerColorsPreferenceFile() async {
    final supportDirectory = await getApplicationSupportDirectory();
    return File(
      '${supportDirectory.path}${Platform.pathSeparator}reader_colors.json',
    );
  }

  Future<File> _wordDataFile() async {
    final supportDirectory = await getApplicationSupportDirectory();
    return File(
      '${supportDirectory.path}${Platform.pathSeparator}reader_words.json',
    );
  }

  String get _currentDocumentKey {
    if (_bookChapters.isNotEmpty && _bookChapterIndex < _bookChapters.length) {
      final chapter = _bookChapters[_bookChapterIndex];
      final bookKey = _bookFolderUri?.toString() ??
          _bookFolderPath ??
          _bookTitle ??
          'audiobook';
      return 'book:$bookKey:${chapter.mediaName}';
    }
    return 'media:${_mediaName ?? _mediaPath ?? 'untitled'}';
  }

  Future<void> _restoreWordData() async {
    try {
      final file = await _wordDataFile();
      if (!await file.exists()) return;
      final decoded = jsonDecode(await file.readAsString());
      if (decoded is! Map<String, dynamic>) return;
      final corrections = decoded['corrections'];
      if (corrections is Map) {
        for (final entry in corrections.entries) {
          if (entry.key is! String || entry.value is! Map) continue;
          _wordCorrectionsByDocument[entry.key as String] = {
            for (final correction in (entry.value as Map).entries)
              if (correction.key is String && correction.value is String)
                correction.key as String: correction.value as String,
          };
        }
      }
      final bookmarks = decoded['bookmarks'];
      if (bookmarks is List) {
        _wordBookmarks
          ..clear()
          ..addAll(bookmarks.whereType<Map>().map(WordBookmark.fromJson));
      }
    } catch (error) {
      debugPrint('Could not restore word notes: $error');
    }
  }

  Future<bool> _wordWrite = Future.value(true);

  Future<bool> _saveWordData({List<WordBookmark>? bookmarks}) {
    // Corrections and bookmarks share the same file and temporary path.
    return _wordWrite = _wordWrite.then((_) => _writeWordData(bookmarks));
  }

  Future<bool> _writeWordData(List<WordBookmark>? bookmarks) async {
    try {
      final file = await _wordDataFile();
      final temporary = File('${file.path}.tmp');
      await temporary.writeAsString(
        jsonEncode({
          'corrections': _wordCorrectionsByDocument,
          'bookmarks': (bookmarks ?? _wordBookmarks)
              .map((bookmark) => bookmark.toJson())
              .toList(),
        }),
        flush: true,
      );
      await temporary.rename(file.path);
      return true;
    } catch (error) {
      debugPrint('Could not save word notes: $error');
      if (mounted && bookmarks == null) {
        _showError(
            'Could not save this change. Check available storage and try again.');
      }
      return false;
    }
  }

  Future<void> _restoreReaderColors() async {
    try {
      final preferenceFile = await _readerColorsPreferenceFile();
      if (!await preferenceFile.exists()) return;
      final preferences = jsonDecode(await preferenceFile.readAsString());
      if (preferences is! Map<String, dynamic>) return;
      final background = preferences['background'];
      final previous = preferences['previous'];
      final current = preferences['current'];
      final future = preferences['future'];
      final highlight = preferences['highlight'];
      final syncOffset = preferences['syncOffsetMs'];
      final keepReadHighlighted = preferences['keepReadLinesHighlighted'];
      final currentLineFontSize = preferences['currentLineFontSize'];
      final matchTranscriptLineSizes = preferences['matchTranscriptLineSizes'];
      final justifyText = preferences['justifyText'];
      final hideSpokenWords = preferences['hideSpokenWords'];
      final keepAudioPlayingInBackground =
          preferences['keepAudioPlayingInBackground'];
      if (!mounted) return;
      setState(() {
        if (background is String && _validateColorHex(background) == null) {
          _backgroundColor = background.trim().toUpperCase();
        }
        if (previous is String && _validateColorHex(previous) == null) {
          _previousLineColor = previous.trim().toUpperCase();
        }
        if (current is String && _validateColorHex(current) == null) {
          _currentLineColor = current.trim().toUpperCase();
        }
        if (future is String && _validateColorHex(future) == null) {
          _futureLineColor = future.trim().toUpperCase();
        }
        if (highlight is String && _validateColorHex(highlight) == null) {
          _highlightColor = highlight.trim().toUpperCase();
        }
        if (syncOffset is int) {
          _transcriptSyncOffsetMs = syncOffset.clamp(-10000, 10000);
        }
        if (keepReadHighlighted is bool) {
          _keepReadLinesHighlighted = keepReadHighlighted;
        }
        if (currentLineFontSize is num) {
          _currentLineFontSize =
              currentLineFontSize.toDouble().clamp(20, 48).toDouble();
        }
        if (justifyText is bool) _justifyText = justifyText;
        if (matchTranscriptLineSizes is bool) {
          _matchTranscriptLineSizes = matchTranscriptLineSizes;
        }
        if (hideSpokenWords is bool) _hideSpokenWords = hideSpokenWords;
        if (keepAudioPlayingInBackground is bool) {
          _keepAudioPlayingInBackground = keepAudioPlayingInBackground;
        }
      });
    } catch (_) {
      // Invalid preferences should leave the readable default palette intact.
    }
  }

  Future<void> _saveReaderColors() async {
    try {
      final preferenceFile = await _readerColorsPreferenceFile();
      await preferenceFile.writeAsString(
        jsonEncode({
          'background': _backgroundColor,
          'previous': _previousLineColor,
          'current': _currentLineColor,
          'future': _futureLineColor,
          'highlight': _highlightColor,
          'syncOffsetMs': _transcriptSyncOffsetMs,
          'keepReadLinesHighlighted': _keepReadLinesHighlighted,
          'currentLineFontSize': _currentLineFontSize,
          'matchTranscriptLineSizes': _matchTranscriptLineSizes,
          'justifyText': _justifyText,
          'hideSpokenWords': _hideSpokenWords,
          'keepAudioPlayingInBackground': _keepAudioPlayingInBackground,
        }),
        flush: true,
      );
    } catch (_) {
      _showError(
          'Reading settings apply for this session only. Could not save them to storage.');
    }
  }

  Future<void> _openReaderSettings() async {
    final originalSyncOffsetMs = _transcriptSyncOffsetMs;
    final settings = await showDialog<_ReaderSettings>(
      context: context,
      barrierColor: Colors.transparent,
      builder: (dialogContext) {
        var model = _model;
        var language = _language;
        var highlightColor = _highlightColor;
        var maxWordsPerLine = _maxWordsPerLine;
        var backgroundColor = _backgroundColor;
        var previousLineColor = _previousLineColor;
        var currentLineColor = _currentLineColor;
        var futureLineColor = _futureLineColor;
        var syncOffsetMs = _transcriptSyncOffsetMs;
        var keepReadLinesHighlighted = _keepReadLinesHighlighted;
        var currentLineFontSize = _currentLineFontSize;
        var matchTranscriptLineSizes = _matchTranscriptLineSizes;
        var justifyText = _justifyText;
        var hideSpokenWords = _hideSpokenWords;
        var keepAudioPlayingInBackground = _keepAudioPlayingInBackground;
        var previewMode = false;
        final formKey = GlobalKey<FormState>();
        final isMacOS = Platform.isMacOS;
        return StatefulBuilder(
          builder: (context, setDialogState) => previewMode
              ? Align(
                  alignment: Alignment.topCenter,
                  child: SafeArea(
                    child: Material(
                      elevation: 12,
                      color: Theme.of(context).colorScheme.surface,
                      borderRadius: BorderRadius.circular(20),
                      child: ConstrainedBox(
                        constraints: BoxConstraints(
                          maxWidth: MediaQuery.sizeOf(context).width - 24,
                        ),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 6,
                          ),
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Row(
                                children: [
                                  IconButton(
                                    tooltip: 'Restore reading settings',
                                    onPressed: () => setDialogState(
                                      () => previewMode = false,
                                    ),
                                    icon: const Icon(Icons.tune),
                                  ),
                                  Expanded(
                                    child: CompactTimingControl(
                                      offsetMs: syncOffsetMs,
                                      onChanged: (offset) {
                                        setDialogState(
                                            () => syncOffsetMs = offset);
                                        _previewTranscriptSyncOffset(offset);
                                      },
                                    ),
                                  ),
                                ],
                              ),
                              Row(
                                children: [
                                  Text(_formatSyncOffset(syncOffsetMs)),
                                  const SizedBox(width: 8),
                                  Expanded(
                                    child: Text(
                                      _syncPreviewLabel(syncOffsetMs),
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style:
                                          Theme.of(context).textTheme.bodySmall,
                                    ),
                                  ),
                                  IconButton(
                                    tooltip: 'Cancel settings',
                                    onPressed: () =>
                                        Navigator.pop(dialogContext),
                                    icon: const Icon(Icons.close),
                                  ),
                                  IconButton.filledTonal(
                                    tooltip: 'Save settings',
                                    onPressed: () => Navigator.pop(
                                      dialogContext,
                                      _ReaderSettings(
                                        model: model,
                                        language: language,
                                        highlightColor: highlightColor,
                                        maxWordsPerLine: maxWordsPerLine,
                                        backgroundColor: backgroundColor,
                                        previousLineColor: previousLineColor,
                                        currentLineColor: currentLineColor,
                                        futureLineColor: futureLineColor,
                                        transcriptSyncOffsetMs: syncOffsetMs,
                                        keepReadLinesHighlighted:
                                            keepReadLinesHighlighted,
                                        currentLineFontSize:
                                            currentLineFontSize,
                                        matchTranscriptLineSizes:
                                            matchTranscriptLineSizes,
                                        justifyText: justifyText,
                                        hideSpokenWords: hideSpokenWords,
                                        keepAudioPlayingInBackground:
                                            keepAudioPlayingInBackground,
                                      ),
                                    ),
                                    icon: const Icon(Icons.check),
                                  ),
                                ],
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                )
              : AlertDialog(
                  title: Row(
                    children: [
                      Expanded(
                        child: Text(
                            isMacOS ? 'Reading settings' : 'Reading colors'),
                      ),
                      IconButton(
                        tooltip: 'Minimize settings to preview transcript',
                        onPressed: () =>
                            setDialogState(() => previewMode = true),
                        icon: const Icon(Icons.circle_outlined),
                      ),
                    ],
                  ),
                  content: SizedBox(
                    width: MediaQuery.sizeOf(context).width < 500
                        ? MediaQuery.sizeOf(context).width - 64
                        : 420,
                    child: Form(
                      key: formKey,
                      child: SingleChildScrollView(
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            if (isMacOS) ...[
                              const Text(
                                'Transcription runs with the helper bundled in this app. '
                                'Model weights download on first use and are stored in the '
                                'app’s Application Support folder.',
                              ),
                              const SizedBox(height: 14),
                              DropdownButtonFormField<String>(
                                initialValue: model,
                                decoration: const InputDecoration(
                                    labelText: 'Whisper model'),
                                items: const [
                                  'tiny',
                                  'base',
                                  'small',
                                  'medium',
                                  'large'
                                ]
                                    .map((value) => DropdownMenuItem(
                                          value: value,
                                          child: Text(value),
                                        ))
                                    .toList(),
                                onChanged: (value) {
                                  if (value != null) {
                                    setDialogState(() => model = value);
                                  }
                                },
                              ),
                              TextFormField(
                                initialValue: language,
                                decoration: const InputDecoration(
                                  labelText: 'Language',
                                  helperText:
                                      'Use a code such as en, or enter auto for detection.',
                                ),
                                onChanged: (value) => language = value,
                              ),
                              DropdownButtonFormField<int>(
                                initialValue: maxWordsPerLine,
                                decoration: const InputDecoration(
                                    labelText: 'Maximum words per line'),
                                items: List.generate(12, (index) => index + 1)
                                    .map((value) => DropdownMenuItem(
                                          value: value,
                                          child: Text('$value words'),
                                        ))
                                    .toList(),
                                onChanged: (value) {
                                  if (value != null) {
                                    setDialogState(
                                        () => maxWordsPerLine = value);
                                  }
                                },
                              ),
                            ],
                            Text(
                              'Highlight timing  ${_formatSyncOffset(syncOffsetMs)}',
                              style: Theme.of(context).textTheme.titleSmall,
                            ),
                            Slider(
                              min: -10000,
                              max: 10000,
                              divisions: 200,
                              value: syncOffsetMs.toDouble(),
                              label: _formatSyncOffset(syncOffsetMs),
                              onChanged: (value) {
                                final offset = value.round();
                                setDialogState(() => syncOffsetMs = offset);
                                _previewTranscriptSyncOffset(offset);
                              },
                            ),
                            Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                const Text('−10,000 ms'),
                                TextButton(
                                  onPressed: () {
                                    setDialogState(() => syncOffsetMs = 0);
                                    _previewTranscriptSyncOffset(0);
                                  },
                                  child: const Text('Reset'),
                                ),
                                const Text('+10,000 ms'),
                              ],
                            ),
                            Row(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                IconButton(
                                  tooltip: 'Delay highlight by 5 ms',
                                  onPressed: syncOffsetMs <= -10000
                                      ? null
                                      : () {
                                          final offset = (syncOffsetMs - 5)
                                              .clamp(-10000, 10000);
                                          setDialogState(
                                              () => syncOffsetMs = offset);
                                          _previewTranscriptSyncOffset(offset);
                                        },
                                  icon: const Icon(Icons.remove),
                                ),
                                Text(_formatSyncOffset(syncOffsetMs)),
                                IconButton(
                                  tooltip: 'Advance highlight by 5 ms',
                                  onPressed: syncOffsetMs >= 10000
                                      ? null
                                      : () {
                                          final offset = (syncOffsetMs + 5)
                                              .clamp(-10000, 10000);
                                          setDialogState(
                                              () => syncOffsetMs = offset);
                                          _previewTranscriptSyncOffset(offset);
                                        },
                                  icon: const Icon(Icons.add),
                                ),
                              ],
                            ),
                            const Padding(
                              padding: EdgeInsets.only(bottom: 8),
                              child: Text(
                                'Increase if speech leads the highlight; decrease if the highlight leads.',
                              ),
                            ),
                            Builder(
                              builder: (context) {
                                return Text(
                                  _syncPreviewLabel(syncOffsetMs),
                                  maxLines: 2,
                                  overflow: TextOverflow.ellipsis,
                                  style: Theme.of(context).textTheme.bodySmall,
                                );
                              },
                            ),
                            const Divider(height: 24),
                            Text(
                              'Text size  ${currentLineFontSize.round()}',
                              style: Theme.of(context).textTheme.titleSmall,
                            ),
                            const Text(
                              'Sets the spoken line size; other lines scale with it.',
                              style: TextStyle(fontSize: 12),
                            ),
                            Slider(
                              min: 20,
                              max: 48,
                              divisions: 28,
                              value: currentLineFontSize,
                              label: currentLineFontSize.round().toString(),
                              onChanged: (value) => setDialogState(
                                () => currentLineFontSize = value,
                              ),
                            ),
                            SwitchListTile(
                              contentPadding: EdgeInsets.zero,
                              title: const Text(
                                  'Match current and future line sizes'),
                              value: matchTranscriptLineSizes,
                              onChanged: (value) => setDialogState(
                                () => matchTranscriptLineSizes = value,
                              ),
                            ),
                            SwitchListTile(
                              contentPadding: EdgeInsets.zero,
                              title: const Text('Justify wrapped lines'),
                              subtitle: const Text(
                                  'Space words to fill the width except on the last line.'),
                              value: justifyText,
                              onChanged: (value) =>
                                  setDialogState(() => justifyText = value),
                            ),
                            SwitchListTile(
                              contentPadding: EdgeInsets.zero,
                              title: const Text(
                                  'Keep audio playing in the background'),
                              subtitle: const Text(
                                'When off, playback pauses while the app is backgrounded and resumes when you return.',
                              ),
                              value: keepAudioPlayingInBackground,
                              onChanged: (value) => setDialogState(
                                () => keepAudioPlayingInBackground = value,
                              ),
                            ),
                            SwitchListTile(
                              contentPadding: EdgeInsets.zero,
                              title: const Text('Remove spoken-word coloring'),
                              subtitle: const Text(
                                  'Keep completed words in the current-line color.'),
                              value: hideSpokenWords,
                              onChanged: (value) => setDialogState(
                                () => hideSpokenWords = value,
                              ),
                            ),
                            SwitchListTile(
                              contentPadding: EdgeInsets.zero,
                              title: const Text(
                                'Keep read lines in spoken-word color',
                              ),
                              subtitle: const Text(
                                'Color completed lines; the active word is controlled above.',
                              ),
                              value: keepReadLinesHighlighted,
                              onChanged: (value) => setDialogState(
                                () => keepReadLinesHighlighted = value,
                              ),
                            ),
                            const Divider(height: 24),
                            _colorSettingField(
                              context: context,
                              key: const ValueKey('background-color'),
                              label: 'Background color',
                              value: backgroundColor,
                              onChanged: (value) =>
                                  setDialogState(() => backgroundColor = value),
                            ),
                            _colorSettingField(
                              context: context,
                              key: const ValueKey('previous-line-color'),
                              label: 'Previous lines',
                              value: previousLineColor,
                              onChanged: (value) => setDialogState(
                                  () => previousLineColor = value),
                            ),
                            _colorSettingField(
                              context: context,
                              key: const ValueKey('current-line-color'),
                              label: 'Current line',
                              value: currentLineColor,
                              onChanged: (value) => setDialogState(
                                  () => currentLineColor = value),
                            ),
                            _colorSettingField(
                              context: context,
                              key: const ValueKey('future-line-color'),
                              label: 'Future lines',
                              value: futureLineColor,
                              onChanged: (value) =>
                                  setDialogState(() => futureLineColor = value),
                            ),
                            _colorSettingField(
                              context: context,
                              key: const ValueKey('word-highlight-color'),
                              label: isMacOS
                                  ? 'Spoken word / SRT highlight'
                                  : 'Spoken word',
                              value: highlightColor,
                              onChanged: (value) =>
                                  setDialogState(() => highlightColor = value),
                            ),
                            const SizedBox(height: 12),
                            _buildColorPreview(
                              backgroundColor: backgroundColor,
                              previousLineColor: previousLineColor,
                              currentLineColor: currentLineColor,
                              futureLineColor: futureLineColor,
                              highlightColor: highlightColor,
                              currentLineFontSize: currentLineFontSize,
                              matchTranscriptLineSizes:
                                  matchTranscriptLineSizes,
                              keepReadLinesHighlighted:
                                  keepReadLinesHighlighted,
                              justifyText: justifyText,
                              hideSpokenWords: hideSpokenWords,
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                  actions: [
                    TextButton(
                      onPressed: () => Navigator.pop(dialogContext),
                      child: const Text('Cancel'),
                    ),
                    FilledButton(
                      onPressed: () {
                        Navigator.pop(
                          dialogContext,
                          _ReaderSettings(
                            model: model,
                            language: language,
                            highlightColor: highlightColor,
                            maxWordsPerLine: maxWordsPerLine,
                            backgroundColor: backgroundColor,
                            previousLineColor: previousLineColor,
                            currentLineColor: currentLineColor,
                            futureLineColor: futureLineColor,
                            transcriptSyncOffsetMs: syncOffsetMs,
                            keepReadLinesHighlighted: keepReadLinesHighlighted,
                            currentLineFontSize: currentLineFontSize,
                            matchTranscriptLineSizes: matchTranscriptLineSizes,
                            justifyText: justifyText,
                            hideSpokenWords: hideSpokenWords,
                            keepAudioPlayingInBackground:
                                keepAudioPlayingInBackground,
                          ),
                        );
                      },
                      child: const Text('Save settings'),
                    ),
                  ],
                ),
        );
      },
    );
    if (!mounted) return;
    if (settings == null) {
      setState(() {
        _transcriptSyncOffsetMs = originalSyncOffsetMs;
        _syncToPosition(_position);
      });
      _scrollToActiveLine();
      return;
    }
    setState(() {
      _model = settings.model;
      _language = settings.language;
      _highlightColor = settings.highlightColor;
      _maxWordsPerLine = settings.maxWordsPerLine;
      _backgroundColor = settings.backgroundColor;
      _previousLineColor = settings.previousLineColor;
      _currentLineColor = settings.currentLineColor;
      _futureLineColor = settings.futureLineColor;
      _transcriptSyncOffsetMs = settings.transcriptSyncOffsetMs;
      _keepReadLinesHighlighted = settings.keepReadLinesHighlighted;
      _currentLineFontSize = settings.currentLineFontSize;
      _matchTranscriptLineSizes = settings.matchTranscriptLineSizes;
      _justifyText = settings.justifyText;
      _hideSpokenWords = settings.hideSpokenWords;
      _keepAudioPlayingInBackground = settings.keepAudioPlayingInBackground;
      _syncToPosition(_position);
    });
    _scrollToActiveLine();
    unawaited(_saveReaderColors());
  }

  void _previewTranscriptSyncOffset(int offsetMs) {
    if (!mounted) return;
    setState(() {
      _transcriptSyncOffsetMs = offsetMs.clamp(-10000, 10000);
      _syncToPosition(_position);
    });
    _scrollToActiveLine();
  }

  String _syncPreviewLabel(int offsetMs) {
    final cue = _cueAtMilliseconds(_position.inMilliseconds + offsetMs);
    if (cue == null || cue.lineIndex >= _lines.length) {
      return 'No transcript cue at this playback position';
    }
    final line = _lines[cue.lineIndex].text;
    final words = RegExp(r'\S+').allMatches(line).toList();
    final word = cue.wordIndex != null && cue.wordIndex! < words.length
        ? words[cue.wordIndex!].group(0)
        : cue.text;
    return 'Preview: $word · line ${cue.lineIndex + 1}';
  }

  Widget _colorSettingField({
    required BuildContext context,
    required Key key,
    required String label,
    required String value,
    required ValueChanged<String> onChanged,
  }) =>
      Padding(
        padding: const EdgeInsets.only(bottom: 8),
        child: Row(
          children: [
            Expanded(child: Text(label)),
            const SizedBox(width: 8),
            InkWell(
              key: key,
              borderRadius: BorderRadius.circular(22),
              onTap: () => showColorPalette(context, value, onChanged),
              child: Container(
                width: 42,
                height: 42,
                decoration: BoxDecoration(
                  color: _colorFromHex(value),
                  shape: BoxShape.circle,
                  border: Border.all(color: Colors.white70, width: 2),
                ),
                child: Icon(Icons.palette_outlined,
                    size: 20,
                    color: ThemeData.estimateBrightnessForColor(
                                _colorFromHex(value)) ==
                            Brightness.dark
                        ? Colors.white
                        : Colors.black),
              ),
            ),
          ],
        ),
      );

  Widget _buildColorPreview({
    required String backgroundColor,
    required String previousLineColor,
    required String currentLineColor,
    required String futureLineColor,
    required String highlightColor,
    required double currentLineFontSize,
    required bool matchTranscriptLineSizes,
    required bool justifyText,
    required bool keepReadLinesHighlighted,
    required bool hideSpokenWords,
  }) {
    Color previewColor(String value, Color fallback) =>
        _validateColorHex(value) == null ? _colorFromHex(value) : fallback;

    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: previewColor(backgroundColor, const Color(0xFFB94F00)),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Previous line',
            style: TextStyle(
              fontSize: currentLineFontSize *
                  (matchTranscriptLineSizes ? 1 : 25 / 31),
              color: previewColor(
                keepReadLinesHighlighted ? highlightColor : previousLineColor,
                Colors.grey,
              ),
            ),
          ),
          const SizedBox(height: 4),
          RichText(
            textAlign: justifyText ? TextAlign.justify : TextAlign.start,
            text: TextSpan(
              style: TextStyle(
                fontSize: currentLineFontSize,
                color: previewColor(currentLineColor, Colors.white),
              ),
              children: [
                TextSpan(
                  text: 'Read words with ',
                  style: TextStyle(
                    color: previewColor(
                      hideSpokenWords ? currentLineColor : highlightColor,
                      Colors.white,
                    ),
                  ),
                ),
                TextSpan(
                  text: 'spoken word',
                  style: TextStyle(
                    fontSize: currentLineFontSize,
                    color: previewColor(
                      hideSpokenWords ? currentLineColor : highlightColor,
                      Colors.greenAccent,
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 4),
          Text(
            'Future line',
            style: TextStyle(
              fontSize: currentLineFontSize *
                  (matchTranscriptLineSizes ? 1 : 25 / 31),
              color: previewColor(futureLineColor, Colors.black),
            ),
          ),
        ],
      ),
    );
  }

  void _startPositionUpdates() {
    _positionTimer?.cancel();
    // Sample at roughly one frame for timed text. Native positions already
    // include playback speed, so scaling them again would introduce drift.
    final interval = Duration(milliseconds: _cues.isEmpty ? 50 : 16);
    _positionTimer = Timer.periodic(interval, (_) {
      unawaited(_refreshPosition());
    });
  }

  Future<void> _refreshPosition({bool force = false}) async {
    final player = _player;
    if (!mounted ||
        player == null ||
        _backgroundTransitionHandled ||
        _isScrubbingTimeline ||
        _seekingPassage) {
      return;
    }
    final value = player.value;
    if (!force && !value.isPlaying && !value.isCompleted) return;
    if (!force &&
        value.isCompleted &&
        _position >= value.duration &&
        (_bookChapters.isEmpty ||
            _handledChapterEndIndex == _bookChapterIndex)) {
      return;
    }

    // The controller caches the requested time immediately on seek. Read the
    // platform clock directly and discard replies from before the latest seek.
    Duration? actual;
    try {
      actual = await _positionReads.read(() => player.position);
    } catch (error) {
      debugPrint('Could not read playback position: $error');
      return;
    }
    if (actual == null ||
        !mounted ||
        player != _player ||
        _backgroundTransitionHandled ||
        _isScrubbingTimeline ||
        _seekingPassage) {
      return;
    }
    final current = player.value;
    // At EOF the native position can stop just short of the last frame.
    final finished = current.isCompleted &&
        !current.isPlaying &&
        current.position >= current.duration &&
        (actual - current.duration).abs() <= const Duration(milliseconds: 100);
    final next =
        finished || actual > current.duration ? current.duration : actual;
    if (_bookChapters.isNotEmpty) {
      if (current.isCompleted &&
          !current.isPlaying &&
          next >= current.duration) {
        unawaited(_handleBookChapterEnd());
      } else if (next < current.duration) {
        _handledChapterEndIndex = null;
      }
    }
    if (force || next != _position) {
      final previousLine = _lineIndex;
      final previousCue = _activeCue;
      final previousFocus = _focusWord;
      // Keep the clock current without rebuilding every word on every poll.
      final redrawTimeline =
          _position.inMilliseconds ~/ 100 != next.inMilliseconds ~/ 100;
      _position = next;
      _duration = current.duration;
      _syncToPosition(next);
      if (force ||
          redrawTimeline ||
          !current.isPlaying ||
          previousCue != _activeCue ||
          previousFocus != _focusWord) {
        setState(() {});
      }
      if (_followPlayback && _focusWord == null) {
        if (force || _lineIndex != previousLine) {
          _scrollToActiveLine();
        } else if (previousCue != _activeCue && _activeLineIsTall) {
          _scrollToActiveLine();
        }
      }
    }
  }

  void _syncToPosition(Duration position) {
    if (_cues.isEmpty) return;
    final milliseconds = position.inMilliseconds + _transcriptSyncOffsetMs;
    final focus = _focusWord;
    if (focus != null && milliseconds >= focus.endMs) {
      _focusWord = null;
    }
    final cue = _cueAtMilliseconds(milliseconds);
    if (cue == null) {
      _lineIndex = 0;
      return;
    }
    _lineIndex = cue.lineIndex;
  }

  bool get _activeLineIsTall {
    if (_lines.isEmpty || !_transcriptScrollController.hasClients) return false;
    final row =
        GlobalObjectKey(_lines[_lineIndex]).currentContext?.findRenderObject();
    return row is RenderBox &&
        row.hasSize &&
        row.size.height >
            _transcriptScrollController.position.viewportDimension;
  }

  Future<void> _scrollToActiveLine({bool returning = false}) async {
    if (!_followPlayback || _lines.isEmpty) return;
    final requestId = ++_scrollRequestId;
    final index = _lineIndex;
    bool current() =>
        mounted &&
        requestId == _scrollRequestId &&
        _followPlayback &&
        index == _lineIndex;
    final visible = await revealTranscriptWord(
      _transcriptScrollController,
      _lines,
      index,
      GlobalObjectKey(_lines[index]),
      isCurrent: current,
      alignment: returning ? 0.35 : 0.08,
      duration: returning || _isScrubbingTimeline
          ? Duration.zero
          : Duration(milliseconds: (220 / _playbackSpeed.clamp(1, 2)).round()),
      spokenWordKey: _spokenWordKey,
    );
    // Keep the action available if the viewport changed during layout.
    if (!visible && current() && !_isScrubbingTimeline) {
      setState(() => _followPlayback = false);
    }
  }

  Future<void> _seekToLine(TranscriptLine line) async {
    TranscriptCue? firstCue;
    for (final cue in _cues) {
      if (cue.lineIndex == line.index) {
        firstCue = cue;
        break;
      }
    }
    if (firstCue == null) return;
    await _seekToCue(firstCue);
  }

  // Direct taps start at the selected word. Only bookmarks supply a lead-in.
  Future<void> _seekToCue(TranscriptCue start,
      {TranscriptCue? focusWord, bool? autoplay}) async {
    final player = _player;
    if (player == null || _seekingPassage || _isScrubbingTimeline) return;
    final offset = _transcriptSyncOffsetMs;
    final duration = player.value.duration;
    final target = cuePlaybackPosition(start, offset);
    final shouldPlay =
        autoplay ?? (focusWord != null || player.value.isPlaying);
    if (target >= duration ||
        (focusWord != null &&
            (focusWord.startMs - offset >= duration.inMilliseconds ||
                !identical(
                    _wordCuesByLine[focusWord.lineIndex]?[focusWord.wordIndex],
                    focusWord)))) {
      _showError(
          'This word no longer matches the audio or transcript. Please select it again.');
      return;
    }

    _positionReads.invalidate();
    _scrollRequestId++;
    setState(() {
      _seekingPassage = true;
      _focusWord = null;
      _error = null;
    });
    try {
      await player.pause();
      if (!mounted || player != _player) return;
      final actual =
          await _seekAndConfirmPosition(player, target, toleranceMs: 40);
      if (!mounted || player != _player) return;
      final reached = cuePositionMatches(start, actual, offset);
      setState(() {
        _position = actual;
        _followPlayback = true;
        _syncToPosition(actual);
        if (reached) _focusWord = focusWord;
      });
      if (!reached) {
        _scrollToActiveLine();
        _showError(
            'The player missed the requested position. Playback is paused. Try again.');
        return;
      }
      if (focusWord != null) {
        final visible = await revealTranscriptWord(_transcriptScrollController,
            _lines, focusWord.lineIndex, _focusWordKey);
        if (!mounted || player != _player) return;
        if (!visible || _focusWord != focusWord) {
          _focusWord = null;
          _showError(
              'Could not show the selected word. Playback is paused. Try again.');
          return;
        }
        await Future<void>.delayed(const Duration(milliseconds: 450));
        if (!mounted || player != _player || _focusWord != focusWord) return;
        // A backend can report the requested position before its seek settles.
        final settled = await player.position;
        if (!mounted || player != _player) return;
        if (settled == null || !cuePositionMatches(start, settled, offset)) {
          setState(() {
            _focusWord = null;
            _position = settled ?? player.value.position;
            _syncToPosition(_position);
          });
          _scrollToActiveLine();
          _showError(
              'The player moved away from the selected word. Playback is paused. Try again.');
          return;
        }
      } else {
        _scrollToActiveLine();
      }
      if (shouldPlay &&
          (_keepAudioPlayingInBackground ||
              WidgetsBinding.instance.lifecycleState ==
                  AppLifecycleState.resumed)) {
        await player.play();
      }
      unawaited(_saveBookProgress());
    } catch (error) {
      if (mounted && player == _player) {
        _focusWord = null;
        _showError(
            'Could not seek to this passage. Check the audio file and try again.');
      }
    } finally {
      if (mounted) setState(() => _seekingPassage = false);
    }
  }

  Future<Duration> _seekAndConfirmPosition(
      VideoPlayerController player, Duration target,
      {int toleranceMs = 500, bool verifyStable = false}) async {
    // Android's ExoPlayer completes seekTo asynchronously. Reissuing seekTo
    // while polling can continually restart a long MP3 seek, so send it once
    // and wait for the native position to catch up.
    await player.seekTo(target);
    Duration? actual;
    var confirmed = false;
    for (var poll = 0; poll < 40; poll++) {
      actual = await player.position;
      if (actual != null &&
          !player.value.isBuffering &&
          (actual - target).inMilliseconds.abs() <= toleranceMs) {
        if (!verifyStable || confirmed) return actual;
        confirmed = true;
      } else {
        confirmed = false;
      }
      await Future.delayed(const Duration(milliseconds: 100));
    }
    if (player.value.isBuffering || (verifyStable && confirmed)) {
      throw StateError('Seek did not settle');
    }
    if (actual == null) throw StateError('No playback position available');
    return actual;
  }

  Future<void> _resumeFollowingPlayback() async {
    final request = ++_scrollRequestId;
    _positionReads.invalidate();
    await _refreshPosition(force: true);
    if (!mounted || request != _scrollRequestId || _lines.isEmpty) return;
    setState(() {
      _focusWord = null;
      _followPlayback = true;
    });
    await _scrollToActiveLine(returning: true);
  }

  Future<void> _togglePlayback() async {
    final player = _player;
    if (player == null) {
      await _pickMedia();
      return;
    }
    if (player.value.isPlaying) {
      _positionReads.invalidate();
      await player.pause();
      await _refreshPosition(force: true);
      await _saveBookProgress();
    } else {
      setState(() => _followPlayback = true);
      await player.play();
      await _refreshPosition(force: true);
    }
    if (mounted) setState(() {});
  }

  Future<void> _seekBy(int seconds) async {
    final player = _player;
    if (player == null || _seekingPassage || _isScrubbingTimeline) return;
    final resume = player.value.isPlaying;
    _positionReads.invalidate();
    _scrollRequestId++;
    setState(() {
      _seekingPassage = true;
      _focusWord = null;
      _error = null;
    });
    try {
      if (resume) await player.pause();
      if (!mounted || player != _player) return;
      final current = await player.position;
      if (!mounted || player != _player) return;
      if (current == null) throw StateError('No playback position');
      final target = skipTarget(current, player.value.duration, seconds);
      await _seekInMedia(player, target, resume);
    } catch (error) {
      if (mounted && player == _player) {
        _showError('Could not skip. Check playback and try again.');
      }
    } finally {
      if (mounted) setState(() => _seekingPassage = false);
    }
  }

  Future<void> _seekInMedia(
      VideoPlayerController player, Duration target, bool resume) async {
    final actual = await _seekAndConfirmPosition(player, target,
        toleranceMs: 80, verifyStable: true);
    if (!mounted || player != _player) return;
    setState(() {
      _position = actual;
      _followPlayback = true;
      _syncToPosition(actual);
    });
    if ((actual - target).abs() > const Duration(milliseconds: 80)) {
      _scrollToActiveLine();
      _showError(
          'The player missed the requested time. Playback is paused. Try again.');
      return;
    }
    if (_lines.isNotEmpty &&
        WidgetsBinding.instance.lifecycleState == AppLifecycleState.resumed) {
      final visible = await revealTranscriptWord(_transcriptScrollController,
          _lines, _lineIndex, GlobalObjectKey(_lines[_lineIndex]));
      if (!visible && mounted && player == _player) _scrollToActiveLine();
    }
    if (!mounted || player != _player) return;
    final lineBeforeRestart = _lineIndex;
    // video_player restarts from zero if play() is called at the end.
    if (resume &&
        target < player.value.duration &&
        actual < player.value.duration &&
        (_keepAudioPlayingInBackground ||
            WidgetsBinding.instance.lifecycleState ==
                AppLifecycleState.resumed)) {
      final elapsed = Stopwatch()..start();
      await player.play();
      // A seek can initially report the target and move once decoding restarts.
      await Future<void>.delayed(const Duration(milliseconds: 100));
      if (!mounted || player != _player) return;
      final running = await player.position;
      if (!mounted || player != _player) return;
      if (running == null ||
          !positionAfterRestartMatches(
              actual, running, elapsed.elapsed, player.value.playbackSpeed)) {
        await player.pause();
        if (!mounted || player != _player) return;
        final landed = await player.position;
        if (!mounted || player != _player) return;
        setState(() {
          _position = landed ?? running ?? actual;
          _syncToPosition(_position);
        });
        _scrollToActiveLine();
        _showError(
            'Playback jumped again after seeking. Paused at the reported position. Try again.');
        return;
      }
      setState(() {
        _position = running;
        _syncToPosition(running);
      });
      if (_lineIndex != lineBeforeRestart) _scrollToActiveLine();
    }
    unawaited(_saveBookProgress());
  }

  void _beginTimelineScrub(double _) {
    final player = _player;
    if (player == null ||
        _duration == Duration.zero ||
        _isScrubbingTimeline ||
        _seekingPassage) {
      return;
    }
    _positionReads.invalidate();
    _focusWord = null;
    _wasPlayingBeforeTimelineScrub = player.value.isPlaying;
    setState(() {
      _isScrubbingTimeline = true;
      _followPlayback = true;
    });
    if (_wasPlayingBeforeTimelineScrub) {
      _timelinePauseFuture = player.pause();
      unawaited(_timelinePauseFuture);
    }
  }

  void _previewTimelinePosition(double fraction) {
    if (_duration == Duration.zero || _seekingPassage) return;
    final target = Duration(
      milliseconds: (_duration.inMilliseconds * fraction).round(),
    );
    setState(() {
      _isScrubbingTimeline = true;
      _followPlayback = true;
      _position = target;
      _syncToPosition(target);
    });
    _scrollToActiveLine();
  }

  Future<void> _finishTimelineScrub(double fraction) async {
    final player = _player;
    if (player == null || _duration == Duration.zero) return;
    final target = Duration(
      milliseconds: (_duration.inMilliseconds * fraction).round(),
    );
    if (_seekingPassage) return;
    setState(() => _seekingPassage = true);
    try {
      await _timelinePauseFuture;
      if (!mounted || player != _player) return;
      await _seekInMedia(player, target, _wasPlayingBeforeTimelineScrub);
    } catch (error) {
      if (mounted && player == _player) {
        _showError('Could not seek to that playback position. Try again.');
      }
    } finally {
      if (mounted) {
        setState(() {
          _isScrubbingTimeline = false;
          _seekingPassage = false;
          _wasPlayingBeforeTimelineScrub = false;
          _timelinePauseFuture = null;
        });
      }
    }
  }

  Future<void> _disposePlayer() async {
    _positionTimer?.cancel();
    _positionReads.invalidate();
    _focusWord = null;
    _scrollRequestId++;
    final old = _player;
    _player = null;
    await old?.dispose();
    final temporaryFile = _temporaryMediaFile;
    _temporaryMediaFile = null;
    if (temporaryFile != null && await temporaryFile.exists()) {
      await temporaryFile.parent.delete(recursive: true);
    }
  }

  Future<void> _cleanupTemporaryTranscript() async {
    final temporaryTranscript = _temporaryTranscriptFile;
    if (temporaryTranscript != null &&
        await temporaryTranscript.parent.exists()) {
      await temporaryTranscript.parent.delete(recursive: true);
    }
  }

  Future<String> _copyMediaToTemporaryFile(PlatformFile pickedFile) async {
    final directory =
        await Directory.systemTemp.createTemp('immersive-reading-');
    final safeName =
        pickedFile.name.replaceAll(RegExp(r'[^A-Za-z0-9._-]'), '_');
    final temporaryFile = File('${directory.path}/$safeName');
    final output = temporaryFile.openWrite();
    try {
      await output.addStream(pickedFile.readAsByteStream());
      await output.flush();
      _temporaryMediaFile = temporaryFile;
      return temporaryFile.path;
    } catch (_) {
      await directory.delete(recursive: true);
      rethrow;
    } finally {
      await output.close();
    }
  }

  String? _parentDirectory(String filePath) {
    final separator = filePath.lastIndexOf(Platform.pathSeparator);
    return separator > 0 ? filePath.substring(0, separator) : null;
  }

  void _showError(String message) {
    if (!mounted) return;
    setState(() => _error = message);
  }

  String _transcriptionErrorMessage(Object error) {
    if (error is FileSystemException &&
        error.message.contains('The bundled Whisper helper is missing')) {
      return error.message;
    }
    if (error is ProcessException &&
        error.message.contains('Operation not permitted')) {
      return 'macOS blocked the bundled Whisper helper. Rebuild the app so the helper '
          'is embedded and signed inside the app bundle. Details: $error';
    }
    return 'The bundled Whisper helper started but could not generate the transcript. '
        'Details: $error';
  }

  String _formatTime(Duration duration) {
    final seconds = duration.inSeconds;
    final hours = seconds ~/ 3600;
    final minutes = (seconds % 3600) ~/ 60;
    final remaining = seconds % 60;
    if (hours > 0) {
      return '$hours:${minutes.toString().padLeft(2, '0')}:${remaining.toString().padLeft(2, '0')}';
    }
    return '$minutes:${remaining.toString().padLeft(2, '0')}';
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    unawaited(_setScreenAwake(false));
    _positionTimer?.cancel();
    _bookAutosaveTimer?.cancel();
    unawaited(_saveBookProgress());
    _transcriptScrollController.dispose();
    unawaited(_transcriber.cancel());
    unawaited(_disposePlayer());
    unawaited(_cleanupTemporaryTranscript());
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final player = _player;
    final activeCue = _activeCue;
    final progress = _duration.inMilliseconds == 0
        ? 0.0
        : (_position.inMilliseconds / _duration.inMilliseconds)
            .clamp(0.0, 1.0)
            .toDouble();

    return AbsorbPointer(
        absorbing: _seekingPassage,
        child: Scaffold(
          backgroundColor: _colorFromHex(_backgroundColor),
          body: SafeArea(
            child: Column(
              children: [
                _buildHeader(progress),
                if (player != null)
                  SizedBox(
                    width: 1,
                    height: 1,
                    child: VideoPlayer(player),
                  ),
                Expanded(child: _buildTranscript(activeCue)),
                if (_error != null) _buildError(_error!),
                _buildControls(),
              ],
            ),
          ),
        ));
  }

  Widget _buildHeader(double progress) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 12, 20, 4),
      child: Column(
        children: [
          Row(
            children: [
              const Icon(Icons.graphic_eq, size: 26),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  _bookTitle == null
                      ? (_mediaName ?? 'Immersive Reading')
                      : '$_bookTitle · ${_bookChapterIndex + 1}/${_bookChapters.length}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                      fontSize: 17, fontWeight: FontWeight.w700),
                ),
              ),
              if (_bookChapters.isNotEmpty)
                PopupMenuButton<int>(
                  tooltip: 'Choose chapter',
                  initialValue: _bookChapterIndex,
                  onSelected: (index) => _openBookChapter(index),
                  itemBuilder: (context) => [
                    for (var index = 0; index < _bookChapters.length; index++)
                      PopupMenuItem<int>(
                        value: index,
                        child: Text(
                          '${index + 1}. ${_bookChapters[index].title}',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                  ],
                  icon: const Icon(Icons.menu_book),
                ),
              IconButton(
                tooltip: 'Choose audiobook folder',
                onPressed:
                    _isLoading || _isTranscribing ? null : _pickBookFolder,
                icon: const Icon(Icons.library_add),
              ),
              IconButton(
                tooltip: 'Choose audio or video',
                onPressed: _isLoading || _isTranscribing ? null : _pickMedia,
                icon: const Icon(Icons.folder_open),
              ),
              IconButton(
                tooltip: 'Choose SRT transcript',
                onPressed: _isTranscribing ? null : _pickTranscript,
                icon: const Icon(Icons.subtitles),
              ),
              IconButton(
                tooltip: 'Bookmarked words',
                onPressed: _cues.isEmpty ? null : _showWordBookmarks,
                icon: const Icon(Icons.bookmarks_outlined),
              ),
            ],
          ),
          if (_player != null) _buildCompactTimeline(progress),
        ],
      ),
    );
  }

  Widget _buildCompactTimeline(double progress) {
    return Padding(
      padding: const EdgeInsets.only(left: 30, right: 4, top: 2),
      child: Row(
        children: [
          Text(_formatTime(_position), style: const TextStyle(fontSize: 11)),
          Expanded(
            child: SliderTheme(
              data: SliderTheme.of(context).copyWith(
                activeTrackColor: Colors.white,
                inactiveTrackColor: Colors.white.withValues(alpha: 0.35),
                thumbColor: Colors.white,
                overlayColor: Colors.white.withValues(alpha: 0.12),
                trackHeight: 2,
                thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 5),
                overlayShape: const RoundSliderOverlayShape(overlayRadius: 12),
              ),
              child: Slider(
                value: progress,
                onChangeStart: _beginTimelineScrub,
                onChanged: _previewTimelinePosition,
                onChangeEnd: _finishTimelineScrub,
              ),
            ),
          ),
          Text(
            '-${_formatTime(
              _position > _duration ? Duration.zero : _duration - _position,
            )}',
            style: const TextStyle(fontSize: 11),
          ),
          if (_duration > Duration.zero)
            Padding(
              padding: const EdgeInsets.only(left: 6),
              child: Text('${remainingPercent(_position, _duration)}% left',
                  style: const TextStyle(
                      fontSize: 11, fontWeight: FontWeight.w600)),
            ),
        ],
      ),
    );
  }

  Widget _buildTranscript(TranscriptCue? activeCue) {
    if (_isLoading) {
      return const Center(
          child: CircularProgressIndicator(color: Colors.white));
    }
    if (_lines.isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(32),
          child: Text(
            _mediaPath == null
                ? 'Choose an audio or video file to get started.'
                : Platform.isMacOS
                    ? 'Choose an existing SRT transcript or generate one from this media.\n\nYour media stays hidden while the words follow along here.'
                    : 'Choose an SRT transcript for this media.\n\nYour media stays hidden while the words follow along here.',
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 24,
              height: 1.45,
              color: _colorFromHex(_currentLineColor),
            ),
          ),
        ),
      );
    }

    return Stack(
      children: [
        NotificationListener<UserScrollNotification>(
          onNotification: (notification) {
            if (notification.direction != ScrollDirection.idle) {
              _scrollRequestId++;
              if (_followPlayback) setState(() => _followPlayback = false);
            }
            return false;
          },
          child: ListView.builder(
            controller: _transcriptScrollController,
            padding: const EdgeInsets.fromLTRB(24, 28, 24, 18),
            itemCount: _lines.length,
            itemBuilder: (context, index) {
              final lineIndex = index;
              final isCurrent = lineIndex == _lineIndex;
              final line = _lines[lineIndex];
              final lineFontSize = isCurrent || _matchTranscriptLineSizes
                  ? _currentLineFontSize
                  : _currentLineFontSize * (25 / 31);
              final lineColor = _colorFromHex(
                isCurrent
                    ? _currentLineColor
                    : lineIndex < _lineIndex
                        ? (_keepReadLinesHighlighted
                            ? _highlightColor
                            : _previousLineColor)
                        : _futureLineColor,
              );
              return InkWell(
                key: GlobalObjectKey(line),
                onTap: () => _seekToLine(line),
                child: Padding(
                  padding: const EdgeInsets.only(bottom: 26),
                  child: RichText(
                    textAlign:
                        _justifyText ? TextAlign.justify : TextAlign.start,
                    text: TextSpan(
                      style: TextStyle(
                        fontSize: lineFontSize,
                        height: 1.35,
                        fontWeight:
                            isCurrent ? FontWeight.w700 : FontWeight.w600,
                        color: lineColor,
                      ),
                      children: _lineSpans(
                        line,
                        activeCue,
                        isCurrent,
                        lineFontSize,
                        lineColor,
                      ),
                    ),
                  ),
                ),
              );
            },
          ),
        ),
        if (!_followPlayback)
          Positioned(
            top: 8,
            right: 16,
            child: FilledButton.tonalIcon(
              onPressed: _resumeFollowingPlayback,
              icon: const Icon(Icons.my_location, size: 18),
              label: const Text('Follow playback'),
            ),
          ),
      ],
    );
  }

  List<InlineSpan> _lineSpans(
    TranscriptLine line,
    TranscriptCue? activeCue,
    bool isCurrent,
    double fontSize,
    Color lineColor,
  ) {
    final words = RegExp(r'\S+|\s+').allMatches(line.text).toList();
    var wordIndex = 0;
    return words.map<InlineSpan>((match) {
      final value = match.group(0)!;
      final isWord = value.trim().isNotEmpty;
      final isSelectedCue = isWord &&
          isCurrent &&
          activeCue?.lineIndex == line.index &&
          activeCue?.wordIndex == wordIndex;
      final isActiveWord = isSelectedCue && !_hideSpokenWords;
      if (!isWord) return TextSpan(text: value);
      final currentWordIndex = wordIndex++;
      final cue = _wordCuesByLine[line.index]?[currentWordIndex];
      final isFocusWord = cue != null && identical(cue, _focusWord);
      final isSpoken = cue != null &&
          cue.endMs < _position.inMilliseconds + _transcriptSyncOffsetMs;
      final wordColor = _hideSpokenWords
          ? lineColor
          : isActiveWord || (isCurrent && isSpoken)
              ? _colorFromHex(_highlightColor)
              : lineColor;
      final style = TextStyle(
        fontSize: fontSize,
        height: 1.35,
        fontWeight: isCurrent ? FontWeight.w700 : FontWeight.w600,
        color: wordColor,
        decoration: isFocusWord ? TextDecoration.underline : null,
        decorationColor: isFocusWord ? wordColor : null,
        decorationThickness: isFocusWord ? 2 : null,
        backgroundColor: isActiveWord ? const Color(0x55290000) : null,
      );
      if (cue == null) return TextSpan(text: value);
      return WidgetSpan(
        alignment: PlaceholderAlignment.baseline,
        baseline: TextBaseline.alphabetic,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: () => _showWordActions(
            line: line,
            wordIndex: currentWordIndex,
            word: value,
            cue: cue,
          ),
          child: Text(
            value,
            key: isFocusWord
                ? _focusWordKey
                : isSelectedCue
                    ? _spokenWordKey
                    : null,
            style: style,
          ),
        ),
      );
    }).toList();
  }

  Future<void> _showWordActions({
    required TranscriptLine line,
    required int wordIndex,
    required String word,
    required TranscriptCue cue,
  }) async {
    final documentKey = _currentDocumentKey;
    final isBookmarked = _wordBookmarks.any(
      (bookmark) =>
          bookmark.documentKey == documentKey &&
          bookmark.lineIndex == line.index &&
          bookmark.wordIndex == wordIndex,
    );
    final action = await showModalBottomSheet<String>(
      context: context,
      showDragHandle: true,
      builder: (context) => SafeArea(
        child: ListView(
          shrinkWrap: true,
          children: [
            ListTile(
              title: Text(word,
                  style: const TextStyle(fontWeight: FontWeight.bold)),
              subtitle: Text('Line ${line.index + 1}'),
            ),
            ListTile(
              leading: const Icon(Icons.volume_up_outlined),
              title: const Text('Play from this word'),
              onTap: () => Navigator.pop(context, 'seek'),
            ),
            ListTile(
              leading: Icon(
                isBookmarked
                    ? Icons.bookmark_remove_outlined
                    : Icons.bookmark_add_outlined,
              ),
              title: Text(isBookmarked ? 'Remove bookmark' : 'Bookmark word'),
              onTap: () => Navigator.pop(context, 'bookmark'),
            ),
            ListTile(
              leading: const Icon(Icons.edit_outlined),
              title: const Text('Correct word'),
              onTap: () => Navigator.pop(context, 'correct'),
            ),
            ListTile(
              leading: const Icon(Icons.menu_book_outlined),
              title: const Text('Definition'),
              subtitle: const Text('Look up this word on dictionaryapi.dev'),
              onTap: () => Navigator.pop(context, 'define'),
            ),
          ],
        ),
      ),
    );
    if (!mounted) return;
    switch (action) {
      case 'correct':
        await _correctWord(line: line, wordIndex: wordIndex, word: word);
      case 'bookmark':
        await _toggleWordBookmark(
          line: line,
          wordIndex: wordIndex,
          word: word,
          cue: cue,
        );
      case 'seek':
        await _seekToCue(cue, focusWord: cue);
      case 'define':
        await showDialog<void>(
          context: context,
          builder: (_) => DefinitionDialog(word: dictionaryWord(word)),
        );
    }
  }

  Future<void> _correctWord({
    required TranscriptLine line,
    required int wordIndex,
    required String word,
  }) async {
    final correctedWord = await showWordCorrection(context, word);
    if (!mounted ||
        correctedWord == null ||
        correctedWord == word ||
        line.index >= _lines.length ||
        !identical(_lines[line.index], line)) {
      return;
    }
    final documentKey = _currentDocumentKey;
    final corrections = _wordCorrectionsByDocument.putIfAbsent(
      documentKey,
      () => <String, String>{},
    );
    corrections['${line.index}:$wordIndex'] = correctedWord;
    final tokens = RegExp(r'\S+|\s+')
        .allMatches(line.text)
        .map((match) => match.group(0)!)
        .toList();
    var currentWordIndex = 0;
    for (var index = 0; index < tokens.length; index++) {
      if (tokens[index].trim().isEmpty) continue;
      if (currentWordIndex == wordIndex) {
        tokens[index] = correctedWord;
        break;
      }
      currentWordIndex++;
    }
    setState(() {
      _lines[line.index] = TranscriptLine(
        index: line.index,
        text: tokens.join(),
      );
    });
    await _saveWordData();
  }

  Future<void> _toggleWordBookmark({
    required TranscriptLine line,
    required int wordIndex,
    required String word,
    required TranscriptCue cue,
  }) async {
    final documentKey = _currentDocumentKey;
    final existingIndex = _wordBookmarks.indexWhere(
      (bookmark) =>
          bookmark.documentKey == documentKey &&
          bookmark.lineIndex == line.index &&
          bookmark.wordIndex == wordIndex,
    );
    setState(() {
      if (existingIndex >= 0) {
        _wordBookmarks.removeWhere(
          (bookmark) =>
              bookmark.documentKey == documentKey &&
              bookmark.lineIndex == line.index &&
              bookmark.wordIndex == wordIndex,
        );
      } else {
        _wordBookmarks.add(
          WordBookmark(
            documentKey: documentKey,
            mediaName: _bookTitle == null
                ? (_mediaName ?? 'Audio')
                : '$_bookTitle · ${_bookChapters[_bookChapterIndex].title}',
            lineIndex: line.index,
            wordIndex: wordIndex,
            word: word,
            startMs: cue.startMs,
          ),
        );
      }
    });
    if (!await _saveWordData()) return;
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content:
              Text(existingIndex >= 0 ? 'Bookmark removed' : 'Word bookmarked'),
        ),
      );
    }
  }

  Future<void> _showWordBookmarks() async {
    final document = _currentDocumentKey;
    final selected = await showBookmarkEditor(
      context,
      _wordBookmarks.where((item) => item.documentKey == document),
      _formatTime,
      (removed) async {
        final remaining =
            _wordBookmarks.where((item) => !removed.contains(item)).toList();
        if (!await _saveWordData(bookmarks: remaining)) return false;
        _wordBookmarks.removeWhere(removed.contains);
        return true;
      },
    );
    if (!mounted || selected == null || document != _currentDocumentKey) return;
    final shouldPlay = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Play from this bookmark?'),
        content: Text('Start up to three words before “${selected.word}”?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('No'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: const Text('Yes'),
          ),
        ],
      ),
    );
    if (!mounted || shouldPlay != true || document != _currentDocumentKey) {
      return;
    }
    final plan = bookmarkPlayback(selected, _cues);
    if (plan == null) {
      _showError(
          'This bookmark no longer matches the transcript. Please bookmark the word again.');
      return;
    }
    await _seekToCue(plan.start, focusWord: plan.word);
  }

  Widget _buildError(String message) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 4),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxHeight: 140),
        child: SingleChildScrollView(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: SelectableText(
                  message,
                  style: const TextStyle(color: Color(0xFFFFE0B2)),
                ),
              ),
              IconButton(
                tooltip: 'Dismiss error',
                onPressed: () => setState(() => _error = null),
                icon: const Icon(Icons.close, color: Color(0xFFFFE0B2)),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _searchTranscript() async {
    final player = _player;
    if (player == null || _lines.isEmpty) return;
    final lines = _lines.map((line) => line.text).toList();
    final firstCues = <int, TranscriptCue>{};
    for (final cue in _cues) {
      firstCues.putIfAbsent(cue.lineIndex, () => cue);
    }
    TranscriptCue? wordAt(SearchHit hit) =>
        _wordCuesByLine[hit.line]?[matchingWord(lines[hit.line], hit.start)];
    final hit = await showDialog<SearchHit>(
      context: context,
      builder: (_) => TranscriptSearch(
        lines: lines,
        timeLabel: (hit) => _formatTime(cuePlaybackPosition(
            wordAt(hit) ?? firstCues[hit.line]!, _transcriptSyncOffsetMs)),
      ),
    );
    if (!mounted ||
        hit == null ||
        player != _player ||
        _cues.isEmpty ||
        !identical(firstCues[0], _cues.first)) {
      return;
    }
    final word = wordAt(hit);
    await _seekToCue(word ?? firstCues[hit.line]!,
        focusWord: word, autoplay: player.value.isPlaying);
  }

  Future<void> _changeSpeed(double speed) async {
    final player = _player;
    if (player == null || _changingSpeed || speed == _playbackSpeed) return;
    setState(() => _changingSpeed = true);
    try {
      await player.setPlaybackSpeed(speed);
      if (mounted && player == _player) {
        _playbackSpeed = speed;
        if (player.value.isPlaying) {
          _positionReads.invalidate();
          await _refreshPosition(force: true);
        }
      }
    } catch (error) {
      if (!mounted || player != _player) return;
      try {
        await player.setPlaybackSpeed(_playbackSpeed);
      } catch (restoreError) {
        debugPrint('Could not restore playback speed: $restoreError');
      }
      _showError('Could not change playback speed. Try another speed.');
    } finally {
      if (mounted) setState(() => _changingSpeed = false);
    }
  }

  Widget _buildControls() {
    final playing = _player?.value.isPlaying ?? false;
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 4, 20, 20),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (_mediaPath != null)
            Padding(
              padding: const EdgeInsets.only(bottom: 6),
              child: Row(
                children: [
                  Expanded(
                    child: _isTranscribing
                        ? Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const LinearProgressIndicator(minHeight: 3),
                              const SizedBox(height: 5),
                              Text(
                                _transcriptionMessage ?? 'Transcribing…',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(fontSize: 12),
                              ),
                            ],
                          )
                        : Platform.isMacOS
                            ? FilledButton.tonalIcon(
                                onPressed: _generateTranscript,
                                icon: const Icon(Icons.auto_awesome),
                                label: const Text('Generate transcript'),
                              )
                            : const SizedBox.shrink(),
                  ),
                  IconButton(
                    tooltip: 'Search transcript',
                    onPressed:
                        _player == null || _lines.isEmpty || _isTranscribing
                            ? null
                            : _searchTranscript,
                    icon: const Icon(Icons.search),
                  ),
                  PopupMenuButton<double>(
                    tooltip: 'Playback speed',
                    enabled: _player != null && !_changingSpeed,
                    initialValue: _playbackSpeed,
                    onSelected: _changeSpeed,
                    itemBuilder: (_) => [
                      for (final speed in const [
                        0.5,
                        0.75,
                        0.9,
                        1.0,
                        1.1,
                        1.25,
                        1.5,
                        1.75,
                        2.0
                      ])
                        CheckedPopupMenuItem<double>(
                          value: speed,
                          checked: speed == _playbackSpeed,
                          child: Text(speed == 1 ? '1× (normal)' : '$speed×'),
                        ),
                    ],
                    child: ConstrainedBox(
                      constraints:
                          const BoxConstraints(minWidth: 54, minHeight: 48),
                      child: Center(
                          child: Text(
                              _playbackSpeed == 1 ? '1×' : '$_playbackSpeed×',
                              style: const TextStyle(
                                  fontWeight: FontWeight.bold))),
                    ),
                  ),
                  IconButton(
                    tooltip: Platform.isMacOS
                        ? 'Reading and transcription settings'
                        : 'Reading colors',
                    onPressed: _isTranscribing ? null : _openReaderSettings,
                    icon: const Icon(Icons.tune),
                  ),
                  if (_isTranscribing)
                    IconButton(
                      tooltip: 'Cancel transcription',
                      onPressed: _cancelTranscription,
                      icon: const Icon(Icons.stop_circle_outlined),
                    ),
                ],
              ),
            ),
          if (!_isTranscribing && _transcriptionMessage != null)
            Align(
              alignment: Alignment.centerLeft,
              child: Padding(
                padding: const EdgeInsets.only(bottom: 4),
                child: Text(
                  _transcriptionMessage!,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontSize: 12),
                ),
              ),
            ),
          if (!_isTranscribing && _temporaryTranscriptFile != null)
            Align(
              alignment: Alignment.centerLeft,
              child: TextButton.icon(
                onPressed: _saveTemporaryTranscript,
                icon: const Icon(Icons.save_alt),
                label: const Text('Save transcript'),
              ),
            ),
          const SizedBox(height: 10),
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              IconButton(
                tooltip: 'Back 10 seconds',
                onPressed: _player == null ? null : () => _seekBy(-10),
                icon: const Icon(Icons.replay_10, size: 34),
              ),
              const SizedBox(width: 30),
              SizedBox(
                width: 72,
                height: 72,
                child: FilledButton(
                  onPressed: _togglePlayback,
                  style: FilledButton.styleFrom(
                    backgroundColor: Colors.white,
                    foregroundColor: Colors.black,
                    shape: const CircleBorder(),
                    padding: EdgeInsets.zero,
                  ),
                  child: _isLoading
                      ? const SizedBox(
                          width: 22,
                          height: 22,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : SizedBox(
                          width: 42,
                          height: 42,
                          child: Center(
                            child: playing
                                ? const Icon(Icons.pause, size: 42)
                                : const CustomPaint(
                                    size: Size(42, 42),
                                    painter: _CenteredPlayTrianglePainter(),
                                  ),
                          ),
                        ),
                ),
              ),
              const SizedBox(width: 30),
              IconButton(
                tooltip: 'Forward 10 seconds',
                onPressed: _player == null ? null : () => _seekBy(10),
                icon: const Icon(Icons.forward_10, size: 34),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _CenteredPlayTrianglePainter extends CustomPainter {
  const _CenteredPlayTrianglePainter();

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final triangle = Path()
      ..moveTo(center.dx - 6, center.dy - 12)
      ..lineTo(center.dx + 12, center.dy)
      ..lineTo(center.dx - 6, center.dy + 12)
      ..close();
    canvas.drawPath(
      triangle,
      Paint()
        ..color = Colors.black
        ..style = PaintingStyle.fill,
    );
  }

  @override
  bool shouldRepaint(_CenteredPlayTrianglePainter oldDelegate) => false;
}

const _readingPalette = <String>[
  '#FFFFFF',
  '#E0E0E0',
  '#9E9E9E',
  '#000000',
  '#FF5252',
  '#FF9800',
  '#FFEB3B',
  '#8BC34A',
  '#00E676',
  '#00BCD4',
  '#2196F3',
  '#3F51B5',
  '#9C27B0',
  '#E91E63',
  '#795548',
  '#B94F00',
];

Future<void> showColorPalette(
  BuildContext context,
  String selected,
  ValueChanged<String> onSelected,
) async {
  var copied = false;
  const createOwnColor = '__create_own_color__';
  final color = await showDialog<String>(
    context: context,
    builder: (context) => AlertDialog(
      title: const Text('Choose a color'),
      scrollable: true,
      actions: [
        TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Cancel')),
      ],
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(children: [
            CircleAvatar(backgroundColor: _colorFromHex(selected), radius: 16),
            const SizedBox(width: 12),
            Expanded(
                child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                  const Text('Current color'),
                  Text(selected,
                      style: Theme.of(context).textTheme.titleMedium),
                ])),
            StatefulBuilder(
                builder: (context, update) => IconButton(
                    tooltip: copied ? 'Color code copied' : 'Copy color code',
                    icon: Icon(copied ? Icons.check : Icons.copy),
                    onPressed: () async {
                      try {
                        await Clipboard.setData(ClipboardData(text: selected));
                        if (context.mounted) update(() => copied = true);
                      } on PlatformException {
                        if (context.mounted) {
                          update(() => copied = false);
                          ScaffoldMessenger.of(context).showSnackBar(
                              const SnackBar(
                                  content:
                                      Text('Could not copy the color code.')));
                        }
                      }
                    })),
          ]),
          const Divider(height: 24),
          Wrap(
            spacing: 10,
            runSpacing: 10,
            children: _readingPalette.map((hex) {
              final isSelected = hex == selected;
              return Tooltip(
                message: hex,
                child: InkWell(
                  onTap: () => Navigator.pop(context, hex),
                  customBorder: const CircleBorder(),
                  child: Container(
                    width: 42,
                    height: 42,
                    decoration: BoxDecoration(
                      color: _colorFromHex(hex),
                      shape: BoxShape.circle,
                      border: Border.all(
                        color: isSelected
                            ? Colors.lightBlueAccent
                            : Colors.white54,
                        width: isSelected ? 4 : 1,
                      ),
                    ),
                    child: isSelected
                        ? Icon(Icons.check,
                            color: ThemeData.estimateBrightnessForColor(
                                        _colorFromHex(hex)) ==
                                    Brightness.dark
                                ? Colors.white
                                : Colors.black)
                        : null,
                  ),
                ),
              );
            }).toList(),
          ),
          const SizedBox(height: 12),
          Align(
            alignment: Alignment.centerRight,
            child: TextButton.icon(
              icon: const Icon(Icons.colorize),
              label: const Text('Edit custom color'),
              onPressed: () => Navigator.pop(context, createOwnColor),
            ),
          ),
        ],
      ),
    ),
  );
  if (color == createOwnColor) {
    if (!context.mounted) return;
    final custom = await showDialog<String>(
        context: context, builder: (_) => _CustomColorDialog(selected));
    if (context.mounted && custom != null) onSelected(custom);
  } else if (color != null && context.mounted) {
    onSelected(color);
  }
}

class _CustomColorDialog extends StatefulWidget {
  const _CustomColorDialog(this.initialHex);
  final String initialHex;

  @override
  State<_CustomColorDialog> createState() => _CustomColorDialogState();
}

class _CustomColorDialogState extends State<_CustomColorDialog> {
  late final controller = TextEditingController(text: widget.initialHex);
  late var hsv = HSVColor.fromColor(_colorFromHex(widget.initialHex));
  String? validationMessage;

  @override
  void dispose() {
    controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    void updateFromSliders(HSVColor next) {
      hsv = next;
      final color = next.toColor();
      final hex =
          '#${color.toARGB32().toRadixString(16).substring(2).toUpperCase()}';
      controller.value = TextEditingValue(
        text: hex,
        selection: TextSelection.collapsed(offset: hex.length),
      );
      validationMessage = null;
      setState(() {});
    }

    final screenHeight = MediaQuery.sizeOf(context).height;
    final keyboardHeight = MediaQuery.viewInsetsOf(context).bottom;
    final availableContentHeight =
        (screenHeight - keyboardHeight - 230).clamp(160.0, 480.0);

    return AlertDialog(
      scrollable: true,
      insetPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 24),
      title: const Text('Custom color'),
      content: SizedBox(
        width: MediaQuery.sizeOf(context).width < 500
            ? MediaQuery.sizeOf(context).width - 80
            : 360,
        child: ConstrainedBox(
          constraints: BoxConstraints(maxHeight: availableContentHeight),
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Center(
                  child: Container(
                    width: 64,
                    height: 64,
                    decoration: BoxDecoration(
                      color: hsv.toColor(),
                      shape: BoxShape.circle,
                      border: Border.all(color: Colors.white70, width: 2),
                    ),
                  ),
                ),
                const SizedBox(height: 12),
                Text('Hue  ${hsv.hue.round()}°'),
                Slider(
                  min: 0,
                  max: 360,
                  divisions: 360,
                  value: hsv.hue,
                  onChanged: (value) => updateFromSliders(hsv.withHue(value)),
                ),
                Text('Saturation  ${(hsv.saturation * 100).round()}%'),
                Slider(
                  divisions: 100,
                  value: hsv.saturation,
                  onChanged: (value) =>
                      updateFromSliders(hsv.withSaturation(value)),
                ),
                Text('Brightness  ${(hsv.value * 100).round()}%'),
                Slider(
                  divisions: 100,
                  value: hsv.value,
                  onChanged: (value) => updateFromSliders(hsv.withValue(value)),
                ),
                TextField(
                  controller: controller,
                  scrollPadding: EdgeInsets.only(
                    bottom: MediaQuery.viewInsetsOf(context).bottom + 24,
                  ),
                  decoration: InputDecoration(
                    labelText: 'Exact color',
                    helperText: validationMessage == null
                        ? 'Use the sliders or enter #RRGGBB.'
                        : null,
                    errorText: validationMessage,
                  ),
                  onChanged: (value) {
                    if (_validateColorHex(value) == null) {
                      hsv = HSVColor.fromColor(_colorFromHex(value));
                    }
                    setState(() => validationMessage = null);
                  },
                ),
              ],
            ),
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: () {
            final hex = controller.text.trim().toUpperCase();
            final error = _validateColorHex(hex);
            if (error != null) {
              setState(() => validationMessage = error);
              return;
            }
            Navigator.pop(context, hex);
          },
          child: const Text('Use this color'),
        ),
      ],
    );
  }
}

String? _validateColorHex(String? value) {
  if (value == null || !RegExp(r'^#[0-9A-Fa-f]{6}$').hasMatch(value.trim())) {
    return 'Enter a 6-digit color such as #B0B0B0';
  }
  return null;
}

Color _colorFromHex(String value) => Color(
      int.parse(value.trim().substring(1), radix: 16) | 0xFF000000,
    );

class _ReaderSettings {
  const _ReaderSettings({
    required this.model,
    required this.language,
    required this.highlightColor,
    required this.maxWordsPerLine,
    required this.backgroundColor,
    required this.previousLineColor,
    required this.currentLineColor,
    required this.futureLineColor,
    required this.transcriptSyncOffsetMs,
    required this.keepReadLinesHighlighted,
    required this.currentLineFontSize,
    required this.matchTranscriptLineSizes,
    required this.justifyText,
    required this.hideSpokenWords,
    required this.keepAudioPlayingInBackground,
  });

  final String model;
  final String language;
  final String highlightColor;
  final int maxWordsPerLine;
  final String backgroundColor;
  final String previousLineColor;
  final String currentLineColor;
  final String futureLineColor;
  final int transcriptSyncOffsetMs;
  final bool keepReadLinesHighlighted;
  final double currentLineFontSize;
  final bool matchTranscriptLineSizes;
  final bool justifyText;
  final bool hideSpokenWords;
  final bool keepAudioPlayingInBackground;
}

String _formatSyncOffset(int milliseconds) {
  if (milliseconds > 0) return '+$milliseconds ms';
  return '$milliseconds ms';
}

bool positionAfterRestartMatches(
    Duration start, Duration reported, Duration elapsed, double speed) {
  const tolerance = Duration(milliseconds: 80);
  return reported >= start - tolerance &&
      reported <= start + elapsed * speed + tolerance;
}

// Round up so 0% is reserved for the end of playback.
int remainingPercent(Duration position, Duration duration) {
  final total = duration.inMicroseconds;
  if (total <= 0) return 0;
  final left = (total - position.inMicroseconds).clamp(0, total);
  return (left * 100 + total - 1) ~/ total;
}

Duration skipTarget(Duration position, Duration duration, int seconds) {
  final next = position + Duration(seconds: seconds);
  return next < Duration.zero
      ? Duration.zero
      : (next > duration ? duration : next);
}

Duration cuePlaybackPosition(TranscriptCue cue, int offsetMs) {
  final ms = cue.startMs - offsetMs;
  return Duration(milliseconds: ms < 0 ? 0 : ms);
}

bool cuePositionMatches(TranscriptCue cue, Duration actual, int offsetMs) {
  final target = cuePlaybackPosition(cue, offsetMs);
  return (actual - target).abs() <= const Duration(milliseconds: 40) &&
      actual.inMilliseconds + offsetMs < cue.endMs;
}

class TranscriptCue {
  const TranscriptCue({
    required this.startMs,
    required this.endMs,
    required this.text,
    required this.wordIndex,
    required this.lineIndex,
  });

  final int startMs;
  final int endMs;
  final String text;
  final int? wordIndex;
  final int lineIndex;
}

class WordBookmark {
  const WordBookmark({
    required this.documentKey,
    required this.mediaName,
    required this.lineIndex,
    required this.wordIndex,
    required this.word,
    required this.startMs,
  });

  final String documentKey;
  final String mediaName;
  final int lineIndex;
  final int wordIndex;
  final String word;
  final int startMs;

  Map<String, Object> toJson() => {
        'documentKey': documentKey,
        'mediaName': mediaName,
        'lineIndex': lineIndex,
        'wordIndex': wordIndex,
        'word': word,
        'startMs': startMs,
      };

  factory WordBookmark.fromJson(Map<dynamic, dynamic> json) => WordBookmark(
        documentKey: json['documentKey'] as String? ?? '',
        mediaName: json['mediaName'] as String? ?? 'Audio',
        lineIndex: json['lineIndex'] as int? ?? 0,
        wordIndex: json['wordIndex'] as int? ?? 0,
        word: json['word'] as String? ?? '',
        startMs: json['startMs'] as int? ?? 0,
      );
}

class TranscriptLine {
  const TranscriptLine({required this.index, required this.text});

  final int index;
  final String text;
}

class _RawCue {
  const _RawCue({
    required this.startMs,
    required this.endMs,
    required this.text,
    required this.wordIndex,
  });

  final int startMs;
  final int endMs;
  final String text;
  final int? wordIndex;
}

List<_RawCue> parseSrt(String source) {
  final normalized = source.replaceAll('\r\n', '\n').replaceAll('\r', '\n');
  final blocks = normalized.trim().split(RegExp(r'\n\s*\n'));
  final result = <_RawCue>[];

  for (final block in blocks) {
    final rows = block.split('\n');
    final timeRowIndex = rows.indexWhere((row) => row.contains('-->'));
    if (timeRowIndex < 0 || timeRowIndex + 1 >= rows.length) continue;
    final timing = RegExp(
            r'(\d{2}:\d{2}:\d{2}[,.]\d{3})\s*-->\s*(\d{2}:\d{2}:\d{2}[,.]\d{3})')
        .firstMatch(rows[timeRowIndex]);
    if (timing == null) continue;

    final markup = rows.skip(timeRowIndex + 1).join(' ').trim();
    if (markup.isEmpty) continue;
    final highlighted = RegExp(
      r'<(?:font\s+[^>]*color=["\x27]#[0-9A-Fa-f]{3,8}["\x27][^>]*|u)>(.*?)</(?:font|u)>',
      caseSensitive: false,
    ).firstMatch(markup);
    final before = highlighted == null
        ? ''
        : _stripMarkup(markup.substring(0, highlighted.start));
    final wordIndex =
        highlighted == null ? null : RegExp(r'\S+').allMatches(before).length;
    final text = _decodeEntities(_stripMarkup(markup))
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim();
    if (text.isEmpty) continue;
    result.add(
      _RawCue(
        startMs: _parseSrtTime(timing.group(1)!),
        endMs: _parseSrtTime(timing.group(2)!),
        text: text,
        wordIndex: wordIndex,
      ),
    );
  }
  result.sort((a, b) => a.startMs.compareTo(b.startMs));
  return result;
}

List<TranscriptLine> groupCues(List<_RawCue> rawCues) {
  final lines = <TranscriptLine>[];
  var previousCueText = '';
  for (final cue in rawCues) {
    if (lines.isEmpty || !_continuesSameLine(previousCueText, cue.text)) {
      lines.add(TranscriptLine(index: lines.length, text: cue.text));
    } else {
      lines[lines.length - 1] = TranscriptLine(
        index: lines.length - 1,
        text: cue.text,
      );
    }
    previousCueText = cue.text;
  }
  return lines;
}

bool _continuesSameLine(String previous, String current) {
  final previousWords = previous.toLowerCase().split(RegExp(r'\s+'));
  final currentWords = current.toLowerCase().split(RegExp(r'\s+'));
  final sharedPrefixLength = previousWords.length < currentWords.length
      ? previousWords.length
      : currentWords.length;
  if (sharedPrefixLength == 0) return false;
  for (var index = 0; index < sharedPrefixLength; index++) {
    if (previousWords[index] != currentWords[index]) return false;
  }
  return true;
}

int _parseSrtTime(String value) {
  final normalized = value.replaceAll(',', '.');
  final parts = normalized.split(RegExp(r'[:.]'));
  final hours = int.parse(parts[0]);
  final minutes = int.parse(parts[1]);
  final seconds = int.parse(parts[2]);
  final milliseconds = int.parse(parts[3]);
  return ((hours * 3600 + minutes * 60 + seconds) * 1000) + milliseconds;
}

String _stripMarkup(String value) => value.replaceAll(RegExp(r'<[^>]+>'), '');

String _decodeEntities(String value) => value
    .replaceAll('&amp;', '&')
    .replaceAll('&lt;', '<')
    .replaceAll('&gt;', '>')
    .replaceAll('&quot;', '"')
    .replaceAll('&#39;', "'");

Future<bool> confirmNextChapter(BuildContext context, String title) async {
  return await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: const Text('Chapter finished'),
          content: Text('Play the next chapter, “$title”?'),
          actions: [
            TextButton(
                onPressed: () => Navigator.pop(context, false),
                child: const Text('Stay here')),
            FilledButton(
                onPressed: () => Navigator.pop(context, true),
                child: const Text('Play next chapter')),
          ],
        ),
      ) ??
      false;
}

Future<String?> showWordCorrection(BuildContext context, String word) {
  final field = GlobalKey<FormFieldState<String>>();
  return showDialog<String>(
    context: context,
    builder: (context) {
      void save() {
        final state = field.currentState!;
        if (state.validate()) Navigator.pop(context, state.value!.trim());
      }

      return AlertDialog(
        scrollable: true,
        title: const Text('Correct transcript word'),
        content: TextFormField(
          key: field,
          initialValue: word,
          autofocus: true,
          textInputAction: TextInputAction.done,
          decoration: const InputDecoration(
              labelText: 'Word',
              helperText: 'Enter one word to keep its timing.'),
          autovalidateMode: AutovalidateMode.onUserInteractionIfError,
          validator: (value) {
            final candidate = value?.trim() ?? '';
            if (candidate.isEmpty) return 'Enter a word or choose Cancel.';
            if (RegExp(r'\s').hasMatch(candidate)) {
              return 'Enter a single word.';
            }
            return null;
          },
          onFieldSubmitted: (_) => save(),
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('Cancel')),
          FilledButton(onPressed: save, child: const Text('Save correction')),
        ],
      );
    },
  );
}

Future<WordBookmark?> showBookmarkEditor(
  BuildContext context,
  Iterable<WordBookmark> original,
  String Function(Duration) formatTime,
  Future<bool> Function(Set<WordBookmark>) save,
) {
  final draft = original.toList();
  final removed = <WordBookmark>{};
  var saving = false;
  var failed = false;
  return showDialog<WordBookmark>(
    context: context,
    barrierDismissible: false,
    builder: (context) => StatefulBuilder(
      builder: (context, update) => PopScope(
        canPop: !saving,
        child: AlertDialog(
          title: const Text('Bookmarked words'),
          content: SizedBox(
            width: 360,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (failed)
                    const Text(
                        'Could not save bookmarks. Check available storage and try again.')
                  else if (removed.isNotEmpty)
                    const Text(
                        'Save to remove marked bookmarks, or Close to discard changes.')
                  else if (draft.isEmpty)
                    const Text('No words bookmarked in this media yet.'),
                  for (final bookmark in draft)
                    ListTile(
                      title: Text(bookmark.word),
                      subtitle: Text(
                          'Line ${bookmark.lineIndex + 1} · ${formatTime(Duration(milliseconds: bookmark.startMs))}'),
                      trailing: IconButton(
                        tooltip: 'Remove bookmark',
                        icon: const Icon(Icons.bookmark_remove_outlined),
                        onPressed: saving
                            ? null
                            : () => update(() {
                                  removed.addAll(draft.where((item) =>
                                      item.lineIndex == bookmark.lineIndex &&
                                      item.wordIndex == bookmark.wordIndex));
                                  draft.removeWhere(removed.contains);
                                }),
                      ),
                      onTap: removed.isEmpty
                          ? () => Navigator.pop(context, bookmark)
                          : null,
                    ),
                ],
              ),
            ),
          ),
          actions: [
            TextButton(
                onPressed: saving ? null : () => Navigator.pop(context),
                child: const Text('Close')),
            FilledButton(
              onPressed: saving || removed.isEmpty
                  ? null
                  : () async {
                      update(() => saving = true);
                      final saved = await save(removed);
                      if (!context.mounted) return;
                      if (saved) {
                        Navigator.pop(context);
                      } else {
                        update(() {
                          saving = false;
                          failed = true;
                        });
                      }
                    },
              child: const Text('Save'),
            ),
          ],
        ),
      ),
    ),
  );
}

// The saved timestamp survives changes to line wrapping and transcript grouping.
({TranscriptCue word, TranscriptCue start})? bookmarkPlayback(
    WordBookmark bookmark, List<TranscriptCue> cues) {
  final matches = cues
      .where((cue) => cue.startMs == bookmark.startMs && cue.wordIndex != null);
  TranscriptCue? word;
  for (final cue in matches) {
    if (cue.lineIndex == bookmark.lineIndex &&
        cue.wordIndex == bookmark.wordIndex) {
      word = cue;
      break;
    }
    final words = cue.text.split(RegExp(r'\s+'));
    if (cue.wordIndex! < words.length &&
        words[cue.wordIndex!].toLowerCase() == bookmark.word.toLowerCase()) {
      word = cue;
    }
  }
  if (word == null) return null;
  var start = word;
  var count = 0;
  for (var i = cues.indexOf(word) - 1; i >= 0 && count < 3; i--) {
    final prior = cues[i];
    if (prior.wordIndex == null || start.startMs - prior.endMs > 1500) break;
    if (prior.startMs == start.startMs ||
        (prior.lineIndex == start.lineIndex &&
            prior.wordIndex == start.wordIndex)) {
      continue;
    }
    start = prior;
    count++;
  }
  return (word: word, start: start);
}

// A lazy list only mounts nearby rows. Narrow the scroll range using actual
// mounted rows, then align the exact word, even if its line wraps.
Future<bool> revealTranscriptWord(
  ScrollController controller,
  List<TranscriptLine> lines,
  int index,
  GlobalKey wordKey, {
  bool Function()? isCurrent,
  double alignment = 0.5,
  Duration duration = Duration.zero,
  GlobalKey? spokenWordKey,
}) async {
  var lower = 0.0;
  var upper = double.infinity;
  for (var attempt = 0; attempt < 24; attempt++) {
    await WidgetsBinding.instance.endOfFrame;
    if (isCurrent?.call() == false ||
        !controller.hasClients ||
        index >= lines.length) {
      return false;
    }
    final row = wordKey.currentContext;
    if (row != null && row.mounted) {
      final height = controller.position.viewportDimension;
      final tall = (row.findRenderObject() as RenderBox).size.height > height;
      final target = tall ? spokenWordKey?.currentContext ?? row : row;
      await Scrollable.ensureVisible(target,
          alignment: tall && target == row ? 0 : alignment,
          duration: duration,
          curve: Curves.easeInOutCubic);
      if (isCurrent?.call() == false) return false;
      await WidgetsBinding.instance.endOfFrame;
      if (isCurrent?.call() == false || !controller.hasClients) return false;
      if (!target.mounted) continue;
      final box = target.findRenderObject() as RenderBox;
      final viewport = RenderAbstractViewport.of(box);
      final top = box.localToGlobal(Offset.zero, ancestor: viewport).dy;
      if (top >= -1 && top + box.size.height.clamp(0, height) <= height + 1) {
        return true;
      }
      continue;
    }
    final first = lines
        .indexWhere((line) => GlobalObjectKey(line).currentContext != null);
    if (first < 0) return false;
    final position = controller.position;
    if (first < index) {
      lower = position.pixels;
    } else {
      upper = position.pixels;
    }
    final limit = upper.clamp(0.0, position.maxScrollExtent);
    final next =
        attempt == 0 ? limit * index / lines.length : (lower + limit) / 2;
    controller.jumpTo(next.clamp(0.0, position.maxScrollExtent));
  }
  return false;
}

class CompactTimingControl extends StatelessWidget {
  const CompactTimingControl(
      {super.key, required this.offsetMs, required this.onChanged});

  final int offsetMs;
  final ValueChanged<int> onChanged;

  @override
  Widget build(BuildContext context) => Row(
        children: [
          IconButton(
            tooltip: 'Delay highlight by 30 ms',
            onPressed: offsetMs <= -10000
                ? null
                : () => onChanged((offsetMs - 30).clamp(-10000, 10000)),
            icon: const Icon(Icons.remove),
          ),
          Expanded(
              child: Slider(
            min: -10000,
            max: 10000,
            divisions: 200,
            value: offsetMs.toDouble(),
            label: _formatSyncOffset(offsetMs),
            onChanged: (value) => onChanged(value.round()),
          )),
          IconButton(
            tooltip: 'Advance highlight by 30 ms',
            onPressed: offsetMs >= 10000
                ? null
                : () => onChanged((offsetMs + 30).clamp(-10000, 10000)),
            icon: const Icon(Icons.add),
          ),
        ],
      );
}

// Allow only one outstanding platform read per uninterrupted playback period.
// An old reply must never release the lock held by a newer read.
class PlaybackPositionReads {
  Object? _pending;

  void invalidate() => _pending = null;

  Future<Duration?> read(Future<Duration?> Function() getPosition) async {
    if (_pending != null) return null;
    final request = Object();
    _pending = request;
    try {
      final position = await getPosition();
      return identical(_pending, request) ? position : null;
    } finally {
      if (identical(_pending, request)) _pending = null;
    }
  }
}
