import 'dart:math' as math;

import 'clip.dart';

/// Multiplies by a sine of [frequency] Hz, giving a robotic tone.
AudioClip ringModulate(
  AudioClip clip, {
  double frequency = 50,
  double mix = 1,
}) {
  _check(frequency, 1, 5000, 'frequency');
  _check(mix, 0, 1, 'mix');
  final w = 2 * math.pi * frequency / clip.sampleRate;
  return clip.generate(
    clip.frames,
    (f, c) => clip.at(f, c) * (1 - mix + mix * math.sin(w * f)),
  );
}

/// Pulses the volume [rate] times a second, down to `1 - depth`.
AudioClip tremolo(AudioClip clip, {double rate = 5, double depth = 0.5}) {
  _check(rate, 0.1, 20, 'rate');
  _check(depth, 0, 1, 'depth');
  final w = 2 * math.pi * rate / clip.sampleRate;
  return clip.generate(
    clip.frames,
    (f, c) => clip.at(f, c) * (1 - depth * (0.5 - 0.5 * math.cos(w * f))),
  );
}

/// Wobbles the pitch with a delay swinging over [depthMs] milliseconds.
AudioClip vibrato(AudioClip clip, {double rate = 5, double depthMs = 2}) {
  _check(rate, 0.1, 14, 'rate');
  _check(depthMs, 0, 10, 'depthMs');
  final w = 2 * math.pi * rate / clip.sampleRate;
  final depth = depthMs * clip.sampleRate / 1000;
  return clip.generate(
    clip.frames,
    (f, c) => _read(clip, f - depth * (0.5 + 0.5 * math.sin(w * f)), c),
  );
}

/// Adds two slowly drifting copies, as if several voices spoke together.
AudioClip chorus(
  AudioClip clip, {
  double rate = 1.5,
  double depthMs = 3,
  double mix = 0.5,
}) {
  _check(rate, 0.1, 5, 'rate');
  _check(depthMs, 0, 10, 'depthMs');
  _check(mix, 0, 1, 'mix');
  final w = 2 * math.pi * rate / clip.sampleRate;
  final ms = clip.sampleRate / 1000;
  return clip.generate(clip.frames, (f, c) {
    final a = 15 * ms + depthMs * ms * math.sin(w * f);
    final b = 22 * ms + depthMs * ms * math.sin(w * f * 1.3 + 2);
    final voices = (_read(clip, f - a, c) + _read(clip, f - b, c)) / 2;
    return clip.at(f, c) * (1 - mix / 2) + voices * mix / 2;
  });
}

double _read(AudioClip clip, double position, int channel) {
  final i = position.floor();
  final t = position - i;
  return clip.at(i, channel) * (1 - t) + clip.at(i + 1, channel) * t;
}

void _check(double value, double min, double max, String name) {
  if (!(value >= min && value <= max)) {
    throw ArgumentError.value(value, name, 'must be in $min..$max');
  }
}
