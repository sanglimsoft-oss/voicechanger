import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:sanglimsoft_design/sanglimsoft_design.dart';

import '../../core/l10n.dart';
import '../../data/library.dart';
import '../../data/providers.dart';
import '../common.dart';
import '../effects/effects_page.dart';

/// Recordings and the results saved from them.
class LibraryPage extends ConsumerWidget {
  const LibraryPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final recordings = ref.watch(libraryProvider);
    if (recordings.isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(SlGap.l),
          child: Text(
            context.t(
              'No recordings yet. Record or import one first.',
              '아직 녹음이 없습니다. 먼저 녹음하거나 파일을 가져오세요.',
            ),
            textAlign: TextAlign.center,
          ),
        ),
      );
    }
    return ListView.separated(
      padding: const EdgeInsets.all(SlGap.m),
      itemCount: recordings.length,
      separatorBuilder: (_, _) => const SizedBox(height: SlGap.s),
      itemBuilder: (context, i) => Card(child: _RecordingTile(recordings[i])),
    );
  }
}

class _RecordingTile extends ConsumerWidget {
  const _RecordingTile(this.recording);

  final Recording recording;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final playing = ref.watch(playingProvider);
    final library = ref.read(libraryProvider.notifier);
    final date = MaterialLocalizations.of(context)
        .formatShortDate(recording.createdAt);
    Widget playButton(String path) => IconButton(
      tooltip: playing == path
          ? context.t('Stop', '정지')
          : context.t('Play', '재생'),
      icon: Icon(playing == path ? Icons.stop : Icons.play_arrow),
      onPressed: () async {
        final notifier = ref.read(playingProvider.notifier);
        try {
          await (playing == path ? notifier.stop() : notifier.play(path));
        } on Object {
          if (context.mounted) {
            showMessage(context, context.t('Could not play.', '재생하지 못했습니다.'));
          }
        }
      },
    );

    return Column(
      children: [
        ListTile(
          leading: playButton(recording.path),
          title: Text(
            recording.name,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
          ),
          subtitle: Text('${formatDuration(recording.duration)} · $date'),
          onTap: () async {
            await ref.read(playingProvider.notifier).stop();
            if (!context.mounted) return;
            Navigator.of(context).push(
              MaterialPageRoute<void>(
                builder: (_) => EffectsPage(recordingId: recording.id),
              ),
            );
          },
          trailing: PopupMenuButton<String>(
            onSelected: (action) => action == 'rename'
                ? _rename(context, ref)
                : _delete(context, ref),
            itemBuilder: (_) => [
              PopupMenuItem(
                value: 'rename',
                child: Text(context.t('Rename', '이름 바꾸기')),
              ),
              PopupMenuItem(
                value: 'delete',
                child: Text(context.t('Delete', '삭제')),
              ),
            ],
          ),
        ),
        for (final export in recording.exports)
          Padding(
            padding: const EdgeInsetsDirectional.only(start: SlGap.xl),
            child: ListTile(
              dense: true,
              leading: playButton(export.path),
              title: Text(effectName(context, export.effect)),
              subtitle: const Text('m4a'),
              onTap: () => showExportActions(context, ref, recording, export),
              trailing: IconButton(
                tooltip: context.t('Delete', '삭제'),
                icon: const Icon(Icons.delete_outline),
                onPressed: () async {
                  await ref.read(playingProvider.notifier).stop();
                  library.removeExport(recording.id, export.path);
                },
              ),
            ),
          ),
      ],
    );
  }

  Future<void> _rename(BuildContext context, WidgetRef ref) async {
    final library = ref.read(libraryProvider.notifier);
    var text = recording.name;
    final name = await showDialog<String>(
      context: context,
      builder: (dialog) => AlertDialog(
        scrollable: true,
        title: Text(context.t('Rename', '이름 바꾸기')),
        content: TextFormField(
          initialValue: text,
          autofocus: true,
          maxLength: 60,
          onChanged: (v) => text = v,
          onFieldSubmitted: (v) => Navigator.pop(dialog, v),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialog),
            child: Text(context.t('Cancel', '취소')),
          ),
          TextButton(
            onPressed: () => Navigator.pop(dialog, text),
            child: Text(context.t('Save', '저장')),
          ),
        ],
      ),
    );
    if (name != null && name.trim().isNotEmpty) {
      library.rename(recording.id, name.trim());
    }
  }

  Future<void> _delete(BuildContext context, WidgetRef ref) async {
    final library = ref.read(libraryProvider.notifier);
    final playing = ref.read(playingProvider.notifier);
    final ok = await showDialog<bool>(
      context: context,
      builder: (dialog) => AlertDialog(
        scrollable: true,
        title: Text(context.t('Delete this recording?', '이 녹음을 삭제할까요?')),
        content: Text(
          context.t(
            'Its saved results are deleted too.',
            '저장한 결과 파일도 함께 삭제됩니다.',
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialog, false),
            child: Text(context.t('Cancel', '취소')),
          ),
          TextButton(
            onPressed: () => Navigator.pop(dialog, true),
            child: Text(context.t('Delete', '삭제')),
          ),
        ],
      ),
    );
    if (ok != true) return;
    await playing.stop();
    library.remove(recording.id);
  }
}
