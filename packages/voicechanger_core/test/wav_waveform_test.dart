import 'dart:typed_data';

import 'package:test/test.dart';
import 'package:voicechanger_core/voicechanger_core.dart';

import 'signal.dart';

void main() {
  test('WAV round trips', () {
    final clip = clipOf([0, 0.5, -1, 0.25], rate: 22050, channels: 2);
    for (final float in [false, true]) {
      final back = decodeWav(encodeWav(clip, float: float));
      expect(back.sampleRate, 22050);
      expect(back.channels, 2);
      expect(back.samples, clip.samples);
    }
    expect(encodeWav(clip), hasLength(44 + 8));
  });

  test('16-bit output clips', () {
    final back = decodeWav(encodeWav(clipOf([2, -2])));
    expect(back.samples, [32767 / 32768, -1]);
  });

  test('broken files throw FormatException', () {
    final good = encodeWav(clipOf([0, 0.5]));
    for (final bad in [
      Uint8List(3),
      Uint8List.sublistView(good, 0, good.length - 1),
      Uint8List.sublistView(good, 0, 36),
      Uint8List.fromList(good)..[34] = 8,
      Uint8List.fromList(good)..[22] = 6,
    ]) {
      expect(() => decodeWav(bad), throwsFormatException);
    }
  });

  test('peaks per bucket', () {
    final clip = clipOf([0, 0.5, -0.5, 0.25, -1]);
    expect(waveformPeaks(clip, 2), [
      (min: 0, max: 0.5),
      (min: -1, max: 0.25),
    ]);
    expect(waveformPeaks(clip, 100), hasLength(5));
    expect(waveformPeaks(clipOf([]), 4), isEmpty);
    expect(() => waveformPeaks(clip, 0), throwsArgumentError);
  });

  test('clip rejects bad input', () {
    expect(() => clipOf([0], channels: 2), throwsArgumentError);
    expect(() => clipOf([0, 0, 0], channels: 3), throwsArgumentError);
    expect(() => clipOf([0], rate: 0), throwsArgumentError);
    expect(clipOf(List.filled(8000, 0)).duration, const Duration(seconds: 1));
  });
}
