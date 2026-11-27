import 'dart:ui';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:g_tuner/data/chord_library.dart';
import 'package:g_tuner/main.dart';
import 'package:g_tuner/models/tuning.dart';
import 'package:g_tuner/services/storage_service.dart';
import 'package:g_tuner/services/tuner_channel.dart';

class _FakeTunerChannel extends TunerChannel {
  @override
  Stream<PitchTelemetry> get pitchStream => const Stream.empty();

  @override
  Future<bool> hasAudioPermission() async => true;

  @override
  Future<bool> requestAudioPermission() async => true;

  @override
  Future<bool> startTuner() async => true;

  @override
  Future<void> stopTuner() async {}

  @override
  Future<void> updateConfig({
    required String filterMode,
    double? lockedTargetHz,
    required bool chromaticMode,
  }) async {}

  @override
  Future<void> playNote(double frequencyHz, {int durationMs = 1400}) async {}

  @override
  Future<void> playChord(List<double> frequencies) async {}

  @override
  Future<void> vibrateInTune() async {}
}

void main() {
  group('PitchMath & Green Zone Boundaries', () {
    test('calculates exact cents and green zone Hz bounds for E2 and A2', () {
      final standard = kTuningPresets.first;
      final lowE = standard.strings.first; // E2 = 82.4069 Hz
      expect(lowE.frequencyHz(), closeTo(82.41, 0.02));

      final matchExact = PitchMath.matchClosestString(82.4069, standard);
      expect(matchExact.fullNote, 'E2');
      expect(matchExact.stringNumber, 6);
      expect(matchExact.cents.abs(), lessThan(0.05));
      expect(matchExact.isInGreenZone(5.0), isTrue);

      // Green boundaries at +/-5 cents around A2 (110.0 Hz)
      final matchA = PitchMath.matchClosestString(110.0, standard);
      expect(matchA.fullNote, 'A2');
      expect(matchA.greenMinHz(5.0), closeTo(109.68, 0.02));
      expect(matchA.greenMaxHz(5.0), closeTo(110.32, 0.02));

      // Slightly outside +5 cents is NOT in green zone
      final sharpA = PitchMath.matchClosestString(110.6, standard);
      expect(sharpA.cents, greaterThan(5.0));
      expect(sharpA.isInGreenZone(5.0), isFalse);
    });
  });

  group('Offline Guitar Chord Library', () {
    test('all chords have unique IDs, valid 6 strings, and valid frequencies', () {
      final ids = <String>{};
      expect(kGuitarChords.length, greaterThanOrEqualTo(40));
      for (final chord in kGuitarChords) {
        expect(ids.add(chord.id), isTrue, reason: 'Duplicate ID ${chord.id}');
        expect(chord.frets.length, 6);
        expect(chord.fingers.length, 6);
        expect(chord.rootStringIndex, inInclusiveRange(0, 5));
        final freqs = chord.soundingFrequenciesHz();
        expect(freqs.length, greaterThanOrEqualTo(2));
        for (final f in freqs) {
          expect(f, inInclusiveRange(80.0, 900.0));
        }
      }
    });
  });

  group('UI Flow: Tuner, Chord Guide & Archive', () {
    testWidgets('can navigate tabs, archive a learned chord, and unarchive it', (
      WidgetTester tester,
    ) async {
      // Simulate Poco X3 Pro portrait logical viewport (393 x 873)
      tester.view.physicalSize = const Size(393, 873);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      SharedPreferences.setMockInitialValues({});
      final storage = await StorageService.init();

      await tester.pumpWidget(
        GTunerApp(storage: storage, tunerChannel: _FakeTunerChannel()),
      );
      await tester.pump(const Duration(milliseconds: 300));

      // Starts on Tuner screen showing green boundary label & offline badge
      expect(find.text('G-Tuner'), findsOneWidget);
      expect(find.textContaining('OFFLINE'), findsOneWidget);
      expect(find.textContaining('Batas Hijau'), findsOneWidget);

      // Switch to Kunci Gitar tab
      await tester.tap(find.text('Kunci Gitar'));
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.text('Panduan Kunci Gitar'), findsOneWidget);
      expect(find.text('C Mayor'), findsOneWidget);

      // Archive the first visible chord (C Mayor)
      await tester.tap(find.text('Arsipkan').first);
      await tester.pump(const Duration(milliseconds: 300));

      // C Mayor should now be removed from active list & saved in archive
      expect(find.text('C Mayor'), findsNothing);
      expect(storage.loadArchivedChords().containsKey('c_maj'), isTrue);

      // Open Arsip tab and verify C Mayor is present
      await tester.tap(find.text('Arsip'));
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.text('Arsip Kunci Dipelajari'), findsOneWidget);
      expect(find.textContaining('1 dari'), findsOneWidget);
      expect(find.textContaining('C Mayor • C - E - G'), findsOneWidget);

      // Unarchive back to active learning list
      await tester.tap(find.text('Latih Lagi').first);
      await tester.pump(const Duration(milliseconds: 300));
      expect(storage.loadArchivedChords().isEmpty, isTrue);
    });
  });
}
