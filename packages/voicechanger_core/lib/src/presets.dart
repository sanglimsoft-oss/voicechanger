import 'chain.dart';

/// A ready-made chain. The app supplies the localized name for [id].
class EffectPreset {
  /// Creates a preset.
  const EffectPreset(this.id, this.chain);

  /// Stable identifier.
  final String id;

  /// What the preset does.
  final EffectChain chain;
}

EffectPreset _preset(String id, List<EffectStep> steps) =>
    EffectPreset(id, EffectChain(steps));

EffectStep _pitch(double semitones) =>
    EffectStep(EffectType.pitch, {'semitones': semitones});

EffectStep _speed(double factor) =>
    EffectStep(EffectType.speed, {'factor': factor});

EffectStep _band(double low, double high) =>
    EffectStep(EffectType.bandPass, {'low': low, 'high': high});

/// The built-in presets.
final List<EffectPreset> effectPresets = List.unmodifiable([
  _preset('higher', [_pitch(4)]),
  _preset('lower', [_pitch(-4)]),
  _preset('tiny', [_pitch(9), _speed(1.15)]),
  _preset('giant', [
    _pitch(-8),
    _speed(0.9),
    EffectStep(EffectType.reverb, {'room': 0.4, 'mix': 0.2}),
  ]),
  _preset('robot', [
    EffectStep(EffectType.ringModulation, {'frequency': 60, 'mix': 0.85}),
  ]),
  _preset('echo', [EffectStep(EffectType.echo)]),
  _preset('cave', [
    EffectStep(EffectType.echo, {'delay': 0.18, 'mix': 0.35}),
    EffectStep(EffectType.reverb, {'room': 0.85, 'mix': 0.45}),
  ]),
  _preset('telephone', [_band(300, 3400)]),
  _preset('radio', [
    _band(500, 4500),
    EffectStep(EffectType.distortion, {'drive': 3, 'mix': 0.4}),
  ]),
  _preset('megaphone', [
    _band(600, 3000),
    EffectStep(EffectType.distortion, {'drive': 12}),
  ]),
  _preset('fast', [_speed(1.5)]),
  _preset('slow', [_speed(0.7)]),
  _preset('reverse', [EffectStep(EffectType.reverse)]),
  _preset('choir', [
    EffectStep(EffectType.chorus, {'mix': 0.9}),
    EffectStep(EffectType.reverb),
  ]),
  _preset('alien', [
    _pitch(3),
    EffectStep(EffectType.vibrato, {'rate': 9, 'depthMs': 1.5}),
    EffectStep(EffectType.ringModulation, {'frequency': 220, 'mix': 0.35}),
  ]),
]);
