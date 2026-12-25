import 'dart:typed_data';

import 'clip.dart';

/// Writes [clip] as 16-bit PCM (clipped), or as 32-bit float if [float].
Uint8List encodeWav(AudioClip clip, {bool float = false}) {
  final width = float ? 4 : 2;
  final size = clip.samples.length * width;
  final bytes = Uint8List(44 + size);
  final data = ByteData.sublistView(bytes);
  bytes
    ..setAll(0, 'RIFF'.codeUnits)
    ..setAll(8, 'WAVEfmt '.codeUnits)
    ..setAll(36, 'data'.codeUnits);
  data
    ..setUint32(4, 36 + size, Endian.little)
    ..setUint32(16, 16, Endian.little)
    ..setUint16(20, float ? 3 : 1, Endian.little)
    ..setUint16(22, clip.channels, Endian.little)
    ..setUint32(24, clip.sampleRate, Endian.little)
    ..setUint32(28, clip.sampleRate * clip.channels * width, Endian.little)
    ..setUint16(32, clip.channels * width, Endian.little)
    ..setUint16(34, width * 8, Endian.little)
    ..setUint32(40, size, Endian.little);
  for (var i = 0; i < clip.samples.length; i++) {
    final v = clip.samples[i];
    if (float) {
      data.setFloat32(44 + i * 4, v, Endian.little);
    } else {
      final s = v.isNaN ? 0 : (v * 32768).clamp(-32768, 32767).round();
      data.setInt16(44 + i * 2, s, Endian.little);
    }
  }
  return bytes;
}

/// Reads a mono or stereo WAV file, 16-bit or float.
///
/// Throws [FormatException] for anything else.
AudioClip decodeWav(Uint8List bytes) {
  final data = ByteData.sublistView(bytes);
  String name(int at) => String.fromCharCodes(bytes, at, at + 4);
  if (bytes.length < 12 || name(0) != 'RIFF' || name(8) != 'WAVE') {
    throw const FormatException('not a WAV file');
  }
  ({int format, int channels, int rate, int bits})? header;
  var at = 12;
  while (at + 8 <= bytes.length) {
    final id = name(at);
    final size = data.getUint32(at + 4, Endian.little);
    final body = at + 8;
    if (size > bytes.length - body) {
      throw FormatException('truncated "$id" chunk');
    }
    if (id == 'fmt ' && size >= 16) {
      var format = data.getUint16(body, Endian.little);
      // The extensible form stores the real format further in.
      if (format == 0xFFFE && size >= 40) {
        format = data.getUint16(body + 24, Endian.little);
      }
      header = (
        format: format,
        channels: data.getUint16(body + 2, Endian.little),
        rate: data.getUint32(body + 4, Endian.little),
        bits: data.getUint16(body + 14, Endian.little),
      );
    } else if (id == 'data') {
      if (header == null) throw const FormatException('data before fmt');
      final float = header.format == 3 && header.bits == 32;
      if (!float && !(header.format == 1 && header.bits == 16)) {
        throw const FormatException('only 16-bit and float are supported');
      }
      if (header.channels < 1 ||
          header.channels > 2 ||
          header.rate < 4000 ||
          header.rate > 384000) {
        throw const FormatException('unsupported channels or sample rate');
      }
      final width = header.bits ~/ 8;
      if (size % (width * header.channels) != 0) {
        throw const FormatException('partial frame');
      }
      final samples = Float32List(size ~/ width);
      for (var i = 0; i < samples.length; i++) {
        samples[i] = float
            ? data.getFloat32(body + i * 4, Endian.little)
            : data.getInt16(body + i * 2, Endian.little) / 32768;
      }
      return AudioClip(
        sampleRate: header.rate,
        channels: header.channels,
        samples: samples,
      );
    }
    at = body + size + (size & 1);
  }
  throw const FormatException('no data chunk');
}
