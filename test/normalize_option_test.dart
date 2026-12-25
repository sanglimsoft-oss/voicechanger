import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'fakes.dart';

void main() {
  testWidgets('boost renders the original again, louder', (tester) async {
    final player = FakePlayer();
    final processor = FakeProcessor();
    final store = tempStore();
    seed(store, 'Test');
    await pumpApp(tester, store, player: player, processor: processor);
    await tester.tap(find.text('My recordings'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Test'));
    await tester.pumpAndSettle();

    await tester.scrollUntilVisible(
      find.byKey(const Key('boost')),
      200,
      scrollable: find.byType(Scrollable).last,
    );
    await tester.tap(find.byKey(const Key('boost')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('play')));
    await tester.pumpAndSettle();

    expect(processor.boosts, [true]);
    expect(player.played.single, contains('_boost'));
  });
}
