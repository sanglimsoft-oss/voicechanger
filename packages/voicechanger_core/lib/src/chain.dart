import 'clip.dart';
import 'edit.dart';
import 'effects.dart';
import 'filters.dart';
import 'modulation.dart';
import 'reverb.dart';
import 'time_pitch.dart';

/// The effects a chain can use, with the range and default of each parameter.
enum EffectType {
  /// Pitch shift with unchanged length.
  pitch({'semitones': (min: -12, max: 12, initial: 0)}),

  /// Speed change with unchanged pitch.
  speed({'factor': (min: 0.5, max: 2, initial: 1)}),

  /// Backwards playback.
  reverse({}),

  /// Repeating echo.
  echo({
    'delay': (min: 0.02, max: 1, initial: 0.25),
    'feedback': (min: 0, max: 0.9, initial: 0.4),
    'mix': (min: 0, max: 1, initial: 0.5),
  }),

  /// Room reverberation.
  reverb({
    'room': (min: 0, max: 1, initial: 0.5),
    'damping': (min: 0, max: 1, initial: 0.5),
    'mix': (min: 0, max: 1, initial: 0.3),
  }),

  /// Robotic ring modulation.
  ringModulation({
    'frequency': (min: 1, max: 2000, initial: 50),
    'mix': (min: 0, max: 1, initial: 1),
  }),

  /// Band limiting, as heard on telephones and radios.
  bandPass({
    'low': (min: 20, max: 1500, initial: 300),
    'high': (min: 1600, max: 12000, initial: 3400),
  }),

  /// Soft clipping.
  distortion({
    'drive': (min: 1, max: 50, initial: 5),
    'mix': (min: 0, max: 1, initial: 1),
  }),

  /// Pulsing volume.
  tremolo({
    'rate': (min: 0.1, max: 20, initial: 5),
    'depth': (min: 0, max: 1, initial: 0.5),
  }),

  /// Wobbling pitch.
  vibrato({
    'rate': (min: 0.1, max: 14, initial: 5),
    'depthMs': (min: 0, max: 10, initial: 2),
  }),

  /// Several voices at once.
  chorus({
    'rate': (min: 0.1, max: 5, initial: 1.5),
    'depthMs': (min: 0, max: 10, initial: 3),
    'mix': (min: 0, max: 1, initial: 0.5),
  });

  const EffectType(this.parameters);

  /// Parameter names with their limits and defaults.
  final Map<String, ({double min, double max, double initial})> parameters;
}

/// One effect with its settings.
class EffectStep {
  /// Creates a step; missing parameters take their defaults.
  EffectStep(this.type, [Map<String, double> values = const {}])
      : values = Map.unmodifiable({
          for (final entry in type.parameters.entries)
            entry.key: values[entry.key] ?? entry.value.initial,
        }) {
    for (final name in values.keys) {
      if (!type.parameters.containsKey(name)) {
        throw ArgumentError.value(name, 'values', 'unknown for ${type.name}');
      }
    }
    for (final entry in type.parameters.entries) {
      final v = this.values[entry.key]!;
      if (!(v >= entry.value.min && v <= entry.value.max)) {
        throw ArgumentError.value(v, entry.key, 'out of range');
      }
    }
  }

  /// Reads a step written by [toJson]; unknown parameters are ignored.
  factory EffectStep.fromJson(Map<String, Object?> json) {
    final type = EffectType.values.asNameMap()[json['type']];
    if (type == null) {
      throw FormatException('unknown effect: ${json['type']}');
    }
    final values = <String, double>{};
    for (final name in type.parameters.keys) {
      if (!json.containsKey(name)) continue;
      final value = json[name];
      if (value is! num) throw FormatException('"$name" must be a number');
      values[name] = value.toDouble();
    }
    try {
      return EffectStep(type, values);
    } on ArgumentError catch (e) {
      throw FormatException('invalid ${type.name}: ${e.name}');
    }
  }

  /// Which effect.
  final EffectType type;

  /// All parameters of [type].
  final Map<String, double> values;

  /// A copy with another type or some parameters replaced.
  EffectStep copyWith({EffectType? type, Map<String, double>? values}) =>
      EffectStep(type ?? this.type, {
        if (type == null || type == this.type) ...this.values,
        ...?values,
      });

  /// JSON form: the type name and its parameters.
  Map<String, Object?> toJson() => {'type': type.name, ...values};

  /// Runs this effect on [clip].
  AudioClip apply(AudioClip clip) {
    double v(String name) => values[name]!;
    return switch (type) {
      EffectType.pitch => shiftPitch(clip, v('semitones')),
      EffectType.speed => changeSpeed(clip, v('factor')),
      EffectType.reverse => reverse(clip),
      EffectType.echo => echo(
          clip,
          delay: v('delay'),
          feedback: v('feedback'),
          mix: v('mix'),
        ),
      EffectType.reverb => reverb(
          clip,
          room: v('room'),
          damping: v('damping'),
          mix: v('mix'),
        ),
      EffectType.ringModulation => ringModulate(
          clip,
          frequency: v('frequency'),
          mix: v('mix'),
        ),
      EffectType.bandPass => bandPass(clip, low: v('low'), high: v('high')),
      EffectType.distortion => distort(clip, drive: v('drive'), mix: v('mix')),
      EffectType.tremolo => tremolo(clip, rate: v('rate'), depth: v('depth')),
      EffectType.vibrato => vibrato(
          clip,
          rate: v('rate'),
          depthMs: v('depthMs'),
        ),
      EffectType.chorus => chorus(
          clip,
          rate: v('rate'),
          depthMs: v('depthMs'),
          mix: v('mix'),
        ),
    };
  }
}

/// Effects applied one after another.
class EffectChain {
  /// Creates a chain.
  EffectChain([List<EffectStep> steps = const []])
      : steps = List.unmodifiable(steps);

  /// Reads a chain written by [toJson].
  factory EffectChain.fromJson(Map<String, Object?> json) {
    if (json['version'] != 1) {
      throw FormatException('unsupported version: ${json['version']}');
    }
    final list = json['steps'];
    if (list is! List) throw const FormatException('"steps" must be a list');
    return EffectChain([
      for (final item in list)
        if (item is Map<String, Object?>)
          EffectStep.fromJson(item)
        else
          throw const FormatException('step must be an object'),
    ]);
  }

  /// The effects in processing order.
  final List<EffectStep> steps;

  /// A copy with other steps.
  EffectChain copyWith({List<EffectStep>? steps}) =>
      EffectChain(steps ?? this.steps);

  /// JSON form with `version: 1`.
  Map<String, Object?> toJson() => {
        'version': 1,
        'steps': [for (final s in steps) s.toJson()],
      };

  /// Runs all steps, then keeps the result within full scale.
  AudioClip apply(AudioClip clip) => steps.isEmpty
      ? clip
      : preventClipping(steps.fold(clip, (c, step) => step.apply(c)));
}
