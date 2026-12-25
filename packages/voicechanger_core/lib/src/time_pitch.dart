import 'dart:math' as math;
import 'dart:typed_data';

import 'clip.dart';

/// Changes pitch by [semitones] (-12..12) and keeps the length.
AudioClip shiftPitch(AudioClip clip, double semitones) =>
    changeSpeedAndPitch(clip, semitones: semitones);

/// Plays [clip] at [speed] (0.5..2) and keeps the pitch.
AudioClip changeSpeed(AudioClip clip, double speed) =>
    changeSpeedAndPitch(clip, speed: speed);

/// Changes speed and pitch together; the result has `frames / speed` frames.
AudioClip changeSpeedAndPitch(
  AudioClip clip, {
  double speed = 1,
  double semitones = 0,
}) {
  if (!(speed >= 0.5 && speed <= 2)) {
    throw ArgumentError.value(speed, 'speed', 'must be in 0.5..2');
  }
  if (!(semitones >= -12 && semitones <= 12)) {
    throw ArgumentError.value(semitones, 'semitones', 'must be in -12..12');
  }
  if (speed == 1 && semitones == 0) return clip;
  final ratio = math.pow(2, semitones / 12).toDouble();
  final outFrames = (clip.frames / speed).round();
  // Stretch first, then resampling by the pitch ratio restores the length.
  final stretched = _stretch(clip, (outFrames * ratio).round());
  return ratio == 1 ? stretched : _resample(stretched, ratio, outFrames);
}

/// WSOLA: overlapping windows, each shifted to continue the previous one.
AudioClip _stretch(AudioClip clip, int outFrames) {
  final hop = (clip.sampleRate * 0.02).round();
  final search = (clip.sampleRate * 0.01).round();
  final size = hop * 2;
  final channels = clip.channels;
  // Too short to splice: keep the audio and pad or cut it.
  if (clip.frames < size || outFrames == 0) {
    return clip.generate(outFrames, clip.at);
  }
  final speed = clip.frames / outFrames;
  final out = Float32List(outFrames * channels);
  var previous = 0;
  for (var k = 0; k * hop < outFrames; k++) {
    var at = 0;
    if (k > 0) {
      final nominal = (k * hop * speed).round();
      final target = previous + hop;
      at = target == nominal && target <= clip.frames - hop
          ? target
          : _bestStart(clip, target, nominal, hop, search);
    }
    for (var i = 0; i < size && k * hop + i < outFrames; i++) {
      // Hann halves sum to 1; the very first half is not faded in.
      final gain =
          k == 0 && i < hop ? 1.0 : 0.5 - 0.5 * math.cos(math.pi * i / hop);
      for (var c = 0; c < channels; c++) {
        out[(k * hop + i) * channels + c] += gain * clip.at(at + i, c);
      }
    }
    previous = at;
  }
  return clip.copyWith(samples: out);
}

int _bestStart(AudioClip clip, int target, int nominal, int hop, int search) {
  final last = clip.frames - hop * 2;
  final centre = math.min(nominal, last);
  var best = centre;
  var bestScore = double.negativeInfinity;
  // Every channel counts and all share the result, keeping stereo phase.
  // The samples are read directly: this loop dominates rendering.
  final samples = clip.samples;
  final length = hop * clip.channels;
  final from = target * clip.channels;
  // Past the end of the clip the target is silence and adds nothing.
  final shared = math.max(0, math.min(length, samples.length - from));
  // Running sum of squares, so each candidate's energy is one subtraction.
  final low = math.max(0, centre - search);
  final high = math.min(last, centre + search);
  if (high < low) return best;
  final base = low * clip.channels;
  final squares = Float64List((high - low) * clip.channels + length + 1);
  for (var i = 0; i < squares.length - 1; i++) {
    final v = samples[base + i];
    squares[i + 1] = squares[i] + v * v;
  }
  // Nearest first, so that ties stay on time.
  for (var distance = 0; distance <= search; distance++) {
    for (var side = 0; side < 2; side++) {
      final start = side == 0 ? centre - distance : centre + distance;
      if (start < low || start > high) continue;
      final offset = start * clip.channels;
      var dot = 0.0;
      for (var i = 0; i < shared; i++) {
        dot += samples[offset + i] * samples[from + i];
      }
      final energy = squares[offset - base + length] - squares[offset - base];
      final score = energy > 1e-12 ? dot / math.sqrt(energy) : 0.0;
      if (score > bestScore + 1e-9) {
        bestScore = score;
        best = start;
      }
    }
  }
  return best;
}

/// Windowed-sinc resampling, reading [step] input frames per output frame.
AudioClip _resample(AudioClip clip, double step, int outFrames) {
  final cutoff = math.min(1.0, 1 / step);
  final halfWidth = 16 / cutoff;
  final out = Float32List(outFrames * clip.channels);
  final sums = Float64List(clip.channels);
  for (var f = 0; f < outFrames; f++) {
    final position = f * step;
    final first = math.max(0, (position - halfWidth).ceil());
    final last = math.min(clip.frames - 1, (position + halfWidth).floor());
    var total = 0.0;
    sums.fillRange(0, sums.length, 0);
    for (var n = first; n <= last; n++) {
      final x = n - position;
      final t = math.pi * cutoff * x;
      final sinc = t == 0 ? 1.0 : math.sin(t) / t;
      final w = sinc * (0.5 + 0.5 * math.cos(math.pi * x / halfWidth));
      total += w;
      for (var c = 0; c < clip.channels; c++) {
        sums[c] += w * clip.samples[n * clip.channels + c];
      }
    }
    if (total.abs() < 1e-9) continue;
    for (var c = 0; c < clip.channels; c++) {
      out[f * clip.channels + c] = sums[c] / total;
    }
  }
  return clip.copyWith(samples: out);
}
