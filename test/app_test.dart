import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'fakes.dart';

void main() {
  testWidgets('records, saves and opens the effects', (tester) async {
    final recorder = FakeRecorder();
    final store = tempStore();
    await pumpApp(tester, store, recorder: recorder);

    await tester.tap(find.byKey(const Key('record')));
    await tester.pump();
    recorder.data.add(secondOfPcm());
    await tester.pump();
    expect(find.text('0:01'), findsOneWidget);
    await tester.tap(find.byKey(const Key('record')));
    await tester.pumpAndSettle();

    expect(store.load().single.duration, const Duration(seconds: 1));
    expect(find.byKey(const Key('effect-robot')), findsOneWidget);
  });

  testWidgets('a denied microphone still offers import', (tester) async {
    await pumpApp(tester, tempStore(), recorder: FakeRecorder(allowed: false));
    await tester.tap(find.byKey(const Key('record')));
    await tester.pumpAndSettle();
    expect(find.textContaining('Microphone access is off'), findsOneWidget);
    expect(find.text('Import audio file'), findsOneWidget);
  });

  testWidgets('previews an effect and saves it', (tester) async {
    final player = FakePlayer();
    final store = tempStore();
    seed(store, 'Test');
    await pumpApp(tester, store, player: player);

    await tester.tap(find.text('My recordings'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Test'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('effect-robot')));
    await tester.pumpAndSettle();
    expect(player.played.single, contains('_robot_'));
    await tester.tap(find.byKey(const Key('save')));
    await tester.pumpAndSettle();

    expect(find.text('Share'), findsOneWidget);
    expect(File(store.load().single.exports.single.path).existsSync(), isTrue);
  });

  testWidgets('renames and deletes', (tester) async {
    final store = tempStore();
    seed(store, 'Test');
    await pumpApp(tester, store);
    await tester.tap(find.text('My recordings'));
    await tester.pumpAndSettle();

    await tester.tap(find.byType(PopupMenuButton<String>));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Rename'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextFormField), 'New name');
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();
    expect(store.load().single.name, 'New name');

    await tester.tap(find.byType(PopupMenuButton<String>));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Delete'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Delete'));
    await tester.pumpAndSettle();
    expect(store.load(), isEmpty);
  });

  test('keeps a recording cut off by the app closing', () {
    final store = tempStore();
    File(store.recordingPath('lost.pcm')).writeAsBytesSync(secondOfPcm());
    final done = store.finishPcm(store.leftoverPcm().single)!;
    expect(done.duration, const Duration(seconds: 1));
    expect(store.leftoverPcm(), isEmpty);
  });

  for (final locale in const [Locale('en'), Locale('ko')]) {
    testWidgets('no overflow on a small screen ($locale)', (tester) async {
      tester.view.physicalSize = const Size(360, 640);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final store = tempStore();
      seed(store, '아주 긴 녹음 이름 A very long recording name ' * 4);
      await pumpApp(tester, store, locale: locale);
      expect(tester.takeException(), isNull);

      await tester.tap(find.byIcon(Icons.library_music_outlined));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      await tester.tap(find.textContaining('very long'));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      await tester.tap(find.byIcon(Icons.content_cut));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    });
  }
}
