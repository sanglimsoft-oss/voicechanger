import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:voicechanger_core/voicechanger_core.dart';

import '../../core/l10n.dart';
import '../../data/library.dart';
import '../../data/providers.dart';
import '../common.dart';
import 'trim_page.dart';

/// Picks an effect, adjusts it, listens and saves.
class EffectsPage extends ConsumerStatefulWidget {
  const EffectsPage({super.key, required this.recordingId});

  final String recordingId;

  @override
  ConsumerState<EffectsPage> createState() => _EffectsPageState();
}

class _EffectsPageState extends ConsumerState<EffectsPage> {
  var _preset = 'original';
  var _controls = VoiceControls();
  var _busy = false;
  late final Playing _playing = ref.read(playingProvider.notifier);

  @override
  void initState() {
    super.initState();
    _playing; // Read now; ref cannot be used in dispose.
  }

  @override
  void dispose() {
    final playing = _playing;
    // Providers must not change while the tree is being torn down.
    scheduleMicrotask(playing.stop);
    super.dispose();
  }

  EffectChain get _chain => EffectChain([
    for (final p in effectPresets)
      if (p.id == _preset) ...p.chain.steps,
    ..._controls.toChain().steps,
  ]);

  /// The WAV for the current settings, rendered once. Preview and saved file
  /// both come from it, so they sound the same.
  Future<String> _render(Recording recording) async {
    final chain = _chain;
    if (chain.steps.isEmpty) return recording.path;
    final store = ref.read(storeProvider);
    final c = _controls;
    final path = store.cachePath(
      '${recording.id}_${_preset}_${c.semitones}_${c.speed}_${c.reverb}.wav',
    );
    if (!File(path).existsSync()) {
      await ref.read(processorProvider).render(recording.path, chain, path);
    }
    return path;
  }

  Future<void> _run(Future<void> Function() work) async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      await work();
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

  Future<void> _play(Recording recording) => _run(() async {
    await _playing.stop();
    final path = await _render(recording);
    if (mounted) await _playing.play(path);
  });

  Future<void> _save(Recording recording) => _run(() async {
    // Read before waiting: the result is kept even if the page is closed.
    final library = ref.read(libraryProvider.notifier);
    final codec = ref.read(codecProvider);
    await _playing.stop();
    final wav = await _render(recording);
    if (!mounted) return;
    final store = ref.read(storeProvider);
    final export = Export(
      path: store.exportPath('${store.newId()}.m4a'),
      effect: _preset,
      createdAt: DateTime.now(),
    );
    await codec.encodeM4a(wav, export.path);
    library.addExport(recording.id, export);
    if (!mounted) return;
    showExportActions(context, ref, recording, export);
  });

  @override
  Widget build(BuildContext context) {
    final recording = ref
        .watch(libraryProvider)
        .where((r) => r.id == widget.recordingId)
        .firstOrNull;
    if (recording == null) return Scaffold(appBar: AppBar());
    final playing = ref.watch(playingProvider) != null;
    return Scaffold(
      appBar: AppBar(
        title: Text(recording.name, overflow: TextOverflow.ellipsis),
        actions: [
          IconButton(
            tooltip: context.t('Trim', '잘라내기'),
            icon: const Icon(Icons.content_cut),
            onPressed: _busy
                ? null
                : () async {
                    await _playing.stop();
                    if (!context.mounted) return;
                    final id = await Navigator.of(context).push(
                      MaterialPageRoute<String>(
                        builder: (_) => TrimPage(recording: recording),
                      ),
                    );
                    if (id == null || !context.mounted) return;
                    Navigator.of(context).pushReplacement(
                      MaterialPageRoute<void>(
                        builder: (_) => EffectsPage(recordingId: id),
                      ),
                    );
                  },
          ),
        ],
      ),
      body: SafeArea(
        child: Column(
          children: [
            SizedBox(
              height: 4,
              child: _busy ? const LinearProgressIndicator() : null,
            ),
            Expanded(
              child: ListView(
                padding: const EdgeInsets.all(16),
                children: [
                  Wrap(
                    spacing: 8,
                    runSpacing: 4,
                    children: [
                      for (final id in [
                        'original',
                        ...effectPresets.map((p) => p.id),
                      ])
                        ChoiceChip(
                          key: Key('effect-$id'),
                          label: Text(effectName(context, id)),
                          selected: id == _preset,
                          onSelected: _busy
                              ? null
                              : (_) {
                                  setState(() => _preset = id);
                                  _play(recording);
                                },
                        ),
                    ],
                  ),
                  const SizedBox(height: 16),
                  Text(
                    context.t('Fine tune', '직접 조절'),
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                  _slider(
                    context.t('Pitch', '음높이'),
                    '${_controls.semitones > 0 ? '+' : ''}'
                    '${_controls.semitones.round()}',
                    _controls.semitones,
                    VoiceControls.minSemitones,
                    VoiceControls.maxSemitones,
                    24,
                    (v) => _controls.copyWith(semitones: v.roundToDouble()),
                  ),
                  _slider(
                    context.t('Speed', '속도'),
                    '${_controls.speed.toStringAsFixed(1)}x',
                    _controls.speed,
                    VoiceControls.minSpeed,
                    VoiceControls.maxSpeed,
                    15,
                    (v) => _controls.copyWith(speed: (v * 10).round() / 10),
                  ),
                  _slider(
                    context.t('Reverb', '울림'),
                    '${(_controls.reverb * 100).round()}%',
                    _controls.reverb,
                    0,
                    1,
                    10,
                    (v) => _controls.copyWith(reverb: (v * 10).round() / 10),
                  ),
                  Align(
                    alignment: AlignmentDirectional.centerEnd,
                    child: TextButton(
                      onPressed: _busy
                          ? null
                          : () {
                              _playing.stop();
                              setState(() => _controls = VoiceControls());
                            },
                      child: Text(context.t('Reset', '초기화')),
                    ),
                  ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
              child: Row(
                children: [
                  Expanded(
                    child: FilledButton.tonalIcon(
                      key: const Key('play'),
                      onPressed: _busy
                          ? null
                          : playing
                          ? _playing.stop
                          : () => _play(recording),
                      icon: Icon(playing ? Icons.stop : Icons.play_arrow),
                      label: Text(
                        playing
                            ? context.t('Stop', '정지')
                            : context.t('Play', '재생'),
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: FilledButton.icon(
                      key: const Key('save'),
                      onPressed: _busy ? null : () => _save(recording),
                      icon: const Icon(Icons.save_outlined),
                      label: Text(context.t('Save', '저장')),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _slider(
    String label,
    String shown,
    double value,
    double min,
    double max,
    int divisions,
    VoiceControls Function(double) apply,
  ) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Padding(
        padding: const EdgeInsets.only(top: 8),
        child: Text('$label  $shown'),
      ),
      Slider(
        value: value,
        min: min,
        max: max,
        divisions: divisions,
        label: shown,
        onChanged: _busy
            ? null
            : (v) {
                _playing.stop();
                setState(() => _controls = apply(v));
              },
      ),
    ],
  );
}
