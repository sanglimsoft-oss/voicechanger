import 'dart:async';
import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:sanglimsoft_design/sanglimsoft_design.dart';
import 'package:voicechanger_core/voicechanger_core.dart';

import '../../audio/devices.dart';
import '../../core/l10n.dart';
import '../../data/library.dart';
import '../../data/providers.dart';
import '../common.dart';
import '../effects/effects_page.dart';

class RecordPage extends ConsumerStatefulWidget {
  const RecordPage({super.key, this.onRecording});

  /// Told when a recording starts and ends.
  final ValueChanged<bool>? onRecording;

  @override
  ConsumerState<RecordPage> createState() => _RecordPageState();
}

class _RecordPageState extends ConsumerState<RecordPage> {
  static const _bars = 60;

  final _levels = <Peak>[];

  /// Ticks with every chunk, so only the clock and the waveform rebuild.
  final _meter = ValueNotifier(0);
  VoiceRecorder? _recorder;
  StreamSubscription<Uint8List>? _data;
  StreamSubscription<bool>? _state;
  RandomAccessFile? _file;
  String? _pcmPath;
  var _bytes = 0;
  var _recording = false;
  var _paused = false;
  var _busy = false;
  var _denied = false;

  @override
  void dispose() {
    _data?.cancel();
    _state?.cancel();
    if (_recording) _recorder?.stop();
    // The PCM file stays and is recovered at the next start.
    _file?.closeSync();
    _file = null;
    _meter.dispose();
    super.dispose();
  }

  Future<void> _start() async {
    setState(() => _busy = true);
    try {
      await ref.read(playingProvider.notifier).stop();
      final recorder = ref.read(recorderProvider);
      _recorder = recorder;
      if (!await recorder.hasPermission()) {
        if (mounted) setState(() => _denied = true);
        return;
      }
      final store = ref.read(storeProvider);
      final path = store.recordingPath('${store.newId()}.pcm');
      final stream = await recorder.start();
      if (!mounted) {
        await recorder.stop();
        return;
      }
      _pcmPath = path;
      _file = File(path).openSync(mode: FileMode.write);
      _bytes = 0;
      _levels.clear();
      _data = stream.listen(_add);
      _state = recorder.paused.listen((paused) {
        if (mounted) setState(() => _paused = paused);
      });
      setState(() {
        _recording = true;
        _paused = false;
        _denied = false;
      });
      widget.onRecording?.call(true);
    } on Object {
      if (mounted) {
        showMessage(
          context,
          context.t('Could not start recording.', '녹음을 시작하지 못했습니다.'),
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  void _add(Uint8List chunk) {
    final file = _file;
    if (file == null) return;
    file.writeFromSync(chunk);
    _bytes += chunk.length;
    final samples = ByteData.sublistView(chunk);
    var peak = 0;
    for (var i = 0; i + 1 < chunk.length; i += 2) {
      peak = math.max(peak, samples.getInt16(i, Endian.little).abs());
    }
    _levels.add((min: -peak / 32768, max: peak / 32768));
    if (_levels.length > _bars) _levels.removeAt(0);
    if (mounted) _meter.value = _bytes;
    if (_bytes >= maxRecordBytes) _stop();
  }

  Future<void> _stop() async {
    if (!_recording) return;
    setState(() {
      _recording = false;
      _busy = true;
    });
    widget.onRecording?.call(false);
    final name = _newName(context.t('Recording', '녹음'));
    try {
      await _recorder?.stop();
    } on Object {
      // What reached the file is still kept.
    }
    // Not awaited: cancelling takes effect at once.
    unawaited(_data?.cancel());
    unawaited(_state?.cancel());
    _file?.closeSync();
    _file = null;
    if (!mounted) return;
    ({String path, Duration duration})? done;
    var failed = false;
    try {
      done = ref.read(storeProvider).finishPcm(_pcmPath!);
    } on Object {
      // The PCM file stays and is recovered at the next start.
      failed = true;
    }
    setState(() {
      _busy = false;
      _bytes = 0;
      _levels.clear();
    });
    if (done == null) {
      showMessage(
        context,
        failed
            ? context.t('Could not save the recording.', '녹음을 저장하지 못했습니다.')
            : context.t('Too short to save.', '너무 짧아 저장하지 않았습니다.'),
      );
      return;
    }
    final recording = ref
        .read(libraryProvider.notifier)
        .add(name, done.path, done.duration);
    _openEffects(recording.id);
  }

  String _newName(String word) {
    final now = DateTime.now();
    String two(int v) => v.toString().padLeft(2, '0');
    return '$word ${two(now.month)}-${two(now.day)} '
        '${two(now.hour)}:${two(now.minute)}';
  }

  Future<void> _import() async {
    setState(() => _busy = true);
    try {
      final picked = await ref.read(filesProvider).pickAudio();
      if (picked == null || !mounted) return;
      final store = ref.read(storeProvider);
      final path = store.recordingPath('${store.newId()}.wav');
      final cut = await ref
          .read(codecProvider)
          .decodeToWav(picked.path, path, maxRecordSeconds);
      final size = File(path).lengthSync() - 44;
      final rate = _sampleRate(path);
      if (size <= 0 || !mounted) {
        File(path).deleteSync();
        if (mounted) throw const FormatException('empty');
        return;
      }
      final dot = picked.name.lastIndexOf('.');
      final recording = ref
          .read(libraryProvider.notifier)
          .add(
            dot > 0 ? picked.name.substring(0, dot) : picked.name,
            path,
            Duration(milliseconds: size * 500 ~/ rate),
          );
      if (cut) {
        showMessage(
          context,
          context.t(
            'Only the first 5 minutes were imported.',
            '앞의 5분만 가져왔습니다.',
          ),
        );
      }
      _openEffects(recording.id);
    } on Object {
      if (mounted) {
        showMessage(
          context,
          context.t('Could not open this file.', '이 파일을 열 수 없습니다.'),
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  void _openEffects(String id) => Navigator.of(
    context,
  ).push(MaterialPageRoute<void>(builder: (_) => EffectsPage(recordingId: id)));

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final status = !_recording
        ? context.t('Tap to record, up to 5 minutes', '눌러서 녹음 · 최대 5분')
        : _paused
        ? context.t('Paused', '일시 정지됨')
        : context.t('Recording', '녹음 중');
    return LayoutBuilder(
      builder: (context, box) => SingleChildScrollView(
        padding: const EdgeInsets.all(SlGap.l),
        child: ConstrainedBox(
          constraints: BoxConstraints(minHeight: box.maxHeight - SlGap.l * 2),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              ValueListenableBuilder(
                valueListenable: _meter,
                builder: (context, _, _) => Column(
                  children: [
                    HeroNumber(
                      formatDuration(
                        Duration(
                          milliseconds: _bytes * 500 ~/ recordSampleRate,
                        ),
                      ),
                      caption: status,
                    ),
                    const SizedBox(height: SlGap.m),
                    WaveformPanel(List.of(_levels)),
                  ],
                ),
              ),
              const SizedBox(height: SlGap.l),
              ActionDot(
                key: const Key('record'),
                size: 96,
                icon: _recording ? Icons.stop : Icons.mic,
                tooltip: _recording
                    ? context.t('Stop', '정지')
                    : context.t('Record', '녹음'),
                onPressed: _busy ? null : (_recording ? _stop : _start),
              ),
              const SizedBox(height: SlGap.m),
              if (_recording && _paused)
                FilledButton.tonal(
                  onPressed: () => _recorder?.resume(),
                  child: Text(context.t('Resume', '계속 녹음')),
                ),
              if (!_recording)
                OutlinedButton.icon(
                  onPressed: _busy ? null : _import,
                  icon: const Icon(Icons.audio_file_outlined),
                  label: Text(context.t('Import audio file', '음성 파일 가져오기')),
                ),
              if (_denied) ...[
                const SizedBox(height: SlGap.m),
                Text(
                  context.t(
                    'Microphone access is off. Allow it in system settings, '
                        'or import a file instead.',
                    '마이크 권한이 꺼져 있습니다. 시스템 설정에서 허용하거나 '
                        '파일을 가져와 사용하세요.',
                  ),
                  textAlign: TextAlign.center,
                  style: TextStyle(color: theme.colorScheme.error),
                ),
              ],
              const SizedBox(height: SlGap.l),
              Text(
                context.t(
                  'Recordings stay on this device. For fun only — do not use '
                      'it to impersonate anyone.',
                  '녹음은 이 기기 안에만 저장됩니다. 재미용이며, 남을 사칭하는 데 '
                      '쓰지 마세요.',
                ),
                textAlign: TextAlign.center,
                style: theme.textTheme.bodySmall,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// The sample rate in the header of a WAV written by the platform decoder.
int _sampleRate(String path) {
  final file = File(path).openSync();
  try {
    file.setPositionSync(24);
    return ByteData.sublistView(file.readSync(4)).getUint32(0, Endian.little);
  } finally {
    file.closeSync();
  }
}
