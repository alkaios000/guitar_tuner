package com.gtuner.g_tuner

import android.annotation.SuppressLint
import android.media.AudioFormat
import android.media.AudioRecord
import android.media.MediaRecorder
import android.os.Handler
import android.os.Looper
import android.os.Process
import android.os.SystemClock
import io.flutter.plugin.common.EventChannel
import java.util.concurrent.atomic.AtomicBoolean

class GuitarAudioEngine {
    companion object {
        const val SAMPLE_RATE = 44100
        const val FRAME_SIZE = 4096
        const val HOP_SIZE = 1024
    }

    val detector = GuitarPitchDetector(SAMPLE_RATE, FRAME_SIZE)
    private val mainHandler = Handler(Looper.getMainLooper())
    private val running = AtomicBoolean(false)

    @Volatile
    private var eventSink: EventChannel.EventSink? = null

    @Volatile
    private var muteUntilElapsedMs: Long = 0L

    private var audioThread: Thread? = null
    private var audioRecord: AudioRecord? = null

    fun setEventSink(sink: EventChannel.EventSink?) {
        eventSink = sink
    }

    fun muteTemporarily(durationMs: Int) {
        muteUntilElapsedMs = SystemClock.elapsedRealtime() + durationMs + 280L
        detector.resetState()
    }

    fun updateConfig(filterMode: String?, lockedTargetHz: Double?, chromaticMode: Boolean) {
        detector.filterMode = GuitarFilterMode.fromId(filterMode)
        detector.lockedTargetHz = lockedTargetHz
        detector.chromaticMode = chromaticMode
        detector.resetState()
    }

    @SuppressLint("MissingPermission")
    fun start(): Boolean {
        if (running.get()) return true

        val minBuf = AudioRecord.getMinBufferSize(
            SAMPLE_RATE,
            AudioFormat.CHANNEL_IN_MONO,
            AudioFormat.ENCODING_PCM_16BIT
        )
        if (minBuf <= 0) return false
        val bufferBytes = maxOf(minBuf * 2, FRAME_SIZE * 2)

        // Use MIC first (full preamp gain for thin quiet High-E4 string on Poco/Xiaomi);
        // our custom DSP handles 50Hz hum & non-guitar rejection cleanly.
        val sources = intArrayOf(
            MediaRecorder.AudioSource.MIC,
            MediaRecorder.AudioSource.VOICE_RECOGNITION,
            MediaRecorder.AudioSource.UNPROCESSED
        )

        var record: AudioRecord? = null
        for (src in sources) {
            try {
                val candidate = AudioRecord(
                    src,
                    SAMPLE_RATE,
                    AudioFormat.CHANNEL_IN_MONO,
                    AudioFormat.ENCODING_PCM_16BIT,
                    bufferBytes
                )
                if (candidate.state == AudioRecord.STATE_INITIALIZED) {
                    record = candidate
                    break
                } else {
                    candidate.release()
                }
            } catch (_: Throwable) {
            }
        }

        val activeRecord = record ?: return false
        audioRecord = activeRecord
        detector.resetState()
        running.set(true)

        audioThread = Thread({
            Process.setThreadPriority(Process.THREAD_PRIORITY_URGENT_AUDIO)
            val hopShorts = ShortArray(HOP_SIZE)
            val ringBuffer = FloatArray(FRAME_SIZE)
            val analysisFrame = FloatArray(FRAME_SIZE)
            var ringWritePos = 0
            var totalFilled = 0

            try {
                activeRecord.startRecording()
                while (running.get()) {
                    val read = activeRecord.read(hopShorts, 0, HOP_SIZE)
                    if (read <= 0) continue

                    // Skip audio while app is playing reference note/chord from speaker
                    if (SystemClock.elapsedRealtime() < muteUntilElapsedMs) {
                        continue
                    }

                    for (i in 0 until read) {
                        ringBuffer[ringWritePos] = hopShorts[i] / 32768.0f
                        ringWritePos = (ringWritePos + 1) % FRAME_SIZE
                    }
                    totalFilled += read
                    if (totalFilled < FRAME_SIZE) continue

                    // Linearize ring buffer oldest -> newest
                    val firstPart = FRAME_SIZE - ringWritePos
                    System.arraycopy(ringBuffer, ringWritePos, analysisFrame, 0, firstPart)
                    if (ringWritePos > 0) {
                        System.arraycopy(ringBuffer, 0, analysisFrame, firstPart, ringWritePos)
                    }

                    val result = detector.analyze(analysisFrame)
                    val payload = hashMapOf<String, Any>(
                        "frequency" to result.frequencyHz,
                        "isGuitarLocked" to result.isGuitarLocked,
                        "status" to result.status,
                        "clarity" to result.clarity,
                        "hnrDb" to result.hnrDb,
                        "rmsDb" to result.rmsDb,
                        "snrDb" to result.snrDb,
                        "overtoneRatio" to result.overtoneRatio
                    )
                    mainHandler.post {
                        eventSink?.success(payload)
                    }
                }
            } catch (_: Throwable) {
            } finally {
                try {
                    if (activeRecord.recordingState == AudioRecord.RECORDSTATE_RECORDING) {
                        activeRecord.stop()
                    }
                } catch (_: Throwable) {
                }
                try {
                    activeRecord.release()
                } catch (_: Throwable) {
                }
            }
        }, "GTunerAudioDSP")
        audioThread?.start()
        return true
    }

    fun stop() {
        running.set(false)
        try {
            audioThread?.join(350)
        } catch (_: InterruptedException) {
        }
        audioThread = null
        audioRecord = null
    }
}
