import 'dart:convert';
import 'dart:io';

class TranscriptionSettings {
  const TranscriptionSettings({
    required this.model,
    required this.language,
    required this.highlightColor,
    required this.maxWordsPerLine,
  });

  final String model;
  final String language;
  final String highlightColor;
  final int maxWordsPerLine;
}

class WhisperTranscriptionService {
  Process? _process;
  final Set<Process> _cancelledProcesses = {};

  Future<File?> transcribe({
    required String helperExecutable,
    required String mediaPath,
    required String modelDirectory,
    required TranscriptionSettings settings,
    required void Function(String line) onOutput,
  }) async {
    final outputDirectory = await Directory.systemTemp.createTemp(
      'immersive-reading-transcription-',
    );
    final arguments = <String>[
      mediaPath,
      '--model',
      settings.model,
      if (settings.language.isNotEmpty &&
          settings.language.toLowerCase() != 'auto') ...[
        '--language',
        settings.language,
      ],
      '--word_timestamps',
      'True',
      '--highlight_words',
      'True',
      '--output_format',
      'srt',
      '--max_words_per_line',
      settings.maxWordsPerLine.toString(),
      '--output_dir',
      outputDirectory.path,
      '--model_dir',
      modelDirectory,
    ];

    try {
      final process = await Process.start(helperExecutable, arguments);
      _process = process;
      final stderrLines = <String>[];
      final stdoutDone = process.stdout
          .transform(utf8.decoder)
          .transform(const LineSplitter())
          .listen(onOutput)
          .asFuture<void>();
      final stderrDone = process.stderr
          .transform(utf8.decoder)
          .transform(const LineSplitter())
          .listen((line) {
        stderrLines.add(line);
        if (stderrLines.length > 40) stderrLines.removeAt(0);
        onOutput(line);
      }).asFuture<void>();
      final exitCode = await process.exitCode;
      await Future.wait([stdoutDone, stderrDone]);
      if (identical(_process, process)) _process = null;

      if (_cancelledProcesses.remove(process)) {
        await outputDirectory.delete(recursive: true);
        return null;
      }

      if (exitCode != 0) {
        final diagnostic = stderrLines.isEmpty
            ? ''
            : '\nHelper stderr:\n${stderrLines.join('\n')}';
        throw ProcessException(
          helperExecutable,
          arguments,
          'Whisper helper exited with status $exitCode.$diagnostic',
          exitCode,
        );
      }

      final mediaName = mediaPath.split(Platform.pathSeparator).last;
      final extensionIndex = mediaName.lastIndexOf('.');
      final mediaStem = extensionIndex > 0
          ? mediaName.substring(0, extensionIndex)
          : mediaName;
      final whisperOutput = File('${outputDirectory.path}/$mediaStem.srt');
      if (!await whisperOutput.exists()) {
        throw const FormatException(
            'Whisper completed without creating an SRT file.');
      }

      final source = await whisperOutput.readAsString();
      final colored = source
          .replaceAll(RegExp(r'<u>', caseSensitive: false),
              '<font color="${settings.highlightColor}">')
          .replaceAll(RegExp(r'</u>', caseSensitive: false), '</font>');
      final result = File('${outputDirectory.path}/${mediaStem}_color.srt');
      await result.writeAsString(colored, flush: true);
      return result;
    } catch (_) {
      await outputDirectory.delete(recursive: true);
      rethrow;
    }
  }

  Future<void> cancel() async {
    final process = _process;
    _process = null;
    if (process != null) {
      _cancelledProcesses.add(process);
      process.kill(ProcessSignal.sigterm);
      await process.exitCode;
    }
  }
}
