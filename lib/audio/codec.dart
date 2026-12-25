import 'package:flutter/services.dart';

/// Audio file conversion done by the platform (AVFoundation, MediaCodec).
class AudioCodec {
  const AudioCodec();

  static const _channel = MethodChannel('voicechanger/audio');

  /// Decodes [input] to a mono 16-bit WAV of at most [maxSeconds].
  /// Returns true if the rest was cut off.
  Future<bool> decodeToWav(String input, String output, int maxSeconds) async =>
      await _channel.invokeMethod<bool>('decode', {
        'input': input,
        'output': output,
        'maxSeconds': maxSeconds,
      }) ??
      false;

  /// Encodes a mono 16-bit WAV as AAC in an m4a file.
  Future<void> encodeM4a(String input, String output) =>
      _channel.invokeMethod('encode', {'input': input, 'output': output});
}
