package com.gtuner.g_tuner

import android.Manifest
import android.content.Context
import android.content.pm.PackageManager
import android.os.Build
import android.os.VibrationEffect
import android.os.Vibrator
import android.os.VibratorManager
import androidx.core.app.ActivityCompat
import androidx.core.content.ContextCompat
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.EventChannel
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    companion object {
        private const val METHOD_CHANNEL = "com.gtuner/audio"
        private const val EVENT_CHANNEL = "com.gtuner/pitch_stream"
        private const val REQ_AUDIO_PERMISSION = 4091
    }

    private val audioEngine = GuitarAudioEngine()
    private val synthesizer = GuitarSynthesizer(
        onPlaybackStarted = { durationMs -> audioEngine.muteTemporarily(durationMs) }
    )
    private var pendingPermissionResult: MethodChannel.Result? = null
    private var wasListeningBeforePause = false

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)

        EventChannel(flutterEngine.dartExecutor.binaryMessenger, EVENT_CHANNEL).setStreamHandler(
            object : EventChannel.StreamHandler {
                override fun onListen(arguments: Any?, events: EventChannel.EventSink?) {
                    audioEngine.setEventSink(events)
                }

                override fun onCancel(arguments: Any?) {
                    audioEngine.setEventSink(null)
                }
            }
        )

        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, METHOD_CHANNEL).setMethodCallHandler { call, result ->
            when (call.method) {
                "hasAudioPermission" -> {
                    result.success(hasAudioPermission())
                }
                "requestAudioPermission" -> {
                    if (hasAudioPermission()) {
                        result.success(true)
                    } else {
                        pendingPermissionResult?.success(false)
                        pendingPermissionResult = result
                        ActivityCompat.requestPermissions(
                            this,
                            arrayOf(Manifest.permission.RECORD_AUDIO),
                            REQ_AUDIO_PERMISSION
                        )
                    }
                }
                "startTuner" -> {
                    if (!hasAudioPermission()) {
                        result.success(false)
                    } else {
                        val started = audioEngine.start()
                        wasListeningBeforePause = started
                        result.success(started)
                    }
                }
                "stopTuner" -> {
                    wasListeningBeforePause = false
                    audioEngine.stop()
                    result.success(true)
                }
                "updateConfig" -> {
                    val filterMode = call.argument<String>("filterMode")
                    val lockedTargetHz = call.argument<Double>("lockedTargetHz")
                    val chromaticMode = call.argument<Boolean>("chromaticMode") ?: false
                    audioEngine.updateConfig(filterMode, lockedTargetHz, chromaticMode)
                    result.success(true)
                }
                "playNote" -> {
                    val freq = call.argument<Double>("frequencyHz") ?: 0.0
                    val durationMs = call.argument<Int>("durationMs") ?: 1400
                    synthesizer.playNote(freq, durationMs)
                    result.success(true)
                }
                "playChord" -> {
                    val rawList = call.argument<List<Number>>("frequencies") ?: emptyList()
                    val freqs = rawList.map { it.toDouble() }
                    synthesizer.playChord(freqs)
                    result.success(true)
                }
                "stopSynth" -> {
                    synthesizer.stop()
                    result.success(true)
                }
                "vibrateInTune" -> {
                    triggerHaptic()
                    result.success(true)
                }
                else -> result.notImplemented()
            }
        }
    }

    private fun hasAudioPermission(): Boolean {
        return ContextCompat.checkSelfPermission(
            this,
            Manifest.permission.RECORD_AUDIO
        ) == PackageManager.PERMISSION_GRANTED
    }

    private fun triggerHaptic() {
        try {
            val vibrator = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
                val manager = getSystemService(Context.VIBRATOR_MANAGER_SERVICE) as? VibratorManager
                manager?.defaultVibrator
            } else {
                @Suppress("DEPRECATION")
                getSystemService(Context.VIBRATOR_SERVICE) as? Vibrator
            }
            if (vibrator?.hasVibrator() == true) {
                if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                    vibrator.vibrate(VibrationEffect.createOneShot(32, VibrationEffect.DEFAULT_AMPLITUDE))
                } else {
                    @Suppress("DEPRECATION")
                    vibrator.vibrate(32)
                }
            }
        } catch (_: Throwable) {
        }
    }

    override fun onRequestPermissionsResult(
        requestCode: Int,
        permissions: Array<out String>,
        grantResults: IntArray
    ) {
        super.onRequestPermissionsResult(requestCode, permissions, grantResults)
        if (requestCode == REQ_AUDIO_PERMISSION) {
            val granted = grantResults.isNotEmpty() && grantResults[0] == PackageManager.PERMISSION_GRANTED
            pendingPermissionResult?.success(granted)
            pendingPermissionResult = null
        }
    }

    override fun onPause() {
        super.onPause()
        audioEngine.stop()
        synthesizer.stop()
    }

    override fun onResume() {
        super.onResume()
        if (wasListeningBeforePause && hasAudioPermission()) {
            audioEngine.start()
        }
    }

    override fun onDestroy() {
        audioEngine.stop()
        synthesizer.release()
        super.onDestroy()
    }
}
