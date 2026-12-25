import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:sanglimsoft_design/sanglimsoft_design.dart';
import 'package:voicechanger_core/voicechanger_core.dart';

import '../core/l10n.dart';
import '../data/library.dart';
import '../data/providers.dart';

void showMessage(BuildContext context, String text) {
  ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(text)));
}

/// A file name that is safe to hand to other apps.
String exportFileName(BuildContext context, Recording r, Export e) {
  final base = '${r.name} - ${effectName(context, e.effect)}'.replaceAll(
    RegExp(r'[\\/:*?"<>|\x00-\x1f]'),
    '_',
  );
  return '${String.fromCharCodes(base.runes.take(60))}.m4a';
}

/// Share and "save to files" for a saved result.
Future<void> showExportActions(
  BuildContext context,
  WidgetRef ref,
  Recording recording,
  Export export,
) {
  final files = ref.read(filesProvider);
  final name = exportFileName(context, recording, export);
  return showModalBottomSheet<void>(
    context: context,
    showDragHandle: true,
    builder: (sheet) => SafeArea(
      child: SingleChildScrollView(
        child: Column(
          children: [
            ListTile(
              title: Text(name, maxLines: 2, overflow: TextOverflow.ellipsis),
            ),
            ListTile(
              leading: const Icon(Icons.share_outlined),
              title: Text(context.t('Share', '공유')),
              onTap: () async {
                final box = sheet.findRenderObject() as RenderBox?;
                final origin = box == null
                    ? null
                    : box.localToGlobal(Offset.zero) & box.size;
                Navigator.pop(sheet);
                try {
                  await files.share(export.path, name, origin);
                } on Object {
                  if (context.mounted) {
                    showMessage(
                      context,
                      context.t('Could not share.', '공유하지 못했습니다.'),
                    );
                  }
                }
              },
            ),
            ListTile(
              leading: const Icon(Icons.save_alt),
              title: Text(context.t('Save to files', '파일로 저장')),
              onTap: () async {
                Navigator.pop(sheet);
                try {
                  final bytes = File(export.path).readAsBytesSync();
                  if (await files.saveCopy(bytes, name) && context.mounted) {
                    showMessage(context, context.t('Saved.', '저장했습니다.'));
                  }
                } on Object {
                  if (context.mounted) {
                    showMessage(
                      context,
                      context.t('Could not save.', '저장하지 못했습니다.'),
                    );
                  }
                }
              },
            ),
          ],
        ),
      ),
    ),
  );
}

/// A [Waveform] on its own panel.
class WaveformPanel extends StatelessWidget {
  const WaveformPanel(this.peaks, {super.key, this.start = 0, this.end = 1});

  final List<Peak> peaks;
  final double start;
  final double end;

  @override
  Widget build(BuildContext context) => Card(
    child: Padding(
      padding: const EdgeInsets.all(SlGap.s),
      child: SizedBox(
        height: 80,
        width: double.infinity,
        child: Waveform(peaks, start: start, end: end),
      ),
    ),
  );
}

/// Vertical bars for a waveform; bars outside [start]..[end] are dimmed.
class Waveform extends StatelessWidget {
  const Waveform(this.peaks, {super.key, this.start = 0, this.end = 1});

  final List<Peak> peaks;
  final double start;
  final double end;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return CustomPaint(
      size: const Size(double.infinity, 96),
      painter: _WaveformPainter(
        peaks,
        start,
        end,
        colors.primary,
        colors.outlineVariant,
      ),
    );
  }
}

class _WaveformPainter extends CustomPainter {
  _WaveformPainter(this.peaks, this.start, this.end, this.on, this.off);

  final List<Peak> peaks;
  final double start;
  final double end;
  final Color on;
  final Color off;

  @override
  void paint(Canvas canvas, Size size) {
    if (peaks.isEmpty) return;
    final step = size.width / peaks.length;
    final paint = Paint()..strokeWidth = step * 0.6;
    for (var i = 0; i < peaks.length; i++) {
      final at = (i + 0.5) / peaks.length;
      paint.color = at >= start && at <= end ? on : off;
      final level = peaks[i].max.abs() > peaks[i].min.abs()
          ? peaks[i].max.abs()
          : peaks[i].min.abs();
      final half = 1 + level.clamp(0, 1) * (size.height / 2 - 1);
      canvas.drawLine(
        Offset(i * step + step / 2, size.height / 2 - half),
        Offset(i * step + step / 2, size.height / 2 + half),
        paint,
      );
    }
  }

  // Callers hand over a new list when the levels change.
  @override
  bool shouldRepaint(_WaveformPainter old) =>
      !identical(old.peaks, peaks) ||
      old.start != start ||
      old.end != end ||
      old.on != on ||
      old.off != off;
}
