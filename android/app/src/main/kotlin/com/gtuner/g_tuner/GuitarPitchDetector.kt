package com.gtuner.g_tuner

import kotlin.math.PI
import kotlin.math.abs
import kotlin.math.cos
import kotlin.math.ln
import kotlin.math.log10
import kotlin.math.max
import kotlin.math.min
import kotlin.math.roundToInt
import kotlin.math.sin
import kotlin.math.sqrt

enum class GuitarFilterMode(
    val id: String,
    val minRms: Float,
    val minSnrDb: Double,
    val yinThreshold: Float,
    val minHnrDb: Double,
    val minOvertoneRatioLow: Double,
    val minOvertoneRatioHigh: Double,
    val minHarmonicFraction: Double,
    val requiredStableFrames: Int,
    val maxSpreadCents: Double
) {
    STRICT(
        id = "strict",
        minRms = 0.0018f,          // Sensitive enough for thin High-E4 & nylon strings
        minSnrDb = 5.0,            // Still requires clear lift above room noise floor
        yinThreshold = 0.16f,      // Clean periodicity while tolerating fast high-E decay
        minHnrDb = 9.0,            // Strong guitar harmonic comb vs inter-harmonic noise
        minOvertoneRatioLow = 0.022,  // Rejects pure whistles/sine on low/mid range
        minOvertoneRatioHigh = 0.009, // Thin High-E4 naturally has stronger fundamental in sustain
        minHarmonicFraction = 0.24,
        requiredStableFrames = 3,
        maxSpreadCents = 11.0      // Waits for post-pluck pitch drop to finish settling!
    ),
    NORMAL(
        id = "normal",
        minRms = 0.0011f,
        minSnrDb = 3.5,
        yinThreshold = 0.20f,
        minHnrDb = 7.0,
        minOvertoneRatioLow = 0.014,
        minOvertoneRatioHigh = 0.006,
        minHarmonicFraction = 0.16,
        requiredStableFrames = 3,
        maxSpreadCents = 14.0
    ),
    SENSITIVE(
        id = "sensitive",
        minRms = 0.0006f,
        minSnrDb = 2.0,
        yinThreshold = 0.25f,
        minHnrDb = 5.0,
        minOvertoneRatioLow = 0.007,
        minOvertoneRatioHigh = 0.003,
        minHarmonicFraction = 0.10,
        requiredStableFrames = 2,
        maxSpreadCents = 18.0
    );

    companion object {
        fun fromId(id: String?): GuitarFilterMode =
            entries.firstOrNull { it.id == id } ?: STRICT
    }
}

data class PitchAnalysisResult(
    val frequencyHz: Double,
    val isGuitarLocked: Boolean,
    val status: String, // "silent", "noise", "non_guitar", "attack", "unstable", "locked"
    val clarity: Double,
    val hnrDb: Double,
    val rmsDb: Double,
    val snrDb: Double,
    val overtoneRatio: Double
)

private class BiquadFilter(
    private val b0: Float,
    private val b1: Float,
    private val b2: Float,
    private val a1: Float,
    private val a2: Float
) {
    fun filterInto(input: FloatArray, output: FloatArray, length: Int) {
        var x1 = 0f
        var x2 = 0f
        var y1 = 0f
        var y2 = 0f
        for (i in 0 until length) {
            val x0 = input[i]
            val y0 = b0 * x0 + b1 * x1 + b2 * x2 - a1 * y1 - a2 * y2
            output[i] = y0
            x2 = x1
            x1 = x0
            y2 = y1
            y1 = y0
        }
    }

    companion object {
        fun highPass(sampleRate: Int, cutoffHz: Double, q: Double = 0.70710678): BiquadFilter {
            val w0 = 2.0 * PI * cutoffHz / sampleRate
            val cosW = cos(w0)
            val alpha = sin(w0) / (2.0 * q)
            val a0 = 1.0 + alpha
            return BiquadFilter(
                b0 = (((1.0 + cosW) / 2.0) / a0).toFloat(),
                b1 = (-(1.0 + cosW) / a0).toFloat(),
                b2 = (((1.0 + cosW) / 2.0) / a0).toFloat(),
                a1 = ((-2.0 * cosW) / a0).toFloat(),
                a2 = ((1.0 - alpha) / a0).toFloat()
            )
        }

        fun lowPass(sampleRate: Int, cutoffHz: Double, q: Double = 0.70710678): BiquadFilter {
            val w0 = 2.0 * PI * cutoffHz / sampleRate
            val cosW = cos(w0)
            val alpha = sin(w0) / (2.0 * q)
            val a0 = 1.0 + alpha
            return BiquadFilter(
                b0 = (((1.0 - cosW) / 2.0) / a0).toFloat(),
                b1 = ((1.0 - cosW) / a0).toFloat(),
                b2 = (((1.0 - cosW) / 2.0) / a0).toFloat(),
                a1 = ((-2.0 * cosW) / a0).toFloat(),
                a2 = ((1.0 - alpha) / a0).toFloat()
            )
        }

        fun notch(sampleRate: Int, centerHz: Double, q: Double = 2.5): BiquadFilter {
            val w0 = 2.0 * PI * centerHz / sampleRate
            val cosW = cos(w0)
            val alpha = sin(w0) / (2.0 * q)
            val a0 = 1.0 + alpha
            return BiquadFilter(
                b0 = (1.0 / a0).toFloat(),
                b1 = ((-2.0 * cosW) / a0).toFloat(),
                b2 = (1.0 / a0).toFloat(),
                a1 = ((-2.0 * cosW) / a0).toFloat(),
                a2 = ((1.0 - alpha) / a0).toFloat()
            )
        }
    }
}

/**
 * Guitar-selective offline DSP pitch detector tuned for real acoustic & electric guitars:
 * 1. 50Hz mains notch + 4th-order 62Hz Butterworth HPF (kills Indonesian 50Hz AC hum & rumble).
 * 2. Wideband 3800Hz LPF + 1850Hz YIN LPF so thin High-E4 (329.6Hz) harmonics stay crisp.
 * 3. Pluck-attack blanking + pitch-settling slope gate: skips the sharp initial string-stretch
 *    transient (~140ms) so the needle locks directly on the true steady sustain pitch without
 *    jumping high first and drifting down!
 * 4. YIN (CMNDF) + parabolic interpolation + Low-E2 odd-harmonic octave protection.
 * 5. Goertzel Harmonic Comb validator rejecting speech, whistles, fans, claps & room noise.
 */
class GuitarPitchDetector(
    private val sampleRate: Int = 44100,
    private val frameSize: Int = 4096
) {
    private val yinWindow = 1800
    private val maxGlobalLag = (sampleRate / 62.0).toInt() + 2
    private val harmonicWindow = 2048

    private val notch50 = BiquadFilter.notch(sampleRate, 50.0, 2.5)
    private val hpf1 = BiquadFilter.highPass(sampleRate, 62.0)
    private val hpf2 = BiquadFilter.highPass(sampleRate, 62.0)
    private val lpfWide = BiquadFilter.lowPass(sampleRate, 3800.0)
    private val lpfPitch = BiquadFilter.lowPass(sampleRate, 1850.0)

    // Pre-allocated working buffers (zero GC allocation per audio frame)
    private val workA = FloatArray(frameSize)
    private val workB = FloatArray(frameSize)
    private val widebandBuf = FloatArray(frameSize)
    private val pitchBuf = FloatArray(frameSize)
    private val windowedHarmonic = FloatArray(harmonicWindow)
    private val diff = FloatArray(maxGlobalLag + 2)
    private val cmndf = FloatArray(maxGlobalLag + 2)
    private val hannWindow = FloatArray(harmonicWindow) { i ->
        (0.5 * (1.0 - cos(2.0 * PI * i / (harmonicWindow - 1)))).toFloat()
    }

    @Volatile
    var filterMode: GuitarFilterMode = GuitarFilterMode.STRICT

    @Volatile
    var lockedTargetHz: Double? = null

    @Volatile
    var chromaticMode: Boolean = false

    /** Enable pluck-attack blanking (~140ms) for live guitar plucking so sharp attack never shows. */
    @Volatile
    var enableAttackBlanking: Boolean = true

    private var noiseFloorRms: Float = 0.0008f
    private var prevFrameRms: Float = 0.0f
    private var wasSilentOrIdle: Boolean = true
    private var attackBlankRemaining: Int = 0
    private val recentCandidates = ArrayDeque<Double>(5)
    private var missedFrames = 0

    fun resetState() {
        recentCandidates.clear()
        missedFrames = 0
        noiseFloorRms = 0.0008f
        prevFrameRms = 0.0f
        wasSilentOrIdle = true
        attackBlankRemaining = 0
    }

    fun analyze(samples: FloatArray): PitchAnalysisResult {
        val n = min(samples.size, frameSize)
        val mode = filterMode

        // 1. Remove DC offset + soft 64-sample cosine edge taper to prevent filter ringing
        var mean = 0.0
        for (i in 0 until n) mean += samples[i]
        val dc = (mean / n).toFloat()
        val taper = min(64, n)
        for (i in 0 until n) {
            var v = samples[i] - dc
            if (i < taper) {
                v *= (0.5 * (1.0 - cos(PI * i / taper))).toFloat()
            }
            workA[i] = v
        }

        // 2. Kill 50Hz electrical hum & sub-62Hz wind/handling rumble
        notch50.filterInto(workA, workB, n)
        hpf1.filterInto(workB, workA, n)
        hpf2.filterInto(workA, workB, n)

        // Wideband guitar signal (62Hz - 3800Hz) for harmonic verification (incl. High-E4 harmonics)
        lpfWide.filterInto(workB, widebandBuf, n)
        // Pitch core signal (62Hz - 1850Hz) for YIN
        lpfPitch.filterInto(workB, pitchBuf, n)

        // Compute RMS on the steady region after filter settle
        val startOffset = 256
        var sumSq = 0.0
        val rmsLen = n - startOffset
        for (i in startOffset until n) {
            val s = widebandBuf[i]
            sumSq += s * s
        }
        val rms = sqrt(sumSq / rmsLen).toFloat()
        val rmsDb = if (rms > 1e-7f) 20.0 * log10(rms.toDouble()) else -120.0
        val snrDb = 20.0 * log10((rms + 1e-7f) / (noiseFloorRms + 1e-7f))

        // Silence & adaptive noise-floor gate
        if (rms < mode.minRms) {
            prevFrameRms = rms
            wasSilentOrIdle = true
            attackBlankRemaining = 0
            updateNoiseFloor(rms, isLocked = false)
            onMiss()
            return PitchAnalysisResult(0.0, false, "silent", 0.0, 0.0, rmsDb, snrDb, 0.0)
        }

        if (snrDb < mode.minSnrDb) {
            prevFrameRms = rms
            wasSilentOrIdle = true
            attackBlankRemaining = 0
            updateNoiseFloor(rms, isLocked = false)
            onMiss()
            return PitchAnalysisResult(0.0, false, "noise", 0.0, 0.0, rmsDb, snrDb, 0.0)
        }

        // Pluck onset detector: a fresh pluck causes a sudden RMS surge and momentary +10..30c
        // sharpness from string stretch. Skip the first ~115ms (5 hops) so needle never jumps sharp!
        val isFreshPluckOnset = enableAttackBlanking && (
            (wasSilentOrIdle && rms > mode.minRms * 1.35f) ||
            (attackBlankRemaining <= 1 && prevFrameRms > 0.0005f && rms > prevFrameRms * 2.15f && rms > mode.minRms * 2.2f)
        )
        prevFrameRms = rms
        wasSilentOrIdle = false

        if (isFreshPluckOnset) {
            attackBlankRemaining = 5
            recentCandidates.clear()
        }
        if (attackBlankRemaining > 0) {
            attackBlankRemaining--
            return PitchAnalysisResult(0.0, false, "attack", 0.0, 0.0, rmsDb, snrDb, 0.0)
        }

        // 3. Determine allowed guitar frequency search bounds
        val target = lockedTargetHz
        val minFreq: Double
        val maxFreq: Double
        if (target != null && target > 50.0) {
            // Manual string lock: +/- 5 semitones around chosen string
            minFreq = max(63.0, target * Math.pow(2.0, -5.0 / 12.0))
            maxFreq = min(780.0, target * Math.pow(2.0, 5.0 / 12.0))
        } else if (chromaticMode) {
            minFreq = 65.0
            maxFreq = 700.0
        } else {
            // Auto Guitar open-string range (Drop C 65.4Hz .. sharp High-E4 up to ~440Hz)
            minFreq = 65.0
            maxFreq = 445.0
        }

        val minLag = max(20, (sampleRate / maxFreq).toInt())
        val maxLag = min(maxGlobalLag, (sampleRate / minFreq).toInt())

        // 4. YIN pitch detection (starting after filter settle region)
        val yinStart = 400
        val w = min(yinWindow, n - yinStart - maxLag - 2)
        if (w < 600) {
            onMiss()
            return PitchAnalysisResult(0.0, false, "silent", 0.0, 0.0, rmsDb, snrDb, 0.0)
        }

        diff[0] = 0f
        cmndf[0] = 1f
        var runningSum = 0.0

        for (tau in 1..maxLag) {
            var d = 0.0
            var idx1 = yinStart
            var idx2 = yinStart + tau
            for (j in 0 until w) {
                val delta = pitchBuf[idx1++] - pitchBuf[idx2++]
                d += delta * delta
            }
            diff[tau] = d.toFloat()
            runningSum += d
            cmndf[tau] = if (runningSum > 1e-12) (d * tau / runningSum).toFloat() else 1f
        }

        // Find first local minimum below threshold inside [minLag, maxLag]
        var bestTau = -1
        var tau = minLag
        while (tau <= maxLag) {
            if (cmndf[tau] < mode.yinThreshold) {
                while (tau + 1 <= maxLag && cmndf[tau + 1] < cmndf[tau]) {
                    tau++
                }
                bestTau = tau
                break
            }
            tau++
        }

        if (bestTau == -1) {
            updateNoiseFloor(rms, isLocked = false)
            onMiss()
            return PitchAnalysisResult(0.0, false, "noise", 0.0, 0.0, rmsDb, snrDb, 0.0)
        }

        var refinedTau = parabolicInterpolate(cmndf, bestTau, maxLag)
        var detectedFreq = sampleRate.toDouble() / refinedTau
        var clarity = (1.0 - cmndf[bestTau].toDouble()).coerceIn(0.0, 1.0)

        // Prepare Hann-windowed wideband signal for Goertzel harmonic comb analysis
        val hStart = max(startOffset, n - harmonicWindow)
        var totalWindowedEnergy = 0.0
        for (i in 0 until harmonicWindow) {
            val v = widebandBuf[hStart + i] * hannWindow[i]
            windowedHarmonic[i] = v
            totalWindowedEnergy += v * v
        }

        // Acoustic guitar Low-E2/A2 octave-error protection using odd harmonics (1f, 3f, 5f)
        val halfFreq = detectedFreq * 0.5
        val doubleTau = (refinedTau * 2.0).roundToInt()
        if (halfFreq >= minFreq && doubleTau in (minLag + 1)..(maxLag - 1)) {
            var subTau = doubleTau
            for (k in max(minLag, doubleTau - 4)..min(maxLag, doubleTau + 4)) {
                if (cmndf[k] < cmndf[subTau]) subTau = k
            }
            if (cmndf[subTau] < max(0.32f, mode.yinThreshold * 1.65f)) {
                val pSub1 = goertzelPower(windowedHarmonic, halfFreq)
                val pSub3 = goertzelPower(windowedHarmonic, halfFreq * 3.0)
                val pSub5 = goertzelPower(windowedHarmonic, halfFreq * 5.0)
                val pMain1 = goertzelPower(windowedHarmonic, detectedFreq)
                val pMain2 = goertzelPower(windowedHarmonic, detectedFreq * 2.0)
                if ((pSub1 + pSub3 + pSub5) > 0.20 * (pMain1 + pMain2)) {
                    refinedTau = parabolicInterpolate(cmndf, subTau, maxLag)
                    detectedFreq = sampleRate.toDouble() / refinedTau
                    clarity = (1.0 - cmndf[subTau].toDouble()).coerceIn(0.0, 1.0)
                }
            }
        }

        // 5. Guitar Harmonic Comb Timbre Validation (captures slightly sharp steel harmonics too)
        val h1 = goertzelPower(windowedHarmonic, detectedFreq)
        val h2 = if (detectedFreq * 2.0 < 3600.0) goertzelHarmonicPeak(windowedHarmonic, detectedFreq * 2.0) else 0.0
        val h3 = if (detectedFreq * 3.0 < 3600.0) goertzelHarmonicPeak(windowedHarmonic, detectedFreq * 3.0) else 0.0
        val h4 = if (detectedFreq * 4.0 < 3600.0) goertzelHarmonicPeak(windowedHarmonic, detectedFreq * 4.0) else 0.0
        val h5 = if (detectedFreq * 5.0 < 3600.0) goertzelHarmonicPeak(windowedHarmonic, detectedFreq * 5.0) else 0.0
        val h6 = if (detectedFreq * 6.0 < 3600.0) goertzelHarmonicPeak(windowedHarmonic, detectedFreq * 6.0) else 0.0

        val n15 = if (detectedFreq * 1.5 < 3600.0) goertzelPower(windowedHarmonic, detectedFreq * 1.5) else 0.0
        val n25 = if (detectedFreq * 2.5 < 3600.0) goertzelPower(windowedHarmonic, detectedFreq * 2.5) else 0.0
        val n35 = if (detectedFreq * 3.5 < 3600.0) goertzelPower(windowedHarmonic, detectedFreq * 3.5) else 0.0

        val harmonicPower = h1 + h2 + h3 + h4 + h5 + h6
        val overtonePower = h2 + h3 + h4 + h5 + h6
        val interHarmonicNoise = n15 + n25 + n35 + 1e-12

        val hnrDb = 10.0 * log10((harmonicPower + 1e-12) / interHarmonicNoise)
        val overtoneRatio = overtonePower / (harmonicPower + 1e-12)
        val harmonicFraction = (3.0 * harmonicPower) / (harmonicWindow * totalWindowedEnergy + 1e-12)

        // Thin unwound high strings (B3 247Hz, High E4 330Hz) have cleaner fundamental in sustain
        val minOvertone = if (detectedFreq >= 220.0) mode.minOvertoneRatioHigh else mode.minOvertoneRatioLow

        val passesGuitarTimbre =
            hnrDb >= mode.minHnrDb &&
            overtoneRatio >= minOvertone &&
            harmonicFraction >= mode.minHarmonicFraction &&
            (h1 + h2) > 0.08 * harmonicPower

        if (!passesGuitarTimbre) {
            updateNoiseFloor(rms, isLocked = false)
            onMiss()
            return PitchAnalysisResult(0.0, false, "non_guitar", clarity, hnrDb, rmsDb, snrDb, overtoneRatio)
        }

        // 6. Multi-frame pitch stability gate (waits until post-pluck sharp drift settles + kills voice glides)
        missedFrames = 0
        recentCandidates.addLast(detectedFreq)
        while (recentCandidates.size > mode.requiredStableFrames) {
            recentCandidates.removeFirst()
        }

        if (recentCandidates.size < mode.requiredStableFrames) {
            return PitchAnalysisResult(0.0, false, "unstable", clarity, hnrDb, rmsDb, snrDb, overtoneRatio)
        }

        val minC = recentCandidates.min()
        val maxC = recentCandidates.max()
        val spreadCents = abs(1200.0 * ln(maxC / minC) / ln(2.0))

        if (spreadCents > mode.maxSpreadCents) {
            // Pitch is still dropping after pluck or gliding like human speech -> wait until steady
            return PitchAnalysisResult(0.0, false, "unstable", clarity, hnrDb, rmsDb, snrDb, overtoneRatio)
        }

        // Median of stabilized frames for rock-steady needle readout
        val sorted = recentCandidates.sorted()
        val stableFreq = sorted[sorted.size / 2]

        updateNoiseFloor(rms, isLocked = true)
        return PitchAnalysisResult(
            frequencyHz = stableFreq,
            isGuitarLocked = true,
            status = "locked",
            clarity = clarity,
            hnrDb = hnrDb,
            rmsDb = rmsDb,
            snrDb = snrDb,
            overtoneRatio = overtoneRatio
        )
    }

    private fun onMiss() {
        missedFrames++
        if (missedFrames >= 2) {
            recentCandidates.clear()
        }
    }

    private fun updateNoiseFloor(rms: Float, isLocked: Boolean) {
        if (isLocked) return
        val cappedRms = min(rms, 0.035f)
        noiseFloorRms = if (cappedRms < noiseFloorRms) {
            noiseFloorRms * 0.84f + cappedRms * 0.16f
        } else {
            noiseFloorRms * 0.975f + cappedRms * 0.025f
        }.coerceIn(0.00035f, 0.035f)
    }

    private fun parabolicInterpolate(arr: FloatArray, index: Int, maxIdx: Int): Double {
        if (index <= 1 || index >= maxIdx) return index.toDouble()
        val s0 = arr[index - 1].toDouble()
        val s1 = arr[index].toDouble()
        val s2 = arr[index + 1].toDouble()
        val denom = 2.0 * (2.0 * s1 - s2 - s0)
        if (abs(denom) < 1e-9) return index.toDouble()
        val shift = ((s2 - s0) / denom).coerceIn(-0.5, 0.5)
        return index + shift
    }

    /** Accounts for slight steel-string inharmonicity on upper harmonics (+0.35%). */
    private fun goertzelHarmonicPeak(buf: FloatArray, nominalHz: Double): Double {
        val exact = goertzelPower(buf, nominalHz)
        val stretched = goertzelPower(buf, nominalHz * 1.0035)
        return max(exact, stretched)
    }

    private fun goertzelPower(buf: FloatArray, targetFreqHz: Double): Double {
        val omega = 2.0 * PI * targetFreqHz / sampleRate
        val coeff = 2.0 * cos(omega)
        var q0: Double
        var q1 = 0.0
        var q2 = 0.0
        for (i in buf.indices) {
            q0 = coeff * q1 - q2 + buf[i]
            q2 = q1
            q1 = q0
        }
        val power = q1 * q1 + q2 * q2 - q1 * q2 * coeff
        return max(0.0, power)
    }
}
