part of 'main.dart';

enum _Section { text, highlighting, playback, transcription }

class ReadingSettings {
  const ReadingSettings({
    this.appearance = ReadingTheme.standard,
    this.themes = const {},
    this.offset = 0,
    this.backgroundPlayback = false,
    this.playAfterJump = false,
    this.pageByPage = false,
    this.model = 'small',
    this.language = 'en',
    this.maxWordsPerLine = 6,
  });
  final ReadingTheme appearance;
  final Map<String, ReadingTheme> themes;
  final int offset;
  final bool backgroundPlayback;
  final bool playAfterJump;
  final bool pageByPage;
  final String model, language;
  final int maxWordsPerLine;
}

/// All tabs and the compact toolbar edit one draft. Only timing is applied
/// to the playing transcript before Save, and the reader rolls it back on Cancel.
class ReadingSettingsDialog extends StatefulWidget {
  const ReadingSettingsDialog(
      {super.key,
      required this.initial,
      required this.onTimingChanged,
      required this.previewLabel,
      this.transcription = false,
      this.showThemes = false});
  final ReadingSettings initial;
  final ValueChanged<int> onTimingChanged;
  final String Function(int) previewLabel;
  final bool transcription, showThemes;

  @override
  State<ReadingSettingsDialog> createState() => _ReadingSettingsDialogState();
}

class _ReadingSettingsDialogState extends State<ReadingSettingsDialog> {
  late ReadingTheme look = widget.initial.appearance;
  late final themes = Map.of(widget.initial.themes);
  late int offset = widget.initial.offset;
  late bool backgroundPlayback = widget.initial.backgroundPlayback;
  late bool playAfterJump = widget.initial.playAfterJump;
  late bool pageByPage = widget.initial.pageByPage;
  late String model = widget.initial.model;
  late String language = widget.initial.language;
  late int maxWordsPerLine = widget.initial.maxWordsPerLine;
  int languageReset = 0;
  bool compact = false;
  _Section section = _Section.text;

  void save() => Navigator.pop(
      context,
      ReadingSettings(
          appearance: look,
          themes: themes,
          offset: offset,
          backgroundPlayback: backgroundPlayback,
          playAfterJump: playAfterJump,
          pageByPage: pageByPage,
          model: model,
          language: language,
          maxWordsPerLine: maxWordsPerLine));

  void changeOffset(int value) {
    setState(() => offset = value);
    widget.onTimingChanged(value);
  }

  void resetSection() {
    const defaults = ReadingSettings();
    final standard = defaults.appearance;
    setState(() {
      switch (section) {
        case _Section.text:
          pageByPage = defaults.pageByPage;
          look = look.copyWith(
              size: standard.size,
              matchSizes: standard.matchSizes,
              justify: standard.justify);
        case _Section.highlighting:
          look = look.copyWith(
              background: standard.background,
              previous: standard.previous,
              current: standard.current,
              future: standard.future,
              highlight: standard.highlight,
              keepRead: standard.keepRead,
              hideSpoken: standard.hideSpoken);
          offset = defaults.offset;
        case _Section.playback:
          backgroundPlayback = defaults.backgroundPlayback;
          playAfterJump = defaults.playAfterJump;
        case _Section.transcription:
          model = defaults.model;
          language = defaults.language;
          maxWordsPerLine = defaults.maxWordsPerLine;
          languageReset++;
      }
    });
    if (section == _Section.highlighting) widget.onTimingChanged(offset);
  }

  @override
  Widget build(BuildContext context) {
    if (compact) return compactToolbar();
    final tabs = [
      const Tab(text: 'Text'),
      const Tab(text: 'Highlighting'),
      const Tab(text: 'Playback'),
      if (widget.transcription) const Tab(text: 'Transcription'),
    ];
    final appearanceTab =
        section == _Section.text || section == _Section.highlighting;
    return Dialog(
        insetPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 16),
        clipBehavior: Clip.antiAlias,
        child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 510, maxHeight: 780),
            child: LayoutBuilder(builder: (context, bounds) {
              final scrollTabs = bounds.maxWidth <
                  (widget.transcription ? 420 : 292) *
                      MediaQuery.textScalerOf(context).scale(14) /
                      14;
              final pinPreview = appearanceTab &&
                  bounds.maxHeight >= 590 &&
                  MediaQuery.textScalerOf(context).scale(14) <= 17 &&
                  MediaQuery.textScalerOf(context).scale(look.size) <= 48;
              return Column(children: [
                Padding(
                    padding: const EdgeInsets.fromLTRB(20, 8, 8, 0),
                    child: Row(children: [
                      Expanded(
                          child: Text('Reading settings',
                              style: Theme.of(context).textTheme.titleLarge)),
                      IconButton(
                          tooltip: 'Minimize settings to preview transcript',
                          onPressed: () => setState(() => compact = true),
                          icon: const Icon(Icons.circle_outlined)),
                    ])),
                DefaultTabController(
                    length: tabs.length,
                    initialIndex: section.index,
                    child: TabBar(
                        tabs: tabs,
                        isScrollable: scrollTabs,
                        tabAlignment:
                            scrollTabs ? TabAlignment.start : TabAlignment.fill,
                        labelPadding: EdgeInsets.symmetric(
                            horizontal: scrollTabs ? 12 : 2),
                        onTap: (index) {
                          FocusScope.of(context).unfocus();
                          setState(() => section = _Section.values[index]);
                        })),
                if (pinPreview)
                  Padding(
                      padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
                      child: preview()),
                Expanded(
                    child: SingleChildScrollView(
                        key: ValueKey(section),
                        padding: const EdgeInsets.symmetric(
                            horizontal: 18, vertical: 12),
                        child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              if (appearanceTab && !pinPreview) preview(),
                              ...switch (section) {
                                _Section.text => textOptions(),
                                _Section.highlighting => highlightOptions(),
                                _Section.playback => playbackOptions(),
                                _Section.transcription =>
                                  transcriptionOptions(),
                              },
                              const SizedBox(height: 12),
                              Align(
                                  alignment: Alignment.centerLeft,
                                  child: TextButton.icon(
                                      onPressed: resetSection,
                                      icon: const Icon(Icons.restore, size: 18),
                                      label: Text(
                                          'Reset ${section.name} defaults'))),
                            ]))),
                const Divider(height: 1),
                Padding(
                    padding: const EdgeInsets.all(12),
                    child: OverflowBar(
                        alignment: MainAxisAlignment.end,
                        spacing: 10,
                        children: [
                          TextButton(
                              onPressed: () => Navigator.pop(context),
                              child: const Text('Cancel')),
                          FilledButton(
                              onPressed: save,
                              child: const Text('Save settings')),
                        ])),
              ]);
            })));
  }

  Widget choice(String title, String first, String second, bool value,
      ValueChanged<bool> select) {
    return Padding(
        padding: const EdgeInsets.only(top: 12, bottom: 4),
        child:
            Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Text(title, style: Theme.of(context).textTheme.titleSmall),
          const SizedBox(height: 6),
          SegmentedButton<bool>(
              direction: MediaQuery.textScalerOf(context).scale(14) > 18 &&
                      MediaQuery.sizeOf(context).width < 440
                  ? Axis.vertical
                  : Axis.horizontal,
              expandedInsets: EdgeInsets.zero,
              style: SegmentedButton.styleFrom(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 6, vertical: 8),
                  minimumSize: const Size(0, 46)),
              showSelectedIcon: false,
              segments: [
                ButtonSegment(
                    value: false,
                    label: Text(first, textAlign: TextAlign.center)),
                ButtonSegment(
                    value: true,
                    label: Text(second, textAlign: TextAlign.center)),
              ],
              selected: {value},
              onSelectionChanged: (v) => select(v.single)),
        ]));
  }

  List<Widget> textOptions() => [
        if (widget.showThemes) themeLibrary(),
        Text('Text size  ${look.size.round()}',
            style: Theme.of(context).textTheme.titleSmall),
        Slider(
            min: 20,
            max: 48,
            divisions: 28,
            value: look.size,
            label: look.size.round().toString(),
            onChanged: (v) => setState(() => look = look.copyWith(size: v))),
        choice('Auto-scroll', 'Keep near top', 'Page by page', pageByPage,
            (value) => setState(() => pageByPage = value)),
        if (pageByPage)
          Text(
              'Lines stay the same size. Text glides up as the highlight nears the bottom.',
              style: Theme.of(context).textTheme.bodySmall)
        else
          choice(
              'Line sizes',
              'All equal',
              'Larger current line',
              !look.matchSizes,
              (v) => setState(() => look = look.copyWith(matchSizes: !v))),
        choice('Alignment', 'Left aligned', 'Justified', look.justify,
            (v) => setState(() => look = look.copyWith(justify: v))),
        const SizedBox(height: 8),
        if (!widget.showThemes) themeLibrary(),
      ];

  Widget themeLibrary() => ThemeLibrary(
      initiallyExpanded: widget.showThemes,
      themes: themes,
      update: setState,
      current: look,
      apply: (theme) => setState(() => look = theme));

  List<Widget> highlightOptions() => [
        choice('Current line', 'One color', 'Word by word', !look.hideSpoken,
            (v) => setState(() => look = look.copyWith(hideSpoken: !v))),
        Text(
            look.hideSpoken
                ? 'The current line still follows the audio.'
                : 'With word timing, each spoken word stays highlighted until the line ends.',
            style: Theme.of(context).textTheme.bodySmall),
        choice(
            'Previous lines',
            'Custom color',
            'Highlight color',
            look.keepRead,
            (v) => setState(() => look = look.copyWith(keepRead: v))),
        colors(),
        const Divider(),
        Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Text('Highlight timing  ${_formatSyncOffset(offset)}',
                  style: Theme.of(context).textTheme.titleSmall),
              TextButton(
                  onPressed: () => changeOffset(0), child: const Text('Reset')),
            ]),
        CompactTimingControl(
            offsetMs: offset, onChanged: changeOffset, stepMs: 5),
        const Text(
            'Tap + if the voice is ahead, or − if the highlight is ahead.'),
        const SizedBox(height: 6),
        Text(widget.previewLabel(offset),
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: Theme.of(context).textTheme.bodySmall),
      ];

  List<Widget> playbackOptions() => [
        choice(
            'After a word or sentence jump',
            'Stay paused',
            'Play immediately',
            playAfterJump,
            (value) => setState(() => playAfterJump = value)),
        SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('Play in background'),
            subtitle: Text(backgroundPlayback
                ? (Platform.isAndroid
                    ? 'Control audio from notifications and the lock screen while listening.'
                    : 'Audio continues when you leave the app.')
                : 'Audio pauses when you leave and resumes when you return.'),
            value: backgroundPlayback,
            onChanged: (v) => setState(() => backgroundPlayback = v)),
      ];

  List<Widget> transcriptionOptions() => [
        const Text(
          'Whisper runs on this Mac. '
          'Models download on first use.',
        ),
        const SizedBox(height: 14),
        DropdownButtonFormField<String>(
          key: ValueKey(model),
          initialValue: model,
          decoration: const InputDecoration(labelText: 'Whisper model'),
          items: const ['tiny', 'base', 'small', 'medium', 'large']
              .map((value) => DropdownMenuItem(
                    value: value,
                    child: Text(value),
                  ))
              .toList(),
          onChanged: (value) {
            if (value != null) {
              setState(() => model = value);
            }
          },
        ),
        TextFormField(
          key: ValueKey(languageReset),
          initialValue: language,
          decoration: const InputDecoration(
            labelText: 'Language',
            helperMaxLines: 2,
            helperText: 'Use a code such as en, or enter auto for detection.',
          ),
          onChanged: (value) => language = value,
        ),
        DropdownButtonFormField<int>(
          key: ValueKey(maxWordsPerLine),
          initialValue: maxWordsPerLine,
          decoration:
              const InputDecoration(labelText: 'Maximum words per line'),
          items: List.generate(12, (index) => index + 1)
              .map((value) => DropdownMenuItem(
                    value: value,
                    child: Text('$value words'),
                  ))
              .toList(),
          onChanged: (value) {
            if (value != null) {
              setState(() => maxWordsPerLine = value);
            }
          },
        ),
        const SizedBox(height: 12),
        colorRow('srt-highlight-color', 'Shared highlight color',
            look.highlight, (v) => look.copyWith(highlight: v)),
        const Text(
            'This also changes the reader. Reset this color in Highlighting.'),
      ];

  Widget colors() => ExpansionTile(
          tilePadding: EdgeInsets.zero,
          leading: const Icon(Icons.color_lens_outlined),
          title: const Text('Customize colors'),
          children: [
            TextButton(
              onPressed: () {
                const violet = ReadingTheme.standard;
                setState(() => look = look.copyWith(
                    background: violet.background,
                    previous: violet.previous,
                    current: violet.current,
                    future: violet.future,
                    highlight: violet.highlight));
              },
              child: const Text('Use Violet palette'),
            ),
            colorRow('background-color', 'Background', look.background,
                (v) => look.copyWith(background: v)),
            if (!look.keepRead)
              colorRow('previous-line-color', 'Previous lines', look.previous,
                  (v) => look.copyWith(previous: v)),
            colorRow('current-line-color', 'Current line', look.current,
                (v) => look.copyWith(current: v)),
            colorRow('future-line-color', 'Future lines', look.future,
                (v) => look.copyWith(future: v)),
            if (!look.hideSpoken || look.keepRead)
              colorRow('word-highlight-color', 'Highlight', look.highlight,
                  (v) => look.copyWith(highlight: v)),
          ]);

  Widget colorRow(String key, String label, String hex,
          ReadingTheme Function(String) edit) =>
      ListTile(
          key: ValueKey(key),
          contentPadding: EdgeInsets.zero,
          title: Text(label),
          trailing: Container(
              width: 34,
              height: 34,
              decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: _colorFromHex(hex),
                  border: Border.all(color: Colors.white60))),
          onTap: () => showColorPalette(
              context, hex, (value) => setState(() => look = edit(value))));

  Widget preview() {
    final active = _colorFromHex(look.current);
    final read = look.hideSpoken ? active : _colorFromHex(look.highlight);
    final size = look.size;
    final other = size * (pageByPage || look.matchSizes ? 1 : 25 / 31);
    return Container(
        width: double.infinity,
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        decoration: BoxDecoration(
            color: _colorFromHex(look.background),
            borderRadius: BorderRadius.circular(14)),
        child:
            Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Text('It was late.',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                  fontSize: other,
                  fontWeight: pageByPage ? FontWeight.w700 : FontWeight.w600,
                  color: _colorFromHex(
                      look.keepRead ? look.highlight : look.previous))),
          Text.rich(
              TextSpan(children: [
                TextSpan(text: 'We ', style: TextStyle(color: read)),
                TextSpan(
                    text: 'walked',
                    style: TextStyle(
                        color: read,
                        backgroundColor:
                            look.hideSpoken ? null : const Color(0x33645CBB))),
                const TextSpan(text: ' along the river.'),
              ]),
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              textAlign: look.justify ? TextAlign.justify : TextAlign.start,
              style: TextStyle(
                  fontSize: size, fontWeight: FontWeight.w700, color: active)),
          Text('Stars rose.',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                  fontSize: other,
                  fontWeight: pageByPage ? FontWeight.w700 : FontWeight.w600,
                  color: _colorFromHex(look.future))),
        ]));
  }

  Widget compactToolbar() => Align(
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
                          onPressed: () => setState(
                            () => compact = false,
                          ),
                          icon: const Icon(Icons.tune),
                        ),
                        Expanded(
                          child: CompactTimingControl(
                            offsetMs: offset,
                            onChanged: changeOffset,
                          ),
                        ),
                      ],
                    ),
                    Row(
                      children: [
                        Text(_formatSyncOffset(offset)),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            widget.previewLabel(offset),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: Theme.of(context).textTheme.bodySmall,
                          ),
                        ),
                        IconButton(
                          tooltip: 'Cancel settings',
                          onPressed: () => Navigator.pop(context),
                          icon: const Icon(Icons.close),
                        ),
                        IconButton.filledTonal(
                          tooltip: 'Save settings',
                          onPressed: save,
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
      );
}
