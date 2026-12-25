import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:sanglimsoft_design/sanglimsoft_design.dart';
import 'package:voicechanger_core/voicechanger_core.dart';

import '../../core/l10n.dart';
import '../../data/library.dart';
import '../../data/providers.dart';
import '../common.dart';

/// Cuts the start and end. The result is a new recording; the original stays.
/// Pops with the new recording's id.
class TrimPage extends ConsumerStatefulWidget {
  const TrimPage({super.key, required this.recording});

  final Recording recording;

  @override
  ConsumerState<TrimPage> createState() => _TrimPageState();
}

class _TrimPageState extends ConsumerState<TrimPage> {
  var _range = const RangeValues(0, 1);
  var _peaks = <Peak>[];
  var _busy = false;
  late final Playing _playing = ref.read(playingProvider.notifier);

  @override
  void initState() {
    super.initState();
    _playing;
    _load();
  }

  @override
  void dispose() {
    final playing = _playing;
    // Providers must not change while the tree is being torn down.
    scheduleMicrotask(playing.stop);
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final peaks = await ref
          .read(processorProvider)
          .peaks(widget.recording.path, 80);
      if (mounted) setState(() => _peaks = peaks);
    } on Object {
      // The sliders still work without a waveform.
    }
  }

  Duration _at(double fraction) => widget.recording.duration * fraction;

  bool get _longEnough =>
      _at(_range.end - _range.start) >= const Duration(milliseconds: 300);

  Future<void> _apply({required bool save}) async {
    final suffix = context.t('(trimmed)', '(자름)');
    setState(() => _busy = true);
    try {
      final library = ref.read(libraryProvider.notifier);
      await _playing.stop();
      if (!mounted) return;
      final store = ref.read(storeProvider);
      // A new name each time: the player keeps what it loaded from a path.
      final path = save
          ? store.recordingPath('${store.newId()}.wav')
          : store.cachePath('${widget.recording.id}_trim_${store.newId()}.wav');
      final result = await ref
          .read(processorProvider)
          .cut(widget.recording.path, _range.start, _range.end, path);
      if (!save) {
        if (mounted) await _playing.play(path);
        return;
      }
      // Kept even if the page was closed while cutting.
      final added = library.add(
        '${widget.recording.name} $suffix',
        path,
        result.duration,
      );
      if (mounted) Navigator.pop(context, added.id);
    } on Object {
      if (mounted) {
        showMessage(
          context,
          context.t('Could not process the audio.', '소리를 처리하지 못했습니다.'),
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final enabled = !_busy && _longEnough;
    return Scaffold(
      appBar: AppBar(title: Text(context.t('Trim', '잘라내기'))),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(SlGap.m),
          children: [
            HeroNumber(formatDuration(_at(_range.end - _range.start))),
            const SizedBox(height: SlGap.m),
            WaveformPanel(_peaks, start: _range.start, end: _range.end),
            RangeSlider(
              values: _range,
              onChanged: _busy
                  ? null
                  : (v) {
                      _playing.stop();
                      setState(() => _range = v);
                    },
            ),
            Text(
              '${formatDuration(_at(_range.start))} – '
              '${formatDuration(_at(_range.end))}',
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: SlGap.l),
            FilledButton.tonalIcon(
              onPressed: enabled ? () => _apply(save: false) : null,
              icon: const Icon(Icons.play_arrow),
              label: Text(context.t('Play selection', '선택 구간 재생')),
            ),
            const SizedBox(height: SlGap.s),
            FilledButton(
              onPressed: enabled ? () => _apply(save: true) : null,
              child: Text(context.t('Save as new recording', '새 녹음으로 저장')),
            ),
          ],
        ),
      ),
    );
  }
}
