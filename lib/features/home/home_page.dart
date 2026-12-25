import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/app_info.dart';
import '../../core/l10n.dart';
import '../../data/providers.dart';
import '../common.dart';
import '../library/library_page.dart';
import '../record/record_page.dart';
import '../settings/settings_page.dart';

class HomePage extends ConsumerStatefulWidget {
  const HomePage({super.key});

  @override
  ConsumerState<HomePage> createState() => _HomePageState();
}

class _HomePageState extends ConsumerState<HomePage> {
  var _tab = 0;
  var _recording = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final count = ref
          .read(libraryProvider.notifier)
          .recover(context.t('Recovered recording', '복구한 녹음'));
      if (count > 0) {
        showMessage(
          context,
          context.t('An unfinished recording was saved.', '끝내지 못한 녹음을 저장했습니다.'),
        );
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(context.t(AppInfo.nameEn, AppInfo.nameKo)),
        actions: [
          IconButton(
            tooltip: context.t('Settings', '설정'),
            icon: const Icon(Icons.settings_outlined),
            onPressed: () => Navigator.of(context).push(
              MaterialPageRoute<void>(builder: (_) => const SettingsPage()),
            ),
          ),
        ],
      ),
      // Both stay built, so switching tabs does not end a recording.
      body: IndexedStack(
        index: _tab,
        children: [
          RecordPage(onRecording: (value) => _recording = value),
          const LibraryPage(),
        ],
      ),
      bottomNavigationBar: NavigationBar(
        selectedIndex: _tab,
        onDestinationSelected: (i) {
          // Playing anything would cut off the microphone.
          if (_recording && i != 0) {
            showMessage(
              context,
              context.t('Stop recording first.', '먼저 녹음을 정지하세요.'),
            );
            return;
          }
          ref.read(playingProvider.notifier).stop();
          setState(() => _tab = i);
        },
        destinations: [
          NavigationDestination(
            icon: const Icon(Icons.mic_none),
            selectedIcon: const Icon(Icons.mic),
            label: context.t('Record', '녹음'),
          ),
          NavigationDestination(
            icon: const Icon(Icons.library_music_outlined),
            selectedIcon: const Icon(Icons.library_music),
            label: context.t('My recordings', '내 녹음'),
          ),
        ],
      ),
    );
  }
}
