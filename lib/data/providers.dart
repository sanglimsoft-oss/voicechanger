import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../audio/codec.dart';
import '../audio/devices.dart';
import '../audio/processor.dart';
import 'library.dart';

/// Overridden in main once the app folder is known.
final storeProvider = Provider<LibraryStore>((_) => throw UnimplementedError());

final processorProvider = Provider((_) => const AudioProcessor());
final codecProvider = Provider((_) => const AudioCodec());
final filesProvider = Provider((_) => const Files());
final recorderProvider = Provider<VoiceRecorder>((_) => MicRecorder());
final playerProvider = Provider<VoicePlayer>((_) => DeviceVoicePlayer());

final libraryProvider = NotifierProvider<Library, List<Recording>>(Library.new);

class Library extends Notifier<List<Recording>> {
  LibraryStore get _store => ref.read(storeProvider);

  @override
  List<Recording> build() => ref.watch(storeProvider).load();

  void _set(List<Recording> next) {
    _store.save(next);
    state = next;
  }

  Recording add(String name, String path, Duration duration) {
    final recording = Recording(
      id: _store.newId(),
      name: name,
      path: path,
      duration: duration,
      createdAt: DateTime.now(),
    );
    _set([recording, ...state]);
    return recording;
  }

  /// Saves recordings that were cut off when the app was closed.
  int recover(String name) {
    var count = 0;
    for (final pcm in _store.leftoverPcm()) {
      final done = _store.finishPcm(pcm);
      if (done == null) continue;
      add(name, done.path, done.duration);
      count++;
    }
    return count;
  }

  void rename(String id, String name) =>
      _set([for (final r in state) r.id == id ? r.copyWith(name: name) : r]);

  void remove(String id) {
    for (final r in state.where((r) => r.id == id)) {
      for (final path in [r.path, ...r.exports.map((e) => e.path)]) {
        _delete(path);
      }
    }
    _store.clearCache(id);
    _set(state.where((r) => r.id != id).toList());
  }

  void addExport(String id, Export export) => _set([
    for (final r in state)
      r.id == id ? r.copyWith(exports: [export, ...r.exports]) : r,
  ]);

  void removeExport(String id, String path) {
    _delete(path);
    _set([
      for (final r in state)
        r.id == id
            ? r.copyWith(
                exports: r.exports.where((e) => e.path != path).toList(),
              )
            : r,
    ]);
  }

  void _delete(String path) {
    final file = File(path);
    if (file.existsSync()) file.deleteSync();
  }
}

/// The path being played, or null.
final playingProvider = NotifierProvider<Playing, String?>(Playing.new);

class Playing extends Notifier<String?> {
  @override
  String? build() {
    final sub = ref.watch(playerProvider).completed.listen((_) => state = null);
    ref.onDispose(sub.cancel);
    return null;
  }

  Future<void> play(String path) async {
    state = path;
    try {
      await ref.read(playerProvider).play(path);
    } on Object {
      state = null;
      rethrow;
    }
  }

  Future<void> stop() async {
    // A page closing with the app can call this after the container is gone.
    if (!ref.mounted || state == null) return;
    state = null;
    await ref.read(playerProvider).stop();
  }
}
