import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

/// Sample rate and layout of everything recorded in the app.
const recordSampleRate = 44100;
const maxRecordSeconds = 300;
const maxRecordBytes = maxRecordSeconds * recordSampleRate * 2;

/// A saved result of one effect applied to a recording.
class Export {
  const Export({
    required this.path,
    required this.effect,
    required this.createdAt,
  });

  final String path;
  final String effect;
  final DateTime createdAt;
}

class Recording {
  const Recording({
    required this.id,
    required this.name,
    required this.path,
    required this.duration,
    required this.createdAt,
    this.exports = const [],
  });

  final String id;
  final String name;

  /// The original audio, a WAV file in the app folder.
  final String path;
  final Duration duration;
  final DateTime createdAt;
  final List<Export> exports;

  Recording copyWith({String? name, List<Export>? exports}) => Recording(
    id: id,
    name: name ?? this.name,
    path: path,
    duration: duration,
    createdAt: createdAt,
    exports: exports ?? this.exports,
  );
}

/// Recordings and their exports, kept as files with a JSON index.
///
/// Only file names are stored, because iOS moves the app folder on updates.
class LibraryStore {
  LibraryStore(this.root) {
    // Rendered previews only live for one run.
    final cache = Directory('${root.path}/cache');
    if (cache.existsSync()) cache.deleteSync(recursive: true);
    for (final dir in ['recordings', 'exports', 'cache']) {
      Directory('${root.path}/$dir').createSync(recursive: true);
    }
  }

  final Directory root;
  var _lastId = 0;

  File get _index => File('${root.path}/library.json');
  String recordingPath(String file) => '${root.path}/recordings/$file';
  String exportPath(String file) => '${root.path}/exports/$file';
  String cachePath(String file) => '${root.path}/cache/$file';

  String newId() {
    final now = DateTime.now().microsecondsSinceEpoch;
    _lastId = now > _lastId ? now : _lastId + 1;
    return '$_lastId';
  }

  /// Newest first. Entries whose file is gone are skipped. A damaged index is
  /// kept aside as `library.json.broken` rather than overwritten.
  List<Recording> load() {
    if (!_index.existsSync()) return [];
    final List<Object?> json;
    try {
      json = jsonDecode(_index.readAsStringSync()) as List<Object?>;
    } on Object {
      _index.renameSync('${_index.path}.broken');
      return [];
    }
    final recordings = <Recording>[];
    var damaged = false;
    for (final item in json) {
      try {
        final recording = _read(item! as Map<String, Object?>);
        if (recording != null) recordings.add(recording);
      } on Object {
        damaged = true;
      }
    }
    if (damaged) _index.copySync('${_index.path}.broken');
    return recordings;
  }

  Recording? _read(Map<String, Object?> item) {
    final path = recordingPath(item['file']! as String);
    if (!File(path).existsSync()) return null;
    return Recording(
      id: item['id']! as String,
      name: item['name']! as String,
      path: path,
      duration: Duration(milliseconds: item['ms']! as int),
      createdAt: DateTime.parse(item['createdAt']! as String),
      exports: [
        for (final e in (item['exports']! as List).cast<Map>())
          if (File(exportPath(e['file'] as String)).existsSync())
            Export(
              path: exportPath(e['file'] as String),
              effect: e['effect'] as String,
              createdAt: DateTime.parse(e['createdAt'] as String),
            ),
      ],
    );
  }

  /// Deletes the previews rendered from one recording.
  void clearCache(String id) {
    for (final f in Directory('${root.path}/cache').listSync()) {
      if (f.uri.pathSegments.last.startsWith('${id}_')) f.deleteSync();
    }
  }

  void save(List<Recording> recordings) {
    String base(String path) => path.split('/').last;
    final temp = File('${_index.path}.tmp')
      ..writeAsStringSync(
        jsonEncode([
          for (final r in recordings)
            {
              'id': r.id,
              'name': r.name,
              'file': base(r.path),
              'ms': r.duration.inMilliseconds,
              'createdAt': r.createdAt.toIso8601String(),
              'exports': [
                for (final e in r.exports)
                  {
                    'file': base(e.path),
                    'effect': e.effect,
                    'createdAt': e.createdAt.toIso8601String(),
                  },
              ],
            },
        ]),
        flush: true,
      );
    temp.renameSync(_index.path);
  }

  /// Turns raw 16-bit mono PCM left by the recorder into a WAV file.
  /// Returns null, deleting the input, if it is shorter than 0.3 seconds.
  ({String path, Duration duration})? finishPcm(String pcmPath) {
    final pcm = File(pcmPath);
    if (!pcm.existsSync()) return null;
    var size = pcm.lengthSync();
    size -= size % 2;
    if (size > maxRecordBytes) size = maxRecordBytes;
    if (size < recordSampleRate * 2 * 3 ~/ 10) {
      pcm.deleteSync();
      return null;
    }
    final path = recordingPath('${newId()}.wav');
    final input = pcm.openSync();
    final output = File(path).openSync(mode: FileMode.write);
    try {
      output.writeFromSync(_wavHeader(size));
      var left = size;
      while (left > 0) {
        final chunk = input.readSync(left < 65536 ? left : 65536);
        if (chunk.isEmpty) break;
        output.writeFromSync(chunk);
        left -= chunk.length;
      }
    } finally {
      input.closeSync();
      output.closeSync();
    }
    pcm.deleteSync();
    return (
      path: path,
      duration: Duration(milliseconds: size * 500 ~/ recordSampleRate),
    );
  }

  /// PCM files of recordings that were cut off by the app closing.
  List<String> leftoverPcm() => [
    for (final f in Directory('${root.path}/recordings').listSync())
      if (f.path.endsWith('.pcm')) f.path,
  ];

  static Uint8List _wavHeader(int size) {
    final bytes = Uint8List(44)
      ..setAll(0, 'RIFF'.codeUnits)
      ..setAll(8, 'WAVEfmt '.codeUnits)
      ..setAll(36, 'data'.codeUnits);
    ByteData.sublistView(bytes)
      ..setUint32(4, 36 + size, Endian.little)
      ..setUint32(16, 16, Endian.little)
      ..setUint16(20, 1, Endian.little)
      ..setUint16(22, 1, Endian.little)
      ..setUint32(24, recordSampleRate, Endian.little)
      ..setUint32(28, recordSampleRate * 2, Endian.little)
      ..setUint16(32, 2, Endian.little)
      ..setUint16(34, 16, Endian.little)
      ..setUint32(40, size, Endian.little);
    return bytes;
  }
}
