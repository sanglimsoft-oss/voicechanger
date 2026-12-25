import 'chain.dart';

/// The three sliders for manual adjustment.
class VoiceControls {
  /// Creates settings; the defaults change nothing.
  VoiceControls({this.semitones = 0, this.speed = 1, this.reverb = 0}) {
    _check(semitones, minSemitones, maxSemitones, 'semitones');
    _check(speed, minSpeed, maxSpeed, 'speed');
    _check(reverb, 0, 1, 'reverb');
  }

  /// Reads settings written by [toJson]; absent fields take their defaults.
  factory VoiceControls.fromJson(Map<String, Object?> json) {
    if (json['version'] != 1) {
      throw FormatException('unsupported version: ${json['version']}');
    }
    double read(String name, double fallback) {
      final value = json.containsKey(name) ? json[name] : fallback;
      if (value is! num) throw FormatException('"$name" must be a number');
      return value.toDouble();
    }

    try {
      return VoiceControls(
        semitones: read('semitones', 0),
        speed: read('speed', 1),
        reverb: read('reverb', 0),
      );
    } on ArgumentError catch (e) {
      throw FormatException('invalid controls: ${e.name}');
    }
  }

  /// Lowest pitch setting.
  static const double minSemitones = -12;

  /// Highest pitch setting.
  static const double maxSemitones = 12;

  /// Slowest speed setting.
  static const double minSpeed = 0.5;

  /// Fastest speed setting.
  static const double maxSpeed = 2;

  /// Pitch change in semitones.
  final double semitones;

  /// Playback speed.
  final double speed;

  /// Amount of reverberation, 0..1.
  final double reverb;

  /// A copy with some fields replaced.
  VoiceControls copyWith({double? semitones, double? speed, double? reverb}) =>
      VoiceControls(
        semitones: semitones ?? this.semitones,
        speed: speed ?? this.speed,
        reverb: reverb ?? this.reverb,
      );

  /// JSON form with `version: 1`.
  Map<String, Object?> toJson() => {
        'version': 1,
        'semitones': semitones,
        'speed': speed,
        'reverb': reverb,
      };

  /// The chain for these settings; untouched sliders add no step.
  EffectChain toChain() => EffectChain([
        if (semitones != 0)
          EffectStep(EffectType.pitch, {'semitones': semitones}),
        if (speed != 1) EffectStep(EffectType.speed, {'factor': speed}),
        if (reverb > 0)
          EffectStep(EffectType.reverb, {
            'room': 0.3 + 0.6 * reverb,
            'mix': 0.6 * reverb,
          }),
      ]);

  static void _check(double value, double min, double max, String name) {
    if (!(value >= min && value <= max)) {
      throw ArgumentError.value(value, name, 'must be in $min..$max');
    }
  }
}
