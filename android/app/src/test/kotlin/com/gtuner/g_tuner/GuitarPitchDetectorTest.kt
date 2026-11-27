package com.gtuner.g_tuner

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test
import kotlin.math.PI
import kotlin.math.abs
import kotlin.math.ln
import kotlin.math.sin
import kotlin.random.Random

class GuitarPitchDetectorTest {
    private val sampleRate = 44100
    private val frameSize = 4096

    /** Synthesizes a realistic plucked guitar waveform with harmonic overtones. */
    private fun makeGuitarFrame(
        freqHz: Double,
        amplitude: Float = 0.20f,
        weakFundamental: Boolean = false,
        thinHighString: Boolean = false,
        noiseAmp: Float = 0f,
        phaseShift: Double = 0.0,
        seed: Int = 42
    ): FloatArray {
        val rng = Random(seed)
        val out = FloatArray(frameSize)
        val harmonics = when {
            weakFundamental -> doubleArrayOf(0.25, 1.0, 0.72, 0.45, 0.30)
            thinHighString -> doubleArrayOf(1.0, 0.16, 0.08, 0.04, 0.02)
            else -> doubleArrayOf(1.0, 0.62, 0.38, 0.22, 0.12)
        }
        var maxV = 0f
        for (i in 0 until frameSize) {
            val t = i.toDouble() / sampleRate
            var s = 0.0
            for (h in harmonics.indices) {
                val f = freqHz * (h + 1)
                if (f < 3600.0) {
                    s += harmonics[h] * sin(2.0 * PI * f * t + phaseShift * (h + 1))
                }
            }
            val n = if (noiseAmp > 0f) (rng.nextFloat() * 2f - 1f) * noiseAmp else 0f
            val v = s.toFloat() + n
            out[i] = v
            if (abs(v) > maxV) maxV = abs(v)
        }
        if (maxV > 0f) {
            val scale = amplitude / maxV
            for (i in 0 until frameSize) out[i] *= scale
        }
        return out
    }

    private fun centsError(detected: Double, expected: Double): Double =
        abs(1200.0 * ln(detected / expected) / ln(2.0))

    @Test
    fun detectsAllSixStandardGuitarStringsAccurately() {
        val stringFreqs = doubleArrayOf(82.4069, 110.0, 146.8324, 195.9977, 246.9417, 329.6276)
        for (target in stringFreqs) {
            val detector = GuitarPitchDetector(sampleRate, frameSize)
            detector.filterMode = GuitarFilterMode.STRICT
            var result: PitchAnalysisResult? = null
            // Feed enough frames to clear attack blanking (6 frames) + 3 stable sustain frames
            for (step in 0 until 11) {
                val frame = makeGuitarFrame(
                    target,
                    amplitude = if (target > 240.0) 0.04f else 0.18f,
                    thinHighString = target > 240.0,
                    phaseShift = step * 0.4,
                    seed = step + 1
                )
                result = detector.analyze(frame)
            }
            assertTrue(
                "Expected lock for $target Hz, got ${result?.status} (hnr=${result?.hnrDb}, ov=${result?.overtoneRatio})",
                result!!.isGuitarLocked
            )
            val err = centsError(result.frequencyHz, target)
            assertTrue("Pitch error too high for $target Hz: ${result.frequencyHz} Hz ($err cents)", err < 2.5)
        }
    }

    @Test
    fun detectsQuietThinHighE4BottomStringReliably() {
        val detector = GuitarPitchDetector(sampleRate, frameSize)
        detector.filterMode = GuitarFilterMode.STRICT
        var result: PitchAnalysisResult? = null
        // Quiet, mellow thin High-E4 string (329.63 Hz, amplitude only 0.012!)
        for (step in 0 until 11) {
            val frame = makeGuitarFrame(
                329.6276,
                amplitude = 0.012f,
                thinHighString = true,
                phaseShift = step * 0.5,
                seed = 300 + step
            )
            result = detector.analyze(frame)
        }
        assertTrue(
            "Quiet High-E4 (senar paling bawah) must lock! status=${result?.status}, hnr=${result?.hnrDb}, ov=${result?.overtoneRatio}",
            result!!.isGuitarLocked
        )
        assertTrue(centsError(result.frequencyHz, 329.6276) < 2.5)
    }

    @Test
    fun skipsSharpPluckAttackAndLocksOnTrueSustainPitch() {
        val detector = GuitarPitchDetector(sampleRate, frameSize)
        detector.filterMode = GuitarFilterMode.STRICT

        // Simulate real guitar pluck: starts +24 cents sharp during attack, settles down to true 196.0 Hz (G3)
        val sharpAttackFreqs = doubleArrayOf(198.8, 198.4, 198.0, 197.6, 197.2, 196.8)
        for ((i, f) in sharpAttackFreqs.withIndex()) {
            val res = detector.analyze(makeGuitarFrame(f, amplitude = 0.25f, phaseShift = i * 0.3))
            assertFalse("Must NOT lock during sharp initial pluck attack (frame $i)!", res.isGuitarLocked)
        }

        // Now string settles into steady true 196.0 Hz sustain
        var finalRes: PitchAnalysisResult? = null
        for (i in 0 until 4) {
            finalRes = detector.analyze(makeGuitarFrame(196.0, amplitude = 0.16f, phaseShift = i * 0.3))
        }
        assertTrue("Should lock once pitch stabilizes in sustain!", finalRes!!.isGuitarLocked)
        assertTrue("Should lock on true 196.0 Hz sustain, got ${finalRes.frequencyHz}", centsError(finalRes.frequencyHz, 196.0) < 2.5)
    }

    @Test
    fun protectsAcousticLowE2AgainstOctaveJump() {
        val detector = GuitarPitchDetector(sampleRate, frameSize)
        detector.filterMode = GuitarFilterMode.STRICT
        var result: PitchAnalysisResult? = null
        for (step in 0 until 11) {
            val frame = makeGuitarFrame(82.4069, weakFundamental = true, phaseShift = step * 0.3)
            result = detector.analyze(frame)
        }
        assertTrue("Expected lock for weak-fundamental E2, got ${result?.status}", result!!.isGuitarLocked)
        val err = centsError(result.frequencyHz, 82.4069)
        assertTrue("Octave jump occurred! Got ${result.frequencyHz} Hz instead of 82.41 Hz", err < 3.0)
    }

    @Test
    fun rejectsWhiteRoomNoise() {
        val detector = GuitarPitchDetector(sampleRate, frameSize)
        detector.filterMode = GuitarFilterMode.STRICT
        val rng = Random(123)
        for (step in 0 until 12) {
            val noise = FloatArray(frameSize) { (rng.nextFloat() * 2f - 1f) * 0.20f }
            val result = detector.analyze(noise)
            assertFalse("White noise must be rejected!", result.isGuitarLocked)
        }
    }

    @Test
    fun rejectsIndonesian50HzMainsHum() {
        val detector = GuitarPitchDetector(sampleRate, frameSize)
        detector.filterMode = GuitarFilterMode.STRICT
        for (step in 0 until 12) {
            val hum = FloatArray(frameSize) { i ->
                val t = i.toDouble() / sampleRate
                (0.35 * sin(2.0 * PI * 50.0 * t) + 0.08 * sin(2.0 * PI * 100.0 * t)).toFloat()
            }
            val result = detector.analyze(hum)
            assertFalse("50Hz electrical hum must be rejected!", result.isGuitarLocked)
        }
    }

    @Test
    fun rejectsPureWhistleOrSineBeepInStrictMode() {
        val detector = GuitarPitchDetector(sampleRate, frameSize)
        detector.filterMode = GuitarFilterMode.STRICT
        var lastResult: PitchAnalysisResult? = null
        for (step in 0 until 12) {
            val sine = FloatArray(frameSize) { i ->
                val t = i.toDouble() / sampleRate
                (0.25 * sin(2.0 * PI * 220.0 * t)).toFloat()
            }
            lastResult = detector.analyze(sine)
            assertFalse("Pure sine/whistle without guitar harmonics must be rejected!", lastResult.isGuitarLocked)
        }
        assertEquals("non_guitar", lastResult?.status)
    }

    @Test
    fun rejectsGlidingHumanSpeechAndClaps() {
        val detector = GuitarPitchDetector(sampleRate, frameSize)
        detector.filterMode = GuitarFilterMode.STRICT
        val rng = Random(77)

        val speechFreqs = doubleArrayOf(140.0, 160.0, 185.0, 155.0, 125.0, 175.0, 210.0, 145.0, 190.0, 130.0)
        for ((idx, f) in speechFreqs.withIndex()) {
            val frame = makeGuitarFrame(f, amplitude = 0.22f, noiseAmp = 0.35f, seed = idx)
            val result = detector.analyze(frame)
            assertFalse("Gliding noisy speech must be rejected!", result.isGuitarLocked)
        }

        val clap = FloatArray(frameSize) { i ->
            if (i in 1200..1550) (rng.nextFloat() * 2f - 1f) * 0.9f else 0f
        }
        val clapResult = detector.analyze(clap)
        assertFalse("Clap transient must be rejected!", clapResult.isGuitarLocked)
    }

    @Test
    fun stillLocksGuitarStringWithModerateBackgroundNoise() {
        val detector = GuitarPitchDetector(sampleRate, frameSize)
        detector.filterMode = GuitarFilterMode.STRICT
        var result: PitchAnalysisResult? = null
        for (step in 0 until 11) {
            val frame = makeGuitarFrame(110.0, amplitude = 0.26f, noiseAmp = 0.12f, seed = 200 + step)
            result = detector.analyze(frame)
        }
        assertTrue("Guitar string over light ambient noise should still lock! status=${result?.status}", result!!.isGuitarLocked)
        assertTrue(centsError(result.frequencyHz, 110.0) < 3.0)
    }
}
