package com.comsats.signverse

import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test
import kotlin.math.abs

/**
 * Checks PslFeatures.kt against features computed by the Python training code
 * (ai_model/preprocessing/psl_features_v2.py) on real dataset hands converted to
 * MediaPipe-style input. Regenerate the fixtures with
 * `python -m ai_model.preprocessing.export_feature_fixtures` after changing either side.
 */
class PslFeaturesTest {
    private data class FixtureHand(val category: String, val normalized: FloatArray)

    private data class FixtureFrame(val timestampMs: Double, val hands: MutableList<FixtureHand>)

    private class Case(val kind: String, val name: String) {
        var width = 0
        var height = 0
        var mirrored = false
        val frames = mutableListOf<FixtureFrame>()
        var expected: FloatArray? = null
    }

    private fun loadCases(): List<Case> {
        val stream = javaClass.classLoader!!.getResourceAsStream("psl_feature_fixtures.txt")
            ?: error("psl_feature_fixtures.txt is missing from test resources.")
        val cases = mutableListOf<Case>()
        var current: Case? = null
        stream.bufferedReader().useLines { lines ->
            for (line in lines) {
                if (line.isBlank() || line.startsWith("#")) continue
                val parts = line.trim().split(" ")
                when (parts[0]) {
                    "case" -> current = Case(parts[1], parts[2]).also {
                        // Alphabet cases have a single implicit frame.
                        if (it.kind == "alphabet") it.frames.add(FixtureFrame(0.0, mutableListOf()))
                    }
                    "image" -> current!!.apply {
                        width = parts[1].toInt()
                        height = parts[2].toInt()
                        mirrored = parts[3] == "1"
                    }
                    "frame" -> current!!.frames.add(FixtureFrame(parts[1].toDouble(), mutableListOf()))
                    "hand" -> current!!.frames.last().hands.add(
                        FixtureHand(parts[1], FloatArray(parts.size - 2) { parts[it + 2].toFloat() }),
                    )
                    "expect" -> current!!.expected =
                        if (parts[1] == "none") null else FloatArray(parts.size - 1) { parts[it + 1].toFloat() }
                    "end" -> cases.add(current!!)
                    else -> error("Unknown fixture line: $line")
                }
            }
        }
        return cases
    }

    /** Same routing as PslLandmarkClassifier: handedness label -> anatomical side. */
    private fun frameHands(case: Case, frame: FixtureFrame): PslFeatures.FrameHands {
        var right: PslFeatures.Hand? = null
        var left: PslFeatures.Hand? = null
        for (hand in frame.hands) {
            val points = PslFeatures.mediapipeHand(hand.normalized, case.width, case.height, case.mirrored)
            when (PslFeatures.correctedSide(hand.category, case.mirrored)) {
                "right" -> right = points
                "left" -> left = points
            }
        }
        return PslFeatures.FrameHands(right, left)
    }

    private fun assertClose(name: String, expected: FloatArray, actual: FloatArray) {
        assertEquals("$name length", expected.size, actual.size)
        for (i in expected.indices) {
            val tolerance = 2e-5f + 2e-5f * abs(expected[i])
            assertTrue(
                "$name[$i]: expected ${expected[i]} but was ${actual[i]}",
                abs(expected[i] - actual[i]) <= tolerance,
            )
        }
    }

    @Test
    fun fixturesCoverAlphabetAndWordCases() {
        val cases = loadCases()
        assertTrue(cases.count { it.kind == "alphabet" } >= 5)
        assertTrue(cases.count { it.kind == "word" } >= 3)
    }

    @Test
    fun alphabetFeaturesMatchPythonTrainingFeatures() {
        for (case in loadCases().filter { it.kind == "alphabet" }) {
            val hands = frameHands(case, case.frames.single())
            val actual = PslFeatures.alphabetFeatures(hands.right, hands.left)
            val expected = case.expected
            if (expected == null) {
                assertNull(case.name, actual)
            } else {
                assertClose(case.name, expected, actual!!)
            }
        }
    }

    @Test
    fun wordInputMatchesPythonTrainingFeatures() {
        for (case in loadCases().filter { it.kind == "word" }) {
            val frames = case.frames.map { frameHands(case, it) }
            val times = DoubleArray(case.frames.size) { case.frames[it].timestampMs }
            val input = PslFeatures.wordInput(frames, times)
            assertEquals(PslFeatures.WORD_SEQUENCE_LENGTH, input.size)
            val flat = FloatArray(input.size * PslFeatures.WORD_FRAME_FEATURES)
            input.forEachIndexed { row, values ->
                assertEquals(PslFeatures.WORD_FRAME_FEATURES, values.size)
                values.copyInto(flat, row * PslFeatures.WORD_FRAME_FEATURES)
            }
            assertClose(case.name, case.expected!!, flat)
        }
    }

    @Test
    fun handednessCorrection() {
        assertEquals("right", PslFeatures.correctedSide("Right", mirrored = true))
        assertEquals("left", PslFeatures.correctedSide("Right", mirrored = false))
        assertEquals("right", PslFeatures.correctedSide("Left", mirrored = false))
        assertNull(PslFeatures.correctedSide("Hand", mirrored = true))
    }
}
