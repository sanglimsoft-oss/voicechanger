# Voice Changer

Open-source voice changer and recorder by SanglimSoft for iOS and Android. 한국어 이름: 음성 변조 녹음기

No ads, no account, no network. Audio is processed only on the device.

| Record | Effects | Recordings |
|---|---|---|
| <img src="docs/home.png" width="240" alt="Record button"> | <img src="docs/effects.png" width="240" alt="Voice effects for a recording"> | <img src="docs/recordings.png" width="240" alt="List of recordings"> |

## Features

- Record up to 5 minutes, or import an audio file (the first 5 minutes)
- 15 effects: higher, lower, tiny, giant, robot, echo, cave, telephone, radio, megaphone, fast, slow, reverse, choir, alien
- Fine tune pitch, speed and reverb
- Preview, then save as m4a, share, or save to files
- Trim the start and end into a new recording
- Rename and delete recordings and saved results
- A recording cut off by the app closing is recovered on the next start
- English and Korean, light and dark

## Layout

- `lib/` — the Flutter app; m4a encoding and file decoding are done by the platform (`ios/Runner/AppDelegate.swift`, `MainActivity.kt`)
- `packages/voicechanger_core/` — effects, trimming and WAV files, in pure Dart

## Build

```sh
flutter pub get
flutter run
flutter test
```

Requires iOS 15.0 or later.

## Dependencies

record, audioplayers, file_picker, share_plus, path_provider, url_launcher, flutter_riverpod (MIT or BSD).

## License

Apache-2.0. The SanglimSoft name, the app name and the icons are not included; see `NOTICE`.
