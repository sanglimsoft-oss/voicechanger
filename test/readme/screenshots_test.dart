// Walks through the main screens with made-up data. To save them for the README:
// SHOTS=1 flutter test test/readme
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:voicechanger/data/library.dart';

import '../fakes.dart';
import 'shot.dart';

void main() {
  setUpAll(loadShotFonts);

  testWidgets('screenshots', (tester) async {
    usePhone(tester);
    final store = tempStore();
    final pcm = store.recordingPath('seed.pcm');
    File(pcm).writeAsBytesSync(secondOfPcm());
    final done = store.finishPcm(pcm)!;
    Recording entry(String id, String name, int day, int seconds) => Recording(
      id: id,
      name: name,
      path: File(done.path).copySync(store.recordingPath('$id.wav')).path,
      duration: Duration(seconds: seconds),
      createdAt: DateTime(2026, 12, day),
    );
    store.save([
      entry('a', 'Birthday greeting', 19, 12),
      entry('b', 'Story time dragon', 12, 47),
      entry('c', 'Answering message', 5, 8),
    ]);
    await pumpApp(tester, store, locale: const Locale('en'));
    await saveShot(tester, 'home');

    await tester.tap(find.text('My recordings'));
    await tester.pumpAndSettle();
    await saveShot(tester, 'recordings');

    await tester.tap(find.text('Birthday greeting'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('effect-robot')));
    await tester.pumpAndSettle();
    await saveShot(tester, 'effects');
  });
}
