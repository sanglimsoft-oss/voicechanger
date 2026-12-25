import 'package:test/test.dart';
import 'package:voicechanger_core/voicechanger_core.dart';

import 'signal.dart';

void main() {
  // 100 frames of silence, sound and silence; 25 ms each at 4 kHz.
  AudioClip burst() => clipOf([
        ...List.filled(100, 0.0),
        ...List.filled(100, 0.5),
        ...List.filled(100, 0.0),
      ], rate: 4000);

  test('silent stretches follow 10 ms windows', () {
    // Windows are 40 frames; 80..120 contains sound, 200 onwards is silent.
    expect(findSilence(burst(), minimum: const Duration(milliseconds: 20)), [
      (start: 0, end: 80),
      (start: 200, end: 300),
    ]);
    expect(findSilence(burst(), minimum: const Duration(seconds: 1)), isEmpty);
  });

  test('trims quiet ends', () {
    final out = trimSilence(burst(), padding: Duration.zero);
    expect(out.frames, 100);
    // 5 ms is 20 frames on each side.
    expect(
      trimSilence(burst(), padding: const Duration(milliseconds: 5)).frames,
      140,
    );
    expect(trimSilence(clipOf([0, 0, 0])).frames, 0);
  });

  test('trim checks its range', () {
    expect(trim(clipOf([0.25, 0.5, 0.75]), 1, 3).samples, [0.5, 0.75]);
    expect(() => trim(clipOf([0]), 0, 2), throwsRangeError);
  });

  test('normalize and clipping guard', () {
    final out = normalize(clipOf([0.125, -0.25]), peak: 0.5);
    expect(out.samples, [0.25, -0.5]);
    expect(normalize(clipOf([0, 0])).samples, [0, 0]);
    final safe = preventClipping(clipOf([0.5, 2, -2])).samples;
    expect(safe[0], 0.5);
    expect(safe[1], closeTo(1, 1e-6));
    expect(safe[2], closeTo(-1, 1e-6));
  });

  test('fades both ends', () {
    const half = Duration(microseconds: 500);
    final out =
        fade(clipOf([1, 1, 1, 1], rate: 4000), fadeIn: half, fadeOut: half);
    expect(out.samples, [0, 0.5, 0.5, 0]);
  });
}
