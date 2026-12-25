import 'dart:math' as math;
import 'dart:typed_data';

import 'package:voicechanger_core/voicechanger_core.dart';

/// A clip holding exactly [values].
AudioClip clipOf(List<double> values, {int rate = 8000, int channels = 1}) =>
    AudioClip(
      sampleRate: rate,
      channels: channels,
      samples: Float32List.fromList(values),
    );

/// A sine of [frequency] Hz at 8 kHz.
AudioClip sine(double frequency, {int frames = 8000}) => clipOf([
      for (var i = 0; i < frames; i++)
        0.5 * math.sin(2 * math.pi * frequency * i / 8000),
    ]);

/// Frequency from the spacing of rising zero crossings, away from the ends.
double frequencyOf(AudioClip clip, {int skip = 400}) {
  final x = clip.samples;
  double? first;
  var last = 0.0;
  var count = 0;
  for (var i = skip + 1; i < x.length - skip; i++) {
    if (x[i - 1] < 0 && x[i] >= 0) {
      final at = i - x[i] / (x[i] - x[i - 1]);
      if (first == null) {
        first = at;
      } else {
        count++;
      }
      last = at;
    }
  }
  return count * clip.sampleRate / (last - first!);
}

/// Root mean square level.
double rms(AudioClip clip) {
  var sum = 0.0;
  for (final v in clip.samples) {
    sum += v * v;
  }
  return math.sqrt(sum / clip.samples.length);
}
