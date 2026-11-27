package com.gtuner.g_tuner

import android.media.AudioAttributes
import android.media.AudioFormat
import android.media.AudioTrack
import java.util.concurrent.Executors
import kotlin.math.PI
import kotlin.math.floor
import kotlin.math.max
import kotlin.math.min
import kotlin.math.sin
import kotlin.random.Random

/**
 * 100% Offline Karplus-Strong acoustic guitar string & chord synthesizer.
 * Produces warm, realistic plucked string tones without any external audio assets.
 */
class GuitarSynthesizer(
    private val sampleRate: Int = 44100,
    private val onPlaybackStarted: ((durationMs: Int) -> Unit)? = null
) {
    private val executor = Executors.newSingleThreadExecutor()
    @Volatile
    private var currentTrack: AudioTrack? = null

    fun playNote(frequencyHz: Double, durationMs: Int = 1400) {
        if (frequencyHz < 55.0 || frequencyHz > 1400.0) return
        executor.execute {
            onPlaybackStarted?.invoke(durationMs)
            val pcm = synthesizeChordPcm(listOf(frequencyHz), strumDelayMs = 0, durationMs = durationMs)
            playPcm(pcm)
        }
    }

    fun playChord(frequenciesHz: List<Double>, strumDelayMs: Int = 42, durationMs: Int = 2000) {
        val valid = frequenciesHz.filter { it in 55.0..1400.0 }
        if (valid.isEmpty()) return
        executor.execute {
            onPlaybackStarted?.invoke(durationMs)
            val pcm = synthesizeChordPcm(valid, strumDelayMs = strumDelayMs, durationMs = durationMs)
            playPcm(pcm)
        }
    }

    fun stop() {
        try {
            currentTrack?.let { track ->
                if (track.playState == AudioTrack.PLAYSTATE_PLAYING) {
                    track.stop()
                }
                track.release()
            }
        } catch (_: Throwable) {
        } finally {
            currentTrack = null
        }
    }

    fun release() {
        stop()
        executor.shutdownNow()
    }

    private fun synthesizeChordPcm(
        frequencies: List<Double>,
        strumDelayMs: Int,
        durationMs: Int
    ): ShortArray {
        val totalSamples = (sampleRate * durationMs) / 1000
        val mix = FloatArray(totalSamples)
        val count = frequencies.size
        val gainPerString = 0.72f / kotlin.math.sqrt(count.toDouble()).toFloat()
        val rng = Random(System.nanoTime())

        frequencies.forEachIndexed { idx, freq ->
            val startSample = (idx * strumDelayMs * sampleRate) / 1000
            if (startSample >= totalSamples) return@forEachIndexed
            val stringSamples = totalSamples - startSample
            val plucked = karplusStrongString(freq, stringSamples, rng)
            for (i in 0 until stringSamples) {
                mix[startSample + i] += plucked[i] * gainPerString
            }
        }

        // Gentle fade-out on final 120ms to prevent end click
        val fadeSamples = min(totalSamples, (sampleRate * 120) / 1000)
        for (i in 0 until fadeSamples) {
            val factor = (fadeSamples - i).toFloat() / fadeSamples.toFloat()
            mix[totalSamples - fadeSamples + i] *= factor
        }

        // Soft limiter and PCM16 conversion
        val pcm = ShortArray(totalSamples)
        for (i in 0 until totalSamples) {
            val v = kotlin.math.tanh(mix[i].toDouble() * 1.15).toFloat()
            pcm[i] = (v * 31000f).toInt().coerceIn(Short.MIN_VALUE.toInt(), Short.MAX_VALUE.toInt()).toShort()
        }
        return pcm
    }

    private fun karplusStrongString(freqHz: Double, numSamples: Int, rng: Random): FloatArray {
        val exactPeriod = sampleRate.toDouble() / freqHz
        val period = max(2, floor(exactPeriod).toInt())
        val frac = (exactPeriod - period).toFloat()

        // Initialize delay line with warm low-passed pluck excitation burst
        val delayLine = FloatArray(period + 1)
        var lp = 0f
        for (i in 0 until period) {
            val white = rng.nextFloat() * 2f - 1f
            // Shape excitation to mimic warm guitar pick pluck
            lp = 0.55f * lp + 0.45f * white
            val pickEnv = sin(PI * i / period).toFloat()
            delayLine[i] = lp * (0.4f + 0.6f * pickEnv)
        }
        // Remove DC from burst
        var mean = 0f
        for (i in 0 until period) mean += delayLine[i]
        mean /= period
        for (i in 0 until period) delayLine[i] -= mean

        // Higher strings decay slightly faster than wound bass strings
        val damping = (0.9972 - (freqHz - 80.0).coerceIn(0.0, 500.0) * 0.0000045).toFloat()
        val out = FloatArray(numSamples)
        var ptr = 0
        var prevSample = 0f

        for (i in 0 until numSamples) {
            val nextPtr = (ptr + 1) % period
            val cur = delayLine[ptr]
            val nxt = delayLine[nextPtr]
            // Fractional delay interpolation for exact tuning accuracy
            val interp = cur * (1f - frac) + nxt * frac
            out[i] = interp

            // Two-point averaging lowpass + energy decay
            val filtered = damping * 0.5f * (cur + nxt)
            // Slight body warmth smoothing
            val bodySample = 0.88f * filtered + 0.12f * prevSample
            prevSample = bodySample
            delayLine[ptr] = bodySample
            ptr = nextPtr
        }
        return out
    }

    private fun playPcm(pcm: ShortArray) {
        stop()
        val byteSize = pcm.size * 2
        val track = AudioTrack.Builder()
            .setAudioAttributes(
                AudioAttributes.Builder()
                    .setUsage(AudioAttributes.USAGE_MEDIA)
                    .setContentType(AudioAttributes.CONTENT_TYPE_MUSIC)
                    .build()
            )
            .setAudioFormat(
                AudioFormat.Builder()
                    .setEncoding(AudioFormat.ENCODING_PCM_16BIT)
                    .setSampleRate(sampleRate)
                    .setChannelMask(AudioFormat.CHANNEL_OUT_MONO)
                    .build()
            )
            .setTransferMode(AudioTrack.MODE_STATIC)
            .setBufferSizeInBytes(byteSize)
            .build()

        currentTrack = track
        track.write(pcm, 0, pcm.size)
        track.play()
    }
}
