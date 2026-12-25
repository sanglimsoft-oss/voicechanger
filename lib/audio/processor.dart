import 'dart:io';
import 'dart:isolate';

import 'package:voicechanger_core/voicechanger_core.dart';

typedef Rendered = ({Duration duration});

/// Heavy audio work, run off the UI isolate. Tests replace it.
class AudioProcessor {
  const AudioProcessor();

  /// Applies [chain] to the WAV at [input] and writes a WAV to [output].
  /// With [boost] the result is then raised to full volume.
  Future<Rendered> render(
    String input,
    EffectChain chain,
    String output, {
    bool boost = false,
  }) {
    final json = chain.toJson();
    return Isolate.run(() {
      var clip = EffectChain.fromJson(json)
          .apply(decodeWav(File(input).readAsBytesSync()));
      if (boost) clip = normalize(clip);
      _write(output, clip);
      return (duration: clip.duration);
    });
  }

  Future<List<Peak>> peaks(String input, int buckets) => Isolate.run(
    () => waveformPeaks(decodeWav(File(input).readAsBytesSync()), buckets),
  );

  /// Writes the part between the fractions [start] and [end] of [input].
  Future<Rendered> cut(String input, double start, double end, String output) =>
      Isolate.run(() {
        final clip = decodeWav(File(input).readAsBytesSync());
        final part = trim(
          clip,
          (clip.frames * start).round(),
          (clip.frames * end).round(),
        );
        _write(output, part);
        return (duration: part.duration);
      });
}

/// Writes through a temporary file, so a half written result is never used.
void _write(String path, AudioClip clip) {
  File('$path.part')
    ..writeAsBytesSync(encodeWav(clip), flush: true)
    ..renameSync(path);
}
