import 'dart:math' as math;

class GuitarStringNote {
  final int stringNumber; // 6 (paling tebal) .. 1 (paling tipis)
  final String noteName; // e.g. "E", "A", "D#", "Eb"
  final int octave;
  final int midiNote;

  const GuitarStringNote({
    required this.stringNumber,
    required this.noteName,
    required this.octave,
    required this.midiNote,
  });

  String get fullLabel => '$noteName$octave';

  double frequencyHz([double a4Hz = 440.0]) {
    return a4Hz * math.pow(2.0, (midiNote - 69) / 12.0);
  }
}

class TuningPreset {
  final String id;
  final String name;
  final String subtitle;
  final List<GuitarStringNote> strings; // ordered 6 -> 1

  const TuningPreset({
    required this.id,
    required this.name,
    required this.subtitle,
    required this.strings,
  });

  String get notesSummary => strings.map((s) => s.noteName).join(' ');
}

const List<TuningPreset> kTuningPresets = [
  TuningPreset(
    id: 'standard',
    name: 'Standard E',
    subtitle: 'Stem standar paling umum',
    strings: [
      GuitarStringNote(stringNumber: 6, noteName: 'E', octave: 2, midiNote: 40),
      GuitarStringNote(stringNumber: 5, noteName: 'A', octave: 2, midiNote: 45),
      GuitarStringNote(stringNumber: 4, noteName: 'D', octave: 3, midiNote: 50),
      GuitarStringNote(stringNumber: 3, noteName: 'G', octave: 3, midiNote: 55),
      GuitarStringNote(stringNumber: 2, noteName: 'B', octave: 3, midiNote: 59),
      GuitarStringNote(stringNumber: 1, noteName: 'E', octave: 4, midiNote: 64),
    ],
  ),
  TuningPreset(
    id: 'drop_d',
    name: 'Drop D',
    subtitle: 'Senar 6 diturunkan ke D (Rock / Akustik)',
    strings: [
      GuitarStringNote(stringNumber: 6, noteName: 'D', octave: 2, midiNote: 38),
      GuitarStringNote(stringNumber: 5, noteName: 'A', octave: 2, midiNote: 45),
      GuitarStringNote(stringNumber: 4, noteName: 'D', octave: 3, midiNote: 50),
      GuitarStringNote(stringNumber: 3, noteName: 'G', octave: 3, midiNote: 55),
      GuitarStringNote(stringNumber: 2, noteName: 'B', octave: 3, midiNote: 59),
      GuitarStringNote(stringNumber: 1, noteName: 'E', octave: 4, midiNote: 64),
    ],
  ),
  TuningPreset(
    id: 'half_step_down',
    name: 'Half-Step Down (Eb)',
    subtitle: 'Semua senar turun ½ nada',
    strings: [
      GuitarStringNote(stringNumber: 6, noteName: 'Eb', octave: 2, midiNote: 39),
      GuitarStringNote(stringNumber: 5, noteName: 'Ab', octave: 2, midiNote: 44),
      GuitarStringNote(stringNumber: 4, noteName: 'Db', octave: 3, midiNote: 49),
      GuitarStringNote(stringNumber: 3, noteName: 'Gb', octave: 3, midiNote: 54),
      GuitarStringNote(stringNumber: 2, noteName: 'Bb', octave: 3, midiNote: 58),
      GuitarStringNote(stringNumber: 1, noteName: 'Eb', octave: 4, midiNote: 63),
    ],
  ),
  TuningPreset(
    id: 'full_step_down',
    name: 'D Standard',
    subtitle: 'Semua senar turun 1 nada penuh',
    strings: [
      GuitarStringNote(stringNumber: 6, noteName: 'D', octave: 2, midiNote: 38),
      GuitarStringNote(stringNumber: 5, noteName: 'G', octave: 2, midiNote: 43),
      GuitarStringNote(stringNumber: 4, noteName: 'C', octave: 3, midiNote: 48),
      GuitarStringNote(stringNumber: 3, noteName: 'F', octave: 3, midiNote: 53),
      GuitarStringNote(stringNumber: 2, noteName: 'A', octave: 3, midiNote: 57),
      GuitarStringNote(stringNumber: 1, noteName: 'D', octave: 4, midiNote: 62),
    ],
  ),
  TuningPreset(
    id: 'open_g',
    name: 'Open G',
    subtitle: 'Petikan lepas langsung kunci G',
    strings: [
      GuitarStringNote(stringNumber: 6, noteName: 'D', octave: 2, midiNote: 38),
      GuitarStringNote(stringNumber: 5, noteName: 'G', octave: 2, midiNote: 43),
      GuitarStringNote(stringNumber: 4, noteName: 'D', octave: 3, midiNote: 50),
      GuitarStringNote(stringNumber: 3, noteName: 'G', octave: 3, midiNote: 55),
      GuitarStringNote(stringNumber: 2, noteName: 'B', octave: 3, midiNote: 59),
      GuitarStringNote(stringNumber: 1, noteName: 'D', octave: 4, midiNote: 62),
    ],
  ),
  TuningPreset(
    id: 'dadgad',
    name: 'DADGAD',
    subtitle: 'Populer untuk fingerstyle & akustik',
    strings: [
      GuitarStringNote(stringNumber: 6, noteName: 'D', octave: 2, midiNote: 38),
      GuitarStringNote(stringNumber: 5, noteName: 'A', octave: 2, midiNote: 45),
      GuitarStringNote(stringNumber: 4, noteName: 'D', octave: 3, midiNote: 50),
      GuitarStringNote(stringNumber: 3, noteName: 'G', octave: 3, midiNote: 55),
      GuitarStringNote(stringNumber: 2, noteName: 'A', octave: 3, midiNote: 57),
      GuitarStringNote(stringNumber: 1, noteName: 'D', octave: 4, midiNote: 62),
    ],
  ),
  TuningPreset(
    id: 'drop_c',
    name: 'Drop C',
    subtitle: 'Nada berat untuk rock & metal',
    strings: [
      GuitarStringNote(stringNumber: 6, noteName: 'C', octave: 2, midiNote: 36),
      GuitarStringNote(stringNumber: 5, noteName: 'G', octave: 2, midiNote: 43),
      GuitarStringNote(stringNumber: 4, noteName: 'C', octave: 3, midiNote: 48),
      GuitarStringNote(stringNumber: 3, noteName: 'F', octave: 3, midiNote: 53),
      GuitarStringNote(stringNumber: 2, noteName: 'A', octave: 3, midiNote: 57),
      GuitarStringNote(stringNumber: 1, noteName: 'D', octave: 4, midiNote: 62),
    ],
  ),
];

enum GreenZoneTolerance {
  tight('tight', 'Ketat (Pro)', 3.0),
  standard('standard', 'Standar', 5.0),
  relaxed('relaxed', 'Santai (Pemula)', 8.0);

  final String id;
  final String label;
  final double cents;
  const GreenZoneTolerance(this.id, this.label, this.cents);

  static GreenZoneTolerance fromId(String? id) =>
      values.firstWhere((e) => e.id == id, orElse: () => standard);
}

enum GuitarFilterLevel {
  strict(
    'strict',
    'Ketat (Khusus Gitar)',
    'Paling kebal suara bicara, kipas, tepukan & bising sekitar',
  ),
  normal(
    'normal',
    'Normal',
    'Seimbang antara kepekaan senar lembut dan penyaringan bising',
  ),
  sensitive(
    'sensitive',
    'Sensitif',
    'Cocok untuk ruangan hening atau petikan gitar nilon sangat pelan',
  );

  final String id;
  final String label;
  final String description;
  const GuitarFilterLevel(this.id, this.label, this.description);

  static GuitarFilterLevel fromId(String? id) =>
      values.firstWhere((e) => e.id == id, orElse: () => strict);
}

class MatchedPitch {
  final String noteName;
  final int octave;
  final int? stringNumber;
  final double targetHz;
  final double detectedHz;
  final double cents; // negative = flat (rendah), positive = sharp (tinggi)

  const MatchedPitch({
    required this.noteName,
    required this.octave,
    required this.stringNumber,
    required this.targetHz,
    required this.detectedHz,
    required this.cents,
  });

  String get fullNote => '$noteName$octave';

  bool isInGreenZone(double toleranceCents) => cents.abs() <= toleranceCents;

  double greenMinHz(double toleranceCents) =>
      PitchMath.freqAtCents(targetHz, -toleranceCents);

  double greenMaxHz(double toleranceCents) =>
      PitchMath.freqAtCents(targetHz, toleranceCents);
}

class PitchMath {
  static const List<String> _chromaticNames = [
    'C', 'C#', 'D', 'Eb', 'E', 'F', 'F#', 'G', 'Ab', 'A', 'Bb', 'B',
  ];

  static double centsBetween(double detectedHz, double targetHz) {
    if (detectedHz <= 0 || targetHz <= 0) return 0.0;
    return 1200.0 * (math.log(detectedHz / targetHz) / math.ln2);
  }

  static double freqAtCents(double targetHz, double cents) {
    return targetHz * math.pow(2.0, cents / 1200.0);
  }

  static MatchedPitch matchToString(
    double detectedHz,
    GuitarStringNote targetString, {
    double a4Hz = 440.0,
  }) {
    final targetHz = targetString.frequencyHz(a4Hz);
    return MatchedPitch(
      noteName: targetString.noteName,
      octave: targetString.octave,
      stringNumber: targetString.stringNumber,
      targetHz: targetHz,
      detectedHz: detectedHz,
      cents: centsBetween(detectedHz, targetHz),
    );
  }

  static MatchedPitch matchClosestString(
    double detectedHz,
    TuningPreset preset, {
    double a4Hz = 440.0,
  }) {
    GuitarStringNote best = preset.strings.first;
    double bestAbsCents = double.infinity;
    for (final s in preset.strings) {
      final c = centsBetween(detectedHz, s.frequencyHz(a4Hz)).abs();
      if (c < bestAbsCents) {
        bestAbsCents = c;
        best = s;
      }
    }
    return matchToString(detectedHz, best, a4Hz: a4Hz);
  }

  static MatchedPitch matchChromatic(
    double detectedHz, {
    double a4Hz = 440.0,
    TuningPreset? hintPreset,
  }) {
    final midiFloat = 69.0 + 12.0 * (math.log(detectedHz / a4Hz) / math.ln2);
    final midiNearest = midiFloat.round();
    final targetHz = a4Hz * math.pow(2.0, (midiNearest - 69) / 12.0);
    final noteIdx = ((midiNearest % 12) + 12) % 12;
    final octave = (midiNearest ~/ 12) - 1;
    int? matchedStringNum;
    if (hintPreset != null) {
      for (final s in hintPreset.strings) {
        if (s.midiNote == midiNearest) {
          matchedStringNum = s.stringNumber;
          break;
        }
      }
    }
    return MatchedPitch(
      noteName: _chromaticNames[noteIdx],
      octave: octave,
      stringNumber: matchedStringNum,
      targetHz: targetHz,
      detectedHz: detectedHz,
      cents: centsBetween(detectedHz, targetHz),
    );
  }
}
