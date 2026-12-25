import 'package:test/test.dart';
import 'package:voicechanger_core/voicechanger_core.dart';

import 'signal.dart';

void main() {
  final tone = sine(200);

  // 200 Hz * 2^(n/12): +12 -> 400, +7 -> 299.66, -12 -> 100.
  for (final (semitones, hz) in [
    (12.0, 400.0),
    (7.0, 299.66),
    (-12.0, 100.0)
  ]) {
    test('$semitones semitones keeps the length', () {
      final out = shiftPitch(tone, semitones);
      expect(out.frames, 8000);
      expect(frequencyOf(out), closeTo(hz, hz * 0.015));
      expect(rms(out), closeTo(0.354, 0.04));
    });
  }

  for (final speed in [0.5, 1.5, 2.0]) {
    test('speed $speed keeps the pitch', () {
      final out = changeSpeed(tone, speed);
      expect(out.frames, (8000 / speed).round());
      expect(frequencyOf(out), closeTo(200, 2));
    });
  }

  test('speed and pitch together', () {
    final out = changeSpeedAndPitch(tone, speed: 2, semitones: 12);
    expect(out.frames, 4000);
    expect(frequencyOf(out), closeTo(400, 6));
  });

  test('no change returns the clip, short clips keep their length rule', () {
    expect(identical(changeSpeedAndPitch(tone), tone), isTrue);
    expect(changeSpeed(sine(200, frames: 10), 0.5).frames, 20);
    expect(shiftPitch(sine(200, frames: 0), 3).frames, 0);
  });

  test('stereo channels stay locked together', () {
    final stereo = clipOf([
      for (final v in tone.samples) ...[v, -v],
    ], channels: 2);
    final out = changeSpeed(stereo, 1.5);
    for (var i = 0; i < out.samples.length; i += 2) {
      expect(out.samples[i + 1], closeTo(-out.samples[i], 1e-6));
    }
  });

  test('rejects out of range values', () {
    expect(() => changeSpeed(tone, 3), throwsArgumentError);
    expect(() => shiftPitch(tone, -13), throwsArgumentError);
    expect(() => changeSpeed(tone, double.nan), throwsArgumentError);
  });
}
