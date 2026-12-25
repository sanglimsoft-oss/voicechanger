import 'dart:math' as math;

import 'clip.dart';

/// Longest tail that [echo] appends, in seconds.
const double maxEchoTail = 5;

/// Plays the clip backwards.
AudioClip reverse(AudioClip clip) =>
    clip.generate(clip.frames, (f, c) => clip.at(clip.frames - 1 - f, c));

/// Repeats the signal every [delay] seconds, each repeat scaled by [feedback].
///
/// The clip grows until the repeats fall below -60 dB, at most [maxEchoTail].
AudioClip echo(
  AudioClip clip, {
  double delay = 0.25,
  double feedback = 0.4,
  double mix = 0.5,
}) {
  _check(delay, 0.001, 2, 'delay');
  _check(feedback, 0, 0.95, 'feedback');
  _check(mix, 0, 1, 'mix');
  if (mix == 0 || clip.frames == 0) return clip;
  final step = (delay * clip.sampleRate).round();
  final repeats = feedback == 0
      ? 1
      : (math.log(0.001) / math.log(feedback)).ceil().clamp(1, 1000);
  final tail = math.min(
    step * repeats,
    (maxEchoTail * clip.sampleRate).round(),
  );
  final total = clip.frames + tail;
  final channels = clip.channels;
  final wet = List<double>.filled(total * channels, 0);
  for (var i = step * channels; i < wet.length; i++) {
    final from = i - step * channels;
    final dry = from < clip.samples.length ? clip.samples[from] : 0.0;
    wet[i] = dry + feedback * wet[from];
  }
  return clip.generate(
    total,
    (f, c) => clip.at(f, c) + mix * wet[f * channels + c],
  );
}

/// Soft clipping; a larger [drive] sounds rougher. Full scale stays full scale.
AudioClip distort(AudioClip clip, {double drive = 5, double mix = 1}) {
  _check(drive, 1, 50, 'drive');
  _check(mix, 0, 1, 'mix');
  double tanh(double x) => 1 - 2 / (math.exp(2 * x) + 1);
  final scale = 1 / tanh(drive);
  return clip.generate(clip.frames, (f, c) {
    final dry = clip.at(f, c);
    return dry * (1 - mix) + tanh(drive * dry) * scale * mix;
  });
}

void _check(double value, double min, double max, String name) {
  if (!(value >= min && value <= max)) {
    throw ArgumentError.value(value, name, 'must be in $min..$max');
  }
}
