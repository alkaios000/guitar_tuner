import 'dart:convert';
import 'package:shared_preferences/shared_preferences.dart';

class StorageService {
  static const String _kArchivedChordsKey = 'archived_chords_v1';
  static const String _kPresetKey = 'tuner_preset_id';
  static const String _kToleranceKey = 'tuner_tolerance_id';
  static const String _kFilterKey = 'tuner_filter_mode_id';
  static const String _kA4Key = 'tuner_a4_hz';
  static const String _kHapticKey = 'tuner_haptic_enabled';
  static const String _kChromaticKey = 'tuner_chromatic_mode';

  final SharedPreferences _prefs;

  StorageService._(this._prefs);

  static Future<StorageService> init() async {
    final prefs = await SharedPreferences.getInstance();
    return StorageService._(prefs);
  }

  /// Map of chordId -> epoch milliseconds when archived (learned)
  Map<String, int> loadArchivedChords() {
    final raw = _prefs.getString(_kArchivedChordsKey);
    if (raw == null || raw.isEmpty) return {};
    try {
      final decoded = jsonDecode(raw) as Map<String, dynamic>;
      return decoded.map((k, v) => MapEntry(k, (v as num).toInt()));
    } catch (_) {
      return {};
    }
  }

  Future<void> saveArchivedChords(Map<String, int> archived) async {
    await _prefs.setString(_kArchivedChordsKey, jsonEncode(archived));
  }

  String get presetId => _prefs.getString(_kPresetKey) ?? 'standard';
  Future<void> setPresetId(String id) => _prefs.setString(_kPresetKey, id);

  String get toleranceId => _prefs.getString(_kToleranceKey) ?? 'standard';
  Future<void> setToleranceId(String id) => _prefs.setString(_kToleranceKey, id);

  String get filterModeId => _prefs.getString(_kFilterKey) ?? 'strict';
  Future<void> setFilterModeId(String id) => _prefs.setString(_kFilterKey, id);

  double get a4Hz => _prefs.getDouble(_kA4Key) ?? 440.0;
  Future<void> setA4Hz(double hz) => _prefs.setDouble(_kA4Key, hz);

  bool get hapticEnabled => _prefs.getBool(_kHapticKey) ?? true;
  Future<void> setHapticEnabled(bool v) => _prefs.setBool(_kHapticKey, v);

  bool get chromaticMode => _prefs.getBool(_kChromaticKey) ?? false;
  Future<void> setChromaticMode(bool v) => _prefs.setBool(_kChromaticKey, v);
}
