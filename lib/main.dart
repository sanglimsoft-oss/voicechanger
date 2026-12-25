import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path_provider/path_provider.dart';

import 'app.dart';
import 'data/library.dart';
import 'data/providers.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final root = await getApplicationSupportDirectory();
  final store = LibraryStore(root);
  runApp(
    ProviderScope(
      overrides: [storeProvider.overrideWithValue(store)],
      child: const App(),
    ),
  );
}
