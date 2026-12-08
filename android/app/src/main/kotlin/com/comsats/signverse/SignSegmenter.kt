package com.comsats.signverse

import kotlin.math.sqrt

/**
 * Splits the live landmark stream into isolated sign segments for the word model.
 *
 * A segment starts at the first frame with a hand and ends when
 *  - the hands have been out of view for [endAfterNoHandMs] ("hands_lowered"),
 *  - or, with [endOnStillness], the signing hand has stayed still for
 *    [stillWindowMs] ("held_still"), so a sentence can continue without
 *    lowering the hands,
 *  - or the segment reaches [maxSegmentMs] ("max_length").
 *
 * With endOnStillness = false this reproduces the original Word mode rules.
 * Pure Kotlin (no Android types) so it is unit-tested on the JVM.
 */
internal class SignSegmenter(
    private val minSegmentMs: Long = 400L,
    private val maxSegmentMs: Long = 6000L,
    private val endAfterNoHandMs: Long = 450L,
    private val minHandFrames: Int = 6,
    private val endOnStillness: Boolean = false,
    private val stillWindowMs: Long = 400L,
    /** Max wrist travel during the still window, as a fraction of hand size. */
    private val stillThreshold: Double = 0.12,
    /** Wrist travel (fraction of hand size) that starts the next sign after a still end. */
    private val restartMotionThreshold: Double = 0.35,
) {
    sealed class Event {
        object NoHand : Event()
        data class Waiting(val message: String) : Event()
        data class Collecting(val elapsedMs: Long, val handFrames: Int) : Event()
        data class Completed(
            val frames: List<PslFeatures.FrameHands>,
            val times: DoubleArray,
            val reason: String,
        ) : Event()
        data class TooShort(val reason: String) : Event()
    }

    private val frames = ArrayList<PslFeatures.FrameHands>()
    private val times = ArrayList<Long>()
    private var startMs = -1L
    private var lastHandMs = -1L
    private var waitForRelease = false
    /** Wrist position (and hand size) where a still-ended sign stopped. */
    private var restartAnchor: DoubleArray? = null

    fun reset() {
        frames.clear()
        times.clear()
        startMs = -1L
        lastHandMs = -1L
        waitForRelease = false
        restartAnchor = null
    }

    fun add(hands: PslFeatures.FrameHands, timestampMs: Long): Event {
        val handVisible = hands.right != null || hands.left != null
        if (waitForRelease) {
            if (handVisible) return Event.Waiting("Lower your hands to start the next sign.")
            waitForRelease = false
        }
        val anchor = restartAnchor
        if (anchor != null) {
            if (!handVisible) {
                restartAnchor = null
            } else {
                val travel = wristTravel(anchor, hands)
                if (travel == null || travel < restartMotionThreshold) {
                    return Event.Waiting("Move to the next sign.")
                }
                restartAnchor = null
            }
        }

        if (handVisible) {
            if (startMs < 0) startMs = timestampMs
            lastHandMs = timestampMs
        }
        if (startMs < 0) return Event.NoHand

        if (times.isEmpty() || timestampMs > times.last()) {
            frames.add(hands)
            times.add(timestampMs)
        }

        val elapsed = timestampMs - startMs
        val lowered = !handVisible && timestampMs - lastHandMs >= endAfterNoHandMs
        if (lowered) return finish("hands_lowered")
        if (endOnStillness && handVisible && elapsed >= minSegmentMs + stillWindowMs && isStill(timestampMs)) {
            restartAnchor = wristAnchor(hands)
            return finish("held_still")
        }
        if (elapsed >= maxSegmentMs) {
            waitForRelease = true
            return finish("max_length")
        }
        return Event.Collecting(elapsed, frames.count { it.right != null || it.left != null })
    }

    private fun finish(reason: String): Event {
        val lastHand = frames.indexOfLast { it.right != null || it.left != null }
        val result = if (lastHand < 0) {
            Event.NoHand
        } else {
            val kept = frames.subList(0, lastHand + 1).toList()
            val keptTimes = DoubleArray(kept.size) { times[it].toDouble() }
            val handFrames = kept.count { it.right != null || it.left != null }
            if (handFrames < minHandFrames || keptTimes.last() - keptTimes.first() < minSegmentMs) {
                Event.TooShort("Sign was too short. Please sign again.")
            } else {
                Event.Completed(kept, keptTimes, reason)
            }
        }
        frames.clear()
        times.clear()
        startMs = -1L
        lastHandMs = -1L
        return result
    }

    /** True when the signing hand's wrist moved less than stillThreshold over the window. */
    private fun isStill(nowMs: Long): Boolean {
        val windowStart = nowMs - stillWindowMs
        var first = frames.size - 1
        while (first > 0 && times[first - 1] >= windowStart) first--
        if (times[first] > windowStart + stillWindowMs / 4) return false // window not covered yet
        val window = frames.subList(first, frames.size)
        val side = if (window.all { it.right != null }) 0 else if (window.all { it.left != null }) 1 else return false
        val hands = window.map { if (side == 0) it.right!! else it.left!! }
        val scale = hands.map { it.scale }.average()
        if (scale <= 0.0) return false
        var minX = Double.MAX_VALUE
        var maxX = -Double.MAX_VALUE
        var minY = Double.MAX_VALUE
        var maxY = -Double.MAX_VALUE
        for (hand in hands) {
            minX = minOf(minX, hand.x[0]); maxX = maxOf(maxX, hand.x[0])
            minY = minOf(minY, hand.y[0]); maxY = maxOf(maxY, hand.y[0])
        }
        val extent = sqrt((maxX - minX) * (maxX - minX) + (maxY - minY) * (maxY - minY))
        return extent / scale < stillThreshold
    }

    private fun wristAnchor(hands: PslFeatures.FrameHands): DoubleArray? {
        val hand = hands.right ?: hands.left ?: return null
        return doubleArrayOf(hand.x[0], hand.y[0], hand.scale)
    }

    private fun wristTravel(anchor: DoubleArray, hands: PslFeatures.FrameHands): Double? {
        val hand = hands.right ?: hands.left ?: return null
        if (anchor[2] <= 0.0) return null
        val dx = hand.x[0] - anchor[0]
        val dy = hand.y[0] - anchor[1]
        return sqrt(dx * dx + dy * dy) / anchor[2]
    }
}
