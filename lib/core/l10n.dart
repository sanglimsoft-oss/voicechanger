import 'package:flutter/widgets.dart';

/// Picks the Korean or English text for the current locale.
extension L10n on BuildContext {
  String t(String en, String ko) =>
      Localizations.localeOf(this).languageCode == 'ko' ? ko : en;
}

String formatDuration(Duration d) {
  final s = d.inSeconds;
  return '${s ~/ 60}:${(s % 60).toString().padLeft(2, '0')}';
}

/// Names of the built-in effects. Generic words only.
const _effectNames = <String, (String, String)>{
  'original': ('Original', '원본'),
  'higher': ('Higher', '높게'),
  'lower': ('Lower', '낮게'),
  'tiny': ('Tiny', '작은 목소리'),
  'giant': ('Giant', '거인'),
  'robot': ('Robot', '로봇'),
  'echo': ('Echo', '메아리'),
  'cave': ('Cave', '동굴'),
  'telephone': ('Telephone', '전화기'),
  'radio': ('Radio', '라디오'),
  'megaphone': ('Megaphone', '확성기'),
  'fast': ('Fast', '빠르게'),
  'slow': ('Slow', '느리게'),
  'reverse': ('Reverse', '거꾸로'),
  'choir': ('Choir', '합창'),
  'alien': ('Alien', '외계인'),
};

String effectName(BuildContext context, String id) {
  final names = _effectNames[id];
  return names == null ? id : context.t(names.$1, names.$2);
}
