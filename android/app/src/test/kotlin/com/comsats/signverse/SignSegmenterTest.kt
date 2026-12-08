package com.comsats.signverse

import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Test

/** Synthetic landmark streams for the word / sentence segmenter. */
class SignSegmenterTest {
    /** A 21-point hand with its wrist at (wx, wy) and roughly 100 px size. */
    private fun hand(wx: Double, wy: Double): PslFeatures.Hand {
        val x = DoubleArray(21) { wx + (it % 5) * 20.0 }
        val y = DoubleArray(21) { wy - (it / 5) * 20.0 }
        return PslFeatures.Hand(x, y)
    }

    private fun right(wx: Double = 300.0, wy: Double = 400.0) = PslFeatures.FrameHands(hand(wx, wy), null)
    private val none = PslFeatures.FrameHands(null, null)

    private fun feed(
        segmenter: SignSegmenter,
        fromMs: Long,
        toMs: Long,
        stepMs: Long = 33,
        frame: (Long) -> PslFeatures.FrameHands,
    ): List<SignSegmenter.Event> {
        val events = mutableListOf<SignSegmenter.Event>()
        var t = fromMs
        while (t <= toMs) {
            events += segmenter.add(frame(t), t)
            t += stepMs
        }
        return events
    }

    /** Hand moving continuously (never still). */
    private fun moving(t: Long) = right(300.0 + (t % 1000) * 0.3, 400.0 + (t % 700) * 0.2)

    @Test
    fun noHandBeforeAnySign() {
        val events = feed(SignSegmenter(), 0, 500) { none }
        assertTrue(events.all { it is SignSegmenter.Event.NoHand })
    }

    @Test
    fun lowerHandsCompletesSegment() {
        val s = SignSegmenter()
        val signing = feed(s, 0, 1200, frame = ::moving)
        assertTrue(signing.all { it is SignSegmenter.Event.Collecting })
        val after = feed(s, 1233, 2000) { none }
        val completed = after.filterIsInstance<SignSegmenter.Event.Completed>()
        assertEquals(1, completed.size)
        assertEquals("hands_lowered", completed[0].reason)
        // Trailing no-hand frames are trimmed from the segment.
        assertTrue(completed[0].frames.last().right != null)
        assertEquals(1188.0, completed[0].times.last(), 0.0) // last hand frame (33 ms steps)
        // Afterwards it is idle again.
        assertTrue(after.last() is SignSegmenter.Event.NoHand)
    }

    @Test
    fun shortSegmentIsRejected() {
        val s = SignSegmenter()
        feed(s, 0, 200, frame = ::moving)
        val after = feed(s, 233, 900) { none }
        assertEquals(1, after.count { it is SignSegmenter.Event.TooShort })
        assertEquals(0, after.count { it is SignSegmenter.Event.Completed })
    }

    @Test
    fun brieflyLostHandDoesNotEndSegment() {
        val s = SignSegmenter()
        feed(s, 0, 600, frame = ::moving)
        val gap = feed(s, 633, 900) { none } // 300 ms < 450 ms
        assertTrue(gap.all { it is SignSegmenter.Event.Collecting })
        feed(s, 933, 1500, frame = ::moving)
        val end = feed(s, 1533, 2100) { none }
        val completed = end.filterIsInstance<SignSegmenter.Event.Completed>().single()
        assertEquals(0.0, completed.times.first(), 0.0)
        assertEquals(1494.0, completed.times.last(), 0.0) // last hand frame (933 + 17 x 33)
    }

    @Test
    fun maxLengthEndsSegmentAndWaitsForRelease() {
        val s = SignSegmenter(maxSegmentMs = 2000)
        val events = feed(s, 0, 3000, frame = ::moving)
        val completed = events.filterIsInstance<SignSegmenter.Event.Completed>()
        assertEquals(1, completed.size)
        assertEquals("max_length", completed[0].reason)
        val afterMax = events.dropWhile { it !is SignSegmenter.Event.Completed }.drop(1)
        assertTrue(afterMax.all { it is SignSegmenter.Event.Waiting })
        // Lowering the hands releases it.
        feed(s, 3033, 3200) { none }
        assertTrue(s.add(right(), 3300) is SignSegmenter.Event.Collecting)
    }

    @Test
    fun wordModeIgnoresStillness() {
        val s = SignSegmenter(endOnStillness = false)
        val events = feed(s, 0, 3000) { right() }
        assertTrue(events.all { it is SignSegmenter.Event.Collecting })
    }

    @Test
    fun sentenceModeEndsOnHeldStillHand() {
        val s = SignSegmenter(endOnStillness = true)
        val motion = feed(s, 0, 600, frame = ::moving)
        assertTrue(motion.all { it is SignSegmenter.Event.Collecting })
        val hold = feed(s, 633, 1600) { right(500.0, 500.0) }
        val completed = hold.filterIsInstance<SignSegmenter.Event.Completed>()
        assertEquals(1, completed.size)
        assertEquals("held_still", completed[0].reason)
        // Still holding: waits for movement instead of starting a new segment.
        val afterHold = hold.dropWhile { it !is SignSegmenter.Event.Completed }.drop(1)
        assertTrue(afterHold.isNotEmpty())
        assertTrue(afterHold.all { it is SignSegmenter.Event.Waiting })
    }

    @Test
    fun sentenceModeRestartsAfterClearMotion() {
        val s = SignSegmenter(endOnStillness = true)
        feed(s, 0, 600, frame = ::moving)
        feed(s, 633, 1600) { right(500.0, 500.0) }
        // Small jitter (well under 0.35 x hand size) keeps waiting.
        assertTrue(s.add(right(505.0, 502.0), 1633) is SignSegmenter.Event.Waiting)
        // Moving the wrist far starts the next sign without lowering the hands.
        assertTrue(s.add(right(700.0, 300.0), 1666) is SignSegmenter.Event.Collecting)
    }

    @Test
    fun sentenceModeRestartsAfterHandsLowered() {
        val s = SignSegmenter(endOnStillness = true)
        feed(s, 0, 600, frame = ::moving)
        feed(s, 633, 1600) { right(500.0, 500.0) }
        assertTrue(s.add(none, 1633) is SignSegmenter.Event.NoHand)
        assertTrue(s.add(right(500.0, 500.0), 1666) is SignSegmenter.Event.Collecting)
    }

    @Test
    fun resetDropsPartialSegment() {
        val s = SignSegmenter()
        feed(s, 0, 600, frame = ::moving)
        s.reset()
        val after = feed(s, 633, 1500) { none }
        assertTrue(after.all { it is SignSegmenter.Event.NoHand })
    }
}
