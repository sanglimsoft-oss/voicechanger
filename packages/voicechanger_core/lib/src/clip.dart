import 'dart:typed_data';

/// A mono or stereo recording with interleaved samples in -1..1.
///
/// Effects never modify a clip; they return a new one. Do not write to
/// [samples] after creating the clip.
class AudioClip {
  /// Creates a clip from interleaved [samples].
  AudioClip({
    required this.sampleRate,
    required this.samples,
    this.channels = 1,
  }) {
    if (sampleRate < 4000 || sampleRate > 384000) {
      throw ArgumentError.value(sampleRate, 'sampleRate');
    }
    if (channels != 1 && channels != 2) {
      throw ArgumentError.value(channels, 'channels', 'must be 1 or 2');
    }
    if (samples.length % channels != 0) {
      throw ArgumentError('samples must hold whole frames');
    }
  }

  /// Frames per second.
  final int sampleRate;

  /// 1 for mono, 2 for stereo.
  final int channels;

  /// Interleaved samples.
  final Float32List samples;

  /// Number of frames.
  int get frames => samples.length ~/ channels;

  /// Length in time.
  Duration get duration =>
      Duration(microseconds: frames * 1000000 ~/ sampleRate);

  /// A copy with some fields replaced.
  AudioClip copyWith({int? sampleRate, int? channels, Float32List? samples}) =>
      AudioClip(
        sampleRate: sampleRate ?? this.sampleRate,
        channels: channels ?? this.channels,
        samples: samples ?? this.samples,
      );

  /// A new clip of [newFrames] frames computed by [sample].
  AudioClip generate(
    int newFrames,
    double Function(int frame, int channel) sample,
  ) {
    final out = Float32List(newFrames * channels);
    for (var f = 0; f < newFrames; f++) {
      for (var c = 0; c < channels; c++) {
        out[f * channels + c] = sample(f, c);
      }
    }
    return copyWith(samples: out);
  }

  /// The sample at [frame], or zero outside the clip.
  double at(int frame, int channel) =>
      frame < 0 || frame >= frames ? 0 : samples[frame * channels + channel];
}
