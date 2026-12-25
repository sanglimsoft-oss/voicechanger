import 'package:test/test.dart';
import 'package:voicechanger_core/voicechanger_core.dart';

import 'signal.dart';

void main() {
  test('reverse keeps stereo frames together', () {
    final out = reverse(clipOf([0.25, 0.5, -0.25, -0.5], channels: 2));
    expect(out.samples, [-0.25, -0.5, 0.25, 0.5]);
  });

  test('echo repeats with decaying level', () {
    final impulse = clipOf([1, ...List.filled(399, 0.0)]);
    // 0.02 s at 8 kHz is 160 frames; 0.5^10 < 0.001, so ten repeats.
    final out = echo(impulse, delay: 0.02, feedback: 0.5, mix: 0.5);
    expect(out.frames, 400 + 1600);
    expect(out.samples[0], 1);
    expect(out.samples[160], 0.5);
    expect(out.samples[320], 0.25);
    expect(out.samples[100], 0);
    expect(() => echo(impulse, feedback: 1), throwsArgumentError);
  });

  test('ring modulation, tremolo and distortion values', () {
    final ones = clipOf(List.filled(8000, 1.0));
    final ring = ringModulate(ones, frequency: 1000).samples;
    expect(ring[0], 0);
    expect(ring[1], closeTo(0.7071, 1e-4));
    expect(ring[2], closeTo(1, 1e-6));

    final pulsed = tremolo(ones, rate: 1, depth: 0.5).samples;
    expect(pulsed[0], 1);
    expect(pulsed[4000], closeTo(0.5, 1e-6));

    // tanh(0.5) / tanh(5) = 0.46212 / 0.99991.
    final rough = distort(clipOf([0.1, 1]), drive: 5).samples;
    expect(rough[0], closeTo(0.46216, 1e-4));
    expect(rough[1], closeTo(1, 1e-6));
  });

  test('neutral settings leave the sound unchanged', () {
    final tone = sine(200, frames: 800);
    expect(vibrato(tone, depthMs: 0).samples, tone.samples);
    expect(chorus(tone, mix: 0).samples, tone.samples);
    expect(reverb(tone, mix: 0).samples, tone.samples);
  });

  test('vibrato and chorus change the sound but not the length', () {
    final tone = sine(200, frames: 1600);
    for (final out in [vibrato(tone), chorus(tone)]) {
      expect(out.frames, 1600);
      expect(out.samples, isNot(tone.samples));
    }
  });

  test('reverb adds a tail after the first delay line', () {
    final impulse = clipOf([1, ...List.filled(99, 0.0)]);
    final out = reverb(impulse, room: 0.5, mix: 1);
    expect(out.frames, 100 + 12000);
    // The shortest comb is 1116 samples at 44.1 kHz, 202 at 8 kHz.
    expect(out.samples.take(202), everyElement(0));
    expect(out.samples[202], isNot(0));
    expect(rms(out), greaterThan(0));
    expect(out.samples.every((v) => v.abs() <= 1), isTrue);
  });

  test('band pass keeps the middle and removes the outside', () {
    expect(rms(bandPass(sine(1000), high: 3000)), closeTo(0.354, 0.03));
    expect(rms(bandPass(sine(50), high: 3000)), lessThan(0.02));
    expect(rms(bandPass(sine(3800), high: 1600)), lessThan(0.02));
    expect(() => bandPass(sine(50), low: 5000), throwsArgumentError);
  });
}
