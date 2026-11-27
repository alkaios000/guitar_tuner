import 'dart:async';
import 'package:flutter/services.dart';

class PitchTelemetry {
  final double frequency;
  final bool isGuitarLocked;
  final String status; // "silent", "noise", "non_guitar", "unstable", "locked"
  final double clarity;
  final double hnrDb;
  final double rmsDb;
  final double snrDb;
  final double overtoneRatio;

  const PitchTelemetry({
    required this.frequency,
    required this.isGuitarLocked,
    required this.status,
    required this.clarity,
    required this.hnrDb,
    required this.rmsDb,
    required this.snrDb,
    required this.overtoneRatio,
  });

  factory PitchTelemetry.fromMap(Map<dynamic, dynamic> map) {
    return PitchTelemetry(
      frequency: (map['frequency'] as num?)?.toDouble() ?? 0.0,
      isGuitarLocked: (map['isGuitarLocked'] as bool?) ?? false,
      status: (map['status'] as String?) ?? 'silent',
      clarity: (map['clarity'] as num?)?.toDouble() ?? 0.0,
      hnrDb: (map['hnrDb'] as num?)?.toDouble() ?? 0.0,
      rmsDb: (map['rmsDb'] as num?)?.toDouble() ?? -120.0,
      snrDb: (map['snrDb'] as num?)?.toDouble() ?? 0.0,
      overtoneRatio: (map['overtoneRatio'] as num?)?.toDouble() ?? 0.0,
    );
  }
}

class TunerChannel {
  static const MethodChannel _method = MethodChannel('com.gtuner/audio');
  static const EventChannel _events = EventChannel('com.gtuner/pitch_stream');

  Stream<PitchTelemetry>? _broadcastStream;

  Stream<PitchTelemetry> get pitchStream {
    _broadcastStream ??= _events
        .receiveBroadcastStream()
        .where((event) => event is Map)
        .map((event) => PitchTelemetry.fromMap(event as Map<dynamic, dynamic>))
        .asBroadcastStream();
    return _broadcastStream!;
  }

  Future<bool> hasAudioPermission() async {
    try {
      return await _method.invokeMethod<bool>('hasAudioPermission') ?? false;
    } catch (_) {
      return false;
    }
  }

  Future<bool> requestAudioPermission() async {
    try {
      return await _method.invokeMethod<bool>('requestAudioPermission') ?? false;
    } catch (_) {
      return false;
    }
  }

  Future<bool> startTuner() async {
    try {
      return await _method.invokeMethod<bool>('startTuner') ?? false;
    } catch (_) {
      return false;
    }
  }

  Future<void> stopTuner() async {
    try {
      await _method.invokeMethod('stopTuner');
    } catch (_) {}
  }

  Future<void> updateConfig({
    required String filterMode,
    double? lockedTargetHz,
    required bool chromaticMode,
  }) async {
    try {
      await _method.invokeMethod('updateConfig', {
        'filterMode': filterMode,
        'lockedTargetHz': lockedTargetHz,
        'chromaticMode': chromaticMode,
      });
    } catch (_) {}
  }

  Future<void> playNote(double frequencyHz, {int durationMs = 1400}) async {
    try {
      await _method.invokeMethod('playNote', {
        'frequencyHz': frequencyHz,
        'durationMs': durationMs,
      });
    } catch (_) {}
  }

  Future<void> playChord(List<double> frequencies) async {
    try {
      await _method.invokeMethod('playChord', {'frequencies': frequencies});
    } catch (_) {}
  }

  Future<void> stopSynth() async {
    try {
      await _method.invokeMethod('stopSynth');
    } catch (_) {}
  }

  Future<void> vibrateInTune() async {
    try {
      await _method.invokeMethod('vibrateInTune');
    } catch (_) {}
  }
}
