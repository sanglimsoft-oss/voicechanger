import 'dart:convert';

import 'package:test/test.dart';
import 'package:voicechanger_core/voicechanger_core.dart';

import 'signal.dart';

void main() {
  test('presets are distinct and all run', () {
    expect(effectPresets.length, inInclusiveRange(12, 15));
    expect({for (final p in effectPresets) p.id}, hasLength(15));
    final tone = sine(200, frames: 1600);
    for (final preset in effectPresets) {
      final out = preset.chain.apply(tone);
      expect(out.frames, greaterThan(0), reason: preset.id);
      expect(out.samples.every((v) => v.abs() <= 1), isTrue, reason: preset.id);
    }
  });

  test('chain JSON round trip ignores unknown fields', () {
    for (final preset in effectPresets) {
      final json =
          jsonDecode(jsonEncode(preset.chain.toJson())) as Map<String, Object?>;
      json['extra'] = 1;
      expect(EffectChain.fromJson(json).toJson(), preset.chain.toJson());
    }
    final step = EffectStep.fromJson({'type': 'speed', 'other': 'x'});
    expect(step.values, {'factor': 1});
  });

  test('broken chains throw FormatException', () {
    for (final json in <Map<String, Object?>>[
      {},
      {'version': 1, 'steps': 3},
      {
        'version': 1,
        'steps': <Object?>[3],
      },
      {
        'version': 1,
        'steps': [
          {'type': 'nope'},
        ],
      },
      {
        'version': 1,
        'steps': [
          {'type': 'speed', 'factor': 9},
        ],
      },
      {
        'version': 1,
        'steps': [
          {'type': 'speed', 'factor': 'x'},
        ],
      },
    ]) {
      expect(() => EffectChain.fromJson(json), throwsFormatException);
    }
  });

  test('steps validate and copy', () {
    final step = EffectStep(EffectType.echo, {'mix': 0.2});
    expect(step.values['delay'], 0.25);
    expect(step.copyWith(values: {'delay': 0.5}).values['mix'], 0.2);
    expect(step.copyWith(type: EffectType.reverse).values, isEmpty);
    expect(
      () => EffectStep(EffectType.echo, {'volume': 1}),
      throwsArgumentError,
    );
  });

  test('controls build only the steps that are needed', () {
    expect(VoiceControls().toChain().steps, isEmpty);
    final chain = VoiceControls(semitones: 3, reverb: 0.5).toChain();
    expect(
      [for (final s in chain.steps) s.type],
      [EffectType.pitch, EffectType.reverb],
    );
    // Room 0.3 + 0.6 * 0.5, mix 0.6 * 0.5.
    expect(chain.steps.last.values['room'], closeTo(0.6, 1e-9));
    expect(chain.steps.last.values['mix'], closeTo(0.3, 1e-9));
  });

  test('controls JSON and limits', () {
    final controls = VoiceControls(semitones: -2, speed: 1.25, reverb: 1);
    expect(
      VoiceControls.fromJson(controls.toJson()).toJson(),
      controls.toJson(),
    );
    expect(VoiceControls.fromJson({'version': 1}).speed, 1);
    expect(
      () => VoiceControls.fromJson({'version': 1, 'speed': 5}),
      throwsFormatException,
    );
    expect(() => controls.copyWith(reverb: 2), throwsArgumentError);
  });
}
