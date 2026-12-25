import 'dart:math' as math;

import 'clip.dart';

/// A run of frames from [start] (inclusive) to [end] (exclusive).
typedef FrameSpan = ({int start, int end});

/// The part of [clip] from frame [start] up to [end].
AudioClip trim(AudioClip clip, int start, int end) {
  RangeError.checkValidRange(start, end, clip.frames);
  return clip.generate(end - start, (f, c) => clip.at(start + f, c));
}

/// Stretches of at least [minimum] whose level (RMS over 10 ms) is below
/// [threshold].
List<FrameSpan> findSilence(
  AudioClip clip, {
  double threshold = 0.01,
  Duration minimum = const Duration(milliseconds: 300),
}) {
  final window = math.max(1, clip.sampleRate ~/ 100);
  final needed = minimum.inMicroseconds * clip.sampleRate ~/ 1000000;
  final spans = <FrameSpan>[];
  int? from;
  void close(int end) {
    final start = from;
    if (start != null && end - start >= needed) {
      spans.add((start: start, end: end));
    }
    from = null;
  }

  for (var at = 0; at < clip.frames; at += window) {
    final end = math.min(clip.frames, at + window);
    var sum = 0.0;
    for (var i = at * clip.channels; i < end * clip.channels; i++) {
      sum += clip.samples[i] * clip.samples[i];
    }
    if (math.sqrt(sum / ((end - at) * clip.channels)) < threshold) {
      from ??= at;
    } else {
      close(at);
    }
  }
  close(clip.frames);
  return spans;
}

/// Cuts quiet audio from both ends, keeping [padding] around the sound.
AudioClip trimSilence(
  AudioClip clip, {
  double threshold = 0.01,
  Duration padding = const Duration(milliseconds: 50),
}) {
  bool loud(int f) {
    for (var c = 0; c < clip.channels; c++) {
      if (clip.at(f, c).abs() >= threshold) return true;
    }
    return false;
  }

  var first = 0;
  while (first < clip.frames && !loud(first)) {
    first++;
  }
  if (first == clip.frames) return trim(clip, 0, 0);
  var last = clip.frames - 1;
  while (!loud(last)) {
    last--;
  }
  final pad = padding.inMicroseconds * clip.sampleRate ~/ 1000000;
  return trim(
    clip,
    math.max(0, first - pad),
    math.min(clip.frames, last + 1 + pad),
  );
}

/// Scales the clip so that its loudest sample is [peak]. Silence is kept.
AudioClip normalize(AudioClip clip, {double peak = 0.95}) {
  if (!(peak > 0 && peak <= 1)) throw ArgumentError.value(peak, 'peak');
  var highest = 0.0;
  for (final v in clip.samples) {
    highest = math.max(highest, v.abs());
  }
  if (highest == 0) return clip;
  final gain = peak / highest;
  return clip.generate(clip.frames, (f, c) => clip.at(f, c) * gain);
}

/// Rounds off samples above 0.9 so that nothing exceeds full scale.
AudioClip preventClipping(AudioClip clip) {
  const knee = 0.9;
  return clip.generate(clip.frames, (f, c) {
    final v = clip.at(f, c);
    if (v.abs() <= knee) return v;
    final over = (v.abs() - knee) / (1 - knee);
    final shaped = knee + (1 - knee) * (1 - 2 / (math.exp(2 * over) + 1));
    return v.isNegative ? -shaped : shaped;
  });
}

/// Linear fade in and fade out.
AudioClip fade(
  AudioClip clip, {
  Duration fadeIn = const Duration(milliseconds: 10),
  Duration fadeOut = const Duration(milliseconds: 10),
}) {
  int count(Duration d) => d.inMicroseconds * clip.sampleRate ~/ 1000000;
  final up = count(fadeIn);
  final down = count(fadeOut);
  if (up < 0 || down < 0) throw ArgumentError('fades must not be negative');
  return clip.generate(clip.frames, (f, c) {
    final left = clip.frames - 1 - f;
    var gain = 1.0;
    if (f < up) gain = f / up;
    if (left < down) gain = math.min(gain, left / down);
    return clip.at(f, c) * gain;
  });
}
