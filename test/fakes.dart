import 'dart:async';
import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:voicechanger/app.dart';
import 'package:voicechanger/audio/codec.dart';
import 'package:voicechanger/audio/devices.dart';
import 'package:voicechanger/audio/processor.dart';
import 'package:voicechanger/data/library.dart';
import 'package:voicechanger/data/providers.dart';
import 'package:voicechanger_core/voicechanger_core.dart';

/// One second of a quiet square wave as raw PCM.
/// Levels that rise and fall like speech.
Peak _syllable(int i) {
  final level = 0.08 + 0.7 * (math.sin(i * 0.31) * math.sin(i * 0.083)).abs();
  return (min: -level, max: level);
}

Uint8List secondOfPcm() {
  final data = ByteData(recordSampleRate * 2);
  for (var i = 0; i < recordSampleRate; i++) {
    data.setInt16(i * 2, i % 100 < 50 ? 8000 : -8000, Endian.little);
  }
  return data.buffer.asUint8List();
}

class FakeRecorder implements VoiceRecorder {
  FakeRecorder({this.allowed = true});

  final bool allowed;
  final data = StreamController<Uint8List>(sync: true);
  final pauses = StreamController<bool>(sync: true);

  @override
  Future<bool> hasPermission() async => allowed;
  @override
  Future<Stream<Uint8List>> start() async => data.stream;
  @override
  Stream<bool> get paused => pauses.stream;
  @override
  Future<void> resume() async => pauses.add(false);
  @override
  Future<void> stop() async {}
}

class FakePlayer implements VoicePlayer {
  final played = <String>[];

  @override
  Future<void> play(String path) async => played.add(path);
  @override
  Future<void> stop() async {}
  @override
  Stream<void> get completed => const Stream.empty();
}

/// Copies instead of processing; isolates do not run under fake time.
class FakeProcessor extends AudioProcessor {
  final chains = <EffectChain>[];
  final boosts = <bool>[];

  @override
  Future<Rendered> render(
    String input,
    EffectChain chain,
    String output, {
    bool boost = false,
  }) async {
    chains.add(chain);
    boosts.add(boost);
    File(input).copySync(output);
    return (duration: const Duration(seconds: 1));
  }

  @override
  Future<List<Peak>> peaks(String input, int buckets) async => [
    for (var i = 0; i < buckets; i++) _syllable(i),
  ];

  @override
  Future<Rendered> cut(
    String input,
    double start,
    double end,
    String output,
  ) async {
    File(input).copySync(output);
    return (duration: const Duration(seconds: 1));
  }
}

class FakeCodec extends AudioCodec {
  @override
  Future<void> encodeM4a(String input, String output) async =>
      File(input).copySync(output);
}

LibraryStore tempStore() {
  final dir = Directory.systemTemp.createTempSync('voice');
  addTearDown(() => dir.deleteSync(recursive: true));
  return LibraryStore(dir);
}

/// Adds a one second recording to [store] before the app starts.
void seed(LibraryStore store, String name) {
  final pcm = store.recordingPath('seed.pcm');
  File(pcm).writeAsBytesSync(secondOfPcm());
  final done = store.finishPcm(pcm)!;
  store.save([
    Recording(
      id: 'a',
      name: name,
      path: done.path,
      duration: done.duration,
      createdAt: DateTime(2026, 12, 25),
    ),
  ]);
}

Future<void> pumpApp(
  WidgetTester tester,
  LibraryStore store, {
  FakeRecorder? recorder,
  FakePlayer? player,
  FakeProcessor? processor,
  Locale? locale,
}) async {
  if (locale != null) {
    tester.platformDispatcher.localesTestValue = [locale];
    addTearDown(tester.platformDispatcher.clearLocalesTestValue);
  }
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        storeProvider.overrideWithValue(store),
        recorderProvider.overrideWithValue(recorder ?? FakeRecorder()),
        playerProvider.overrideWithValue(player ?? FakePlayer()),
        processorProvider.overrideWithValue(processor ?? FakeProcessor()),
        codecProvider.overrideWithValue(FakeCodec()),
      ],
      child: const App(),
    ),
  );
  await tester.pumpAndSettle();
}
