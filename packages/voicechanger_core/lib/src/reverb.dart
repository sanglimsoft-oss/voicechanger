import 'dart:math' as math;
import 'dart:typed_data';

import 'clip.dart';

// Delay lengths at 44.1 kHz from the public-domain Freeverb design.
const _combs = [1116, 1188, 1277, 1356, 1422, 1491, 1557, 1617];
const _allpasses = [556, 441, 341, 225];
const _stereoSpread = 23;

/// Schroeder/Freeverb style reverberation.
///
/// [room] sets the decay, [damping] dulls the tail and [mix] is the share of
/// reverberated signal. The clip grows by `0.5 + 2 * room` seconds.
AudioClip reverb(
  AudioClip clip, {
  double room = 0.5,
  double damping = 0.5,
  double mix = 0.3,
}) {
  for (final (value, name) in [
    (room, 'room'),
    (damping, 'damping'),
    (mix, 'mix'),
  ]) {
    if (!(value >= 0 && value <= 1)) {
      throw ArgumentError.value(value, name, 'must be in 0..1');
    }
  }
  if (mix == 0 || clip.frames == 0) return clip;
  final total = clip.frames + ((0.5 + 2 * room) * clip.sampleRate).round();
  final channels = clip.channels;
  final out = Float32List(total * channels);
  final feedback = 0.7 + 0.28 * room;
  final damp = damping * 0.4;
  for (var c = 0; c < channels; c++) {
    int scaled(int n) => math.max(
        1, ((n + c * _stereoSpread) * clip.sampleRate / 44100).round());
    final combs = [for (final n in _combs) Float64List(scaled(n))];
    final alls = [for (final n in _allpasses) Float64List(scaled(n))];
    final stores = Float64List(combs.length);
    for (var f = 0; f < total; f++) {
      final input = clip.at(f, c) * 0.015;
      var wet = 0.0;
      for (var k = 0; k < combs.length; k++) {
        final line = combs[k];
        final i = f % line.length;
        final delayed = line[i];
        stores[k] = delayed * (1 - damp) + stores[k] * damp;
        line[i] = input + stores[k] * feedback;
        wet += delayed;
      }
      for (final line in alls) {
        final i = f % line.length;
        final delayed = line[i];
        line[i] = wet + delayed * 0.5;
        wet = delayed - wet;
      }
      out[f * channels + c] = clip.at(f, c) * (1 - mix) + wet * 3 * mix;
    }
  }
  return clip.copyWith(samples: out);
}
