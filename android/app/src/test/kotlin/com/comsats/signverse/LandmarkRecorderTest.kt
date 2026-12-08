package com.comsats.signverse

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNotNull
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Rule
import org.junit.Test
import org.junit.rules.TemporaryFolder

class LandmarkRecorderTest {
    @get:Rule
    val temp = TemporaryFolder()

    private val label = LandmarkRecorder.Label("word", 7, "نام", "name")

    private fun hand(category: String = "Right", offset: Float = 0f) = LandmarkRecorder.RecordedHand(
        category,
        0.98,
        FloatArray(LandmarkRecorder.LANDMARK_VALUES) { 0.1f + offset + it * 0.001f },
    )

    private fun recorder() = LandmarkRecorder(maxDurationMs = 1000, clock = { 1_764_684_000_123L })

    @Test
    fun writesLabelledTakeWithRelativeTimes() {
        val r = recorder()
        r.start(temp.root, label, device = "test-device")
        assertTrue(r.isRecording)
        assertTrue(r.addFrame(5000, 480, 640, true, listOf(hand())))
        assertTrue(r.addFrame(5033, 480, 640, true, emptyList()))
        assertTrue(r.addFrame(5066, 480, 640, true, listOf(hand("Left"), hand("Right", 0.2f))))
        val saved = r.stop()
        assertNotNull(saved)
        saved!!
        assertFalse(r.isRecording)
        assertEquals(3, saved.frames)
        assertEquals(2, saved.handFrames)
        assertEquals(66L, saved.durationMs)
        assertEquals("07_name", saved.file.parentFile!!.name)
        assertEquals("word", saved.file.parentFile!!.parentFile!!.name)
        assertEquals("20251202_140000_123.json", saved.file.name)

        val json = saved.file.readText(Charsets.UTF_8)
        assertTrue(json.contains("\"format\": \"signverse-landmark-recording\""))
        assertTrue(json.contains("\"urdu_label\": \"نام\""))
        assertTrue(json.contains("\"feature_schema\": \"psl-hand-isotropic-v2\""))
        assertTrue(json.contains("\"mirrored\": true"))
        assertTrue(json.contains("\"image_width\": 480"))
        assertTrue(json.contains("{\"t_ms\": 0, \"hands\": [{\"handedness\": \"Right\""))
        assertTrue(json.contains("{\"t_ms\": 33, \"hands\": []}"))
        assertTrue(json.contains("[0.100000, 0.101000, 0.102000]"))
        // 3 hands x 21 points.
        assertEquals(3 * 21, Regex("\\[[-0-9.]+, [-0-9.]+, [-0-9.]+]").findAll(json).count())
        assertFalse(temp.root.walk().any { it.name.endsWith(".part") })
    }

    @Test
    fun takeWithoutHandsIsNotSaved() {
        val r = recorder()
        r.start(temp.root, label)
        r.addFrame(0, 480, 640, true, emptyList())
        assertNull(r.stop())
        assertEquals(0, temp.root.walk().count { it.isFile })
    }

    @Test
    fun cancelDiscards() {
        val r = recorder()
        r.start(temp.root, label)
        r.addFrame(0, 480, 640, true, listOf(hand()))
        r.cancel()
        assertFalse(r.isRecording)
        assertNull(r.stop())
        assertEquals(0, temp.root.walk().count { it.isFile })
    }

    @Test
    fun rejectsOutOfOrderGeometryChangesAndOverlongTakes() {
        val r = recorder()
        assertFalse(r.addFrame(0, 480, 640, true, listOf(hand()))) // not recording
        r.start(temp.root, label)
        assertTrue(r.addFrame(100, 480, 640, true, listOf(hand())))
        assertFalse(r.addFrame(100, 480, 640, true, listOf(hand()))) // same timestamp
        assertFalse(r.addFrame(150, 640, 480, false, listOf(hand()))) // camera switched
        assertTrue(r.addFrame(1100, 480, 640, true, listOf(hand())))
        assertFalse(r.addFrame(1101, 480, 640, true, listOf(hand()))) // > 1000 ms
        val saved = r.stop()!!
        assertTrue(saved.truncated)
        assertEquals(2, saved.frames)
        assertTrue(saved.file.readText().contains("\"truncated\": true"))
    }

    @Test
    fun secondStartWhileRecordingFails() {
        val r = recorder()
        r.start(temp.root, label)
        try {
            r.start(temp.root, label)
            throw AssertionError("expected IllegalStateException")
        } catch (_: IllegalStateException) {
        }
    }

    @Test
    fun sameSecondTakesGetDistinctFiles() {
        val r = recorder()
        r.start(temp.root, label)
        r.addFrame(0, 480, 640, true, listOf(hand()))
        val first = r.stop()!!.file
        r.start(temp.root, label)
        r.addFrame(0, 480, 640, true, listOf(hand()))
        val second = r.stop()!!.file
        assertTrue(first != second)
        assertTrue(first.exists() && second.exists())
    }

    @Test
    fun escapingAndFolderNames() {
        assertEquals("\"a\\\"b\\\\c\\n\"", LandmarkRecorder.quote("a\"b\\c\n"))
        assertEquals(
            "03_ttay_letter",
            LandmarkRecorder.folderName(LandmarkRecorder.Label("letter", 3, "ٹ", "Ttay (letter)")),
        )
        assertEquals("12_class", LandmarkRecorder.folderName(LandmarkRecorder.Label("word", 12, "x", "میرا")))
    }
}
