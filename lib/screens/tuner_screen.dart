import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import '../models/tuning.dart';
import '../services/storage_service.dart';
import '../services/tuner_channel.dart';
import '../theme/app_theme.dart';
import '../widgets/tuner_needle_gauge.dart';

class TunerScreen extends StatefulWidget {
  final TunerChannel tunerChannel;
  final StorageService storage;
  final bool isActiveTab;

  const TunerScreen({
    super.key,
    required this.tunerChannel,
    required this.storage,
    required this.isActiveTab,
  });

  @override
  State<TunerScreen> createState() => _TunerScreenState();
}

class _TunerScreenState extends State<TunerScreen>
    with SingleTickerProviderStateMixin {
  late TuningPreset _preset;
  late GreenZoneTolerance _tolerance;
  late GuitarFilterLevel _filterLevel;
  late double _a4Hz;
  late bool _hapticEnabled;
  late bool _chromaticMode;

  int? _lockedStringNumber; // null = Auto deteksi senar terdekat
  final Set<int> _tunedStrings = {};

  bool _hasPermission = false;
  bool _isListening = false;
  bool _isManuallyPaused = false;

  PitchTelemetry? _lastTelemetry;
  MatchedPitch? _activeMatch;
  DateTime? _lastLockTime;
  DateTime? _inTuneSince;
  bool _confirmedInTune = false;
  bool _hapticFiredForLock = false;

  // Smooth damped needle state
  double _targetCents = 0.0;
  double _displayCents = 0.0;
  late Ticker _ticker;
  StreamSubscription<PitchTelemetry>? _sub;

  @override
  void initState() {
    super.initState();
    _preset = kTuningPresets.firstWhere(
      (p) => p.id == widget.storage.presetId,
      orElse: () => kTuningPresets.first,
    );
    _tolerance = GreenZoneTolerance.fromId(widget.storage.toleranceId);
    _filterLevel = GuitarFilterLevel.fromId(widget.storage.filterModeId);
    _a4Hz = widget.storage.a4Hz;
    _hapticEnabled = widget.storage.hapticEnabled;
    _chromaticMode = widget.storage.chromaticMode;

    _ticker = createTicker(_onTick);
    _sub = widget.tunerChannel.pitchStream.listen(_onTelemetry);
    _initAudio();
  }

  @override
  void didUpdateWidget(covariant TunerScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.isActiveTab != widget.isActiveTab) {
      if (widget.isActiveTab && !_isManuallyPaused) {
        _ensureStarted();
      } else if (!widget.isActiveTab) {
        _stopListening();
      }
    }
  }

  Future<void> _initAudio() async {
    final granted = await widget.tunerChannel.hasAudioPermission();
    if (!mounted) return;
    setState(() => _hasPermission = granted);
    if (granted && widget.isActiveTab) {
      await _syncEngineConfig();
      await _ensureStarted();
    }
  }

  Future<void> _requestPermission() async {
    final granted = await widget.tunerChannel.requestAudioPermission();
    if (!mounted) return;
    setState(() => _hasPermission = granted);
    if (granted && widget.isActiveTab) {
      await _syncEngineConfig();
      await _ensureStarted();
    }
  }

  Future<void> _syncEngineConfig() async {
    double? lockedHz;
    if (_lockedStringNumber != null) {
      final str = _preset.strings.firstWhere(
        (s) => s.stringNumber == _lockedStringNumber,
        orElse: () => _preset.strings.first,
      );
      lockedHz = str.frequencyHz(_a4Hz);
    }
    await widget.tunerChannel.updateConfig(
      filterMode: _filterLevel.id,
      lockedTargetHz: lockedHz,
      chromaticMode: _chromaticMode,
    );
  }

  Future<void> _ensureStarted() async {
    if (!_hasPermission || _isListening) return;
    await _syncEngineConfig();
    final ok = await widget.tunerChannel.startTuner();
    if (mounted) {
      if (ok && !_ticker.isActive) {
        _ticker.start();
      }
      setState(() => _isListening = ok);
    }
  }

  Future<void> _stopListening() async {
    if (_ticker.isActive) {
      _ticker.stop();
    }
    await widget.tunerChannel.stopTuner();
    if (mounted) {
      setState(() {
        _isListening = false;
        _activeMatch = null;
        _targetCents = 0.0;
        _inTuneSince = null;
        _confirmedInTune = false;
      });
    }
  }

  void _onTick(Duration elapsed) {
    if (_activeMatch != null && _lastLockTime != null) {
      final holdMs = _confirmedInTune ? 1350 : 900;
      final ageMs = DateTime.now().difference(_lastLockTime!).inMilliseconds;
      if (ageMs > holdMs) {
        setState(() {
          _activeMatch = null;
          _targetCents = 0.0;
          _inTuneSince = null;
          _confirmedInTune = false;
          _hapticFiredForLock = false;
        });
      }
    }

    final diff = _targetCents - _displayCents;
    if (diff.abs() > 0.04) {
      setState(() {
        _displayCents += diff * 0.20;
      });
    }
  }

  void _onTelemetry(PitchTelemetry data) {
    if (!mounted || !_isListening) return;
    _lastTelemetry = data;

    // Fresh pluck attack started -> gently reset previous stale lock so new string reads cleanly
    if (data.status == 'attack') {
      if (_activeMatch != null) {
        setState(() {
          _activeMatch = null;
          _inTuneSince = null;
          _confirmedInTune = false;
          _hapticFiredForLock = false;
        });
      } else {
        setState(() {});
      }
      return;
    }

    if (data.isGuitarLocked && data.frequency > 55.0) {
      MatchedPitch matched;
      if (_lockedStringNumber != null) {
        final str = _preset.strings.firstWhere(
          (s) => s.stringNumber == _lockedStringNumber,
        );
        matched = PitchMath.matchToString(data.frequency, str, a4Hz: _a4Hz);
      } else if (_chromaticMode) {
        matched = PitchMath.matchChromatic(
          data.frequency,
          a4Hz: _a4Hz,
          hintPreset: _preset,
        );
      } else {
        matched = PitchMath.matchClosestString(
          data.frequency,
          _preset,
          a4Hz: _a4Hz,
        );
      }

      final now = DateTime.now();
      final inGreen = matched.isInGreenZone(_tolerance.cents);
      if (inGreen) {
        _inTuneSince ??= now;
        final heldMs = now.difference(_inTuneSince!).inMilliseconds;
        if (heldMs >= 260) {
          _confirmedInTune = true;
          if (!_hapticFiredForLock) {
            _hapticFiredForLock = true;
            if (_hapticEnabled) {
              widget.tunerChannel.vibrateInTune();
            }
          }
          if (matched.stringNumber != null) {
            _tunedStrings.add(matched.stringNumber!);
          }
        }
      } else {
        _inTuneSince = null;
        _confirmedInTune = false;
        _hapticFiredForLock = false;
      }

      // Snap needle cleanly to first stabilized reading instead of sweeping from 0
      final isFirstSample = _activeMatch == null;
      setState(() {
        _activeMatch = matched;
        _lastLockTime = now;
        _targetCents = matched.cents.clamp(-50.0, 50.0);
        if (isFirstSample) {
          _displayCents = _targetCents;
        }
      });
    } else {
      setState(() {});
    }
  }

  @override
  void dispose() {
    _ticker.dispose();
    _sub?.cancel();
    super.dispose();
  }

  GuitarStringNote? get _focusedString {
    if (_lockedStringNumber != null) {
      return _preset.strings.firstWhere(
        (s) => s.stringNumber == _lockedStringNumber,
      );
    }
    if (_activeMatch?.stringNumber != null) {
      for (final s in _preset.strings) {
        if (s.stringNumber == _activeMatch!.stringNumber) return s;
      }
    }
    return null;
  }

  @override
  Widget build(BuildContext context) {
    final hasSignal = _activeMatch != null;
    final rawStatus = _lastTelemetry?.status ?? 'silent';
    final isStabilizing =
        !hasSignal && (rawStatus == 'attack' || rawStatus == 'unstable');
    final inTune = hasSignal && _activeMatch!.isInGreenZone(_tolerance.cents);

    final refTargetHz = _activeMatch?.targetHz ??
        _focusedString?.frequencyHz(_a4Hz) ??
        _preset.strings.first.frequencyHz(_a4Hz);
    final greenMinHz = PitchMath.freqAtCents(refTargetHz, -_tolerance.cents);
    final greenMaxHz = PitchMath.freqAtCents(refTargetHz, _tolerance.cents);

    return Scaffold(
      appBar: AppBar(
        title: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(
              Icons.graphic_eq_rounded,
              color: AppColors.primaryBlue,
              size: 24,
            ),
            const SizedBox(width: 8),
            const Flexible(
              child: Text('G-Tuner', overflow: TextOverflow.ellipsis),
            ),
            const SizedBox(width: 8),
            InkWell(
              onTap: _openPresetPicker,
              borderRadius: BorderRadius.circular(20),
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                decoration: BoxDecoration(
                  color: AppColors.surfaceElevated,
                  borderRadius: BorderRadius.circular(20),
                  border: Border.all(color: AppColors.border),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      _preset.name,
                      style: const TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                        color: AppColors.primaryBlue,
                      ),
                    ),
                    const SizedBox(width: 2),
                    const Icon(
                      Icons.keyboard_arrow_down_rounded,
                      size: 16,
                      color: AppColors.primaryBlue,
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
        actions: [
          IconButton(
            tooltip: _isListening ? 'Jeda Mikrofon' : 'Aktifkan Mikrofon',
            onPressed: _hasPermission
                ? () {
                    if (_isListening) {
                      _isManuallyPaused = true;
                      _stopListening();
                    } else {
                      _isManuallyPaused = false;
                      _ensureStarted();
                    }
                  }
                : null,
            icon: Icon(
              _isListening ? Icons.mic_rounded : Icons.mic_off_rounded,
              color: _isListening ? AppColors.primaryBlue : AppColors.textMuted,
            ),
          ),
          IconButton(
            tooltip: 'Pengaturan',
            onPressed: _openSettingsSheet,
            icon: const Icon(Icons.tune_rounded),
          ),
        ],
      ),
      body: !_hasPermission
          ? _buildPermissionCard()
          : SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(16, 6, 16, 20),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  // MAIN SIMPLE WHITE TUNER CARD
                  AnimatedContainer(
                    duration: const Duration(milliseconds: 180),
                    padding: const EdgeInsets.fromLTRB(16, 16, 16, 18),
                    decoration: BoxDecoration(
                      color: AppColors.surface,
                      borderRadius: BorderRadius.circular(24),
                      border: Border.all(
                        color: inTune ? AppColors.inTuneGreen : AppColors.border,
                        width: inTune ? 2.0 : 1.0,
                      ),
                      boxShadow: [
                        BoxShadow(
                          color: (inTune
                                  ? AppColors.inTuneGreen
                                  : AppColors.primaryBlue)
                              .withValues(alpha: inTune ? 0.12 : 0.05),
                          blurRadius: 20,
                          offset: const Offset(0, 6),
                        ),
                      ],
                    ),
                    child: Column(
                      children: [
                        // Subtle status pill
                        _buildSimpleStatusPill(
                          hasSignal: hasSignal,
                          isStabilizing: isStabilizing,
                          inTune: inTune,
                          rawStatus: rawStatus,
                        ),
                        const SizedBox(height: 10),

                        // Analog Needle Dial
                        TunerNeedleGauge(
                          displayCents: _displayCents,
                          toleranceCents: _tolerance.cents,
                          hasSignal: hasSignal,
                          isStabilizing: isStabilizing,
                          isInTune: inTune,
                        ),

                        const SizedBox(height: 6),

                        // Big clear note + cent/Hz readout
                        _buildNoteDisplay(
                          hasSignal: hasSignal,
                          isStabilizing: isStabilizing,
                          inTune: inTune,
                        ),

                        const SizedBox(height: 12),

                        // Clean explicit Green Zone Boundaries bar
                        _buildGreenBoundaryStrip(
                          inTune: inTune,
                          targetHz: refTargetHz,
                          greenMinHz: greenMinHz,
                          greenMaxHz: greenMaxHz,
                        ),
                      ],
                    ),
                  ),

                  const SizedBox(height: 16),

                  // SIMPLE 6-STRING SELECTOR (Senar 6 atas -> Senar 1 bawah)
                  _buildSimpleStringSelector(),
                ],
              ),
            ),
    );
  }

  Widget _buildSimpleStatusPill({
    required bool hasSignal,
    required bool isStabilizing,
    required bool inTune,
    required String rawStatus,
  }) {
    String text;
    Color fg;
    Color bg;
    IconData icon;

    if (!_isListening) {
      text = 'Tuner dijeda';
      fg = AppColors.textSecondary;
      bg = const Color(0xFFF1F5F9);
      icon = Icons.pause_circle_outline_rounded;
    } else if (hasSignal && _confirmedInTune) {
      text = 'Nada Stabil • Sudah Pas!';
      fg = AppColors.inTuneGreen;
      bg = AppColors.inTuneGreenBg;
      icon = Icons.check_circle_rounded;
    } else if (hasSignal) {
      text = 'Suara Gitar Terdeteksi';
      fg = AppColors.primaryBlue;
      bg = AppColors.surfaceElevated;
      icon = Icons.music_note_rounded;
    } else if (isStabilizing) {
      text = 'Menstabilkan nada petikan...';
      fg = AppColors.primaryBlue;
      bg = AppColors.surfaceElevated;
      icon = Icons.hourglass_top_rounded;
    } else if (rawStatus == 'non_guitar' || rawStatus == 'noise') {
      text = 'Suara selain gitar disaring';
      fg = AppColors.flatAmber;
      bg = const Color(0xFFFEF3C7);
      icon = Icons.shield_outlined;
    } else {
      text = 'Petik 1 senar & biarkan berbunyi';
      fg = AppColors.textSecondary;
      bg = AppColors.bg;
      icon = Icons.hearing_rounded;
    }

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(99),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 15, color: fg),
          const SizedBox(width: 6),
          Flexible(
            child: Text(
              text,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w700,
                color: fg,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildNoteDisplay({
    required bool hasSignal,
    required bool isStabilizing,
    required bool inTune,
  }) {
    final noteText = _activeMatch?.fullNote ??
        (_lockedStringNumber != null
            ? _preset.strings
                .firstWhere((s) => s.stringNumber == _lockedStringNumber)
                .fullLabel
            : '—');
    final cents = _activeMatch?.cents ?? 0.0;

    String actionText;
    Color actionColor;
    if (!hasSignal) {
      actionText = isStabilizing
          ? 'Tunggu sebentar agar nada stabil...'
          : (_lockedStringNumber != null
              ? 'Terkunci ke Senar $_lockedStringNumber'
              : 'OFFLINE • Filter Khusus Gitar');
      actionColor =
          isStabilizing ? AppColors.primaryBlue : AppColors.textSecondary;
    } else if (_confirmedInTune) {
      actionText = '✓ PAS! Nada Sudah Benar';
      actionColor = AppColors.inTuneGreen;
    } else if (inTune) {
      actionText = 'Hampir Pas — Tahan sebentar...';
      actionColor = AppColors.inTuneGreen;
    } else if (cents < 0) {
      actionText = 'Terlalu Rendah — Kencangkan ▲';
      actionColor = AppColors.flatAmber;
    } else {
      actionText = 'Terlalu Tinggi — Kendurkan ▼';
      actionColor = AppColors.sharpRed;
    }

    return Column(
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          crossAxisAlignment: CrossAxisAlignment.baseline,
          textBaseline: TextBaseline.alphabetic,
          children: [
            Text(
              noteText,
              style: TextStyle(
                fontSize: 52,
                fontWeight: FontWeight.w900,
                height: 1.0,
                color: !hasSignal
                    ? AppColors.textMuted
                    : inTune
                        ? AppColors.inTuneGreen
                        : AppColors.primaryBlue,
              ),
            ),
            if (hasSignal) ...[
              const SizedBox(width: 12),
              Flexible(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '${cents >= 0 ? '+' : ''}${cents.toStringAsFixed(1)}¢',
                      style: TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.w800,
                        color: inTune
                            ? AppColors.inTuneGreen
                            : (cents < 0
                                ? AppColors.flatAmber
                                : AppColors.sharpRed),
                      ),
                    ),
                    Text(
                      '${_activeMatch!.detectedHz.toStringAsFixed(1)} Hz',
                      style: const TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w600,
                        color: AppColors.textSecondary,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ],
        ),
        const SizedBox(height: 8),
        Text(
          actionText,
          textAlign: TextAlign.center,
          style: TextStyle(
            fontSize: 14,
            fontWeight: FontWeight.w800,
            color: actionColor,
          ),
        ),
      ],
    );
  }

  Widget _buildGreenBoundaryStrip({
    required bool inTune,
    required double targetHz,
    required double greenMinHz,
    required double greenMaxHz,
  }) {
    final tol = _tolerance.cents.toInt();
    final noteLabel = _activeMatch?.fullNote ??
        _focusedString?.fullLabel ??
        _preset.strings.first.fullLabel;

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
      decoration: BoxDecoration(
        color: inTune ? AppColors.inTuneGreenBg : AppColors.bg,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: inTune
              ? AppColors.inTuneGreen
              : AppColors.inTuneGreen.withValues(alpha: 0.35),
        ),
      ),
      child: Column(
        children: [
          Text(
            'Batas Hijau ($noteLabel): -$tol¢ s/d +$tol¢',
            style: const TextStyle(
              fontSize: 12.5,
              fontWeight: FontWeight.w800,
              color: AppColors.inTuneGreen,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            '${greenMinHz.toStringAsFixed(2)} Hz – ${greenMaxHz.toStringAsFixed(2)} Hz  (Target ${targetHz.toStringAsFixed(1)} Hz)',
            textAlign: TextAlign.center,
            style: const TextStyle(
              fontSize: 11.5,
              fontWeight: FontWeight.w600,
              color: AppColors.textSecondary,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildSimpleStringSelector() {
    final focused = _focusedString ?? _preset.strings.first;
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: AppColors.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              const Expanded(
                child: Text(
                  'Senar (Atas 6 → Bawah 1)',
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w700,
                    color: AppColors.textSecondary,
                  ),
                ),
              ),
              if (_lockedStringNumber != null || _tunedStrings.isNotEmpty)
                GestureDetector(
                  onTap: () async {
                    setState(() {
                      _lockedStringNumber = null;
                      _tunedStrings.clear();
                    });
                    await _syncEngineConfig();
                  },
                  child: const Text(
                    'Reset Auto',
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                      color: AppColors.primaryBlue,
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 10),
          Row(
            children: _preset.strings.map((s) {
              final isLocked = _lockedStringNumber == s.stringNumber;
              final isActiveAuto = _lockedStringNumber == null &&
                  _activeMatch?.stringNumber == s.stringNumber;
              final isTuned = _tunedStrings.contains(s.stringNumber);

              Color bg = AppColors.bg;
              Color border = AppColors.border;
              Color fg = AppColors.textPrimary;

              if (isLocked) {
                bg = AppColors.primaryBlue;
                border = AppColors.primaryBlue;
                fg = Colors.white;
              } else if (isActiveAuto &&
                  _activeMatch!.isInGreenZone(_tolerance.cents)) {
                bg = AppColors.inTuneGreenBg;
                border = AppColors.inTuneGreen;
                fg = AppColors.inTuneGreen;
              } else if (isActiveAuto) {
                bg = AppColors.surfaceElevated;
                border = AppColors.primaryBlue;
                fg = AppColors.primaryBlue;
              } else if (isTuned) {
                bg = AppColors.inTuneGreenBg;
                border = AppColors.inTuneGreen.withValues(alpha: 0.6);
                fg = AppColors.inTuneGreen;
              }

              return Expanded(
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 3),
                  child: InkWell(
                    onTap: () async {
                      setState(() {
                        _lockedStringNumber = isLocked ? null : s.stringNumber;
                      });
                      await _syncEngineConfig();
                    },
                    borderRadius: BorderRadius.circular(14),
                    child: Container(
                      padding: const EdgeInsets.symmetric(vertical: 10),
                      decoration: BoxDecoration(
                        color: bg,
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(
                          color: border,
                          width: (isLocked || isActiveAuto) ? 1.8 : 1.0,
                        ),
                      ),
                      child: Column(
                        children: [
                          Text(
                            '${s.stringNumber}',
                            style: TextStyle(
                              fontSize: 10,
                              fontWeight: FontWeight.w700,
                              color: isLocked
                                  ? Colors.white70
                                  : AppColors.textMuted,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            s.noteName,
                            style: TextStyle(
                              fontSize: 18,
                              fontWeight: FontWeight.w800,
                              color: fg,
                            ),
                          ),
                          const SizedBox(height: 2),
                          if (isTuned)
                            Icon(
                              Icons.check_circle_rounded,
                              size: 13,
                              color: isLocked
                                  ? Colors.white
                                  : AppColors.inTuneGreen,
                            )
                          else if (isLocked)
                            const Icon(
                              Icons.lock_rounded,
                              size: 12,
                              color: Colors.white,
                            )
                          else
                            Text(
                              '${s.octave}',
                              style: const TextStyle(
                                fontSize: 10,
                                color: AppColors.textMuted,
                              ),
                            ),
                        ],
                      ),
                    ),
                  ),
                ),
              );
            }).toList(),
          ),
          const SizedBox(height: 12),
          OutlinedButton.icon(
            onPressed: () => widget.tunerChannel.playNote(
              focused.frequencyHz(_a4Hz),
            ),
            icon: const Icon(
              Icons.volume_up_rounded,
              size: 18,
              color: AppColors.primaryBlue,
            ),
            label: Text(
              'Dengar Nada Acuan Senar ${focused.stringNumber} (${focused.fullLabel})',
              style: const TextStyle(
                fontSize: 12.5,
                fontWeight: FontWeight.w700,
                color: AppColors.primaryBlue,
              ),
            ),
            style: OutlinedButton.styleFrom(
              padding: const EdgeInsets.symmetric(vertical: 10),
              side: const BorderSide(color: AppColors.border),
              backgroundColor: AppColors.bg,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildPermissionCard() {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Container(
          padding: const EdgeInsets.all(24),
          decoration: BoxDecoration(
            color: AppColors.surface,
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: AppColors.border),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                padding: const EdgeInsets.all(16),
                decoration: const BoxDecoration(
                  color: AppColors.surfaceElevated,
                  shape: BoxShape.circle,
                ),
                child: const Icon(
                  Icons.mic_rounded,
                  size: 38,
                  color: AppColors.primaryBlue,
                ),
              ),
              const SizedBox(height: 14),
              const Text(
                'Izinkan Mikrofon',
                style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800),
              ),
              const SizedBox(height: 8),
              const Text(
                'Mikrofon hanya dipakai secara offline untuk mendeteksi nada senar gitar.',
                textAlign: TextAlign.center,
                style: TextStyle(color: AppColors.textSecondary, height: 1.45),
              ),
              const SizedBox(height: 18),
              FilledButton.icon(
                onPressed: _requestPermission,
                icon: const Icon(Icons.check_rounded),
                label: const Text('Aktifkan Mikrofon'),
              ),
            ],
          ),
        ),
      ),
    );
  }

  void _openPresetPicker() {
    showModalBottomSheet(
      context: context,
      backgroundColor: AppColors.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
      ),
      builder: (ctx) {
        return SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Center(
                  child: Container(
                    width: 40,
                    height: 4,
                    decoration: BoxDecoration(
                      color: AppColors.border,
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                ),
                const SizedBox(height: 14),
                const Text(
                  'Pilih Setelan Gitar',
                  style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800),
                ),
                const SizedBox(height: 10),
                Flexible(
                  child: ListView.separated(
                    shrinkWrap: true,
                    itemCount: kTuningPresets.length,
                    separatorBuilder: (_, _) => const SizedBox(height: 6),
                    itemBuilder: (_, i) {
                      final p = kTuningPresets[i];
                      final selected = p.id == _preset.id;
                      return ListTile(
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(14),
                          side: BorderSide(
                            color: selected
                                ? AppColors.primaryBlue
                                : AppColors.border,
                          ),
                        ),
                        tileColor: selected
                            ? AppColors.surfaceElevated
                            : AppColors.surface,
                        title: Text(
                          p.name,
                          style: const TextStyle(fontWeight: FontWeight.w700),
                        ),
                        subtitle: Text(
                          '${p.notesSummary} • ${p.subtitle}',
                          style: const TextStyle(
                            fontSize: 12,
                            color: AppColors.textSecondary,
                          ),
                        ),
                        trailing: selected
                            ? const Icon(
                                Icons.check_circle_rounded,
                                color: AppColors.primaryBlue,
                              )
                            : null,
                        onTap: () async {
                          setState(() {
                            _preset = p;
                            _lockedStringNumber = null;
                            _tunedStrings.clear();
                          });
                          await widget.storage.setPresetId(p.id);
                          await _syncEngineConfig();
                          if (ctx.mounted) Navigator.pop(ctx);
                        },
                      );
                    },
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  void _openSettingsSheet() {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: AppColors.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
      ),
      builder: (ctx) {
        return StatefulBuilder(
          builder: (ctx, setModalState) {
            return SafeArea(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(20, 14, 20, 22),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Center(
                      child: Container(
                        width: 40,
                        height: 4,
                        decoration: BoxDecoration(
                          color: AppColors.border,
                          borderRadius: BorderRadius.circular(2),
                        ),
                      ),
                    ),
                    const SizedBox(height: 16),
                    const Text(
                      'Pengaturan Tuner',
                      style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800),
                    ),
                    const SizedBox(height: 14),
                    const Text(
                      'Filter Khusus Gitar',
                      style: TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w700,
                        color: AppColors.textSecondary,
                      ),
                    ),
                    const SizedBox(height: 8),
                    ...GuitarFilterLevel.values.map((level) {
                      final selected = _filterLevel == level;
                      return Padding(
                        padding: const EdgeInsets.only(bottom: 8),
                        child: InkWell(
                          onTap: () async {
                            setState(() => _filterLevel = level);
                            setModalState(() {});
                            await widget.storage.setFilterModeId(level.id);
                            await _syncEngineConfig();
                          },
                          borderRadius: BorderRadius.circular(12),
                          child: Container(
                            padding: const EdgeInsets.all(11),
                            decoration: BoxDecoration(
                              color: selected
                                  ? AppColors.surfaceElevated
                                  : AppColors.bg,
                              borderRadius: BorderRadius.circular(12),
                              border: Border.all(
                                color: selected
                                    ? AppColors.primaryBlue
                                    : AppColors.border,
                              ),
                            ),
                            child: Row(
                              children: [
                                Icon(
                                  selected
                                      ? Icons.radio_button_checked
                                      : Icons.radio_button_off,
                                  color: selected
                                      ? AppColors.primaryBlue
                                      : AppColors.textMuted,
                                  size: 20,
                                ),
                                const SizedBox(width: 10),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        level.label,
                                        style: const TextStyle(
                                          fontWeight: FontWeight.w700,
                                          fontSize: 13.5,
                                        ),
                                      ),
                                      Text(
                                        level.description,
                                        style: const TextStyle(
                                          fontSize: 11.5,
                                          color: AppColors.textSecondary,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      );
                    }),
                    const SizedBox(height: 10),
                    const Text(
                      'Batas Zona Hijau (Toleransi Pas)',
                      style: TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w700,
                        color: AppColors.textSecondary,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Row(
                      children: GreenZoneTolerance.values.map((tol) {
                        final selected = _tolerance == tol;
                        return Expanded(
                          child: Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 4),
                            child: InkWell(
                              onTap: () async {
                                setState(() => _tolerance = tol);
                                setModalState(() {});
                                await widget.storage.setToleranceId(tol.id);
                              },
                              borderRadius: BorderRadius.circular(12),
                              child: Container(
                                padding: const EdgeInsets.symmetric(vertical: 10),
                                decoration: BoxDecoration(
                                  color: selected
                                      ? AppColors.inTuneGreenBg
                                      : AppColors.bg,
                                  borderRadius: BorderRadius.circular(12),
                                  border: Border.all(
                                    color: selected
                                        ? AppColors.inTuneGreen
                                        : AppColors.border,
                                  ),
                                ),
                                child: Column(
                                  children: [
                                    Text(
                                      '±${tol.cents.toInt()}¢',
                                      style: TextStyle(
                                        fontSize: 15,
                                        fontWeight: FontWeight.w800,
                                        color: selected
                                            ? AppColors.inTuneGreen
                                            : AppColors.textPrimary,
                                      ),
                                    ),
                                    Text(
                                      tol.label,
                                      style: const TextStyle(
                                        fontSize: 10.5,
                                        color: AppColors.textSecondary,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ),
                        );
                      }).toList(),
                    ),
                    const SizedBox(height: 12),
                    SwitchListTile(
                      contentPadding: EdgeInsets.zero,
                      title: const Text(
                        'Mode Kromatik (Semua Nada)',
                        style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w600),
                      ),
                      value: _chromaticMode,
                      activeThumbColor: AppColors.primaryBlue,
                      onChanged: (v) async {
                        setState(() {
                          _chromaticMode = v;
                          _lockedStringNumber = null;
                        });
                        setModalState(() {});
                        await widget.storage.setChromaticMode(v);
                        await _syncEngineConfig();
                      },
                    ),
                    SwitchListTile(
                      contentPadding: EdgeInsets.zero,
                      title: const Text(
                        'Getar Ringan Saat Nada Pas',
                        style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w600),
                      ),
                      value: _hapticEnabled,
                      activeThumbColor: AppColors.primaryBlue,
                      onChanged: (v) async {
                        setState(() => _hapticEnabled = v);
                        setModalState(() {});
                        await widget.storage.setHapticEnabled(v);
                      },
                    ),
                  ],
                ),
              ),
            );
          },
        );
      },
    );
  }
}
