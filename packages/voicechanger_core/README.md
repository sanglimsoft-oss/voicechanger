# voicechanger_core

Core logic of the SanglimSoft Voice Changer app, in pure Dart with no dependencies.

- Pitch shift (±12 semitones) with unchanged length, speed (50–200 %) with unchanged pitch, or both
- Reverse, echo, Freeverb style reverb, ring modulation, band pass, distortion, tremolo, vibrato, chorus
- Effect chains as JSON, 15 presets, and pitch / speed / reverb controls
- Silence detection and trimming, normalizing, clipping guard, fades
- Waveform peaks, and 16-bit / float WAV reading and writing

```dart
import 'dart:io';

import 'package:voicechanger_core/voicechanger_core.dart';

void main() {
  final voice = decodeWav(File('voice.wav').readAsBytesSync());
  final preset = effectPresets.firstWhere((p) => p.id == 'cave');
  final result = preset.chain.apply(trimSilence(voice));
  File('cave.wav').writeAsBytesSync(encodeWav(result));
}
```

## Limits

- Processing is offline, on whole clips held in memory; run long recordings off the UI thread.
- Mono and stereo only. The package does not record, play or decode compressed audio.
- Pitch and speed use WSOLA, tuned for speech. Music can smear, and large shifts also move the voice formants, so they sound artificial.
- Clips shorter than 40 ms are not spliced, only cut or padded.

## License

Apache-2.0. The SanglimSoft name, app names and icons are not included; see `NOTICE`.
