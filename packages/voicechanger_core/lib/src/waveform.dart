import 'dart:math' as math;

import 'clip.dart';

/// The lowest and highest sample within one slice of a clip.
typedef Peak = ({double min, double max});

/// Splits [clip] into at most [buckets] equal slices and returns their peaks.
List<Peak> waveformPeaks(AudioClip clip, int buckets) {
  if (buckets < 1) throw ArgumentError.value(buckets, 'buckets');
  final count = math.min(buckets, clip.frames);
  return List.generate(count, (b) {
    final from = b * clip.frames ~/ count * clip.channels;
    final to = (b + 1) * clip.frames ~/ count * clip.channels;
    var low = clip.samples[from];
    var high = low;
    for (var i = from + 1; i < to; i++) {
      low = math.min(low, clip.samples[i]);
      high = math.max(high, clip.samples[i]);
    }
    return (min: low, max: high);
  });
}
