import 'dart:typed_data';
import 'dart:ui';

import 'package:audioplayers/audioplayers.dart';
import 'package:file_picker/file_picker.dart';
import 'package:record/record.dart';
import 'package:share_plus/share_plus.dart';

import '../data/library.dart';

/// The microphone. Tests replace it.
abstract class VoiceRecorder {
  Future<bool> hasPermission();

  /// Starts and returns 16-bit mono PCM chunks.
  Future<Stream<Uint8List>> start();

  /// Emits true while paused, for example during a phone call.
  Stream<bool> get paused;
  Future<void> resume();
  Future<void> stop();
}

class MicRecorder implements VoiceRecorder {
  late final _recorder = AudioRecorder();

  @override
  Future<bool> hasPermission() => _recorder.hasPermission();

  @override
  Future<Stream<Uint8List>> start() => _recorder.startStream(
    const RecordConfig(
      encoder: AudioEncoder.pcm16bits,
      sampleRate: recordSampleRate,
      numChannels: 1,
    ),
  );

  @override
  Stream<bool> get paused =>
      _recorder.onStateChanged().map((s) => s == RecordState.pause);

  @override
  Future<void> resume() => _recorder.resume();

  @override
  Future<void> stop() => _recorder.stop();
}

abstract class VoicePlayer {
  Future<void> play(String path);
  Future<void> stop();
  Stream<void> get completed;
}

class DeviceVoicePlayer implements VoicePlayer {
  late final _player = AudioPlayer();

  @override
  Future<void> play(String path) async {
    await _player.stop();
    // The recorder leaves iOS in a mode that plays through the earpiece.
    await _player.setAudioContext(
      AudioContext(
        iOS: AudioContextIOS(category: AVAudioSessionCategory.playback),
      ),
    );
    await _player.play(DeviceFileSource(path));
  }

  @override
  Future<void> stop() => _player.stop();

  @override
  Stream<void> get completed => _player.onPlayerComplete;
}

/// The system file picker and share sheet. Tests replace it.
class Files {
  const Files();

  Future<({String path, String name})?> pickAudio() async {
    final file = await FilePicker.pickFile(
      type: FileType.custom,
      allowedExtensions: const [
        'm4a',
        'mp3',
        'wav',
        'aac',
        'caf',
        'aif',
        'aiff',
        'flac',
        'ogg',
      ],
    );
    final path = file?.path;
    if (file == null || path == null) return null;
    return (path: path, name: file.name);
  }

  Future<void> share(String path, String name, Rect? origin) =>
      SharePlus.instance.share(
        ShareParams(
          files: [XFile(path, mimeType: 'audio/mp4')],
          fileNameOverrides: [name],
          sharePositionOrigin: origin,
        ),
      );

  /// Returns false if the user cancelled.
  Future<bool> saveCopy(Uint8List bytes, String name) async =>
      await FilePicker.saveFile(
        fileName: name,
        bytes: bytes,
        mimeType: 'audio/mp4',
      ) !=
      null;
}
