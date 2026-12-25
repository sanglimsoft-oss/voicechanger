import 'dart:math' as math;
import 'dart:typed_data';

import 'clip.dart';

/// Keeps the band from [low] to [high] Hz (24 dB per octave on each side).
///
/// [high] is limited to 45 % of the sample rate.
AudioClip bandPass(AudioClip clip, {double low = 300, double high = 3400}) {
  final top = math.min(high, clip.sampleRate * 0.45);
  if (!(low > 0 && low < top)) {
    throw ArgumentError('need 0 < low < high, got $low..$high');
  }
  final samples = Float32List.fromList(clip.samples);
  for (final (frequency, highPass) in [(low, true), (top, false)]) {
    for (var pass = 0; pass < 2; pass++) {
      _biquad(samples, clip.channels, clip.sampleRate, frequency, highPass);
    }
  }
  return clip.copyWith(samples: samples);
}

/// One Butterworth section (RBJ cookbook formulas), in place.
void _biquad(
  Float32List samples,
  int channels,
  int sampleRate,
  double frequency,
  bool highPass,
) {
  final w = 2 * math.pi * frequency / sampleRate;
  final cosine = math.cos(w);
  final alpha = math.sin(w) / math.sqrt2;
  final a0 = 1 + alpha;
  final b1 = (highPass ? -(1 + cosine) : 1 - cosine) / a0;
  final b0 = b1.abs() / 2;
  final a1 = -2 * cosine / a0;
  final a2 = (1 - alpha) / a0;
  for (var c = 0; c < channels; c++) {
    var x1 = 0.0, x2 = 0.0, y1 = 0.0, y2 = 0.0;
    for (var i = c; i < samples.length; i += channels) {
      final x = samples[i];
      final y = b0 * (x + x2) + b1 * x1 - a1 * y1 - a2 * y2;
      x2 = x1;
      x1 = x;
      y2 = y1;
      y1 = y;
      samples[i] = y;
    }
  }
}
