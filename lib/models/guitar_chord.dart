import 'dart:math' as math;

enum ChordCategory {
  basic('Dasar'),
  major('Mayor'),
  minor('Minor'),
  seventh('Kunci 7'),
  susPower('Sus & Power');

  final String label;
  const ChordCategory(this.label);
}

enum ChordDifficulty {
  beginner('Pemula'),
  intermediate('Menengah'),
  advanced('Mahir');

  final String label;
  const ChordDifficulty(this.label);
}

class BarreSpec {
  final int fret;
  final int startString; // e.g. 6 (bass side)
  final int endString; // e.g. 1 (treble side)
  final int finger;

  const BarreSpec({
    required this.fret,
    required this.startString,
    required this.endString,
    this.finger = 1,
  });
}

class GuitarChord {
  final String id;
  final String symbol; // e.g. "C", "Am", "F#m", "Cadd9"
  final String name; // e.g. "C Mayor", "A Minor"
  final ChordCategory category;
  final ChordDifficulty difficulty;

  /// Ordered from String 6 (Low E) to String 1 (High E).
  /// -1 = muted (X), 0 = open (O), >0 = fret number.
  final List<int> frets;

  /// Ordered String 6 -> String 1. 0 = none/open, 1=Telunjuk, 2=Tengah, 3=Manis, 4=Kelingking.
  final List<int> fingers;

  /// First displayed fret on diagram (1 = show nut).
  final int baseFret;

  /// Optional barre finger span.
  final BarreSpec? barre;

  /// Index 0..5 (0 = Low E6, 5 = High E1) marking the primary root bass note.
  final int rootStringIndex;

  /// Chord component notes e.g. "C - E - G".
  final String notesText;

  /// Practical playing tip in Indonesian.
  final String tip;

  const GuitarChord({
    required this.id,
    required this.symbol,
    required this.name,
    required this.category,
    required this.difficulty,
    required this.frets,
    required this.fingers,
    this.baseFret = 1,
    this.barre,
    required this.rootStringIndex,
    required this.notesText,
    required this.tip,
  });

  /// Standard E open string frequencies (E2, A2, D3, G3, B3, E4)
  static const List<double> _openStringHz = [
    82.4069,
    110.0000,
    146.8324,
    195.9977,
    246.9417,
    329.6276,
  ];

  /// Computes exact sounding string frequencies in Hz (low -> high) for offline Karplus-Strong strum.
  List<double> soundingFrequenciesHz() {
    final freqs = <double>[];
    for (int i = 0; i < 6; i++) {
      final fret = frets[i];
      if (fret >= 0) {
        freqs.add(_openStringHz[i] * math.pow(2.0, fret / 12.0));
      }
    }
    return freqs;
  }
}
